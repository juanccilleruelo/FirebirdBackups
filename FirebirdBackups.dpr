program FirebirdBackups;

uses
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
   GbakExecutor in 'Source\Backup\GbakExecutor.pas',
   NBackupExecutor in 'Source\Backup\NBackupExecutor.pas',
   BackupRuntime in 'Source\Backup\BackupRuntime.pas',
   WindowsNotifications in 'Source\Backup\WindowsNotifications.pas',
   BackupAgeMonitor in 'Source\Backup\BackupAgeMonitor.pas',
   BackupRetention in 'Source\Backup\BackupRetention.pas',
   BackupRestore in 'Source\Backup\BackupRestore.pas',
   BackupScheduler in 'Source\Backup\BackupScheduler.pas',
   ConfigurationDatabase in 'Source\Data\ConfigurationDatabase.pas',
   ActivityLog in 'Source\Forms\ActivityLog.pas' {ActivityLogForm},
   About in 'Source\Forms\About.pas' {AboutForm},
   Credentials in 'Source\Forms\Credentials.pas' {CredentialsForm},
   Schedule in 'Source\Forms\Schedule.pas' {ScheduleForm},
   LogicalSchedule in 'Source\Forms\LogicalSchedule.pas' {LogicalScheduleForm},
   NotificationSettings in 'Source\Forms\NotificationSettings.pas'
      {NotificationSettingsForm},
   ToolPaths in 'Source\Forms\ToolPaths.pas' {ToolPathsForm},
   Main in 'Source\Forms\Main.pas' {MainForm};

{$R *.res}
{$R 'FirebirdBackupsIcon.res' 'FirebirdBackups.rc'}

var
   ConfigurationDatabase: TConfigurationDatabase;

begin
   Application.Initialize;
   Application.MainFormOnTaskbar := True;
   Application.Title := 'FirebirdBackups';
   ConfigurationDatabase := TConfigurationDatabase.Create;
   try
      ConfigurationDatabase.Initialize;
      Application.CreateForm(TMainForm, MainForm);
      MainForm.Configure(ConfigurationDatabase);
      Application.Run;
   finally
      ConfigurationDatabase.Free;
   end;
end.
