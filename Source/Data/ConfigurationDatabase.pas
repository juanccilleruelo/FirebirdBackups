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

  TBackupSchedule = record
    DatabaseId         : Integer;
    Active             : Boolean;
    IncrementalEnabled : Boolean;
    DestinationPath    : string;
    FullBackupWeekday  : Integer;
    FullBackupTime     : string;
    IncrementalTime    : string;
    RetentionChains    : Integer;
  end;

  TBackupRunReference = record
    RunId           : Integer;
    BackupLevel     : Integer;
    DestinationPath : string;
    BackupFilePath  : string;
  end;

  TConfigurationDatabase = class
  private
    FDatabaseFileName: string;
    FConnection: TFDConnection;
    procedure BackfillBackupSchedules;
    procedure CreateSchema;
  public
    constructor Create;
    destructor Destroy; override;
    function AddDatabase(const ADisplayName, ADatabasePath: string): Boolean;
    procedure AddBackupRun(ADatabaseId, ABackupLevel, AChainBaseRunId: Integer;
      const ADestinationPath, ABackupFilePath: string;
      AStartedAt, AFinishedAt: TDateTime; AExitCode: Integer;
      const AOutcome, ADiagnostics: string);
    function DeleteDatabase(ADatabaseId: Integer): Boolean;
    function GetBackupSchedule(ADatabaseId: Integer): TBackupSchedule;
    function GetDatabaseById(ADatabaseId: Integer;
      out ADatabaseReference: TDatabaseReference): Boolean;
    function GetDatabases: TDatabaseReferences;
    function GetLatestSuccessfulFullBackup(ADatabaseId: Integer;
      out ARun: TBackupRunReference): Boolean;
    procedure Initialize;
    procedure SaveBackupSchedule(const ASchedule: TBackupSchedule);
    property DatabaseFileName: string read FDatabaseFileName;
  end;

implementation

