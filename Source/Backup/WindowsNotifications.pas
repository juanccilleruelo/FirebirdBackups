unit WindowsNotifications;

interface

uses
  ConfigurationDatabase,
  Localization,
  Vcl.ExtCtrls,
  Vcl.Graphics;

type
  TWindowsNotificationService = class
  private
    FSettings: TNotificationSettings;
    FTrayIcon: TTrayIcon;
    FIconValid: Boolean;
    function CategoryLabel(const ACategory: string): string;
    function FitText(const AText: string; AMaxLength: Integer): string;
    function SeverityLabel(const ASeverity: string): string;
    procedure TrayIconClick(Sender: TObject);
  public
    constructor Create(AIcon: TIcon);
    destructor Destroy; override;
    procedure Notify(const AEntry: TActivityLogEntry);
    function ShouldNotify(const AEntry: TActivityLogEntry): Boolean;
    procedure UpdateSettings(const ASettings: TNotificationSettings);
    property IconAvailable: Boolean read FIconValid;
  end;

implementation

uses
  System.SysUtils,
  Vcl.Forms,
  Winapi.Windows;

constructor TWindowsNotificationService.Create(AIcon: TIcon);
begin
   inherited Create;
   FSettings := Default(TNotificationSettings);
   FIconValid := False;
   FTrayIcon := TTrayIcon.Create(nil);
   try
      FTrayIcon.Hint := 'FirebirdBackups';
      if (AIcon <> nil) and (not AIcon.Empty) then begin
         FTrayIcon.Icon.Assign(AIcon);
         FIconValid := not FTrayIcon.Icon.Empty;
      end;
      if not FIconValid then begin
         try
            if FindResource(HInstance, 'MAINICON', RT_GROUP_ICON) <> 0 then begin
               FTrayIcon.Icon.LoadFromResourceName(HInstance, 'MAINICON');
               FIconValid := not FTrayIcon.Icon.Empty;
            end;
         except
            FIconValid := False;
         end;
      end;
      FTrayIcon.OnDblClick := TrayIconClick;
      FTrayIcon.OnBalloonClick := TrayIconClick;
      FTrayIcon.Visible := False;
   except
      FTrayIcon.Free;
      FTrayIcon := nil;
      raise;
   end;
end;

destructor TWindowsNotificationService.Destroy;
begin
   FTrayIcon.Free;
   inherited Destroy;
end;

function TWindowsNotificationService.ShouldNotify(
   const AEntry: TActivityLogEntry): Boolean;
begin
   Result := False;
   if not FSettings.Enabled then begin
      Exit;
   end;

   if SameText(AEntry.Severity, 'success') then begin
      Result := FSettings.NotifySuccess;
   end
   else if SameText(AEntry.Severity, 'warning') then begin
      Result := FSettings.NotifyWarning;
   end
   else if SameText(AEntry.Severity, 'error') then begin
      Result := FSettings.NotifyError;
   end
   else begin
      Exit;
   end;
   if not Result then begin
      Exit;
   end;

   if SameText(AEntry.Category, 'backup') then begin
      Result := FSettings.NotifyBackup;
   end
   else if SameText(AEntry.Category, 'logical') then begin
      Result := FSettings.NotifyLogical;
   end
   else if SameText(AEntry.Category, 'restore') then begin
      Result := FSettings.NotifyRestore;
   end
   else if SameText(AEntry.Category, 'verify') then begin
      Result := FSettings.NotifyVerify;
   end
   else if SameText(AEntry.Category, 'schedule') then begin
      Result := FSettings.NotifySchedule;
   end
   else if SameText(AEntry.Category, 'retention') then begin
      Result := FSettings.NotifyRetention;
   end
   else if SameText(AEntry.Category, 'connection') then begin
      Result := FSettings.NotifyConnection;
   end
   else begin
      Result := False;
   end;
end;

function TWindowsNotificationService.CategoryLabel(
   const ACategory: string): string;
begin
   if SameText(ACategory, 'backup') then begin
      Result := Localize('Copia');
   end
   else if SameText(ACategory, 'logical') then begin
      Result := Localize('Copia l'#243'gica');
   end
   else if SameText(ACategory, 'restore') then begin
      Result := Localize('Restauraci'#243'n');
   end
   else if SameText(ACategory, 'verify') then begin
      Result := Localize('Verificaci'#243'n');
   end
   else if SameText(ACategory, 'schedule') then begin
      Result := Localize('Agenda');
   end
   else if SameText(ACategory, 'retention') then begin
      Result := Localize('Retenci'#243'n');
   end
   else if SameText(ACategory, 'connection') then begin
      Result := Localize('Conexi'#243'n');
   end
   else begin
      Result := Localize('Actividad');
   end;
end;

function TWindowsNotificationService.FitText(const AText: string;
   AMaxLength: Integer): string;
begin
   Result := Trim(AText);
   if Length(Result) <= AMaxLength then begin
      Exit;
   end;
   Result := Copy(Result, 1, AMaxLength - 3) + '...';
end;

procedure TWindowsNotificationService.Notify(
   const AEntry: TActivityLogEntry);
var
   Body  : string;
   Title : string;
begin
   if (not FIconValid) or (not ShouldNotify(AEntry)) then begin
      Exit;
   end;

   Body := Localize(AEntry.Message);
   if Trim(AEntry.DatabaseName) <> '' then begin
      Body := AEntry.DatabaseName + ': ' + Body;
   end;
   if Trim(AEntry.Detail) <> '' then begin
      Body := Body + sLineBreak + Localize(AEntry.Detail);
   end;
   if SameText(AEntry.Severity, 'warning') or
      SameText(AEntry.Severity, 'error') then begin
      Body := Body + sLineBreak + Localize('Revisa el registro de actividad.');
   end;

   Title := 'FirebirdBackups - ' + SeverityLabel(AEntry.Severity) + ' - ' +
      CategoryLabel(AEntry.Category);
   FTrayIcon.BalloonTitle := FitText(Title, 60);
   FTrayIcon.BalloonHint := FitText(Body, 240);
   if SameText(AEntry.Severity, 'error') then begin
      FTrayIcon.BalloonFlags := bfError;
   end
   else if SameText(AEntry.Severity, 'warning') then begin
      FTrayIcon.BalloonFlags := bfWarning;
   end
   else begin
      FTrayIcon.BalloonFlags := bfInfo;
   end;
   FTrayIcon.BalloonTimeout := 10000;
   FTrayIcon.ShowBalloonHint;
end;

function TWindowsNotificationService.SeverityLabel(
   const ASeverity: string): string;
begin
   if SameText(ASeverity, 'error') then begin
      Result := Localize('Error');
   end
   else if SameText(ASeverity, 'warning') then begin
      Result := Localize('Atenci'#243'n');
   end
   else begin
      Result := Localize('Correcto');
   end;
end;

procedure TWindowsNotificationService.TrayIconClick(Sender: TObject);
begin
   if Application.MainForm = nil then begin
      Exit;
   end;
   if Application.MainForm.WindowState = wsMinimized then begin
      Application.MainForm.WindowState := wsNormal;
   end;
   Application.MainForm.Show;
   Application.MainForm.BringToFront;
   SetForegroundWindow(Application.MainForm.Handle);
end;

procedure TWindowsNotificationService.UpdateSettings(
   const ASettings: TNotificationSettings);
begin
   FSettings := ASettings;
   if FIconValid then begin
      FTrayIcon.Visible := ASettings.Enabled;
   end;
end;

end.
