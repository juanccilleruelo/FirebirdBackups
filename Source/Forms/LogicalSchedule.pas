unit LogicalSchedule;

interface

uses
  ConfigurationDatabase,
  FirebirdCredentials,
  Vcl.ComCtrls,
  Vcl.Controls,
  Vcl.ExtCtrls,
  Vcl.Forms,
  Vcl.StdCtrls;

type
  TLogicalScheduleForm = class(TForm)
  private
    FBackupRunning: Boolean;
    FCompletionUntil: TDateTime;
    FConfigurationDatabase: TConfigurationDatabase;
    FDatabaseId: Integer;
    FDatabaseName: string;
    FDatabasePath: string;
    FProgressCaptionShown: Boolean;
    procedure ExecuteBackup;
    function EnsureCredentials(out ACredential: TFirebirdCredential): Boolean;
    function GetDestinationPath(out ADestinationPath: string): Boolean;
    procedure LoadSchedule;
    procedure LogNotExecuted(const AReason: string;
      ASeverity: string = CActivitySeverityWarning);
    procedure PopulateScheduleControls;
    function SaveSchedule: Boolean;
    procedure SetBackupRunning(ARunning: Boolean);
    procedure ShowError(const AMessage: string);
    procedure UpdateBackupProgress;
    procedure UpdateCredentialsStatus;
    procedure UpdateRunButtons;
    procedure UpdateScheduleControls;
  public
    procedure Initialize(AConfigurationDatabase: TConfigurationDatabase;
      const ADatabaseReference: TDatabaseReference);
  published
    DatabaseLabel: TLabel;
    DatabasePathLabel: TLabel;
    LogicalActiveCheckBox: TCheckBox;
    ActiveHintLabel: TLabel;
    CredentialsStatusLabel: TLabel;
    CredentialsButton: TButton;
    ScheduleGroup: TGroupBox;
    WeeklyRadioButton: TRadioButton;
    MonthlyRadioButton: TRadioButton;
    WeekdayLabel: TLabel;
    WeekdayCombo: TComboBox;
    DayOfMonthLabel: TLabel;
    DayOfMonthCombo: TComboBox;
    TimeLabel: TLabel;
    TimePicker: TDateTimePicker;
    RunNowButton: TButton;
    FrequencyHintLabel: TLabel;
    DestinationGroup: TGroupBox;
    DestinationEdit: TEdit;
    BrowseDestinationButton: TButton;
    RetentionGroup: TGroupBox;
    RetentionLabel: TLabel;
    RetentionEdit: TEdit;
    RetentionHintLabel: TLabel;
    StatusLabel: TLabel;
    BackupProgressBar: TProgressBar;
    AcceptButton: TButton;
    CancelButton: TButton;
    ProgressTimer: TTimer;
    procedure AcceptButtonClick(Sender: TObject);
    procedure BrowseDestinationButtonClick(Sender: TObject);
    procedure CredentialsButtonClick(Sender: TObject);
    procedure DestinationEditChange(Sender: TObject);
    procedure FrequencyChange(Sender: TObject);
    procedure LogicalScheduleFormCloseQuery(Sender: TObject;
      var CanClose: Boolean);
    procedure ProgressTimerTimer(Sender: TObject);
    procedure RunNowButtonClick(Sender: TObject);
  end;

implementation

uses
   BackupRetention,
   BackupRuntime,
   Credentials,
   ExternalTool,
   FirebirdServerDetection,
   GbakExecutor,
   Localization,
   System.Classes,
   System.IOUtils,
   System.SysUtils,
   Vcl.Dialogs,
   Winapi.Windows;

{$R *.dfm}

const
   CFirebirdBackupsCaption = 'FirebirdBackups';
   CCompletionDisplaySeconds = 3;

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

procedure TLogicalScheduleForm.AcceptButtonClick(Sender: TObject);
begin
   if SaveSchedule then begin
      ModalResult := mrOk;
   end;
end;

procedure TLogicalScheduleForm.BrowseDestinationButtonClick(Sender: TObject);
var
   CurrentDirectory: string;
   DirectoryDialog : TFileOpenDialog;
