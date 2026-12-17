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
    NoticesLabel: TLabel;
    AttributionLabel: TLabel;
    AuthorUrlLabel: TLabel;
    LicenseUrlLabel: TLabel;
    CloseButton: TButton;
    procedure AuthorUrlLabelClick(Sender: TObject);
    procedure LicenseUrlLabelClick(Sender: TObject);
  end;

implementation

uses
   System.UITypes,
   Vcl.Dialogs,
   Winapi.ShellAPI,
   Winapi.Windows;

{$R *.dfm}

procedure TAboutForm.AuthorUrlLabelClick(Sender: TObject);
begin
   OpenUrl(AuthorUrlLabel.Caption);
end;

procedure TAboutForm.LicenseUrlLabelClick(Sender: TObject);
begin
   OpenUrl(LicenseUrlLabel.Caption);
end;

procedure TAboutForm.OpenUrl(const AUrl: string);
begin
   if ShellExecute(Handle, 'open', PChar(AUrl), nil, nil, SW_SHOWNORMAL) <= 32 then begin
      MessageDlg('Could not open the link.', mtError, [mbOK], 0);
   end;
end;

end.
