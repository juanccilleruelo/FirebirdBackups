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

  TBackupRunInfo = record
    RunId           : Integer;
    BackupLevel     : Integer;
    ChainBaseRunId  : Integer;
    DestinationPath : string;
    BackupFilePath  : string;
    StartedAt       : TDateTime;
    FinishedAt      : TDateTime;
    RetiredAt       : TDateTime;
  end;

  TBackupRunInfos = array of TBackupRunInfo;

  TActivityLogEntry = record
    LogId        : Integer;
    LoggedAt     : TDateTime;
    DatabaseId   : Integer;
    DatabaseName : string;
    Severity     : string;
    Category     : string;
    Message      : string;
    Detail       : string;
  end;

  TActivityLogEntries = array of TActivityLogEntry;

  TBackupSchedule = record
    DatabaseId         : Integer;
    Active             : Boolean;
    IncrementalEnabled : Boolean;
    DestinationPath    : string;
    FullBackupWeekday  : Integer;
    FullBackupTime     : string;
    IncrementalTime    : string;
    RetentionChains    : Integer;
    UpdatedAt          : TDateTime;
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
    procedure EnsureBackupRunsRetiredColumn;
    function HasColumn(const ATableName, AColumnName: string): Boolean;
  public
    constructor Create;
    destructor Destroy; override;
    procedure AddActivityLog(ADatabaseId: Integer;
      const ADatabaseName, ASeverity, ACategory, AMessage, ADetail: string;
      ARunId: Integer = 0);
    function AddDatabase(const ADisplayName, ADatabasePath: string): Boolean;
    procedure AddBackupRun(ADatabaseId, ABackupLevel, AChainBaseRunId: Integer;
      const ADestinationPath, ABackupFilePath: string;
      AStartedAt, AFinishedAt: TDateTime; AExitCode: Integer;
      const AOutcome, ADiagnostics: string);
    function DeleteDatabase(ADatabaseId: Integer): Boolean;
    procedure DeleteRetiredBackupRuns(const ARunIds: array of Integer);
    function GetActivityLogEntries(ALimit: Integer;
      ADatabaseId: Integer = 0): TActivityLogEntries;
    function GetBackupHistorySignature: string;
    function GetBackupSchedule(ADatabaseId: Integer): TBackupSchedule;
    function GetDatabaseById(ADatabaseId: Integer;
      out ADatabaseReference: TDatabaseReference): Boolean;
    function GetDatabases: TDatabaseReferences;
    function GetLatestSuccessfulFullBackup(ADatabaseId: Integer;
      out ARun: TBackupRunReference): Boolean;
    function GetLatestVerificationAt(ADatabaseId: Integer;
      out ADateTime: TDateTime): Boolean;
    function GetLatestActivityLogId: Integer;
    function GetSchedulerLastCheckedAt(out ADateTime: TDateTime): Boolean;
    function GetSuccessfulBackupRuns(ADatabaseId: Integer;
      AIncludeRetired: Boolean = False): TBackupRunInfos;
    procedure Initialize;
    procedure RetireBackupRuns(const ARunIds: array of Integer);
    procedure SaveBackupSchedule(const ASchedule: TBackupSchedule);
    procedure SetSchedulerLastCheckedAt(ADateTime: TDateTime);
    property DatabaseFileName: string read FDatabaseFileName;
  end;