begin
   DirectoryDialog := TFileOpenDialog.Create(Self);
   try
      DirectoryDialog.Title := Localize('Seleccionar directorio de destino');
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

procedure TLogicalScheduleForm.CredentialsButtonClick(Sender: TObject);
var
   CredentialsForm : TCredentialsForm;
begin
   CredentialsForm := TCredentialsForm.Create(Self);
   try
      CredentialsForm.Initialize(FConfigurationDatabase, FDatabaseId,
         FDatabaseName, FDatabasePath);
      CredentialsForm.ShowModal;
   finally
      CredentialsForm.Free;
   end;
   UpdateCredentialsStatus;
end;

procedure TLogicalScheduleForm.DestinationEditChange(Sender: TObject);
begin
   UpdateRunButtons;
end;

function TLogicalScheduleForm.EnsureCredentials(
   out ACredential: TFirebirdCredential): Boolean;
var
   CredentialsForm : TCredentialsForm;
   ErrorMessage    : string;
begin
   if LoadFirebirdCredential(FDatabaseId, ACredential, ErrorMessage) then begin
      if ValidateFirebirdCredential(ACredential, ErrorMessage) then begin
         Result := True;
         Exit;
      end;
   end;

   CredentialsForm := TCredentialsForm.Create(Self);
   try
      CredentialsForm.Initialize(FConfigurationDatabase, FDatabaseId,
         FDatabaseName, FDatabasePath);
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
      Exit;
   end;
   if not ValidateFirebirdCredential(ACredential, ErrorMessage) then begin
      ShowError(ErrorMessage);
      Result := False;
   end;
end;

procedure TLogicalScheduleForm.ExecuteBackup;
var
   Credential       : TFirebirdCredential;
   DestinationError : string;
   DestinationPath  : string;
   EnvironmentStatus: TFirebirdEnvironmentStatus;
   JobDatabaseId    : Integer;
   JobDatabaseName  : string;
   JobDestination   : string;
   JobRequest       : TGbakBackupRequest;
   Request          : TGbakBackupRequest;
   SourceSize       : Int64;
   Thread           : TThread;
   ToolPaths        : TToolPathSettings;
