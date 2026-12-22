unit RL.PrinterSpool;

interface

uses
  System.SysUtils,
  RL.PrintBackend,
  RL.PrinterPlatform;

const
  MaxSpoolCorrelationMatches = 16;
  MaxSpoolCorrelationTagLength = 160;

function SafeSpoolCorrelationTag(const Value: string): Boolean;
function ValidateCancellationJob(const Job: TSpoolJob; const QueueName,
  CorrelationTag: string; JobID: Int64): string;
function FindVerifiedSpoolJob(const Query: TPrinterSpoolQueryResult;
  const QueueName, CorrelationTag: string; JobID: Int64;
  out Job: TSpoolJob): Boolean;
function ObserveSpoolState(const Query: TPrinterSpoolQueryResult;
  const QueueName, CorrelationTag: string; JobID: Int64;
  const NowUtc: TDateTime): TPrinterObservation;

implementation

function SafeSpoolCorrelationTag(const Value: string): Boolean;
var
  C: Char;
begin
  if (Value = '') or (Length(Value) > MaxSpoolCorrelationTagLength) then
    Exit(False);
  for C in Value do
    if not CharInSet(C, ['0'..'9', 'A'..'Z', 'a'..'z', '-', '_', ':']) then
      Exit(False);
  Result := True;
end;

function ValidateCancellationJob(const Job: TSpoolJob; const QueueName,
  CorrelationTag: string; JobID: Int64): string;
begin
  Result := '';
  if not SafeSpoolCorrelationTag(CorrelationTag) then
    Result := 'INVALID_CORRELATION_TAG'
  else if (QueueName = '') or (JobID <= 0) then
    Result := 'INVALID_CANCELLATION_IDENTITY'
  else if not Job.Found then
    Result := 'JOB_NOT_FOUND'
  else if (Job.JobID <> JobID) then
    Result := 'JOB_ID_MISMATCH'
  else if not SameText(Job.QueueName, QueueName) then
    Result := 'QUEUE_MISMATCH'
  else if Job.DocumentName <> CorrelationTag then
    Result := 'DOCUMENT_TAG_MISMATCH'
  else if sjsPrinted in Job.StatusFlags then
    Result := 'JOB_ALREADY_PRINTED'
  else if sjsDeleting in Job.StatusFlags then
    Result := 'JOB_ALREADY_DELETING';
end;

function FindVerifiedSpoolJob(const Query: TPrinterSpoolQueryResult;
  const QueueName, CorrelationTag: string; JobID: Int64;
  out Job: TSpoolJob): Boolean;
var
  I, Matches: Integer;
begin
  Result := False;
  Job := Default(TSpoolJob);
  if (not Query.Success) or (not SafeSpoolCorrelationTag(CorrelationTag)) or
     (QueueName = '') or (JobID <= 0) or
     (Length(Query.Jobs) > MaxSpoolCorrelationMatches) then Exit;
  Matches := 0;
  for I := 0 to High(Query.Jobs) do
    if Query.Jobs[I].Found and (Query.Jobs[I].JobID = JobID) and
       SameText(Query.Jobs[I].QueueName, QueueName) and
       (Query.Jobs[I].DocumentName = CorrelationTag) then
    begin
      Inc(Matches);
      Job := Query.Jobs[I];
    end;
  if Matches = 1 then Result := True
  else Job := Default(TSpoolJob);
end;

function ObserveSpoolState(const Query: TPrinterSpoolQueryResult;
  const QueueName, CorrelationTag: string; JobID: Int64;
  const NowUtc: TDateTime): TPrinterObservation;
var
  I, Matches: Integer;
  Candidate, Matched: TSpoolJob;
  HasMismatch: Boolean;
begin
  Result := Default(TPrinterObservation);
  Result.Kind := pokUnknown;
  Result.ExternalJobID := JobID;
  Result.CorrelationTag := CorrelationTag;
  Result.QueueName := QueueName;
  Result.ObservedUtc := NowUtc;
  if not Query.Success then
  begin
    Result.Kind := pokError;
    Result.Detail := 'Spool query failed; observation is inconclusive and physical output is separate.';
    if Trim(Query.Detail) <> '' then
      Result.Detail := Result.Detail + ' ' + Trim(Query.Detail);
    Exit;
  end;
  if (not SafeSpoolCorrelationTag(CorrelationTag)) or (QueueName = '') or
     (JobID < 0) then
  begin
    Result.Kind := pokError;
    Result.Detail := 'Spool correlation identity is invalid; observation is inconclusive.';
    Exit;
  end;
  if Length(Query.Jobs) > MaxSpoolCorrelationMatches then
  begin
    Result.Kind := pokUnknown;
    Result.Detail := 'Bounded spool correlation search exceeded its limit; observation is inconclusive.';
    Exit;
  end;

  Matches := 0;
  HasMismatch := False;
  Matched := Default(TSpoolJob);
  for I := 0 to High(Query.Jobs) do
  begin
    Candidate := Query.Jobs[I];
    if not Candidate.Found then Continue;
    if not SameText(Candidate.QueueName, QueueName) then Continue;
    if (Candidate.DocumentName = CorrelationTag) and
       ((JobID <= 0) or (Candidate.JobID = JobID)) then
    begin
      Inc(Matches);
      Matched := Candidate;
    end
    else if ((JobID > 0) and (Candidate.JobID = JobID)) or
            (Candidate.DocumentName = CorrelationTag) then
      HasMismatch := True;
  end;

  if Matches > 1 then
  begin
    Result.Kind := pokUnknown;
    Result.Detail := 'Multiple spool jobs match the correlation identity; observation is inconclusive.';
    Exit;
  end;
  if (Matches = 0) and HasMismatch then
  begin
    Result.Kind := pokUnknown;
    Result.Detail := 'Spool job identity mismatch; observation is inconclusive and absence is not proven.';
    Exit;
  end;
  if Matches = 0 then
  begin
    Result.Kind := pokAbsent;
    Result.Detail := 'No matching spool job was returned; absence is inconclusive and does not establish physical output.';
    Exit;
  end;

  Result.ExternalJobID := Matched.JobID;
  Result.QueueName := Matched.QueueName;
  if sjsError in Matched.StatusFlags then
  begin
    Result.Kind := pokError;
    Result.Detail := 'Spool job reports an error; physical output remains unresolved and separate.';
  end
  else if sjsDeleting in Matched.StatusFlags then
  begin
    Result.Kind := pokCancelledSpool;
    Result.Detail := 'Spool job is being deleted; spool cancellation does not establish physical output.';
  end
  else if sjsPrinted in Matched.StatusFlags then
  begin
    Result.Kind := pokCompletedSpool;
    Result.Detail := 'Spool reports printed; physical output is separate and not confirmed by this observation.';
  end
  else
  begin
    Result.Kind := pokPresent;
    Result.Detail := 'Spool job is present; physical output is separate and not confirmed by this observation.';
  end;
end;

end.
