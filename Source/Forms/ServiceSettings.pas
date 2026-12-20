unit ServiceSettings;

interface

uses
  ConfigurationDatabase,
  Vcl.Controls,
  Vcl.Forms,
  Vcl.StdCtrls;

type
  TServiceSettingsForm = class(TForm)
    InfoLabel: TLabel;
    ServiceCheckBox: TCheckBox;
    StatusLabel: TLabel;
    AcceptButton: TButton;
    CancelButton: TButton;
    procedure AcceptButtonClick(Sender: TObject);
  private
    FConfigurationDatabase: TConfigurationDatabase;
  public
    procedure Initialize(AConfigurationDatabase: TConfigurationDatabase);
  end;

implementation

uses
  BackupService,
  Localization,
  System.SysUtils,
  Winapi.Windows;

{$R *.dfm}

procedure TServiceSettingsForm.AcceptButtonClick(Sender: TObject);
var
   Settings : TServiceSettings;
begin
   if FConfigurationDatabase = nil then begin
      ModalResult := mrCancel;
      Exit;
   end;
   Settings.Enabled := ServiceCheckBox.Checked;
   try
      FConfigurationDatabase.SaveServiceSettings(Settings);
   except
      on E: Exception do begin
         MessageBox(Handle,
            PChar(Localize('No se pudo guardar la configuraci'#243'n del servicio.') +
               sLineBreak + sLineBreak + E.Message),
            'FirebirdBackups', MB_OK or MB_ICONERROR);
         Exit;
      end;
   end;
   ModalResult := mrOk;
end;

procedure TServiceSettingsForm.Initialize(
   AConfigurationDatabase: TConfigurationDatabase);
var
   Settings : TServiceSettings;
   Status   : TBackupServiceStatus;
begin
   LocalizeForm(Self);
   FConfigurationDatabase := AConfigurationDatabase;
   Settings := FConfigurationDatabase.GetServiceSettings;
   ServiceCheckBox.Checked := Settings.Enabled;
   Status := QueryBackupService;
   StatusLabel.Caption := Localize('Estado actual: ') +
      ServiceStateText(Status);
end;

end.
