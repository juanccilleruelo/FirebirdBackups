unit Schedule;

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
  TScheduleForm = class(TForm)
  private
    FBackupRunning: Boolean;
    FCompletionUntil: TDateTime;
    FConfigurationDatabase: TConfigurationDatabase;
    FDatabaseId: Integer;
    FDatabaseName: string;
    FDatabasePath: string;
    FProgressCaptionShown: Boolean;
    procedure ExecuteBackup(ALevel: Integer);
    function EnsureCredentials(out ACredential: TFirebirdCredential): Boolean;
    function GetDestinationPath(out ADestinationPath: string): Boolean;
    procedure LoadSchedule;
    procedure LogNotExecuted(ALevel: Integer; const AReason: string;
      ASeverity: string = CActivitySeverityWarning);
    procedure PopulateWeekdays;
    function SaveSchedule: Boolean;
    procedure SetBackupRunning(ARunning: Boolean);
    procedure ShowError(const AMessage: string);
    procedure UpdateCredentialsStatus;
    procedure UpdateBackupProgress;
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
    BackupProgressBar: TProgressBar;
    AcceptButton: TButton;
    CancelButton: TButton;
    ProgressTimer: TTimer;
    procedure AcceptButtonClick(Sender: TObject);
    procedure BrowseDestinationButtonClick(Sender: TObject);
    procedure CredentialsButtonClick(Sender: TObject);
    procedure DestinationEditChange(Sender: TObject);
    procedure RunFullNowButtonClick(Sender: TObject);
    procedure RunIncrementalNowButtonClick(Sender: TObject);
    procedure ProgressTimerTimer(Sender: TObject);
    procedure ScheduleFormCloseQuery(Sender: TObject; var CanClose: Boolean);
  end;

implementation

uses
   BackupRetention,
   BackupRuntime,
   Credentials,
   ExternalTool,
   FirebirdServerDetection,
   Localization,
   NBackupExecutor,
   System.Classes,
   System.IOUtils,
   System.SysUtils,
   Vcl.Dialogs,
   Winapi.Windows;

{$R *.dfm}

const
   CFirebirdBackupsCaption = 'FirebirdBackups';
   CCompletionDisplaySeconds = 3;

function OperationName(ALevel: Integer): string;
begin
   if ALevel = 0 then begin
      Result := 'full';
   end
   else begin
      Result := 'incremental';
   end;
end;

function OperationTitle(ALevel: Integer): string;
begin
   if ALevel = 0 then begin
      Result := 'Full backup';
   end
   else begin
      Result := 'Incremental backup';
   end;
end;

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
      DirectoryDialog.Title := Localize('Select destination directory');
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
      CredentialsForm.Initialize(FConfigurationDatabase, FDatabaseId,
         FDatabaseName, FDatabasePath);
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
         ShowError('Could not load the stored credentials.');
      end;
      Exit;
   end;
   if not ValidateFirebirdCredential(ACredential, ErrorMessage) then begin
      ShowError(ErrorMessage);
      Result := False;
   end;
end;

procedure TScheduleForm.ExecuteBackup(ALevel: Integer);
var
   BaseRun           : TBackupRunReference;
   CleanupResult     : TRetentionCleanupResult;
   Credential        : TFirebirdCredential;
   DestinationError  : string;
   DestinationPath   : string;
   EnvironmentStatus : TFirebirdEnvironmentStatus;
   Request           : TNBackupRequest;
   SourceSize        : Int64;
   Thread            : TThread;
   ToolPaths         : TToolPathSettings;
