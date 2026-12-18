unit Main;

interface

uses
  About,
  ActivityLog,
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
  Vcl.ToolWin;

type
  TMainForm = class(TForm)
  private
    FActivityLogEntries: TActivityLogEntries;
    FActivityLogForm: TActivityLogForm;
    FActivityLogLastSeenId: Integer;
    FActivityLogLoaded: Boolean;
    FActivityLogLoadedDatabaseId: Integer;
    FActivityLogSelectedId: Integer;
    FBackupScheduler: TBackupScheduler;
    FConfigurationDatabase: TConfigurationDatabase;
    FLoadingDatabases: Boolean;
    FServerRunning: Boolean;
    procedure AddDatabaseNode(const ADatabaseReference: TDatabaseReference);
    procedure DeleteDatabaseNode(ANode: TTreeNode);
    procedure EditDatabaseSchedule(ANode: TTreeNode);
    function GetDatabaseNodeId(ANode: TTreeNode): Integer;
    function GetSelectedDatabaseId: Integer;
    function GetSelectedDatabaseName: string;
    procedure LoadDatabaseNodes;
    procedure ReloadActivityLog(AForce: Boolean);
    procedure UpdateActivityLogDetail;
    procedure UpdateBackupProgress;
    procedure UpdateFirebirdServerStatus;
    procedure UpdateSelectedDatabaseStatus;
  public
    procedure Configure(AConfigurationDatabase: TConfigurationDatabase);
    destructor Destroy; override;
  published
    MainMenu: TMainMenu;
    FileMenuItem: TMenuItem;
    FileExitMenuItem: TMenuItem;
    DatabasesMenuItem: TMenuItem;
    BackupsMenuItem: TMenuItem;
    ToolsMenuItem: TMenuItem;
    HelpMenuItem: TMenuItem;
    HelpAboutMenuItem: TMenuItem;
    DatabasePanel: TPanel;
    DatabaseToolBar: TToolBar;
    AddDatabaseToolButton: TToolButton;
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
    LogHeaderPanel: TPanel;
    LogHeaderLabel: TLabel;
    LogListView: TListView;
    LogDetailPanel: TPanel;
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
    DatabaseContextMenuSeparator: TMenuItem;
    DeleteDatabaseMenuItem: TMenuItem;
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
    procedure DeleteDatabaseMenuItemClick(Sender: TObject);
    procedure EditScheduleMenuItemClick(Sender: TObject);
    procedure FileExitMenuItemClick(Sender: TObject);
    procedure HelpAboutMenuItemClick(Sender: TObject);
    procedure MainFormCloseQuery(Sender: TObject; var CanClose: Boolean);
    procedure ProgressTimerTimer(Sender: TObject);
    procedure SchedulerTimerTimer(Sender: TObject);
    procedure ViewActivityLogMenuItemClick(Sender: TObject);
  end;

var
  MainForm: TMainForm;

implementation

uses
   BackupRuntime,
   Schedule,
   FirebirdServerDetection,
   FirebirdCredentials,
   System.IOUtils,
   System.SysUtils,
   Vcl.Graphics,
   Vcl.Imaging.pngimage,
   Winapi.Windows;

{$R *.dfm}

function ActivityCategoryName(const ACategory: string): string;
begin
   if SameText(ACategory, 'backup') then begin
      Result := 'Copia';
   end
   else if SameText(ACategory, 'schedule') then begin
      Result := 'Agenda';
   end
   else if SameText(ACategory, 'connection') then begin
      Result := 'Conexi'#243'n';
   end
   else if SameText(ACategory, 'retention') then begin
      Result := 'Retenci'#243'n';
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
      Result := 'Atenci'#243'n';
   end
   else if SameText(ASeverity, CActivitySeverityError) then begin
      Result := 'Error';
   end
   else begin
      Result := 'Correcto';
   end;
end;

function BackupLevelName(ALevel: Integer): string;
begin
   if ALevel = 0 then begin
      Result := 'completa';
   end
   else begin
      Result := 'incremental';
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

procedure TMainForm.AddDatabaseNode(const ADatabaseReference: TDatabaseReference);
var
   Node : TTreeNode;
