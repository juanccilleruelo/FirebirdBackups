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
    MaxAgeGroup: TGroupBox;
    MaxAgeEnabledCheckBox: TCheckBox;
    MaxAgeDaysEdit: TEdit;
    MaxAgeDaysLabel: TLabel;
    MaxAgeHintLabel: TLabel;
    HintLabel: TLabel;
    AcceptButton: TButton;
    CancelButton: TButton;
    procedure EnabledCheckBoxClick(Sender: TObject);
    procedure MaxAgeEnabledCheckBoxClick(Sender: TObject);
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

uses
  Localization;

{$R *.dfm}

procedure TNotificationSettingsForm.AcceptButtonClick(Sender: TObject);
var
   MaxAgeDays : Integer;
begin
   if (not TryStrToInt(Trim(MaxAgeDaysEdit.Text), MaxAgeDays)) or
      (MaxAgeDays < 1) or (MaxAgeDays > 365) then begin
      MessageBox(Handle,
         PChar(Localize('La antig'#252'edad m'#225'xima debe ser un n'#250'mero de ' +
            'd'#237'as entre 1 y 365.')),
         'FirebirdBackups', MB_OK or MB_ICONERROR);
      Exit;
   end;
   try
      SaveSettings;
   except
      on E: Exception do begin
         MessageBox(Handle,
            PChar(Localize('No se pudo guardar la configuraci'#243'n de notificaciones.') +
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

procedure TNotificationSettingsForm.MaxAgeEnabledCheckBoxClick(
   Sender: TObject);
begin
   UpdateControls;
end;

procedure TNotificationSettingsForm.Initialize(
   AConfigurationDatabase: TConfigurationDatabase);
begin
   LocalizeForm(Self);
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
   MaxAgeEnabledCheckBox.Checked := Settings.MaxBackupAgeEnabled;
   MaxAgeDaysEdit.Text := IntToStr(Settings.MaxBackupAgeDays);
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
   Settings.MaxBackupAgeEnabled := MaxAgeEnabledCheckBox.Checked;
   Settings.MaxBackupAgeDays := StrToInt(Trim(MaxAgeDaysEdit.Text));
   FConfigurationDatabase.SaveNotificationSettings(Settings);
end;

procedure TNotificationSettingsForm.UpdateControls;
begin
   ResultsGroup.Enabled := EnabledCheckBox.Checked;
   CategoriesGroup.Enabled := EnabledCheckBox.Checked;
   MaxAgeDaysEdit.Enabled := MaxAgeEnabledCheckBox.Checked;
end;

end.
