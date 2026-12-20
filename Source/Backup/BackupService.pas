unit BackupService;

interface

uses
  System.SysUtils;

type
  TBackupServiceState = (bssNotInstalled, bssStopped, bssStartPending,
    bssStopPending, bssRunning, bssPaused, bssContinuePending,
    bssPausePending, bssUnknown);

  TBackupServiceStatus = record
    Installed: Boolean;
    State    : TBackupServiceState;
  end;

const
  CBackupServiceName = 'FirebirdBackupsService';
  CBackupServiceDisplayName = 'FirebirdBackups Service';
  CBackupServiceDescription =
    'Ejecuta las copias programadas y las verificaciones de FirebirdBackups.';

function EnsureBackupService(out AErrorMessage: string): Boolean;
function QueryBackupService: TBackupServiceStatus;
function QueryWindowsService(
  const AServiceName: string): TBackupServiceStatus;
function RemoveBackupService(out AErrorMessage: string): Boolean;
function RunBackupService: Boolean;
function RunInstallServiceCommand: Integer;
function RunUninstallServiceCommand: Integer;
function ServiceStateText(const AStatus: TBackupServiceStatus): string;
function SyncBackupServiceCredentials(out AErrorMessage: string): Boolean;

implementation

uses
  BackupAgeMonitor,
  BackupRetention,
  BackupScheduler,
  BackupRestore,
  ConfigurationDatabase,
  FirebirdCredentials,
  Localization,
  Winapi.Windows,
  Winapi.WinSvc,
  Winapi.ShellAPI;

const
  CErrorServiceDoesNotExist = 1060;
  CErrorServiceAlreadyRunning = 1056;
  CErrorServiceMarkedForDelete = 1072;
  CErrorCancelledByUser = 1223;
  CServiceDeleteAccess = $00010000;
  CServiceLoopSeconds = 30;
  CServiceStopTimeoutMs = 120000;

var
  FServiceControlsAccepted: DWORD;
  FServiceCurrentState : DWORD;
  FServiceCheckPoint  : DWORD;
  FServiceStatusHandle: SERVICE_STATUS_HANDLE;
  FStopRequested      : Boolean;
  FStopEvent          : THandle;

function ServiceStateFromCode(ACode: DWORD): TBackupServiceState;
begin
   case ACode of
      SERVICE_STOPPED: Result := bssStopped;
      SERVICE_START_PENDING: Result := bssStartPending;
      SERVICE_STOP_PENDING: Result := bssStopPending;
      SERVICE_RUNNING: Result := bssRunning;
      SERVICE_PAUSED: Result := bssPaused;
      SERVICE_CONTINUE_PENDING: Result := bssContinuePending;
      SERVICE_PAUSE_PENDING: Result := bssPausePending;
   else
      Result := bssUnknown;
   end;
end;

function QueryWindowsService(
  const AServiceName: string): TBackupServiceStatus;
var
   Manager : SC_HANDLE;
   Service : SC_HANDLE;
   Status  : SERVICE_STATUS;
begin
   Result.Installed := False;
   Result.State := bssNotInstalled;
   Manager := OpenSCManager(nil, nil, SC_MANAGER_CONNECT);
   if Manager = 0 then begin
      Result.State := bssUnknown;
      Exit;
   end;
   Service := 0;
   try
      Service := OpenService(Manager, PChar(AServiceName),
         SERVICE_QUERY_STATUS);
      if Service = 0 then begin
         if GetLastError = CErrorServiceDoesNotExist then begin
            Result.State := bssNotInstalled;
         end
         else begin
            Result.State := bssUnknown;
         end;
         Exit;
      end;
      Result.Installed := True;
      if QueryServiceStatus(Service, Status) then begin
         Result.State := ServiceStateFromCode(Status.dwCurrentState);
      end
      else begin
         Result.State := bssUnknown;
      end;
   finally
      if Service <> 0 then begin
         CloseServiceHandle(Service);
      end;
      CloseServiceHandle(Manager);
   end;
