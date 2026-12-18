unit Credentials;

interface

uses
  Vcl.Controls,
  Vcl.Forms,
  Vcl.StdCtrls;

type
  TCredentialsForm = class(TForm)
  private
    FDatabaseId: Integer;
    FDatabaseName: string;
    FHasStoredCredential: Boolean;
    procedure LoadCredential;
  public
    procedure Initialize(ADatabaseId: Integer; const ADatabaseName: string);
  published
    DatabaseLabel: TLabel;
    UserLabel: TLabel;
    UserNameEdit: TEdit;
    PasswordLabel: TLabel;
    PasswordEdit: TEdit;
    InfoLabel: TLabel;
    SaveButton: TButton;
    DeleteButton: TButton;
    CancelButton: TButton;
    procedure SaveButtonClick(Sender: TObject);
    procedure DeleteButtonClick(Sender: TObject);
  end;

implementation

uses
   FirebirdCredentials,
   System.SysUtils,
   Winapi.Windows;

{$R *.dfm}

procedure TCredentialsForm.Initialize(ADatabaseId: Integer;
   const ADatabaseName: string);
begin
   FDatabaseId := ADatabaseId;
   FDatabaseName := ADatabaseName;
   DatabaseLabel.Caption := 'Base de datos: ' + FDatabaseName;
   UserNameEdit.Text := '';
   PasswordEdit.Text := '';
   LoadCredential;
end;

procedure TCredentialsForm.LoadCredential;
var
   Credential   : TFirebirdCredential;
   ErrorMessage : string;
begin
   FHasStoredCredential := False;
   DeleteButton.Enabled := False;

   if LoadFirebirdCredential(FDatabaseId, Credential, ErrorMessage) then begin
      FHasStoredCredential := True;
      UserNameEdit.Text := Credential.UserName;
      InfoLabel.Caption :=
         'Hay credenciales guardadas. Escriba una contrase'#241'a nueva para reemplazarlas.';
      ActiveControl := PasswordEdit;
   end
   else begin
      UserNameEdit.Text := '';
      InfoLabel.Caption :=
         'Las credenciales se guardan en el Administrador de credenciales de Windows.';
      ActiveControl := UserNameEdit;
      if ErrorMessage <> '' then begin
         InfoLabel.Caption := ErrorMessage;
      end;
   end;

   PasswordEdit.Text := '';
   DeleteButton.Enabled := FHasStoredCredential;
end;

procedure TCredentialsForm.SaveButtonClick(Sender: TObject);
var
   Credential   : TFirebirdCredential;
   ErrorMessage : string;
begin
   if Trim(UserNameEdit.Text) = '' then begin
      MessageBox(Handle, PChar('El usuario no puede estar vac'#237'o.'),
         'FirebirdBackups', MB_OK or MB_ICONERROR);
      UserNameEdit.SetFocus;
      Exit;
   end;
   if PasswordEdit.Text = '' then begin
      MessageBox(Handle, PChar('La contrase'#241'a no puede estar vac'#237'a.'),
         'FirebirdBackups', MB_OK or MB_ICONERROR);
      PasswordEdit.SetFocus;
      Exit;
   end;

   Credential.UserName := Trim(UserNameEdit.Text);
   Credential.Password := PasswordEdit.Text;
   if not SaveFirebirdCredential(FDatabaseId, Credential, ErrorMessage) then begin
      MessageBox(Handle, PChar(ErrorMessage), 'FirebirdBackups',
         MB_OK or MB_ICONERROR);
      Exit;
   end;

   PasswordEdit.Text := '';
   ModalResult := mrOk;
end;

procedure TCredentialsForm.DeleteButtonClick(Sender: TObject);
begin
   if MessageBox(Handle,
      PChar(#191'Eliminar las credenciales guardadas para esta base de datos?'),
      'FirebirdBackups', MB_YESNO or MB_ICONQUESTION or MB_DEFBUTTON2) <> IDYES then begin
      Exit;
   end;

   if not DeleteFirebirdCredential(FDatabaseId) then begin
      MessageBox(Handle, PChar('No se pudieron eliminar las credenciales guardadas.'),
         'FirebirdBackups', MB_OK or MB_ICONERROR);
      Exit;
   end;

   FHasStoredCredential := False;
   UserNameEdit.Text := '';
   PasswordEdit.Text := '';
   DeleteButton.Enabled := False;
   InfoLabel.Caption := 'Credenciales eliminadas.';
   ActiveControl := UserNameEdit;
end;

end.
