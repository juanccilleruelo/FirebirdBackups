unit Main;

interface

uses
  About,
  ActivityLog,
  BackupAgeMonitor,
  BackupRestore,
  BackupScheduler,
  ConfigurationDatabase,
  System.Types,
  Vcl.Controls,
  Vcl.ComCtrls,
  Vcl.Dialogs,
  Vcl.ExtCtrls,
  Vcl.Forms,
  Vcl.Menus,
  Vcl.StdCtrls,
  System.Classes,
  Vcl.ToolWin,
  WindowsNotifications;

type
  TMainForm = class(TForm)
  private
    FActivityLogEntries: TActivityLogEntries;
    FActivityLogForm: TActivityLogForm;
    FActivityLogLastSeenId: Integer;
    FActivityLogLoaded: Boolean;
    FActivityLogLoadedDatabaseId: Integer;
    FActivityLogSelectedId: Integer;
    FBackupAgeMonitor: TBackupAgeMonitor;
    FBackupScheduler: TBackupScheduler;
    FBackupVerification: TBackupVerificationScheduler;
    FBackupHistorySignature: string;
    FConfigurationDatabase: TConfigurationDatabase;
    FLogicalStateImages: TImageList;
    FLoadingDatabases: Boolean;
    FLastNotifiedLogId: Integer;
    FNotificationService: TWindowsNotificationService;
    FServerRunning: Boolean;
    FServiceControlled: Boolean;
    procedure AddBackupDeletionLog(ADatabaseId: Integer;
      const ADatabaseName, ASeverity, AMessage, ADetail: string;
      const ACategory: string = 'backup');
    procedure AddRestoreLog(ADatabaseId: Integer;
      const ADatabaseName, ASeverity, AMessage, ADetail: string);
    procedure AddDatabaseNode(const ADatabaseReference: TDatabaseReference);
    function CanStartRestore(ADatabaseId: Integer): Boolean;
    function CanDeleteBackup(ADatabaseId: Integer): Boolean;
    function CanDeleteDatabase(ADatabaseId: Integer): Boolean;
    procedure DeleteBackupNode(ANode: TTreeNode);
    procedure DeleteDatabaseNode(ANode: TTreeNode);
    procedure EditDatabaseSchedule(ANode: TTreeNode);
    procedure EnsureLogicalStateImages;
    function FindBackupRun(ADatabaseId, ARunId: Integer;
      out ARun: TBackupRunInfo): Boolean;
    function GetDatabaseNodeId(ANode: TTreeNode): Integer;
    function GetRootDatabaseNode(ANode: TTreeNode): TTreeNode;
    function GetSelectedDatabaseId: Integer;
    function GetSelectedDatabaseName: string;
    procedure LoadDatabaseNodes;
    procedure NotifyNewActivity;
    procedure ReloadActivityLog(AForce: Boolean);
    procedure RefreshBackupNodes(AForce: Boolean = False);
    procedure RestoreBackupNode(ANode: TTreeNode);
    function ShowRetiredBackups: Boolean;
    procedure StopLocalRuntime;
    procedure SyncBackupRunNodes(ADatabaseNode: TTreeNode);
    procedure UpdateBackupNode(ANode: TTreeNode; const ARun: TBackupRunInfo);
    procedure UpdateActivityLogDetail;
    procedure UpdateBackupProgress;
    procedure UpdateDatabaseNodeState(ANode: TTreeNode);
    procedure UpdateFirebirdServerStatus;
    procedure UpdateSelectedDatabaseStatus;
  public
    procedure Configure(AConfigurationDatabase: TConfigurationDatabase;
      AEnsureService: Boolean = False);
    destructor Destroy; override;
  published
    MainMenu: TMainMenu;
    FileMenuItem: TMenuItem;
    FileExitMenuItem: TMenuItem;
    ViewMenuItem: TMenuItem;
    SettingsMenuItem: TMenuItem;
    ToolPathsMenuItem: TMenuItem;
    ServiceSettingsMenuItem: TMenuItem;
    NotificationSettingsMenuItem: TMenuItem;
    HelpMenuItem: TMenuItem;
    HelpAboutMenuItem: TMenuItem;
    DatabasePanel: TPanel;
    DatabaseToolBar: TToolBar;
    AddDatabaseToolButton: TToolButton;
    DatabaseToolBarSpacer: TBevel;
    ShowRetiredCheckBox: TCheckBox;
    DatabaseStateImages: TImageList;
    DatabaseTreeView: TTreeView;
    DatabaseStatusBar: TStatusBar;
    DatabaseSplitter: TSplitter;
    WorkspacePanel: TPanel;
    ServerStatusPanel: TPanel;
    ServerFoundImage: TImage;
    ServerNotFoundImage: TImage;
    ServerStatusTitleLabel: TLabel;
    ServerStatusDetailLabel: TLabel;
    GbakFoundImage: TImage;
    GbakNotFoundImage: TImage;
    GbakStatusLabel: TLabel;
    NbackupFoundImage: TImage;
    NbackupNotFoundImage: TImage;
    NbackupStatusLabel: TLabel;
    IsqlFoundImage: TImage;
    IsqlNotFoundImage: TImage;
    IsqlStatusLabel: TLabel;
    LogHeaderPanel: TPanel;
    LogHeaderLabel: TLabel;
    LogListView: TListView;
    LogDetailPanel: TPanel;
    LogDetailSplitter: TSplitter;
    LogDetailLabel: TLabel;
    LogDetailMemo: TMemo;
    BackupProgressPanel: TPanel;
    BackupProgressLabel: TLabel;
    BackupProgressBar: TProgressBar;
    ViewActivityLogMenuItem: TMenuItem;
    SchedulerTimer: TTimer;
    ActivityLogTimer: TTimer;
    ProgressTimer: TTimer;
    StatusBar: TStatusBar;
    OpenDatabaseDialog: TFileOpenDialog;
    DatabaseToolImages: TImageList;
    DatabaseContextMenu: TPopupMenu;
    EditScheduleMenuItem: TMenuItem;
    LogicalScheduleMenuItem: TMenuItem;
    DatabaseContextMenuSeparator: TMenuItem;
    DeleteDatabaseMenuItem: TMenuItem;
    BackupContextMenu: TPopupMenu;
    BackupContextHeaderMenuItem: TMenuItem;
    BackupContextMenuSeparator: TMenuItem;
    RestoreBackupMenuItem: TMenuItem;
    DeleteBackupMenuItem: TMenuItem;
    procedure AddDatabaseToolButtonClick(Sender: TObject);
    procedure ActivityLogListViewCustomDrawItem(Sender: TCustomListView;
      Item: TListItem; State: TCustomDrawState; var DefaultDraw: Boolean);
    procedure ActivityLogListViewCustomDrawSubItem(Sender: TCustomListView;
      Item: TListItem; SubItem: Integer; State: TCustomDrawState;
      var DefaultDraw: Boolean);
    procedure ActivityLogListViewSelectItem(Sender: TObject; Item: TListItem;
      Selected: Boolean);
    procedure ActivityLogTimerTimer(Sender: TObject);
    procedure DatabaseTreeViewChange(Sender: TObject; Node: TTreeNode);
    procedure DatabaseTreeViewContextPopup(Sender: TObject; MousePos: TPoint;
       var Handled: Boolean);
    procedure DatabaseTreeViewDblClick(Sender: TObject);
    procedure DeleteBackupMenuItemClick(Sender: TObject);
    procedure DeleteDatabaseMenuItemClick(Sender: TObject);
    procedure EditScheduleMenuItemClick(Sender: TObject);
    procedure LogicalScheduleMenuItemClick(Sender: TObject);
    procedure FileExitMenuItemClick(Sender: TObject);
    procedure HelpAboutMenuItemClick(Sender: TObject);
    procedure MainFormCloseQuery(Sender: TObject; var CanClose: Boolean);
    procedure NotificationSettingsMenuItemClick(Sender: TObject);
    procedure ProgressTimerTimer(Sender: TObject);
    procedure RestoreBackupMenuItemClick(Sender: TObject);
    procedure SchedulerTimerTimer(Sender: TObject);
    procedure ServiceSettingsMenuItemClick(Sender: TObject);
    procedure ShowRetiredCheckBoxClick(Sender: TObject);
    procedure ToolPathsMenuItemClick(Sender: TObject);
    procedure ViewActivityLogMenuItemClick(Sender: TObject);
  end;

var
  MainForm: TMainForm;

implementation

uses
   BackupService,
   BackupRetention,
   BackupRuntime,
   LogicalSchedule,
   Localization,
   NotificationSettings,
   Schedule,
   ServiceSettings,
   ToolPaths,
   FirebirdServerDetection,
   FirebirdCredentials,
   System.Generics.Collections,
   System.IOUtils,
   System.StrUtils,
   System.SysUtils,
   Vcl.Graphics,
   Vcl.ImgList,
   Vcl.Imaging.pngimage, { Registers PNG support for images stored in the DFM. }
   Winapi.Windows;

{$R *.dfm}

const
   CActiveStateImageIndex = 0;
   CInactiveStateImageIndex = 1;
   CLogicalInactiveStateImageIndex = 0;
   CLogicalActiveStateImageIndex = 1;

