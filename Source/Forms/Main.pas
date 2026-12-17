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
  Vcl.StdCtrls, System.Classes,
  Vcl.ToolWin, System.ImageList, Vcl.ImgList;

type
  TMainForm = class(TForm)
  private
    FConfigurationDatabase: TConfigurationDatabase;
    procedure AddDatabaseNode(const ADatabaseReference: TDatabaseReference);
    procedure DeleteDatabaseNode(ANode: TTreeNode);
    procedure EditDatabaseSchedule(ANode: TTreeNode);
    function GetDatabaseNodeId(ANode: TTreeNode): Integer;
    procedure LoadDatabaseNodes;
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
   System.IOUtils,
   System.SysUtils,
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
end;

procedure TMainForm.DatabaseTreeViewContextPopup(Sender: TObject; MousePos: TPoint;
   var Handled: Boolean);
var
   Node : TTreeNode;
begin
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
   LoadDatabaseNodes;
end;

procedure TMainForm.EditDatabaseSchedule(ANode: TTreeNode);
var
   ScheduleForm : TScheduleForm;
begin
   ScheduleForm := TScheduleForm.Create(Self);
   try
      ScheduleForm.DatabaseName := ANode.Text;
      ScheduleForm.ShowModal;
   finally
      ScheduleForm.Free;
   end;
end;

procedure TMainForm.EditScheduleMenuItemClick(Sender: TObject);
var
   Node : TTreeNode;
begin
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

end.
