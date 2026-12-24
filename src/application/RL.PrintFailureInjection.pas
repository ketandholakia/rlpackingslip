unit RL.PrintFailureInjection;

interface

uses
  System.SysUtils;

type
  TPrintFailurePoint = (
    fpBeforeQueueClaim,
    fpAfterClaimBeforeCommit,
    fpAfterClaimCommit,
    fpBeforeSubmissionAuthorization,
    fpAfterAuthorizationCommit,
    fpBeforeBackendInvocation,
    fpDuringSimulatedTransmission,
    fpAfterSimulatedExternalAcceptance,
    fpBeforeReceiptDelivery,
    fpAfterReceiptDelivery,
    fpBeforeDatabaseResultPersistence,
    fpDuringDatabaseResultCommit,
    fpAfterDatabaseResultCommit
  );

  EInjectedPrintFailure = class(Exception)
  private
    FPoint: TPrintFailurePoint;
  public
    constructor Create(Point: TPrintFailurePoint; const Detail: string = '');
    property Point: TPrintFailurePoint read FPoint;
  end;

  IPrintFailureInjector = interface
    ['{C4C67E0F-2A64-4C42-A0B1-6D6C8F7C2A10}']
    procedure Checkpoint(Point: TPrintFailurePoint; const Detail: string = '');
  end;

  IPrintSynchronizationBarrier = interface
    ['{2E8FF5C8-6F5F-48C8-9E5F-1A7E9D4B0C21}']
    procedure Wait(const Name: string);
  end;

function PrintFailurePointCode(Point: TPrintFailurePoint): string;

implementation

constructor EInjectedPrintFailure.Create(Point: TPrintFailurePoint; const Detail: string);
const
  Messages: array[TPrintFailurePoint] of string = (
    'Injected failure before queue claim.',
    'Injected failure after claim before commit.',
    'Injected failure after claim commit.',
    'Injected failure before submission authorization.',
    'Injected failure after authorization commit.',
    'Injected failure before backend invocation.',
    'Injected failure during simulated transmission.',
    'Injected failure after simulated external acceptance.',
    'Injected failure before receipt delivery.',
    'Injected failure after receipt delivery.',
    'Injected failure before database result persistence.',
    'Injected failure during database result commit.',
    'Injected failure after database result commit.'
  );
var
  Text: string;
begin
  Text := Messages[Point];
  if Detail <> '' then Text := Text + ' ' + Detail;
  inherited Create(Text);
  FPoint := Point;
end;

function PrintFailurePointCode(Point: TPrintFailurePoint): string;
const
  Codes: array[TPrintFailurePoint] of string = (
    'before_queue_claim',
    'after_claim_before_commit',
    'after_claim_commit',
    'before_submission_authorization',
    'after_authorization_commit',
    'before_backend_invocation',
    'during_simulated_transmission',
    'after_simulated_external_acceptance',
    'before_receipt_delivery',
    'after_receipt_delivery',
    'before_database_result_persistence',
    'during_database_result_commit',
    'after_database_result_commit'
  );
begin
  Result := Codes[Point];
end;

end.