begin
   Node := DatabaseTreeView.Items.Add(nil, ADatabaseReference.DisplayName);
   { Store the DB_ID in the node data so edit/delete actions can address the registration. }
   Node.Data := Pointer(NativeInt(ADatabaseReference.DatabaseId));
   DatabaseStatusBar.SimpleText := ADatabaseReference.DatabasePath;
end;

procedure TMainForm.Configure(AConfigurationDatabase: TConfigurationDatabase);
begin
   SchedulerTimer.Enabled := False;
   ActivityLogTimer.Enabled := False;
   ProgressTimer.Enabled := False;

   FConfigurationDatabase := AConfigurationDatabase;
   if FBackupScheduler <> nil then begin
      FBackupScheduler.Free;
      FBackupScheduler := nil;
   end;
   LoadDatabaseNodes;
   UpdateFirebirdServerStatus;
   FBackupScheduler := TBackupScheduler.Create(FConfigurationDatabase);
   FBackupScheduler.Initialize;
   SchedulerTimer.Enabled := True;
   ActivityLogTimer.Enabled := True;
   ProgressTimer.Enabled := True;
   UpdateBackupProgress;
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

   Node := DatabaseTreeView.GetNodeAt(MousePos.X, MousePos.Y);
   if (Node <> nil) and (Node.Level = 0) then begin
      DatabaseTreeView.Selected := Node;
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

procedure TMainForm.DeleteDatabaseNode(ANode: TTreeNode);
var
   DatabaseId  : Integer;
   MessageText : string;
