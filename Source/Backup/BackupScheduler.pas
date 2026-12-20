unit BackupScheduler;

interface

uses
   AsyncCallbacks,
   ConfigurationDatabase,
   System.Classes,
   System.Generics.Collections;

type
  TBackupSchedulerJob = record
    DatabaseId : Integer;
    Method     : TBackupMethod;
    Level      : Integer;
    ScheduledAt: TDateTime;
  end;

  TBackupScheduler = class
  private
    FConfigurationDatabase: TConfigurationDatabase;
    FCallbackQueue: TAsyncCallbackQueue;
    FInitialized          : Boolean;
    FLastCheckedAt        : TDateTime;
    FPendingJobs          : TList<TBackupSchedulerJob>;
    FRunning              : Boolean;
    FStopping             : Boolean;
    FUseMainThreadCallbacks: Boolean;
    procedure AddPendingJob(ADatabaseId: Integer; AMethod: TBackupMethod;
      ALevel: Integer;
      AScheduledAt: TDateTime);
    procedure LogMissedOccurrence(ADatabaseId: Integer;
      const ADatabaseName: string; AMethod: TBackupMethod; ALevel: Integer;
      AScheduledAt: TDateTime);
    procedure LogMissedOccurrences(const ADatabaseReference: TDatabaseReference;
      const ASchedule: TBackupSchedule; AFrom, ATo: TDateTime);
    procedure LogScheduledSkip(ADatabaseId: Integer;
      const ADatabaseName: string; AMethod: TBackupMethod; ALevel: Integer;
      const AReason: string; ASeverity: string = CActivitySeverityWarning);
    function TryStartJob(const AJob: TBackupSchedulerJob): Boolean;
    function TryStartLogicalJob(const AJob: TBackupSchedulerJob;
      const ADatabaseReference: TDatabaseReference): Boolean;
    procedure QueueCallback(const ACallback: TThreadProcedure);
  public
    procedure Check(ANow: TDateTime);
    constructor Create(AConfigurationDatabase: TConfigurationDatabase;
      AUseMainThreadCallbacks: Boolean = True);
    destructor Destroy; override;
    function HasPendingJobs: Boolean;
    procedure Initialize;
    function IsRunning: Boolean;
    procedure ProcessCallbacks;
    procedure StartPending;
    procedure Stop;
  end;

implementation

uses
   BackupRetention,
   BackupRuntime,
   ExternalTool,
   FirebirdCredentials,
   FirebirdServerDetection,
   GbakExecutor,
   NBackupExecutor,
   System.DateUtils,
   System.IOUtils,
   System.SysUtils;

const
   CSchedulerGraceMinutes = 5;

function OperationName(AMethod: TBackupMethod; ALevel: Integer): string;
begin
   if AMethod = bmGbak then begin
      Result := 'l'#243'gica';
   end
   else if ALevel = 0 then begin
      Result := 'completa';
   end
   else begin
      Result := 'incremental';
   end;
end;

function NormalizeDirectory(const APath: string): string;
var
   FullPath : string;
begin
   Result := '';
   if Trim(APath) = '' then begin
      Exit;
   end;
   try
      FullPath := TPath.GetFullPath(APath);
   except
      Exit;
   end;
   if (Length(FullPath) > 3) and (FullPath[Length(FullPath)] = PathDelim) then begin
      Result := Copy(FullPath, 1, Length(FullPath) - 1);
   end
   else begin
      Result := FullPath;
   end;
end;

function ParseScheduleTime(const AText: string; out ATime: TTime): Boolean;
var
   EncodedTime : TDateTime;
   Hour        : Integer;
   Minute      : Integer;
begin
   Result := False;
   ATime := 0;
   if (Length(AText) <> 5) or (AText[3] <> ':') then begin
      Exit;
   end;
   if not TryStrToInt(Copy(AText, 1, 2), Hour) then begin
      Exit;
   end;
   if not TryStrToInt(Copy(AText, 4, 2), Minute) then begin
      Exit;
   end;
   if TryEncodeTime(Hour, Minute, 0, 0, EncodedTime) then begin
      ATime := EncodedTime;
      Result := True;
   end;
end;

function IsoWeekday(ADate: TDateTime): Integer;
begin
   Result := ((DayOfWeek(ADate) + 5) mod 7) + 1;
end;

procedure AppendDateTime(var AValues: TArray<TDateTime>; AValue: TDateTime);
var
   Index : Integer;
begin
   Index := Length(AValues);
   SetLength(AValues, Index + 1);
   AValues[Index] := AValue;
