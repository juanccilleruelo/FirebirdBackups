unit ConfigurationDatabase;

interface

uses
  FireDAC.Comp.Client;

type
  TBackupMethod = (bmNBackup, bmGbak);

  TLogicalScheduleFrequency = (lsfWeekly, lsfMonthly);

  TDatabaseReference = record
    DatabaseId   : Integer;
    DisplayName  : string;
    DatabasePath : string;
  end;

  TDatabaseReferences = array of TDatabaseReference;

  TBackupRunInfo = record
    RunId           : Integer;
    BackupMethod    : TBackupMethod;
    BackupLevel     : Integer;
    ChainBaseRunId  : Integer;
    DestinationPath : string;
    BackupFilePath  : string;
    StartedAt       : TDateTime;
    FinishedAt      : TDateTime;
    RetiredAt       : TDateTime;
    SourceSize      : Int64;
    OutputSize      : Int64;
  end;

  TBackupRunInfos = array of TBackupRunInfo;

  TNotificationSettings = record
    Enabled             : Boolean;
    NotifySuccess       : Boolean;
    NotifyWarning       : Boolean;
    NotifyError         : Boolean;
    NotifyBackup        : Boolean;
    NotifyLogical       : Boolean;
    NotifyRestore       : Boolean;
    NotifyVerify        : Boolean;
    NotifySchedule      : Boolean;
    NotifyRetention     : Boolean;
    NotifyConnection    : Boolean;
    MaxBackupAgeEnabled : Boolean;
    MaxBackupAgeDays    : Integer;
  end;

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

  TToolPathSettings = record
    GbakPath   : string;
    NbackupPath: string;
    IsqlPath   : string;
  end;

  TServiceSettings = record
    Enabled: Boolean;
  end;

  TBackupSchedule = record
    DatabaseId         : Integer;
    Active             : Boolean;
    IncrementalEnabled : Boolean;
    DestinationPath    : string;
    FullBackupWeekday  : Integer;
    FullBackupTime     : string;
    IncrementalTime    : string;
    RetentionChains    : Integer;
    LogicalActive      : Boolean;
    LogicalFrequency   : TLogicalScheduleFrequency;
    LogicalWeekday     : Integer;
    LogicalDayOfMonth  : Integer;
    LogicalTime        : string;
    LogicalDestination : string;
    LogicalRetention   : Integer;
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
    procedure ApplyServiceModeDefault;
    procedure CreateSchema;
    procedure EnsureBackupRunsOriginColumns;
    procedure EnsureBackupRunsRetiredColumn;
    procedure EnsureBackupSchedulesLogicalColumns;
    procedure EnsureNotificationSettingsColumns;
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
      const AOutcome, ADiagnostics: string;
      ABackupMethod: TBackupMethod = bmNBackup;
      ASourceSize: Int64 = 0; AOutputSize: Int64 = 0);
    function DeleteDatabase(ADatabaseId: Integer): Boolean;
    procedure DeleteRetiredBackupRuns(const ARunIds: array of Integer);
    function GetActivityLogEntries(ALimit: Integer;
      ADatabaseId: Integer = 0): TActivityLogEntries;
    function GetBackupHistorySignature: string;
    function GetBackupSchedule(ADatabaseId: Integer): TBackupSchedule;
    function GetDatabaseById(ADatabaseId: Integer;
      out ADatabaseReference: TDatabaseReference): Boolean;
    function GetDatabaseAddedAt(ADatabaseId: Integer;
      out ADateTime: TDateTime): Boolean;
    function GetDatabases: TDatabaseReferences;
    function GetLatestSuccessfulFullBackup(ADatabaseId: Integer;
      out ARun: TBackupRunReference): Boolean;
    function GetLatestSuccessfulLogicalBackup(ADatabaseId: Integer;
      out ARun: TBackupRunReference): Boolean;
    function GetLatestSuccessfulBackupAt(ADatabaseId: Integer;
      out ADateTime: TDateTime): Boolean;
    function GetNotificationSettings: TNotificationSettings;
    function GetToolPaths: TToolPathSettings;
    function GetServiceSettings: TServiceSettings;
    function GetLatestVerificationAt(ADatabaseId: Integer;
      out ADateTime: TDateTime): Boolean;
    function GetLatestActivityLogId: Integer;
    function GetSchedulerLastCheckedAt(out ADateTime: TDateTime): Boolean;
    function GetSuccessfulBackupRuns(ADatabaseId: Integer;
      AIncludeRetired: Boolean = False): TBackupRunInfos;
    procedure Initialize;
    procedure RetireBackupRuns(const ARunIds: array of Integer);
    procedure SaveBackupSchedule(const ASchedule: TBackupSchedule);
    procedure SaveNotificationSettings(
      const ASettings: TNotificationSettings);
    procedure SaveToolPaths(const ASettings: TToolPathSettings);
    procedure SaveServiceSettings(const ASettings: TServiceSettings);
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
      '   LOGICAL_ACTIVE               INTEGER NOT NULL DEFAULT 0                  ' +
      '      CHECK (LOGICAL_ACTIVE IN (0, 1)),                                    ' +
      '   LOGICAL_FREQUENCY            TEXT NOT NULL DEFAULT ' + #39'weekly'#39 + ' ' +
      '      CHECK (LOGICAL_FREQUENCY IN (' + #39'weekly'#39 + ', ' +
      #39'monthly'#39 + ')), ' +
      '   LOGICAL_WEEKDAY              INTEGER NOT NULL DEFAULT 7                  ' +
      '      CHECK (LOGICAL_WEEKDAY BETWEEN 1 AND 7),                             ' +
      '   LOGICAL_DAY_OF_MONTH         INTEGER NOT NULL DEFAULT 1                  ' +
      '      CHECK (LOGICAL_DAY_OF_MONTH BETWEEN 1 AND 31),                       ' +
      '   LOGICAL_TIME                 TEXT NOT NULL DEFAULT ' + #39'04:00'#39 + ' ' +
      '      CHECK (LOGICAL_TIME GLOB ' + #39'[0-2][0-9]:[0-5][0-9]'#39 + ' ' +
      '      AND CAST(substr(LOGICAL_TIME, 1, 2) AS INTEGER) < 24),               ' +
      '   LOGICAL_DESTINATION_PATH     TEXT NOT NULL DEFAULT ' + #39#39 + ',       ' +
      '   LOGICAL_RETENTION_COPIES     INTEGER NOT NULL DEFAULT 4                  ' +
      '      CHECK (LOGICAL_RETENTION_COPIES >= 1),                               ' +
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
      '   BACKUP_METHOD        TEXT NOT NULL DEFAULT ' + #39'nbackup'#39 + ' ' +
      '      CHECK (BACKUP_METHOD IN (' + #39'nbackup'#39 + ', ' +
      #39'gbak'#39 + ')), ' +
      '   SOURCE_SIZE          INTEGER NOT NULL DEFAULT 0,                   ' +
      '   OUTPUT_SIZE          INTEGER NOT NULL DEFAULT 0,                   ' +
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

   CCreateNotificationSettingsTable =
      'CREATE TABLE IF NOT EXISTS NOTIFICATION_SETTINGS (        ' +
      '   SETTINGS_ID     INTEGER PRIMARY KEY                    ' +
      '      CHECK (SETTINGS_ID = 1),                            ' +
      '   ENABLED         INTEGER NOT NULL DEFAULT 1             ' +
      '      CHECK (ENABLED IN (0, 1)),                          ' +
      '   NOTIFY_SUCCESS  INTEGER NOT NULL DEFAULT 1             ' +
      '      CHECK (NOTIFY_SUCCESS IN (0, 1)),                   ' +
      '   NOTIFY_WARNING  INTEGER NOT NULL DEFAULT 1             ' +
      '      CHECK (NOTIFY_WARNING IN (0, 1)),                   ' +
      '   NOTIFY_ERROR    INTEGER NOT NULL DEFAULT 1             ' +
      '      CHECK (NOTIFY_ERROR IN (0, 1)),                     ' +
      '   NOTIFY_BACKUP   INTEGER NOT NULL DEFAULT 1             ' +
      '      CHECK (NOTIFY_BACKUP IN (0, 1)),                    ' +
      '   NOTIFY_LOGICAL  INTEGER NOT NULL DEFAULT 1             ' +
      '      CHECK (NOTIFY_LOGICAL IN (0, 1)),                   ' +
      '   NOTIFY_RESTORE  INTEGER NOT NULL DEFAULT 1             ' +
      '      CHECK (NOTIFY_RESTORE IN (0, 1)),                   ' +
      '   NOTIFY_VERIFY   INTEGER NOT NULL DEFAULT 1             ' +
      '      CHECK (NOTIFY_VERIFY IN (0, 1)),                    ' +
      '   NOTIFY_SCHEDULE INTEGER NOT NULL DEFAULT 1             ' +
      '      CHECK (NOTIFY_SCHEDULE IN (0, 1)),                  ' +
      '   NOTIFY_RETENTION INTEGER NOT NULL DEFAULT 1            ' +
      '      CHECK (NOTIFY_RETENTION IN (0, 1)),                 ' +
      '   NOTIFY_CONNECTION INTEGER NOT NULL DEFAULT 1           ' +
      '      CHECK (NOTIFY_CONNECTION IN (0, 1)),                ' +
      '   MAX_BACKUP_AGE_ENABLED INTEGER NOT NULL DEFAULT 0      ' +
      '      CHECK (MAX_BACKUP_AGE_ENABLED IN (0, 1)),           ' +
      '   MAX_BACKUP_AGE_DAYS INTEGER NOT NULL DEFAULT 7         ' +
      '      CHECK (MAX_BACKUP_AGE_DAYS BETWEEN 1 AND 365),      ' +
      '   UPDATED_AT      TEXT NOT NULL                          ' +
      ')';

   CCreateToolPathsTable =
      'CREATE TABLE IF NOT EXISTS TOOL_PATHS (                    ' +
      '   SETTINGS_ID  INTEGER PRIMARY KEY                        ' +
      '      CHECK (SETTINGS_ID = 1),                            ' +
      '   GBAK_PATH    TEXT NOT NULL DEFAULT ' + #39#39 + ',     ' +
      '   NBACKUP_PATH TEXT NOT NULL DEFAULT ' + #39#39 + ',     ' +
      '   ISQL_PATH    TEXT NOT NULL DEFAULT ' + #39#39 + ',     ' +
      '   UPDATED_AT   TEXT NOT NULL                             ' +
      ')';

   CCreateServiceSettingsTable =
      'CREATE TABLE IF NOT EXISTS SERVICE_SETTINGS (             ' +
      '   SETTINGS_ID INTEGER PRIMARY KEY                        ' +
      '      CHECK (SETTINGS_ID = 1),                            ' +
      '   ENABLED     INTEGER NOT NULL DEFAULT 0                 ' +
      '      CHECK (ENABLED IN (0, 1)),                          ' +
      '   UPDATED_AT  TEXT NOT NULL                              ' +
      ')';

   CBackfillBackupSchedules =
      'INSERT OR IGNORE INTO BACKUP_SCHEDULES (DB_ID, UPDATED_AT) ' +
      'SELECT DB_ID, ADDED_AT FROM DATABASES';
   CLocalDateTimeFormat = 'yyyy"-"mm"-"dd" "hh":"nn":"ss';