function ActivityCategoryName(const ACategory: string): string;
begin
   if SameText(ACategory, 'backup') then begin
      Result := Localize('Backup');
   end
   else if SameText(ACategory, 'logical') then begin
      Result := Localize('Logical backup');
   end
   else if SameText(ACategory, 'schedule') then begin
      Result := Localize('Schedule');
   end
   else if SameText(ACategory, 'connection') then begin
      Result := Localize('Connection');
   end
   else if SameText(ACategory, 'retention') then begin
      Result := Localize('Retention');
   end
   else if SameText(ACategory, 'restore') then begin
      Result := Localize('Restore');
   end
   else if SameText(ACategory, 'verify') then begin
      Result := Localize('Verification');
   end
   else begin
      Result := ACategory;
   end;
end;

function ActivitySeverityColor(const ASeverity: string): TColor;
begin
   if SameText(ASeverity, CActivitySeverityWarning) then begin
      Result := RGB(196, 98, 0);
   end
   else if SameText(ASeverity, CActivitySeverityError) then begin
      Result := RGB(184, 0, 0);
   end
   else begin
      Result := RGB(0, 128, 0);
   end;
end;

function ActivitySeverityName(const ASeverity: string): string;
begin
   if SameText(ASeverity, CActivitySeverityWarning) then begin
      Result := Localize('Warning');
   end
   else if SameText(ASeverity, CActivitySeverityError) then begin
      Result := Localize('Error');
   end
   else begin
      Result := Localize('Success');
   end;
end;

function BackupLevelName(ALevel: Integer): string;
begin
   if ALevel = 0 then begin
      Result := 'Full backup';
   end
   else begin
      Result := 'Incremental backup';
   end;
end;

function BackupRunNodeText(const ARun: TBackupRunInfo): string;
var
   RunTime : TDateTime;
begin
   if ARun.BackupMethod = bmGbak then begin
      Result := Localize('Logical');
   end
   else if ARun.BackupLevel = 0 then begin
      Result := Localize('Full');
   end
   else begin
      Result := Localize('Incremental');
   end;
   RunTime := ARun.StartedAt;
   if RunTime <= 0 then begin
      RunTime := ARun.FinishedAt;
   end;
   if RunTime > 0 then begin
      Result := Result + ' - ' + FormatDateTime('dd/mm/yyyy hh:nn', RunTime);
   end
   else begin
      Result := Result + Localize(' - unknown date');
   end;
   if ARun.RetiredAt > 0 then begin
      Result := Result + Localize(' (retired)');
   end;
end;

function BackupMenuHeaderText(ANode: TTreeNode): string;
var
   DashPosition : Integer;
begin
   if (Pos('Logical', ANode.Text) = 1) or
      (Pos('Logical', ANode.Text) = 1) then begin
      Result := Localize('Logical backup');
   end
   else if ANode.Level = 1 then begin
      Result := Localize('Full backup');
   end
   else begin
      Result := Localize('Incremental backup');
   end;
   DashPosition := Pos(' - ', ANode.Text);
   if DashPosition > 0 then begin
      Result := Result + ' - ' +
         Copy(ANode.Text, DashPosition + 3, Length(ANode.Text));
   end;
end;

procedure TMainForm.AddDatabaseToolButtonClick(Sender: TObject);
var
   DatabasePath : string;
   DisplayName  : string;
begin
   if not FServerRunning then begin
      Exit;
   end;

   OpenDatabaseDialog.DefaultFolder := ExtractFilePath(ParamStr(0));
   if not OpenDatabaseDialog.Execute then begin
      Exit;
   end;

   DatabasePath := OpenDatabaseDialog.FileName;
   DisplayName := TPath.GetFileNameWithoutExtension(DatabasePath);
   if FConfigurationDatabase.AddDatabase(DisplayName, DatabasePath) then begin
      LoadDatabaseNodes;
   end;
end;

procedure TMainForm.EnsureLogicalStateImages;

   procedure AddCircleImage(AColor, ABorderColor: TColor);
   var
      Bitmap : Vcl.Graphics.TBitmap;
   begin
      Bitmap := Vcl.Graphics.TBitmap.Create;
      try
         Bitmap.Width := 16;
         Bitmap.Height := 16;
         Bitmap.Canvas.Brush.Color := clFuchsia;
         Bitmap.Canvas.FillRect(Rect(0, 0, 16, 16));
         Bitmap.Canvas.Pen.Color := ABorderColor;
         Bitmap.Canvas.Brush.Color := AColor;
         Bitmap.Canvas.Ellipse(2, 2, 14, 14);
         FLogicalStateImages.AddMasked(Bitmap, clFuchsia);
      finally
         Bitmap.Free;
      end;
   end;

begin
   if FLogicalStateImages = nil then begin
      FLogicalStateImages := TImageList.Create(Self);
      FLogicalStateImages.ColorDepth := cd32Bit;
      FLogicalStateImages.Width := 16;
      FLogicalStateImages.Height := 16;
      AddCircleImage(RGB(176, 176, 176), RGB(96, 96, 96));
      AddCircleImage(RGB(40, 150, 64), RGB(24, 96, 40));
   end;
   DatabaseTreeView.StateImages := FLogicalStateImages;
end;

procedure TMainForm.AddDatabaseNode(const ADatabaseReference: TDatabaseReference);
var
   Node : TTreeNode;
begin
   Node := DatabaseTreeView.Items.Add(nil, ADatabaseReference.DisplayName);
   { Store the DB_ID in the node data so edit/delete actions can address the registration. }
   Node.Data := Pointer(NativeInt(ADatabaseReference.DatabaseId));
   UpdateDatabaseNodeState(Node);
   SyncBackupRunNodes(Node);
   DatabaseStatusBar.SimpleText := ADatabaseReference.DatabasePath;
end;

procedure TMainForm.Configure(AConfigurationDatabase: TConfigurationDatabase;
   AEnsureService: Boolean);
var
   ServiceError   : string;
   ServiceSettings: TServiceSettings;
   Settings       : TNotificationSettings;
begin
   LocalizeForm(Self);
   SchedulerTimer.Enabled := False;
   ActivityLogTimer.Enabled := False;
   ProgressTimer.Enabled := False;

   FConfigurationDatabase := AConfigurationDatabase;
   StopLocalRuntime;
   if FNotificationService <> nil then begin
      FNotificationService.Free;
      FNotificationService := nil;
   end;

   ServiceSettings := FConfigurationDatabase.GetServiceSettings;
   SetServiceCredentialMirrorEnabled(ServiceSettings.Enabled);
   if AEnsureService and ServiceSettings.Enabled then begin
      if not EnsureBackupService(ServiceError) then begin
         if ServiceError <> '' then begin
            MessageBox(Handle, PChar(Localize(ServiceError + sLineBreak + sLineBreak +
               'FirebirdBackups will continue running in the background ' +
               'while the interface is open.')),
               'FirebirdBackups', MB_OK or MB_ICONWARNING);
         end;
         ServiceSettings.Enabled := False;
         FConfigurationDatabase.SaveServiceSettings(ServiceSettings);
         SetServiceCredentialMirrorEnabled(False);
      end;
   end;
   FServiceControlled := QueryBackupService.State = bssRunning;
   if FServiceControlled then begin
      SetServiceCredentialMirrorEnabled(True);
   end;

   if not FServiceControlled then begin
      PruneAllRetiredBackupHistory(FConfigurationDatabase);
   end;
   EnsureLogicalStateImages;
   IsqlFoundImage.Picture.Assign(GbakFoundImage.Picture);
   IsqlNotFoundImage.Picture.Assign(GbakNotFoundImage.Picture);
   LoadDatabaseNodes;
   UpdateFirebirdServerStatus;
   if not FServiceControlled then begin
      FBackupScheduler := TBackupScheduler.Create(FConfigurationDatabase);
      FBackupScheduler.Initialize;
      FBackupVerification :=
         TBackupVerificationScheduler.Create(FConfigurationDatabase);
   end;
   Settings := FConfigurationDatabase.GetNotificationSettings;
   FNotificationService :=
      TWindowsNotificationService.Create(Application.Icon);
   FNotificationService.UpdateSettings(Settings);
   FLastNotifiedLogId := FConfigurationDatabase.GetLatestActivityLogId;
   if not FServiceControlled then begin
      FBackupAgeMonitor := TBackupAgeMonitor.Create(FConfigurationDatabase);
      FBackupAgeMonitor.UpdateSettings(Settings);
      FBackupAgeMonitor.Check(Now);
   end;
   SchedulerTimer.Enabled := True;
   ActivityLogTimer.Enabled := True;
   ProgressTimer.Enabled := True;
   UpdateBackupProgress;
end;

procedure TMainForm.StopLocalRuntime;
begin
   if FBackupVerification <> nil then begin
      FBackupVerification.Free;
      FBackupVerification := nil;
   end;
   if FBackupScheduler <> nil then begin
      FBackupScheduler.Free;
      FBackupScheduler := nil;
   end;
   if FBackupAgeMonitor <> nil then begin
      FBackupAgeMonitor.Free;
      FBackupAgeMonitor := nil;
   end;
end;

