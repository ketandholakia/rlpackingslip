unit RL.StagedMigrationTests;

interface

uses DUnitX.TestFramework;

type
  [TestFixture]
  TStagedMigrationTests = class
  public
    [Test] procedure FreshInstallation;
    [Test] procedure SequentialUpgrade;
    [Test] procedure MetadataCompletion;
    [Test] procedure BeforeMetadataCommit;
    [Test] procedure AfterMetadataCommit;
    [Test] procedure DuringBackfill;
    [Test] procedure BackfillRollback;
    [Test] procedure RecoverAfterRestart;
    [Test] procedure RepeatedRecovery;
    [Test] procedure InvalidChecksum;
    [Test] procedure UnexpectedStage;
    [Test] procedure ConcurrentAttempt;
    [Test] procedure IncompleteStartup;
    [Test] procedure IncompleteAgentStartup;
    [Test] procedure LedgerConsistency;
    [Test] procedure UncertainCommitNeverRetries;
  end;

implementation

uses System.SysUtils, RL.StagedMigrations, RL.SchemaCompatibility,
  RL.MigrationManifest;

type
  TMemoryStage = class(TInterfacedObject, IStagedMigrationSession)
    Count, PendingCount, Commits, Backfills: Integer;
    Stage, PendingStage: TMigrationStage;
    Failure: string;
    Work: Boolean;
    function ReadStage: TMigrationStage;
    procedure BeginWork;
    procedure Execute(const Sql: TBytes);
    procedure WriteStage(Complete: Boolean);
    procedure RecordVersion(const Stamp: TMigrationStamp);
    procedure VerifyPrefix(const Expected: array of TMigrationStamp);
    procedure VerifyMetadata(const Sql: TBytes);
    procedure VerifyBackfill;
    procedure CommitWork;
    procedure RollbackWork;
  end;

function TMemoryStage.ReadStage: TMigrationStage;
begin
  Result := Stage;
end;

procedure TMemoryStage.BeginWork;
begin
  if Work or (Failure='lock') then raise EStageMigration.Create('Exclusive owner busy.');
  if (Failure='aftermeta') and (Stage=msMetadata) then
    raise EStageMigration.Create('Process stopped after metadata.');
  Work := True;
  PendingCount := Count;
  PendingStage := Stage;
end;

procedure TMemoryStage.Execute(const Sql: TBytes);
begin
  if TEncoding.UTF8.GetString(Sql)='ledger' then PendingStage := msProvisioned;
  if (TEncoding.UTF8.GetString(Sql)='backfill') and (Failure='backfill') then
    raise EStageMigration.Create('Backfill interrupted.');
end;

procedure TMemoryStage.WriteStage(Complete: Boolean);
begin
  if Complete then PendingStage := msComplete else PendingStage := msMetadata;
end;

procedure TMemoryStage.RecordVersion(const Stamp: TMigrationStamp);
begin
  if Stamp.Version <> PendingCount+1 then raise EStageMigration.Create('Ledger gap.');
  PendingCount := Stamp.Version;
end;

procedure TMemoryStage.VerifyPrefix(const Expected: array of TMigrationStamp);
begin
  if PendingCount <> Length(Expected) then raise EStageMigration.Create('Premature ledger.');
  CheckMigrationStage(PendingStage, PendingCount, True);
  if (Failure='beforemeta') and (PendingStage=msMetadata) then
    raise EStageMigration.Create('Metadata validation failed.');
end;

procedure TMemoryStage.VerifyMetadata(const Sql: TBytes);
begin
  if not Work then raise EStageMigration.Create('No transaction.');
end;

procedure TMemoryStage.VerifyBackfill;
begin
  if Failure='verifybackfill' then raise EStageMigration.Create('Incomplete backfill.');
end;

procedure TMemoryStage.CommitWork;
begin
  Inc(Commits);
  if Failure='commit' then raise EStageMigration.Create('Lost commit acknowledgement.');
  if (Stage=msMetadata) and (PendingStage=msComplete) then Inc(Backfills);
  Stage := PendingStage;
  Count := PendingCount;
  Work := False;
end;

procedure TMemoryStage.RollbackWork;
begin
  Work := False;
end;

procedure Run(M: TMemoryStage; Last: Integer);
var
  E, A: TArray<TMigrationStamp>;
  Scripts: TArray<TBytes>;
  I: Integer;
  Keep: IStagedMigrationSession;