begin
   if FBackupRunning then begin
      Exit;
   end;

   if not GetDestinationPath(DestinationPath) then begin
      LogNotExecuted(ALevel, 'there is no destination directory.');
      ShowError('You must specify a destination directory before running the backup.');
      Exit;
   end;
   DestinationPath := NormalizeDirectory(DestinationPath);
   if not TDirectory.Exists(DestinationPath) then begin
      LogNotExecuted(ALevel,
         'the destination directory does not exist.', CActivitySeverityError);
      ShowError('The destination directory does not exist. Check the path before running the backup.');
      Exit;
   end;

   ToolPaths := FConfigurationDatabase.GetToolPaths;
   EnvironmentStatus := DetectFirebirdEnvironment(ToolPaths.GbakPath,
      ToolPaths.NbackupPath, ToolPaths.IsqlPath);
   if EnvironmentStatus.ServerState <> fssRunning then begin
      LogNotExecuted(ALevel, 'the Firebird server is not running.');
      ShowError('The Firebird server is not running.');
      Exit;
   end;
   if (not EnvironmentStatus.NbackupInstalled) or
      (EnvironmentStatus.NbackupPath = '') then begin
      LogNotExecuted(ALevel, 'nbackup.exe was not found.');
      ShowError('Could not find nbackup.exe in the local Firebird installation.');
      Exit;
   end;

   BaseRun := Default(TBackupRunReference);
   if ALevel = 1 then begin
      if (not FConfigurationDatabase.GetLatestSuccessfulFullBackup(FDatabaseId, BaseRun)) or
         (not FileExists(BaseRun.BackupFilePath)) or
         (not SameText(NormalizeDirectory(BaseRun.DestinationPath), DestinationPath)) then begin
         LogNotExecuted(ALevel, 'there is no valid previous full backup.');
         ShowError('There is no previous full backup in the selected destination. ' +
            'Run a full backup first before launching an incremental one.');
         Exit;
      end;
   end;

   if (not GetLocalFileSize(FDatabasePath, SourceSize)) or (SourceSize <= 0) then begin
      LogNotExecuted(ALevel,
         'could not determine the database size to check free space.',
         CActivitySeverityError);
      ShowError('Could not determine the database size to check free space.');
      Exit;
   end;
   DestinationError := CheckDestinationReady(DestinationPath, SourceSize);
   if DestinationError <> '' then begin
      LogNotExecuted(ALevel, DestinationError, CActivitySeverityError);
      ShowError(DestinationError);
      Exit;
   end;

   if not EnsureCredentials(Credential) then begin
      LogNotExecuted(ALevel,
         'valid credentials were not provided.');
      Exit;
   end;

   Request.DatabaseId := FDatabaseId;
   Request.DatabaseName := FDatabaseName;
   Request.DatabasePath := FDatabasePath;
   Request.DestinationPath := DestinationPath;
   Request.Level := ALevel;
   Request.AuthType := Credential.AuthType;
   Request.UserName := Credential.UserName;
   Request.Password := Credential.Password;
   Request.PasswordFile := Credential.PasswordFile;

   if not TryBeginBackup(FDatabaseId, bmNBackup, ALevel, FDatabaseName,
      FDatabasePath) then begin
      LogNotExecuted(ALevel, 'there is already another backup in progress.');
      ShowError('There is already a backup in progress for this database.');
      Exit;
   end;

   SetBackupRunning(True);
   FCompletionUntil := 0;
   FProgressCaptionShown := False;
   if ALevel = 0 then begin
      StatusLabel.Caption := Localize('Running full backup...');
   end
   else begin
      StatusLabel.Caption := Localize('Running incremental backup...');
   end;

   try
      Thread := TThread.CreateAnonymousThread(
         procedure
         var
            BackupResult    : TNBackupResult;
            Callback        : TThreadProcedure;
            CurrentSchedule : TBackupSchedule;
            DiagnosticText  : string;
            FailureText     : string;
            Outcome         : string;
            Recorded        : Boolean;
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
                  try
                     try
                        SetBackupRunning(False);
                        if BackupResult.Success then begin
                           Outcome := 'success';
                        end
                        else begin
                           Outcome := 'failed';
                        end;
                        DiagnosticText := BuildNBackupDiagnostics(BackupResult);
                        Recorded := False;

                        try
                           FConfigurationDatabase.AddBackupRun(FDatabaseId, ALevel,
                              BaseRun.RunId, Request.DestinationPath,
                              BackupResult.BackupFilePath, BackupResult.StartedAt,
                              BackupResult.FinishedAt, BackupResult.ExitCode,
                              Outcome, DiagnosticText);
                           Recorded := True;
                        except
                           on E: Exception do begin
                              ShowError('The backup finished, but it could not be recorded: ' +
                                 E.Message);
                           end;
                        end;

                        try
                           if BackupResult.Success then begin
                              FConfigurationDatabase.AddActivityLog(FDatabaseId,
                                 FDatabaseName, CActivitySeveritySuccess,
                                 'backup', OperationTitle(ALevel) +
                                 ' completed successfully.',
                                 BackupResult.BackupFilePath, 0);
                           end
                           else begin
                              FConfigurationDatabase.AddActivityLog(FDatabaseId,
                                 FDatabaseName, CActivitySeverityError,
                                 'backup', 'The backup ' + OperationName(ALevel) +
                                 ' failed.', DiagnosticText, 0);
                           end;
                           if BackupResult.Success and (ALevel = 0) and Recorded then begin
                              CurrentSchedule :=
                                 FConfigurationDatabase.GetBackupSchedule(FDatabaseId);
                              CleanupResult := PerformRetentionCleanup(
                                 FConfigurationDatabase, FDatabaseId,
                                 Request.DestinationPath,
                                 CurrentSchedule.RetentionChains, False);
                              LogRetentionCleanup(FConfigurationDatabase,
                                 FDatabaseId, FDatabaseName, CleanupResult);
                              PruneRetiredBackupHistory(FConfigurationDatabase,
                                 FDatabaseId, CurrentSchedule.RetentionChains);
                           end;
                        except
                           on E: Exception do begin
                              ShowError('Could not record the result or apply the ' +
                                 'retention: ' + E.Message);
                           end;
                        end;
                        if BackupResult.Success then begin
                           FCompletionUntil := Now +
                              CCompletionDisplaySeconds / SecsPerDay;
                           FProgressCaptionShown := False;
                           BackupProgressBar.Position := 100;
                           BackupProgressBar.Visible := True;
         StatusLabel.Caption := Localize('Backup completed');
                        end
                        else begin
                           FCompletionUntil := 0;
         StatusLabel.Caption := Localize('The backup failed.');
                           FailureText := 'Could not perform the backup.';
                           if DiagnosticText <> '' then begin
                              FailureText := FailureText + sLineBreak + sLineBreak +
                                 DiagnosticText;
                           end;
                           ShowError(FailureText);
                        end;
                     except
                        on E: Exception do begin
                           ShowError('Error while finishing the backup: ' + E.Message);
                        end;
                     end;
                  finally
                     EndBackup(FDatabaseId);
                  end;
               end;
            TThread.Queue(nil, Callback);
         end);
      Thread.Start;
   except
      on E: Exception do begin
         EndBackup(FDatabaseId);
         SetBackupRunning(False);
         LogNotExecuted(ALevel,
            'could not start the process: ' + E.Message);
         ShowError('Could not start the backup: ' + E.Message);
      end;
   end;