destructor TMainForm.Destroy;
begin
   if SchedulerTimer <> nil then begin
      SchedulerTimer.Enabled := False;
   end;
   if ActivityLogTimer <> nil then begin
      ActivityLogTimer.Enabled := False;
   end;
   if ProgressTimer <> nil then begin
      ProgressTimer.Enabled := False;
   end;
   FBackupScheduler.Free;
   FBackupVerification.Free;
   FNotificationService.Free;
   FBackupAgeMonitor.Free;
   inherited Destroy;
end;

procedure TMainForm.ActivityLogListViewCustomDrawItem(
   Sender: TCustomListView; Item: TListItem; State: TCustomDrawState;
   var DefaultDraw: Boolean);
begin
   if (Item <> nil) and (Item.Index >= 0) and
      (Item.Index < Length(FActivityLogEntries)) then begin
      Sender.Canvas.Font.Color :=
         ActivitySeverityColor(FActivityLogEntries[Item.Index].Severity);
   end;
   DefaultDraw := True;
end;

procedure TMainForm.ActivityLogListViewCustomDrawSubItem(
   Sender: TCustomListView; Item: TListItem; SubItem: Integer;
   State: TCustomDrawState; var DefaultDraw: Boolean);
begin
   if (Item <> nil) and (Item.Index >= 0) and
      (Item.Index < Length(FActivityLogEntries)) then begin
      Sender.Canvas.Font.Color :=
         ActivitySeverityColor(FActivityLogEntries[Item.Index].Severity);
   end;
   DefaultDraw := True;
end;

procedure TMainForm.ActivityLogListViewSelectItem(Sender: TObject;
   Item: TListItem; Selected: Boolean);
begin
   if (not Selected) or (Item = nil) then begin
      Exit;
   end;
   if (Item.Index >= 0) and (Item.Index < Length(FActivityLogEntries)) then begin
      FActivityLogSelectedId := FActivityLogEntries[Item.Index].LogId;
      UpdateActivityLogDetail;
   end;
end;

procedure TMainForm.ActivityLogTimerTimer(Sender: TObject);
begin
   ReloadActivityLog(False);
   RefreshBackupNodes;
   NotifyNewActivity;
end;

procedure TMainForm.NotifyNewActivity;
var
   Entries     : TActivityLogEntries;
   Index       : Integer;
   LatestLogId : Integer;
begin
   if (FConfigurationDatabase = nil) or (FNotificationService = nil) then begin
      Exit;
   end;

   Entries := FConfigurationDatabase.GetActivityLogEntries(200, 0);
   LatestLogId := FLastNotifiedLogId;
   try
      for Index := High(Entries) downto Low(Entries) do begin
         if Entries[Index].LogId > FLastNotifiedLogId then begin
            if Entries[Index].LogId > LatestLogId then begin
               LatestLogId := Entries[Index].LogId;
            end;
            FNotificationService.Notify(Entries[Index]);
         end;
      end;
   finally
      FLastNotifiedLogId := LatestLogId;
   end;
end;

procedure TMainForm.DatabaseTreeViewChange(Sender: TObject; Node: TTreeNode);
begin
   if FLoadingDatabases or (FConfigurationDatabase = nil) then begin
      Exit;
   end;
   UpdateSelectedDatabaseStatus;
   ReloadActivityLog(True);
end;

procedure TMainForm.DatabaseTreeViewContextPopup(Sender: TObject; MousePos: TPoint;
   var Handled: Boolean);
var
   Node : TTreeNode;
begin
   if not FServerRunning then begin
      Handled := True;
      Exit;
   end;

   if (MousePos.X < 0) or (MousePos.Y < 0) then begin
      Node := DatabaseTreeView.Selected;
   end
   else begin
      Node := DatabaseTreeView.GetNodeAt(MousePos.X, MousePos.Y);
   end;
   if (Node <> nil) and (Node.Level = 0) then begin
      DatabaseTreeView.Selected := Node;
      DatabaseTreeView.PopupMenu := DatabaseContextMenu;
   end
   else if (Node <> nil) and ((Node.Level = 1) or (Node.Level = 2)) then begin
      DatabaseTreeView.Selected := Node;
      BackupContextHeaderMenuItem.Caption := BackupMenuHeaderText(Node);
      if Node.Level = 1 then begin
         RestoreBackupMenuItem.Caption :=
            Localize('Generate database from this backup');
      end
      else begin
         RestoreBackupMenuItem.Caption :=
            Localize('Generate database up to this point');
      end;
      DatabaseTreeView.PopupMenu := BackupContextMenu;
   end
   else begin
      Handled := True;
   end;
end;

procedure TMainForm.DatabaseTreeViewDblClick(Sender: TObject);
var
   Node              : TTreeNode;
   CursorPosition    : TPoint;
   DatabaseTreePoint : TPoint;
begin
   if not FServerRunning then begin
      Exit;
   end;

   GetCursorPos(CursorPosition);
   DatabaseTreePoint := DatabaseTreeView.ScreenToClient(CursorPosition);
   Node := DatabaseTreeView.GetNodeAt(DatabaseTreePoint.X, DatabaseTreePoint.Y);
   if (Node <> nil) and (Node.Level = 0) then begin
      DatabaseTreeView.Selected := Node;
      EditDatabaseSchedule(Node);
   end;
end;

procedure TMainForm.RestoreBackupMenuItemClick(Sender: TObject);
var
   Node : TTreeNode;
begin
   Node := DatabaseTreeView.Selected;
   if (Node <> nil) and ((Node.Level = 1) or (Node.Level = 2)) then begin
      RestoreBackupNode(Node);
   end;
end;

procedure TMainForm.DeleteBackupMenuItemClick(Sender: TObject);
var
   Node : TTreeNode;
begin
   if not FServerRunning then begin
      Exit;
   end;

   Node := DatabaseTreeView.Selected;
   if (Node <> nil) and ((Node.Level = 1) or (Node.Level = 2)) then begin
      DeleteBackupNode(Node);
   end;
end;

procedure TMainForm.DeleteDatabaseMenuItemClick(Sender: TObject);
var
   Node : TTreeNode;
begin
   if not FServerRunning then begin
      Exit;
   end;

   Node := DatabaseTreeView.Selected;
   if (Node <> nil) and (Node.Level = 0) then begin
      DeleteDatabaseNode(Node);
   end;
end;

function TMainForm.CanDeleteBackup(ADatabaseId: Integer): Boolean;
begin
   Result := not IsDatabaseOperationActive(ADatabaseId);
   if not Result then begin
      MessageBox(Handle,
         PChar(Localize('Cannot delete a backup while an operation is in progress ' +
            'for this database.')),
         'FirebirdBackups', MB_OK or MB_ICONINFORMATION);
   end;
end;

function TMainForm.CanDeleteDatabase(ADatabaseId: Integer): Boolean;
begin
   Result := not IsDatabaseOperationActive(ADatabaseId);
   if not Result then begin
      MessageBox(Handle,
         PChar(Localize('Cannot delete the database while an operation is ' +
            'in progress.')),
         'FirebirdBackups', MB_OK or MB_ICONINFORMATION);
   end;
end;

procedure TMainForm.AddBackupDeletionLog(ADatabaseId: Integer;
   const ADatabaseName, ASeverity, AMessage, ADetail: string;
   const ACategory: string);
begin
   try
      FConfigurationDatabase.AddActivityLog(ADatabaseId, ADatabaseName,
         ASeverity, ACategory, AMessage, ADetail);
   except
      on E: Exception do begin
         MessageBox(Handle,
            PChar(Localize('Could not record the deletion activity: ') +
               E.Message),
            'FirebirdBackups', MB_OK or MB_ICONWARNING);
      end;
   end;
end;

procedure TMainForm.AddRestoreLog(ADatabaseId: Integer;
   const ADatabaseName, ASeverity, AMessage, ADetail: string);
begin
   try
      FConfigurationDatabase.AddActivityLog(ADatabaseId, ADatabaseName,
         ASeverity, 'restore', AMessage, ADetail);
   except
      on E: Exception do begin
         MessageBox(Handle,
            PChar(Localize('Could not record the restore activity: ') +
               E.Message),
            'FirebirdBackups', MB_OK or MB_ICONWARNING);
      end;
   end;
end;

function TMainForm.CanStartRestore(ADatabaseId: Integer): Boolean;
begin
   Result := True;
   if (FBackupVerification <> nil) and FBackupVerification.IsRunning then begin
      MessageBox(Handle,
         PChar(Localize('A restore verification is in progress. ' +
            'Wait for it to finish.')),
         'FirebirdBackups', MB_OK or MB_ICONINFORMATION);
      Result := False;
   end
   else if IsDatabaseOperationActive(ADatabaseId) then begin
      MessageBox(Handle,
         PChar(Localize('Cannot generate a database while an operation is ' +
            'in progress for this database.')),
         'FirebirdBackups', MB_OK or MB_ICONINFORMATION);
      Result := False;
   end;
end;

procedure TMainForm.RestoreBackupNode(ANode: TTreeNode);
var
   BackupDirectory : string;
   DatabaseId      : Integer;
   DatabaseName    : string;
   DirectoryDialog : TFileOpenDialog;
   EstimatedBytes  : Int64;
   IsFull          : Boolean;
   IsLogical       : Boolean;
   MessageText     : string;
   RestoreDirectory: string;
   RootNode        : TTreeNode;
   Run             : TBackupRunInfo;
   RunId           : Integer;
   Thread          : TThread;