begin
   if FBackupRunning then begin
      Exit;
   end;

   if not GetDestinationPath(DestinationPath) then begin
      LogNotExecuted('no hay directorio de destino.');
      ShowError('Debe indicar un directorio de destino antes de ejecutar la copia l'#243'gica.');
      Exit;
   end;
   DestinationPath := NormalizeDirectory(DestinationPath);
   if not TDirectory.Exists(DestinationPath) then begin
      LogNotExecuted('el directorio de destino no existe.',
         CActivitySeverityError);
      ShowError('El directorio de destino no existe. Revise la ruta antes de ejecutar la copia l'#243'gica.');
      Exit;
   end;

   ToolPaths := FConfigurationDatabase.GetToolPaths;
   EnvironmentStatus := DetectFirebirdEnvironment(ToolPaths.GbakPath,
      ToolPaths.NbackupPath, ToolPaths.IsqlPath);
   if EnvironmentStatus.ServerState <> fssRunning then begin
      LogNotExecuted('el servidor Firebird no est'#225' en ejecuci'#243'n.');
      ShowError('El servidor Firebird no est'#225' en ejecuci'#243'n.');
      Exit;
   end;
   if (not EnvironmentStatus.GbakInstalled) or
      (EnvironmentStatus.GbakPath = '') then begin
      LogNotExecuted('no se encontr'#243' gbak.exe.');
      ShowError('No se encontr'#243' gbak.exe en la instalaci'#243'n local de Firebird.');
      Exit;
   end;

   if (not GetLocalFileSize(FDatabasePath, SourceSize)) or
      (SourceSize <= 0) then begin
      LogNotExecuted(
         'no se pudo determinar el tama'#241'o de la base de datos para comprobar el espacio libre.',
         CActivitySeverityError);
      ShowError('No se pudo determinar el tama'#241'o de la base de datos para comprobar el espacio libre.');
      Exit;
   end;
   DestinationError := CheckDestinationReady(DestinationPath, SourceSize);
   if DestinationError <> '' then begin
      LogNotExecuted(DestinationError, CActivitySeverityError);
      ShowError(DestinationError);
      Exit;
   end;

   if not EnsureCredentials(Credential) then begin
      LogNotExecuted('no se proporcionaron credenciales v'#225'lidas.');
      Exit;
   end;

   Request := Default(TGbakBackupRequest);
   Request.DatabaseId := FDatabaseId;
   Request.DatabaseName := FDatabaseName;
   Request.DatabasePath := FDatabasePath;
   Request.DestinationPath := DestinationPath;
   Request.AuthType := Credential.AuthType;
   Request.UserName := Credential.UserName;
   Request.Password := Credential.Password;
   Request.PasswordFile := Credential.PasswordFile;

   if not TryBeginBackup(FDatabaseId, bmGbak, 0, FDatabaseName,
      FDatabasePath) then begin
      LogNotExecuted('ya hay otra copia en curso.');
      ShowError('Ya hay una copia en curso para esta base de datos.');
      Exit;
   end;

   SetBackupRunning(True);
   FCompletionUntil := 0;
   FProgressCaptionShown := False;
   StatusLabel.Caption := Localize('Ejecutando copia l'#243'gica...');

   JobDatabaseId := FDatabaseId;
   JobDatabaseName := FDatabaseName;
   JobDestination := DestinationPath;
   JobRequest := Request;

   try
      Thread := TThread.CreateAnonymousThread(
         procedure
         var
            BackupResult : TGbakBackupResult;
            Callback     : TThreadProcedure;
            CleanupResult: TRetentionCleanupResult;
            Current      : TBackupSchedule;
            DiagnosticText: string;
            FailureText  : string;
            Outcome      : string;
            Recorded     : Boolean;
         begin
            try
               BackupResult := RunGbakBackup(EnvironmentStatus.GbakPath,
                  JobRequest);
            except
               on E: Exception do begin
                  BackupResult := Default(TGbakBackupResult);
                  BackupResult.ExitCode := -1;
                  BackupResult.StartedAt := Now;
                  BackupResult.FinishedAt := BackupResult.StartedAt;
                  BackupResult.ErrorMessage := E.Message;
               end;
            end;

            Callback :=
               procedure
               begin
                  try
                     try
                        SetBackupRunning(False);
                        if BackupResult.Success then begin
                           Outcome := 'success';
                        end
                        else begin
                           Outcome := 'failed';
                        end;
                        DiagnosticText :=
                           BuildGbakBackupDiagnostics(BackupResult);
                        Recorded := False;

                        try
                           FConfigurationDatabase.AddBackupRun(JobDatabaseId,
                              0, 0, JobDestination,
                              BackupResult.BackupFilePath,
                              BackupResult.StartedAt,
                              BackupResult.FinishedAt,
                              BackupResult.ExitCode, Outcome,
                              DiagnosticText, bmGbak,
                              BackupResult.SourceSize,
                              BackupResult.OutputSize);
                           Recorded := True;
                        except
                           on E: Exception do begin
                              ShowError('La copia ha terminado, pero no se pudo registrar: ' +
                                 E.Message);
                           end;
                        end;

                        try
                           if BackupResult.Success then begin
                              FConfigurationDatabase.AddActivityLog(
                                 JobDatabaseId, JobDatabaseName,
                                 CActivitySeveritySuccess, 'logical',
                                 'Copia l'#243'gica realizada correctamente.',
                                 BackupResult.BackupFilePath, 0);
                           end
                           else begin
                              FConfigurationDatabase.AddActivityLog(
                                 JobDatabaseId, JobDatabaseName,
                                 CActivitySeverityError, 'logical',
                                 'La copia l'#243'gica ha fallado.',
                                 DiagnosticText, 0);
                           end;
                           if BackupResult.Success and Recorded then begin
                              Current := FConfigurationDatabase.GetBackupSchedule(
                                 JobDatabaseId);
                              CleanupResult :=
                                 PerformLogicalRetentionCleanup(
                                    FConfigurationDatabase, JobDatabaseId,
                                    JobDestination, Current.LogicalRetention,
                                    False);
                              LogRetentionCleanup(FConfigurationDatabase,
                                 JobDatabaseId, JobDatabaseName,
                                 CleanupResult, bmGbak);
                              PruneRetiredLogicalHistory(
                                 FConfigurationDatabase, JobDatabaseId,
                                 Current.LogicalRetention);
                           end;
                        except
                           on E: Exception do begin
                              ShowError('No se pudo registrar el resultado o aplicar la ' +
                                 'retenci'#243'n: ' + E.Message);
                           end;
                        end;
                        if BackupResult.Success then begin
                           FCompletionUntil := Now +
                              CCompletionDisplaySeconds / SecsPerDay;
                           FProgressCaptionShown := False;
                           BackupProgressBar.Position := 100;
                           BackupProgressBar.Visible := True;
   StatusLabel.Caption := Localize('Copia l'#243'gica completada');
                        end
                        else begin
                           FCompletionUntil := 0;
                           StatusLabel.Caption :=
                              Localize('La copia l'#243'gica ha fallado.');
                           FailureText :=
                              'No se pudo realizar la copia l'#243'gica.';
                           if DiagnosticText <> '' then begin
                              FailureText := FailureText + sLineBreak +
                                 sLineBreak + DiagnosticText;
                           end;
                           ShowError(FailureText);
                        end;
                     except
                        on E: Exception do begin
                           ShowError('Error al finalizar la copia: ' +
                              E.Message);
                        end;
                     end;
                  finally
                     EndBackup(JobDatabaseId);
                  end;
               end;
            TThread.Queue(nil, Callback);
         end);
      Thread.Start;
   except
      on E: Exception do begin
         EndBackup(FDatabaseId);
         SetBackupRunning(False);
         LogNotExecuted('no se pudo iniciar el proceso: ' + E.Message);
         ShowError('No se pudo iniciar la copia l'#243'gica: ' + E.Message);
      end;
   end;
end;

procedure TLogicalScheduleForm.FrequencyChange(Sender: TObject);
begin
   UpdateScheduleControls;
end;

function TLogicalScheduleForm.GetDestinationPath(
   out ADestinationPath: string): Boolean;
begin
   ADestinationPath := Trim(DestinationEdit.Text);
   Result := ADestinationPath <> '';
end;

procedure TLogicalScheduleForm.Initialize(
   AConfigurationDatabase: TConfigurationDatabase;
   const ADatabaseReference: TDatabaseReference);
begin
   LocalizeForm(Self);
   FConfigurationDatabase := AConfigurationDatabase;
   FDatabaseId := ADatabaseReference.DatabaseId;
   FDatabaseName := ADatabaseReference.DisplayName;
   FDatabasePath := ADatabaseReference.DatabasePath;
   FBackupRunning := False;
   FCompletionUntil := 0;
   FProgressCaptionShown := False;

   DatabaseLabel.Caption := Localize('Base de datos: ') + FDatabaseName;
   DatabasePathLabel.Caption := FDatabasePath;
   PopulateScheduleControls;
   LoadSchedule;
   UpdateCredentialsStatus;
   StatusLabel.Caption := Localize('Listo');
   ProgressTimer.Enabled := True;
   UpdateBackupProgress;
end;

procedure TLogicalScheduleForm.LoadSchedule;
var
   Schedule  : TBackupSchedule;
   TimeValue : TTime;
begin
   Schedule := FConfigurationDatabase.GetBackupSchedule(FDatabaseId);

   LogicalActiveCheckBox.Checked := Schedule.LogicalActive;
   DestinationEdit.Text := Schedule.LogicalDestination;
   if Schedule.LogicalFrequency = lsfMonthly then begin
      MonthlyRadioButton.Checked := True;
   end
   else begin
      WeeklyRadioButton.Checked := True;
   end;
   if (Schedule.LogicalWeekday >= 1) and
      (Schedule.LogicalWeekday <= 7) then begin
      WeekdayCombo.ItemIndex := Schedule.LogicalWeekday - 1;
   end
   else begin
      WeekdayCombo.ItemIndex := 6;
   end;
   if (Schedule.LogicalDayOfMonth >= 1) and
      (Schedule.LogicalDayOfMonth <= 31) then begin
      DayOfMonthCombo.ItemIndex := Schedule.LogicalDayOfMonth - 1;
   end
   else begin
      DayOfMonthCombo.ItemIndex := 0;
   end;
   if not ParseScheduleTime(Schedule.LogicalTime, TimeValue) then begin
      TimeValue := EncodeTime(4, 0, 0, 0);
   end;
   TimePicker.Time := TimeValue;
   RetentionEdit.Text := IntToStr(Schedule.LogicalRetention);

   UpdateScheduleControls;
   UpdateRunButtons;
end;

procedure TLogicalScheduleForm.LogNotExecuted(const AReason: string;
   ASeverity: string);
begin
   if FConfigurationDatabase = nil then begin
      Exit;
   end;
   try
      FConfigurationDatabase.AddActivityLog(FDatabaseId, FDatabaseName,
         ASeverity, 'logical',
         'Copia l'#243'gica no ejecutada: ' + AReason, '', 0);
   except
      on E: Exception do begin
         StatusLabel.Caption :=
            Localize('No se pudo registrar el intento: ') + E.Message;
      end;
   end;
end;

procedure TLogicalScheduleForm.LogicalScheduleFormCloseQuery(
   Sender: TObject; var CanClose: Boolean);
begin
   if FBackupRunning then begin
      CanClose := False;
      MessageBox(Handle,
         PChar(Localize('Espere a que termine la copia l'#243'gica en curso.')),
         CFirebirdBackupsCaption, MB_OK or MB_ICONINFORMATION);
   end;
end;

procedure TLogicalScheduleForm.PopulateScheduleControls;
var
   Day : Integer;
begin
   WeekdayCombo.Items.Clear;
   WeekdayCombo.Items.Add(Localize('Lunes'));
   WeekdayCombo.Items.Add(Localize('Martes'));
   WeekdayCombo.Items.Add(Localize('Mi'#233'rcoles'));
   WeekdayCombo.Items.Add(Localize('Jueves'));
   WeekdayCombo.Items.Add(Localize('Viernes'));
   WeekdayCombo.Items.Add(Localize('S'#225'bado'));
   WeekdayCombo.Items.Add(Localize('Domingo'));
   DayOfMonthCombo.Items.Clear;
   for Day := 1 to 31 do begin
      DayOfMonthCombo.Items.Add(IntToStr(Day));
   end;
end;

procedure TLogicalScheduleForm.ProgressTimerTimer(Sender: TObject);
begin
   UpdateBackupProgress;
end;

procedure TLogicalScheduleForm.RunNowButtonClick(Sender: TObject);
begin
   ExecuteBackup;
end;

function TLogicalScheduleForm.SaveSchedule: Boolean;
var
   CleanupNeeded  : Boolean;
   CleanupResult  : TRetentionCleanupResult;
   Destination   : string;
   LockHandle    : THandle;
   MessageText   : string;
   Preview       : TRetentionCleanupResult;
   Retention     : Integer;
   RetentionText : string;
   Schedule      : TBackupSchedule;
begin
   Result := False;
   if WeeklyRadioButton.Checked and (WeekdayCombo.ItemIndex < 0) then begin
      ShowError('Seleccione el d'#237'a de la semana para la copia l'#243'gica.');
      Exit;
   end;
   if MonthlyRadioButton.Checked and (DayOfMonthCombo.ItemIndex < 0) then begin
      ShowError('Seleccione el d'#237'a del mes para la copia l'#243'gica.');
      Exit;
   end;

   RetentionText := Trim(RetentionEdit.Text);
   if not TryStrToInt(RetentionText, Retention) or (Retention < 1) then begin
      ShowError('Indique un n'#250'mero v'#225'lido de copias l'#243'gicas a conservar.');
      RetentionEdit.SetFocus;
      Exit;
   end;

   Destination := Trim(DestinationEdit.Text);
   if LogicalActiveCheckBox.Checked and (Destination = '') then begin
      ShowError('Debe indicar un directorio de destino para activar las copias l'#243'gicas.');
      DestinationEdit.SetFocus;
      Exit;
   end;
   if Destination <> '' then begin
      Destination := NormalizeDirectory(Destination);
   end;

   Schedule := FConfigurationDatabase.GetBackupSchedule(FDatabaseId);
   CleanupNeeded := (Retention < Schedule.LogicalRetention) and
      (Destination <> '');
   if CleanupNeeded then begin
      if IsDatabaseOperationActive(FDatabaseId) then begin
         ShowError('No se puede cambiar la retenci'#243'n mientras hay una ' +
            'operaci'#243'n en curso para esta base de datos.');
         Exit;
      end;
      Preview := PerformLogicalRetentionCleanup(FConfigurationDatabase,
         FDatabaseId, Destination, Retention, True);
      if Preview.ErrorMessage <> '' then begin
         ShowError('No se pudo preparar la limpieza de retenci'#243'n: ' +
            Preview.ErrorMessage);
         Exit;
      end;
      if Preview.ChainsSelected > 0 then begin
         MessageText := BuildRetentionChangeWarning(Preview,
            Schedule.LogicalRetention, Retention, bmGbak, Destination);
          if MessageBox(Handle, PChar(Localize(MessageText)), CFirebirdBackupsCaption,
            MB_YESNO or MB_ICONWARNING or MB_DEFBUTTON2) <> IDYES then begin
            Exit;
         end;
         if MessageBox(Handle,
            PChar(Localize(#191'Desea continuar y aplicar la nueva retenci'#243'n ahora?' +
               sLineBreak + sLineBreak +
               'Las copias indicadas se eliminar'#225'n definitivamente.')),
            CFirebirdBackupsCaption,
            MB_YESNO or MB_ICONWARNING or MB_DEFBUTTON2) <> IDYES then begin
            Exit;
         end;
         if IsDatabaseOperationActive(FDatabaseId) then begin
            ShowError('No se puede aplicar la retenci'#243'n mientras hay una ' +
               'operaci'#243'n en curso para esta base de datos.');
            Exit;
         end;
      end
      else begin
         CleanupNeeded := False;
      end;
   end;
   Schedule.LogicalActive := LogicalActiveCheckBox.Checked;
   if MonthlyRadioButton.Checked then begin
      Schedule.LogicalFrequency := lsfMonthly;
   end
   else begin
      Schedule.LogicalFrequency := lsfWeekly;
   end;
   Schedule.LogicalWeekday := WeekdayCombo.ItemIndex + 1;
   Schedule.LogicalDayOfMonth := DayOfMonthCombo.ItemIndex + 1;
   Schedule.LogicalTime := FormatDateTime('hh:nn', TimePicker.Time);
   Schedule.LogicalDestination := Destination;
   Schedule.LogicalRetention := Retention;

   LockHandle := 0;
   if CleanupNeeded then begin
      if not TryAcquireDatabaseLock(FDatabaseId, LockHandle) then begin
         ShowError('No se puede aplicar la retenci'#243'n mientras hay una ' +
            'operaci'#243'n en curso para esta base de datos.');
         Exit;
      end;
   end;
   try
      try
         FConfigurationDatabase.SaveBackupSchedule(Schedule);
      except
         on E: Exception do begin
            ShowError('No se pudo guardar la configuraci'#243'n: ' + E.Message);
            Exit;
         end;
      end;
      if CleanupNeeded then begin
         CleanupResult := PerformLogicalRetentionCleanup(FConfigurationDatabase,
            FDatabaseId, Destination, Retention, False);
         LogRetentionCleanup(FConfigurationDatabase, FDatabaseId,
            FDatabaseName, CleanupResult, bmGbak);
         PruneRetiredLogicalHistory(FConfigurationDatabase, FDatabaseId,
            Retention);
         if CleanupResult.ErrorMessage <> '' then begin
            ShowError('No se pudo completar la limpieza de retenci'#243'n: ' +
               CleanupResult.ErrorMessage);
         end;
      end;
      Result := True;
   finally
      if LockHandle <> 0 then begin
         ReleaseDatabaseLock(LockHandle);
      end;
   end;
end;

procedure TLogicalScheduleForm.SetBackupRunning(ARunning: Boolean);
begin
   FBackupRunning := ARunning;
   LogicalActiveCheckBox.Enabled := not ARunning;
   CredentialsButton.Enabled := not ARunning;
   ScheduleGroup.Enabled := not ARunning;
   DestinationGroup.Enabled := not ARunning;
   RetentionGroup.Enabled := not ARunning;
   AcceptButton.Enabled := not ARunning;
   CancelButton.Enabled := not ARunning;
   UpdateRunButtons;
end;

procedure TLogicalScheduleForm.ShowError(const AMessage: string);
begin
   MessageBox(Handle, PChar(Localize(AMessage)), CFirebirdBackupsCaption,
      MB_OK or MB_ICONERROR);
end;

procedure TLogicalScheduleForm.UpdateBackupProgress;
var
   Progress : TBackupProgressInfo;
begin
   if (FConfigurationDatabase = nil) or (ProgressTimer = nil) then begin
      Exit;
   end;
   if (GetBackupProgress(FDatabaseId, Progress)) and
      (Progress.Kind = bokBackup) and
      (Progress.Method = bmGbak) then begin
      FCompletionUntil := 0;
      BackupProgressBar.Position := Progress.Percent;
      BackupProgressBar.Visible := True;
      if (not FBackupRunning) and (not FProgressCaptionShown) then begin
   StatusLabel.Caption := Localize('Copia l'#243'gica en curso...');
         FProgressCaptionShown := True;
      end;
   end
   else if (FCompletionUntil > 0) and (Now < FCompletionUntil) then begin
      BackupProgressBar.Position := 100;
      BackupProgressBar.Visible := True;
   StatusLabel.Caption := Localize('Copia l'#243'gica completada');
   end
   else begin
      if FCompletionUntil > 0 then begin
         FCompletionUntil := 0;
   StatusLabel.Caption := Localize('Listo');
      end;
      BackupProgressBar.Visible := False;
      BackupProgressBar.Position := 0;
      if FProgressCaptionShown then begin
   StatusLabel.Caption := Localize('Listo');
         FProgressCaptionShown := False;
      end;
   end;
end;

procedure TLogicalScheduleForm.UpdateCredentialsStatus;
var
   Credential   : TFirebirdCredential;
   ErrorMessage : string;
begin
   if LoadFirebirdCredential(FDatabaseId, Credential, ErrorMessage) then begin
      case Credential.AuthType of
         fatServer:
            CredentialsStatusLabel.Caption :=
               Localize('Servidor: ') + Credential.UserName;
         fatFile:
            CredentialsStatusLabel.Caption :=
               Localize('Fichero: ') + Credential.UserName;
         fatWindows:
            CredentialsStatusLabel.Caption :=
               Localize('Windows: ') + Credential.UserName;
      end;
   end
   else if ErrorMessage <> '' then begin
      CredentialsStatusLabel.Caption :=
         Localize('No se pudieron leer las credenciales');
   end
   else begin
      CredentialsStatusLabel.Caption :=
         Localize('Sin credenciales guardadas');
   end;
end;

procedure TLogicalScheduleForm.UpdateRunButtons;
var
   HasDestination : Boolean;
begin
   HasDestination := Trim(DestinationEdit.Text) <> '';
   RunNowButton.Enabled := HasDestination and not FBackupRunning;
end;

procedure TLogicalScheduleForm.UpdateScheduleControls;
begin
   WeekdayCombo.Enabled := WeeklyRadioButton.Checked;
   DayOfMonthCombo.Enabled := MonthlyRadioButton.Checked;
end;

end.