end;

procedure TScheduleForm.LogNotExecuted(ALevel: Integer;
   const AReason: string; ASeverity: string);
begin
   if FConfigurationDatabase = nil then begin
      Exit;
   end;
   try
      FConfigurationDatabase.AddActivityLog(FDatabaseId, FDatabaseName,
         ASeverity, 'backup',
         OperationTitle(ALevel) + ' not executed: ' + AReason,
         '', 0);
   except
      on E: Exception do begin
         StatusLabel.Caption :=
            Localize('Could not record the attempt: ') + E.Message;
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
   LocalizeForm(Self);
   FConfigurationDatabase := AConfigurationDatabase;
   FDatabaseId := ADatabaseReference.DatabaseId;
   FDatabaseName := ADatabaseReference.DisplayName;
   FDatabasePath := ADatabaseReference.DatabasePath;
   FBackupRunning := False;
   FCompletionUntil := 0;
   FProgressCaptionShown := False;

   DatabaseLabel.Caption := Localize('Database: ') + FDatabaseName;
   DatabasePathLabel.Caption := FDatabasePath;
   PopulateWeekdays;
   LoadSchedule;
   UpdateCredentialsStatus;
   StatusLabel.Caption := Localize('Ready');
   ProgressTimer.Enabled := True;
   UpdateBackupProgress;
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
   FullWeekdayCombo.Items.Add(Localize('Monday'));
   FullWeekdayCombo.Items.Add(Localize('Tuesday'));
   FullWeekdayCombo.Items.Add(Localize('Wednesday'));
   FullWeekdayCombo.Items.Add(Localize('Thursday'));
   FullWeekdayCombo.Items.Add(Localize('Friday'));
   FullWeekdayCombo.Items.Add(Localize('Saturday'));
   FullWeekdayCombo.Items.Add(Localize('Sunday'));
