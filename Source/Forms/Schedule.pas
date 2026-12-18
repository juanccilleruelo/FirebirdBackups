unit Schedule;

interface

uses
  ConfigurationDatabase,
  FirebirdCredentials,
  Vcl.ComCtrls,
  Vcl.Controls,
  Vcl.Forms,
  Vcl.StdCtrls;

type
  TScheduleForm = class(TForm)
  private
    FBackupRunning: Boolean;
    FConfigurationDatabase: TConfigurationDatabase;
    FDatabaseId: Integer;
    FDatabaseName: string;
    FDatabasePath: string;
    procedure ExecuteBackup(ALevel: Integer);
    function EnsureCredentials(out ACredential: TFirebirdCredential): Boolean;
    function GetDestinationPath(out ADestinationPath: string): Boolean;
    procedure LoadSchedule;
    procedure PopulateWeekdays;
    function SaveSchedule: Boolean;
    procedure SetBackupRunning(ARunning: Boolean);
    procedure ShowError(const AMessage: string);
    procedure ShowInformation(const AMessage: string);
    procedure UpdateCredentialsStatus;
    procedure UpdateRunButtons;
  public
    procedure Initialize(AConfigurationDatabase: TConfigurationDatabase;
      const ADatabaseReference: TDatabaseReference);
  published
    DatabaseLabel: TLabel;
    DatabasePathLabel: TLabel;
    ActiveCheckBox: TCheckBox;
    ActiveHintLabel: TLabel;
    CredentialsStatusLabel: TLabel;
    CredentialsButton: TButton;
    DestinationGroup: TGroupBox;
    DestinationEdit: TEdit;
    BrowseDestinationButton: TButton;
    FullBackupGroup: TGroupBox;
    FullWeekdayLabel: TLabel;
    FullWeekdayCombo: TComboBox;
    FullTimeLabel: TLabel;
    FullTimePicker: TDateTimePicker;
    RunFullNowButton: TButton;
    IncrementalGroup: TGroupBox;
    IncrementalEnabledCheckBox: TCheckBox;
    IncrementalTimeLabel: TLabel;
    IncrementalTimePicker: TDateTimePicker;
    RunIncrementalNowButton: TButton;
    RetentionGroup: TGroupBox;
    RetentionLabel: TLabel;
    RetentionEdit: TEdit;
    RetentionHintLabel: TLabel;
    StatusLabel: TLabel;
    AcceptButton: TButton;
    CancelButton: TButton;
    procedure AcceptButtonClick(Sender: TObject);
    procedure BrowseDestinationButtonClick(Sender: TObject);
    procedure CredentialsButtonClick(Sender: TObject);
    procedure DestinationEditChange(Sender: TObject);
    procedure RunFullNowButtonClick(Sender: TObject);
    procedure RunIncrementalNowButtonClick(Sender: TObject);
    procedure ScheduleFormCloseQuery(Sender: TObject; var CanClose: Boolean);
  end;

implementation

uses
   Credentials,
   FirebirdServerDetection,
   NBackupExecutor,
   System.Classes,
   System.IOUtils,
   System.SysUtils,
   Vcl.Dialogs,
   Winapi.Windows;

{$R *.dfm}

const
   CFirebirdBackupsCaption = 'FirebirdBackups';

function NormalizeDirectory(const APath: string): string;
var
   FullPath : string;
begin
   try
      FullPath := TPath.GetFullPath(APath);
   except
      Result := APath;
      Exit;
   end;
   if (Length(FullPath) > 3) and (FullPath[Length(FullPath)] = PathDelim) then begin
      Result := Copy(FullPath, 1, Length(FullPath) - 1);
   end
   else begin
      Result := FullPath;
   end;
end;

function ParseScheduleTime(const AText: string; out ATime: TTime): Boolean;
var
   EncodedTime : TDateTime;
   Hour        : Integer;
   Minute      : Integer;
begin
   Result := False;
   ATime := 0;
   if (Length(AText) <> 5) or (AText[3] <> ':') then begin
      Exit;
   end;
   if not TryStrToInt(Copy(AText, 1, 2), Hour) then begin
      Exit;
   end;
   if not TryStrToInt(Copy(AText, 4, 2), Minute) then begin
      Exit;
   end;
   if TryEncodeTime(Hour, Minute, 0, 0, EncodedTime) then begin
      ATime := EncodedTime;
      Result := True;
   end;
