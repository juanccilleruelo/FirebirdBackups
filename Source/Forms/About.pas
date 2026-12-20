unit About;

interface

uses
  Vcl.Controls,
  Vcl.Forms,
  Vcl.StdCtrls;

type
  TAboutForm = class(TForm)
  private
    procedure OpenUrl(const AUrl: string);
  published
    ApplicationNameLabel: TLabel;
    DescriptionLabel: TLabel;
    VersionLabel: TLabel;
    CopyrightLabel: TLabel;
    ApplicationLicenseLabel: TLabel;
    RepositoryUrlLabel: TLabel;
    NoticesLabel: TLabel;
    AttributionLabel: TLabel;
    AuthorUrlLabel: TLabel;
    LicenseUrlLabel: TLabel;
    CloseButton: TButton;
    procedure ApplicationLicenseLabelClick(Sender: TObject);
    procedure AuthorUrlLabelClick(Sender: TObject);
    procedure LicenseUrlLabelClick(Sender: TObject);
    procedure RepositoryUrlLabelClick(Sender: TObject);
  end;

implementation

uses
   Localization,
   System.UITypes,
   Vcl.Dialogs,
   Winapi.ShellAPI,
   Winapi.Windows;

{$R *.dfm}

const
   CRepositoryUrl = 'https://github.com/juanccilleruelo/FirebirdBackups';
   CApplicationLicenseUrl = CRepositoryUrl + '/blob/main/LICENSE';

procedure TAboutForm.ApplicationLicenseLabelClick(Sender: TObject);
begin
   OpenUrl(CApplicationLicenseUrl);
end;

procedure TAboutForm.AuthorUrlLabelClick(Sender: TObject);
begin
   OpenUrl(AuthorUrlLabel.Caption);
end;

procedure TAboutForm.LicenseUrlLabelClick(Sender: TObject);
begin
   OpenUrl(LicenseUrlLabel.Caption);
end;

procedure TAboutForm.RepositoryUrlLabelClick(Sender: TObject);
begin
   OpenUrl(CRepositoryUrl);
end;

procedure TAboutForm.OpenUrl(const AUrl: string);
begin
   if ShellExecute(Handle, 'open', PChar(AUrl), nil, nil, SW_SHOWNORMAL) <= 32 then begin
      MessageDlg(Localize('No se pudo abrir el enlace.'), mtError, [mbOK], 0);
   end;
end;

end.
