unit Credentials;

interface

uses
   ConfigurationDatabase,
   FirebirdCredentials,
   Vcl.Controls,
   Vcl.Dialogs,
   Vcl.Forms,
   Vcl.Graphics,
   Vcl.StdCtrls;

type
  TCredentialsForm = class(TForm)
  private
    FConfigurationDatabase: TConfigurationDatabase;
    FDatabaseId: Integer;
    FDatabaseName: string;
    FDatabasePath: string;
    procedure BuildCredential(out ACredential: TFirebirdCredential);
    procedure ClearConnectionStatus;
    function IsAuthTypeSelected(out AAuthType: TFirebirdAuthType;
      out AErrorMessage: string): Boolean;
    procedure LoadCredential;
    procedure LogConnectionCheck(ASuccess: Boolean; const ADetail: string);
    procedure SetPasswordVisible(AVisible: Boolean);
    procedure ShowStatusMessage(const AMessage: string; AColor: TColor);
    procedure UpdateAuthFields;
  public
    procedure Initialize(AConfigurationDatabase: TConfigurationDatabase;
      ADatabaseId: Integer; const ADatabaseName, ADatabasePath: string);
  published
    DatabaseLabel: TLabel;
    AuthTypeLabel: TLabel;
    AuthTypeCombo: TComboBox;
    UserLabel: TLabel;
    UserNameEdit: TEdit;
    PasswordLabel: TLabel;
    PasswordEdit: TEdit;
    ShowPasswordButton: TButton;
    PasswordFileLabel: TLabel;
    PasswordFileEdit: TEdit;
    BrowsePasswordFileButton: TButton;
    InfoLabel: TLabel;
    ConnectionStatusLabel: TLabel;
    DeleteButton: TButton;
    ConnectionCheckButton: TButton;
    SaveButton: TButton;
    CancelButton: TButton;
    PasswordFileDialog: TOpenDialog;
    procedure AuthTypeComboChange(Sender: TObject);
    procedure BrowsePasswordFileButtonClick(Sender: TObject);
    procedure ConnectionCheckButtonClick(Sender: TObject);
    procedure CredentialEditChange(Sender: TObject);
    procedure DeleteButtonClick(Sender: TObject);
    procedure SaveButtonClick(Sender: TObject);
    procedure ShowPasswordButtonClick(Sender: TObject);
  end;

implementation

uses
   FirebirdServerDetection,
   Localization,
   NBackupExecutor,
   System.IOUtils,
   System.SysUtils,
   Winapi.Windows;

{$R *.dfm}

const
   CFirebirdBackupsCaption = 'FirebirdBackups';

procedure TCredentialsForm.Initialize(AConfigurationDatabase: TConfigurationDatabase;
   ADatabaseId: Integer; const ADatabaseName, ADatabasePath: string);