begin
   if (ANode = nil) or ((ANode.Level <> 1) and (ANode.Level <> 2)) then begin
      Exit;
   end;
   RunId := Integer(NativeInt(ANode.Data));
   if RunId <= 0 then begin
      Exit;
   end;
   RootNode := GetRootDatabaseNode(ANode);
   if (RootNode = nil) or (RootNode.Level <> 0) then begin
      Exit;
   end;
   DatabaseId := GetDatabaseNodeId(RootNode);
   DatabaseName := RootNode.Text;
   if not CanStartRestore(DatabaseId) then begin
      Exit;
   end;
   if not FindBackupRun(DatabaseId, RunId, Run) then begin
      MessageBox(Handle,
         PChar(Localize('The selected backup was not found in the history.')),
         'FirebirdBackups', MB_OK or MB_ICONERROR);
      Exit;
   end;
   IsFull := Run.BackupLevel = 0;
   IsLogical := Run.BackupMethod = bmGbak;

   if IsLogical then begin
      MessageText :=
         'Generate a NEW database from this logical backup?' +
         sLineBreak + sLineBreak +
         'You will be asked for a destination folder and a new .fdb file ' +
         'will be created there, restoring this logical backup with gbak.' + sLineBreak +
         sLineBreak +
         'The original database will NOT be opened or modified. The ' +
         'backups will not be modified either.' + sLineBreak + sLineBreak +
         'The generated database will contain the data as of the backup date of ' +
         FormatDateTime('dd/mm/yyyy hh:nn', Run.StartedAt) +
         ', not later changes.';
   end
   else if IsFull then begin
      MessageText :=
         'Generate a NEW database from this full backup?' +
         sLineBreak + sLineBreak +
         'You will be asked for a destination folder and a new .fdb file ' +
         'will be created there, restoring this backup with nbackup.' + sLineBreak + sLineBreak +
         'The original database will NOT be opened or modified. The ' +
         'backups will not be modified either.' + sLineBreak + sLineBreak +
         'The generated database will contain the data as of the backup date of ' +
         FormatDateTime('dd/mm/yyyy hh:nn', Run.StartedAt) +
         ', not later changes.';
   end
   else begin
      MessageText :=
         'Generate a NEW database up to this incremental backup?' +
         sLineBreak + sLineBreak +
         'You will be asked for a destination folder and a new .fdb file ' +
         'will be created there, restoring the full base backup and this incremental backup.' +
         sLineBreak + sLineBreak +
         'The original database will NOT be opened or modified. The ' +
         'backups will not be modified either.' + sLineBreak + sLineBreak +
         'The generated database will contain the data up to the date of this ' +
         'incremental backup of ' + FormatDateTime('dd/mm/yyyy hh:nn', Run.StartedAt) +
         ', not later changes or later incrementals.';
   end;
    if MessageBox(Handle, PChar(Localize(MessageText)), 'FirebirdBackups',
      MB_YESNO or MB_ICONQUESTION or MB_DEFBUTTON2) <> IDYES then begin
      Exit;
   end;

   DirectoryDialog := TFileOpenDialog.Create(Self);
   try
      DirectoryDialog.Title :=
         Localize('Select folder for the generated database');
      DirectoryDialog.Options := [fdoPickFolders, fdoPathMustExist,
         fdoForceFileSystem];
      if TDirectory.Exists(Run.DestinationPath) then begin
         DirectoryDialog.DefaultFolder := Run.DestinationPath;
      end
      else begin
         BackupDirectory := ExtractFileDir(Run.BackupFilePath);
         if TDirectory.Exists(BackupDirectory) then begin
            DirectoryDialog.DefaultFolder := BackupDirectory;
         end;
      end;
      if not DirectoryDialog.Execute then begin
         Exit;
      end;
      RestoreDirectory := DirectoryDialog.FileName;
   finally
      DirectoryDialog.Free;
   end;

   if not CanStartRestore(DatabaseId) then begin
      Exit;
   end;
   EstimatedBytes := EstimateRestoreBytes(FConfigurationDatabase, DatabaseId,
      RunId);
   if not TryBeginRestore(DatabaseId, Run.BackupMethod, DatabaseName,
      EstimatedBytes) then begin
      MessageBox(Handle,
         PChar(Localize('There is already an operation in progress for this database.')),
         'FirebirdBackups', MB_OK or MB_ICONINFORMATION);
      Exit;
   end;

    StatusBar.SimpleText := Localize('Generating database...');
   try
      Thread := TThread.CreateAnonymousThread(
         procedure
         var
            Callback     : TThreadProcedure;
            DetailText   : string;
            ErrorText    : string;
            LogType      : string;
            RestoreResult: TBackupRestoreResult;
         begin
            RestoreResult := Default(TBackupRestoreResult);
            try
               RestoreResult := RestoreBackupRun(FConfigurationDatabase,
                  DatabaseId, RunId, RestoreDirectory);
            except
               on E: Exception do begin
                  RestoreResult := Default(TBackupRestoreResult);
                  RestoreResult.ErrorMessage := E.Message;
               end;
            end;

            Callback :=
               procedure
               var
                  K : Integer;
               begin
                  try
                     DetailText := '';
                     if RestoreResult.RestoredDatabasePath <> '' then begin
                        DetailText := 'Generated file: ' +
                           RestoreResult.RestoredDatabasePath;
                     end;
                     if Length(RestoreResult.BackupFilePaths) > 0 then begin
                        if DetailText <> '' then begin
                           DetailText := DetailText + sLineBreak;
                        end;
                        DetailText := DetailText + 'Backup files:';
                     end;
                     for K := Low(RestoreResult.BackupFilePaths) to
                        High(RestoreResult.BackupFilePaths) do begin
                        DetailText := DetailText + sLineBreak + '  ' +
                           RestoreResult.BackupFilePaths[K];
                     end;
                     if RestoreResult.Diagnostics <> '' then begin
                        if DetailText <> '' then begin
                           DetailText := DetailText + sLineBreak;
                        end;
                        DetailText := DetailText + RestoreResult.Diagnostics;
                     end;

                     if RestoreResult.Success then begin
                        if IsLogical then begin
                           LogType := 'logical';
                        end
                        else begin
                           LogType := IfThen(IsFull, 'full', 'incremental');
                        end;
                        AddRestoreLog(DatabaseId, DatabaseName,
                           CActivitySeveritySuccess,
                           'Database generated manually from a backup ' +
                           LogType + '.', DetailText);
                     end
                     else begin
                        ErrorText := RestoreResult.ErrorMessage;
                        if ErrorText = '' then begin
                           ErrorText := 'Unknown error.';
                        end;
                        if DetailText <> '' then begin
                           DetailText := DetailText + sLineBreak;
                        end;
                        AddRestoreLog(DatabaseId, DatabaseName,
                           CActivitySeverityError,
                           'Could not generate the database from the selected backup.',
                           DetailText + 'Error: ' + ErrorText);
                     end;
                     ReloadActivityLog(True);
                  finally
                     EndBackup(DatabaseId);
                      StatusBar.SimpleText := Localize('Ready');
                  end;

                  if RestoreResult.Success then begin
                     MessageBox(Handle,
                        PChar(Localize('Database generated successfully.' +
                           sLineBreak + sLineBreak + 'File:' +
                           sLineBreak +
                           RestoreResult.RestoredDatabasePath + sLineBreak +
                           sLineBreak +
                           'The original database was not modified.')),
                        'FirebirdBackups', MB_OK or MB_ICONINFORMATION);
                  end
                  else begin
                     ErrorText := RestoreResult.ErrorMessage;
                     if ErrorText = '' then begin
                        ErrorText := 'Unknown error.';
                     end;
                     MessageBox(Handle,
                        PChar(Localize('Could not generate the database.' +
                           sLineBreak + sLineBreak) + ErrorText),
                        'FirebirdBackups', MB_OK or MB_ICONERROR);
                  end;
               end;
            TThread.Queue(nil, Callback);
         end);
      Thread.Start;
   except
      on E: Exception do begin
         EndBackup(DatabaseId);
          StatusBar.SimpleText := Localize('Ready');
         AddRestoreLog(DatabaseId, DatabaseName, CActivitySeverityError,
            'Could not start database generation.',
            E.Message);
         ReloadActivityLog(True);
         MessageBox(Handle,
            PChar(Localize('Could not start database generation.' +
               sLineBreak + sLineBreak) + E.Message),
            'FirebirdBackups', MB_OK or MB_ICONERROR);
      end;
   end;
end;

procedure TMainForm.DeleteBackupNode(ANode: TTreeNode);
var
   DatabaseId   : Integer;
   DatabaseName : string;
   DeleteResult : TBackupDeletionResult;
   DetailText   : string;
   Index        : Integer;
   IsFull       : Boolean;
   IsLogical    : Boolean;
   LogCategory  : string;
   LogMessage   : string;
   MessageText  : string;
   RootNode     : TTreeNode;
   Run          : TBackupRunInfo;
   RunId        : Integer;
   Severity     : string;