end;

function QueryBackupService: TBackupServiceStatus;
begin
   Result := QueryWindowsService(CBackupServiceName);
end;

function ServiceStateText(const AStatus: TBackupServiceStatus): string;
begin
   if not AStatus.Installed then begin
      Result := Localize('No instalado');
      Exit;
   end;
   case AStatus.State of
      bssStopped: Result := Localize('Detenido');
      bssStartPending: Result := Localize('Inici'#225'ndose');
      bssStopPending: Result := Localize('Deteni'#233'ndose');
      bssRunning: Result := Localize('En ejecuci'#243'n');
      bssPaused: Result := Localize('Pausado');
      bssContinuePending: Result := Localize('Reanud'#225'ndose');
      bssPausePending: Result := Localize('Paus'#225'ndose');
   else
      Result := Localize('Estado desconocido');
   end;
end;

function WaitForServiceState(AService: SC_HANDLE; AState: DWORD;
   ATimeoutMs: DWORD): Boolean;
var
   Elapsed : DWORD;
   Status  : SERVICE_STATUS;
begin
   Result := False;
   Elapsed := 0;
   while Elapsed <= ATimeoutMs do begin
      if not QueryServiceStatus(AService, Status) then begin
         Exit;
      end;
      if Status.dwCurrentState = AState then begin
         Result := True;
         Exit;
      end;
      Sleep(100);
      Inc(Elapsed, 100);
   end;
end;

function SetServiceDescription(AService: SC_HANDLE): Boolean;
var
   Description : SERVICE_DESCRIPTIONW;
   Text        : string;
begin
   Text := Localize(CBackupServiceDescription);
   Description.lpDescription := PWideChar(Text);
   Result := ChangeServiceConfig2W(AService, SERVICE_CONFIG_DESCRIPTION,
      @Description);
end;

function SyncBackupServiceCredentials(out AErrorMessage: string): Boolean;
var
   Config       : TConfigurationDatabase;
   DatabaseRefs : TDatabaseReferences;
   ExportError  : string;
   Index        : Integer;
begin
   Result := False;
   AErrorMessage := '';
   Config := TConfigurationDatabase.Create;
   try
      try
         Config.Initialize;
      except
         on E: Exception do begin
            AErrorMessage :=
               'No se pudo abrir la configuraci'#243'n para el servicio: ' +
               E.Message;
            Exit;
         end;
      end;
      DatabaseRefs := Config.GetDatabases;
      for Index := Low(DatabaseRefs) to High(DatabaseRefs) do begin
         ExportError := '';
         if not ExportFirebirdCredentialToServiceStore(
            DatabaseRefs[Index].DatabaseId, ExportError) then begin
            if ExportError <> '' then begin
               AErrorMessage := ExportError;
               Exit;
            end;
         end;
      end;
      Result := True;
   finally
      Config.Free;
   end;
end;

procedure DeleteServiceCredentialFiles;
begin
   ClearFirebirdServiceCredentials;
end;

function StartServiceIfNeeded(AService: SC_HANDLE;
   out AErrorMessage: string): Boolean;
var
   ServiceArgs : LPCWSTR;
   ErrorCode : DWORD;
   Status    : SERVICE_STATUS;
begin
   Result := False;
   AErrorMessage := '';
   if not QueryServiceStatus(AService, Status) then begin
      AErrorMessage := 'No se pudo consultar el estado del servicio: ' +
         SysErrorMessage(GetLastError);
      Exit;
   end;
   if Status.dwCurrentState = SERVICE_RUNNING then begin
      Result := True;
      Exit;
   end;
   ServiceArgs := nil;
   if not StartService(AService, 0, ServiceArgs) then begin
      ErrorCode := GetLastError;
      if ErrorCode <> CErrorServiceAlreadyRunning then begin
         AErrorMessage := 'No se pudo iniciar el servicio: ' +
            SysErrorMessage(ErrorCode);
         Exit;
      end;
   end;
   if not WaitForServiceState(AService, SERVICE_RUNNING, 30000) then begin
      AErrorMessage := 'El servicio no alcanz'#243' el estado de ejecuci'#243'n.';
      Exit;
   end;
   Result := True;
end;

procedure RollbackBackupService(AService: SC_HANDLE);
var
   Status : SERVICE_STATUS;
begin
   try
      if QueryServiceStatus(AService, Status) and
         (Status.dwCurrentState <> SERVICE_STOPPED) then begin
         ControlService(AService, SERVICE_CONTROL_STOP, Status);
         WaitForServiceState(AService, SERVICE_STOPPED, 30000);
      end;
      DeleteService(AService);
      DeleteServiceCredentialFiles;
   except
      { Best effort rollback after a failed installation attempt. }
   end;
end;

function InstallBackupService(out AErrorMessage: string): Boolean;
var
   BinaryPath : string;
   ErrorCode  : DWORD;
   Manager    : SC_HANDLE;
   Service    : SC_HANDLE;
begin
   Result := False;
   AErrorMessage := '';
   Manager := OpenSCManager(nil, nil, SC_MANAGER_ALL_ACCESS);
   if Manager = 0 then begin
      AErrorMessage := 'No se pudo abrir el administrador de servicios: ' +
         SysErrorMessage(GetLastError);
      Exit;
   end;
   Service := 0;
   try
      BinaryPath := '"' + ParamStr(0) + '" -service';
      Service := OpenService(Manager, PChar(CBackupServiceName),
         SERVICE_CHANGE_CONFIG or SERVICE_START or SERVICE_QUERY_STATUS or
         SERVICE_STOP or CServiceDeleteAccess);
      if Service = 0 then begin
         ErrorCode := GetLastError;
         if ErrorCode <> CErrorServiceDoesNotExist then begin
            AErrorMessage := 'No se pudo abrir el servicio: ' +
               SysErrorMessage(ErrorCode);
            Exit;
         end;
         Service := CreateServiceW(Manager, PChar(CBackupServiceName),
            PChar(CBackupServiceDisplayName),
            SERVICE_CHANGE_CONFIG or SERVICE_START or SERVICE_QUERY_STATUS or
            SERVICE_STOP or CServiceDeleteAccess,
            SERVICE_WIN32_OWN_PROCESS, SERVICE_AUTO_START,
            SERVICE_ERROR_NORMAL, PChar(BinaryPath), nil, nil, nil, nil, nil);
         if Service = 0 then begin
            AErrorMessage := 'No se pudo crear el servicio: ' +
               SysErrorMessage(GetLastError);
            Exit;
         end;
      end
      else begin
         if not ChangeServiceConfigW(Service, SERVICE_WIN32_OWN_PROCESS,
            SERVICE_AUTO_START, SERVICE_ERROR_NORMAL, PChar(BinaryPath),
            nil, nil, nil, nil, nil, PChar(CBackupServiceDisplayName)) then begin
            AErrorMessage := 'No se pudo actualizar el servicio: ' +
               SysErrorMessage(GetLastError);
            Exit;
         end;
      end;
      SetServiceDescription(Service);
      if not StartServiceIfNeeded(Service, AErrorMessage) then begin
         Exit;
      end;
      Result := True;
   finally
      if (Service <> 0) and (not Result) then begin
         RollbackBackupService(Service);
      end;
      if Service <> 0 then begin
         CloseServiceHandle(Service);
      end;
      CloseServiceHandle(Manager);
   end;
end;

function UninstallBackupService(out AErrorMessage: string): Boolean;
var
   ErrorCode : DWORD;
   Manager   : SC_HANDLE;
   Service   : SC_HANDLE;
   Status    : SERVICE_STATUS;
begin
   Result := False;
   AErrorMessage := '';
   Manager := OpenSCManager(nil, nil, SC_MANAGER_ALL_ACCESS);
   if Manager = 0 then begin
      AErrorMessage := 'No se pudo abrir el administrador de servicios: ' +
         SysErrorMessage(GetLastError);
      Exit;
   end;
   Service := 0;
   try
      Service := OpenService(Manager, PChar(CBackupServiceName),
         SERVICE_STOP or SERVICE_QUERY_STATUS or CServiceDeleteAccess);
      if Service = 0 then begin
         ErrorCode := GetLastError;
         if ErrorCode = CErrorServiceDoesNotExist then begin
            DeleteServiceCredentialFiles;
            Result := True;
            Exit;
         end;
         AErrorMessage := 'No se pudo abrir el servicio: ' +
            SysErrorMessage(ErrorCode);
         Exit;
      end;
      if QueryServiceStatus(Service, Status) and
         (Status.dwCurrentState <> SERVICE_STOPPED) then begin
         ControlService(Service, SERVICE_CONTROL_STOP, Status);
         if not WaitForServiceState(Service, SERVICE_STOPPED,
            CServiceStopTimeoutMs) then begin
            AErrorMessage := 'El servicio no se detuvo a tiempo.';
            Exit;
         end;
      end;
      if not DeleteService(Service) then begin
         ErrorCode := GetLastError;
         if ErrorCode <> CErrorServiceMarkedForDelete then begin
            AErrorMessage := 'No se pudo eliminar el servicio: ' +
               SysErrorMessage(ErrorCode);
            Exit;
         end;
      end;
      DeleteServiceCredentialFiles;
      Result := True;
   finally
      if Service <> 0 then begin
         CloseServiceHandle(Service);
      end;
      CloseServiceHandle(Manager);
   end;
end;

function ShowServiceError(const AMessage: string): Boolean;
begin
   MessageBox(0, PChar(Localize(AMessage)), PChar('FirebirdBackups'),
      MB_OK or MB_ICONERROR);
   Result := False;
end;

function RunInstallServiceCommand: Integer;
var
   ErrorMessage : string;
begin
   if InstallBackupService(ErrorMessage) then begin
      Result := 0;
   end
   else begin
      ShowServiceError(ErrorMessage);
      Result := 1;
   end;
end;

function RunUninstallServiceCommand: Integer;
var
   ErrorMessage : string;
begin
   if UninstallBackupService(ErrorMessage) then begin
      Result := 0;
   end
   else begin
      ShowServiceError(ErrorMessage);
      Result := 1;
   end;
end;

function RunElevatedServiceCommand(const AParameters: string;
   out AErrorMessage: string): Boolean;
var
   ExePath  : string;
   ExitCode : DWORD;
   Info     : TShellExecuteInfo;
begin
   Result := False;
   AErrorMessage := '';
   ExePath := ParamStr(0);
   FillChar(Info, SizeOf(Info), 0);
   Info.cbSize := SizeOf(Info);
   Info.fMask := SEE_MASK_NOCLOSEPROCESS;
   Info.lpVerb := 'runas';
   Info.lpFile := PChar(ExePath);
   Info.lpParameters := PChar(AParameters);
   Info.nShow := SW_HIDE;
   if not ShellExecuteEx(@Info) then begin
      if GetLastError = CErrorCancelledByUser then begin
         AErrorMessage :=
            'La operaci'#243'n del servicio fue cancelada por el usuario.';
      end
      else begin
         AErrorMessage := 'No se pudo solicitar la elevaci'#243'n de permisos: ' +
            SysErrorMessage(GetLastError);
      end;
      Exit;
   end;
   try
      WaitForSingleObject(Info.hProcess, INFINITE);
      ExitCode := 1;
      if GetExitCodeProcess(Info.hProcess, ExitCode) and (ExitCode = 0) then begin
         Result := True;
      end
      else begin
         { The elevated helper reports the concrete error in its own dialog. }
         AErrorMessage := '';
      end;
   finally
      CloseHandle(Info.hProcess);
   end;
end;

function EnsureBackupService(out AErrorMessage: string): Boolean;
var
   Status : TBackupServiceStatus;
begin
   Result := False;
   AErrorMessage := '';
   Status := QueryBackupService;
   if Status.State = bssRunning then begin
      Result := True;
      Exit;
   end;
   if not SyncBackupServiceCredentials(AErrorMessage) then begin
      Exit;
   end;
   if not RunElevatedServiceCommand('-install-service', AErrorMessage) then begin
      Exit;
   end;
   Status := QueryBackupService;
   if Status.State <> bssRunning then begin
      AErrorMessage :=
         'El servicio se instal'#243', pero no est'#225' en ejecuci'#243'n.';
      Exit;
   end;
   Result := True;
end;

function RemoveBackupService(out AErrorMessage: string): Boolean;
var
   Status : TBackupServiceStatus;
begin
   Result := True;
   AErrorMessage := '';
   Status := QueryBackupService;
   if not Status.Installed then begin
      DeleteServiceCredentialFiles;
      Exit;
   end;
   if Status.State = bssStopped then begin
      if not RunElevatedServiceCommand('-uninstall-service',
         AErrorMessage) then begin
         Result := False;
      end;
      Exit;
   end;
   if not RunElevatedServiceCommand('-uninstall-service',
      AErrorMessage) then begin
      Result := False;
   end;
end;

procedure ReportServiceStatus(AState, AAccepted, AWaitHint: DWORD);
var
   Status : SERVICE_STATUS;
begin
   if FServiceStatusHandle = 0 then begin
      Exit;
   end;
   FillChar(Status, SizeOf(Status), 0);
   Status.dwServiceType := SERVICE_WIN32_OWN_PROCESS;
   Status.dwCurrentState := AState;
   Status.dwControlsAccepted := AAccepted;
   FServiceCurrentState := AState;
   FServiceControlsAccepted := AAccepted;
   Status.dwWin32ExitCode := 0;
   Status.dwServiceSpecificExitCode := 0;
   if (AState = SERVICE_START_PENDING) or
      (AState = SERVICE_STOP_PENDING) then begin
      Inc(FServiceCheckPoint);
      Status.dwCheckPoint := FServiceCheckPoint;
   end
   else begin
      FServiceCheckPoint := 0;
   end;
   Status.dwWaitHint := AWaitHint;
   SetServiceStatus(FServiceStatusHandle, Status);
end;

procedure ServiceControlHandler(AControl: DWORD); stdcall;
begin
   case AControl of
      SERVICE_CONTROL_STOP, SERVICE_CONTROL_SHUTDOWN:
         begin
            FStopRequested := True;
            if FStopEvent <> 0 then begin
               SetEvent(FStopEvent);
            end;
         end;
      SERVICE_CONTROL_INTERROGATE:
         begin
            if FServiceCurrentState <> 0 then begin
               ReportServiceStatus(FServiceCurrentState,
                  FServiceControlsAccepted, 0);
            end;
         end;
   end;
end;

procedure WaitForServiceOperations(Scheduler: TBackupScheduler;
   Verification: TBackupVerificationScheduler);
var
   NextReport : TDateTime;
begin
   NextReport := 0;
   while Scheduler.IsRunning or
      ((Verification <> nil) and Verification.IsRunning) do begin
      Scheduler.ProcessCallbacks;
      if Verification <> nil then begin
         Verification.ProcessCallbacks;
      end;
      if NextReport = 0 then begin
         ReportServiceStatus(SERVICE_STOP_PENDING, 0, 5000);
         NextReport := Now + (5 / SecsPerDay);
      end
      else if Now >= NextReport then begin
         ReportServiceStatus(SERVICE_STOP_PENDING, 0, 5000);
         NextReport := Now + (5 / SecsPerDay);
      end;
      Sleep(50);
   end;
end;

procedure ServiceMain(Argc: DWORD; Argv: PLPWSTR); stdcall;
var
   AgeMonitor   : TBackupAgeMonitor;
   Config       : TConfigurationDatabase;
   LastCheck    : TDateTime;
   Scheduler    : TBackupScheduler;
   Verification : TBackupVerificationScheduler;
begin
   FStopRequested := False;
   FStopEvent := CreateEvent(nil, True, False, nil);
   FServiceStatusHandle := RegisterServiceCtrlHandlerW(
      PChar(CBackupServiceName), @ServiceControlHandler);
   if FServiceStatusHandle = 0 then begin
      if FStopEvent <> 0 then begin
         CloseHandle(FStopEvent);
         FStopEvent := 0;
      end;
      Exit;
   end;
   ReportServiceStatus(SERVICE_START_PENDING, 0, 5000);
   Config := nil;
   Scheduler := nil;
   Verification := nil;
   AgeMonitor := nil;
   try
      try
         Config := TConfigurationDatabase.Create;
         Config.Initialize;
         SetServiceCredentialMirrorEnabled(True);
         PruneAllRetiredBackupHistory(Config);
         Scheduler := TBackupScheduler.Create(Config, False);
         Scheduler.Initialize;
         Verification := TBackupVerificationScheduler.Create(Config, False);
         AgeMonitor := TBackupAgeMonitor.Create(Config);
         AgeMonitor.UpdateSettings(Config.GetNotificationSettings);
         ReportServiceStatus(SERVICE_RUNNING,
            SERVICE_ACCEPT_STOP or SERVICE_ACCEPT_SHUTDOWN, 0);

         LastCheck := 0;
         while not FStopRequested do begin
            Scheduler.ProcessCallbacks;
            Verification.ProcessCallbacks;
            if (LastCheck = 0) or
               ((Now - LastCheck) * SecsPerDay >= CServiceLoopSeconds) then begin
               Scheduler.Check(Now);
               if not Verification.IsRunning then begin
                  Scheduler.StartPending;
               end;
               Verification.Check(Now);
               AgeMonitor.UpdateSettings(Config.GetNotificationSettings);
               AgeMonitor.Check(Now);
               LastCheck := Now;
            end;
            if FStopEvent <> 0 then begin
               WaitForSingleObject(FStopEvent, 100);
            end
            else begin
               Sleep(100);
            end;
         end;

         Scheduler.Stop;
         ReportServiceStatus(SERVICE_STOP_PENDING, 0, 5000);
         WaitForServiceOperations(Scheduler, Verification);
      except
         on E: Exception do begin
            if Config <> nil then begin
               try
                  Config.AddActivityLog(0, '', CActivitySeverityError,
                     'schedule',
                     'El servicio de Windows se detuvo por un error: ' +
                     E.Message, '', 0);
               except
                  { The configuration database itself may be unavailable. }
               end;
            end;
            if Scheduler <> nil then begin
               Scheduler.Stop;
               try
                  WaitForServiceOperations(Scheduler, Verification);
               except
                  { The service is already stopping; do not mask the error. }
               end;
            end;
         end;
      end;
   finally
      SetServiceCredentialMirrorEnabled(False);
      AgeMonitor.Free;
      Verification.Free;
      Scheduler.Free;
      Config.Free;
      if FStopEvent <> 0 then begin
         CloseHandle(FStopEvent);
         FStopEvent := 0;
      end;
      ReportServiceStatus(SERVICE_STOPPED, 0, 0);
      FServiceStatusHandle := 0;
   end;
end;

function RunBackupService: Boolean;
var
   ServiceName : string;
   Table       : array[0..1] of TServiceTableEntry;
begin
   ServiceName := CBackupServiceName;
   FillChar(Table, SizeOf(Table), 0);
   Table[0].lpServiceName := PChar(ServiceName);
   Table[0].lpServiceProc := @ServiceMain;
   Result := StartServiceCtrlDispatcher(@Table[0]) <> False;
end;

end.
