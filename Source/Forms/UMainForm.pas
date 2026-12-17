unit UMainForm;

interface

uses
   Vcl.Controls,
   Vcl.ExtCtrls,
   Vcl.Forms,
   Vcl.Menus,
   Vcl.StdCtrls,
   Vcl.ComCtrls;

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
   MessageDlg('FBBackups' + sLineBreak + sLineBreak +
      'Firebird backup manager', mtInformation, [mbOK], 0);
end;

end.
