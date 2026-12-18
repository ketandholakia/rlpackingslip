program RadheMigrate;

{$APPTYPE CONSOLE}

uses
  System.SysUtils,
  FireDAC.ConsoleUI.Wait,
  RL.SchemaCompatibility in '..\application\RL.SchemaCompatibility.pas',
  RL.MigrationManifest in '..\application\RL.MigrationManifest.pas',
  RL.MigrationRunner in '..\application\RL.MigrationRunner.pas',
  RL.PackagedMigrationSql in '..\application\RL.PackagedMigrationSql.pas',
  RL.PackagedMigrationSource in '..\infrastructure\RL.PackagedMigrationSource.pas',
  RL.RecoveryEvidence in '..\application\RL.RecoveryEvidence.pas',
  RL.DatabaseConnections in '..\application\RL.DatabaseConnections.pas',
  RL.DatabaseProfileFile in '..\infrastructure\RL.DatabaseProfileFile.pas',
  RL.FireDACConnector in '..\infrastructure\RL.FireDACConnector.pas',
  RL.FireDACMigrationTarget in '..\infrastructure\RL.FireDACMigrationTarget.pas',
  RL.RecoveryEvidenceFile in '..\infrastructure\RL.RecoveryEvidenceFile.pas',
  RL.WindowsCredentials in '..\infrastructure\RL.WindowsCredentials.pas';

procedure Run;
var
  Profile: TDatabaseProfile;
  Source: IMigrationSource;
  Target: IMigrationTarget;
  Evidence: IRecoveryEvidence;
  Credentials: IDatabaseCredentialProvider;
begin
  if (ParamCount <> 4) or not SameText(ParamStr(1), '--apply') then
  begin
    Writeln('Usage: RadheMigrate --apply <owner-profile.ini> <recovery-evidence.ini> <package-root>');
    ExitCode := 2;
    Exit;
  end;

  try
    Profile := ReadDatabaseProfile(ParamStr(2));
    Evidence := TRecoveryEvidenceFile.Create(ParamStr(3));
    Source := TPackagedMigrationSource.Create(ParamStr(4));
    Credentials := TWindowsCredentialProvider.Create;
    Target := CreateFireDACMigrationTarget(Profile, Credentials, Evidence);
    case ApplyMigrations(FoundationMigrationManifest, Source, Target) of
      mrAlreadyCurrent: Writeln('Migration ledger already matches the manifest.');
      mrApplied: Writeln('Migrations committed. Review the database before ending maintenance.');
    end;
  except
    on E: EMigrationCommitUncertain do
    begin
      Writeln(E.Message);
      ExitCode := 3;
    end;
    on E: EMigrationError do
    begin
      Writeln(E.Message);
      ExitCode := 1;
    end;
    else
    begin
      Writeln('Migration failed. Keep maintenance in effect and inspect the approved target.');
      ExitCode := 1;
    end;
  end;
end;

begin
  Run;
end.