end;

function ContainsDateTime(const AValues: TArray<TDateTime>;
   AValue: TDateTime): Boolean;
var
   Index : Integer;
begin
   Result := False;
   for Index := Low(AValues) to High(AValues) do begin
      if AValues[Index] = AValue then begin
         Result := True;
         Exit;
      end;
   end;
end;

procedure CollectOccurrences(const ASchedule: TBackupSchedule;
   AFrom, ATo: TDateTime; out AFullOccurrences,
   AIncrementalOccurrences, ALogicalOccurrences: TArray<TDateTime>);
var
   DateCursor     : TDateTime;
   DayValue       : Integer;
   EndDate        : TDateTime;
   EndMonth       : Integer;
   EndYear        : Integer;
   FullTime       : TTime;
   IncrementalTime: TTime;
   LogicalTime    : TTime;
   MaxDay         : Integer;
   MonthCursor    : Integer;
   Occurrence     : TDateTime;
   StartDate      : TDateTime;
   YearCursor     : Integer;
begin
   SetLength(AFullOccurrences, 0);
   SetLength(AIncrementalOccurrences, 0);
   SetLength(ALogicalOccurrences, 0);
   if ATo <= AFrom then begin
      Exit;
   end;
   StartDate := DateOf(AFrom);
   EndDate := DateOf(ATo);
   FullTime := 0;
   IncrementalTime := 0;
   LogicalTime := 0;
   ParseScheduleTime(ASchedule.FullBackupTime, FullTime);
   ParseScheduleTime(ASchedule.IncrementalTime, IncrementalTime);
   ParseScheduleTime(ASchedule.LogicalTime, LogicalTime);

   if ASchedule.Active then begin
      DateCursor := StartDate;
      while DateCursor <= EndDate do begin
         if (ASchedule.FullBackupWeekday >= 1) and
            (ASchedule.FullBackupWeekday <= 7) and
            (IsoWeekday(DateCursor) = ASchedule.FullBackupWeekday) then begin
            Occurrence := DateCursor + FullTime;
            if (Occurrence > AFrom) and (Occurrence <= ATo) then begin
               AppendDateTime(AFullOccurrences, Occurrence);
            end;
         end;
         if ASchedule.IncrementalEnabled then begin
            Occurrence := DateCursor + IncrementalTime;
            if (Occurrence > AFrom) and (Occurrence <= ATo) then begin
               AppendDateTime(AIncrementalOccurrences, Occurrence);
            end;
         end;
         DateCursor := DateCursor + 1;
      end;
   end;

   if ASchedule.LogicalActive then begin
      if ASchedule.LogicalFrequency = lsfMonthly then begin
         YearCursor := YearOf(AFrom);
         MonthCursor := MonthOf(AFrom);
         EndYear := YearOf(ATo);
         EndMonth := MonthOf(ATo);
         while (YearCursor < EndYear) or
            ((YearCursor = EndYear) and (MonthCursor <= EndMonth)) do begin
            MaxDay := DaysInMonth(EncodeDate(YearCursor, MonthCursor, 1));
            DayValue := ASchedule.LogicalDayOfMonth;
            if DayValue < 1 then begin
               DayValue := 1;
            end;
            if DayValue > MaxDay then begin
               DayValue := MaxDay;
            end;
            Occurrence := EncodeDate(YearCursor, MonthCursor, DayValue) +
               LogicalTime;
            if (Occurrence > AFrom) and (Occurrence <= ATo) then begin
               AppendDateTime(ALogicalOccurrences, Occurrence);
            end;
            Inc(MonthCursor);
            if MonthCursor > 12 then begin
               MonthCursor := 1;
               Inc(YearCursor);
            end;
         end;
      end
      else begin
         DateCursor := StartDate;
         while DateCursor <= EndDate do begin
            if (ASchedule.LogicalWeekday >= 1) and
               (ASchedule.LogicalWeekday <= 7) and
               (IsoWeekday(DateCursor) = ASchedule.LogicalWeekday) then begin
               Occurrence := DateCursor + LogicalTime;
               if (Occurrence > AFrom) and (Occurrence <= ATo) then begin
                  AppendDateTime(ALogicalOccurrences, Occurrence);
               end;
            end;
            DateCursor := DateCursor + 1;
         end;
      end;
   end;
end;

constructor TBackupScheduler.Create(
   AConfigurationDatabase: TConfigurationDatabase;
   AUseMainThreadCallbacks: Boolean);
