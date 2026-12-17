unit Main;

interface

uses
   Vcl.Controls,
   Vcl.ComCtrls,
   Vcl.ExtCtrls,
   Vcl.Forms,
   Vcl.Menus,
   Vcl.StdCtrls, System.Classes,
   Vcl.ToolWin;

type
   TMainForm = class(TForm)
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
      procedure FileExitMenuItemClick(Sender: TObject);
      procedure HelpAboutMenuItemClick(Sender: TObject);
   end;

var
   MainForm: TMainForm;

implementation

uses
   System.UITypes,
   Vcl.Dialogs;

{$R *.dfm}

procedure TMainForm.FileExitMenuItemClick(Sender: TObject);
begin
   Close;
end;

procedure TMainForm.HelpAboutMenuItemClick(Sender: TObject);
begin
   MessageDlg('FirebirdBackups' + sLineBreak + sLineBreak +
      'Firebird backup manager', mtInformation, [mbOK], 0);
end;

end.