const
  CActivitySeveritySuccess = 'success';
  CActivitySeverityWarning = 'warning';
  CActivitySeverityError   = 'error';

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
      '   RETIRED_AT           TEXT,                                         ' +
      '   CONSTRAINT FK_BACKUP_RUNS_DATABASE                                 ' +
      '      FOREIGN KEY (DB_ID) REFERENCES DATABASES (DB_ID)                ' +
      '      ON DELETE CASCADE,                                              ' +
      '   CONSTRAINT FK_BACKUP_RUNS_BASE                                     ' +
      '      FOREIGN KEY (CHAIN_BASE_RUN_ID) REFERENCES BACKUP_RUNS (RUN_ID) ' +
      '      ON DELETE SET NULL                                              ' +
      ')';

   CCreateActivityLogTable =
      'CREATE TABLE IF NOT EXISTS ACTIVITY_LOG (                                 ' +
      '   LOG_ID        INTEGER PRIMARY KEY AUTOINCREMENT,                       ' +
      '   LOGGED_AT     TEXT NOT NULL,                                           ' +
      '   DB_ID         INTEGER,                                                 ' +
      '   DATABASE_NAME TEXT NOT NULL DEFAULT ' + #39#39 + ',                   ' +
      '   SEVERITY      TEXT NOT NULL                                           ' +
      '      CHECK (SEVERITY IN (' + #39'success'#39 + ', ' +
      #39'warning'#39 + ', ' + #39'error'#39 + ')),                                ' +
      '   CATEGORY      TEXT NOT NULL DEFAULT ' + #39#39 + ',                   ' +
      '   MESSAGE       TEXT NOT NULL,                                           ' +
      '   DETAIL        TEXT NOT NULL DEFAULT ' + #39#39 + ',                   ' +
      '   RUN_ID        INTEGER                                                  ' +
      ')';

   CCreateSchedulerStateTable =
      'CREATE TABLE IF NOT EXISTS SCHEDULER_STATE (      ' +
      '   STATE_ID        INTEGER PRIMARY KEY            ' +
      '      CHECK (STATE_ID = 1),                        ' +
      '   LAST_CHECKED_AT TEXT NOT NULL                   ' +
      ')';

   CBackfillBackupSchedules =
      'INSERT OR IGNORE INTO BACKUP_SCHEDULES (DB_ID, UPDATED_AT) ' +
      'SELECT DB_ID, ADDED_AT FROM DATABASES';
   CLocalDateTimeFormat = 'yyyy"-"mm"-"dd" "hh":"nn":"ss';

function ParseStoredDateTime(const AText: string;
   out ADateTime: TDateTime): Boolean;
var
   DatePart   : TDateTime;
   DayValue   : Integer;
   HourValue  : Integer;
   MinuteValue: Integer;
   MonthValue : Integer;
   SecondValue: Integer;
   TimePart   : TDateTime;
   YearValue  : Integer;
begin
   Result := False;
   ADateTime := 0;
   if (Length(AText) < 19) or (AText[5] <> '-') or (AText[8] <> '-') or
      (AText[11] <> ' ') or (AText[14] <> ':') or (AText[17] <> ':') then begin
      Exit;
   end;
   if not TryStrToInt(Copy(AText, 1, 4), YearValue) then begin
      Exit;
   end;
   if not TryStrToInt(Copy(AText, 6, 2), MonthValue) then begin
      Exit;
   end;
   if not TryStrToInt(Copy(AText, 9, 2), DayValue) then begin
      Exit;
   end;
   if not TryStrToInt(Copy(AText, 12, 2), HourValue) then begin
      Exit;
   end;
   if not TryStrToInt(Copy(AText, 15, 2), MinuteValue) then begin
      Exit;
   end;
   if not TryStrToInt(Copy(AText, 18, 2), SecondValue) then begin
      Exit;
   end;
   if not TryEncodeDate(YearValue, MonthValue, DayValue, DatePart) then begin
      Exit;
   end;
   if not TryEncodeTime(HourValue, MinuteValue, SecondValue, 0, TimePart) then begin
      Exit;
   end;
   ADateTime := DatePart + TimePart;
   Result := True;
end;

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

procedure TConfigurationDatabase.AddActivityLog(ADatabaseId: Integer;
   const ADatabaseName, ASeverity, ACategory, AMessage, ADetail: string;
   ARunId: Integer);
var
   Query : TFDQuery;