end;

procedure TScheduleForm.AcceptButtonClick(Sender: TObject);
begin
   if SaveSchedule then begin
      ModalResult := mrOk;
   end;
end;

procedure TScheduleForm.BrowseDestinationButtonClick(Sender: TObject);
var
   DirectoryDialog : TFileOpenDialog;
   CurrentDirectory: string;
begin
   DirectoryDialog := TFileOpenDialog.Create(Self);
   try
      DirectoryDialog.Title := 'Seleccionar directorio de destino';
      DirectoryDialog.Options := [fdoPickFolders, fdoPathMustExist,
         fdoForceFileSystem];
      CurrentDirectory := Trim(DestinationEdit.Text);
      if TDirectory.Exists(CurrentDirectory) then begin
         DirectoryDialog.DefaultFolder := CurrentDirectory;
      end;
      if DirectoryDialog.Execute then begin
         DestinationEdit.Text := DirectoryDialog.FileName;
      end;
   finally
      DirectoryDialog.Free;
   end;
end;

procedure TScheduleForm.CredentialsButtonClick(Sender: TObject);
var
   CredentialsForm : TCredentialsForm;
begin
   CredentialsForm := TCredentialsForm.Create(Self);
   try
      CredentialsForm.Initialize(FDatabaseId, FDatabaseName);
      CredentialsForm.ShowModal;
   finally
      CredentialsForm.Free;
   end;
   UpdateCredentialsStatus;
end;

procedure TScheduleForm.DestinationEditChange(Sender: TObject);
begin
   UpdateRunButtons;
end;

function TScheduleForm.EnsureCredentials(
   out ACredential: TFirebirdCredential): Boolean;
var
   CredentialsForm : TCredentialsForm;
   ErrorMessage    : string;
begin
   Result := False;
   if LoadFirebirdCredential(FDatabaseId, ACredential, ErrorMessage) then begin
      Result := True;
      Exit;
   end;
   if ErrorMessage <> '' then begin
      ShowError(ErrorMessage);
      Exit;
   end;

   CredentialsForm := TCredentialsForm.Create(Self);
   try
      CredentialsForm.Initialize(FDatabaseId, FDatabaseName);
      Result := CredentialsForm.ShowModal = mrOk;
   finally
      CredentialsForm.Free;
   end;
   UpdateCredentialsStatus;
   if not Result then begin
      Exit;
   end;

   Result := LoadFirebirdCredential(FDatabaseId, ACredential, ErrorMessage);
   if not Result then begin
      if ErrorMessage <> '' then begin
         ShowError(ErrorMessage);
      end
      else begin
         ShowError('No se pudieron cargar las credenciales guardadas.');
      end;
   end;
end;

procedure TScheduleForm.ExecuteBackup(ALevel: Integer);
var
   BaseRun           : TBackupRunReference;
   Credential        : TFirebirdCredential;
   DestinationPath   : string;
   EnvironmentStatus : TFirebirdEnvironmentStatus;
   Request           : TNBackupRequest;
   Thread            : TThread;
