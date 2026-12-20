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
   DatabaseLabel.Caption := Localize('Database: ') + FDatabaseName;

   AuthTypeCombo.Items.Clear;
   AuthTypeCombo.Items.Add(
      Localize('Server (username and password)'));
   AuthTypeCombo.Items.Add(
      Localize('File (password in file)'));
   AuthTypeCombo.Items.Add(
      Localize('Windows (integrated authentication)'));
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
      ResultText := 'The Firebird server is not running.';
      ClearConnectionStatus;
      ShowStatusMessage(ResultText, clRed);
      LogConnectionCheck(False, ResultText);
      Exit;
   end;
   if (not EnvironmentStatus.IsqlInstalled) or
      (EnvironmentStatus.IsqlPath = '') then begin
      ResultText :=
         'Could not find isql.exe in the local Firebird installation.';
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
      ShowStatusMessage('Connection successful.', clGreen);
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
         Detail := 'Could not check the connection.';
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
      PChar(Localize('Delete the stored credentials for this database?')),
      CFirebirdBackupsCaption,
      MB_YESNO or MB_ICONQUESTION or MB_DEFBUTTON2) <> IDYES then begin
      Exit;
   end;

   if not DeleteFirebirdCredential(FDatabaseId) then begin
      MessageBox(Handle,
         PChar(Localize('Could not delete the stored credentials.')),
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
   ShowStatusMessage('Credentials deleted.', clGrayText);
   ActiveControl := UserNameEdit;
end;

function TCredentialsForm.IsAuthTypeSelected(
   out AAuthType: TFirebirdAuthType; out AErrorMessage: string): Boolean;
begin
   Result := False;
   AErrorMessage := '';
   if AuthTypeCombo.ItemIndex < 0 then begin
      AErrorMessage := 'Select a credential type.';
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
      ShowStatusMessage('There are stored credentials.', clGrayText);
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
            'Connection check successful.', ADetail);
      end
      else begin
         FConfigurationDatabase.AddActivityLog(FDatabaseId, FDatabaseName,
            CActivitySeverityError, 'connection',
            'The connection check failed.', ADetail);
      end;
   except
      on E: Exception do begin
         ConnectionStatusLabel.Caption :=
            Localize(ConnectionStatusLabel.Caption) + sLineBreak +
            Localize('Could not record the check: ') + E.Message;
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
      ShowPasswordButton.Caption := Localize('Hide');
   end
   else begin
      PasswordEdit.PasswordChar := '*';
      ShowPasswordButton.Caption := Localize('Show');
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
            Localize('Credentials are stored in the Windows Credential Manager.');
      fatFile:
         InfoLabel.Caption :=
            Localize('Enter the Firebird user and a file containing the ' +
               'password on its first line. The password is not stored ' +
               'in this application.');
      fatWindows:
         InfoLabel.Caption :=
            Localize('The current Windows account will be used (Win_Sspi). The server ' +
               'must allow Windows authentication.');
   end;
end;

end.
