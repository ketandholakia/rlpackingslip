program FireDACSpike;

{$APPTYPE CONSOLE}

uses
  Winapi.Windows,
  System.SysUtils,
  System.Classes,
  System.DateUtils,
  Data.DB,
  FireDAC.Stan.Intf,
  FireDAC.Stan.Option,
  FireDAC.Stan.Error,
  FireDAC.Stan.Def,
  FireDAC.Stan.Pool,
  FireDAC.Stan.Async,
  FireDAC.Stan.Param,
  FireDAC.DatS,
  FireDAC.DApt.Intf,
  FireDAC.DApt,
  FireDAC.Comp.Client,
  FireDAC.Phys.Intf,
  FireDAC.Phys,
  FireDAC.Phys.FB,
  FireDAC.Phys.FBDef;

var
  PassCount, FailCount: Integer;
  VendorLibPath, DbName, DbUser, DbPassword: string;

procedure Check(const Name: string; Cond: Boolean; const Detail: string = '');
begin
  if Cond then
  begin
    Inc(PassCount);
    Writeln('PASS ', Name, ' ', Detail);
  end
  else
  begin
    Inc(FailCount);
    Writeln('FAIL ', Name, ' ', Detail);
  end;
end;

function NewConn(Owner: TComponent; const AName: string): TFDConnection;
begin
  Result := TFDConnection.Create(Owner);
  Result.Name := AName;
  Result.LoginPrompt := False;
  Result.ConnectionDefName := '';
  Result.Params.Clear;
  Result.Params.Add('DriverID=FB');
  Result.Params.Add('Database=' + DbName);
  Result.Params.Add('User_Name=' + DbUser);
  Result.Params.Add('Password=' + DbPassword);
  Result.Params.Add('Protocol=TCP');
  Result.Params.Add('Server=localhost');
  Result.Params.Add('Port=3050');
  Result.Params.Add('CharacterSet=UTF8');
  Result.ResourceOptions.SilentMode := False;
end;

function ScalarInt(Conn: TFDConnection; const SQL: string): Int64;
var
  Q: TFDQuery;
begin
  Q := TFDQuery.Create(nil);
  try
    Q.Connection := Conn;
    Q.SQL.Text := SQL;
    Q.Open;
    if Q.IsEmpty then
      Result := -1
    else
      Result := Q.Fields[0].AsLargeInt;
  finally
    Q.Free;
  end;
end;

function ScalarStr(Conn: TFDConnection; const SQL: string): string;
var
  Q: TFDQuery;
begin
  Q := TFDQuery.Create(nil);
  try
    Q.Connection := Conn;
    Q.SQL.Text := SQL;
    Q.Open;
    if Q.IsEmpty then
      Result := ''
    else
      Result := Q.Fields[0].AsString;
  finally
    Q.Free;
  end;
end;

procedure ExecSQL(Conn: TFDConnection; const SQL: string);
var
  Q: TFDQuery;
begin
  Q := TFDQuery.Create(nil);
  try
    Q.Connection := Conn;
    Q.SQL.Text := SQL;
    Q.ExecSQL;
  finally
    Q.Free;
  end;
end;

function Utf8Hex(const S: string): string;
var
  B: TBytes;
  I: Integer;
begin
  B := TEncoding.UTF8.GetBytes(S);
  Result := '';
  for I := 0 to High(B) do
    Result := Result + IntToHex(B[I], 2);
end;

var
  DrvLink: TFDPhysFBDriverLink;
  Conn1, Conn2: TFDConnection;
  Q: TFDQuery;
  SUtf8, SRead: string;
  DIn, DOut: TDateTime;
  BigIn, BigOut: Int64;
  BIn, BOut: TBytes;
  TextBlobIn, TextBlobOut: string;
  RawBS: RawByteString;
  Stream: TMemoryStream;
  Rows: Integer;
  I: Integer;
  Token1, Token2: string;
  Claimed: Integer;
  DateStr, LoadedPath, ClientVer, AuthInfo: string;
  ModHandle: HMODULE;
  Buf: array[0..4095] of Char;
  BufLen: DWORD;
  AuthMethod, WireEnc, CryptPlugin, ProtocolName, RemoteAddr: string;

