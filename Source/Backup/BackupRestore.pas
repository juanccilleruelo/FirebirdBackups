unit BackupRestore;

interface

uses
  AsyncCallbacks,
  ConfigurationDatabase,
  FirebirdCredentials,
  System.Classes;

type
  TBackupRestoreResult = record
    Success              : Boolean;
    DatabaseId           : Integer;
    DatabaseName         : string;
    BackupMethod         : TBackupMethod;
    SelectedRunId        : Integer;
    SelectedLevel        : Integer;
    FullRunId            : Integer;
    SelectedStartedAt    : TDateTime;
    FullStartedAt        : TDateTime;
    RestoreDirectory     : string;
    RestoredDatabasePath : string;
    BackupFilePaths      : TArray<string>;
    StartedAt            : TDateTime;
    FinishedAt           : TDateTime;
    ExitCode             : Integer;
    ErrorMessage         : string;
    Diagnostics          : string;
  end;

  TBackupVerificationScheduler = class
  private
    FCallbackQueue          : TAsyncCallbackQueue;
    FConfigurationDatabase : TConfigurationDatabase;
    FRunning              : Boolean;
    FUseMainThreadCallbacks: Boolean;
    function IsDue(ADatabaseId: Integer; ANow: TDateTime): Boolean;
    procedure LogWarning(const ADatabaseReference: TDatabaseReference;
      const AMessage: string);
    procedure QueueCallback(const ACallback: TThreadProcedure);
    procedure StartVerification(
      const ADatabaseReference: TDatabaseReference);
  public
    constructor Create(AConfigurationDatabase: TConfigurationDatabase;
      AUseMainThreadCallbacks: Boolean = True);
    destructor Destroy; override;
    function IsRunning: Boolean;
    procedure Check(ANow: TDateTime);
    procedure ProcessCallbacks;
  end;

function RestoreBackupRun(AConfigurationDatabase: TConfigurationDatabase;
   ADatabaseId, ARunId: Integer;
   const ARestoreDirectory: string): TBackupRestoreResult;
function EstimateRestoreBytes(AConfigurationDatabase: TConfigurationDatabase;
   ADatabaseId, ARunId: Integer): Int64;

implementation

uses
   BackupRuntime,
   ExternalTool,
   FirebirdServerDetection,
   GbakExecutor,
   NBackupExecutor,
   System.IOUtils,
   System.StrUtils,
   System.SysUtils;

const
   CVerificationCategory = 'verify';
   CVerificationIntervalDays = 7;

type
   TRestorePlan = record
      DatabaseId           : Integer;
      DatabaseName         : string;
      BackupMethod         : TBackupMethod;
      SelectedRunId        : Integer;
      SelectedLevel        : Integer;
      FullRunId            : Integer;
      SelectedStartedAt    : TDateTime;
      FullStartedAt        : TDateTime;
      RestoreDirectory     : string;
      RestoredDatabasePath : string;
      BackupFiles          : TArray<string>;
      SourceSize           : Int64;
   end;

   TVerificationWork = record
      Restore          : TBackupRestoreResult;
      Success          : Boolean;
      ErrorMessage     : string;
      ValidationOutput : string;
      CleanupFailed    : Boolean;
   end;

   TVerificationTask = record
      Plan          : TRestorePlan;
      EstimatedBytes: Int64;
      TempDirectory : string;
   end;

   TVerificationOutcome = record
      Plan          : TRestorePlan;
      Work          : TVerificationWork;
      TempDirectory : string;
   end;

procedure AppendDetailLine(var AText: string; const ALine: string);
begin
   if AText <> '' then begin
      AText := AText + sLineBreak;
   end;
   AText := AText + ALine;
end;

function NormalizeDirectoryPath(const APath: string;
   out ANormalizedPath: string): Boolean;
var
   FullPath : string;
begin
   Result := False;
   ANormalizedPath := '';
   if Trim(APath) = '' then begin
      Exit;
   end;
   try
      FullPath := TPath.GetFullPath(APath);
   except
      Exit;
   end;
   if (Length(FullPath) > 3) and (FullPath[Length(FullPath)] = PathDelim) then begin
      ANormalizedPath := Copy(FullPath, 1, Length(FullPath) - 1);
   end
   else begin
      ANormalizedPath := FullPath;
   end;
   Result := TDirectory.Exists(ANormalizedPath);
end;

function BuildRestoreDatabasePath(const ADatabaseName, ADatabasePath,
   ARestoreDirectory: string; ADatabaseId, AFullRunId, ASelectedRunId,
   ASelectedLevel: Integer; AMethod: TBackupMethod;
   AStartedAt: TDateTime): string;
var
   BaseName  : string;
   Candidate : string;
   Counter   : Integer;
   FileName  : string;
   RunPart   : string;
   Timestamp : string;