begin
   if (ANode = nil) or ((ANode.Level <> 1) and (ANode.Level <> 2)) then begin
      Exit;
   end;
   RunId := Integer(NativeInt(ANode.Data));
   if RunId <= 0 then begin
      Exit;
   end;
   RootNode := GetRootDatabaseNode(ANode);
   if (RootNode = nil) or (RootNode.Level <> 0) then begin
      Exit;
   end;
   DatabaseId := GetDatabaseNodeId(RootNode);
   DatabaseName := RootNode.Text;

   if not CanDeleteBackup(DatabaseId) then begin
      Exit;
   end;
   if not FindBackupRun(DatabaseId, RunId, Run) then begin
      MessageBox(Handle,
         PChar(Localize('The selected backup was not found in the history.')),
         'FirebirdBackups', MB_OK or MB_ICONERROR);
      Exit;
   end;
   IsFull := Run.BackupLevel = 0;
   IsLogical := Run.BackupMethod = bmGbak;

   if IsLogical then begin
      MessageText :=
         'Delete this logical backup?' + sLineBreak + sLineBreak +
         'Its .fbk file will be permanently deleted from disk; this backup can ' +
         'no longer be restored. Only its trace will remain in the history: ' +
         'a record that it existed, marked as retired, but without the file ' +
         'on disk.';
   end
   else if IsFull then begin
      MessageText :=
         'Delete this full backup and all its incremental backups?' +
         sLineBreak + sLineBreak +
         'All .nbk files of this full backup and its incrementals will be ' +
         'permanently deleted from disk, so this chain can no longer be ' +
         'restored. Only its trace will remain in the history: ' +
         'a record that they existed, marked as retired, but without ' +
         'files on disk.';
   end
   else begin
      MessageText :=
         'Delete this incremental backup?' + sLineBreak + sLineBreak +
         'Its .nbk file will be permanently deleted from disk; this backup can ' +
         'no longer be restored. Only its trace will remain in the history: ' +
         'a record that it existed, marked as retired, but without files ' +
         'on disk.';
   end;
    if MessageBox(Handle, PChar(Localize(MessageText)), 'FirebirdBackups',
      MB_YESNO or MB_ICONQUESTION or MB_DEFBUTTON2) <> IDYES then begin
      Exit;
   end;
   if not CanDeleteBackup(DatabaseId) then begin
      Exit;
   end;

   DeleteResult := PerformBackupDeletion(FConfigurationDatabase, DatabaseId,
      RunId, IsFull and (not IsLogical));

   if DeleteResult.ErrorMessage <> '' then begin
      AddBackupDeletionLog(DatabaseId, DatabaseName,
         CActivitySeverityError,
         'Could not delete the selected backup.',
         DeleteResult.ErrorMessage);
      MessageBox(Handle,
         PChar(Localize('Could not delete the selected backup.' + sLineBreak +
            sLineBreak) + DeleteResult.ErrorMessage),
         'FirebirdBackups', MB_OK or MB_ICONERROR);
      Exit;
   end;

   if (DeleteResult.RunsRetired = 0) and
      (DeleteResult.FilesDeleted = 0) then begin
      MessageBox(Handle,
         PChar(Localize('The backup was already retired; there were no files to delete.')),
         'FirebirdBackups', MB_OK or MB_ICONINFORMATION);
      Exit;
   end;

   if IsLogical then begin
      LogMessage := Format(
         'Logical backup manually retired: %d record(s), %d file(s) deleted.',
         [DeleteResult.RunsRetired, DeleteResult.FilesDeleted]);
      LogCategory := 'logical';
   end
   else if IsFull then begin
      LogMessage := Format(
         'Full backup manually retired: %d record(s), %d file(s) deleted.',
         [DeleteResult.RunsRetired, DeleteResult.FilesDeleted]);
      LogCategory := 'backup';
   end
   else begin
      LogMessage := Format(
         'Incremental backup manually retired: %d file(s) deleted.',
         [DeleteResult.FilesDeleted]);
      LogCategory := 'backup';
   end;
   if DeleteResult.FilesMissing > 0 then begin
      Severity := CActivitySeverityWarning;
   end
   else begin
      Severity := CActivitySeveritySuccess;
   end;
   DetailText := '';
   for Index := Low(DeleteResult.AffectedFiles) to
      High(DeleteResult.AffectedFiles) do begin
      if DetailText <> '' then begin
         DetailText := DetailText + sLineBreak;
      end;
      DetailText := DetailText + DeleteResult.AffectedFiles[Index];
   end;
   if DeleteResult.FilesMissing > 0 then begin
      if DetailText <> '' then begin
         DetailText := DetailText + sLineBreak;
      end;
      DetailText := DetailText + Format('Missing files: %d.',
         [DeleteResult.FilesMissing]);
   end;
   AddBackupDeletionLog(DatabaseId, DatabaseName, Severity, LogMessage,
      DetailText, LogCategory);

   RefreshBackupNodes(True);
   ReloadActivityLog(True);
end;

procedure TMainForm.DeleteDatabaseNode(ANode: TTreeNode);
var
   DatabaseId  : Integer;
   MessageText : string;
begin
   DatabaseId := GetDatabaseNodeId(ANode);
   if DatabaseId <= 0 then begin
      Exit;
   end;
   if not CanDeleteDatabase(DatabaseId) then begin
      Exit;
   end;

   MessageText := Format(
      Localize(
         'Delete the entry "%s" from the backup registry?' + sLineBreak +
         sLineBreak +
         'Its schedule, stored credentials, its ' +
         'execution history and its activity log will also be deleted. Neither the backup ' +
         'files nor the database file will be deleted or modified ' +
         'at all.'),
      [ANode.Text]);
    if MessageBox(Handle, PChar(MessageText), 'FirebirdBackups',
      MB_YESNO or MB_ICONQUESTION or MB_DEFBUTTON2) <> IDYES then begin
      Exit;
   end;
   if not CanDeleteDatabase(DatabaseId) then begin
      Exit;
   end;

   if not FConfigurationDatabase.DeleteDatabase(DatabaseId) then begin
      MessageBox(Handle,
         PChar(Localize('Could not delete the registry entry.')),
         'FirebirdBackups', MB_OK or MB_ICONERROR);
      Exit;
   end;
   if not DeleteFirebirdCredential(DatabaseId) then begin
      MessageBox(Handle,
         PChar(Localize('Could not delete the stored credentials for the database.')),
         'FirebirdBackups', MB_OK or MB_ICONWARNING);
   end;
   LoadDatabaseNodes;
   if FActivityLogForm <> nil then begin
      FActivityLogForm.RefreshView;
   end;
end;

procedure TMainForm.EditDatabaseSchedule(ANode: TTreeNode);
var
   DatabaseId        : Integer;
   DatabaseReference : TDatabaseReference;
   ScheduleForm      : TScheduleForm;
begin
   DatabaseId := GetDatabaseNodeId(ANode);
   if DatabaseId <= 0 then begin
      Exit;
   end;
   if not FConfigurationDatabase.GetDatabaseById(DatabaseId, DatabaseReference) then begin
      MessageBox(Handle,
         PChar(Localize('The selected database was not found.')),
         'FirebirdBackups', MB_OK or MB_ICONERROR);
      Exit;
   end;
   ScheduleForm := TScheduleForm.Create(Self);
   try
      ScheduleForm.Initialize(FConfigurationDatabase, DatabaseReference);
      ScheduleForm.ShowModal;
   finally
      ScheduleForm.Free;
   end;
   UpdateDatabaseNodeState(ANode);
   RefreshBackupNodes;
end;

procedure TMainForm.EditScheduleMenuItemClick(Sender: TObject);
var
   Node : TTreeNode;
begin
   if not FServerRunning then begin
      Exit;
   end;

   Node := DatabaseTreeView.Selected;
   if (Node <> nil) and (Node.Level = 0) then begin
      EditDatabaseSchedule(Node);
   end;
end;

procedure TMainForm.LogicalScheduleMenuItemClick(Sender: TObject);
var
   DatabaseId        : Integer;
   DatabaseReference : TDatabaseReference;
   LogicalForm       : TLogicalScheduleForm;
   Node              : TTreeNode;
begin
   if not FServerRunning then begin
      Exit;
   end;

   Node := DatabaseTreeView.Selected;
   if (Node = nil) or (Node.Level <> 0) then begin
      Exit;
   end;
   DatabaseId := GetDatabaseNodeId(Node);
   if DatabaseId <= 0 then begin
      Exit;
   end;
   if not FConfigurationDatabase.GetDatabaseById(DatabaseId,
      DatabaseReference) then begin
      MessageBox(Handle,
         PChar(Localize('The selected database was not found.')),
         'FirebirdBackups', MB_OK or MB_ICONERROR);
      Exit;
   end;
   LogicalForm := TLogicalScheduleForm.Create(Self);
   try
      LogicalForm.Initialize(FConfigurationDatabase, DatabaseReference);
      LogicalForm.ShowModal;
   finally
      LogicalForm.Free;
   end;
   UpdateDatabaseNodeState(Node);
end;

procedure TMainForm.FileExitMenuItemClick(Sender: TObject);
begin
   Close;
end;

function TMainForm.FindBackupRun(ADatabaseId, ARunId: Integer;
   out ARun: TBackupRunInfo): Boolean;
var
   Index : Integer;
   Runs  : TBackupRunInfos;