begin
   inherited Create;
   FConfigurationDatabase := AConfigurationDatabase;
   FUseMainThreadCallbacks := AUseMainThreadCallbacks;
   FStopping := False;
   FPendingJobs := TList<TBackupSchedulerJob>.Create;
   FCallbackQueue := TAsyncCallbackQueue.Create;
end;

destructor TBackupScheduler.Destroy;
begin
   FCallbackQueue.Free;
   FPendingJobs.Free;
   inherited Destroy;
end;

procedure TBackupScheduler.QueueCallback(
   const ACallback: TThreadProcedure);
begin
   if FUseMainThreadCallbacks then begin
      TThread.Queue(nil, ACallback);
   end
   else begin
      FCallbackQueue.Enqueue(ACallback);
   end;
end;

procedure TBackupScheduler.ProcessCallbacks;
begin
   if not FUseMainThreadCallbacks then begin
      FCallbackQueue.Process;
   end;
end;

procedure TBackupScheduler.AddPendingJob(ADatabaseId: Integer;
   AMethod: TBackupMethod; ALevel: Integer; AScheduledAt: TDateTime);
var
   Index : Integer;
   Job   : TBackupSchedulerJob;
begin
   for Index := 0 to FPendingJobs.Count - 1 do begin
      if (FPendingJobs[Index].DatabaseId = ADatabaseId) and
         (FPendingJobs[Index].Method = AMethod) and
         (FPendingJobs[Index].Level = ALevel) and
         (FPendingJobs[Index].ScheduledAt = AScheduledAt) then begin
         Exit;
      end;
   end;

   Job.DatabaseId := ADatabaseId;
   Job.Method := AMethod;
   Job.Level := ALevel;
   Job.ScheduledAt := AScheduledAt;
   Index := 0;
   while Index < FPendingJobs.Count do begin
      if (Job.ScheduledAt < FPendingJobs[Index].ScheduledAt) or
         ((Job.ScheduledAt = FPendingJobs[Index].ScheduledAt) and
          ((Ord(Job.Method) < Ord(FPendingJobs[Index].Method)) or
           ((Job.Method = FPendingJobs[Index].Method) and
            ((Job.Level < FPendingJobs[Index].Level) or
             ((Job.Level = FPendingJobs[Index].Level) and
              (Job.DatabaseId < FPendingJobs[Index].DatabaseId)))))) then begin
         Break;
      end;
      Inc(Index);
   end;
   FPendingJobs.Insert(Index, Job);
end;

procedure TBackupScheduler.LogMissedOccurrence(ADatabaseId: Integer;
   const ADatabaseName: string; AMethod: TBackupMethod; ALevel: Integer;
   AScheduledAt: TDateTime);
var
   MessageText : string;
begin
   if AMethod = bmGbak then begin
      MessageText := 'Copia l'#243'gica programada perdida: ';
   end
   else if ALevel = 0 then begin
      MessageText := 'Copia completa programada perdida: ';
   end
   else begin
      MessageText := 'Copia incremental programada perdida: ';
   end;
   MessageText := MessageText +
      FormatDateTime('dd/mm/yyyy hh:nn', AScheduledAt) + '.';
   FConfigurationDatabase.AddActivityLog(ADatabaseId, ADatabaseName,
      CActivitySeverityWarning, 'schedule', MessageText, '', 0);
end;

procedure TBackupScheduler.LogMissedOccurrences(
   const ADatabaseReference: TDatabaseReference;
   const ASchedule: TBackupSchedule; AFrom, ATo: TDateTime);
var
   FullOccurrences        : TArray<TDateTime>;
   IncrementalOccurrences : TArray<TDateTime>;
   Index                  : Integer;
   LogicalOccurrences     : TArray<TDateTime>;
begin
   CollectOccurrences(ASchedule, AFrom, ATo, FullOccurrences,
      IncrementalOccurrences, LogicalOccurrences);
   for Index := Low(FullOccurrences) to High(FullOccurrences) do begin
      LogMissedOccurrence(ADatabaseReference.DatabaseId,
         ADatabaseReference.DisplayName, bmNBackup, 0,
         FullOccurrences[Index]);
   end;
   for Index := Low(IncrementalOccurrences) to
      High(IncrementalOccurrences) do begin
      if ContainsDateTime(FullOccurrences, IncrementalOccurrences[Index]) then begin
         Continue;
      end;
      LogMissedOccurrence(ADatabaseReference.DatabaseId,
         ADatabaseReference.DisplayName, bmNBackup, 1,
         IncrementalOccurrences[Index]);
   end;
   for Index := Low(LogicalOccurrences) to High(LogicalOccurrences) do begin
      LogMissedOccurrence(ADatabaseReference.DatabaseId,
         ADatabaseReference.DisplayName, bmGbak, 0,
         LogicalOccurrences[Index]);
   end;
