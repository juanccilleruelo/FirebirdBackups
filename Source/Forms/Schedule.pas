unit Schedule;

interface

uses
  Vcl.Controls,
  Vcl.Forms,
  Vcl.StdCtrls;

type
  TScheduleForm = class(TForm)
  private
    FDatabaseName: string;
    procedure SetDatabaseName(const AValue: string);
  public
    property DatabaseName: string read FDatabaseName write SetDatabaseName;
  published
    DatabaseLabel: TLabel;
    PendingLabel: TLabel;
    AcceptButton: TButton;
    CancelButton: TButton;
  end;

implementation

{$R *.dfm}

procedure TScheduleForm.SetDatabaseName(const AValue: string);
begin
   FDatabaseName := AValue;
   DatabaseLabel.Caption := 'Base de datos: ' + FDatabaseName;
end;

end.