begin
  PassCount := 0;
  FailCount := 0;
  VendorLibPath := ParamStr(1);
  DbName := ParamStr(2);
  DbUser := GetEnvironmentVariable('P00_FB_USER');
  DbPassword := GetEnvironmentVariable('P00_FB_PASSWORD');
  if (VendorLibPath = '') or (DbName = '') or (DbUser = '') or (DbPassword = '') then
  begin
    Writeln('Usage: set P00_FB_USER and P00_FB_PASSWORD, then FireDACSpike <fbclient.dll> <disposable-db>');
    Halt(2);
  end;
  Writeln('Spike compiled target: ', {$IFDEF WIN64}'Win64'{$ELSE}'Win32'{$ENDIF});
  Writeln('VendorLib: ', VendorLibPath);
  Writeln('Database: ', DbName);
  Writeln('Credentials: supplied via environment (not logged)');

  DrvLink := TFDPhysFBDriverLink.Create(nil);
  DrvLink.VendorLib := VendorLibPath;

  Conn1 := NewConn(nil, 'Conn1');
  Conn2 := NewConn(nil, 'Conn2');
  try
    try
      Conn1.Connected := True;
      Check('connect-1', True);
    except
      on E: Exception do
      begin
        Check('connect-1', False, E.ClassName + ': ' + E.Message);
        Writeln('RESULT PASS=', PassCount, ' FAIL=', FailCount, ' (connection blocked)');
        Halt(3);
      end;
    end;

    // Confirm FireDAC loaded the explicitly configured client library path.
    ModHandle := GetModuleHandle('fbclient.dll');
    LoadedPath := '';
    if ModHandle <> 0 then
    begin
      BufLen := GetModuleFileName(ModHandle, Buf, Length(Buf));
      if BufLen > 0 then
      begin
        Buf[BufLen] := #0;
        LoadedPath := string(Buf);
      end;
    end;
    Check('client-library-loaded', (ModHandle <> 0) and SameText(ExpandFileName(LoadedPath), ExpandFileName(VendorLibPath)), LoadedPath);

    Writeln('ENGINE_VERSION=', ScalarStr(Conn1, 'SELECT TRIM(RDB$GET_CONTEXT(''SYSTEM'',''ENGINE_VERSION'')) FROM RDB$DATABASE'));
    Check('engine-version', ScalarStr(Conn1, 'SELECT TRIM(RDB$GET_CONTEXT(''SYSTEM'',''ENGINE_VERSION'')) FROM RDB$DATABASE') = '5.0.4');

    ClientVer := ScalarStr(Conn1, 'SELECT TRIM(COALESCE(MON$CLIENT_VERSION,'''')) FROM MON$ATTACHMENTS WHERE MON$ATTACHMENT_ID = CURRENT_CONNECTION');
    Writeln('CLIENT_VERSION=', ClientVer);
    Check('client-version', Pos('5.0.4', ClientVer) > 0, ClientVer);

    // Verify authentication and wire encryption of the actual FireDAC attachment.
    Q := TFDQuery.Create(nil);
    try
      Q.Connection := Conn1;
      Q.SQL.Text :=
        'SELECT TRIM(COALESCE(MON$AUTH_METHOD,'''')) AS AUTH_METHOD, ' +
        'MON$WIRE_ENCRYPTED AS WIRE_ENCRYPTED, ' +
        'TRIM(COALESCE(MON$WIRE_CRYPT_PLUGIN,'''')) AS CRYPT_PLUGIN, ' +
        'TRIM(COALESCE(MON$REMOTE_PROTOCOL,'''')) AS PROTOCOL, ' +
        'TRIM(COALESCE(MON$REMOTE_ADDRESS,'''')) AS REMOTE_ADDR ' +
        'FROM MON$ATTACHMENTS WHERE MON$ATTACHMENT_ID = CURRENT_CONNECTION';
      Q.Open;
      if not Q.IsEmpty then
      begin
        AuthMethod := Q.FieldByName('AUTH_METHOD').AsString;
        WireEnc := BoolToStr(Q.FieldByName('WIRE_ENCRYPTED').AsBoolean, True);
        CryptPlugin := Q.FieldByName('CRYPT_PLUGIN').AsString;
        ProtocolName := Q.FieldByName('PROTOCOL').AsString;
        RemoteAddr := Q.FieldByName('REMOTE_ADDR').AsString;
        AuthInfo := 'AUTH_METHOD=' + AuthMethod + ' WIRE_ENCRYPTED=' + WireEnc + ' CRYPT_PLUGIN=' + CryptPlugin + ' PROTOCOL=' + ProtocolName + ' REMOTE_ADDR=' + RemoteAddr;
        Writeln('ATTACHMENT=', AuthInfo);
        Check('auth-srp256', SameText(AuthMethod, 'Srp256'), AuthMethod);
        Check('wire-encrypted', Q.FieldByName('WIRE_ENCRYPTED').AsBoolean, WireEnc);
        Check('crypt-plugin-chacha64', SameText(CryptPlugin, 'ChaCha64'), CryptPlugin);
        Check('tcp-protocol', (Pos('TCP', UpperCase(ProtocolName)) > 0), ProtocolName);
        Check('loopback-remote-address', (Pos('::1', RemoteAddr) > 0) or (Pos('127.0.0.1', RemoteAddr) > 0), RemoteAddr);
      end
      else
        Check('attachment-visible', False, 'no MON$ATTACHMENTS row');
    finally
      Q.Free;
    end;

    // Test-only tables in disposable database.
    Conn1.ExecSQL('RECREATE TABLE P00_TEST (ID BIGINT GENERATED BY DEFAULT AS IDENTITY PRIMARY KEY, TXT VARCHAR(200), DT DATE, BIG BIGINT, BLOB_T BLOB SUB_TYPE TEXT, BLOB_B BLOB SUB_TYPE BINARY)');
    Conn1.ExecSQL('RECREATE TABLE P00_CLAIM (ID BIGINT GENERATED BY DEFAULT AS IDENTITY PRIMARY KEY, STATE VARCHAR(20) NOT NULL, FENCE CHAR(36), REV INTEGER DEFAULT 1 NOT NULL)');
    Conn1.ExecSQL('RECREATE TABLE P00_CONC (ID BIGINT PRIMARY KEY, VAL VARCHAR(50), REV INTEGER NOT NULL)');

    // Connection 2 simultaneously connected.
    Conn2.Connected := True;
    Check('connect-2-simultaneous', Conn2.Connected);
    Check('two-connections-visible', ScalarInt(Conn2, 'SELECT COUNT(*) FROM P00_TEST') = 0);

    // Parameterized insert with UTF8, DATE, BIGINT, BLOB TEXT/BINARY.
    SUtf8 := 'RALLIS ' + #$0930#$093E#$0927#$0947 + ' ' + #$20B9 + ' ' + #$20AC + ' ' + #$00C5 + #$00F1;
    DIn := EncodeDate(2026, 11, 5);
    BigIn := Int64(5400094336);
    TextBlobIn := StringOfChar('J', 70000) + '{}';
    SetLength(BIn, 2048);
    for I := 0 to High(BIn) do
      BIn[I] := Byte(I and $FF);
    SetLength(RawBS, Length(BIn));
    Move(BIn[0], RawBS[1], Length(BIn));

    Conn1.StartTransaction;
    try
      Q := TFDQuery.Create(nil);
      try
        Q.Connection := Conn1;
        Q.SQL.Text := 'INSERT INTO P00_TEST (TXT, DT, BIG, BLOB_T, BLOB_B) VALUES (:TXT, :DT, :BIG, :BT, :BB)';
        Q.ParamByName('TXT').DataType := ftWideString;
        Q.ParamByName('TXT').AsWideString := SUtf8;
        Q.ParamByName('DT').DataType := ftDate;
        Q.ParamByName('DT').AsDate := DIn;
        Q.ParamByName('BIG').DataType := ftLargeint;
        Q.ParamByName('BIG').AsLargeInt := BigIn;
        Q.ParamByName('BT').DataType := ftMemo;
        Q.ParamByName('BT').AsWideString := TextBlobIn;
        Q.ParamByName('BB').DataType := ftBlob;
        Q.ParamByName('BB').AsBlob := RawBS;
        Q.ExecSQL;
      finally
        Q.Free;
      end;
      Conn1.Commit;
      Check('parameterized-insert', True);
    except
      on E: Exception do
      begin
        Conn1.Rollback;
        Check('parameterized-insert', False, E.ClassName + ': ' + E.Message);
      end;
    end;

    // Read back types.
    Q := TFDQuery.Create(nil);
    try
      Q.Connection := Conn2;
      Q.SQL.Text := 'SELECT ID, TXT, DT, BIG, BLOB_T, BLOB_B FROM P00_TEST';
      Q.Open;
      Check('row-present-on-second-connection', not Q.IsEmpty);
      if not Q.IsEmpty then
      begin
        SRead := Q.FieldByName('TXT').AsWideString;
        Check('utf8-roundtrip', SRead = SUtf8, 'bytes=' + IntToStr(Length(TEncoding.UTF8.GetBytes(SRead))) + ' hex=' + Utf8Hex(SRead));
        DOut := Q.FieldByName('DT').AsDateTime;
        DateStr := FormatDateTime('yyyy-mm-dd', DOut);
        Check('date-roundtrip', DateStr = '2026-11-05', DateStr);
        BigOut := Q.FieldByName('BIG').AsLargeInt;
        Check('bigint-roundtrip', BigOut = BigIn, IntToStr(BigOut));
        TextBlobOut := Q.FieldByName('BLOB_T').AsWideString;
        Check('blob-text-roundtrip', (Length(TextBlobOut) = Length(TextBlobIn)) and (TextBlobOut = TextBlobIn), 'len=' + IntToStr(Length(TextBlobOut)));
        Stream := TMemoryStream.Create;
        try
          TBlobField(Q.FieldByName('BLOB_B')).SaveToStream(Stream);
          SetLength(BOut, Stream.Size);
          if Stream.Size > 0 then
          begin
            Stream.Position := 0;
            Stream.ReadBuffer(BOut[0], Stream.Size);
          end;
        finally
          Stream.Free;
        end;
        Check('blob-binary-roundtrip', (Length(BOut) = Length(BIn)) and CompareMem(@BOut[0], @BIn[0], Length(BIn)), 'len=' + IntToStr(Length(BOut)));
      end;
    finally
      Q.Free;
    end;

    // Parameterized query predicate (no string interpolation).
    Q := TFDQuery.Create(nil);
    try
      Q.Connection := Conn1;
      Q.SQL.Text := 'SELECT COUNT(*) AS C FROM P00_TEST WHERE BIG = :BIG AND TXT = :TXT';
      Q.ParamByName('BIG').AsLargeInt := BigIn;
      Q.ParamByName('TXT').AsWideString := SUtf8;
      Q.Open;
      Check('parameterized-select', Q.Fields[0].AsInteger = 1);
    finally
      Q.Free;
    end;

    // Transaction rollback.
    Conn1.StartTransaction;
    ExecSQL(Conn1, 'INSERT INTO P00_TEST (TXT, DT, BIG) VALUES (''rollback'' , ''2026-11-05'', 1)');
    Conn1.Rollback;
    Check('transaction-rollback', ScalarInt(Conn1, 'SELECT COUNT(*) FROM P00_TEST WHERE TXT = ''rollback''') = 0);

    // Transaction commit.
    Conn1.StartTransaction;
    ExecSQL(Conn1, 'INSERT INTO P00_TEST (TXT, DT, BIG) VALUES (''committed'', ''2026-11-05'', 2)');
    Conn1.Commit;
    Check('transaction-commit', ScalarInt(Conn2, 'SELECT COUNT(*) FROM P00_TEST WHERE TXT = ''committed''') = 1);

    // Optimistic concurrency via revision compare-and-swap.
    Conn1.ExecSQL('INSERT INTO P00_CONC (ID, VAL, REV) VALUES (1, ''initial'', 1)');
    Conn1.StartTransaction;
    Q := TFDQuery.Create(nil);
    try
      Q.Connection := Conn1;
      Q.SQL.Text := 'UPDATE P00_CONC SET VAL = :VAL, REV = REV + 1 WHERE ID = :ID AND REV = :REV';
      Q.ParamByName('VAL').AsString := 'conn1';
      Q.ParamByName('ID').AsLargeInt := 1;
      Q.ParamByName('REV').AsInteger := 1;
      Q.ExecSQL;
      Rows := Q.RowsAffected;
      Conn1.Commit;
      Check('optimistic-first-writer', Rows = 1, 'rows=' + IntToStr(Rows));
    finally
      Q.Free;
    end;
    Conn2.StartTransaction;
    Q := TFDQuery.Create(nil);
    try
      Q.Connection := Conn2;
      Q.SQL.Text := 'UPDATE P00_CONC SET VAL = :VAL, REV = REV + 1 WHERE ID = :ID AND REV = :REV';
      Q.ParamByName('VAL').AsString := 'conn2-stale';
      Q.ParamByName('ID').AsLargeInt := 1;
      Q.ParamByName('REV').AsInteger := 1;
      Q.ExecSQL;
      Rows := Q.RowsAffected;
      Conn2.Commit;
      Check('optimistic-stale-conflict', Rows = 0, 'rows=' + IntToStr(Rows));
    finally
      Q.Free;
    end;
    Check('optimistic-final-value', ScalarInt(Conn1, 'SELECT COUNT(*) FROM P00_CONC WHERE ID=1 AND VAL=''conn1'' AND REV=2') = 1);

    // Atomic queue claim with two concurrent connections + fencing token.
    Conn1.ExecSQL('INSERT INTO P00_CLAIM (STATE) VALUES (''PREPARED'')');
    Token1 := '11111111-1111-1111-1111-111111111111';
    Token2 := '22222222-2222-2222-2222-222222222222';

    Conn1.StartTransaction;
    Q := TFDQuery.Create(nil);
    try
      Q.Connection := Conn1;
      Q.SQL.Text := 'UPDATE P00_CLAIM SET STATE = ''SUBMITTING'', FENCE = :F WHERE ID = 1 AND STATE = ''PREPARED''';
      Q.ParamByName('F').AsString := Token1;
      Q.ExecSQL;
      Rows := Q.RowsAffected;
      Conn1.Commit;
      Claimed := Rows;
    finally
      Q.Free;
    end;
    Check('claim-winner', Claimed = 1, 'rows=' + IntToStr(Claimed));

    Conn2.StartTransaction;
    Q := TFDQuery.Create(nil);
    try
      Q.Connection := Conn2;
      Q.SQL.Text := 'UPDATE P00_CLAIM SET STATE = ''SUBMITTING'', FENCE = :F WHERE ID = 1 AND STATE = ''PREPARED''';
      Q.ParamByName('F').AsString := Token2;
      Q.ExecSQL;
      Rows := Q.RowsAffected;
      Conn2.Commit;
      Claimed := Rows;
    finally
      Q.Free;
    end;
    Check('claim-loser-raced', Claimed = 0, 'rows=' + IntToStr(Claimed));

    // Stale fence token cannot finalise.
    Conn2.StartTransaction;
    Q := TFDQuery.Create(nil);
    try
      Q.Connection := Conn2;
      Q.SQL.Text := 'UPDATE P00_CLAIM SET STATE = ''SUBMITTED'' WHERE ID = 1 AND STATE = ''SUBMITTING'' AND FENCE = :F';
      Q.ParamByName('F').AsString := Token2;
      Q.ExecSQL;
      Rows := Q.RowsAffected;
      Conn2.Commit;
      Check('stale-token-rejected', Rows = 0, 'rows=' + IntToStr(Rows));
    finally
      Q.Free;
    end;

    Conn1.StartTransaction;
    Q := TFDQuery.Create(nil);
    try
      Q.Connection := Conn1;
      Q.SQL.Text := 'UPDATE P00_CLAIM SET STATE = ''SUBMITTED'' WHERE ID = 1 AND STATE = ''SUBMITTING'' AND FENCE = :F';
      Q.ParamByName('F').AsString := Token1;
      Q.ExecSQL;
      Rows := Q.RowsAffected;
      Conn1.Commit;
      Check('owner-token-finalises', Rows = 1, 'rows=' + IntToStr(Rows));
    finally
      Q.Free;
    end;

    Check('fence-final-state', ScalarInt(Conn2, 'SELECT COUNT(*) FROM P00_CLAIM WHERE ID=1 AND STATE=''SUBMITTED'' AND FENCE=''' + Token1 + '''') = 1);

  finally
    if Assigned(Conn1) then Conn1.Free;
    if Assigned(Conn2) then Conn2.Free;
    if Assigned(DrvLink) then DrvLink.Free;
  end;

  Writeln('RESULT PASS=', PassCount, ' FAIL=', FailCount);
  if FailCount > 0 then
    Halt(1);
end.