begin
   Query := TFDQuery.Create(nil);
   try
      Query.Connection := FConnection;
      Query.SQL.Text :=
         'INSERT INTO ACTIVITY_LOG (                                  ' +
         '   LOGGED_AT, DB_ID, DATABASE_NAME, SEVERITY, CATEGORY,     ' +
         '   MESSAGE, DETAIL, RUN_ID)                                 ' +
         'VALUES (                                                    ' +
         '   :prmLOGGED_AT, :prmDB_ID, :prmDATABASE_NAME,             ' +
         '   :prmSEVERITY, :prmCATEGORY, :prmMESSAGE, :prmDETAIL,     ' +
         '   :prmRUN_ID)                                              ';
      Query.ParamByName('prmLOGGED_AT').AsString :=
         FormatDateTime(CLocalDateTimeFormat, Now);
      if ADatabaseId > 0 then begin
         Query.ParamByName('prmDB_ID').AsInteger := ADatabaseId;
      end
      else begin
         Query.ParamByName('prmDB_ID').DataType := ftInteger;
         Query.ParamByName('prmDB_ID').Value := Null;
      end;
      Query.ParamByName('prmDATABASE_NAME').AsString := ADatabaseName;
      Query.ParamByName('prmSEVERITY'     ).AsString := ASeverity;
      Query.ParamByName('prmCATEGORY'     ).AsString := ACategory;
      Query.ParamByName('prmMESSAGE'      ).AsString := AMessage;
      Query.ParamByName('prmDETAIL'       ).AsString := ADetail;
      if ARunId > 0 then begin
         Query.ParamByName('prmRUN_ID').AsInteger := ARunId;
      end
      else begin
         Query.ParamByName('prmRUN_ID').DataType := ftInteger;
         Query.ParamByName('prmRUN_ID').Value := Null;
      end;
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

procedure TConfigurationDatabase.EnsureBackupRunsRetiredColumn;
begin
   if not HasColumn('BACKUP_RUNS', 'RETIRED_AT') then begin
      FConnection.ExecSQL(
         'ALTER TABLE BACKUP_RUNS ADD COLUMN RETIRED_AT TEXT');
   end;
end;

function TConfigurationDatabase.HasColumn(const ATableName,
   AColumnName: string): Boolean;
var
   Query : TFDQuery;
begin
   Result := False;
   Query := TFDQuery.Create(nil);
   try
      Query.Connection := FConnection;
      Query.SQL.Text := 'PRAGMA table_info(' + QuotedStr(ATableName) + ')';
      Query.Open;
      while not Query.Eof do begin
         if SameText(Query.FieldByName('name').AsString, AColumnName) then begin
            Result := True;
            Exit;
         end;
         Query.Next;
      end;
   finally
      Query.Free;
   end;
end;

procedure TConfigurationDatabase.CreateSchema;
begin
   FConnection.ExecSQL(CCreateDatabasesTable);
   FConnection.ExecSQL(CCreateBackupSchedulesTable);
   FConnection.ExecSQL(CCreateBackupRunsTable);
   FConnection.ExecSQL(CCreateActivityLogTable);
   FConnection.ExecSQL(CCreateSchedulerStateTable);
   EnsureBackupRunsRetiredColumn;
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
      FConnection.StartTransaction;
      try
         Query.SQL.Text :=
            'DELETE FROM ACTIVITY_LOG WHERE DB_ID = :prmDB_ID';
         Query.ParamByName('prmDB_ID').AsInteger := ADatabaseId;
         Query.ExecSQL;

         Query.SQL.Text := 'DELETE FROM DATABASES WHERE DB_ID = :prmDB_ID';
         Query.ParamByName('prmDB_ID').AsInteger := ADatabaseId;
         Query.ExecSQL;
         Result := Query.RowsAffected = 1;
         if Result then begin
            FConnection.Commit;
         end
         else begin
            FConnection.Rollback;
         end;
      except
         FConnection.Rollback;
         raise;
      end;
   finally
      Query.Free;
   end;
end;

procedure TConfigurationDatabase.DeleteRetiredBackupRuns(
   const ARunIds: array of Integer);
var
   Index : Integer;
   Query : TFDQuery;
begin
   if Length(ARunIds) = 0 then begin
      Exit;
   end;

   Query := TFDQuery.Create(nil);
   try
      Query.Connection := FConnection;
      Query.SQL.Text :=
         'DELETE FROM BACKUP_RUNS ' +
         'WHERE  RUN_ID = :prmRUN_ID AND RETIRED_AT IS NOT NULL';
      FConnection.StartTransaction;
      try
         for Index := Low(ARunIds) to High(ARunIds) do begin
            Query.ParamByName('prmRUN_ID').AsInteger := ARunIds[Index];
            Query.ExecSQL;
         end;
         FConnection.Commit;
      except
         FConnection.Rollback;
         raise;
      end;
   finally
      Query.Free;
   end;
