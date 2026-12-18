unit BackupScheduler;

interface

uses
   ConfigurationDatabase,
   System.Generics.Collections;

type
  TBackupSchedulerJob = record
    DatabaseId : Integer;
    Level      : Integer;
    ScheduledAt: TDateTime;
  end;

  TBackupScheduler = class
  private
    FConfigurationDatabase: TConfigurationDatabase;
    FInitialized          : Boolean;
    FLastCheckedAt        : TDateTime;
    FPendingJobs          : TList<TBackupSchedulerJob>;
    FRunning              : Boolean;
    procedure AddPendingJob(ADatabaseId, ALevel: Integer;
      AScheduledAt: TDateTime);
    procedure LogMissedOccurrence(ADatabaseId: Integer;
      const ADatabaseName: string; ALevel: Integer;
      AScheduledAt: TDateTime);
    procedure LogMissedOccurrences(const ADatabaseReference: TDatabaseReference;
      const ASchedule: TBackupSchedule; AFrom, ATo: TDateTime);
    procedure LogScheduledSkip(ADatabaseId: Integer;
      const ADatabaseName: string; ALevel: Integer;
      const AReason: string; ASeverity: string = CActivitySeverityWarning);
    function TryStartJob(const AJob: TBackupSchedulerJob): Boolean;
  public
    procedure Check(ANow: TDateTime);
    constructor Create(AConfigurationDatabase: TConfigurationDatabase);
    destructor Destroy; override;
    function HasPendingJobs: Boolean;
    procedure Initialize;
    function IsRunning: Boolean;
    procedure StartPending;
  end;

implementation

uses
   BackupRetention,
   BackupRuntime,
   FirebirdCredentials,
   FirebirdServerDetection,
   NBackupExecutor,
   System.Classes,
   System.DateUtils,
   System.IOUtils,
   System.SysUtils;

const
   CSchedulerGraceMinutes = 5;

function OperationName(ALevel: Integer): string;
begin
   if ALevel = 0 then begin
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
   AIncrementalOccurrences: TArray<TDateTime>);
var
   DateCursor     : TDateTime;
   EndDate        : TDateTime;
   FullTime       : TTime;
   IncrementalTime: TTime;
   Occurrence     : TDateTime;
   StartDate      : TDateTime;
begin
   SetLength(AFullOccurrences, 0);
   SetLength(AIncrementalOccurrences, 0);
   if ATo <= AFrom then begin
      Exit;
   end;
   StartDate := DateOf(AFrom);
   EndDate := DateOf(ATo);
   FullTime := 0;
   IncrementalTime := 0;
   ParseScheduleTime(ASchedule.FullBackupTime, FullTime);
   ParseScheduleTime(ASchedule.IncrementalTime, IncrementalTime);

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

constructor TBackupScheduler.Create(
   AConfigurationDatabase: TConfigurationDatabase);
begin
   inherited Create;
   FConfigurationDatabase := AConfigurationDatabase;
   FPendingJobs := TList<TBackupSchedulerJob>.Create;
end;

destructor TBackupScheduler.Destroy;
begin
   FPendingJobs.Free;
   inherited Destroy;
end;

procedure TBackupScheduler.AddPendingJob(ADatabaseId, ALevel: Integer;
   AScheduledAt: TDateTime);
var
   Index : Integer;
   Job   : TBackupSchedulerJob;
begin
   for Index := 0 to FPendingJobs.Count - 1 do begin
      if (FPendingJobs[Index].DatabaseId = ADatabaseId) and
         (FPendingJobs[Index].Level = ALevel) and
         (FPendingJobs[Index].ScheduledAt = AScheduledAt) then begin
         Exit;
      end;
   end;

   Job.DatabaseId := ADatabaseId;
   Job.Level := ALevel;
   Job.ScheduledAt := AScheduledAt;
   Index := 0;
   while Index < FPendingJobs.Count do begin
      if (Job.ScheduledAt < FPendingJobs[Index].ScheduledAt) or
         ((Job.ScheduledAt = FPendingJobs[Index].ScheduledAt) and
          ((Job.Level < FPendingJobs[Index].Level) or
           ((Job.Level = FPendingJobs[Index].Level) and
            (Job.DatabaseId < FPendingJobs[Index].DatabaseId)))) then begin
         Break;
      end;
      Inc(Index);
   end;
   FPendingJobs.Insert(Index, Job);
end;

procedure TBackupScheduler.LogMissedOccurrence(ADatabaseId: Integer;
   const ADatabaseName: string; ALevel: Integer; AScheduledAt: TDateTime);
var
   MessageText : string;
begin
   if ALevel = 0 then begin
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
begin
   CollectOccurrences(ASchedule, AFrom, ATo, FullOccurrences,
      IncrementalOccurrences);
   for Index := Low(FullOccurrences) to High(FullOccurrences) do begin
      LogMissedOccurrence(ADatabaseReference.DatabaseId,
         ADatabaseReference.DisplayName, 0, FullOccurrences[Index]);
   end;
   for Index := Low(IncrementalOccurrences) to
      High(IncrementalOccurrences) do begin
      if ContainsDateTime(FullOccurrences, IncrementalOccurrences[Index]) then begin
         Continue;
      end;
      LogMissedOccurrence(ADatabaseReference.DatabaseId,
         ADatabaseReference.DisplayName, 1, IncrementalOccurrences[Index]);
   end;
end;

procedure TBackupScheduler.LogScheduledSkip(ADatabaseId: Integer;
   const ADatabaseName: string; ALevel: Integer; const AReason: string;
   ASeverity: string);
