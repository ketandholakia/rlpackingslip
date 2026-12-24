unit RL.PackagedMigrationSql;

interface

uses
  System.SysUtils;

type
  TPackagedStatement = record
    Sql: string;
    ObjectKind: string;
    ObjectName: string;
  end;

function ParsePackagedMigration(const Content: TBytes): TArray<TPackagedStatement>;

implementation

uses
  System.Classes,
  System.RegularExpressions,
  System.Generics.Collections,
  RL.MigrationRunner;

const
  Boundary = '-- @statement';

procedure AddStatement(const Text: string; Statements: TList<TPackagedStatement>);
var
  Entry: TPackagedStatement;
  Definition: TMatch;
begin
  Entry.Sql := Trim(Text);
  if not Entry.Sql.EndsWith(';') then
    raise EMigrationError.Create('Packaged migration statement is unterminated.');
  Delete(Entry.Sql, Length(Entry.Sql), 1);
  Definition := TRegEx.Match(Entry.Sql,
    '^CREATE (?:OR ALTER )?(TABLE|GLOBAL TEMPORARY TABLE|UNIQUE INDEX|INDEX|SEQUENCE|ROLE|EXCEPTION|PROCEDURE|TRIGGER|FUNCTION) ([A-Z][A-Z0-9_]*)\b');
  if Definition.Success then
  begin
    Entry.ObjectKind := Definition.Groups[1].Value;
    if Entry.ObjectKind = 'GLOBAL TEMPORARY TABLE' then
      Entry.ObjectKind := 'TEMP_TABLE'
    else if Entry.ObjectKind = 'UNIQUE INDEX' then
      Entry.ObjectKind := 'INDEX';
    Entry.ObjectName := Definition.Groups[2].Value;
  end
  else
  begin
    Definition := TRegEx.Match(Entry.Sql,
      '^ALTER TABLE ([A-Z][A-Z0-9_]*) ADD ([A-Z][A-Z0-9_]*)' +
      ' SMALLINT DEFAULT [01] NOT NULL CHECK \(\2 IN \(0,1\)\)$');
    if Definition.Success then
    begin
      Entry.ObjectKind := 'COLUMN';
      Entry.ObjectName := Definition.Groups[1].Value + '.' + Definition.Groups[2].Value;
    end
    else
    begin
      Definition := TRegEx.Match(Entry.Sql,
        '^ALTER TABLE ([A-Z][A-Z0-9_]*) ADD ([A-Z][A-Z0-9_]*) (VARCHAR\([1-9][0-9]*\)|CHAR\([1-9][0-9]*\)|INTEGER)$');
      if not Definition.Success then
        Definition := TRegEx.Match(Entry.Sql,
          '^ALTER TABLE ([A-Z][A-Z0-9_]*) ALTER ([A-Z][A-Z0-9_]*) DROP NOT NULL$');
      if Definition.Success then
      begin
        Entry.ObjectKind := 'NULLABLE_COLUMN';
        Entry.ObjectName := Definition.Groups[1].Value + '.' + Definition.Groups[2].Value;
      end
      else if (Entry.Sql <> 'UPDATE DISPATCH_ITEM SET LINE_UUID = UPPER(UUID_TO_CHAR(GEN_UUID())) WHERE LINE_UUID IS NULL') and
              not Entry.Sql.StartsWith('GRANT ') and
              not Entry.Sql.StartsWith('REVOKE EXECUTE ON PROCEDURE ') and
              not Entry.Sql.StartsWith('EXECUTE BLOCK AS' + #10 + 'BEGIN') then
        raise EMigrationError.Create('Packaged migration contains unsupported SQL.');
    end;
  end;

  if (Entry.ObjectKind = 'PROCEDURE') or (Entry.ObjectKind = 'TRIGGER') or (Entry.ObjectKind = 'FUNCTION') or
     Entry.Sql.StartsWith('EXECUTE BLOCK AS' + #10 + 'BEGIN') then
  begin
    if not Entry.Sql.EndsWith(#10 + 'END') then
      raise EMigrationError.Create('Packaged PSQL must end on its own END line.');
  end
  else if Pos(';', Entry.Sql) <> 0 then
    raise EMigrationError.Create('Packaged migration block contains more than one statement.');

  Statements.Add(Entry);
end;

function ParsePackagedMigration(const Content: TBytes): TArray<TPackagedStatement>;
var
  Lines: TArray<string>;
  Line, Text: string;
  BlockFormat, Started: Boolean;
  Buffer: TStringBuilder;
  Statements: TList<TPackagedStatement>;
begin
  Text := TEncoding.UTF8.GetString(Content);
  BlockFormat := Pos(Boundary, Text) <> 0;
  Started := False;
  Lines := Text.Split([#10]);
  Statements := TList<TPackagedStatement>.Create;
  try
    Buffer := TStringBuilder.Create;
    try
      for Line in Lines do
      begin
        if Trim(Line) = Boundary then
        begin
          if Started then
            AddStatement(Buffer.ToString, Statements);
          Buffer.Clear;
          Started := True;
        end
        else if (Trim(Line) <> '') and not Trim(Line).StartsWith('--') then
        begin
          if not BlockFormat then
            AddStatement(Line, Statements)
          else
          begin
            if not Started then
              raise EMigrationError.Create('Packaged migration SQL precedes its first statement boundary.');
            Buffer.Append(Line).Append(#10);
          end;
        end;
      end;
      if Started then
        AddStatement(Buffer.ToString, Statements);
      if Statements.Count = 0 then
        raise EMigrationError.Create('Packaged migration contained no DDL.');
      Result := Statements.ToArray;
    finally
      Buffer.Free;
    end;
  finally
    Statements.Free;
  end;
end;

end.
