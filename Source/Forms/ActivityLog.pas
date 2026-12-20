unit ActivityLog;

interface

uses
   ConfigurationDatabase,
   Vcl.ComCtrls,
   Vcl.Controls,
   Vcl.ExtCtrls,
   Vcl.Forms,
   Vcl.StdCtrls;

type
  TActivityLogForm = class(TForm)
  private
    FConfigurationDatabase: TConfigurationDatabase;
    FEntries: TActivityLogEntries;
    FLastLoadedLogId: Integer;
    FLoaded: Boolean;
    FSelectedLogId: Integer;
    procedure ReloadEntries(AForce: Boolean);
    procedure UpdateDetail;
  public
    procedure Initialize(AConfigurationDatabase: TConfigurationDatabase);
    procedure RefreshView;
  published
    ListPanel: TPanel;
    ActivityListView: TListView;
    DetailPanel: TPanel;
    DetailLabel: TLabel;
    CloseButton: TButton;
    DetailMemo: TMemo;
    RefreshTimer: TTimer;
    procedure ActivityLogFormClose(Sender: TObject; var Action: TCloseAction);
    procedure ActivityLogFormHide(Sender: TObject);
    procedure ActivityLogFormShow(Sender: TObject);
    procedure ActivityListViewCustomDrawItem(Sender: TCustomListView;
      Item: TListItem; State: TCustomDrawState; var DefaultDraw: Boolean);
    procedure ActivityListViewCustomDrawSubItem(Sender: TCustomListView;
      Item: TListItem; SubItem: Integer; State: TCustomDrawState;
      var DefaultDraw: Boolean);
    procedure ActivityListViewSelectItem(Sender: TObject; Item: TListItem;
      Selected: Boolean);
    procedure CloseButtonClick(Sender: TObject);
    procedure RefreshTimerTimer(Sender: TObject);
  end;

implementation

uses
   Localization,
   System.SysUtils,
   Vcl.Graphics,
   Winapi.Windows;

{$R *.dfm}