uses
   Data.DB,
   System.IOUtils,
   System.SysUtils,
   System.Variants,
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
   CCreateBackupSchedulesTable =
      'CREATE TABLE IF NOT EXISTS BACKUP_SCHEDULES (                              ' +
      '   DB_ID                       INTEGER PRIMARY KEY,                        ' +
      '   IS_ACTIVE                   INTEGER NOT NULL DEFAULT 0                  ' +
      '      CHECK (IS_ACTIVE IN (0, 1)),                                         ' +
      '   NBACKUP_INCREMENTAL_ENABLED INTEGER NOT NULL DEFAULT 1                  ' +
      '      CHECK (NBACKUP_INCREMENTAL_ENABLED IN (0, 1)),                       ' +
      '   DESTINATION_PATH            TEXT NOT NULL DEFAULT ' + #39#39 + ',       ' +
      '   NBACKUP_FULL_WEEKDAY        INTEGER NOT NULL DEFAULT 7                  ' +
      '      CHECK (NBACKUP_FULL_WEEKDAY BETWEEN 1 AND 7),                        ' +
      '   NBACKUP_FULL_TIME           TEXT NOT NULL DEFAULT ' + #39'03:00'#39 + ' ' +
      '      CHECK (NBACKUP_FULL_TIME GLOB ' + #39'[0-2][0-9]:[0-5][0-9]'#39 +
      '      AND CAST(substr(NBACKUP_FULL_TIME, 1, 2) AS INTEGER) < 24),          ' +
      '   NBACKUP_INCREMENTAL_TIME    TEXT NOT NULL DEFAULT ' + #39'02:00'#39 + ' ' +
      '      CHECK (NBACKUP_INCREMENTAL_TIME GLOB ' + #39'[0-2][0-9]:[0-5][0-9]'#39 +
      '      AND CAST(substr(NBACKUP_INCREMENTAL_TIME, 1, 2) AS INTEGER) < 24),   ' +
      '   NBACKUP_RETENTION_CHAINS    INTEGER NOT NULL DEFAULT 2                  ' +
      '      CHECK (NBACKUP_RETENTION_CHAINS >= 1),                               ' +
      '   UPDATED_AT                  TEXT NOT NULL,                              ' +
      '   CONSTRAINT FK_BACKUP_SCHEDULES_DATABASE                                 ' +
      '      FOREIGN KEY (DB_ID) REFERENCES DATABASES (DB_ID)                     ' +
      '      ON DELETE CASCADE                                                    ' +
      ')';

   CCreateBackupRunsTable =
      'CREATE TABLE IF NOT EXISTS BACKUP_RUNS (                              ' +
      '   RUN_ID               INTEGER PRIMARY KEY AUTOINCREMENT,            ' +
      '   DB_ID                INTEGER NOT NULL,                             ' +
      '   BACKUP_LEVEL         INTEGER NOT NULL                              ' +
      '      CHECK (BACKUP_LEVEL IN (0, 1)),                                 ' +
      '   CHAIN_BASE_RUN_ID    INTEGER,                                      ' +
      '   DESTINATION_PATH     TEXT NOT NULL,                                ' +
      '   BACKUP_FILE_PATH     TEXT NOT NULL DEFAULT ' + #39#39 + ', ' +
      '   STARTED_AT           TEXT NOT NULL,                                ' +
      '   FINISHED_AT          TEXT,                                         ' +
      '   EXIT_CODE            INTEGER,                                      ' +
      '   OUTCOME              TEXT NOT NULL,                                ' +
      '   DIAGNOSTICS          TEXT NOT NULL DEFAULT ' + #39#39 + ', ' +
      '   CONSTRAINT FK_BACKUP_RUNS_DATABASE                                 ' +
      '      FOREIGN KEY (DB_ID) REFERENCES DATABASES (DB_ID)                ' +
      '      ON DELETE CASCADE,                                              ' +
      '   CONSTRAINT FK_BACKUP_RUNS_BASE                                     ' +
      '      FOREIGN KEY (CHAIN_BASE_RUN_ID) REFERENCES BACKUP_RUNS (RUN_ID) ' +
      '      ON DELETE SET NULL                                              ' +
      ')';

   CBackfillBackupSchedules =
      'INSERT OR IGNORE INTO BACKUP_SCHEDULES (DB_ID, UPDATED_AT) ' +
      'SELECT DB_ID, ADDED_AT FROM DATABASES';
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

procedure TConfigurationDatabase.AddBackupRun(ADatabaseId, ABackupLevel,
   AChainBaseRunId: Integer; const ADestinationPath, ABackupFilePath: string;
   AStartedAt, AFinishedAt: TDateTime; AExitCode: Integer;
   const AOutcome, ADiagnostics: string);
var
   Query : TFDQuery;
begin
   Query := TFDQuery.Create(nil);
   try
      Query.Connection := FConnection;
      Query.SQL.Text :=
         'INSERT INTO BACKUP_RUNS (                                             ' +
         '   DB_ID, BACKUP_LEVEL, CHAIN_BASE_RUN_ID, DESTINATION_PATH,          ' +
         '   BACKUP_FILE_PATH, STARTED_AT, FINISHED_AT, EXIT_CODE,              ' +
         '   OUTCOME, DIAGNOSTICS)                                              ' +
         'VALUES (                                                              ' +
         '   :prmDB_ID, :prmBACKUP_LEVEL, :prmCHAIN_BASE_RUN_ID,                ' +
         '   :prmDESTINATION_PATH, :prmBACKUP_FILE_PATH, :prmSTARTED_AT,        ' +
         '   :prmFINISHED_AT, :prmEXIT_CODE, :prmOUTCOME, :prmDIAGNOSTICS)';
      Query.ParamByName('prmDB_ID').AsInteger := ADatabaseId;
      Query.ParamByName('prmBACKUP_LEVEL').AsInteger := ABackupLevel;
      if AChainBaseRunId > 0 then begin
         Query.ParamByName('prmCHAIN_BASE_RUN_ID').AsInteger := AChainBaseRunId;
      end
      else begin
         Query.ParamByName('prmCHAIN_BASE_RUN_ID').DataType := ftInteger;
         Query.ParamByName('prmCHAIN_BASE_RUN_ID').Value := Null;
      end;
      Query.ParamByName('prmDESTINATION_PATH').AsString  := ADestinationPath;
      Query.ParamByName('prmBACKUP_FILE_PATH').AsString  := ABackupFilePath;
      Query.ParamByName('prmSTARTED_AT'      ).AsString  := FormatDateTime(CLocalDateTimeFormat, AStartedAt);
      Query.ParamByName('prmFINISHED_AT'     ).AsString  := FormatDateTime(CLocalDateTimeFormat, AFinishedAt);
      Query.ParamByName('prmEXIT_CODE'       ).AsInteger := AExitCode;
      Query.ParamByName('prmOUTCOME'         ).AsString  := AOutcome;
      Query.ParamByName('prmDIAGNOSTICS'     ).AsString  := ADiagnostics;
      Query.ExecSQL;
   finally
      Query.Free;
   end;