end;

procedure TBackupScheduler.LogScheduledSkip(ADatabaseId: Integer;
   const ADatabaseName: string; AMethod: TBackupMethod; ALevel: Integer;
   const AReason: string; ASeverity: string);
begin
   FConfigurationDatabase.AddActivityLog(ADatabaseId, ADatabaseName,
      ASeverity, 'schedule',
      'No se pudo ejecutar la copia ' + OperationName(AMethod, ALevel) +
      ' programada: ' + AReason, '', 0);
end;

procedure TBackupScheduler.Initialize;
var
   CurrentTime  : TDateTime;
   DatabaseRef  : TDatabaseReference;
   DatabaseRefs : TDatabaseReferences;
   Schedule     : TBackupSchedule;
   FromTime     : TDateTime;
   LastChecked  : TDateTime;
begin
   if FInitialized then begin
      Exit;
   end;
   FInitialized := True;
   CurrentTime := Now;

   if FConfigurationDatabase.GetSchedulerLastCheckedAt(LastChecked) and
      (LastChecked < CurrentTime) then begin
      DatabaseRefs := FConfigurationDatabase.GetDatabases;
      for DatabaseRef in DatabaseRefs do begin
         Schedule := FConfigurationDatabase.GetBackupSchedule(
            DatabaseRef.DatabaseId);
         if (not Schedule.Active) and (not Schedule.LogicalActive) then begin
            Continue;
         end;
         FromTime := LastChecked;
         if Schedule.UpdatedAt > FromTime then begin
            FromTime := Schedule.UpdatedAt;
         end;
         if FromTime < CurrentTime then begin
            LogMissedOccurrences(DatabaseRef, Schedule, FromTime, CurrentTime);
         end;
      end;
   end;

   FLastCheckedAt := CurrentTime;
   FConfigurationDatabase.SetSchedulerLastCheckedAt(CurrentTime);
end;

procedure TBackupScheduler.Check(ANow: TDateTime);
var
   DatabaseRef     : TDatabaseReference;
   DatabaseRefs    : TDatabaseReferences;
   FullOccurrences : TArray<TDateTime>;
   FromTime        : TDateTime;
   Index           : Integer;
   IncrementalOcc  : TArray<TDateTime>;
   LogicalOcc      : TArray<TDateTime>;
   Occurrence      : TDateTime;
   Schedule        : TBackupSchedule;
   GracePeriod     : TDateTime;
begin
   if not FInitialized then begin
      Initialize;
   end;
   if ANow <= FLastCheckedAt then begin
      Exit;
   end;
   GracePeriod := CSchedulerGraceMinutes / (24 * 60);
   DatabaseRefs := FConfigurationDatabase.GetDatabases;
   for DatabaseRef in DatabaseRefs do begin
      Schedule := FConfigurationDatabase.GetBackupSchedule(
         DatabaseRef.DatabaseId);
      if (not Schedule.Active) and (not Schedule.LogicalActive) then begin
         Continue;
      end;
      FromTime := FLastCheckedAt;
      if Schedule.UpdatedAt > FromTime then begin
         FromTime := Schedule.UpdatedAt;
      end;
      if FromTime >= ANow then begin
         Continue;
      end;
      CollectOccurrences(Schedule, FromTime, ANow, FullOccurrences,
         IncrementalOcc, LogicalOcc);

      for Index := Low(FullOccurrences) to High(FullOccurrences) do begin
         Occurrence := FullOccurrences[Index];
         if (ANow - Occurrence) > GracePeriod then begin
            LogMissedOccurrence(DatabaseRef.DatabaseId,
               DatabaseRef.DisplayName, bmNBackup, 0, Occurrence);
         end
         else begin
            AddPendingJob(DatabaseRef.DatabaseId, bmNBackup, 0, Occurrence);
         end;
      end;
      for Index := Low(IncrementalOcc) to High(IncrementalOcc) do begin
         Occurrence := IncrementalOcc[Index];
         if ContainsDateTime(FullOccurrences, Occurrence) then begin
            Continue;
         end;
         if (ANow - Occurrence) > GracePeriod then begin
            LogMissedOccurrence(DatabaseRef.DatabaseId,
               DatabaseRef.DisplayName, bmNBackup, 1, Occurrence);
         end
         else begin
            AddPendingJob(DatabaseRef.DatabaseId, bmNBackup, 1, Occurrence);
         end;
      end;
      for Index := Low(LogicalOcc) to High(LogicalOcc) do begin
         Occurrence := LogicalOcc[Index];
         if (ANow - Occurrence) > GracePeriod then begin
            LogMissedOccurrence(DatabaseRef.DatabaseId,
               DatabaseRef.DisplayName, bmGbak, 0, Occurrence);
         end
         else begin
            AddPendingJob(DatabaseRef.DatabaseId, bmGbak, 0, Occurrence);
         end;
      end;
   end;

   FLastCheckedAt := ANow;
   FConfigurationDatabase.SetSchedulerLastCheckedAt(ANow);
