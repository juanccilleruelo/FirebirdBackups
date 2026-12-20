unit BackupAgeMonitor;

interface

uses
  ConfigurationDatabase,
  System.Generics.Collections;

type
  TBackupAgeMonitor = class
  private
    FConfigurationDatabase: TConfigurationDatabase;
    FSettings: TNotificationSettings;
    FWarnedStates: TDictionary<Integer, string>;
  public
    constructor Create(AConfigurationDatabase: TConfigurationDatabase);
    destructor Destroy; override;
    procedure Check(ANow: TDateTime);
    procedure UpdateSettings(const ASettings: TNotificationSettings);
  end;

implementation

uses
  System.SysUtils;

constructor TBackupAgeMonitor.Create(
   AConfigurationDatabase: TConfigurationDatabase);
begin
   inherited Create;
   FConfigurationDatabase := AConfigurationDatabase;
   FSettings := Default(TNotificationSettings);
   FWarnedStates := TDictionary<Integer, string>.Create;
end;

destructor TBackupAgeMonitor.Destroy;
begin
   FWarnedStates.Free;
   inherited Destroy;
end;

procedure TBackupAgeMonitor.Check(ANow: TDateTime);
var
   AddedAt       : TDateTime;
   DatabaseRef   : TDatabaseReference;
   DatabaseRefs  : TDatabaseReferences;
   DetailText    : string;
   LastSuccess   : TDateTime;
   MaxAgeDays    : Integer;
   MessageText   : string;
   PreviousState : string;
   StateKey      : string;
begin
   if not FSettings.MaxBackupAgeEnabled then begin
      FWarnedStates.Clear;
      Exit;
   end;

   MaxAgeDays := FSettings.MaxBackupAgeDays;
   if MaxAgeDays < 1 then begin
      MaxAgeDays := 1;
   end;

   DatabaseRefs := FConfigurationDatabase.GetDatabases;
   for DatabaseRef in DatabaseRefs do begin
      if FConfigurationDatabase.GetLatestSuccessfulBackupAt(
         DatabaseRef.DatabaseId, LastSuccess) then begin
         if (ANow - LastSuccess) <= MaxAgeDays then begin
            FWarnedStates.Remove(DatabaseRef.DatabaseId);
            Continue;
         end;
         StateKey := 'success:' +
            FormatDateTime('yyyy-mm-dd hh:nn:ss', LastSuccess);
         MessageText := 'The latest successful backup exceeds the maximum ' +
            'age of ' + IntToStr(MaxAgeDays) + ' days.';
         DetailText := 'Latest successful backup: ' +
            FormatDateTime('dd/mm/yyyy hh:nn', LastSuccess) + '.';
      end
      else begin
         if not FConfigurationDatabase.GetDatabaseAddedAt(
            DatabaseRef.DatabaseId, AddedAt) then begin
            Continue;
         end;
         if (ANow - AddedAt) <= MaxAgeDays then begin
            FWarnedStates.Remove(DatabaseRef.DatabaseId);
            Continue;
         end;
         StateKey := 'added:' +
            FormatDateTime('yyyy-mm-dd hh:nn:ss', AddedAt);
         MessageText := 'There is no successful backup available and it ' +
            'exceeded the maximum age of ' +
            IntToStr(MaxAgeDays) +
            ' days since the database was added.';
         DetailText := 'Added on: ' +
            FormatDateTime('dd/mm/yyyy hh:nn', AddedAt) + '.';
      end;

      if FWarnedStates.TryGetValue(DatabaseRef.DatabaseId, PreviousState) and
         (PreviousState = StateKey) then begin
         Continue;
      end;

      FConfigurationDatabase.AddActivityLog(DatabaseRef.DatabaseId,
         DatabaseRef.DisplayName, CActivitySeverityWarning, 'schedule',
         MessageText, DetailText, 0);
      FWarnedStates.AddOrSetValue(DatabaseRef.DatabaseId, StateKey);
   end;
end;

procedure TBackupAgeMonitor.UpdateSettings(
   const ASettings: TNotificationSettings);
begin
   if (FSettings.MaxBackupAgeEnabled <> ASettings.MaxBackupAgeEnabled) or
      (FSettings.MaxBackupAgeDays <> ASettings.MaxBackupAgeDays) then begin
      FWarnedStates.Clear;
   end;
   FSettings := ASettings;
end;

end.