function BackupMethodToText(AMethod: TBackupMethod): string;
begin
   case AMethod of
      bmGbak:
         Result := 'gbak';
      else
         Result := 'nbackup';
   end;
end;

function BackupMethodFromText(const AText: string): TBackupMethod;
begin
   if SameText(AText, 'gbak') then begin
      Result := bmGbak;
   end
   else begin
      Result := bmNBackup;
   end;
end;

function LogicalFrequencyToText(
   AFrequency: TLogicalScheduleFrequency): string;
begin
   if AFrequency = lsfMonthly then begin
      Result := 'monthly';
   end
   else begin
      Result := 'weekly';
   end;
end;

function LogicalFrequencyFromText(
   const AText: string): TLogicalScheduleFrequency;
begin
   if SameText(AText, 'monthly') then begin
      Result := lsfMonthly;
   end
   else begin
      Result := lsfWeekly;
   end;
end;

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

function DefaultNotificationSettings: TNotificationSettings;
begin
   Result.Enabled := True;
   Result.NotifySuccess := True;
   Result.NotifyWarning := True;
   Result.NotifyError := True;
   Result.NotifyBackup := True;
   Result.NotifyLogical := True;
   Result.NotifyRestore := True;
   Result.NotifyVerify := True;
   Result.NotifySchedule := True;
   Result.NotifyRetention := True;
   Result.NotifyConnection := True;
   Result.MaxBackupAgeEnabled := False;
   Result.MaxBackupAgeDays := 7;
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
   const AOutcome, ADiagnostics: string;
   ABackupMethod: TBackupMethod; ASourceSize: Int64; AOutputSize: Int64);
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
         '   OUTCOME, DIAGNOSTICS, BACKUP_METHOD, SOURCE_SIZE, OUTPUT_SIZE)     ' +
         'VALUES (                                                              ' +
         '   :prmDB_ID, :prmBACKUP_LEVEL, :prmCHAIN_BASE_RUN_ID,                ' +
         '   :prmDESTINATION_PATH, :prmBACKUP_FILE_PATH, :prmSTARTED_AT,        ' +
         '   :prmFINISHED_AT, :prmEXIT_CODE, :prmOUTCOME, :prmDIAGNOSTICS,      ' +
         '   :prmBACKUP_METHOD, :prmSOURCE_SIZE, :prmOUTPUT_SIZE)';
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
      Query.ParamByName('prmBACKUP_METHOD'   ).AsString  :=
         BackupMethodToText(ABackupMethod);
      Query.ParamByName('prmSOURCE_SIZE'     ).AsLargeInt := ASourceSize;
      Query.ParamByName('prmOUTPUT_SIZE'     ).AsLargeInt := AOutputSize;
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

