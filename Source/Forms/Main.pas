unit Main;

interface

uses
  ConfigurationDatabase,
  Vcl.Controls,
  Vcl.ComCtrls,
  Vcl.Dialogs,
  Vcl.ExtCtrls,
  Vcl.Forms,
  Vcl.Menus,
  Vcl.StdCtrls, System.Classes,
  Vcl.ToolWin;

type
  TMainForm = class(TForm)
  private
    FConfigurationDatabase: TConfigurationDatabase;
    procedure AddDatabaseNode(const ADisplayName, ADatabasePath: string);
    procedure LoadDatabaseNodes;
  public
    procedure Configure(AConfigurationDatabase: TConfigurationDatabase);
  published
    { DFM streaming resolves component classes and event handlers via published members. }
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
    StatusBar: TStatusBar;
    OpenDatabaseDialog: TFileOpenDialog;
    procedure AddDatabaseToolButtonClick(Sender: TObject);
    procedure FileExitMenuItemClick(Sender: TObject);
    procedure HelpAboutMenuItemClick(Sender: TObject);
  end;

var
  MainForm: TMainForm;

implementation

uses
   System.IOUtils,
   System.SysUtils,
   System.UITypes;

{$R *.dfm}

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
begin
   MessageDlg('FirebirdBackups' + sLineBreak + sLineBreak +
      'Firebird backup manager', mtInformation, [mbOK], 0);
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