end;

function TConfigurationDatabase.GetActivityLogEntries(ALimit: Integer;
   ADatabaseId: Integer): TActivityLogEntries;
var
   Index  : Integer;
   Query  : TFDQuery;
   Logged : TDateTime;
begin
   SetLength(Result, 0);
   if ALimit < 1 then begin
      ALimit := 200;
   end;

   Query := TFDQuery.Create(nil);
   try
      Query.Connection := FConnection;
      if ADatabaseId > 0 then begin
         Query.SQL.Text :=
            'SELECT LOG_ID, LOGGED_AT, DB_ID, DATABASE_NAME, SEVERITY, ' +
            '       CATEGORY, MESSAGE, DETAIL ' +
            'FROM   ACTIVITY_LOG ' +
            'WHERE  DB_ID = :prmDB_ID ' +
            'ORDER BY LOG_ID DESC ' +
            'LIMIT :prmLIMIT';
         Query.ParamByName('prmDB_ID').AsInteger := ADatabaseId;
      end
      else begin
         Query.SQL.Text :=
            'SELECT LOG_ID, LOGGED_AT, DB_ID, DATABASE_NAME, SEVERITY, ' +
            '       CATEGORY, MESSAGE, DETAIL ' +
            'FROM   ACTIVITY_LOG ' +
            'ORDER BY LOG_ID DESC ' +
            'LIMIT :prmLIMIT';
      end;
      Query.ParamByName('prmLIMIT').AsInteger := ALimit;
      Query.Open;
      while not Query.Eof do begin
         Index := Length(Result);
         SetLength(Result, Index + 1);
         Result[Index].LogId := Query.FieldByName('LOG_ID').AsInteger;
         if ParseStoredDateTime(Query.FieldByName('LOGGED_AT').AsString,
            Logged) then begin
            Result[Index].LoggedAt := Logged;
         end
         else begin
            Result[Index].LoggedAt := 0;
         end;
         if Query.FieldByName('DB_ID').IsNull then begin
            Result[Index].DatabaseId := 0;
         end
         else begin
            Result[Index].DatabaseId :=
               Query.FieldByName('DB_ID').AsInteger;
         end;
         Result[Index].DatabaseName :=
            Query.FieldByName('DATABASE_NAME').AsString;
         Result[Index].Severity := Query.FieldByName('SEVERITY').AsString;
         Result[Index].Category := Query.FieldByName('CATEGORY').AsString;
         Result[Index].Message := Query.FieldByName('MESSAGE').AsString;
         Result[Index].Detail := Query.FieldByName('DETAIL').AsString;
         Query.Next;
      end;
   finally
      Query.Free;
   end;
end;

function TConfigurationDatabase.GetLatestActivityLogId: Integer;
var
   Query : TFDQuery;
begin
   Result := 0;
   Query := TFDQuery.Create(nil);
   try
      Query.Connection := FConnection;
      Query.SQL.Text :=
         'SELECT COALESCE(MAX(LOG_ID), 0) AS MAX_ID FROM ACTIVITY_LOG';
      Query.Open;
      if not Query.Eof then begin
         Result := Query.FieldByName('MAX_ID').AsInteger;
      end;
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
   Result.UpdatedAt := 0;

   Query := TFDQuery.Create(nil);
   try
      Query.Connection := FConnection;
      Query.SQL.Text :=
         'SELECT IS_ACTIVE, NBACKUP_INCREMENTAL_ENABLED, DESTINATION_PATH, ' +
         '       NBACKUP_FULL_WEEKDAY, NBACKUP_FULL_TIME, ' +
         '       NBACKUP_INCREMENTAL_TIME, NBACKUP_RETENTION_CHAINS, ' +
         '       UPDATED_AT ' +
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
         if not ParseStoredDateTime(
            Query.FieldByName('UPDATED_AT').AsString, Result.UpdatedAt) then begin
            Result.UpdatedAt := 0;
         end;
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
         #39'success'#39 + ' AND RETIRED_AT IS NULL ' +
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