end;

procedure TScheduleForm.RunFullNowButtonClick(Sender: TObject);
begin
   ExecuteBackup(0);
end;

procedure TScheduleForm.RunIncrementalNowButtonClick(Sender: TObject);
begin
   ExecuteBackup(1);
end;

procedure TScheduleForm.ProgressTimerTimer(Sender: TObject);
begin
   UpdateBackupProgress;
end;

function TScheduleForm.SaveSchedule: Boolean;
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
   if FullWeekdayCombo.ItemIndex < 0 then begin
      ShowError('Select the day of the week for the full backup.');
      Exit;
   end;

   RetentionText := Trim(RetentionEdit.Text);
   if not TryStrToInt(RetentionText, Retention) or (Retention < 1) then begin
      ShowError('Enter a valid number of chains to keep.');
      RetentionEdit.SetFocus;
      Exit;
   end;

   Destination := Trim(DestinationEdit.Text);
   if ActiveCheckBox.Checked and (Destination = '') then begin
      ShowError('You must specify a destination directory to enable the schedule.');
      DestinationEdit.SetFocus;
      Exit;
   end;
   if Destination <> '' then begin
      Destination := NormalizeDirectory(Destination);
   end;

   Schedule := FConfigurationDatabase.GetBackupSchedule(FDatabaseId);
   CleanupNeeded := (Retention < Schedule.RetentionChains) and
      (Destination <> '');
   if CleanupNeeded then begin
      if IsDatabaseOperationActive(FDatabaseId) then begin
         ShowError('Cannot change retention while there is an ' +
            'operation in progress for this database.');
         Exit;
      end;
      Preview := PerformRetentionCleanup(FConfigurationDatabase,
         FDatabaseId, Destination, Retention, True);
      if Preview.ErrorMessage <> '' then begin
         ShowError('Could not prepare the retention cleanup: ' +
            Preview.ErrorMessage);
         Exit;
      end;
      if Preview.ChainsSelected > 0 then begin
         MessageText := BuildRetentionChangeWarning(Preview,
            Schedule.RetentionChains, Retention, bmNBackup, Destination);
          if MessageBox(Handle, PChar(Localize(MessageText)), CFirebirdBackupsCaption,
            MB_YESNO or MB_ICONWARNING or MB_DEFBUTTON2) <> IDYES then begin
            Exit;
         end;
         if MessageBox(Handle,
            PChar(Localize('Do you want to continue and apply the new retention now?' +
               sLineBreak + sLineBreak +
               'The indicated backups will be permanently deleted.')),
            CFirebirdBackupsCaption,
            MB_YESNO or MB_ICONWARNING or MB_DEFBUTTON2) <> IDYES then begin
            Exit;
         end;
         if IsDatabaseOperationActive(FDatabaseId) then begin
            ShowError('Cannot apply retention while there is an ' +
               'operation in progress for this database.');
            Exit;
         end;
      end
      else begin
         CleanupNeeded := False;
      end;
   end;
   Schedule.Active := ActiveCheckBox.Checked;
   Schedule.IncrementalEnabled := IncrementalEnabledCheckBox.Checked;
   Schedule.DestinationPath := Destination;
   Schedule.FullBackupWeekday := FullWeekdayCombo.ItemIndex + 1;
   Schedule.FullBackupTime := FormatDateTime('hh:nn', FullTimePicker.Time);
   Schedule.IncrementalTime := FormatDateTime('hh:nn', IncrementalTimePicker.Time);
   Schedule.RetentionChains := Retention;

   LockHandle := 0;
   if CleanupNeeded then begin
      if not TryAcquireDatabaseLock(FDatabaseId, LockHandle) then begin
         ShowError('Cannot apply retention while there is an ' +
            'operation in progress for this database.');
         Exit;
      end;
   end;
   try
      try
         FConfigurationDatabase.SaveBackupSchedule(Schedule);
      except
         on E: Exception do begin
            ShowError('Could not save the configuration: ' + E.Message);
            Exit;
         end;
      end;
      if CleanupNeeded then begin
         CleanupResult := PerformRetentionCleanup(FConfigurationDatabase,
            FDatabaseId, Destination, Retention, False);
         LogRetentionCleanup(FConfigurationDatabase, FDatabaseId,
            FDatabaseName, CleanupResult);
         PruneRetiredBackupHistory(FConfigurationDatabase, FDatabaseId,
            Retention);
         if CleanupResult.ErrorMessage <> '' then begin
            ShowError('Could not complete the retention cleanup: ' +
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

procedure TScheduleForm.ScheduleFormCloseQuery(Sender: TObject;
   var CanClose: Boolean);
begin
   if FBackupRunning then begin
      CanClose := False;
      MessageBox(Handle,
         PChar(Localize('Wait for the backup in progress to finish.')),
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
   MessageBox(Handle, PChar(Localize(AMessage)), CFirebirdBackupsCaption,
      MB_OK or MB_ICONERROR);
end;

procedure TScheduleForm.UpdateBackupProgress;
var
   Progress : TBackupProgressInfo;
begin
   if (FConfigurationDatabase = nil) or (ProgressTimer = nil) then begin
      Exit;
   end;
   if (GetBackupProgress(FDatabaseId, Progress)) and
      (Progress.Kind = bokBackup) and
      (Progress.Method = bmNBackup) then begin
      FCompletionUntil := 0;
      BackupProgressBar.Position := Progress.Percent;
      BackupProgressBar.Visible := True;
      if (not FBackupRunning) and (not FProgressCaptionShown) then begin
         StatusLabel.Caption := Localize(OperationTitle(Progress.Level) +
            ' in progress...');
         FProgressCaptionShown := True;
      end;
   end
   else if (FCompletionUntil > 0) and (Now < FCompletionUntil) then begin
      BackupProgressBar.Position := 100;
      BackupProgressBar.Visible := True;
      StatusLabel.Caption := Localize('Backup completed');
   end
   else begin
      if FCompletionUntil > 0 then begin
         FCompletionUntil := 0;
         StatusLabel.Caption := Localize('Ready');
      end;
      BackupProgressBar.Visible := False;
      BackupProgressBar.Position := 0;
      if FProgressCaptionShown then begin
         StatusLabel.Caption := Localize('Ready');
         FProgressCaptionShown := False;
      end;
   end;
end;

procedure TScheduleForm.UpdateCredentialsStatus;
var
   Credential   : TFirebirdCredential;
   ErrorMessage : string;
begin
   if LoadFirebirdCredential(FDatabaseId, Credential, ErrorMessage) then begin
      case Credential.AuthType of
         fatServer:
            CredentialsStatusLabel.Caption :=
               Localize('Server: ') + Credential.UserName;
         fatFile:
            CredentialsStatusLabel.Caption :=
               Localize('File: ') + Credential.UserName;
         fatWindows:
            CredentialsStatusLabel.Caption :=
               Localize('Windows: ') + Credential.UserName;
      end;
   end
   else if ErrorMessage <> '' then begin
      CredentialsStatusLabel.Caption :=
         Localize('Could not read the credentials');
   end
   else begin
      CredentialsStatusLabel.Caption :=
         Localize('No stored credentials');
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
