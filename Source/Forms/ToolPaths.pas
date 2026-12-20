unit ToolPaths;

interface

uses
  ConfigurationDatabase,
  Vcl.Controls,
  Vcl.Dialogs,
  Vcl.Forms,
  Vcl.StdCtrls;

type
  TToolPathsForm = class(TForm)
    InfoLabel: TLabel;
    GbakPathLabel: TLabel;
    GbakPathEdit: TEdit;
    GbakBrowseButton: TButton;
    NbackupPathLabel: TLabel;
    NbackupPathEdit: TEdit;
    NbackupBrowseButton: TButton;
    IsqlPathLabel: TLabel;
    IsqlPathEdit: TEdit;
    IsqlBrowseButton: TButton;
    RestoreDefaultsButton: TButton;
    AcceptButton: TButton;
    CancelButton: TButton;
    ToolPathDialog: TOpenDialog;
    procedure GbakBrowseButtonClick(Sender: TObject);
    procedure NbackupBrowseButtonClick(Sender: TObject);
    procedure IsqlBrowseButtonClick(Sender: TObject);
    procedure RestoreDefaultsButtonClick(Sender: TObject);
    procedure AcceptButtonClick(Sender: TObject);
  private
    FAutoGbakPath: string;
    FAutoIsqlPath: string;
    FAutoNbackupPath: string;
    FConfigurationDatabase: TConfigurationDatabase;
    procedure BrowseForPath(AEdit: TEdit; const ATitle: string);
    function EffectiveOverride(const AText, AAutoPath: string): string;
  public
    procedure Initialize(AConfigurationDatabase: TConfigurationDatabase);
  end;

implementation

uses
  FirebirdServerDetection,
  Localization,
  System.SysUtils,
  Winapi.Windows;

{$R *.dfm}

const
  CFirebirdBackupsCaption = 'FirebirdBackups';

procedure TToolPathsForm.AcceptButtonClick(Sender: TObject);
var
   Settings : TToolPathSettings;
begin
   if FConfigurationDatabase = nil then begin
      ModalResult := mrCancel;
      Exit;
   end;
   Settings.GbakPath := EffectiveOverride(GbakPathEdit.Text, FAutoGbakPath);
   Settings.NbackupPath := EffectiveOverride(NbackupPathEdit.Text,
      FAutoNbackupPath);
   Settings.IsqlPath := EffectiveOverride(IsqlPathEdit.Text, FAutoIsqlPath);
   try
      FConfigurationDatabase.SaveToolPaths(Settings);
   except
      on E: Exception do begin
          MessageBox(Handle,
             PChar(Localize('No se pudo guardar la configuraci'#243'n de rutas.') +
                sLineBreak + sLineBreak + E.Message),
            CFirebirdBackupsCaption, MB_OK or MB_ICONERROR);
         Exit;
      end;
   end;
   ModalResult := mrOk;
end;

procedure TToolPathsForm.BrowseForPath(AEdit: TEdit;
   const ATitle: string);
begin
   ToolPathDialog.Title := Localize(ATitle);
   ToolPathDialog.FileName := Trim(AEdit.Text);
   if ToolPathDialog.Execute then begin
      AEdit.Text := ToolPathDialog.FileName;
   end;
end;

function TToolPathsForm.EffectiveOverride(const AText,
   AAutoPath: string): string;
begin
   Result := Trim(AText);
   if (Result = '') or SameText(Result, AAutoPath) then begin
      Result := '';
   end;
end;

procedure TToolPathsForm.GbakBrowseButtonClick(Sender: TObject);
begin
   BrowseForPath(GbakPathEdit, 'Seleccionar gbak.exe');
end;

procedure TToolPathsForm.Initialize(
   AConfigurationDatabase: TConfigurationDatabase);
var
   Environment : TFirebirdEnvironmentStatus;
   Settings    : TToolPathSettings;
begin
   LocalizeForm(Self);
   FConfigurationDatabase := AConfigurationDatabase;
   Environment := DetectFirebirdEnvironment;
   FAutoGbakPath := Environment.GbakPath;
   FAutoNbackupPath := Environment.NbackupPath;
   FAutoIsqlPath := Environment.IsqlPath;
   Settings := FConfigurationDatabase.GetToolPaths;

   if Trim(Settings.GbakPath) <> '' then begin
      GbakPathEdit.Text := Settings.GbakPath;
   end
   else begin
      GbakPathEdit.Text := FAutoGbakPath;
   end;
   if Trim(Settings.NbackupPath) <> '' then begin
      NbackupPathEdit.Text := Settings.NbackupPath;
   end
   else begin
      NbackupPathEdit.Text := FAutoNbackupPath;
   end;
   if Trim(Settings.IsqlPath) <> '' then begin
      IsqlPathEdit.Text := Settings.IsqlPath;
   end
   else begin
      IsqlPathEdit.Text := FAutoIsqlPath;
   end;
end;

procedure TToolPathsForm.IsqlBrowseButtonClick(Sender: TObject);
begin
   BrowseForPath(IsqlPathEdit, 'Seleccionar isql.exe');
end;

procedure TToolPathsForm.NbackupBrowseButtonClick(Sender: TObject);
begin
   BrowseForPath(NbackupPathEdit, 'Seleccionar nbackup.exe');
end;

procedure TToolPathsForm.RestoreDefaultsButtonClick(Sender: TObject);
var
   Environment : TFirebirdEnvironmentStatus;
begin
   Environment := DetectFirebirdEnvironment;
   FAutoGbakPath := Environment.GbakPath;
   FAutoNbackupPath := Environment.NbackupPath;
   FAutoIsqlPath := Environment.IsqlPath;
   GbakPathEdit.Text := FAutoGbakPath;
   NbackupPathEdit.Text := FAutoNbackupPath;
   IsqlPathEdit.Text := FAutoIsqlPath;
end;

end.
