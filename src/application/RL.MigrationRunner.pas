unit RL.MigrationRunner;

interface

uses
  System.SysUtils,
  RL.SchemaCompatibility, RL.StagedMigrations;

type
  EMigrationError = class(Exception);
  EMigrationCommitUncertain = class(EMigrationError);
  TMigrationResult = (mrAlreadyCurrent, mrApplied);

  IMigrationSource = interface
    function ReadMigration(Version: Integer): TBytes;
  end;

  IMigrationTransaction = interface
    // Execute packaged SQL in this transaction with auto-commit disabled.
    // The adapter must reject client directives and transaction statements.
    procedure ExecuteDdl(const Sql: TBytes);
    procedure RecordApplied(const Stamp: TMigrationStamp);
    procedure VerifySchema(const Expected: array of TMigrationStamp);
    procedure Commit;
    // Roll back a pre-commit failure. Cleanup must preserve the original
    // exception and keep maintenance in effect if rollback cannot be verified.
    procedure Rollback;
  end;

  IMigrationMaintenance = interface
    // False means the target is unrecognized. True with an empty inventory
    // is reserved for a verified database provisioned with only the ledger.
    function TryReadInventory(out Applied: TArray<TMigrationStamp>): Boolean;
    // Verify the backup, rehearsal on a copy, and recovery plan for this
    // exact target and migration sequence. Raise if evidence is missing.
    procedure RequireRecoveryEvidence(const Applied, Expected: array of TMigrationStamp);
    function BeginTransaction: IMigrationTransaction;
  end;

  IMigrationTarget = interface
    // Verify target identity and hold exclusive maintenance through the
    // returned interface lifetime. A failed or uncertain commit must keep
    // clients fenced until an operator reconciles the result.
    function AcquireExclusiveMaintenance: IMigrationMaintenance;
  end;

function ApplyMigrations(const Expected: array of TMigrationStamp;
  const Source: IMigrationSource; const Target: IMigrationTarget): TMigrationResult;

implementation

uses
  System.Classes,
  System.Hash, RL.MigrationManifest;

function ApplyMigrations(const Expected: array of TMigrationStamp;
  const Source: IMigrationSource; const Target: IMigrationTarget): TMigrationResult;
var
  Session: IStagedMigrationSession;
  StageSource: IMigrationStageSource;
  Ledger, Access, Backfill: TBytes;
  Maintenance: IMigrationMaintenance;
  Transaction: IMigrationTransaction;
  Applied: TArray<TMigrationStamp>;
  Pending: TArray<TBytes>;
  Data: TBytesStream;
  Index, FirstPending: Integer;

  function HashBytes(const Bytes: TBytes): string;
  var
    Stream: TBytesStream;
  begin
    Stream := TBytesStream.Create(Bytes);
    try
      Result := THashSHA2.GetHashString(Stream);
    finally
      Stream.Free;
    end;
  end;

begin
  if (Source = nil) or (Target = nil) then
    raise EMigrationError.Create('Migration source and target are required.');
  if CheckSchemaCompatibility(Expected, []) = scIncompatible then
    raise EMigrationError.Create('Migration manifest is invalid.');

  Maintenance := Target.AcquireExclusiveMaintenance;
  if (Maintenance = nil) or not Maintenance.TryReadInventory(Applied) then
    raise EMigrationError.Create('Migration target could not be verified.');

  case CheckSchemaCompatibility(Expected, Applied) of
    scIncompatible:
      raise EMigrationError.Create('Database migration inventory is incompatible.');
    scCompatible:
      if not Supports(Maintenance, IStagedMigrationSession, Session) then
        Exit(mrAlreadyCurrent);
  end;

  FirstPending := Length(Applied);
  SetLength(Pending, Length(Expected) - FirstPending);
  for Index := FirstPending to High(Expected) do
  begin
    Pending[Index - FirstPending] := Copy(Source.ReadMigration(Expected[Index].Version));
    Data := TBytesStream.Create(Pending[Index - FirstPending]);
    try
      if (Data.Size = 0) or not SameText(THashSHA2.GetHashString(Data), Expected[Index].Checksum) then
        raise EMigrationError.CreateFmt('Migration %d failed checksum verification.',
          [Expected[Index].Version]);
    finally
      Data.Free;
    end;
  end;

  if Supports(Maintenance, IStagedMigrationSession, Session) then
  begin
    if not Supports(Source, IMigrationStageSource, StageSource) then
      raise EMigrationError.Create('The verified stage package is required.');
    Ledger := StageSource.ReadStageLedger;
    Access := StageSource.ReadStageAccess;
    Backfill := StageSource.ReadStageBackfill;
    if (HashBytes(Ledger) <> StageLedgerSHA256) or
       (HashBytes(Access) <> StageAccessSHA256) or
       (HashBytes(Backfill) <> StageBackfillSHA256) then
      raise EMigrationError.Create('The migration stage package checksum is invalid.');
    if Length(Applied) < Length(Expected) then
      Maintenance.RequireRecoveryEvidence(Applied, Expected);
    try
      ApplyStagedPackage(Expected, Applied, Pending, Ledger, Access, Backfill, Session);
    except
      on E: EStageCommitUncertain do
        raise EMigrationCommitUncertain.Create(E.Message);
    end;
    if Length(Applied) = Length(Expected) then Result := mrAlreadyCurrent
    else Result := mrApplied;
    Exit;
  end;
  Maintenance.RequireRecoveryEvidence(Applied, Expected);
  Transaction := Maintenance.BeginTransaction;
  if Transaction = nil then
    raise EMigrationError.Create('Migration transaction could not be started.');
  try
    for Index := FirstPending to High(Expected) do
    begin
      Transaction.ExecuteDdl(Pending[Index - FirstPending]);
      Transaction.RecordApplied(Expected[Index]);
    end;
    Transaction.VerifySchema(Expected);
  except
    Transaction.Rollback;
    raise;
  end;

  try
    Transaction.Commit;
  except
    raise EMigrationCommitUncertain.Create(
      'Migration commit could not be confirmed. Reconcile the database before retrying.');
  end;
  Result := mrApplied;
end;

end.