end;

function TConfigurationDatabase.AddDatabase(const ADisplayName,
   ADatabasePath: string): Boolean;
var
   Inserted : Boolean;
   Query    : TFDQuery;
begin
   Query := TFDQuery.Create(nil);
   try
      Query.Connection := FConnection;
      FConnection.StartTransaction;
      try
         Query.SQL.Text :=
            'INSERT OR IGNORE INTO DATABASES (DISPLAY_NAME ,  ' +
            '                                 DATABASE_PATH,  ' +
            '                                 ADDED_AT     )  ' +
            '                     VALUES (:prmDISPLAY_NAME ,  ' +
            '                             :prmDATABASE_PATH,  ' +
            '                             :prmADDED_AT     )  ';
         Query.ParamByName('prmDISPLAY_NAME' ).AsString := ADisplayName;
         Query.ParamByName('prmDATABASE_PATH').AsString := ADatabasePath;
         Query.ParamByName('prmADDED_AT'     ).AsString :=
            FormatDateTime(CLocalDateTimeFormat, Now);
         Query.ExecSQL;
         Inserted := Query.RowsAffected = 1;

         Query.SQL.Text :=
            'INSERT OR IGNORE INTO BACKUP_SCHEDULES (DB_ID, UPDATED_AT) ' +
            'SELECT DB_ID, ADDED_AT FROM DATABASES ' +
            'WHERE DATABASE_PATH = :prmDATABASE_PATH';
         Query.ParamByName('prmDATABASE_PATH').AsString := ADatabasePath;
         Query.ExecSQL;

         FConnection.Commit;
         Result := Inserted;
      except
         FConnection.Rollback;
         raise;
      end;
   finally
      Query.Free;
   end;
end;

procedure TConfigurationDatabase.BackfillBackupSchedules;
begin
   FConnection.ExecSQL(CBackfillBackupSchedules);
end;

procedure TConfigurationDatabase.CreateSchema;
begin
   FConnection.ExecSQL(CCreateDatabasesTable);
   FConnection.ExecSQL(CCreateBackupSchedulesTable);
   FConnection.ExecSQL(CCreateBackupRunsTable);
   BackfillBackupSchedules;
end;

function TConfigurationDatabase.DeleteDatabase(
   ADatabaseId: Integer): Boolean;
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

function TConfigurationDatabase.GetBackupSchedule(
   ADatabaseId: Integer): TBackupSchedule;
var
   Query : TFDQuery;