begin
   FConfigurationDatabase.AddActivityLog(ADatabaseId, ADatabaseName,
      ASeverity, 'schedule',
      'No se pudo ejecutar la copia ' + OperationName(ALevel) +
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
         if not Schedule.Active then begin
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
      if not Schedule.Active then begin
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
         IncrementalOcc);

      for Index := Low(FullOccurrences) to High(FullOccurrences) do begin
         Occurrence := FullOccurrences[Index];
         if (ANow - Occurrence) > GracePeriod then begin
            LogMissedOccurrence(DatabaseRef.DatabaseId,
               DatabaseRef.DisplayName, 0, Occurrence);
         end
         else begin
            AddPendingJob(DatabaseRef.DatabaseId, 0, Occurrence);
         end;
      end;
      for Index := Low(IncrementalOcc) to High(IncrementalOcc) do begin
         Occurrence := IncrementalOcc[Index];
         if ContainsDateTime(FullOccurrences, Occurrence) then begin
            Continue;
         end;
         if (ANow - Occurrence) > GracePeriod then begin
            LogMissedOccurrence(DatabaseRef.DatabaseId,
               DatabaseRef.DisplayName, 1, Occurrence);
         end
         else begin
            AddPendingJob(DatabaseRef.DatabaseId, 1, Occurrence);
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
begin
   Result := False;
   if not FConfigurationDatabase.GetDatabaseById(AJob.DatabaseId,
      DatabaseReference) then begin
      Exit;
   end;
   Schedule := FConfigurationDatabase.GetBackupSchedule(AJob.DatabaseId);
   if not Schedule.Active then begin
      Exit;
   end;

   Destination := NormalizeDirectory(Schedule.DestinationPath);
   if (Destination = '') or (not TDirectory.Exists(Destination)) then begin
      LogScheduledSkip(AJob.DatabaseId, DatabaseReference.DisplayName,
         AJob.Level, 'el directorio de destino no es v'#225'lido.',
         CActivitySeverityError);
      Exit;
   end;

   EnvironmentStatus := DetectFirebirdEnvironment;
   if EnvironmentStatus.ServerState <> fssRunning then begin
      LogScheduledSkip(AJob.DatabaseId, DatabaseReference.DisplayName,
         AJob.Level, 'el servidor Firebird no est'#225' en ejecuci'#243'n.');
      Exit;
   end;
   if (not EnvironmentStatus.NbackupInstalled) or
      (EnvironmentStatus.NbackupPath = '') then begin
      LogScheduledSkip(AJob.DatabaseId, DatabaseReference.DisplayName,
         AJob.Level, 'no se encontr'#243' nbackup.exe.');
      Exit;
   end;

   if not LoadFirebirdCredential(AJob.DatabaseId, Credential,
      CredentialError) then begin
      if CredentialError <> '' then begin
         LogScheduledSkip(AJob.DatabaseId, DatabaseReference.DisplayName,
            AJob.Level, CredentialError);
      end
      else begin
         LogScheduledSkip(AJob.DatabaseId, DatabaseReference.DisplayName,
            AJob.Level, 'no hay credenciales guardadas.');
      end;
      Exit;
   end;
   if not ValidateFirebirdCredential(Credential, CredentialError) then begin
      LogScheduledSkip(AJob.DatabaseId, DatabaseReference.DisplayName,
         AJob.Level, CredentialError);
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
            AJob.Level, 'no hay una copia completa previa v'#225'lida.');
         Exit;
      end;
      BaseRunId := BaseRun.RunId;
   end;

   if (not GetLocalFileSize(DatabaseReference.DatabasePath, SourceSize)) or
      (SourceSize <= 0) then begin
      LogScheduledSkip(AJob.DatabaseId, DatabaseReference.DisplayName,
         AJob.Level,
         'no se pudo determinar el tama'#241'o de la base de datos para comprobar el espacio libre.',
         CActivitySeverityError);
      Exit;
   end;
   DestinationError := CheckDestinationReady(Destination, SourceSize);
   if DestinationError <> '' then begin
      LogScheduledSkip(AJob.DatabaseId, DatabaseReference.DisplayName,
         AJob.Level, DestinationError, CActivitySeverityError);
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

   if not TryBeginBackup(AJob.DatabaseId, AJob.Level,
      DatabaseReference.DisplayName, DatabaseReference.DatabasePath) then begin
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
                        Outcome, Diagnostics);

                     if BackupResult.Success then begin
                        FConfigurationDatabase.AddActivityLog(JobDatabaseId,
                           JobDatabaseName, CActivitySeveritySuccess, 'backup',
                           'Copia ' + OperationName(JobLevel) +
                           ' programada realizada correctamente.',
                           BackupResult.BackupFilePath, 0);
                     end
                     else begin
                        FConfigurationDatabase.AddActivityLog(JobDatabaseId,
                           JobDatabaseName, CActivitySeverityError, 'backup',
                           'La copia ' + OperationName(JobLevel) +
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
            TThread.Queue(nil, Callback);
         end);
      Thread.Start;
      Result := True;
   except
      on E: Exception do begin
         FRunning := False;
         EndBackup(JobDatabaseId);
         LogScheduledSkip(JobDatabaseId, JobDatabaseName, JobLevel,
            'no se pudo iniciar el proceso: ' + E.Message);
      end;
   end;
end;

procedure TBackupScheduler.StartPending;
var
   Job : TBackupSchedulerJob;
begin
   if FRunning or IsAnyBackupRunning then begin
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

end.