begin
   BaseName := SafeFileNamePart(ADatabaseName);
   if Trim(ADatabaseName) = '' then begin
      BaseName := SafeFileNamePart(
         TPath.GetFileNameWithoutExtension(ADatabasePath));
   end;
   if AMethod = bmGbak then begin
      RunPart := 'L' + IntToStr(ASelectedRunId);
   end
   else if ASelectedLevel = 0 then begin
      RunPart := 'F' + IntToStr(AFullRunId);
   end
   else begin
      RunPart := 'F' + IntToStr(AFullRunId) + '_I' + IntToStr(ASelectedRunId);
   end;

   Timestamp := FormatDateTime('yyyymmdd_hhnnss', AStartedAt);
   Counter := 1;
   repeat
      if Counter = 1 then begin
         FileName := Format('%s_DB%d_RESTORE_%s_%s.fdb',
            [BaseName, ADatabaseId, RunPart, Timestamp]);
      end
      else begin
         FileName := Format('%s_DB%d_RESTORE_%s_%s_%d.fdb',
            [BaseName, ADatabaseId, RunPart, Timestamp, Counter]);
      end;
      Candidate := TPath.Combine(ARestoreDirectory, FileName);
      Inc(Counter);
   until not FileExists(Candidate);

   Result := Candidate;
end;

function ResolveRestorePlan(AConfigurationDatabase: TConfigurationDatabase;
   const ADatabaseReference: TDatabaseReference; ADatabaseId, ARunId: Integer;
   const ARestoreDirectory: string; AStartedAt: TDateTime;
   out APlan: TRestorePlan; out AErrorMessage: string): Boolean;
var
   FullRun       : TBackupRunInfo;
   Index         : Integer;
   NormalizedDir : string;
   RunFound      : Boolean;
   Runs          : TBackupRunInfos;
   SelectedRun   : TBackupRunInfo;
begin
   Result := False;
   APlan := Default(TRestorePlan);
   AErrorMessage := '';

   Runs := AConfigurationDatabase.GetSuccessfulBackupRuns(ADatabaseId, True);
   SelectedRun := Default(TBackupRunInfo);
   RunFound := False;
   for Index := Low(Runs) to High(Runs) do begin
      if Runs[Index].RunId = ARunId then begin
         SelectedRun := Runs[Index];
         RunFound := True;
         Break;
      end;
   end;
   if not RunFound then begin
      AErrorMessage := 'No se encontr'#243' la copia seleccionada.';
      Exit;
   end;

   if SelectedRun.BackupMethod = bmGbak then begin
      FullRun := SelectedRun;
      if not FileExists(SelectedRun.BackupFilePath) then begin
         AErrorMessage := 'No existe el archivo de copia l'#243'gica: ' +
            SelectedRun.BackupFilePath;
         Exit;
      end;
      if TFile.GetSize(SelectedRun.BackupFilePath) = 0 then begin
         AErrorMessage := 'El archivo de copia l'#243'gica est'#225' vac'#237'o: ' +
            SelectedRun.BackupFilePath;
         Exit;
      end;
   end
   else begin
      if SelectedRun.BackupLevel = 0 then begin
         FullRun := SelectedRun;
      end
      else if SelectedRun.BackupLevel = 1 then begin
         if SelectedRun.ChainBaseRunId <= 0 then begin
            AErrorMessage := 'La copia incremental no tiene una completa base.';
            Exit;
         end;
         FullRun := Default(TBackupRunInfo);
         for Index := Low(Runs) to High(Runs) do begin
            if Runs[Index].RunId = SelectedRun.ChainBaseRunId then begin
               FullRun := Runs[Index];
               Break;
            end;
         end;
         if (FullRun.RunId <= 0) or (FullRun.BackupLevel <> 0) or
            (FullRun.BackupMethod <> bmNBackup) then begin
            AErrorMessage :=
               'No se encontr'#243' la copia completa base de esta incremental.';
            Exit;
         end;
      end
      else begin
         AErrorMessage := 'Tipo de copia no v'#225'lido.';
         Exit;
      end;

      if not FileExists(FullRun.BackupFilePath) then begin
         AErrorMessage := 'No existe el archivo de copia completa: ' +
            FullRun.BackupFilePath;
         Exit;
      end;
      if TFile.GetSize(FullRun.BackupFilePath) = 0 then begin
         AErrorMessage := 'El archivo de copia completa est'#225' vac'#237'o: ' +
            FullRun.BackupFilePath;
         Exit;
      end;
      if (SelectedRun.RunId <> FullRun.RunId) and
         (not FileExists(SelectedRun.BackupFilePath)) then begin
         AErrorMessage := 'No existe el archivo de copia incremental: ' +
            SelectedRun.BackupFilePath;
         Exit;
      end;
      if (SelectedRun.RunId <> FullRun.RunId) and
         (TFile.GetSize(SelectedRun.BackupFilePath) = 0) then begin
         AErrorMessage := 'El archivo de copia incremental est'#225' vac'#237'o: ' +
            SelectedRun.BackupFilePath;
         Exit;
      end;
   end;

   if not NormalizeDirectoryPath(ARestoreDirectory, NormalizedDir) then begin
      AErrorMessage :=
         'El directorio de restauraci'#243'n no existe o no es v'#225'lido.';
      Exit;
   end;

   SetLength(APlan.BackupFiles, 0);
   if SelectedRun.BackupMethod = bmGbak then begin
      SetLength(APlan.BackupFiles, 1);
      APlan.BackupFiles[0] := SelectedRun.BackupFilePath;
      APlan.SourceSize := SelectedRun.SourceSize;
      if APlan.SourceSize <= 0 then begin
         APlan.SourceSize := TFile.GetSize(SelectedRun.BackupFilePath);
      end;
   end
   else if SelectedRun.RunId = FullRun.RunId then begin
      SetLength(APlan.BackupFiles, 1);
      APlan.BackupFiles[0] := SelectedRun.BackupFilePath;
   end
   else begin
      SetLength(APlan.BackupFiles, 2);
      APlan.BackupFiles[0] := FullRun.BackupFilePath;
      APlan.BackupFiles[1] := SelectedRun.BackupFilePath;
   end;

   APlan.DatabaseId := ADatabaseId;
   APlan.DatabaseName := ADatabaseReference.DisplayName;
   APlan.BackupMethod := SelectedRun.BackupMethod;
   APlan.SelectedRunId := SelectedRun.RunId;
   APlan.SelectedLevel := SelectedRun.BackupLevel;
   APlan.FullRunId := FullRun.RunId;
   APlan.SelectedStartedAt := SelectedRun.StartedAt;
   APlan.FullStartedAt := FullRun.StartedAt;
   APlan.RestoreDirectory := NormalizedDir;
   APlan.RestoredDatabasePath := BuildRestoreDatabasePath(
      ADatabaseReference.DisplayName, ADatabaseReference.DatabasePath,
      NormalizedDir, ADatabaseId, FullRun.RunId, SelectedRun.RunId,
      SelectedRun.BackupLevel, SelectedRun.BackupMethod, AStartedAt);
   Result := True;