begin
   Result := False;
   ARun := Default(TBackupRunInfo);
   Runs := FConfigurationDatabase.GetSuccessfulBackupRuns(ADatabaseId, True);
   for Index := Low(Runs) to High(Runs) do begin
      if Runs[Index].RunId = ARunId then begin
         ARun := Runs[Index];
         Result := True;
         Exit;
      end;
   end;
end;

function TMainForm.GetDatabaseNodeId(ANode: TTreeNode): Integer;
begin
   Result := Integer(NativeInt(ANode.Data));
end;

function TMainForm.GetRootDatabaseNode(ANode: TTreeNode): TTreeNode;
begin
   Result := ANode;
   while (Result <> nil) and (Result.Parent <> nil) do begin
      Result := Result.Parent;
   end;
end;

function TMainForm.GetSelectedDatabaseId: Integer;
var
   Node : TTreeNode;
begin
   Node := GetRootDatabaseNode(DatabaseTreeView.Selected);
   if (Node <> nil) and (Node.Level = 0) then begin
      Result := GetDatabaseNodeId(Node);
   end
   else begin
      Result := 0;
   end;
end;

function TMainForm.GetSelectedDatabaseName: string;
var
   Node : TTreeNode;
begin
   Node := GetRootDatabaseNode(DatabaseTreeView.Selected);
   if (Node <> nil) and (Node.Level = 0) then begin
      Result := Node.Text;
   end
   else begin
      Result := '';
   end;
end;

procedure TMainForm.HelpAboutMenuItemClick(Sender: TObject);
var
   AboutForm : TAboutForm;
begin
   AboutForm := TAboutForm.Create(Self);
    try
       LocalizeForm(AboutForm);
       AboutForm.ShowModal;
   finally
      AboutForm.Free;
   end;
end;

procedure TMainForm.NotificationSettingsMenuItemClick(Sender: TObject);
var
   Settings     : TNotificationSettings;
   SettingsForm : TNotificationSettingsForm;
begin
   if FConfigurationDatabase = nil then begin
      Exit;
   end;
   SettingsForm := TNotificationSettingsForm.Create(Self);
   try
      SettingsForm.Initialize(FConfigurationDatabase);
      if SettingsForm.ShowModal = mrOk then begin
         Settings := FConfigurationDatabase.GetNotificationSettings;
         if FNotificationService <> nil then begin
            FNotificationService.UpdateSettings(Settings);
         end;
         if FBackupAgeMonitor <> nil then begin
            FBackupAgeMonitor.UpdateSettings(Settings);
            FBackupAgeMonitor.Check(Now);
         end;
      end;
   finally
      SettingsForm.Free;
   end;
end;

procedure TMainForm.ServiceSettingsMenuItemClick(Sender: TObject);
var
   NewSettings    : TServiceSettings;
   OldSettings    : TServiceSettings;
   Reconfigured   : Boolean;
   ServiceError   : string;
   ServiceForm    : TServiceSettingsForm;
   Success        : Boolean;
   TimerWasEnabled: Boolean;
begin
   if FConfigurationDatabase = nil then begin
      Exit;
   end;
   if IsAnyBackupRunning or
      ((FBackupScheduler <> nil) and FBackupScheduler.IsRunning) or
      ((FBackupVerification <> nil) and FBackupVerification.IsRunning) then begin
      MessageBox(Handle,
         PChar(Localize('Cannot change service mode while a backup ' +
            'or a verification is in progress.')),
         'FirebirdBackups', MB_OK or MB_ICONINFORMATION);
      Exit;
   end;

   OldSettings := FConfigurationDatabase.GetServiceSettings;
   TimerWasEnabled := SchedulerTimer.Enabled;
   SchedulerTimer.Enabled := False;
   Reconfigured := False;
   try
      ServiceForm := TServiceSettingsForm.Create(Self);
      try
         ServiceForm.Initialize(FConfigurationDatabase);
         if ServiceForm.ShowModal <> mrOk then begin
            Exit;
         end;
      finally
         ServiceForm.Free;
      end;

      NewSettings := FConfigurationDatabase.GetServiceSettings;
      Success := True;
      if NewSettings.Enabled then begin
         StopLocalRuntime;
         if not EnsureBackupService(ServiceError) then begin
            Success := False;
            if ServiceError <> '' then begin
                MessageBox(Handle, PChar(Localize(ServiceError)), 'FirebirdBackups',
                  MB_OK or MB_ICONERROR);
            end;
         end;
      end
      else begin
         if not RemoveBackupService(ServiceError) then begin
            Success := False;
            if ServiceError <> '' then begin
                MessageBox(Handle, PChar(Localize(ServiceError)), 'FirebirdBackups',
                  MB_OK or MB_ICONERROR);
            end;
         end;
      end;
      if not Success then begin
         FConfigurationDatabase.SaveServiceSettings(OldSettings);
      end;
      Configure(FConfigurationDatabase, False);
      Reconfigured := True;
   finally
      if not Reconfigured then begin
         SchedulerTimer.Enabled := TimerWasEnabled;
      end;
   end;
end;

procedure TMainForm.ToolPathsMenuItemClick(Sender: TObject);
var
   ToolPathsForm: TToolPathsForm;
begin
   if FConfigurationDatabase = nil then begin
      Exit;
   end;
   ToolPathsForm := TToolPathsForm.Create(Self);
   try
      ToolPathsForm.Initialize(FConfigurationDatabase);
      if ToolPathsForm.ShowModal = mrOk then begin
         UpdateFirebirdServerStatus;
      end;
   finally
      ToolPathsForm.Free;
   end;
end;

procedure TMainForm.LoadDatabaseNodes;
var
   DatabaseReference  : TDatabaseReference;
   DatabaseReferences : TDatabaseReferences;
   Index              : Integer;
   Node               : TTreeNode;
   SelectedDatabaseId : Integer;
   SelectedNode       : TTreeNode;
begin
   SelectedDatabaseId := GetSelectedDatabaseId;
   FLoadingDatabases := True;
   DatabaseTreeView.Items.BeginUpdate;
   try
      DatabaseTreeView.Items.Clear;
      DatabaseReferences := FConfigurationDatabase.GetDatabases;
      for DatabaseReference in DatabaseReferences do begin
         AddDatabaseNode(DatabaseReference);
      end;
      if Length(DatabaseReferences) = 0 then begin
          DatabaseStatusBar.SimpleText := Localize('No databases registered');
      end;

      SelectedNode := nil;
      if SelectedDatabaseId > 0 then begin
         for Index := 0 to DatabaseTreeView.Items.Count - 1 do begin
            Node := DatabaseTreeView.Items[Index];
            if (Node.Level = 0) and
               (GetDatabaseNodeId(Node) = SelectedDatabaseId) then begin
               SelectedNode := Node;
               Break;
            end;
         end;
      end;
      if (SelectedNode = nil) and (DatabaseTreeView.Items.Count > 0) then begin
         SelectedNode := DatabaseTreeView.Items[0];
      end;
      if SelectedNode <> nil then begin
         DatabaseTreeView.Selected := SelectedNode;
      end;
   finally
      DatabaseTreeView.Items.EndUpdate;
      FLoadingDatabases := False;
   end;

   FBackupHistorySignature :=
      FConfigurationDatabase.GetBackupHistorySignature;
   UpdateSelectedDatabaseStatus;
   ReloadActivityLog(True);
end;

procedure TMainForm.UpdateBackupNode(ANode: TTreeNode;
   const ARun: TBackupRunInfo);
begin
   ANode.Text := BackupRunNodeText(ARun);
   ANode.ImageIndex := -1;
   ANode.SelectedIndex := -1;
   ANode.StateIndex := -1;
end;

procedure TMainForm.RefreshBackupNodes(AForce: Boolean);
var
   Node      : TTreeNode;
   Signature : string;
begin
   if (FConfigurationDatabase = nil) or FLoadingDatabases then begin
      Exit;
   end;

   Signature := FConfigurationDatabase.GetBackupHistorySignature;
   if (not AForce) and (Signature = FBackupHistorySignature) then begin
      Exit;
   end;

   DatabaseTreeView.Items.BeginUpdate;
   try
      Node := DatabaseTreeView.Items.GetFirstNode;
      while Node <> nil do begin
         if Node.Level = 0 then begin
            SyncBackupRunNodes(Node);
         end;
         Node := Node.GetNextSibling;
      end;
   finally
      DatabaseTreeView.Items.EndUpdate;
   end;
   FBackupHistorySignature := Signature;
end;

function TMainForm.ShowRetiredBackups: Boolean;
begin
   Result := (ShowRetiredCheckBox = nil) or ShowRetiredCheckBox.Checked;
end;

