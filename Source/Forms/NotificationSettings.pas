unit NotificationSettings;

interface

uses
  Winapi.Windows,
  System.SysUtils,
  System.Classes,
  Vcl.Graphics,
  Vcl.Controls,
  Vcl.Forms,
  Vcl.StdCtrls,
  ConfigurationDatabase;

type
  TNotificationSettingsForm = class(TForm)
    EnabledCheckBox: TCheckBox;
    InfoLabel: TLabel;
    ResultsGroup: TGroupBox;
    SuccessCheckBox: TCheckBox;
    WarningCheckBox: TCheckBox;
    ErrorCheckBox: TCheckBox;
    CategoriesGroup: TGroupBox;
    BackupCheckBox: TCheckBox;
    LogicalCheckBox: TCheckBox;
    RestoreCheckBox: TCheckBox;
    VerifyCheckBox: TCheckBox;
    ScheduleCheckBox: TCheckBox;
    RetentionCheckBox: TCheckBox;
    ConnectionCheckBox: TCheckBox;
    HintLabel: TLabel;
    AcceptButton: TButton;
    CancelButton: TButton;
    procedure EnabledCheckBoxClick(Sender: TObject);
    procedure AcceptButtonClick(Sender: TObject);
  private
    FConfigurationDatabase: TConfigurationDatabase;
    procedure LoadSettings;
    procedure SaveSettings;
    procedure UpdateControls;
  public
    procedure Initialize(AConfigurationDatabase: TConfigurationDatabase);
  end;

implementation

{$R *.dfm}

procedure TNotificationSettingsForm.AcceptButtonClick(Sender: TObject);
begin
   try
      SaveSettings;
   except
      on E: Exception do begin
         MessageBox(Handle,
            PChar('No se pudo guardar la configuraci'#243'n de notificaciones.' +
               sLineBreak + sLineBreak + E.Message),
            'FirebirdBackups', MB_OK or MB_ICONERROR);
         Exit;
      end;
   end;
   ModalResult := mrOk;
end;

procedure TNotificationSettingsForm.EnabledCheckBoxClick(Sender: TObject);
begin
   UpdateControls;
end;

procedure TNotificationSettingsForm.Initialize(
   AConfigurationDatabase: TConfigurationDatabase);
begin
   FConfigurationDatabase := AConfigurationDatabase;
   LoadSettings;
end;

procedure TNotificationSettingsForm.LoadSettings;
var
   Settings : TNotificationSettings;
begin
   if FConfigurationDatabase = nil then begin
      Exit;
   end;
   Settings := FConfigurationDatabase.GetNotificationSettings;
   EnabledCheckBox.Checked := Settings.Enabled;
   SuccessCheckBox.Checked := Settings.NotifySuccess;
   WarningCheckBox.Checked := Settings.NotifyWarning;
   ErrorCheckBox.Checked := Settings.NotifyError;
   BackupCheckBox.Checked := Settings.NotifyBackup;
   LogicalCheckBox.Checked := Settings.NotifyLogical;
   RestoreCheckBox.Checked := Settings.NotifyRestore;
   VerifyCheckBox.Checked := Settings.NotifyVerify;
   ScheduleCheckBox.Checked := Settings.NotifySchedule;
   RetentionCheckBox.Checked := Settings.NotifyRetention;
   ConnectionCheckBox.Checked := Settings.NotifyConnection;
   UpdateControls;
end;

procedure TNotificationSettingsForm.SaveSettings;
var
   Settings : TNotificationSettings;
begin
   if FConfigurationDatabase = nil then begin
      Exit;
   end;
   Settings.Enabled := EnabledCheckBox.Checked;
   Settings.NotifySuccess := SuccessCheckBox.Checked;
   Settings.NotifyWarning := WarningCheckBox.Checked;
   Settings.NotifyError := ErrorCheckBox.Checked;
   Settings.NotifyBackup := BackupCheckBox.Checked;
   Settings.NotifyLogical := LogicalCheckBox.Checked;
   Settings.NotifyRestore := RestoreCheckBox.Checked;
   Settings.NotifyVerify := VerifyCheckBox.Checked;
   Settings.NotifySchedule := ScheduleCheckBox.Checked;
   Settings.NotifyRetention := RetentionCheckBox.Checked;
   Settings.NotifyConnection := ConnectionCheckBox.Checked;
   FConfigurationDatabase.SaveNotificationSettings(Settings);
end;

procedure TNotificationSettingsForm.UpdateControls;
begin
   ResultsGroup.Enabled := EnabledCheckBox.Checked;
   CategoriesGroup.Enabled := EnabledCheckBox.Checked;
end;

end.