procedure TConfigurationDatabase.EnsureBackupRunsOriginColumns;
begin
   if not HasColumn('BACKUP_RUNS', 'BACKUP_METHOD') then begin
      FConnection.ExecSQL(
         'ALTER TABLE BACKUP_RUNS ADD COLUMN BACKUP_METHOD TEXT NOT NULL ' +
         'DEFAULT ' + QuotedStr('nbackup'));
   end;
   if not HasColumn('BACKUP_RUNS', 'SOURCE_SIZE') then begin
      FConnection.ExecSQL(
         'ALTER TABLE BACKUP_RUNS ADD COLUMN SOURCE_SIZE INTEGER NOT NULL DEFAULT 0');
   end;
   if not HasColumn('BACKUP_RUNS', 'OUTPUT_SIZE') then begin
      FConnection.ExecSQL(
         'ALTER TABLE BACKUP_RUNS ADD COLUMN OUTPUT_SIZE INTEGER NOT NULL DEFAULT 0');
   end;
end;

procedure TConfigurationDatabase.EnsureBackupRunsRetiredColumn;
begin
   if not HasColumn('BACKUP_RUNS', 'RETIRED_AT') then begin
      FConnection.ExecSQL(
         'ALTER TABLE BACKUP_RUNS ADD COLUMN RETIRED_AT TEXT');
   end;
end;