end;

function ExecuteRestorePlan(const APlan: TRestorePlan;
   const ANbackupPath, AGbakPath: string;
   const ACredential: TFirebirdCredential): TBackupRestoreResult;
var
   BackupFileSize   : Int64;
   DestinationError : string;
   GbakRequest      : TGbakRestoreRequest;
   GbakResult       : TGbakRestoreResult;
   Index            : Integer;
   NBackupResult    : TNBackupRestoreResult;
   RequiredBytes    : Int64;
begin
   Result := Default(TBackupRestoreResult);
   Result.DatabaseId := APlan.DatabaseId;
   Result.DatabaseName := APlan.DatabaseName;
   Result.BackupMethod := APlan.BackupMethod;
   Result.SelectedRunId := APlan.SelectedRunId;
   Result.SelectedLevel := APlan.SelectedLevel;
   Result.FullRunId := APlan.FullRunId;
   Result.SelectedStartedAt := APlan.SelectedStartedAt;
   Result.FullStartedAt := APlan.FullStartedAt;
   Result.RestoreDirectory := APlan.RestoreDirectory;
   Result.RestoredDatabasePath := APlan.RestoredDatabasePath;
   Result.BackupFilePaths := APlan.BackupFiles;
   Result.StartedAt := Now;
   Result.FinishedAt := Result.StartedAt;
   Result.ExitCode := -1;

   if FileExists(APlan.RestoredDatabasePath) then begin
      Result.ErrorMessage := 'El archivo de destino ya existe.';
      Exit;
   end;

   if APlan.BackupMethod = bmGbak then begin
      RequiredBytes := APlan.SourceSize;
      if RequiredBytes <= 0 then begin
         if not GetLocalFileSize(APlan.BackupFiles[0], RequiredBytes) or
            (RequiredBytes <= 0) then begin
            Result.ErrorMessage :=
               'No se pudo determinar el tama'#241'o de la base a restaurar.';
            Exit;
         end;
      end;
   end
   else begin
      RequiredBytes := 0;
      for Index := Low(APlan.BackupFiles) to High(APlan.BackupFiles) do begin
         if not GetLocalFileSize(APlan.BackupFiles[Index], BackupFileSize) or
            (BackupFileSize <= 0) then begin
            Result.ErrorMessage :=
               'No se pudo determinar el tama'#241'o del archivo de copia: ' +
               APlan.BackupFiles[Index];
            Exit;
         end;
         Inc(RequiredBytes, BackupFileSize);
      end;
   end;
   DestinationError := CheckDestinationReady(APlan.RestoreDirectory,
      RequiredBytes);
   if DestinationError <> '' then begin
      Result.ErrorMessage := DestinationError;
      Exit;
   end;

   if APlan.BackupMethod = bmGbak then begin
      if AGbakPath = '' then begin
         Result.ErrorMessage :=
            'No se encontr'#243' gbak.exe en la instalaci'#243'n local de Firebird.';
         Exit;
      end;
      GbakRequest := Default(TGbakRestoreRequest);
      GbakRequest.BackupFilePath := APlan.BackupFiles[0];
      GbakRequest.RestoredDatabasePath := APlan.RestoredDatabasePath;
      GbakRequest.AuthType := ACredential.AuthType;
      GbakRequest.UserName := ACredential.UserName;
      GbakRequest.Password := ACredential.Password;
      GbakRequest.PasswordFile := ACredential.PasswordFile;
      GbakResult := RunGbakRestore(AGbakPath, GbakRequest);
      Result.StartedAt := GbakResult.StartedAt;
      Result.FinishedAt := GbakResult.FinishedAt;
      Result.ExitCode := GbakResult.ExitCode;
      Result.Success := GbakResult.Success;
      Result.ErrorMessage := GbakResult.ErrorMessage;
      Result.Diagnostics := BuildGbakRestoreDiagnostics(GbakResult);
   end
   else begin
      if ANbackupPath = '' then begin
         Result.ErrorMessage :=
            'No se encontr'#243' nbackup.exe en la instalaci'#243'n local de Firebird.';
         Exit;
      end;
      NBackupResult := RunNBackupRestore(ANbackupPath,
         APlan.RestoredDatabasePath, APlan.BackupFiles);
      Result.StartedAt := NBackupResult.StartedAt;
      Result.FinishedAt := NBackupResult.FinishedAt;
      Result.ExitCode := NBackupResult.ExitCode;
      Result.Success := NBackupResult.Success;
      Result.ErrorMessage := NBackupResult.ErrorMessage;
      Result.Diagnostics := BuildNBackupRestoreDiagnostics(NBackupResult);
   end;

   if not Result.Success and FileExists(Result.RestoredDatabasePath) then begin
      try
         TFile.Delete(Result.RestoredDatabasePath);
      except
         on E: Exception do begin
            if Result.ErrorMessage <> '' then begin
               Result.ErrorMessage := Result.ErrorMessage + ' ';
            end;
            Result.ErrorMessage := Result.ErrorMessage +
               'No se pudo eliminar el archivo parcial: ' + E.Message;
         end;
      end;
   end;
