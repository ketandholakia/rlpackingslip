unit RL.RecoveryEvidence;

interface

uses
  RL.SchemaCompatibility;

type
  IRecoveryEvidence = interface
    // The returned token keeps the verified backup open through migration.
    function Verify(const DatabaseIdentity: string;
      const Applied, Expected: array of TMigrationStamp): IInterface;
  end;

implementation

end.
