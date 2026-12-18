unit Main;

interface

uses
  About,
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
    FConfigurationDatabase: TConfigurationDatabase;
    FServerRunning: Boolean;
    procedure AddDatabaseNode(const ADatabaseReference: TDatabaseReference);
    procedure DeleteDatabaseNode(ANode: TTreeNode);
    procedure EditDatabaseSchedule(ANode: TTreeNode);
    function GetDatabaseNodeId(ANode: TTreeNode): Integer;
    procedure LoadDatabaseNodes;
    procedure UpdateFirebirdServerStatus;
  public
    procedure Configure(AConfigurationDatabase: TConfigurationDatabase);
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
    WelcomeLabel: TLabel;
    AttributionLabel: TLabel;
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
    StatusBar: TStatusBar;
    OpenDatabaseDialog: TFileOpenDialog;
    DatabaseToolImages: TImageList;
    DatabaseContextMenu: TPopupMenu;
    EditScheduleMenuItem: TMenuItem;
    DatabaseContextMenuSeparator: TMenuItem;
    DeleteDatabaseMenuItem: TMenuItem;
    procedure AddDatabaseToolButtonClick(Sender: TObject);
    procedure AttributionLabelClick(Sender: TObject);
    procedure DatabaseTreeViewContextPopup(Sender: TObject; MousePos: TPoint;
       var Handled: Boolean);
    procedure DatabaseTreeViewDblClick(Sender: TObject);
    procedure DeleteDatabaseMenuItemClick(Sender: TObject);
    procedure EditScheduleMenuItemClick(Sender: TObject);
    procedure FileExitMenuItemClick(Sender: TObject);
    procedure HelpAboutMenuItemClick(Sender: TObject);
  end;

var
  MainForm: TMainForm;

implementation

uses
   Schedule,
   FirebirdServerDetection,
   FirebirdCredentials,
   System.IOUtils,
   System.SysUtils,
   Vcl.Graphics,
   Vcl.Imaging.pngimage,
   Winapi.ShellAPI,
   Winapi.Windows;

{$R *.dfm}

const
   CRepositoryUrl = 'https://github.com/juanccilleruelo/FirebirdBackups';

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
      DatabaseStatusBar.SimpleText := DatabasePath;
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

procedure TMainForm.AttributionLabelClick(Sender: TObject);
begin
   ShellExecute(Handle, 'open', PChar(CRepositoryUrl), nil, nil, SW_SHOWNORMAL);
end;

procedure TMainForm.Configure(AConfigurationDatabase: TConfigurationDatabase);
begin
   FConfigurationDatabase := AConfigurationDatabase;
   LoadDatabaseNodes;
   UpdateFirebirdServerStatus;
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

function TMainForm.GetDatabaseNodeId(ANode: TTreeNode): Integer;
begin
   Result := Integer(NativeInt(ANode.Data));
end;

procedure TMainForm.LoadDatabaseNodes;
var
   DatabaseReference  : TDatabaseReference;
   DatabaseReferences : TDatabaseReferences;
begin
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
   finally
      DatabaseTreeView.Items.EndUpdate;
   end;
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
end;

end.