begin
  Keep := M;
  E := CurrentMigrationManifest;
  SetLength(E, Last);
  A := Copy(E, 0, M.Count);
  SetLength(Scripts, Last-M.Count);
  for I := 0 to High(Scripts) do Scripts[I] := TEncoding.UTF8.GetBytes('ddl');
  ApplyStagedPackage(E,A,Scripts,TEncoding.UTF8.GetBytes('ledger'),
    TEncoding.UTF8.GetBytes('access'),TEncoding.UTF8.GetBytes('backfill'),Keep);
end;

procedure Scenario(Start: Integer; Stage: TMigrationStage; const Failure: string;
  DurableCount: Integer; DurableStage: TMigrationStage; Recover: Boolean);
var
  M: TMemoryStage;
  Keep: IStagedMigrationSession;
begin
  M := TMemoryStage.Create;
  Keep := M;
  M.Count := Start;
  M.Stage := Stage;
  M.Failure := Failure;
  if Failure='' then Run(M,9)
  else if Failure='commit' then
    Assert.WillRaise(procedure begin Run(M,9); end, EStageCommitUncertain)
  else
    Assert.WillRaise(procedure begin Run(M,9); end, EStageMigration);
  Assert.AreEqual(DurableCount,M.Count);
  Assert.IsTrue(DurableStage=M.Stage);
  if Recover then
  begin
    M.Failure := '';
    Run(M,9);
    Assert.AreEqual(9,M.Count);
    Assert.AreEqual(1,M.Backfills);
    Run(M,9);
    Assert.AreEqual(1,M.Backfills);
  end;
end;

procedure TStagedMigrationTests.FreshInstallation;
begin Scenario(0,msAbsent,'',9,msComplete,False); end;
procedure TStagedMigrationTests.SequentialUpgrade;
begin Scenario(8,msComplete,'',9,msComplete,False); end;
procedure TStagedMigrationTests.MetadataCompletion;
begin Scenario(4,msAbsent,'aftermeta',4,msMetadata,False); end;
procedure TStagedMigrationTests.BeforeMetadataCommit;
begin Scenario(4,msAbsent,'beforemeta',4,msProvisioned,True); end;
procedure TStagedMigrationTests.AfterMetadataCommit;
begin Scenario(4,msAbsent,'aftermeta',4,msMetadata,True); end;
procedure TStagedMigrationTests.DuringBackfill;
begin Scenario(4,msMetadata,'backfill',4,msMetadata,True); end;
procedure TStagedMigrationTests.BackfillRollback;
begin Scenario(4,msMetadata,'verifybackfill',4,msMetadata,True); end;
procedure TStagedMigrationTests.RecoverAfterRestart;
begin Scenario(4,msMetadata,'',9,msComplete,False); end;
procedure TStagedMigrationTests.RepeatedRecovery;
begin Scenario(4,msProvisioned,'aftermeta',4,msMetadata,True); end;
procedure TStagedMigrationTests.InvalidChecksum;
begin
  Assert.WillRaise(procedure begin DecodeMigrationStage(5,'wrong',StageBackfillSHA256,'DDL_COMMITTED'); end,EStageMigration);
end;
procedure TStagedMigrationTests.UnexpectedStage;
begin
  Assert.WillRaise(procedure begin DecodeMigrationStage(5,DispatchDraftsMigrationSHA256,StageBackfillSHA256,'OTHER'); end,EStageMigration);
end;
procedure TStagedMigrationTests.ConcurrentAttempt;
begin Scenario(4,msAbsent,'lock',4,msAbsent,False); end;
procedure TStagedMigrationTests.IncompleteStartup;
begin Assert.WillRaise(procedure begin CheckMigrationStage(msMetadata,4,False); end,EStageMigration); end;
procedure TStagedMigrationTests.IncompleteAgentStartup;
begin Assert.WillRaise(procedure begin CheckMigrationStage(msProvisioned,4,False); end,EStageMigration); end;
procedure TStagedMigrationTests.LedgerConsistency;
begin Assert.WillRaise(procedure begin CheckMigrationStage(msComplete,4,True); end,EStageMigration); end;
procedure TStagedMigrationTests.UncertainCommitNeverRetries;
begin Scenario(4,msAbsent,'commit',4,msAbsent,False); end;

end.
