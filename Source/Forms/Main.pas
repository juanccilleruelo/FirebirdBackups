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
  Vcl.ImgList,
  Vcl.Menus,
  Vcl.StdCtrls, System.Classes,
  Vcl.ToolWin;

type
  TMainForm = class(TForm)
  private
    FConfigurationDatabase: TConfigurationDatabase;
    FButtonImages: TImageList;
    procedure AddDatabaseNode(const ADisplayName, ADatabasePath: string);
    procedure ConfigureToolbarImages;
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
   System.UITypes,
   Winapi.Windows,
   Vcl.Graphics,
   Vcl.Imaging.pngimage;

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
   ConfigureToolbarImages;
   LoadDatabaseNodes;
end;

procedure TMainForm.ConfigureToolbarImages;
var
   IconStream : TResourceStream;
   Icon       : TPngImage;
   Bitmap     : TBitmap;
begin
   if Assigned(FButtonImages) then begin
      Exit;
   end;

   FButtonImages := TImageList.Create(Self);
   FButtonImages.ColorDepth := cd32Bit;
   FButtonImages.Width := 16;
   FButtonImages.Height := 16;

   IconStream := TResourceStream.Create(HInstance, 'ADD_DATABASE_ICON', RT_RCDATA);
   try
      Icon := TPngImage.Create;
      try
         Icon.LoadFromStream(IconStream);
         Bitmap := TBitmap.Create;
         try
            Bitmap.Assign(Icon);
            FButtonImages.Add(Bitmap, nil);
         finally
            Bitmap.Free;
         end;
      finally
         Icon.Free;
      end;
   finally
      IconStream.Free;
   end;

   DatabaseToolBar.Images := FButtonImages;
   AddDatabaseToolButton.Caption := '';
   AddDatabaseToolButton.Style := tbsButton;
   AddDatabaseToolButton.ImageIndex := 0;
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