begin
   DatabaseId := GetDatabaseNodeId(ANode);
   if DatabaseId <= 0 then begin
      Exit;
   end;

   MessageText := Format(
      #191'Eliminar la entrada "%s" del registro de copias de seguridad?' + sLineBreak +
      sLineBreak +
      'Solo se eliminar'#225' esta entrada del registro de bases de datos de FirebirdBackups. ' +
      'Ni los archivos de copia de seguridad ni el archivo de la base de datos ser'#225'n ' +
      'eliminados ni modificados en absoluto.',
      [ANode.Text]);
   if MessageBox(Handle, PChar(MessageText), 'FirebirdBackups',
      MB_YESNO or MB_ICONQUESTION or MB_DEFBUTTON2) <> IDYES then begin
      Exit;
   end;

   if not FConfigurationDatabase.DeleteDatabase(DatabaseId) then begin
      MessageBox(Handle, 'No se pudo eliminar la entrada del registro.',
         'FirebirdBackups', MB_OK or MB_ICONERROR);
      Exit;
   end;
   if not DeleteFirebirdCredential(DatabaseId) then begin
      MessageBox(Handle,
         'No se pudieron eliminar las credenciales guardadas de la base de datos.',
         'FirebirdBackups', MB_OK or MB_ICONWARNING);
   end;
   LoadDatabaseNodes;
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
      MessageBox(Handle, 'No se encontr'#243' la base de datos seleccionada.',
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

procedure TMainForm.FileExitMenuItemClick(Sender: TObject);
begin
   Close;
end;

function TMainForm.GetDatabaseNodeId(ANode: TTreeNode): Integer;
begin
   Result := Integer(NativeInt(ANode.Data));
end;

function TMainForm.GetSelectedDatabaseId: Integer;
var
   Node : TTreeNode;
begin
   Node := DatabaseTreeView.Selected;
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
   Node := DatabaseTreeView.Selected;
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
      AboutForm.ShowModal;
   finally
      AboutForm.Free;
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
         DatabaseStatusBar.SimpleText := 'No databases registered';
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

   UpdateSelectedDatabaseStatus;
   ReloadActivityLog(True);
end;

procedure TMainForm.MainFormCloseQuery(Sender: TObject; var CanClose: Boolean);
begin
   if IsAnyBackupRunning then begin
      CanClose := False;
      MessageBox(Handle,
         PChar('Hay una copia en curso. Espere a que termine para cerrar la aplicaci'#243'n.'),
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
         LogHeaderLabel.Caption := 'Registro de actividad';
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
            Item.SubItems.Add(MessageText);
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
         LogHeaderLabel.Caption := 'Actividad de ' + GetSelectedDatabaseName;
      end
      else begin
         LogHeaderLabel.Caption := 'Registro de actividad';
      end;
   except
      on E: Exception do begin
         LogDetailMemo.Text := 'No se pudo cargar el registro: ' + E.Message;
      end;
   end;
end;

procedure TMainForm.SchedulerTimerTimer(Sender: TObject);
begin
   UpdateFirebirdServerStatus;
   if FBackupScheduler <> nil then begin
      FBackupScheduler.Check(Now);
      FBackupScheduler.StartPending;
   end;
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
         DetailText := FActivityLogEntries[Index].Message;
         if FActivityLogEntries[Index].Detail <> '' then begin
            DetailText := DetailText + sLineBreak + sLineBreak +
               FActivityLogEntries[Index].Detail;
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

   LevelText := BackupLevelName(Progress.Level);
   if Progress.DatabaseName <> '' then begin
      BackupProgressLabel.Caption := 'Copia ' + LevelText + ' en curso: ' +
         Progress.DatabaseName;
   end
   else begin
      BackupProgressLabel.Caption := 'Copia ' + LevelText + ' en curso';
   end;
   BackupProgressBar.Position := Progress.Percent;
   BackupProgressPanel.Visible := True;
end;

procedure TMainForm.UpdateFirebirdServerStatus;
var
   EnvironmentStatus : TFirebirdEnvironmentStatus;
   ServerLabel       : string;

   procedure SetToolStatus(AFoundImage, ANotFoundImage: TImage;
      AStatusLabel: TLabel; AInstalled: Boolean; const AToolName: string);
   begin
      AFoundImage.Visible := AInstalled;
      ANotFoundImage.Visible := not AInstalled;
      if AInstalled then begin
         AStatusLabel.Caption := AToolName + ' instalado';
         AStatusLabel.Font.Color := clGreen;
      end
      else begin
         AStatusLabel.Caption := AToolName + ' no instalado';
         AStatusLabel.Font.Color := clMaroon;
      end;
   end;

begin
   EnvironmentStatus := DetectFirebirdEnvironment;
   FServerRunning := EnvironmentStatus.ServerState = fssRunning;

   ServerFoundImage.Visible := FServerRunning;
   ServerNotFoundImage.Visible := not FServerRunning;

   if EnvironmentStatus.ServerState = fssNotInstalled then begin
      ServerStatusDetailLabel.Caption := 'Servidor Firebird no detectado';
      ServerStatusDetailLabel.Font.Color := clMaroon;
   end
   else begin
      if EnvironmentStatus.ServerVersion <> '' then begin
         ServerLabel := 'Servidor Firebird ' + EnvironmentStatus.ServerVersion;
      end
      else begin
         ServerLabel := 'Servidor Firebird (versi'#243'n desconocida)';
      end;
      if EnvironmentStatus.ServerState = fssRunning then begin
         ServerStatusDetailLabel.Caption := ServerLabel + ' en ejecuci'#243'n';
         ServerStatusDetailLabel.Font.Color := clGreen;
      end
      else begin
         ServerStatusDetailLabel.Caption := ServerLabel + ' detenido';
         ServerStatusDetailLabel.Font.Color := clMaroon;
      end;
   end;

   SetToolStatus(GbakFoundImage, GbakNotFoundImage, GbakStatusLabel,
      EnvironmentStatus.GbakInstalled, 'gbak.exe');
   SetToolStatus(NbackupFoundImage, NbackupNotFoundImage, NbackupStatusLabel,
      EnvironmentStatus.NbackupInstalled, 'nbackup.exe');

   AddDatabaseToolButton.Enabled := FServerRunning;
   DatabaseTreeView.Enabled := FServerRunning;
   EditScheduleMenuItem.Enabled := FServerRunning;
   DeleteDatabaseMenuItem.Enabled := FServerRunning;
   BackupsMenuItem.Enabled := FServerRunning;
   ViewActivityLogMenuItem.Enabled := FServerRunning;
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
      DatabaseStatusBar.SimpleText := 'No databases registered';
   end;
end;

procedure TMainForm.ViewActivityLogMenuItemClick(Sender: TObject);
begin
   if (not FServerRunning) or (FConfigurationDatabase = nil) then begin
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