function CategoryName(const ACategory: string): string;
begin
   if SameText(ACategory, 'backup') then begin
      Result := Localize('Copia');
   end
   else if SameText(ACategory, 'logical') then begin
      Result := Localize('Copia l'#243'gica');
   end
   else if SameText(ACategory, 'schedule') then begin
      Result := Localize('Agenda');
   end
   else if SameText(ACategory, 'connection') then begin
      Result := Localize('Conexi'#243'n');
   end
   else if SameText(ACategory, 'retention') then begin
      Result := Localize('Retenci'#243'n');
   end
   else if SameText(ACategory, 'restore') then begin
      Result := Localize('Restauraci'#243'n');
   end
   else if SameText(ACategory, 'verify') then begin
      Result := Localize('Verificaci'#243'n');
   end
   else begin
      Result := ACategory;
   end;
end;

function SeverityColor(const ASeverity: string): TColor;
begin
   if SameText(ASeverity, CActivitySeverityWarning) then begin
      Result := RGB(196, 98, 0);
   end
   else if SameText(ASeverity, CActivitySeverityError) then begin
      Result := RGB(184, 0, 0);
   end
   else begin
      Result := RGB(0, 128, 0);
   end;
end;

function SeverityName(const ASeverity: string): string;
begin
   if SameText(ASeverity, CActivitySeverityWarning) then begin
      Result := Localize('Atenci'#243'n');
   end
   else if SameText(ASeverity, CActivitySeverityError) then begin
      Result := Localize('Error');
   end
   else begin
      Result := Localize('Correcto');
   end;
end;

procedure TActivityLogForm.Initialize(
   AConfigurationDatabase: TConfigurationDatabase);
begin
   LocalizeForm(Self);
   FConfigurationDatabase := AConfigurationDatabase;
   FEntries := nil;
   FLastLoadedLogId := 0;
   FLoaded := False;
   FSelectedLogId := 0;
end;

procedure TActivityLogForm.RefreshView;
begin
   if FConfigurationDatabase <> nil then begin
      ReloadEntries(True);
   end;
end;

procedure TActivityLogForm.ActivityLogFormShow(Sender: TObject);
begin
   RefreshTimer.Enabled := True;
   ReloadEntries(True);
end;

procedure TActivityLogForm.ActivityLogFormHide(Sender: TObject);
begin
   RefreshTimer.Enabled := False;
end;

procedure TActivityLogForm.ActivityLogFormClose(Sender: TObject;
   var Action: TCloseAction);
begin
   Action := caHide;
end;

procedure TActivityLogForm.ReloadEntries(AForce: Boolean);
var
   Entry          : TActivityLogEntry;
   Index          : Integer;
   Item           : TListItem;
   LatestLogId    : Integer;
   MessageText    : string;
   NewEntries     : TActivityLogEntries;
   SelectedIndex  : Integer;
   PreviousIndex  : Integer;
begin
   if FConfigurationDatabase = nil then begin
      Exit;
   end;
   try
      LatestLogId := FConfigurationDatabase.GetLatestActivityLogId;
      if (not AForce) and FLoaded and (LatestLogId = FLastLoadedLogId) then begin
         Exit;
      end;

      SelectedIndex := -1;
      if ActivityListView.Selected <> nil then begin
         PreviousIndex := ActivityListView.Selected.Index;
         if (PreviousIndex >= 0) and (PreviousIndex < Length(FEntries)) then begin
            FSelectedLogId := FEntries[PreviousIndex].LogId;
         end;
      end;

      NewEntries := FConfigurationDatabase.GetActivityLogEntries(500);
      FEntries := NewEntries;
      FLastLoadedLogId := LatestLogId;
      FLoaded := True;

      ActivityListView.Items.BeginUpdate;
      try
         ActivityListView.Items.Clear;
         for Index := Low(FEntries) to High(FEntries) do begin
            Entry := FEntries[Index];
            Item := ActivityListView.Items.Add;
            Item.Caption := FormatDateTime('dd/mm/yyyy hh:nn:ss',
               Entry.LoggedAt);
            if Trim(Entry.DatabaseName) = '' then begin
               Item.SubItems.Add(Localize('(sin base)'));
            end
            else begin
               Item.SubItems.Add(Entry.DatabaseName);
            end;
            Item.SubItems.Add(CategoryName(Entry.Category));
            Item.SubItems.Add(SeverityName(Entry.Severity));
            MessageText := StringReplace(Entry.Message, sLineBreak, ' ',
               [rfReplaceAll]);
            MessageText := StringReplace(MessageText, #13, ' ', [rfReplaceAll]);
            Item.SubItems.Add(Localize(MessageText));
         end;
      finally
         ActivityListView.Items.EndUpdate;
      end;

      if FSelectedLogId > 0 then begin
         for Index := Low(FEntries) to High(FEntries) do begin
            if FEntries[Index].LogId = FSelectedLogId then begin
               SelectedIndex := Index;
               Break;
            end;
         end;
      end;
      if SelectedIndex < 0 then begin
         FSelectedLogId := 0;
         if Length(FEntries) > 0 then begin
            SelectedIndex := 0;
         end;
      end;

      if SelectedIndex >= 0 then begin
         ActivityListView.ItemIndex := SelectedIndex;
         ActivityListView.Selected := ActivityListView.Items[SelectedIndex];
         FSelectedLogId := FEntries[SelectedIndex].LogId;
      end;
      UpdateDetail;
   except
      on E: Exception do begin
         DetailMemo.Text := Localize('No se pudo cargar el registro: ') +
            E.Message;
      end;
   end;
end;

procedure TActivityLogForm.RefreshTimerTimer(Sender: TObject);
begin
   ReloadEntries(False);
end;

procedure TActivityLogForm.UpdateDetail;
var
   DetailText : string;
   Index      : Integer;
begin
   if FSelectedLogId <= 0 then begin
      DetailMemo.Text := '';
      Exit;
   end;
   for Index := Low(FEntries) to High(FEntries) do begin
      if FEntries[Index].LogId = FSelectedLogId then begin
         DetailText := Localize(FEntries[Index].Message);
         if FEntries[Index].Detail <> '' then begin
            DetailText := DetailText + sLineBreak + sLineBreak +
               Localize(FEntries[Index].Detail);
         end;
         DetailMemo.Text := DetailText;
         Exit;
      end;
   end;
   DetailMemo.Text := '';
end;

procedure TActivityLogForm.ActivityListViewSelectItem(Sender: TObject;
   Item: TListItem; Selected: Boolean);
begin
   if (not Selected) or (Item = nil) then begin
      Exit;
   end;
   if (Item.Index >= 0) and (Item.Index < Length(FEntries)) then begin
      FSelectedLogId := FEntries[Item.Index].LogId;
      UpdateDetail;
   end;
end;

procedure TActivityLogForm.ActivityListViewCustomDrawItem(
   Sender: TCustomListView; Item: TListItem; State: TCustomDrawState;
   var DefaultDraw: Boolean);
begin
   if (Item <> nil) and (Item.Index >= 0) and
      (Item.Index < Length(FEntries)) then begin
      Sender.Canvas.Font.Color := SeverityColor(FEntries[Item.Index].Severity);
   end;
   DefaultDraw := True;
end;

procedure TActivityLogForm.ActivityListViewCustomDrawSubItem(
   Sender: TCustomListView; Item: TListItem; SubItem: Integer;
   State: TCustomDrawState; var DefaultDraw: Boolean);
begin
   if (Item <> nil) and (Item.Index >= 0) and
      (Item.Index < Length(FEntries)) then begin
      Sender.Canvas.Font.Color := SeverityColor(FEntries[Item.Index].Severity);
   end;
   DefaultDraw := True;
end;

procedure TActivityLogForm.CloseButtonClick(Sender: TObject);
begin
   Close;
end;

end.
