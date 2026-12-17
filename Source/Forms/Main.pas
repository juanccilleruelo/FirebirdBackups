unit Main;

interface

uses
  About,
  ConfigurationDatabase,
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
    procedure AddDatabaseNode(const ADisplayName, ADatabasePath: string);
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
    procedure AddDatabaseToolButtonClick(Sender: TObject);
    procedure AttributionLabelClick(Sender: TObject);
    procedure FileExitMenuItemClick(Sender: TObject);
    procedure HelpAboutMenuItemClick(Sender: TObject);
  end;

var
  MainForm: TMainForm;

implementation

uses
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
      AddDatabaseNode(DisplayName, DatabasePath);
   end;
end;

procedure TMainForm.AddDatabaseNode(const ADisplayName, ADatabasePath: string);
begin
   DatabaseTreeView.Items.Add(nil, ADisplayName);
   DatabaseStatusBar.SimpleText := ADatabasePath;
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
         AddDatabaseNode(DatabaseReference.DisplayName,
            DatabaseReference.DatabasePath);
      end;
      if Length(DatabaseReferences) = 0 then begin
         DatabaseStatusBar.SimpleText := 'No databases registered';
      end;
   finally
      DatabaseTreeView.Items.EndUpdate;
   end;
end;

end.
