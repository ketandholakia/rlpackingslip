unit RL.DatabaseStartupStatus;

interface

type
  TDatabaseStartupStatus = (dsNotRequested, dsChecking, dsVerified, dsFailed);

  IDatabaseStartupStatus = interface
    function Status: TDatabaseStartupStatus;
  end;

implementation

end.
