unit ConfigurationDatabase;

interface

uses
  FireDAC.Comp.Client;

type
  TDatabaseReference = record
    DatabaseId   : Integer;
    DisplayName  : string;
    DatabasePath : string;
  end;

  TDatabaseReferences = array of TDatabaseReference;

  TConfigurationDatabase = class
  private
    FDatabaseFileName: string;
    FConnection: TFDConnection;
    procedure CreateSchema;
  public
    constructor Create;
    destructor Destroy; override;
    function AddDatabase(const ADisplayName, ADatabasePath: string): Boolean;
    function DeleteDatabase(ADatabaseId: Integer): Boolean;
    function GetDatabases: TDatabaseReferences;
    procedure Initialize;
    property DatabaseFileName: string read FDatabaseFileName;
  end;

implementation

uses
   System.IOUtils,
   System.SysUtils,
   FireDAC.Stan.Def,
   FireDAC.Stan.Param,
   FireDAC.Phys.SQLite,
   FireDAC.Phys.SQLiteWrapper.Stat;

const
   CDatabaseFileName = 'FirebirdBackups.db';
   CCreateDatabasesTable =
      'CREATE TABLE IF NOT EXISTS DATABASES (              ' +
      '   DB_ID         INTEGER PRIMARY KEY AUTOINCREMENT, ' +
      '   DISPLAY_NAME  TEXT NOT NULL                    , ' +
      '   DATABASE_PATH TEXT NOT NULL UNIQUE             , ' +
      '   ADDED_AT      TEXT NOT NULL                      ' +
      ')';
   CLocalDateTimeFormat = 'yyyy"-"mm"-"dd" "hh":"nn":"ss';

constructor TConfigurationDatabase.Create;
begin
   inherited Create;
   FDatabaseFileName := TPath.Combine(ExtractFilePath(ParamStr(0)),
      CDatabaseFileName);
   FConnection := TFDConnection.Create(nil);
end;

destructor TConfigurationDatabase.Destroy;
begin
   FConnection.Free;
   inherited Destroy;
end;

function TConfigurationDatabase.AddDatabase(const ADisplayName,
   ADatabasePath: string): Boolean;
var
   Query : TFDQuery;
begin
   Query := TFDQuery.Create(nil);
   try
      Query.Connection := FConnection;
      Query.SQL.Text :=
         'INSERT OR IGNORE INTO DATABASES (DISPLAY_NAME ,  ' +
         '                                 DATABASE_PATH,  ' +
         '                                 ADDED_AT     )  ' +
         '                     VALUES (:prmDISPLAY_NAME ,  ' +
         '                             :prmDATABASE_PATH,  ' +
         '                             :prmADDED_AT     )  ';
      Query.ParamByName('prmDISPLAY_NAME' ).AsString := ADisplayName;
      Query.ParamByName('prmDATABASE_PATH').AsString := ADatabasePath;
      Query.ParamByName('prmADDED_AT'     ).AsString := FormatDateTime(CLocalDateTimeFormat, Now);
      Query.ExecSQL;
      Result := Query.RowsAffected = 1;
   finally
      Query.Free;
   end;
end;

function TConfigurationDatabase.DeleteDatabase(ADatabaseId: Integer): Boolean;
var
   Query : TFDQuery;
begin
   Query := TFDQuery.Create(nil);
   try
      Query.Connection := FConnection;
      Query.SQL.Text := 'DELETE FROM DATABASES WHERE DB_ID = :prmDB_ID';
      Query.ParamByName('prmDB_ID').AsInteger := ADatabaseId;
      Query.ExecSQL;
      Result := Query.RowsAffected = 1;
   finally
      Query.Free;
   end;
end;

procedure TConfigurationDatabase.CreateSchema;
begin
   FConnection.ExecSQL(CCreateDatabasesTable);
end;

function TConfigurationDatabase.GetDatabases: TDatabaseReferences;
var
   Index : Integer;
   Query : TFDQuery;
begin
   SetLength(Result, 0);
   Query := TFDQuery.Create(nil);
   try
      Query.Connection := FConnection;
      Query.SQL.Text :=
         'SELECT DB_ID, DISPLAY_NAME, DATABASE_PATH '+
         'FROM   DATABASES                          '+
         'ORDER BY DISPLAY_NAME                     ';
      Query.Open;
      while not Query.Eof do begin
         Index := Length(Result);
         SetLength(Result, Index + 1);
         Result[Index].DatabaseId   := Query.FieldByName('DB_ID'        ).AsInteger;
         Result[Index].DisplayName  := Query.FieldByName('DISPLAY_NAME' ).AsString;
         Result[Index].DatabasePath := Query.FieldByName('DATABASE_PATH').AsString;
         Query.Next;
      end;
   finally
      Query.Free;
   end;
end;

procedure TConfigurationDatabase.Initialize;
begin
   FConnection.LoginPrompt := False;
   FConnection.Params.Values['DriverID'] := 'SQLite';
   FConnection.Params.Values['Database'] := FDatabaseFileName;
   FConnection.Connected := True;
   CreateSchema;
end;

end.
