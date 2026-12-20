program FirebirdBackups;

uses
   System.SysUtils,
   Winapi.Windows,
   Vcl.Forms,
   Vcl.ComCtrls,
   Vcl.Dialogs,
   Vcl.ExtCtrls,
   Vcl.Menus,
   Vcl.StdCtrls,
   Vcl.ToolWin,
   FireDAC.DApt,
   FireDAC.Stan.Def,
   FireDac.Stan.Async,
   FireDAC.VCLUI.Wait,
   FirebirdServerDetection in 'Source\Firebird\FirebirdServerDetection.pas',
   FirebirdCredentials in 'Source\Firebird\FirebirdCredentials.pas',
   ExternalTool in 'Source\Backup\ExternalTool.pas',
   AsyncCallbacks in 'Source\Backup\AsyncCallbacks.pas',
   BackupService in 'Source\Backup\BackupService.pas',
   GbakExecutor in 'Source\Backup\GbakExecutor.pas',
   NBackupExecutor in 'Source\Backup\NBackupExecutor.pas',
   BackupRuntime in 'Source\Backup\BackupRuntime.pas',
   WindowsNotifications in 'Source\Backup\WindowsNotifications.pas',
   BackupAgeMonitor in 'Source\Backup\BackupAgeMonitor.pas',
   BackupRetention in 'Source\Backup\BackupRetention.pas',
   BackupRestore in 'Source\Backup\BackupRestore.pas',
   BackupScheduler in 'Source\Backup\BackupScheduler.pas',
   ConfigurationDatabase in 'Source\Data\ConfigurationDatabase.pas',
   Localization in 'Source\Localization.pas',
   LocalizationData in 'Source\LocalizationData.pas',
   ActivityLog in 'Source\Forms\ActivityLog.pas' {ActivityLogForm},
   About in 'Source\Forms\About.pas' {AboutForm},
   Credentials in 'Source\Forms\Credentials.pas' {CredentialsForm},
   Schedule in 'Source\Forms\Schedule.pas' {ScheduleForm},
   LogicalSchedule in 'Source\Forms\LogicalSchedule.pas' {LogicalScheduleForm},
   NotificationSettings in 'Source\Forms\NotificationSettings.pas'
      {NotificationSettingsForm},
   ToolPaths in 'Source\Forms\ToolPaths.pas' {ToolPathsForm},
   ServiceSettings in 'Source\Forms\ServiceSettings.pas'
      {ServiceSettingsForm},
   Main in 'Source\Forms\Main.pas' {MainForm};

{$R *.res}
{$R 'FirebirdBackupsIcon.res' 'FirebirdBackups.rc'}

var
   ConfigurationDatabase: TConfigurationDatabase;
   ExistingWindow       : HWND;
   GuiMutex             : THandle;

begin
   InitializeLanguage;
   if FindCmdLineSwitch('service', ['-', '/'], True) then begin
      if not RunBackupService then begin
         ExitCode := 1;
      end;
      Exit;
   end;
   if FindCmdLineSwitch('install-service', ['-', '/'], True) then begin
      ExitCode := RunInstallServiceCommand;
      Exit;
   end;
   if FindCmdLineSwitch('uninstall-service', ['-', '/'], True) then begin
      ExitCode := RunUninstallServiceCommand;
      Exit;
   end;

   SetLastError(0);
   GuiMutex := CreateMutex(nil, True, PChar('Local\FirebirdBackups.GUI'));
   if (GuiMutex <> 0) and (GetLastError = ERROR_ALREADY_EXISTS) then begin
      ExistingWindow := FindWindow('TMainForm', nil);
      if ExistingWindow <> 0 then begin
         if IsIconic(ExistingWindow) then begin
            ShowWindow(ExistingWindow, SW_RESTORE);
         end;
         SetForegroundWindow(ExistingWindow);
      end;
      CloseHandle(GuiMutex);
      Exit;
   end;

   Application.Initialize;
   InstallFormLocalization;
   Application.MainFormOnTaskbar := True;
   Application.Title := 'FirebirdBackups';
   ConfigurationDatabase := TConfigurationDatabase.Create;
   try
      ConfigurationDatabase.Initialize;
      Application.CreateForm(TMainForm, MainForm);
      MainForm.Configure(ConfigurationDatabase, True);
      Application.Run;
   finally
      ConfigurationDatabase.Free;
      if GuiMutex <> 0 then begin
         CloseHandle(GuiMutex);
      end;
   end;
end.