function TConfigurationDatabase.GetLatestVerificationAt(ADatabaseId: Integer;
   out ADateTime: TDateTime): Boolean;
var
   Query : TFDQuery;
begin
   Result := False;
   ADateTime := 0;
   Query := TFDQuery.Create(nil);
   try
      Query.Connection := FConnection;
      Query.SQL.Text :=
         'SELECT MAX(LOGGED_AT) AS LAST_VERIFICATION ' +
         'FROM   ACTIVITY_LOG ' +
         'WHERE  DB_ID = :prmDB_ID AND CATEGORY = :prmCATEGORY';
      Query.ParamByName('prmDB_ID').AsInteger := ADatabaseId;
      Query.ParamByName('prmCATEGORY').AsString := 'verify';
      Query.Open;
      if (not Query.Eof) and
         (not Query.FieldByName('LAST_VERIFICATION').IsNull) then begin
         Result := ParseStoredDateTime(
            Query.FieldByName('LAST_VERIFICATION').AsString, ADateTime);
      end;
   finally
      Query.Free;
   end;
end;

function TConfigurationDatabase.GetSchedulerLastCheckedAt(
   out ADateTime: TDateTime): Boolean;
var
   Query : TFDQuery;
begin
   Result := False;
   ADateTime := 0;
   Query := TFDQuery.Create(nil);
   try
      Query.Connection := FConnection;
      Query.SQL.Text :=
         'SELECT LAST_CHECKED_AT FROM SCHEDULER_STATE WHERE STATE_ID = 1';
      Query.Open;
      if not Query.Eof then begin
         if ParseStoredDateTime(Query.FieldByName('LAST_CHECKED_AT').AsString,
            ADateTime) then begin
            Result := True;
         end;
      end;
   finally
      Query.Free;
   end;
end;

function TConfigurationDatabase.GetBackupHistorySignature: string;
var
   LatestRunId  : Integer;
   Query        : TFDQuery;
   RetiredCount : Integer;
   SuccessCount : Integer;
begin
   Query := TFDQuery.Create(nil);
   try
      Query.Connection := FConnection;
      Query.SQL.Text :=
         'SELECT COUNT(*) AS SUCCESS_COUNT, ' +
         '       COALESCE(MAX(RUN_ID), 0) AS LATEST_RUN_ID, ' +
         '       COALESCE(SUM(CASE WHEN RETIRED_AT IS NOT NULL THEN 1 ELSE 0 END), 0) ' +
         '          AS RETIRED_COUNT ' +
         'FROM   BACKUP_RUNS ' +
         'WHERE  OUTCOME = ' + #39'success'#39;
      Query.Open;
      SuccessCount := Query.FieldByName('SUCCESS_COUNT').AsInteger;
      LatestRunId := Query.FieldByName('LATEST_RUN_ID').AsInteger;
      RetiredCount := Query.FieldByName('RETIRED_COUNT').AsInteger;
      Result := Format('%d:%d:%d',
         [LatestRunId, SuccessCount, RetiredCount]);
   finally
      Query.Free;
   end;
end;

function TConfigurationDatabase.GetSuccessfulBackupRuns(
   ADatabaseId: Integer; AIncludeRetired: Boolean): TBackupRunInfos;
var
   Index         : Integer;
   Query         : TFDQuery;
   RetiredAt     : TDateTime;
   RetiredFilter : string;
   StartedAt     : TDateTime;
   FinishedAt    : TDateTime;