end;

function EstimateRestoreBytes(AConfigurationDatabase: TConfigurationDatabase;
   ADatabaseId, ARunId: Integer): Int64;
var
   BaseRun      : TBackupRunInfo;
   BaseRunFound : Boolean;
   Index        : Integer;
   Run          : TBackupRunInfo;
   RunFound     : Boolean;
   Runs         : TBackupRunInfos;
   Size         : Int64;
begin
   Result := 0;
   BaseRunFound := False;
   RunFound := False;
   Run := Default(TBackupRunInfo);
   BaseRun := Default(TBackupRunInfo);
   Runs := AConfigurationDatabase.GetSuccessfulBackupRuns(ADatabaseId, True);
   for Index := Low(Runs) to High(Runs) do begin
      if Runs[Index].RunId = ARunId then begin
         Run := Runs[Index];
         RunFound := True;
         Break;
      end;
   end;
   if not RunFound then begin
      Exit;
   end;

   if Run.BackupMethod = bmGbak then begin
      Result := Run.SourceSize;
      if Result <= 0 then begin
         GetLocalFileSize(Run.BackupFilePath, Result);
      end;
      Exit;
   end;

   if Run.BackupLevel = 0 then begin
      GetLocalFileSize(Run.BackupFilePath, Result);
      Exit;
   end;

   for Index := Low(Runs) to High(Runs) do begin
      if Runs[Index].RunId = Run.ChainBaseRunId then begin
         BaseRun := Runs[Index];
         BaseRunFound := True;
         Break;
      end;
   end;
   if BaseRunFound then begin
      GetLocalFileSize(BaseRun.BackupFilePath, Size);
      Inc(Result, Size);
   end;
   GetLocalFileSize(Run.BackupFilePath, Size);
   Inc(Result, Size);
end;

function RestoreBackupRun(AConfigurationDatabase: TConfigurationDatabase;
   ADatabaseId, ARunId: Integer;
   const ARestoreDirectory: string): TBackupRestoreResult;
var
   Credential        : TFirebirdCredential;
   CredentialError   : string;
   DatabaseReference : TDatabaseReference;
   EnvironmentStatus : TFirebirdEnvironmentStatus;
   ErrorMessage      : string;
   Plan              : TRestorePlan;
   ToolPaths         : TToolPathSettings;