procedure TConfigurationDatabase.EnsureBackupSchedulesLogicalColumns;
begin
   if not HasColumn('BACKUP_SCHEDULES', 'LOGICAL_ACTIVE') then begin
      FConnection.ExecSQL(
         'ALTER TABLE BACKUP_SCHEDULES ADD COLUMN LOGICAL_ACTIVE INTEGER ' +
         'NOT NULL DEFAULT 0');
   end;
   if not HasColumn('BACKUP_SCHEDULES', 'LOGICAL_FREQUENCY') then begin
      FConnection.ExecSQL(
         'ALTER TABLE BACKUP_SCHEDULES ADD COLUMN LOGICAL_FREQUENCY TEXT ' +
         'NOT NULL DEFAULT ' + QuotedStr('weekly'));
   end;
   if not HasColumn('BACKUP_SCHEDULES', 'LOGICAL_WEEKDAY') then begin
      FConnection.ExecSQL(
         'ALTER TABLE BACKUP_SCHEDULES ADD COLUMN LOGICAL_WEEKDAY INTEGER ' +
         'NOT NULL DEFAULT 7');
   end;
   if not HasColumn('BACKUP_SCHEDULES', 'LOGICAL_DAY_OF_MONTH') then begin
      FConnection.ExecSQL(
         'ALTER TABLE BACKUP_SCHEDULES ADD COLUMN LOGICAL_DAY_OF_MONTH ' +
         'INTEGER NOT NULL DEFAULT 1');
   end;
   if not HasColumn('BACKUP_SCHEDULES', 'LOGICAL_TIME') then begin
      FConnection.ExecSQL(
         'ALTER TABLE BACKUP_SCHEDULES ADD COLUMN LOGICAL_TIME TEXT NOT NULL ' +
         'DEFAULT ' + QuotedStr('04:00'));
   end;
   if not HasColumn('BACKUP_SCHEDULES', 'LOGICAL_DESTINATION_PATH') then begin
      FConnection.ExecSQL(
         'ALTER TABLE BACKUP_SCHEDULES ADD COLUMN LOGICAL_DESTINATION_PATH ' +
         'TEXT NOT NULL DEFAULT ' + QuotedStr(''));
   end;
   if not HasColumn('BACKUP_SCHEDULES', 'LOGICAL_RETENTION_COPIES') then begin
      FConnection.ExecSQL(
         'ALTER TABLE BACKUP_SCHEDULES ADD COLUMN LOGICAL_RETENTION_COPIES ' +
         'INTEGER NOT NULL DEFAULT 4');
   end;
end;

procedure TConfigurationDatabase.EnsureNotificationSettingsColumns;
begin
   if not HasColumn('NOTIFICATION_SETTINGS', 'MAX_BACKUP_AGE_ENABLED') then begin
      FConnection.ExecSQL(
         'ALTER TABLE NOTIFICATION_SETTINGS ADD COLUMN ' +
         'MAX_BACKUP_AGE_ENABLED INTEGER NOT NULL DEFAULT 0');
   end;
   if not HasColumn('NOTIFICATION_SETTINGS', 'MAX_BACKUP_AGE_DAYS') then begin
      FConnection.ExecSQL(
         'ALTER TABLE NOTIFICATION_SETTINGS ADD COLUMN ' +
         'MAX_BACKUP_AGE_DAYS INTEGER NOT NULL DEFAULT 7');
   end;
end;

procedure TConfigurationDatabase.ApplyServiceModeDefault;
var
   Query   : TFDQuery;
   Version : Integer;
begin
   Version := 0;
   Query := TFDQuery.Create(nil);
   try
      Query.Connection := FConnection;
      Query.SQL.Text := 'PRAGMA user_version';
      Query.Open;
      if not Query.Eof then begin
         Version := Query.Fields[0].AsInteger;
      end;
   finally
      Query.Free;
   end;
   if Version < 1 then begin
      FConnection.ExecSQL(
         'UPDATE SERVICE_SETTINGS SET ENABLED = 0, ' +
         'UPDATED_AT = strftime(''%Y-%m-%d %H:%M:%S'', ''now'', ''localtime'')');
      FConnection.ExecSQL('PRAGMA user_version = 1');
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
   FConnection.ExecSQL(CCreateNotificationSettingsTable);
   EnsureNotificationSettingsColumns;
   FConnection.ExecSQL(CCreateToolPathsTable);
   FConnection.ExecSQL(CCreateServiceSettingsTable);
   EnsureBackupRunsRetiredColumn;
   EnsureBackupRunsOriginColumns;
   EnsureBackupSchedulesLogicalColumns;
   BackfillBackupSchedules;
   ApplyServiceModeDefault;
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
   Result.LogicalActive := False;
   Result.LogicalFrequency := lsfWeekly;
   Result.LogicalWeekday := 7;
   Result.LogicalDayOfMonth := 1;
   Result.LogicalTime := '04:00';
   Result.LogicalDestination := '';
   Result.LogicalRetention := 4;
   Result.UpdatedAt := 0;

   Query := TFDQuery.Create(nil);
   try
      Query.Connection := FConnection;
      Query.SQL.Text :=
         'SELECT IS_ACTIVE, NBACKUP_INCREMENTAL_ENABLED, DESTINATION_PATH, ' +
         '       NBACKUP_FULL_WEEKDAY, NBACKUP_FULL_TIME, ' +
         '       NBACKUP_INCREMENTAL_TIME, NBACKUP_RETENTION_CHAINS, ' +
         '       LOGICAL_ACTIVE, LOGICAL_FREQUENCY, LOGICAL_WEEKDAY, ' +
         '       LOGICAL_DAY_OF_MONTH, LOGICAL_TIME, ' +
         '       LOGICAL_DESTINATION_PATH, LOGICAL_RETENTION_COPIES, ' +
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
         Result.LogicalActive :=
            Query.FieldByName('LOGICAL_ACTIVE').AsInteger <> 0;
         Result.LogicalFrequency := LogicalFrequencyFromText(
            Query.FieldByName('LOGICAL_FREQUENCY').AsString);
         Result.LogicalWeekday :=
            Query.FieldByName('LOGICAL_WEEKDAY').AsInteger;
         Result.LogicalDayOfMonth :=
            Query.FieldByName('LOGICAL_DAY_OF_MONTH').AsInteger;
         Result.LogicalTime :=
            Query.FieldByName('LOGICAL_TIME').AsString;
         Result.LogicalDestination :=
            Query.FieldByName('LOGICAL_DESTINATION_PATH').AsString;
         Result.LogicalRetention :=
            Query.FieldByName('LOGICAL_RETENTION_COPIES').AsInteger;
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