begin
   Result.DatabaseId := ADatabaseId;
   Result.Active := False;
   Result.IncrementalEnabled := True;
   Result.DestinationPath := '';
   Result.FullBackupWeekday := 7;
   Result.FullBackupTime := '03:00';
   Result.IncrementalTime := '02:00';
   Result.RetentionChains := 2;

   Query := TFDQuery.Create(nil);
   try
      Query.Connection := FConnection;
      Query.SQL.Text :=
         'SELECT IS_ACTIVE, NBACKUP_INCREMENTAL_ENABLED, DESTINATION_PATH, ' +
         '       NBACKUP_FULL_WEEKDAY, NBACKUP_FULL_TIME, ' +
         '       NBACKUP_INCREMENTAL_TIME, NBACKUP_RETENTION_CHAINS ' +
         'FROM   BACKUP_SCHEDULES ' +
         'WHERE  DB_ID = :prmDB_ID';
      Query.ParamByName('prmDB_ID').AsInteger := ADatabaseId;
      Query.Open;
      if not Query.Eof then begin
         Result.Active := Query.FieldByName('IS_ACTIVE').AsInteger <> 0;
         Result.IncrementalEnabled :=
            Query.FieldByName('NBACKUP_INCREMENTAL_ENABLED').AsInteger <> 0;
         Result.DestinationPath :=
            Query.FieldByName('DESTINATION_PATH').AsString;
         Result.FullBackupWeekday :=
            Query.FieldByName('NBACKUP_FULL_WEEKDAY').AsInteger;
         Result.FullBackupTime :=
            Query.FieldByName('NBACKUP_FULL_TIME').AsString;
         Result.IncrementalTime :=
            Query.FieldByName('NBACKUP_INCREMENTAL_TIME').AsString;
         Result.RetentionChains :=
            Query.FieldByName('NBACKUP_RETENTION_CHAINS').AsInteger;
      end;
   finally
      Query.Free;
   end;
end;

function TConfigurationDatabase.GetDatabaseById(ADatabaseId: Integer;
   out ADatabaseReference: TDatabaseReference): Boolean;
var
   Query : TFDQuery;
begin
   Result := False;
   ADatabaseReference.DatabaseId := 0;
   ADatabaseReference.DisplayName := '';
   ADatabaseReference.DatabasePath := '';

   Query := TFDQuery.Create(nil);
   try
      Query.Connection := FConnection;
      Query.SQL.Text :=
         'SELECT DB_ID, DISPLAY_NAME, DATABASE_PATH ' +
         'FROM   DATABASES ' +
         'WHERE  DB_ID = :prmDB_ID';
      Query.ParamByName('prmDB_ID').AsInteger := ADatabaseId;
      Query.Open;
      if not Query.Eof then begin
         ADatabaseReference.DatabaseId :=
            Query.FieldByName('DB_ID').AsInteger;
         ADatabaseReference.DisplayName :=
            Query.FieldByName('DISPLAY_NAME').AsString;
         ADatabaseReference.DatabasePath :=
            Query.FieldByName('DATABASE_PATH').AsString;
         Result := True;
      end;
   finally
      Query.Free;
   end;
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

function TConfigurationDatabase.GetLatestSuccessfulFullBackup(
   ADatabaseId: Integer; out ARun: TBackupRunReference): Boolean;
var
   Query : TFDQuery;
begin
   Result := False;
   ARun.RunId := 0;
   ARun.BackupLevel := 0;
   ARun.DestinationPath := '';
   ARun.BackupFilePath := '';

   Query := TFDQuery.Create(nil);
   try
      Query.Connection := FConnection;
      Query.SQL.Text :=
         'SELECT RUN_ID, BACKUP_LEVEL, DESTINATION_PATH, BACKUP_FILE_PATH ' +
         'FROM   BACKUP_RUNS ' +
         'WHERE  DB_ID = :prmDB_ID AND BACKUP_LEVEL = 0 AND OUTCOME = ' +
         #39'success'#39 + ' ' +
         'ORDER BY RUN_ID DESC ' +
         'LIMIT 1';
      Query.ParamByName('prmDB_ID').AsInteger := ADatabaseId;
      Query.Open;
      if not Query.Eof then begin
         ARun.RunId := Query.FieldByName('RUN_ID').AsInteger;
         ARun.BackupLevel := Query.FieldByName('BACKUP_LEVEL').AsInteger;
         ARun.DestinationPath :=
            Query.FieldByName('DESTINATION_PATH').AsString;
         ARun.BackupFilePath :=
            Query.FieldByName('BACKUP_FILE_PATH').AsString;
         Result := True;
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
   FConnection.ExecSQL('PRAGMA foreign_keys = ON');
   CreateSchema;