begin
   Result := Default(TBackupRestoreResult);
   Result.DatabaseId := ADatabaseId;
   Result.SelectedRunId := ARunId;
   Result.RestoreDirectory := ARestoreDirectory;

   if AConfigurationDatabase = nil then begin
      Result.ErrorMessage := 'No hay configuraci'#243'n disponible.';
      Exit;
   end;
   if not AConfigurationDatabase.GetDatabaseById(ADatabaseId,
      DatabaseReference) then begin
      Result.ErrorMessage := 'No se encontr'#243' la base de datos seleccionada.';
      Exit;
   end;
   Result.DatabaseName := DatabaseReference.DisplayName;

   ToolPaths := AConfigurationDatabase.GetToolPaths;
   EnvironmentStatus := DetectFirebirdEnvironment(ToolPaths.GbakPath,
      ToolPaths.NbackupPath, ToolPaths.IsqlPath);
   if not ResolveRestorePlan(AConfigurationDatabase, DatabaseReference,
      ADatabaseId, ARunId, ARestoreDirectory, Now, Plan, ErrorMessage) then begin
      Result.ErrorMessage := ErrorMessage;
      Exit;
   end;

   Credential := Default(TFirebirdCredential);
   if Plan.BackupMethod = bmGbak then begin
      if EnvironmentStatus.ServerState <> fssRunning then begin
         Result.ErrorMessage :=
            'El servidor Firebird no est'#225' en ejecuci'#243'n.';
         Exit;
      end;
      if (not EnvironmentStatus.GbakInstalled) or
         (EnvironmentStatus.GbakPath = '') then begin
         Result.ErrorMessage :=
            'No se encontr'#243' gbak.exe en la instalaci'#243'n local de Firebird.';
         Exit;
      end;
      if not LoadFirebirdCredential(ADatabaseId, Credential,
         CredentialError) then begin
         if CredentialError <> '' then begin
            Result.ErrorMessage := CredentialError;
         end
         else begin
            Result.ErrorMessage := 'No hay credenciales guardadas.';
         end;
         Exit;
      end;
      if not ValidateFirebirdCredential(Credential, CredentialError) then begin
         Result.ErrorMessage := CredentialError;
         Exit;
      end;
      Result := ExecuteRestorePlan(Plan, '', EnvironmentStatus.GbakPath,
         Credential);
   end
   else begin
      if (not EnvironmentStatus.NbackupInstalled) or
         (EnvironmentStatus.NbackupPath = '') then begin
         Result.ErrorMessage :=
            'No se encontr'#243' nbackup.exe en la instalaci'#243'n local de Firebird.';
         Exit;
      end;
      Result := ExecuteRestorePlan(Plan, EnvironmentStatus.NbackupPath, '',
         Credential);
   end;
end;

function CreateVerificationDirectory(ADatabaseId: Integer;
   out AErrorMessage: string): string;
var
   BaseName  : string;
   Candidate : string;
   Counter   : Integer;
   Index     : Integer;
   Roots     : TArray<string>;
begin
   Result := '';
   AErrorMessage := '';
   SetLength(Roots, 2);
   try
      Roots[0] := TPath.GetTempPath;
   except
      Roots[0] := '';
   end;
   Roots[1] := ExtractFilePath(ParamStr(0));
   for Index := Low(Roots) to High(Roots) do begin
      if Trim(Roots[Index]) = '' then begin
         Continue;
      end;
      try
         BaseName := TPath.Combine(Roots[Index],
            Format('FirebirdBackupsVerify_DB%d_%s',
               [ADatabaseId, FormatDateTime('yyyymmdd_hhnnss_zzz', Now)]));
         Counter := 1;
         Candidate := BaseName;
         while TDirectory.Exists(Candidate) do begin
            Inc(Counter);
            Candidate := BaseName + '_' + IntToStr(Counter);
         end;
         TDirectory.CreateDirectory(Candidate);
         Result := Candidate;
         AErrorMessage := '';
         Exit;
      except
         on E: Exception do begin
            if AErrorMessage <> '' then begin
               AErrorMessage := AErrorMessage + sLineBreak;
            end;
            AErrorMessage := AErrorMessage + E.Message;
         end;
      end;
   end;
end;

function CleanupDirectory(const ADirectory: string): Boolean;
begin
   if Trim(ADirectory) = '' then begin
      Result := True;
      Exit;
   end;
   try
      if TDirectory.Exists(ADirectory) then begin
         TDirectory.Delete(ADirectory, True);
      end;
      Result := not TDirectory.Exists(ADirectory);
   except
      Result := False;
   end;
end;

function VerificationPlanDetail(const APlan: TRestorePlan): string;
var
   Index : Integer;
begin
   Result := '';
   if APlan.BackupMethod = bmGbak then begin
      AppendDetailLine(Result, 'Copia l'#243'gica: ' +
         FormatDateTime('dd/mm/yyyy hh:nn', APlan.SelectedStartedAt) + '.');
   end
   else if APlan.SelectedLevel = 0 then begin
      AppendDetailLine(Result, 'Copia completa: ' +
         FormatDateTime('dd/mm/yyyy hh:nn', APlan.SelectedStartedAt) + '.');
   end
   else begin
      AppendDetailLine(Result, 'Copia completa base: ' +
         FormatDateTime('dd/mm/yyyy hh:nn', APlan.FullStartedAt) + '.');
      AppendDetailLine(Result, 'Copia incremental: ' +
         FormatDateTime('dd/mm/yyyy hh:nn', APlan.SelectedStartedAt) + '.');
   end;
   AppendDetailLine(Result, 'Archivos de copia:');
   for Index := Low(APlan.BackupFiles) to High(APlan.BackupFiles) do begin
      AppendDetailLine(Result, '  ' + APlan.BackupFiles[Index]);
   end;
