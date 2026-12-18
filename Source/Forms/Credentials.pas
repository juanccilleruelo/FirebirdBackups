unit Credentials;

interface

uses
   ConfigurationDatabase,
   FirebirdCredentials,
   Vcl.Controls,
   Vcl.Dialogs,
   Vcl.Forms,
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
  end;

implementation

uses
   FirebirdServerDetection,
   NBackupExecutor,
   System.IOUtils,
   System.SysUtils,
   Vcl.Graphics,
   Winapi.Windows;

{$R *.dfm}

const
   CFirebirdBackupsCaption = 'FirebirdBackups';

procedure TCredentialsForm.Initialize(AConfigurationDatabase: TConfigurationDatabase;
   ADatabaseId: Integer; const ADatabaseName, ADatabasePath: string);
begin
   FConfigurationDatabase := AConfigurationDatabase;
   FDatabaseId := ADatabaseId;
   FDatabaseName := ADatabaseName;
   FDatabasePath := ADatabasePath;
   DatabaseLabel.Caption := 'Base de datos: ' + FDatabaseName;

   AuthTypeCombo.Items.Clear;
   AuthTypeCombo.Items.Add('Servidor (usuario y contrase'#241'a)');
   AuthTypeCombo.Items.Add('Fichero (contrase'#241'a en archivo)');
   AuthTypeCombo.Items.Add('Windows (autenticaci'#243'n integrada)');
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
end;

procedure TCredentialsForm.ConnectionCheckButtonClick(Sender: TObject);
var
   Credential        : TFirebirdCredential;
   Detail            : string;
   EnvironmentStatus : TFirebirdEnvironmentStatus;
   ErrorMessage      : string;
   ResultText        : string;
   CheckResult       : TFirebirdConnectionCheckResult;
begin
   BuildCredential(Credential);
   if not ValidateFirebirdCredential(Credential, ErrorMessage) then begin
      ClearConnectionStatus;
      ConnectionStatusLabel.Font.Color := clRed;
      ConnectionStatusLabel.Caption := ErrorMessage;
      MessageBox(Handle, PChar(ErrorMessage), CFirebirdBackupsCaption,
         MB_OK or MB_ICONERROR);
      Exit;
   end;

   EnvironmentStatus := DetectFirebirdEnvironment;
   if EnvironmentStatus.ServerState <> fssRunning then begin
      ResultText := 'El servidor Firebird no est'#225' en ejecuci'#243'n.';
      ClearConnectionStatus;
      ConnectionStatusLabel.Font.Color := clRed;
      ConnectionStatusLabel.Caption := ResultText;
      LogConnectionCheck(False, ResultText);
      MessageBox(Handle, PChar(ResultText), CFirebirdBackupsCaption,
         MB_OK or MB_ICONERROR);
      Exit;
   end;
   if (not EnvironmentStatus.IsqlInstalled) or
      (EnvironmentStatus.IsqlPath = '') then begin
      ResultText :=
         'No se encontr'#243' isql.exe en la instalaci'#243'n local de Firebird.';
      ClearConnectionStatus;
      ConnectionStatusLabel.Font.Color := clRed;
      ConnectionStatusLabel.Caption := ResultText;
      LogConnectionCheck(False, ResultText);
      MessageBox(Handle, PChar(ResultText), CFirebirdBackupsCaption,
         MB_OK or MB_ICONERROR);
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
      ConnectionStatusLabel.Font.Color := clGreen;
      ConnectionStatusLabel.Caption := 'Conexi'#243'n correcta.';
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
      ConnectionStatusLabel.Font.Color := clRed;
      ConnectionStatusLabel.Caption := Detail;
      LogConnectionCheck(False, Detail);
      MessageBox(Handle, PChar(Detail), CFirebirdBackupsCaption,
         MB_OK or MB_ICONERROR);
   end;
end;

procedure TCredentialsForm.CredentialEditChange(Sender: TObject);
begin
   ClearConnectionStatus;
end;

procedure TCredentialsForm.DeleteButtonClick(Sender: TObject);
begin
   if MessageBox(Handle,
      PChar(#191'Eliminar las credenciales guardadas para esta base de datos?'),
      CFirebirdBackupsCaption,
      MB_YESNO or MB_ICONQUESTION or MB_DEFBUTTON2) <> IDYES then begin
      Exit;
   end;

   if not DeleteFirebirdCredential(FDatabaseId) then begin
      MessageBox(Handle,
         PChar('No se pudieron eliminar las credenciales guardadas.'),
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
   ConnectionStatusLabel.Caption := 'Credenciales eliminadas.';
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
      ConnectionStatusLabel.Font.Color := clGrayText;
      ConnectionStatusLabel.Caption := 'Hay credenciales guardadas.';
      case Credential.AuthType of
         fatServer: ActiveControl := PasswordEdit;
         fatFile: ActiveControl := PasswordFileEdit;
         fatWindows: ActiveControl := ConnectionCheckButton;
      end;
   end
   else begin
      UpdateAuthFields;
      if ErrorMessage <> '' then begin
         InfoLabel.Caption := ErrorMessage;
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
         ConnectionStatusLabel.Caption := ConnectionStatusLabel.Caption +
            sLineBreak + 'No se pudo registrar la comprobaci'#243'n: ' + E.Message;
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
      MessageBox(Handle, PChar(ErrorMessage), CFirebirdBackupsCaption,
         MB_OK or MB_ICONERROR);
      Exit;
   end;
   if not SaveFirebirdCredential(FDatabaseId, Credential, ErrorMessage) then begin
      MessageBox(Handle, PChar(ErrorMessage), CFirebirdBackupsCaption,
         MB_OK or MB_ICONERROR);
      Exit;
   end;

   PasswordEdit.Text := '';
   DeleteButton.Enabled := True;
   ModalResult := mrOk;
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
   PasswordFileLabel.Visible := AuthType = fatFile;
   PasswordFileEdit.Visible := AuthType = fatFile;
   BrowsePasswordFileButton.Visible := AuthType = fatFile;
   ClearConnectionStatus;

   case AuthType of
      fatServer:
         InfoLabel.Caption :=
            'Las credenciales se guardan en el Administrador de credenciales ' +
            'de Windows.';
      fatFile:
         InfoLabel.Caption :=
            'Indique el usuario de Firebird y un archivo que contenga la ' +
            'contrase'#241'a en su primera l'#237'nea. La contrase'#241'a no se guarda ' +
            'en esta aplicaci'#243'n.';
      fatWindows:
         InfoLabel.Caption :=
            'Se usar'#225' la cuenta de Windows actual (Win_Sspi). El servidor ' +
            'debe permitir la autenticaci'#243'n de Windows.';
   end;
end;

end.
