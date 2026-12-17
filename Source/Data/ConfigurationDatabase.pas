unit ConfigurationDatabase;

interface

uses
   FireDAC.Comp.Client;

type
   TConfigurationDatabase = class
   private
      FDatabaseFileName: string;
      FConnection: TFDConnection;
      procedure CreateSchema;
   public
      constructor Create;
      destructor Destroy; override;
      procedure Initialize;
      property DatabaseFileName: string read FDatabaseFileName;
   end;

implementation

uses
   System.IOUtils,
   System.SysUtils,
   FireDAC.Stan.Def,
   FireDAC.Phys.SQLite,
   FireDAC.Phys.SQLiteWrapper.Stat;

const
   CDatabaseFileName = 'FirebirdBackups.sqlite';
   CCreateDatabaseProfilesTable =
      'CREATE TABLE IF NOT EXISTS DatabaseProfiles (' +
      'Id INTEGER PRIMARY KEY AUTOINCREMENT, ' +
      'DisplayName TEXT NOT NULL, ' +
      'DatabasePath TEXT NOT NULL, ' +
      'CreatedAtUtc TEXT NOT NULL' +
      ')';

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

procedure TConfigurationDatabase.CreateSchema;
begin
   FConnection.ExecSQL(CCreateDatabaseProfilesTable);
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