begin
   LocalizeForm(Self);
   FConfigurationDatabase := AConfigurationDatabase;
   FDatabaseId := ADatabaseId;
   FDatabaseName := ADatabaseName;
   FDatabasePath := ADatabasePath;
   DatabaseLabel.Caption := Localize('Base de datos: ') + FDatabaseName;

   AuthTypeCombo.Items.Clear;
   AuthTypeCombo.Items.Add(
      Localize('Servidor (usuario y contrase'#241'a)'));
   AuthTypeCombo.Items.Add(
      Localize('Fichero (contrase'#241'a en archivo)'));
   AuthTypeCombo.Items.Add(
      Localize('Windows (autenticaci'#243'n integrada)'));
   AuthTypeCombo.ItemIndex := 0;
   LoadCredential;
end;

function TAuthTypeIndex(AAuthType: TFirebirdAuthType): Integer;
begin
   case AAuthType of
      fatServer: Result := 0;
      fatFile: Result := 1;
      fatWindows: Result := 2;
   else
      Result := 0;
   end;
end;

function AuthTypeFromIndex(AIndex: Integer): TFirebirdAuthType;
begin
   case AIndex of
      0: Result := fatServer;
      1: Result := fatFile;
      2: Result := fatWindows;
   else
      Result := fatServer;
   end;
end;

procedure TCredentialsForm.BuildCredential(
   out ACredential: TFirebirdCredential);
begin
   ACredential.AuthType := AuthTypeFromIndex(AuthTypeCombo.ItemIndex);
   ACredential.UserName := Trim(UserNameEdit.Text);
   ACredential.Password := '';
   ACredential.PasswordFile := '';
   case ACredential.AuthType of
      fatServer:
         ACredential.Password := PasswordEdit.Text;
      fatFile:
         ACredential.PasswordFile := Trim(PasswordFileEdit.Text);
      fatWindows:
         ;
   end;
end;

procedure TCredentialsForm.AuthTypeComboChange(Sender: TObject);
begin
   UpdateAuthFields;
end;

procedure TCredentialsForm.BrowsePasswordFileButtonClick(Sender: TObject);
begin
   PasswordFileDialog.FileName := Trim(PasswordFileEdit.Text);
   if PasswordFileDialog.Execute then begin
      PasswordFileEdit.Text := PasswordFileDialog.FileName;
   end;
end;

procedure TCredentialsForm.ClearConnectionStatus;
begin
   ConnectionStatusLabel.Caption := '';
   ConnectionStatusLabel.Font.Color := clGrayText;
   ConnectionStatusLabel.Visible := False;
   InfoLabel.Visible := True;
end;

procedure TCredentialsForm.ShowStatusMessage(const AMessage: string;
   AColor: TColor);
begin
   InfoLabel.Visible := False;
   ConnectionStatusLabel.Caption := Localize(AMessage);
   ConnectionStatusLabel.Font.Color := AColor;
   ConnectionStatusLabel.Visible := True;
end;

procedure TCredentialsForm.ConnectionCheckButtonClick(Sender: TObject);
var
   Credential        : TFirebirdCredential;
   Detail            : string;
   EnvironmentStatus : TFirebirdEnvironmentStatus;
   ErrorMessage      : string;
   ResultText        : string;
   CheckResult       : TFirebirdConnectionCheckResult;
   ToolPaths         : TToolPathSettings;
begin
   BuildCredential(Credential);
   if not ValidateFirebirdCredential(Credential, ErrorMessage) then begin
      ClearConnectionStatus;
      ShowStatusMessage(ErrorMessage, clRed);
      Exit;
   end;

   ToolPaths := FConfigurationDatabase.GetToolPaths;
   EnvironmentStatus := DetectFirebirdEnvironment(ToolPaths.GbakPath,
      ToolPaths.NbackupPath, ToolPaths.IsqlPath);
   if EnvironmentStatus.ServerState <> fssRunning then begin
      ResultText := 'El servidor Firebird no est'#225' en ejecuci'#243'n.';
      ClearConnectionStatus;
      ShowStatusMessage(ResultText, clRed);
      LogConnectionCheck(False, ResultText);
      Exit;
   end;
   if (not EnvironmentStatus.IsqlInstalled) or
      (EnvironmentStatus.IsqlPath = '') then begin
      ResultText :=
         'No se encontr'#243' isql.exe en la instalaci'#243'n local de Firebird.';
      ClearConnectionStatus;
      ShowStatusMessage(ResultText, clRed);
      LogConnectionCheck(False, ResultText);
      Exit;
   end;

   Screen.Cursor := crHourGlass;
   try
      CheckResult := CheckFirebirdConnection(EnvironmentStatus.IsqlPath,
         FDatabasePath, Credential);
   finally
      Screen.Cursor := crDefault;
   end;

   if CheckResult.Success then begin
      Detail := CheckResult.Output;
      ClearConnectionStatus;
      ShowStatusMessage('Conexi'#243'n correcta.', clGreen);
      LogConnectionCheck(True, Detail);
   end
   else begin
      Detail := CheckResult.ErrorMessage;
      if Trim(CheckResult.Output) <> '' then begin
         if Detail <> '' then begin
            Detail := Detail + sLineBreak;
         end;
         Detail := Detail + Trim(CheckResult.Output);
      end;
      if Detail = '' then begin
         Detail := 'No se pudo comprobar la conexi'#243'n.';
      end;
      ClearConnectionStatus;
      ShowStatusMessage(Detail, clRed);
      LogConnectionCheck(False, Detail);
   end;
end;

procedure TCredentialsForm.CredentialEditChange(Sender: TObject);
begin
   ClearConnectionStatus;
end;

procedure TCredentialsForm.DeleteButtonClick(Sender: TObject);
begin
   if MessageBox(Handle,
      PChar(Localize(#191'Eliminar las credenciales guardadas para esta base de datos?')),
      CFirebirdBackupsCaption,
      MB_YESNO or MB_ICONQUESTION or MB_DEFBUTTON2) <> IDYES then begin
      Exit;
   end;

   if not DeleteFirebirdCredential(FDatabaseId) then begin
      MessageBox(Handle,
         PChar(Localize('No se pudieron eliminar las credenciales guardadas.')),
         CFirebirdBackupsCaption, MB_OK or MB_ICONERROR);
      Exit;
   end;

   DeleteButton.Enabled := False;
   AuthTypeCombo.ItemIndex := 0;
   UserNameEdit.Text := '';
   PasswordEdit.Text := '';
   PasswordFileEdit.Text := '';
   UpdateAuthFields;
   ClearConnectionStatus;
   ShowStatusMessage('Credenciales eliminadas.', clGrayText);
   ActiveControl := UserNameEdit;
end;

function TCredentialsForm.IsAuthTypeSelected(
   out AAuthType: TFirebirdAuthType; out AErrorMessage: string): Boolean;
begin
   Result := False;
   AErrorMessage := '';
   if AuthTypeCombo.ItemIndex < 0 then begin
      AErrorMessage := 'Seleccione un tipo de credenciales.';
      Exit;
   end;
   AAuthType := AuthTypeFromIndex(AuthTypeCombo.ItemIndex);
   Result := True;
end;

procedure TCredentialsForm.LoadCredential;
var
   Credential   : TFirebirdCredential;
   ErrorMessage : string;
begin
   DeleteButton.Enabled := False;
   UserNameEdit.Text := '';
   PasswordEdit.Text := '';
   PasswordFileEdit.Text := '';
   AuthTypeCombo.ItemIndex := 0;
   ClearConnectionStatus;

   if LoadFirebirdCredential(FDatabaseId, Credential, ErrorMessage) then begin
      DeleteButton.Enabled := True;
      AuthTypeCombo.ItemIndex := TAuthTypeIndex(Credential.AuthType);
      UserNameEdit.Text := Credential.UserName;
      PasswordFileEdit.Text := Credential.PasswordFile;
      UpdateAuthFields;
      ShowStatusMessage('Hay credenciales guardadas.', clGrayText);
      case Credential.AuthType of
         fatServer: ActiveControl := PasswordEdit;
         fatFile: ActiveControl := PasswordFileEdit;
         fatWindows: ActiveControl := ConnectionCheckButton;
      end;
   end
   else begin
      UpdateAuthFields;
      if ErrorMessage <> '' then begin
         ShowStatusMessage(ErrorMessage, clRed);
         DeleteButton.Enabled := True;
      end;
      ActiveControl := UserNameEdit;
   end;
end;

procedure TCredentialsForm.LogConnectionCheck(ASuccess: Boolean;
   const ADetail: string);
begin
   if FConfigurationDatabase = nil then begin
      Exit;
   end;
   try
      if ASuccess then begin
         FConfigurationDatabase.AddActivityLog(FDatabaseId, FDatabaseName,
            CActivitySeveritySuccess, 'connection',
            'Comprobaci'#243'n de conexi'#243'n correcta.', ADetail);
      end
      else begin
         FConfigurationDatabase.AddActivityLog(FDatabaseId, FDatabaseName,
            CActivitySeverityError, 'connection',
            'La comprobaci'#243'n de conexi'#243'n ha fallado.', ADetail);
      end;
   except
      on E: Exception do begin
         ConnectionStatusLabel.Caption :=
            Localize(ConnectionStatusLabel.Caption) + sLineBreak +
            Localize('No se pudo registrar la comprobaci'#243'n: ') + E.Message;
      end;
   end;
end;

procedure TCredentialsForm.SaveButtonClick(Sender: TObject);
var
   Credential   : TFirebirdCredential;
   ErrorMessage : string;
begin
   BuildCredential(Credential);
   if not ValidateFirebirdCredential(Credential, ErrorMessage) then begin
      ClearConnectionStatus;
      ShowStatusMessage(ErrorMessage, clRed);
      Exit;
   end;
   if not SaveFirebirdCredential(FDatabaseId, Credential, ErrorMessage) then begin
      ClearConnectionStatus;
      ShowStatusMessage(ErrorMessage, clRed);
      Exit;
   end;

   PasswordEdit.Text := '';
   DeleteButton.Enabled := True;
   ModalResult := mrOk;
end;

procedure TCredentialsForm.SetPasswordVisible(AVisible: Boolean);
begin
   if AVisible then begin
      PasswordEdit.PasswordChar := #0;
      ShowPasswordButton.Caption := Localize('Ocultar');
   end
   else begin
      PasswordEdit.PasswordChar := '*';
      ShowPasswordButton.Caption := Localize('Mostrar');
   end;
end;

procedure TCredentialsForm.ShowPasswordButtonClick(Sender: TObject);
begin
   SetPasswordVisible(PasswordEdit.PasswordChar <> #0);
   PasswordEdit.SetFocus;
end;

procedure TCredentialsForm.UpdateAuthFields;
var
   AuthType : TFirebirdAuthType;
   ErrorText: string;
begin
   if not IsAuthTypeSelected(AuthType, ErrorText) then begin
      Exit;
   end;
   UserLabel.Visible := AuthType in [fatServer, fatFile];
   UserNameEdit.Visible := AuthType in [fatServer, fatFile];
   PasswordLabel.Visible := AuthType = fatServer;
   PasswordEdit.Visible := AuthType = fatServer;
   ShowPasswordButton.Visible := AuthType = fatServer;
   SetPasswordVisible(False);
   PasswordFileLabel.Visible := AuthType = fatFile;
   PasswordFileEdit.Visible := AuthType = fatFile;
   BrowsePasswordFileButton.Visible := AuthType = fatFile;
   ClearConnectionStatus;

   case AuthType of
      fatServer:
         InfoLabel.Caption :=
            Localize('Las credenciales se guardan en el Administrador de credenciales ' +
               'de Windows.');
      fatFile:
         InfoLabel.Caption :=
            Localize('Indique el usuario de Firebird y un archivo que contenga la ' +
               'contrase'#241'a en su primera l'#237'nea. La contrase'#241'a no se guarda ' +
               'en esta aplicaci'#243'n.');
      fatWindows:
         InfoLabel.Caption :=
            Localize('Se usar'#225' la cuenta de Windows actual (Win_Sspi). El servidor ' +
               'debe permitir la autenticaci'#243'n de Windows.');
   end;
end;

end.