begin
   if FBackupRunning then begin
      Exit;
   end;

   if not GetDestinationPath(DestinationPath) then begin
      ShowError('Debe indicar un directorio de destino antes de ejecutar la copia.');
      Exit;
   end;
   DestinationPath := NormalizeDirectory(DestinationPath);
   if not TDirectory.Exists(DestinationPath) then begin
      ShowError('El directorio de destino no existe. Revise la ruta antes de ejecutar la copia.');
      Exit;
   end;

   EnvironmentStatus := DetectFirebirdEnvironment;
   if EnvironmentStatus.ServerState <> fssRunning then begin
      ShowError('El servidor Firebird no est'#225' en ejecuci'#243'n.');
      Exit;
   end;
   if (not EnvironmentStatus.NbackupInstalled) or
      (EnvironmentStatus.NbackupPath = '') then begin
      ShowError('No se encontr'#243' nbackup.exe en la instalaci'#243'n local de Firebird.');
      Exit;
   end;

   BaseRun := Default(TBackupRunReference);
   if ALevel = 1 then begin
      if (not FConfigurationDatabase.GetLatestSuccessfulFullBackup(FDatabaseId, BaseRun)) or
         (not FileExists(BaseRun.BackupFilePath)) or
         (not SameText(NormalizeDirectory(BaseRun.DestinationPath), DestinationPath)) then begin
         ShowError('No hay una copia completa previa en el destino seleccionado. ' +
            'Ejecute primero una copia completa antes de lanzar una incremental.');
         Exit;
      end;
   end;

   if not EnsureCredentials(Credential) then begin
      Exit;
   end;

   Request.DatabaseId := FDatabaseId;
   Request.DatabaseName := FDatabaseName;
   Request.DatabasePath := FDatabasePath;
   Request.DestinationPath := DestinationPath;
   Request.Level := ALevel;
   Request.UserName := Credential.UserName;
   Request.Password := Credential.Password;

   SetBackupRunning(True);
   if ALevel = 0 then begin
      StatusLabel.Caption := 'Ejecutando copia completa...';
   end
   else begin
      StatusLabel.Caption := 'Ejecutando copia incremental...';
   end;

   try
      Thread := TThread.CreateAnonymousThread(
         procedure
         var
            BackupResult    : TNBackupResult;
            Callback        : TThreadProcedure;
            DiagnosticText  : string;
            FailureText     : string;
            Outcome         : string;
         begin
            try
               BackupResult := RunNBackup(EnvironmentStatus.NbackupPath, Request);
            except
               on E: Exception do begin
                  BackupResult := Default(TNBackupResult);
                  BackupResult.ExitCode := -1;
                  BackupResult.StartedAt := Now;
                  BackupResult.FinishedAt := BackupResult.StartedAt;
                  BackupResult.ErrorMessage := E.Message;
               end;
            end;

            Callback :=
               procedure
               begin
                  SetBackupRunning(False);
                  try
                     if BackupResult.Success then begin
                        Outcome := 'success';
                     end
                     else begin
                        Outcome := 'failed';
                     end;

                     DiagnosticText := BackupResult.StandardError;
                     if Trim(BackupResult.StandardOutput) <> '' then begin
                        if DiagnosticText <> '' then begin
                           DiagnosticText := DiagnosticText + sLineBreak;
                        end;
                        DiagnosticText := DiagnosticText + BackupResult.StandardOutput;
                     end;
                     if BackupResult.ErrorMessage <> '' then begin
                        if DiagnosticText <> '' then begin
                           DiagnosticText := DiagnosticText + sLineBreak;
                        end;
                        DiagnosticText := DiagnosticText + BackupResult.ErrorMessage;
                     end;

                     try
                        FConfigurationDatabase.AddBackupRun(FDatabaseId, ALevel,
                           BaseRun.RunId, Request.DestinationPath,
                           BackupResult.BackupFilePath, BackupResult.StartedAt,
                           BackupResult.FinishedAt, BackupResult.ExitCode,
                           Outcome, DiagnosticText);
                     except
                        on E: Exception do begin
                           ShowError('La copia ha terminado, pero no se pudo registrar: ' +
                              E.Message);
                        end;
                     end;

                     if BackupResult.Success then begin
                        if ALevel = 0 then begin
                           StatusLabel.Caption := 'Copia completa finalizada.';
                           ShowInformation('Copia completa realizada correctamente.' +
                              sLineBreak + BackupResult.BackupFilePath);
                        end
                        else begin
                           StatusLabel.Caption := 'Copia incremental finalizada.';
                           ShowInformation('Copia incremental realizada correctamente.' +
                              sLineBreak + BackupResult.BackupFilePath);
                        end;
                     end
                     else begin
                        StatusLabel.Caption := 'La copia ha fallado.';
                        FailureText := 'No se pudo realizar la copia.';
                        if BackupResult.ErrorMessage <> '' then begin
                           FailureText := FailureText + sLineBreak + sLineBreak +
                              BackupResult.ErrorMessage;
                        end;
                        if Trim(BackupResult.StandardError) <> '' then begin
                           FailureText := FailureText + sLineBreak + sLineBreak +
                              Trim(BackupResult.StandardError);
                        end;
                        if Trim(BackupResult.StandardOutput) <> '' then begin
                           FailureText := FailureText + sLineBreak + sLineBreak +
                              Trim(BackupResult.StandardOutput);
                        end;
                        if BackupResult.ProcessStarted then begin
                           FailureText := FailureText + sLineBreak + sLineBreak +
                              'C'#243'digo de salida: ' +
                              IntToStr(BackupResult.ExitCode);
                        end;
                        ShowError(FailureText);
                     end;
                  except
                     on E: Exception do begin
                        ShowError('Error al finalizar la copia: ' + E.Message);
                     end;
                  end;
               end;
            TThread.Queue(nil, Callback);
         end);
      Thread.Start;
   except
      on E: Exception do begin
         SetBackupRunning(False);
         ShowError('No se pudo iniciar la copia: ' + E.Message);
      end;
   end;
end;

function TScheduleForm.GetDestinationPath(
   out ADestinationPath: string): Boolean;
begin
   ADestinationPath := Trim(DestinationEdit.Text);
   Result := ADestinationPath <> '';
end;

procedure TScheduleForm.Initialize(AConfigurationDatabase: TConfigurationDatabase;
   const ADatabaseReference: TDatabaseReference);
begin
   FConfigurationDatabase := AConfigurationDatabase;
   FDatabaseId := ADatabaseReference.DatabaseId;
   FDatabaseName := ADatabaseReference.DisplayName;
   FDatabasePath := ADatabaseReference.DatabasePath;
   FBackupRunning := False;

   DatabaseLabel.Caption := 'Base de datos: ' + FDatabaseName;
   DatabasePathLabel.Caption := FDatabasePath;
   PopulateWeekdays;
   LoadSchedule;
   UpdateCredentialsStatus;
   StatusLabel.Caption := 'Listo';
end;

procedure TScheduleForm.LoadSchedule;
var
   Schedule  : TBackupSchedule;
   TimeValue : TTime;
begin
   Schedule := FConfigurationDatabase.GetBackupSchedule(FDatabaseId);

   ActiveCheckBox.Checked := Schedule.Active;
   IncrementalEnabledCheckBox.Checked := Schedule.IncrementalEnabled;
   DestinationEdit.Text := Schedule.DestinationPath;

   if (Schedule.FullBackupWeekday >= 1) and
      (Schedule.FullBackupWeekday <= 7) then begin
      FullWeekdayCombo.ItemIndex := Schedule.FullBackupWeekday - 1;
   end
   else begin
      FullWeekdayCombo.ItemIndex := 6;
   end;

   if not ParseScheduleTime(Schedule.FullBackupTime, TimeValue) then begin
      TimeValue := EncodeTime(3, 0, 0, 0);
   end;
   FullTimePicker.Time := TimeValue;

   if not ParseScheduleTime(Schedule.IncrementalTime, TimeValue) then begin
      TimeValue := EncodeTime(2, 0, 0, 0);
   end;
   IncrementalTimePicker.Time := TimeValue;

   RetentionEdit.Text := IntToStr(Schedule.RetentionChains);
   UpdateRunButtons;
end;

procedure TScheduleForm.PopulateWeekdays;
begin
   FullWeekdayCombo.Items.Clear;
   FullWeekdayCombo.Items.Add('Lunes');
   FullWeekdayCombo.Items.Add('Martes');
   FullWeekdayCombo.Items.Add('Mi'#233'rcoles');
   FullWeekdayCombo.Items.Add('Jueves');
   FullWeekdayCombo.Items.Add('Viernes');
   FullWeekdayCombo.Items.Add('S'#225'bado');
   FullWeekdayCombo.Items.Add('Domingo');
end;

procedure TScheduleForm.RunFullNowButtonClick(Sender: TObject);
begin
   ExecuteBackup(0);
end;

procedure TScheduleForm.RunIncrementalNowButtonClick(Sender: TObject);
begin
   ExecuteBackup(1);
end;

function TScheduleForm.SaveSchedule: Boolean;
var
   Destination   : string;
   Retention     : Integer;
   RetentionText : string;
   Schedule      : TBackupSchedule;
begin
   Result := False;
   if FullWeekdayCombo.ItemIndex < 0 then begin
      ShowError('Seleccione el d'#237'a de la semana para la copia completa.');
      Exit;
   end;

   RetentionText := Trim(RetentionEdit.Text);
   if not TryStrToInt(RetentionText, Retention) or (Retention < 1) then begin
      ShowError('Indique un n'#250'mero v'#225'lido de cadenas a conservar.');
      RetentionEdit.SetFocus;
      Exit;
   end;

   Destination := Trim(DestinationEdit.Text);
   if ActiveCheckBox.Checked and (Destination = '') then begin
      ShowError('Debe indicar un directorio de destino para activar la agenda.');
      DestinationEdit.SetFocus;
      Exit;
   end;
   if Destination <> '' then begin
      Destination := NormalizeDirectory(Destination);
   end;

   Schedule.DatabaseId := FDatabaseId;
   Schedule.Active := ActiveCheckBox.Checked;
   Schedule.IncrementalEnabled := IncrementalEnabledCheckBox.Checked;
   Schedule.DestinationPath := Destination;
   Schedule.FullBackupWeekday := FullWeekdayCombo.ItemIndex + 1;
   Schedule.FullBackupTime := FormatDateTime('hh:nn', FullTimePicker.Time);
   Schedule.IncrementalTime := FormatDateTime('hh:nn', IncrementalTimePicker.Time);
   Schedule.RetentionChains := Retention;

   try
      FConfigurationDatabase.SaveBackupSchedule(Schedule);
   except
      on E: Exception do begin
         ShowError('No se pudo guardar la configuraci'#243'n: ' + E.Message);
         Exit;
      end;
   end;
   Result := True;
end;

procedure TScheduleForm.ScheduleFormCloseQuery(Sender: TObject;
   var CanClose: Boolean);
begin
   if FBackupRunning then begin
      CanClose := False;
      MessageBox(Handle, PChar('Espere a que termine la copia en curso.'),
         CFirebirdBackupsCaption, MB_OK or MB_ICONINFORMATION);
   end;
end;

procedure TScheduleForm.SetBackupRunning(ARunning: Boolean);
begin
   FBackupRunning := ARunning;
   ActiveCheckBox.Enabled := not ARunning;
   CredentialsButton.Enabled := not ARunning;
   DestinationGroup.Enabled := not ARunning;
   FullBackupGroup.Enabled := not ARunning;
   IncrementalGroup.Enabled := not ARunning;
   RetentionGroup.Enabled := not ARunning;
   AcceptButton.Enabled := not ARunning;
   CancelButton.Enabled := not ARunning;
   UpdateRunButtons;
end;

procedure TScheduleForm.ShowError(const AMessage: string);
begin
   MessageBox(Handle, PChar(AMessage), CFirebirdBackupsCaption,
      MB_OK or MB_ICONERROR);
end;

procedure TScheduleForm.ShowInformation(const AMessage: string);
begin
   MessageBox(Handle, PChar(AMessage), CFirebirdBackupsCaption,
      MB_OK or MB_ICONINFORMATION);
end;

procedure TScheduleForm.UpdateCredentialsStatus;
var
   Credential   : TFirebirdCredential;
   ErrorMessage : string;
begin
   if LoadFirebirdCredential(FDatabaseId, Credential, ErrorMessage) then begin
      CredentialsStatusLabel.Caption := 'Credenciales guardadas: ' +
         Credential.UserName;
   end
   else if ErrorMessage <> '' then begin
      CredentialsStatusLabel.Caption := 'No se pudieron leer las credenciales';
   end
   else begin
      CredentialsStatusLabel.Caption := 'Sin credenciales guardadas';
   end;
end;

procedure TScheduleForm.UpdateRunButtons;
var
   HasDestination : Boolean;
begin
   HasDestination := Trim(DestinationEdit.Text) <> '';
   RunFullNowButton.Enabled := HasDestination and not FBackupRunning;
   RunIncrementalNowButton.Enabled := HasDestination and not FBackupRunning;
end;

end.
