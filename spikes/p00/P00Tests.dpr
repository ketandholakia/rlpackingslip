program P00Tests;

{$APPTYPE CONSOLE}

uses
  System.SysUtils,
  DUnitX.TestFramework,
  DUnitX.Loggers.Console,
  DUnitX.Loggers.Xml.NUnit,
  uP00Tests in 'uP00Tests.pas';

var
  Runner: ITestRunner;
  Results: IRunResults;
  Logger: ITestLogger;
  NUnitLogger: ITestLogger;

begin
  try
    TDUnitX.RegisterTestFixture(TP00SpikeTests);
    Runner := TDUnitX.CreateRunner;
    Runner.UseRTTI := True;
    Runner.FailsOnNoAsserts := True;
    Logger := TDUnitXConsoleLogger.Create(True);
    Runner.AddLogger(Logger);
    NUnitLogger := TDUnitXXMLNUnitFileLogger.Create(ParamStr(1));
    Runner.AddLogger(NUnitLogger);
    Results := Runner.Execute;
    Logger := nil;
    NUnitLogger := nil;
    Runner := nil;
    Writeln('DUNITX_ALL_PASSED=', Results.AllPassed);
    if not Results.AllPassed then
      ExitCode := 1;
    Results := nil;
  except
    on E: Exception do
    begin
      Writeln('EXCEPTION ', E.ClassName, ': ', E.Message);
      ExitCode := 2;
    end;
  end;
end.