end;

procedure TConfigurationDatabase.SaveBackupSchedule(
   const ASchedule: TBackupSchedule);
var
   Query : TFDQuery;
begin
   Query := TFDQuery.Create(nil);
   try
      Query.Connection := FConnection;
      Query.SQL.Text :=
         'INSERT INTO BACKUP_SCHEDULES (                               ' +
         '   DB_ID, IS_ACTIVE, NBACKUP_INCREMENTAL_ENABLED,             ' +
         '   DESTINATION_PATH, NBACKUP_FULL_WEEKDAY, NBACKUP_FULL_TIME, ' +
         '   NBACKUP_INCREMENTAL_TIME, NBACKUP_RETENTION_CHAINS,        ' +
         '   UPDATED_AT)                                                ' +
         'VALUES (                                                      ' +
         '   :prmDB_ID, :prmIS_ACTIVE, :prmNBACKUP_INCREMENTAL_ENABLED, ' +
         '   :prmDESTINATION_PATH, :prmNBACKUP_FULL_WEEKDAY,            ' +
         '   :prmNBACKUP_FULL_TIME, :prmNBACKUP_INCREMENTAL_TIME,       ' +
         '   :prmNBACKUP_RETENTION_CHAINS, :prmUPDATED_AT)              ' +
         'ON CONFLICT(DB_ID) DO UPDATE SET                              ' +
         '   IS_ACTIVE = excluded.IS_ACTIVE,                            ' +
         '   NBACKUP_INCREMENTAL_ENABLED = excluded.NBACKUP_INCREMENTAL_ENABLED, ' +
         '   DESTINATION_PATH = excluded.DESTINATION_PATH,              ' +
         '   NBACKUP_FULL_WEEKDAY = excluded.NBACKUP_FULL_WEEKDAY,      ' +
         '   NBACKUP_FULL_TIME = excluded.NBACKUP_FULL_TIME,            ' +
         '   NBACKUP_INCREMENTAL_TIME = excluded.NBACKUP_INCREMENTAL_TIME, ' +
         '   NBACKUP_RETENTION_CHAINS = excluded.NBACKUP_RETENTION_CHAINS, ' +
         '   UPDATED_AT = excluded.UPDATED_AT';
      Query.ParamByName('prmDB_ID'                      ).AsInteger := ASchedule.DatabaseId;
      Query.ParamByName('prmIS_ACTIVE'                  ).AsInteger := Ord(ASchedule.Active);
      Query.ParamByName('prmNBACKUP_INCREMENTAL_ENABLED').AsInteger := Ord(ASchedule.IncrementalEnabled);
      Query.ParamByName('prmDESTINATION_PATH'           ).AsString  := ASchedule.DestinationPath;
      Query.ParamByName('prmNBACKUP_FULL_WEEKDAY'       ).AsInteger := ASchedule.FullBackupWeekday;
      Query.ParamByName('prmNBACKUP_FULL_TIME'          ).AsString  := ASchedule.FullBackupTime;
      Query.ParamByName('prmNBACKUP_INCREMENTAL_TIME'   ).AsString  := ASchedule.IncrementalTime;
      Query.ParamByName('prmNBACKUP_RETENTION_CHAINS'   ).AsInteger := ASchedule.RetentionChains;
      Query.ParamByName('prmUPDATED_AT'                 ).AsString  := FormatDateTime(CLocalDateTimeFormat, Now);
      Query.ExecSQL;
   finally
      Query.Free;
   end;
end;

end.