end;

procedure LogVerificationResult(AConfigurationDatabase: TConfigurationDatabase;
   const ADatabaseReference: TDatabaseReference; const APlan: TRestorePlan;
   const AWork: TVerificationWork; const ATempDirectory: string);
var
   DetailText : string;
   MessageText: string;
   Severity   : string;
begin
   DetailText := VerificationPlanDetail(APlan);
   if AWork.Success then begin
      if APlan.BackupMethod = bmGbak then begin
         MessageText :=
            'Verificaci'#243'n de restauraci'#243'n correcta: copia l'#243'gica.';
      end
      else begin
         MessageText := 'Verificaci'#243'n de restauraci'#243'n correcta: copia ' +
            'completa' +
            IfThen(APlan.SelectedLevel <> 0, ' e incremental', '') + '.';
      end;
      AppendDetailLine(DetailText,
         'Se comprob'#243' que la base restaurada se abre con isql y que ' +
         'cada tabla de usuario se puede consultar.');
      AppendDetailLine(DetailText,
         'La base restaurada refleja los datos en la fecha de la copia, no ' +
         'los cambios posteriores.');
      AppendDetailLine(DetailText,
         'La base de datos original no ha sido modificada.');
      if AWork.CleanupFailed then begin
         Severity := CActivitySeverityWarning;
         AppendDetailLine(DetailText,
            'No se pudo eliminar la carpeta temporal: ' + ATempDirectory);
      end
      else begin
         Severity := CActivitySeveritySuccess;
         AppendDetailLine(DetailText, 'Carpeta temporal eliminada.');
      end;
   end
   else begin
      if APlan.BackupMethod = bmGbak then begin
         MessageText :=
            'La verificaci'#243'n de la copia l'#243'gica ha fallado.';
      end
      else begin
         MessageText := 'La verificaci'#243'n de restauraci'#243'n ha fallado.';
      end;
      Severity := CActivitySeverityError;
      if AWork.ErrorMessage <> '' then begin
         AppendDetailLine(DetailText, 'Error: ' + AWork.ErrorMessage);
      end;
      if AWork.Restore.ErrorMessage <> '' then begin
         AppendDetailLine(DetailText,
            'Error de restauraci'#243'n: ' + AWork.Restore.ErrorMessage);
      end;
      if AWork.Restore.Diagnostics <> '' then begin
         AppendDetailLine(DetailText,
            'Diagn'#243'stico: ' + AWork.Restore.Diagnostics);
      end;
      if AWork.ValidationOutput <> '' then begin
         AppendDetailLine(DetailText, 'Salida de isql: ' +
            AWork.ValidationOutput);
      end;
      if AWork.CleanupFailed then begin
         AppendDetailLine(DetailText,
            'No se pudo eliminar la carpeta temporal: ' + ATempDirectory);
      end
      else begin
         AppendDetailLine(DetailText, 'Carpeta temporal eliminada.');
      end;
   end;
   AConfigurationDatabase.AddActivityLog(ADatabaseReference.DatabaseId,
      ADatabaseReference.DisplayName, Severity, CVerificationCategory,
      MessageText, DetailText, 0);
end;

constructor TBackupVerificationScheduler.Create(
   AConfigurationDatabase: TConfigurationDatabase;
   AUseMainThreadCallbacks: Boolean);
begin
   inherited Create;
   FConfigurationDatabase := AConfigurationDatabase;
   FUseMainThreadCallbacks := AUseMainThreadCallbacks;
   FCallbackQueue := TAsyncCallbackQueue.Create;
end;

destructor TBackupVerificationScheduler.Destroy;
begin
   FCallbackQueue.Free;
   inherited Destroy;
end;

procedure TBackupVerificationScheduler.QueueCallback(
   const ACallback: TThreadProcedure);
begin
   if FUseMainThreadCallbacks then begin
      TThread.Queue(nil, ACallback);
   end
   else begin
      FCallbackQueue.Enqueue(ACallback);
   end;
end;

procedure TBackupVerificationScheduler.ProcessCallbacks;
begin
   if not FUseMainThreadCallbacks then begin
      FCallbackQueue.Process;
   end;
end;

function TBackupVerificationScheduler.IsDue(ADatabaseId: Integer;
   ANow: TDateTime): Boolean;
var
   LastVerification : TDateTime;
begin
   if not FConfigurationDatabase.GetLatestVerificationAt(ADatabaseId,
      LastVerification) then begin
      Result := True;
      Exit;
   end;
   Result := (ANow - LastVerification) >= CVerificationIntervalDays;
end;

function TBackupVerificationScheduler.IsRunning: Boolean;
begin
   Result := FRunning;
end;

procedure TBackupVerificationScheduler.LogWarning(
   const ADatabaseReference: TDatabaseReference; const AMessage: string);
begin
   FConfigurationDatabase.AddActivityLog(ADatabaseReference.DatabaseId,
      ADatabaseReference.DisplayName, CActivitySeverityWarning,
      CVerificationCategory,
      'No se pudo verificar la restauraci'#243'n: ' + AMessage, '', 0);
end;

procedure TBackupVerificationScheduler.Check(ANow: TDateTime);
var
   DatabaseReference : TDatabaseReference;
   DatabaseReferences: TDatabaseReferences;
begin
   if FRunning or IsAnyBackupRunning then begin
      Exit;
   end;
   DatabaseReferences := FConfigurationDatabase.GetDatabases;
   for DatabaseReference in DatabaseReferences do begin
      if not IsDue(DatabaseReference.DatabaseId, ANow) then begin
         Continue;
      end;
      StartVerification(DatabaseReference);
      if FRunning then begin
         Exit;
      end;
   end;
end;

procedure TBackupVerificationScheduler.StartVerification(
   const ADatabaseReference: TDatabaseReference);
var
   ActiveRuns       : TBackupRunInfos;
   AllRuns          : TBackupRunInfos;
   Credential       : TFirebirdCredential;
   CredentialError  : string;
   EnvironmentStatus: TFirebirdEnvironmentStatus;
   GbakPath         : string;
   HaveLogical      : Boolean;
   HavePhysical     : Boolean;
   Index            : Integer;
   IsqlPath         : string;
   LatestLogical    : TBackupRunInfo;
   LatestPhysical   : TBackupRunInfo;
   NbackupPath      : string;
   Outcomes         : TArray<TVerificationOutcome>;
   TaskCount        : Integer;
   Tasks            : TArray<TVerificationTask>;
   Thread           : TThread;
   ToolPaths        : TToolPathSettings;

   procedure AddTask(const ARun: TBackupRunInfo);
   var
      ErrorMessage : string;
      Plan         : TRestorePlan;
      TempDirectory: string;
   begin
      TempDirectory := CreateVerificationDirectory(
         ADatabaseReference.DatabaseId, ErrorMessage);
      if TempDirectory = '' then begin
         LogWarning(ADatabaseReference,
            'no se pudo crear la carpeta temporal de verificaci'#243'n' +
            IfThen(ErrorMessage <> '', ': ' + ErrorMessage, '.'));
         Exit;
      end;
      if not ResolveRestorePlan(FConfigurationDatabase, ADatabaseReference,
         ADatabaseReference.DatabaseId, ARun.RunId, TempDirectory, Now,
         Plan, ErrorMessage) then begin
         CleanupDirectory(TempDirectory);
         LogWarning(ADatabaseReference,
            'no se pudo preparar la restauraci'#243'n: ' + ErrorMessage);
         Exit;
      end;
      SetLength(Tasks, TaskCount + 1);
      Tasks[TaskCount].Plan := Plan;
      Tasks[TaskCount].EstimatedBytes := EstimateRestoreBytes(
         FConfigurationDatabase, ADatabaseReference.DatabaseId, ARun.RunId);
      Tasks[TaskCount].TempDirectory := TempDirectory;
      Inc(TaskCount);
   end;

begin
   AllRuns := FConfigurationDatabase.GetSuccessfulBackupRuns(
      ADatabaseReference.DatabaseId, True);
   if Length(AllRuns) = 0 then begin
      Exit;
   end;
   ActiveRuns := FConfigurationDatabase.GetSuccessfulBackupRuns(
      ADatabaseReference.DatabaseId, False);
   if Length(ActiveRuns) = 0 then begin
      LogWarning(ADatabaseReference,
         'no hay copias correctas activas para verificar.');
      Exit;
   end;

   HavePhysical := False;
   HaveLogical := False;
   LatestPhysical := Default(TBackupRunInfo);
   LatestLogical := Default(TBackupRunInfo);
   for Index := Low(ActiveRuns) to High(ActiveRuns) do begin
      if ActiveRuns[Index].BackupMethod = bmNBackup then begin
         LatestPhysical := ActiveRuns[Index];
         HavePhysical := True;
      end
      else begin
         LatestLogical := ActiveRuns[Index];
         HaveLogical := True;
      end;
   end;
   if (not HavePhysical) and (not HaveLogical) then begin
      LogWarning(ADatabaseReference,
         'no hay copias correctas activas para verificar.');
      Exit;
   end;

   if not LoadFirebirdCredential(ADatabaseReference.DatabaseId, Credential,
      CredentialError) then begin
      if CredentialError <> '' then begin
         LogWarning(ADatabaseReference, CredentialError);
      end
      else begin
         LogWarning(ADatabaseReference, 'no hay credenciales guardadas.');
      end;
      Exit;
   end;
   if not ValidateFirebirdCredential(Credential, CredentialError) then begin
      LogWarning(ADatabaseReference, CredentialError);
      Exit;
   end;

   ToolPaths := FConfigurationDatabase.GetToolPaths;
   EnvironmentStatus := DetectFirebirdEnvironment(ToolPaths.GbakPath,
      ToolPaths.NbackupPath, ToolPaths.IsqlPath);
   if EnvironmentStatus.ServerState <> fssRunning then begin
      LogWarning(ADatabaseReference,
         'el servidor Firebird no est'#225' en ejecuci'#243'n.');
      Exit;
   end;
   if (not EnvironmentStatus.IsqlInstalled) or
      (EnvironmentStatus.IsqlPath = '') then begin
      LogWarning(ADatabaseReference, 'no se encontr'#243' isql.exe.');
      Exit;
   end;
   if HavePhysical and
      ((not EnvironmentStatus.NbackupInstalled) or
       (EnvironmentStatus.NbackupPath = '')) then begin
      LogWarning(ADatabaseReference, 'no se encontr'#243' nbackup.exe.');
      HavePhysical := False;
   end;
   if HaveLogical and
      ((not EnvironmentStatus.GbakInstalled) or
       (EnvironmentStatus.GbakPath = '')) then begin
      LogWarning(ADatabaseReference, 'no se encontr'#243' gbak.exe.');
      HaveLogical := False;
   end;
   if (not HavePhysical) and (not HaveLogical) then begin
      Exit;
   end;

   SetLength(Tasks, 0);
   TaskCount := 0;
   if HavePhysical then begin
      AddTask(LatestPhysical);
   end;
   if HaveLogical then begin
      AddTask(LatestLogical);
   end;
   if TaskCount = 0 then begin
      Exit;
   end;

   IsqlPath := EnvironmentStatus.IsqlPath;
   NbackupPath := EnvironmentStatus.NbackupPath;
   GbakPath := EnvironmentStatus.GbakPath;
   SetLength(Outcomes, TaskCount);
   FRunning := True;
   try
      Thread := TThread.CreateAnonymousThread(
         procedure
         var
            Callback    : TThreadProcedure;
            CheckResult : TFirebirdConnectionCheckResult;
            CleanupOK   : Boolean;
            I           : Integer;
            OperationStarted: Boolean;
            Work        : TVerificationWork;
         begin
            for I := 0 to TaskCount - 1 do begin
               Work := Default(TVerificationWork);
               OperationStarted := TryBeginRestore(
                  ADatabaseReference.DatabaseId,
                  Tasks[I].Plan.BackupMethod,
                  ADatabaseReference.DisplayName,
                  Tasks[I].EstimatedBytes, bokVerificationRestore);
               try
                  if OperationStarted then begin
                     try
                        Work.Restore := ExecuteRestorePlan(Tasks[I].Plan,
                           NbackupPath, GbakPath, Credential);
                        if Work.Restore.Success then begin
                           CheckResult := CheckRestoredDatabase(IsqlPath,
                              Work.Restore.RestoredDatabasePath, Credential);
                           Work.Success := CheckResult.Success;
                           Work.ValidationOutput := CheckResult.Output;
                           Work.ErrorMessage := CheckResult.ErrorMessage;
                        end
                        else begin
                           Work.Success := False;
                           Work.ErrorMessage := Work.Restore.ErrorMessage;
                        end;
                     except
                        on E: Exception do begin
                           Work.Success := False;
                           Work.ErrorMessage := E.Message;
                        end;
                     end;
                  end
                  else begin
                     Work.Success := False;
                     Work.ErrorMessage :=
                        'Ya hay una operaci'#243'n en curso para esta base de datos.';
                  end;
                  CleanupOK := CleanupDirectory(Tasks[I].TempDirectory);
                  Work.CleanupFailed := not CleanupOK;
                  Outcomes[I].Plan := Tasks[I].Plan;
                  Outcomes[I].Work := Work;
                  Outcomes[I].TempDirectory := Tasks[I].TempDirectory;
               finally
                  if OperationStarted then begin
                     EndBackup(ADatabaseReference.DatabaseId);
                  end;
               end;
            end;
            Callback :=
               procedure
               var
                  K : Integer;
               begin
                  FRunning := False;
                  for K := 0 to High(Outcomes) do begin
                     LogVerificationResult(FConfigurationDatabase,
                        ADatabaseReference, Outcomes[K].Plan,
                        Outcomes[K].Work, Outcomes[K].TempDirectory);
                  end;
               end;
            QueueCallback(Callback);
         end);
      Thread.Start;
   except
      on E: Exception do begin
         FRunning := False;
         for Index := 0 to TaskCount - 1 do begin
            CleanupDirectory(Tasks[Index].TempDirectory);
         end;
         LogWarning(ADatabaseReference,
            'no se pudo iniciar la verificaci'#243'n: ' + E.Message);
      end;
   end;
end;
end.