procedure TMainForm.SyncBackupRunNodes(ADatabaseNode: TTreeNode);
var
   BaseNode   : TTreeNode;
   BeforeNode : TTreeNode;
   ChildNode  : TTreeNode;
   DatabaseId : Integer;
   Existing   : TDictionary<Integer, TTreeNode>;
   FullNode   : TTreeNode;
   GrandChild : TTreeNode;
   Index      : Integer;
   NextChild  : TTreeNode;
   NextGrand  : TTreeNode;
   Run        : TBackupRunInfo;
   RunLookup  : TDictionary<Integer, Byte>;
   Runs       : TBackupRunInfos;
   RunId      : Integer;

   procedure CollectExistingNodes(AParent: TTreeNode);
   var
      Node      : TTreeNode;
      NodeRunId : Integer;
   begin
      Node := AParent.GetFirstChild;
      while Node <> nil do begin
         NodeRunId := Integer(NativeInt(Node.Data));
         if NodeRunId > 0 then begin
            Existing.AddOrSetValue(NodeRunId, Node);
            CollectExistingNodes(Node);
         end;
         Node := Node.GetNextSibling;
      end;
   end;

   function SelectedIsWithin(ANode: TTreeNode): Boolean;
   var
      CurrentNode : TTreeNode;
   begin
      Result := False;
      CurrentNode := DatabaseTreeView.Selected;
      while CurrentNode <> nil do begin
         if CurrentNode = ANode then begin
            Result := True;
            Exit;
         end;
         CurrentNode := CurrentNode.Parent;
      end;
   end;

   function FindInsertBefore(AParent: TTreeNode;
      ARunId: Integer): TTreeNode;
   var
      Node : TTreeNode;
   begin
      Result := nil;
      Node := AParent.GetFirstChild;
      while Node <> nil do begin
         if Integer(NativeInt(Node.Data)) > ARunId then begin
            Result := Node;
            Exit;
         end;
         Node := Node.GetNextSibling;
      end;
   end;
begin
   if (ADatabaseNode = nil) or (ADatabaseNode.Level <> 0) or
      (FConfigurationDatabase = nil) then begin
      Exit;
   end;

   DatabaseId := GetDatabaseNodeId(ADatabaseNode);
   if DatabaseId <= 0 then begin
      Exit;
   end;

   Runs := FConfigurationDatabase.GetSuccessfulBackupRuns(DatabaseId,
      ShowRetiredBackups);
   RunLookup := TDictionary<Integer, Byte>.Create;
   try
      for Index := Low(Runs) to High(Runs) do begin
         RunLookup.AddOrSetValue(Runs[Index].RunId, 0);
      end;

      ChildNode := ADatabaseNode.GetFirstChild;
      while ChildNode <> nil do begin
         NextChild := ChildNode.GetNextSibling;
         RunId := Integer(NativeInt(ChildNode.Data));
         if (RunId > 0) and (not RunLookup.ContainsKey(RunId)) then begin
            if SelectedIsWithin(ChildNode) then begin
               DatabaseTreeView.Selected := ADatabaseNode;
            end;
            ChildNode.Delete;
         end
         else begin
            GrandChild := ChildNode.GetFirstChild;
            while GrandChild <> nil do begin
               NextGrand := GrandChild.GetNextSibling;
               RunId := Integer(NativeInt(GrandChild.Data));
               if (RunId > 0) and (not RunLookup.ContainsKey(RunId)) then begin
                  if SelectedIsWithin(GrandChild) then begin
                     DatabaseTreeView.Selected := ADatabaseNode;
                  end;
                  GrandChild.Delete;
               end;
               GrandChild := NextGrand;
            end;
         end;
         ChildNode := NextChild;
      end;
   finally
      RunLookup.Free;
   end;

   Existing := TDictionary<Integer, TTreeNode>.Create;
   try
      CollectExistingNodes(ADatabaseNode);

      for Index := Low(Runs) to High(Runs) do begin
         Run := Runs[Index];
         if Run.BackupLevel = 0 then begin
            if Existing.TryGetValue(Run.RunId, FullNode) then begin
               UpdateBackupNode(FullNode, Run);
            end
            else begin
               FullNode := DatabaseTreeView.Items.AddChild(ADatabaseNode,
                  BackupRunNodeText(Run));
               FullNode.Data := Pointer(NativeInt(Run.RunId));
               UpdateBackupNode(FullNode, Run);
               BeforeNode := FindInsertBefore(ADatabaseNode, Run.RunId);
               if BeforeNode <> nil then begin
                  FullNode.MoveTo(BeforeNode, naInsert);
               end;
               Existing.Add(Run.RunId, FullNode);
            end;
         end;
      end;

      for Index := Low(Runs) to High(Runs) do begin
         Run := Runs[Index];
         if Run.BackupLevel <> 0 then begin
            if Existing.TryGetValue(Run.RunId, ChildNode) then begin
               UpdateBackupNode(ChildNode, Run);
            end
            else begin
               BaseNode := nil;
               if Run.ChainBaseRunId > 0 then begin
                  Existing.TryGetValue(Run.ChainBaseRunId, BaseNode);
               end;
               if (BaseNode = nil) or (BaseNode.Level <> 1) then begin
                  Continue;
               end;
               ChildNode := DatabaseTreeView.Items.AddChild(BaseNode,
                  BackupRunNodeText(Run));
               ChildNode.Data := Pointer(NativeInt(Run.RunId));
               UpdateBackupNode(ChildNode, Run);
               BeforeNode := FindInsertBefore(BaseNode, Run.RunId);
               if BeforeNode <> nil then begin
                  ChildNode.MoveTo(BeforeNode, naInsert);
               end;
               Existing.Add(Run.RunId, ChildNode);
            end;
         end;
      end;
   finally
      Existing.Free;
   end;
end;

procedure TMainForm.MainFormCloseQuery(Sender: TObject; var CanClose: Boolean);
begin
   if IsAnyBackupRunning then begin
      CanClose := False;
      MessageBox(Handle,
         PChar(Localize('An operation is in progress. Wait for it to finish before closing the application.')),
         'FirebirdBackups', MB_OK or MB_ICONINFORMATION);
   end
   else if (FBackupVerification <> nil) and
      FBackupVerification.IsRunning then begin
      CanClose := False;
      MessageBox(Handle,
         PChar(Localize('A restore verification is in progress. ' +
            'Wait for it to finish before closing the application.')),
         'FirebirdBackups', MB_OK or MB_ICONINFORMATION);
   end;
end;

procedure TMainForm.ProgressTimerTimer(Sender: TObject);
begin
   UpdateBackupProgress;
end;

procedure TMainForm.ReloadActivityLog(AForce: Boolean);
var
   DatabaseId      : Integer;
   Entry           : TActivityLogEntry;
   Index           : Integer;
   Item            : TListItem;
   LatestLogId     : Integer;
   MessageText     : string;
   NewEntries      : TActivityLogEntries;
   PreviousIndex   : Integer;
   SelectedIndex   : Integer;
