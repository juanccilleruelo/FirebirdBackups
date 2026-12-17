program FBBackups;

uses
   Vcl.Forms,
   UMainForm in 'Source\Forms\UMainForm.pas' {MainForm};

{$R *.res}

begin
   Application.Initialize;
   Application.MainFormOnTaskbar := True;
   Application.Title := 'FBBackups';
   Application.CreateForm(TMainForm, MainForm);
   Application.Run;
end.