end;

function TBackupScheduler.HasPendingJobs: Boolean;
begin
   Result := FPendingJobs.Count > 0;
end;

function TBackupScheduler.IsRunning: Boolean;
begin
   Result := FRunning;
end;

function TBackupScheduler.TryStartJob(
   const AJob: TBackupSchedulerJob): Boolean;
var
   BaseRun           : TBackupRunReference;
   BaseRunId         : Integer;
   Credential        : TFirebirdCredential;
   CredentialError   : string;
   DatabaseReference : TDatabaseReference;
   Destination       : string;
   DestinationError  : string;
   EnvironmentStatus : TFirebirdEnvironmentStatus;
   JobDatabaseId     : Integer;
   JobDatabaseName   : string;
   JobDestination    : string;
   JobLevel          : Integer;
   JobRequest        : TNBackupRequest;
   JobToolPath       : string;
   NbackupPath       : string;
   Request           : TNBackupRequest;
   Schedule          : TBackupSchedule;
   SourceSize        : Int64;
   Thread            : TThread;
   ToolPaths         : TToolPathSettings;
begin
   Result := False;
   if not FConfigurationDatabase.GetDatabaseById(AJob.DatabaseId,
      DatabaseReference) then begin
      Exit;
   end;
   Schedule := FConfigurationDatabase.GetBackupSchedule(AJob.DatabaseId);
   if AJob.Method = bmGbak then begin
      Result := TryStartLogicalJob(AJob, DatabaseReference);
      Exit;
   end;
   if not Schedule.Active then begin
      Exit;
   end;

   Destination := NormalizeDirectory(Schedule.DestinationPath);
   if (Destination = '') or (not TDirectory.Exists(Destination)) then begin
      LogScheduledSkip(AJob.DatabaseId, DatabaseReference.DisplayName,
         bmNBackup, AJob.Level, 'el directorio de destino no es v'#225'lido.',
         CActivitySeverityError);
      Exit;
   end;

   ToolPaths := FConfigurationDatabase.GetToolPaths;
   EnvironmentStatus := DetectFirebirdEnvironment(ToolPaths.GbakPath,
      ToolPaths.NbackupPath, ToolPaths.IsqlPath);
   if EnvironmentStatus.ServerState <> fssRunning then begin
      LogScheduledSkip(AJob.DatabaseId, DatabaseReference.DisplayName,
         bmNBackup, AJob.Level,
         'el servidor Firebird no est'#225' en ejecuci'#243'n.');
      Exit;
   end;
   if (not EnvironmentStatus.NbackupInstalled) or
      (EnvironmentStatus.NbackupPath = '') then begin
      LogScheduledSkip(AJob.DatabaseId, DatabaseReference.DisplayName,
         bmNBackup, AJob.Level, 'no se encontr'#243' nbackup.exe.');
      Exit;
   end;

   if not LoadFirebirdCredential(AJob.DatabaseId, Credential,
      CredentialError) then begin
      if CredentialError <> '' then begin
         LogScheduledSkip(AJob.DatabaseId, DatabaseReference.DisplayName,
            bmNBackup, AJob.Level, CredentialError);
      end
      else begin
         LogScheduledSkip(AJob.DatabaseId, DatabaseReference.DisplayName,
            bmNBackup, AJob.Level, 'no hay credenciales guardadas.');
      end;
      Exit;
   end;
   if not ValidateFirebirdCredential(Credential, CredentialError) then begin
      LogScheduledSkip(AJob.DatabaseId, DatabaseReference.DisplayName,
         bmNBackup, AJob.Level, CredentialError);
      Exit;
   end;

   BaseRunId := 0;
   if AJob.Level = 1 then begin
      if (not FConfigurationDatabase.GetLatestSuccessfulFullBackup(
         AJob.DatabaseId, BaseRun)) or
         (not FileExists(BaseRun.BackupFilePath)) or
         (not SameText(NormalizeDirectory(BaseRun.DestinationPath),
            Destination)) then begin
         LogScheduledSkip(AJob.DatabaseId, DatabaseReference.DisplayName,
            bmNBackup, AJob.Level,
            'no hay una copia completa previa v'#225'lida.');
         Exit;
      end;
      BaseRunId := BaseRun.RunId;
   end;

   if (not GetLocalFileSize(DatabaseReference.DatabasePath, SourceSize)) or
      (SourceSize <= 0) then begin
      LogScheduledSkip(AJob.DatabaseId, DatabaseReference.DisplayName,
         bmNBackup, AJob.Level,
         'no se pudo determinar el tama'#241'o de la base de datos para comprobar el espacio libre.',
         CActivitySeverityError);
      Exit;
   end;
   DestinationError := CheckDestinationReady(Destination, SourceSize);
   if DestinationError <> '' then begin
      LogScheduledSkip(AJob.DatabaseId, DatabaseReference.DisplayName,
         bmNBackup, AJob.Level, DestinationError, CActivitySeverityError);
      Exit;
   end;

   Request.DatabaseId := AJob.DatabaseId;
   Request.DatabaseName := DatabaseReference.DisplayName;
   Request.DatabasePath := DatabaseReference.DatabasePath;
   Request.DestinationPath := Destination;
   Request.Level := AJob.Level;
   Request.AuthType := Credential.AuthType;
   Request.UserName := Credential.UserName;
   Request.Password := Credential.Password;
   Request.PasswordFile := Credential.PasswordFile;

   if not TryBeginBackup(AJob.DatabaseId, bmNBackup, AJob.Level,
      DatabaseReference.DisplayName, DatabaseReference.DatabasePath) then begin
      LogScheduledSkip(AJob.DatabaseId, DatabaseReference.DisplayName,
         bmNBackup, AJob.Level,
         'la base de datos ya tiene otra operaci'#243'n en curso.');
      Exit;
   end;
   FRunning := True;
   NbackupPath := EnvironmentStatus.NbackupPath;
   JobDatabaseId := AJob.DatabaseId;
   JobDatabaseName := DatabaseReference.DisplayName;
   JobLevel := AJob.Level;
   JobDestination := Destination;
   JobRequest := Request;
   JobToolPath := NbackupPath;

   try
      Thread := TThread.CreateAnonymousThread(
         procedure
         var
            BackupResult : TNBackupResult;
            Callback     : TThreadProcedure;
            CleanupResult: TRetentionCleanupResult;
            Current      : TBackupSchedule;
            Diagnostics  : string;
            Outcome      : string;
         begin
            try
               BackupResult := RunNBackup(JobToolPath, JobRequest);
            except
               on E: Exception do begin
                  BackupResult := Default(TNBackupResult);
                  BackupResult.ExitCode := -1;
                  BackupResult.StartedAt := Now;
                  BackupResult.FinishedAt := BackupResult.StartedAt;
                  BackupResult.ErrorMessage := E.Message;
               end;
            end;

            Callback :=
               procedure
               begin
                  FRunning := False;
                  try
                     if BackupResult.Success then begin
                        Outcome := 'success';
                     end
                     else begin
                        Outcome := 'failed';
                     end;
                     Diagnostics := BuildNBackupDiagnostics(BackupResult);
                     FConfigurationDatabase.AddBackupRun(JobDatabaseId,
                        JobLevel, BaseRunId, JobDestination,
                        BackupResult.BackupFilePath, BackupResult.StartedAt,
                        BackupResult.FinishedAt, BackupResult.ExitCode,
                        Outcome, Diagnostics, bmNBackup);

                     if BackupResult.Success then begin
                        FConfigurationDatabase.AddActivityLog(JobDatabaseId,
                           JobDatabaseName, CActivitySeveritySuccess, 'backup',
                           'Copia ' + OperationName(bmNBackup, JobLevel) +
                           ' programada realizada correctamente.',
                           BackupResult.BackupFilePath, 0);
                     end
                     else begin
                        FConfigurationDatabase.AddActivityLog(JobDatabaseId,
                           JobDatabaseName, CActivitySeverityError, 'backup',
                           'La copia ' + OperationName(bmNBackup, JobLevel) +
                           ' programada ha fallado.', Diagnostics, 0);
                     end;

                     if BackupResult.Success and (JobLevel = 0) then begin
                        Current := FConfigurationDatabase.GetBackupSchedule(
                           JobDatabaseId);
                        CleanupResult := PerformRetentionCleanup(
                           FConfigurationDatabase, JobDatabaseId,
                           JobDestination, Current.RetentionChains, False);
                        LogRetentionCleanup(FConfigurationDatabase,
                           JobDatabaseId, JobDatabaseName, CleanupResult);
                        PruneRetiredBackupHistory(FConfigurationDatabase,
                           JobDatabaseId, Current.RetentionChains);
                     end;
                  finally
                     EndBackup(JobDatabaseId);
                  end;

                  StartPending;
               end;
               QueueCallback(Callback);
         end);
      Thread.Start;
      Result := True;
   except
      on E: Exception do begin
         FRunning := False;
         EndBackup(JobDatabaseId);
         LogScheduledSkip(JobDatabaseId, JobDatabaseName, bmNBackup, JobLevel,
            'no se pudo iniciar el proceso: ' + E.Message);
      end;
   end;
end;

function TBackupScheduler.TryStartLogicalJob(const AJob: TBackupSchedulerJob;
   const ADatabaseReference: TDatabaseReference): Boolean;
var
   Credential        : TFirebirdCredential;
   CredentialError   : string;
   Destination       : string;
   DestinationError  : string;
   EnvironmentStatus : TFirebirdEnvironmentStatus;
   GbakPath          : string;
   JobDatabaseId     : Integer;
   JobDatabaseName   : string;
   JobDestination    : string;
   JobRequest        : TGbakBackupRequest;
   Schedule          : TBackupSchedule;
   SourceSize        : Int64;
   Thread            : TThread;
   ToolPaths         : TToolPathSettings;
begin
   Result := False;
   Schedule := FConfigurationDatabase.GetBackupSchedule(AJob.DatabaseId);
   if not Schedule.LogicalActive then begin
      Exit;
   end;

   Destination := NormalizeDirectory(Schedule.LogicalDestination);
   if (Destination = '') or (not TDirectory.Exists(Destination)) then begin
      LogScheduledSkip(AJob.DatabaseId, ADatabaseReference.DisplayName,
         bmGbak, 0, 'el directorio de destino no es v'#225'lido.',
         CActivitySeverityError);
      Exit;
   end;

   ToolPaths := FConfigurationDatabase.GetToolPaths;
   EnvironmentStatus := DetectFirebirdEnvironment(ToolPaths.GbakPath,
      ToolPaths.NbackupPath, ToolPaths.IsqlPath);
   if EnvironmentStatus.ServerState <> fssRunning then begin
      LogScheduledSkip(AJob.DatabaseId, ADatabaseReference.DisplayName,
         bmGbak, 0, 'el servidor Firebird no est'#225' en ejecuci'#243'n.');
      Exit;
   end;
   if (not EnvironmentStatus.GbakInstalled) or
      (EnvironmentStatus.GbakPath = '') then begin
      LogScheduledSkip(AJob.DatabaseId, ADatabaseReference.DisplayName,
         bmGbak, 0, 'no se encontr'#243' gbak.exe.');
      Exit;
   end;

   if not LoadFirebirdCredential(AJob.DatabaseId, Credential,
      CredentialError) then begin
      if CredentialError <> '' then begin
         LogScheduledSkip(AJob.DatabaseId, ADatabaseReference.DisplayName,
            bmGbak, 0, CredentialError);
      end
      else begin
         LogScheduledSkip(AJob.DatabaseId, ADatabaseReference.DisplayName,
            bmGbak, 0, 'no hay credenciales guardadas.');
      end;
      Exit;
   end;
   if not ValidateFirebirdCredential(Credential, CredentialError) then begin
      LogScheduledSkip(AJob.DatabaseId, ADatabaseReference.DisplayName,
         bmGbak, 0, CredentialError);
      Exit;
   end;

   if (not GetLocalFileSize(ADatabaseReference.DatabasePath, SourceSize)) or
      (SourceSize <= 0) then begin
      LogScheduledSkip(AJob.DatabaseId, ADatabaseReference.DisplayName,
         bmGbak, 0,
         'no se pudo determinar el tama'#241'o de la base de datos para comprobar el espacio libre.',
         CActivitySeverityError);
      Exit;
   end;
   DestinationError := CheckDestinationReady(Destination, SourceSize);
   if DestinationError <> '' then begin
      LogScheduledSkip(AJob.DatabaseId, ADatabaseReference.DisplayName,
         bmGbak, 0, DestinationError, CActivitySeverityError);
      Exit;
   end;

   JobRequest := Default(TGbakBackupRequest);
   JobRequest.DatabaseId := AJob.DatabaseId;
   JobRequest.DatabaseName := ADatabaseReference.DisplayName;
   JobRequest.DatabasePath := ADatabaseReference.DatabasePath;
   JobRequest.DestinationPath := Destination;
   JobRequest.AuthType := Credential.AuthType;
   JobRequest.UserName := Credential.UserName;
   JobRequest.Password := Credential.Password;
   JobRequest.PasswordFile := Credential.PasswordFile;

   if not TryBeginBackup(AJob.DatabaseId, bmGbak, 0,
      ADatabaseReference.DisplayName, ADatabaseReference.DatabasePath) then begin
      LogScheduledSkip(AJob.DatabaseId, ADatabaseReference.DisplayName,
         bmGbak, 0, 'la base de datos ya tiene otra operaci'#243'n en curso.');
      Exit;
   end;

   FRunning := True;
   GbakPath := EnvironmentStatus.GbakPath;
   JobDatabaseId := AJob.DatabaseId;
   JobDatabaseName := ADatabaseReference.DisplayName;
   JobDestination := Destination;

   try
      Thread := TThread.CreateAnonymousThread(
         procedure
         var
            BackupResult : TGbakBackupResult;
            Callback     : TThreadProcedure;
            CleanupResult: TRetentionCleanupResult;
            Current      : TBackupSchedule;
            Diagnostics  : string;
            Outcome      : string;
         begin
            try
               BackupResult := RunGbakBackup(GbakPath, JobRequest);
            except
               on E: Exception do begin
                  BackupResult := Default(TGbakBackupResult);
                  BackupResult.ExitCode := -1;
                  BackupResult.StartedAt := Now;
                  BackupResult.FinishedAt := BackupResult.StartedAt;
                  BackupResult.ErrorMessage := E.Message;
               end;
            end;

            Callback :=
               procedure
               begin
                  FRunning := False;
                  try
                     if BackupResult.Success then begin
                        Outcome := 'success';
                     end
                     else begin
                        Outcome := 'failed';
                     end;
                     Diagnostics := BuildGbakBackupDiagnostics(BackupResult);
                     FConfigurationDatabase.AddBackupRun(JobDatabaseId,
                        0, 0, JobDestination, BackupResult.BackupFilePath,
                        BackupResult.StartedAt, BackupResult.FinishedAt,
                        BackupResult.ExitCode, Outcome, Diagnostics, bmGbak,
                        BackupResult.SourceSize, BackupResult.OutputSize);

                     if BackupResult.Success then begin
                        FConfigurationDatabase.AddActivityLog(JobDatabaseId,
                           JobDatabaseName, CActivitySeveritySuccess,
                           'logical',
                           'Copia l'#243'gica programada realizada correctamente.',
                           BackupResult.BackupFilePath, 0);
                        Current := FConfigurationDatabase.GetBackupSchedule(
                           JobDatabaseId);
                        CleanupResult := PerformLogicalRetentionCleanup(
                           FConfigurationDatabase, JobDatabaseId,
                           JobDestination, Current.LogicalRetention, False);
                        LogRetentionCleanup(FConfigurationDatabase,
                           JobDatabaseId, JobDatabaseName, CleanupResult,
                           bmGbak);
                        PruneRetiredLogicalHistory(FConfigurationDatabase,
                           JobDatabaseId, Current.LogicalRetention);
                     end
                     else begin
                        FConfigurationDatabase.AddActivityLog(JobDatabaseId,
                           JobDatabaseName, CActivitySeverityError,
                           'logical',
                           'La copia l'#243'gica programada ha fallado.',
                           Diagnostics, 0);
                     end;
                  finally
                     EndBackup(JobDatabaseId);
                  end;

                  StartPending;
               end;
               QueueCallback(Callback);
         end);
      Thread.Start;
      Result := True;
   except
      on E: Exception do begin
         FRunning := False;
         EndBackup(JobDatabaseId);
         LogScheduledSkip(JobDatabaseId, JobDatabaseName, bmGbak, 0,
            'no se pudo iniciar el proceso: ' + E.Message);
      end;
   end;
end;

procedure TBackupScheduler.StartPending;
var
   Job : TBackupSchedulerJob;
begin
   if FStopping or FRunning or IsAnyBackupRunning then begin
      Exit;
   end;
   while FPendingJobs.Count > 0 do begin
      Job := FPendingJobs[0];
      FPendingJobs.Delete(0);
      if TryStartJob(Job) then begin
         Exit;
      end;
   end;
end;

procedure TBackupScheduler.Stop;
begin
   FStopping := True;
end;

end.