begin
   SetLength(Result, 0);
   Query := TFDQuery.Create(nil);
   try
      Query.Connection := FConnection;
      if AIncludeRetired then begin
         RetiredFilter := '';
      end
      else begin
         RetiredFilter := '   AND RETIRED_AT IS NULL ';
      end;
      Query.SQL.Text :=
         'SELECT RUN_ID, BACKUP_LEVEL, CHAIN_BASE_RUN_ID, DESTINATION_PATH, ' +
         '       BACKUP_FILE_PATH, STARTED_AT, FINISHED_AT, RETIRED_AT ' +
         'FROM   BACKUP_RUNS ' +
         'WHERE  DB_ID = :prmDB_ID AND OUTCOME = ' + #39'success'#39 +
         RetiredFilter +
         ' ORDER BY RUN_ID';
      Query.ParamByName('prmDB_ID').AsInteger := ADatabaseId;
      Query.Open;
      while not Query.Eof do begin
         Index := Length(Result);
         SetLength(Result, Index + 1);
         Result[Index].RunId := Query.FieldByName('RUN_ID').AsInteger;
         Result[Index].BackupLevel :=
            Query.FieldByName('BACKUP_LEVEL').AsInteger;
         if Query.FieldByName('CHAIN_BASE_RUN_ID').IsNull then begin
            Result[Index].ChainBaseRunId := 0;
         end
         else begin
            Result[Index].ChainBaseRunId :=
               Query.FieldByName('CHAIN_BASE_RUN_ID').AsInteger;
         end;
         Result[Index].DestinationPath :=
            Query.FieldByName('DESTINATION_PATH').AsString;
         Result[Index].BackupFilePath :=
            Query.FieldByName('BACKUP_FILE_PATH').AsString;
         if ParseStoredDateTime(Query.FieldByName('STARTED_AT').AsString,
            StartedAt) then begin
            Result[Index].StartedAt := StartedAt;
         end
         else begin
            Result[Index].StartedAt := 0;
         end;
         if (not Query.FieldByName('FINISHED_AT').IsNull) and
            ParseStoredDateTime(Query.FieldByName('FINISHED_AT').AsString,
               FinishedAt) then begin
            Result[Index].FinishedAt := FinishedAt;
         end
         else begin
            Result[Index].FinishedAt := 0;
         end;
         if (not Query.FieldByName('RETIRED_AT').IsNull) and
            ParseStoredDateTime(Query.FieldByName('RETIRED_AT').AsString,
               RetiredAt) then begin
            Result[Index].RetiredAt := RetiredAt;
         end
         else begin
            Result[Index].RetiredAt := 0;
         end;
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
   FConnection.ExecSQL('PRAGMA foreign_keys = ON');
   CreateSchema;
end;

procedure TConfigurationDatabase.RetireBackupRuns(
   const ARunIds: array of Integer);
var
   Index      : Integer;
   Query      : TFDQuery;
   RetiredAt  : string;
begin
   if Length(ARunIds) = 0 then begin
      Exit;
   end;
   RetiredAt := FormatDateTime(CLocalDateTimeFormat, Now);
   Query := TFDQuery.Create(nil);
   try
      Query.Connection := FConnection;
      Query.SQL.Text :=
         'UPDATE BACKUP_RUNS SET RETIRED_AT = :prmRETIRED_AT ' +
         'WHERE RUN_ID = :prmRUN_ID';
      FConnection.StartTransaction;
      try
         for Index := Low(ARunIds) to High(ARunIds) do begin
            Query.ParamByName('prmRUN_ID').AsInteger := ARunIds[Index];
            Query.ParamByName('prmRETIRED_AT').AsString := RetiredAt;
            Query.ExecSQL;
         end;
         FConnection.Commit;
      except
         FConnection.Rollback;
         raise;
      end;
   finally
      Query.Free;
   end;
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

procedure TConfigurationDatabase.SetSchedulerLastCheckedAt(
   ADateTime: TDateTime);
var
   Query : TFDQuery;
begin
   Query := TFDQuery.Create(nil);
   try
      Query.Connection := FConnection;
      Query.SQL.Text :=
         'INSERT INTO SCHEDULER_STATE (STATE_ID, LAST_CHECKED_AT) ' +
         'VALUES (1, :prmLAST_CHECKED_AT) ' +
         'ON CONFLICT(STATE_ID) DO UPDATE SET ' +
         '   LAST_CHECKED_AT = excluded.LAST_CHECKED_AT';
      Query.ParamByName('prmLAST_CHECKED_AT').AsString :=
         FormatDateTime(CLocalDateTimeFormat, ADateTime);
      Query.ExecSQL;
   finally
      Query.Free;
   end;
end;

end.