function TConfigurationDatabase.GetDatabaseAddedAt(ADatabaseId: Integer;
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
         'SELECT ADDED_AT ' +
         'FROM   DATABASES ' +
         'WHERE  DB_ID = :prmDB_ID';
      Query.ParamByName('prmDB_ID').AsInteger := ADatabaseId;
      Query.Open;
      if (not Query.Eof) and
         ParseStoredDateTime(Query.FieldByName('ADDED_AT').AsString,
            ADateTime) then begin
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
         'WHERE  DB_ID = :prmDB_ID AND BACKUP_METHOD = ' + #39'nbackup'#39 +
         ' AND BACKUP_LEVEL = 0 AND OUTCOME = ' +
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

function TConfigurationDatabase.GetLatestSuccessfulLogicalBackup(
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
         'WHERE  DB_ID = :prmDB_ID AND BACKUP_METHOD = ' + #39'gbak'#39 +
         ' AND OUTCOME = ' + #39'success'#39 + ' AND RETIRED_AT IS NULL ' +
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

function TConfigurationDatabase.GetLatestSuccessfulBackupAt(
   ADatabaseId: Integer; out ADateTime: TDateTime): Boolean;
var
   Query : TFDQuery;
begin
   Result := False;
   ADateTime := 0;
   Query := TFDQuery.Create(nil);
   try
      Query.Connection := FConnection;
      Query.SQL.Text :=
         'SELECT FINISHED_AT ' +
         'FROM   BACKUP_RUNS ' +
         'WHERE  DB_ID = :prmDB_ID AND OUTCOME = ' + #39'success'#39 +
         ' AND RETIRED_AT IS NULL AND FINISHED_AT IS NOT NULL ' +
         'ORDER BY RUN_ID DESC ' +
         'LIMIT 1';
      Query.ParamByName('prmDB_ID').AsInteger := ADatabaseId;
      Query.Open;
      if (not Query.Eof) and
         ParseStoredDateTime(Query.FieldByName('FINISHED_AT').AsString,
            ADateTime) then begin
         Result := True;
      end;
   finally
      Query.Free;
   end;
end;

function TConfigurationDatabase.GetNotificationSettings: TNotificationSettings;
var
   Query : TFDQuery;
begin
   Result := DefaultNotificationSettings;
   Query := TFDQuery.Create(nil);
   try
      Query.Connection := FConnection;
      Query.SQL.Text :=
         'SELECT ENABLED, NOTIFY_SUCCESS, NOTIFY_WARNING, NOTIFY_ERROR, ' +
         '       NOTIFY_BACKUP, NOTIFY_LOGICAL, NOTIFY_RESTORE, ' +
         '       NOTIFY_VERIFY, NOTIFY_SCHEDULE, NOTIFY_RETENTION, ' +
         '       NOTIFY_CONNECTION, MAX_BACKUP_AGE_ENABLED, ' +
         '       MAX_BACKUP_AGE_DAYS ' +
         'FROM   NOTIFICATION_SETTINGS ' +
         'WHERE  SETTINGS_ID = 1';
      Query.Open;
      if not Query.Eof then begin
         Result.Enabled := Query.FieldByName('ENABLED').AsInteger <> 0;
         Result.NotifySuccess :=
            Query.FieldByName('NOTIFY_SUCCESS').AsInteger <> 0;
         Result.NotifyWarning :=
            Query.FieldByName('NOTIFY_WARNING').AsInteger <> 0;
         Result.NotifyError :=
            Query.FieldByName('NOTIFY_ERROR').AsInteger <> 0;
         Result.NotifyBackup :=
            Query.FieldByName('NOTIFY_BACKUP').AsInteger <> 0;
         Result.NotifyLogical :=
            Query.FieldByName('NOTIFY_LOGICAL').AsInteger <> 0;
         Result.NotifyRestore :=
            Query.FieldByName('NOTIFY_RESTORE').AsInteger <> 0;
         Result.NotifyVerify :=
            Query.FieldByName('NOTIFY_VERIFY').AsInteger <> 0;
         Result.NotifySchedule :=
            Query.FieldByName('NOTIFY_SCHEDULE').AsInteger <> 0;
         Result.NotifyRetention :=
            Query.FieldByName('NOTIFY_RETENTION').AsInteger <> 0;
         Result.NotifyConnection :=
            Query.FieldByName('NOTIFY_CONNECTION').AsInteger <> 0;
         Result.MaxBackupAgeEnabled :=
            Query.FieldByName('MAX_BACKUP_AGE_ENABLED').AsInteger <> 0;
         Result.MaxBackupAgeDays :=
            Query.FieldByName('MAX_BACKUP_AGE_DAYS').AsInteger;
      end;
   finally
      Query.Free;
   end;
end;

procedure TConfigurationDatabase.SaveNotificationSettings(
   const ASettings: TNotificationSettings);
var
   Query : TFDQuery;
begin
   Query := TFDQuery.Create(nil);
   try
      Query.Connection := FConnection;
      Query.SQL.Text :=
         'INSERT INTO NOTIFICATION_SETTINGS (                       ' +
         '   SETTINGS_ID, ENABLED, NOTIFY_SUCCESS, NOTIFY_WARNING,   ' +
         '   NOTIFY_ERROR, NOTIFY_BACKUP, NOTIFY_LOGICAL,             ' +
         '   NOTIFY_RESTORE, NOTIFY_VERIFY, NOTIFY_SCHEDULE,         ' +
         '   NOTIFY_RETENTION, NOTIFY_CONNECTION, MAX_BACKUP_AGE_ENABLED, ' +
         '   MAX_BACKUP_AGE_DAYS, UPDATED_AT)                        ' +
         'VALUES (                                                   ' +
         '   1, :prmENABLED, :prmNOTIFY_SUCCESS, :prmNOTIFY_WARNING, ' +
         '   :prmNOTIFY_ERROR, :prmNOTIFY_BACKUP, :prmNOTIFY_LOGICAL, ' +
         '   :prmNOTIFY_RESTORE, :prmNOTIFY_VERIFY, :prmNOTIFY_SCHEDULE, ' +
         '   :prmNOTIFY_RETENTION, :prmNOTIFY_CONNECTION, ' +
         '   :prmMAX_BACKUP_AGE_ENABLED, :prmMAX_BACKUP_AGE_DAYS, ' +
         '   :prmUPDATED_AT)                                      ' +
         'ON CONFLICT(SETTINGS_ID) DO UPDATE SET                    ' +
         '   ENABLED = excluded.ENABLED,                            ' +
         '   NOTIFY_SUCCESS = excluded.NOTIFY_SUCCESS,              ' +
         '   NOTIFY_WARNING = excluded.NOTIFY_WARNING,              ' +
         '   NOTIFY_ERROR = excluded.NOTIFY_ERROR,                  ' +
         '   NOTIFY_BACKUP = excluded.NOTIFY_BACKUP,                ' +
         '   NOTIFY_LOGICAL = excluded.NOTIFY_LOGICAL,              ' +
         '   NOTIFY_RESTORE = excluded.NOTIFY_RESTORE,              ' +
         '   NOTIFY_VERIFY = excluded.NOTIFY_VERIFY,                ' +
         '   NOTIFY_SCHEDULE = excluded.NOTIFY_SCHEDULE,            ' +
         '   NOTIFY_RETENTION = excluded.NOTIFY_RETENTION,          ' +
         '   NOTIFY_CONNECTION = excluded.NOTIFY_CONNECTION,        ' +
         '   MAX_BACKUP_AGE_ENABLED = excluded.MAX_BACKUP_AGE_ENABLED, ' +
         '   MAX_BACKUP_AGE_DAYS = excluded.MAX_BACKUP_AGE_DAYS,   ' +
         '   UPDATED_AT = excluded.UPDATED_AT';
      Query.ParamByName('prmENABLED'          ).AsInteger := Ord(ASettings.Enabled);
      Query.ParamByName('prmNOTIFY_SUCCESS'   ).AsInteger := Ord(ASettings.NotifySuccess);
      Query.ParamByName('prmNOTIFY_WARNING'   ).AsInteger := Ord(ASettings.NotifyWarning);
      Query.ParamByName('prmNOTIFY_ERROR'     ).AsInteger := Ord(ASettings.NotifyError);
      Query.ParamByName('prmNOTIFY_BACKUP'    ).AsInteger := Ord(ASettings.NotifyBackup);
      Query.ParamByName('prmNOTIFY_LOGICAL'   ).AsInteger := Ord(ASettings.NotifyLogical);
      Query.ParamByName('prmNOTIFY_RESTORE'   ).AsInteger := Ord(ASettings.NotifyRestore);
      Query.ParamByName('prmNOTIFY_VERIFY'    ).AsInteger := Ord(ASettings.NotifyVerify);
      Query.ParamByName('prmNOTIFY_SCHEDULE'  ).AsInteger := Ord(ASettings.NotifySchedule);
      Query.ParamByName('prmNOTIFY_RETENTION' ).AsInteger := Ord(ASettings.NotifyRetention);
      Query.ParamByName('prmNOTIFY_CONNECTION').AsInteger := Ord(ASettings.NotifyConnection);
      Query.ParamByName('prmMAX_BACKUP_AGE_ENABLED').AsInteger :=
         Ord(ASettings.MaxBackupAgeEnabled);
      Query.ParamByName('prmMAX_BACKUP_AGE_DAYS').AsInteger :=
         ASettings.MaxBackupAgeDays;
      Query.ParamByName('prmUPDATED_AT'       ).AsString  :=
         FormatDateTime(CLocalDateTimeFormat, Now);
      Query.ExecSQL;
   finally
      Query.Free;
   end;
end;

function TConfigurationDatabase.GetToolPaths: TToolPathSettings;
var
   Query : TFDQuery;
begin
   Result.GbakPath := '';
   Result.NbackupPath := '';
   Result.IsqlPath := '';
   Query := TFDQuery.Create(nil);
   try
      Query.Connection := FConnection;
      Query.SQL.Text :=
         'SELECT GBAK_PATH, NBACKUP_PATH, ISQL_PATH ' +
         'FROM   TOOL_PATHS ' +
         'WHERE  SETTINGS_ID = 1';
      Query.Open;
      if not Query.Eof then begin
         Result.GbakPath := Query.FieldByName('GBAK_PATH').AsString;
         Result.NbackupPath := Query.FieldByName('NBACKUP_PATH').AsString;
         Result.IsqlPath := Query.FieldByName('ISQL_PATH').AsString;
      end;
   finally
      Query.Free;
   end;
end;

procedure TConfigurationDatabase.SaveToolPaths(
   const ASettings: TToolPathSettings);
var
   Query : TFDQuery;
begin
   Query := TFDQuery.Create(nil);
   try
      Query.Connection := FConnection;
      Query.SQL.Text :=
         'INSERT INTO TOOL_PATHS (                                  ' +
         '   SETTINGS_ID, GBAK_PATH, NBACKUP_PATH, ISQL_PATH, UPDATED_AT) ' +
         'VALUES (                                                   ' +
         '   1, :prmGBAK_PATH, :prmNBACKUP_PATH, :prmISQL_PATH,     ' +
         '   :prmUPDATED_AT)                                        ' +
         'ON CONFLICT(SETTINGS_ID) DO UPDATE SET                    ' +
         '   GBAK_PATH = excluded.GBAK_PATH,                        ' +
         '   NBACKUP_PATH = excluded.NBACKUP_PATH,                  ' +
         '   ISQL_PATH = excluded.ISQL_PATH,                        ' +
         '   UPDATED_AT = excluded.UPDATED_AT';
      Query.ParamByName('prmGBAK_PATH'    ).AsString := ASettings.GbakPath;
      Query.ParamByName('prmNBACKUP_PATH' ).AsString := ASettings.NbackupPath;
      Query.ParamByName('prmISQL_PATH'    ).AsString := ASettings.IsqlPath;
      Query.ParamByName('prmUPDATED_AT'   ).AsString :=
         FormatDateTime(CLocalDateTimeFormat, Now);
      Query.ExecSQL;
   finally
      Query.Free;
   end;
end;

function TConfigurationDatabase.GetServiceSettings: TServiceSettings;
var
   Query : TFDQuery;
begin
   Result.Enabled := False;
   Query := TFDQuery.Create(nil);
   try
      Query.Connection := FConnection;
      Query.SQL.Text :=
         'SELECT ENABLED ' +
         'FROM   SERVICE_SETTINGS ' +
         'WHERE  SETTINGS_ID = 1';
      Query.Open;
      if not Query.Eof then begin
         Result.Enabled := Query.FieldByName('ENABLED').AsInteger <> 0;
      end;
   finally
      Query.Free;
   end;
end;

procedure TConfigurationDatabase.SaveServiceSettings(
   const ASettings: TServiceSettings);
var
   Query : TFDQuery;
begin
   Query := TFDQuery.Create(nil);
   try
      Query.Connection := FConnection;
      Query.SQL.Text :=
         'INSERT INTO SERVICE_SETTINGS (SETTINGS_ID, ENABLED, UPDATED_AT) ' +
         'VALUES (1, :prmENABLED, :prmUPDATED_AT) ' +
         'ON CONFLICT(SETTINGS_ID) DO UPDATE SET ' +
         '   ENABLED = excluded.ENABLED, ' +
         '   UPDATED_AT = excluded.UPDATED_AT';
      Query.ParamByName('prmENABLED').AsInteger := Ord(ASettings.Enabled);
      Query.ParamByName('prmUPDATED_AT').AsString :=
         FormatDateTime(CLocalDateTimeFormat, Now);
      Query.ExecSQL;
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
         'SELECT RUN_ID, BACKUP_METHOD, BACKUP_LEVEL, CHAIN_BASE_RUN_ID, ' +
         '       DESTINATION_PATH, BACKUP_FILE_PATH, STARTED_AT, FINISHED_AT, ' +
         '       RETIRED_AT, SOURCE_SIZE, OUTPUT_SIZE ' +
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
         Result[Index].BackupMethod := BackupMethodFromText(
            Query.FieldByName('BACKUP_METHOD').AsString);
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
         Result[Index].SourceSize :=
            Query.FieldByName('SOURCE_SIZE').AsLargeInt;
         Result[Index].OutputSize :=
            Query.FieldByName('OUTPUT_SIZE').AsLargeInt;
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
   FConnection.ExecSQL('PRAGMA busy_timeout = 5000');
   FConnection.ExecSQL('PRAGMA journal_mode = WAL');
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
         '   LOGICAL_ACTIVE, LOGICAL_FREQUENCY, LOGICAL_WEEKDAY,       ' +
         '   LOGICAL_DAY_OF_MONTH, LOGICAL_TIME,                       ' +
         '   LOGICAL_DESTINATION_PATH, LOGICAL_RETENTION_COPIES,       ' +
         '   UPDATED_AT)                                                ' +
         'VALUES (                                                      ' +
         '   :prmDB_ID, :prmIS_ACTIVE, :prmNBACKUP_INCREMENTAL_ENABLED, ' +
         '   :prmDESTINATION_PATH, :prmNBACKUP_FULL_WEEKDAY,            ' +
         '   :prmNBACKUP_FULL_TIME, :prmNBACKUP_INCREMENTAL_TIME,       ' +
         '   :prmNBACKUP_RETENTION_CHAINS, :prmLOGICAL_ACTIVE,          ' +
         '   :prmLOGICAL_FREQUENCY, :prmLOGICAL_WEEKDAY,                ' +
         '   :prmLOGICAL_DAY_OF_MONTH, :prmLOGICAL_TIME,                ' +
         '   :prmLOGICAL_DESTINATION_PATH, :prmLOGICAL_RETENTION_COPIES, ' +
         '   :prmUPDATED_AT)                                            ' +
         'ON CONFLICT(DB_ID) DO UPDATE SET                              ' +
         '   IS_ACTIVE = excluded.IS_ACTIVE,                            ' +
         '   NBACKUP_INCREMENTAL_ENABLED = excluded.NBACKUP_INCREMENTAL_ENABLED, ' +
         '   DESTINATION_PATH = excluded.DESTINATION_PATH,              ' +
         '   NBACKUP_FULL_WEEKDAY = excluded.NBACKUP_FULL_WEEKDAY,      ' +
         '   NBACKUP_FULL_TIME = excluded.NBACKUP_FULL_TIME,            ' +
         '   NBACKUP_INCREMENTAL_TIME = excluded.NBACKUP_INCREMENTAL_TIME, ' +
         '   NBACKUP_RETENTION_CHAINS = excluded.NBACKUP_RETENTION_CHAINS, ' +
         '   LOGICAL_ACTIVE = excluded.LOGICAL_ACTIVE,                  ' +
         '   LOGICAL_FREQUENCY = excluded.LOGICAL_FREQUENCY,            ' +
         '   LOGICAL_WEEKDAY = excluded.LOGICAL_WEEKDAY,                ' +
         '   LOGICAL_DAY_OF_MONTH = excluded.LOGICAL_DAY_OF_MONTH,      ' +
         '   LOGICAL_TIME = excluded.LOGICAL_TIME,                      ' +
         '   LOGICAL_DESTINATION_PATH = excluded.LOGICAL_DESTINATION_PATH, ' +
         '   LOGICAL_RETENTION_COPIES = excluded.LOGICAL_RETENTION_COPIES, ' +
         '   UPDATED_AT = excluded.UPDATED_AT';
      Query.ParamByName('prmDB_ID'                      ).AsInteger := ASchedule.DatabaseId;
      Query.ParamByName('prmIS_ACTIVE'                  ).AsInteger := Ord(ASchedule.Active);
      Query.ParamByName('prmNBACKUP_INCREMENTAL_ENABLED').AsInteger := Ord(ASchedule.IncrementalEnabled);
      Query.ParamByName('prmDESTINATION_PATH'           ).AsString  := ASchedule.DestinationPath;
      Query.ParamByName('prmNBACKUP_FULL_WEEKDAY'       ).AsInteger := ASchedule.FullBackupWeekday;
      Query.ParamByName('prmNBACKUP_FULL_TIME'          ).AsString  := ASchedule.FullBackupTime;
      Query.ParamByName('prmNBACKUP_INCREMENTAL_TIME'   ).AsString  := ASchedule.IncrementalTime;
      Query.ParamByName('prmNBACKUP_RETENTION_CHAINS'   ).AsInteger := ASchedule.RetentionChains;
      Query.ParamByName('prmLOGICAL_ACTIVE'             ).AsInteger := Ord(ASchedule.LogicalActive);
      Query.ParamByName('prmLOGICAL_FREQUENCY'          ).AsString  :=
         LogicalFrequencyToText(ASchedule.LogicalFrequency);
      Query.ParamByName('prmLOGICAL_WEEKDAY'            ).AsInteger := ASchedule.LogicalWeekday;
      Query.ParamByName('prmLOGICAL_DAY_OF_MONTH'      ).AsInteger := ASchedule.LogicalDayOfMonth;
      Query.ParamByName('prmLOGICAL_TIME'               ).AsString  := ASchedule.LogicalTime;
      Query.ParamByName('prmLOGICAL_DESTINATION_PATH'   ).AsString  :=
         ASchedule.LogicalDestination;
      Query.ParamByName('prmLOGICAL_RETENTION_COPIES'   ).AsInteger :=
         ASchedule.LogicalRetention;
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