begin
   if FConfigurationDatabase = nil then begin
      Exit;
   end;
   try
      DatabaseId := GetSelectedDatabaseId;
      LatestLogId := FConfigurationDatabase.GetLatestActivityLogId;

      if DatabaseId <= 0 then begin
         FActivityLogEntries := nil;
         FActivityLogLoaded := False;
         FActivityLogLoadedDatabaseId := 0;
         FActivityLogSelectedId := 0;
         FActivityLogLastSeenId := LatestLogId;
          LogHeaderLabel.Caption := Localize('Activity log');
         LogListView.Items.Clear;
         LogDetailMemo.Text := '';
         Exit;
      end;

      if (not AForce) and FActivityLogLoaded and
         (DatabaseId = FActivityLogLoadedDatabaseId) and
         (LatestLogId = FActivityLogLastSeenId) then begin
         Exit;
      end;

      if DatabaseId <> FActivityLogLoadedDatabaseId then begin
         FActivityLogSelectedId := 0;
      end
      else if LogListView.Selected <> nil then begin
         PreviousIndex := LogListView.Selected.Index;
         if (PreviousIndex >= 0) and
            (PreviousIndex < Length(FActivityLogEntries)) then begin
            FActivityLogSelectedId :=
               FActivityLogEntries[PreviousIndex].LogId;
         end;
      end;

      NewEntries := FConfigurationDatabase.GetActivityLogEntries(500, DatabaseId);
      FActivityLogEntries := NewEntries;
      FActivityLogLoadedDatabaseId := DatabaseId;
      FActivityLogLastSeenId := LatestLogId;
      FActivityLogLoaded := True;

      LogListView.Items.BeginUpdate;
      try
         LogListView.Items.Clear;
         for Index := Low(FActivityLogEntries) to High(FActivityLogEntries) do begin
            Entry := FActivityLogEntries[Index];
            Item := LogListView.Items.Add;
            Item.Caption := FormatDateTime('dd/mm/yyyy hh:nn:ss',
               Entry.LoggedAt);
            Item.SubItems.Add(ActivityCategoryName(Entry.Category));
            Item.SubItems.Add(ActivitySeverityName(Entry.Severity));
            MessageText := StringReplace(Entry.Message, sLineBreak, ' ',
               [rfReplaceAll]);
            MessageText := StringReplace(MessageText, #13, ' ', [rfReplaceAll]);
            Item.SubItems.Add(Localize(MessageText));
         end;
      finally
         LogListView.Items.EndUpdate;
      end;

      SelectedIndex := -1;
      if FActivityLogSelectedId > 0 then begin
         for Index := Low(FActivityLogEntries) to High(FActivityLogEntries) do begin
            if FActivityLogEntries[Index].LogId = FActivityLogSelectedId then begin
               SelectedIndex := Index;
               Break;
            end;
         end;
      end;
      if SelectedIndex < 0 then begin
         FActivityLogSelectedId := 0;
         if Length(FActivityLogEntries) > 0 then begin
            SelectedIndex := 0;
         end;
      end;

      if SelectedIndex >= 0 then begin
         LogListView.ItemIndex := SelectedIndex;
         LogListView.Selected := LogListView.Items[SelectedIndex];
         FActivityLogSelectedId := FActivityLogEntries[SelectedIndex].LogId;
      end;
      UpdateActivityLogDetail;

      if GetSelectedDatabaseName <> '' then begin
         LogHeaderLabel.Caption := Localize('Activity of ') +
            GetSelectedDatabaseName;
      end
      else begin
         LogHeaderLabel.Caption := Localize('Activity log');
      end;
   except
      on E: Exception do begin
         LogDetailMemo.Text := Localize('Could not load the log: ') +
            E.Message;
      end;
   end;
end;

procedure TMainForm.SchedulerTimerTimer(Sender: TObject);
begin
   UpdateFirebirdServerStatus;
   if FBackupScheduler <> nil then begin
      FBackupScheduler.Check(Now);
      if (FBackupVerification = nil) or
         (not FBackupVerification.IsRunning) then begin
         FBackupScheduler.StartPending;
      end;
   end;
   if FBackupVerification <> nil then begin
      FBackupVerification.Check(Now);
   end;
   if FBackupAgeMonitor <> nil then begin
      FBackupAgeMonitor.Check(Now);
   end;
end;

procedure TMainForm.ShowRetiredCheckBoxClick(Sender: TObject);
begin
   RefreshBackupNodes(True);
end;

procedure TMainForm.UpdateActivityLogDetail;
var
   DetailText : string;
   Index      : Integer;
begin
   if FActivityLogSelectedId <= 0 then begin
      LogDetailMemo.Text := '';
      Exit;
   end;
   for Index := Low(FActivityLogEntries) to High(FActivityLogEntries) do begin
      if FActivityLogEntries[Index].LogId = FActivityLogSelectedId then begin
         DetailText := Localize(FActivityLogEntries[Index].Message);
         if FActivityLogEntries[Index].Detail <> '' then begin
            DetailText := DetailText + sLineBreak + sLineBreak +
               Localize(FActivityLogEntries[Index].Detail);
         end;
         LogDetailMemo.Text := DetailText;
         Exit;
      end;
   end;
   LogDetailMemo.Text := '';
end;

procedure TMainForm.UpdateBackupProgress;
var
   LevelText            : string;
   MethodText           : string;
   PreferredDatabaseId  : Integer;
   Progress             : TBackupProgressInfo;
begin
   PreferredDatabaseId := GetSelectedDatabaseId;
   if not GetBackupProgress(PreferredDatabaseId, Progress) then begin
      if not GetAnyBackupProgress(Progress) then begin
         BackupProgressPanel.Visible := False;
         BackupProgressBar.Position := 0;
         Exit;
      end;
   end;

   if Progress.Method = bmGbak then begin
      MethodText := 'gbak';
   end
   else begin
      MethodText := 'nbackup';
   end;
   if Progress.Kind = bokBackup then begin
      if Progress.Method = bmGbak then begin
         LevelText := 'Logical backup';
      end
      else begin
         LevelText := BackupLevelName(Progress.Level);
      end;
      if Progress.DatabaseName <> '' then begin
         BackupProgressLabel.Caption := Localize(LevelText +
            ' in progress: ') + Progress.DatabaseName;
      end
      else begin
         BackupProgressLabel.Caption := Localize(LevelText + ' in progress');
      end;
   end
   else if Progress.Kind = bokRestore then begin
      if Progress.DatabaseName <> '' then begin
         BackupProgressLabel.Caption := Localize('Generating database (' +
            MethodText + '): ') + Progress.DatabaseName;
      end
      else begin
         BackupProgressLabel.Caption := Localize('Generating database (' +
            MethodText + ')');
      end;
   end
   else begin
      if Progress.DatabaseName <> '' then begin
         BackupProgressLabel.Caption := Localize('Generating database for verification (' +
            MethodText + '): ') + Progress.DatabaseName;
      end
      else begin
         BackupProgressLabel.Caption :=
            Localize('Generating database for verification (' + MethodText + ')');
      end;
   end;
   BackupProgressBar.Position := Progress.Percent;
   BackupProgressPanel.Visible := True;
end;

procedure TMainForm.UpdateDatabaseNodeState(ANode: TTreeNode);
var
   ImageIndex : Integer;
   LogicalStateIndex : Integer;
   Schedule   : TBackupSchedule;
begin
   if (ANode = nil) or (ANode.Level <> 0) or
      (FConfigurationDatabase = nil) then begin
      Exit;
   end;

   Schedule := FConfigurationDatabase.GetBackupSchedule(
      GetDatabaseNodeId(ANode));
   EnsureLogicalStateImages;
   if Schedule.Active then begin
      ImageIndex := CActiveStateImageIndex;
   end
   else begin
      ImageIndex := CInactiveStateImageIndex;
   end;
   ANode.ImageIndex := ImageIndex;
   ANode.SelectedIndex := ImageIndex;
   if Schedule.LogicalActive then begin
      LogicalStateIndex := CLogicalActiveStateImageIndex;
   end
   else begin
      LogicalStateIndex := CLogicalInactiveStateImageIndex;
   end;
   ANode.StateIndex := LogicalStateIndex;
end;

procedure TMainForm.UpdateFirebirdServerStatus;
var
   EnvironmentStatus : TFirebirdEnvironmentStatus;
   ServerLabel       : string;
   ToolPaths         : TToolPathSettings;

   procedure SetToolStatus(AFoundImage, ANotFoundImage: TImage;
      AStatusLabel: TLabel; AInstalled: Boolean; const AToolName: string);
   begin
      AFoundImage.Visible := AInstalled;
      ANotFoundImage.Visible := not AInstalled;
      if AInstalled then begin
         AStatusLabel.Caption := Localize(AToolName + ' installed');
         AStatusLabel.Font.Color := clGreen;
      end
      else begin
         AStatusLabel.Caption := Localize(AToolName + ' not installed');
         AStatusLabel.Font.Color := clMaroon;
      end;
   end;

begin
   if FConfigurationDatabase <> nil then begin
      ToolPaths := FConfigurationDatabase.GetToolPaths;
   end
   else begin
      ToolPaths := Default(TToolPathSettings);
   end;
   EnvironmentStatus := DetectFirebirdEnvironment(ToolPaths.GbakPath,
      ToolPaths.NbackupPath, ToolPaths.IsqlPath);
   FServerRunning := EnvironmentStatus.ServerState = fssRunning;

   ServerFoundImage.Visible := FServerRunning;
   ServerNotFoundImage.Visible := not FServerRunning;

   if EnvironmentStatus.ServerState = fssNotInstalled then begin
      ServerStatusDetailLabel.Caption := Localize('Firebird server not detected');
      ServerStatusDetailLabel.Font.Color := clMaroon;
   end
   else begin
      if EnvironmentStatus.ServerVersion <> '' then begin
         ServerLabel := 'Firebird server ' + EnvironmentStatus.ServerVersion;
      end
      else begin
         ServerLabel := 'Firebird server (unknown version)';
      end;
      if EnvironmentStatus.ServerState = fssRunning then begin
         ServerStatusDetailLabel.Caption :=
            Localize(ServerLabel + ' running');
         ServerStatusDetailLabel.Font.Color := clGreen;
      end
      else begin
         ServerStatusDetailLabel.Caption := Localize(ServerLabel + ' stopped');
         ServerStatusDetailLabel.Font.Color := clMaroon;
      end;
   end;

   SetToolStatus(GbakFoundImage, GbakNotFoundImage, GbakStatusLabel,
      EnvironmentStatus.GbakInstalled, 'gbak.exe');
   SetToolStatus(NbackupFoundImage, NbackupNotFoundImage, NbackupStatusLabel,
      EnvironmentStatus.NbackupInstalled, 'nbackup.exe');
   SetToolStatus(IsqlFoundImage, IsqlNotFoundImage, IsqlStatusLabel,
      EnvironmentStatus.IsqlInstalled, 'isql.exe');

   AddDatabaseToolButton.Enabled := FServerRunning;
   DatabaseTreeView.Enabled := FServerRunning;
   EditScheduleMenuItem.Enabled := FServerRunning;
   DeleteDatabaseMenuItem.Enabled := FServerRunning;
end;

procedure TMainForm.UpdateSelectedDatabaseStatus;
var
   DatabaseId        : Integer;
   DatabaseReference : TDatabaseReference;
begin
   DatabaseId := GetSelectedDatabaseId;
   if (DatabaseId > 0) and (FConfigurationDatabase <> nil) and
      FConfigurationDatabase.GetDatabaseById(DatabaseId, DatabaseReference) then begin
      DatabaseStatusBar.SimpleText := DatabaseReference.DatabasePath;
   end
   else begin
       DatabaseStatusBar.SimpleText := Localize('No databases registered');
   end;
end;

procedure TMainForm.ViewActivityLogMenuItemClick(Sender: TObject);
begin
   if FConfigurationDatabase = nil then begin
      Exit;
   end;
   if FActivityLogForm = nil then begin
      FActivityLogForm := TActivityLogForm.Create(Self);
      FActivityLogForm.Initialize(FConfigurationDatabase);
   end;
   FActivityLogForm.Show;
   FActivityLogForm.BringToFront;
end;

end.
