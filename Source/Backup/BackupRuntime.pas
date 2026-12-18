unit BackupRuntime;

interface

type
  TBackupProgressInfo = record
    DatabaseId   : Integer;
    DatabaseName : string;
    Level        : Integer;
    Percent      : Integer;
  end;

procedure EndBackup(ADatabaseId: Integer);
function GetAnyBackupProgress(out AProgress: TBackupProgressInfo): Boolean;
function GetBackupProgress(ADatabaseId: Integer;
   out AProgress: TBackupProgressInfo): Boolean;
function IsAnyBackupRunning: Boolean;
function IsDatabaseBackupRunning(ADatabaseId: Integer): Boolean;
function TryBeginBackup(ADatabaseId, ALevel: Integer;
   const ADatabaseName, ADatabasePath: string): Boolean;

implementation

uses
   System.Generics.Collections,
   System.IOUtils,
   System.Math,
   System.SyncObjs,
   System.SysUtils;

type
   TBackupOperation = record
      DatabaseName : string;
      Level        : Integer;
      SourceSize   : Int64;
      StartedAt    : TDateTime;
   end;

const
   CSimulatedMaxPercent = 95.0;
   CSimulatedCurveFactor = 2.5;
   CFullBackupBytesPerSecond = 80 * 1024 * 1024;
   CMinimumFullSeconds = 2.0;
   CDefaultFullSeconds = 15.0;
   CIncrementalSeconds = 4.0;

var
   FBackupOperations : TDictionary<Integer, TBackupOperation>;
   FLock             : TCriticalSection;

function GetDatabaseFileSize(const ADatabasePath: string): Int64;
var
   Path : string;
begin
   Result := 0;
   Path := ADatabasePath;
   if SameText(Copy(Path, 1, Length('localhost:')), 'localhost:') then begin
      Delete(Path, 1, Length('localhost:'));
   end;
   if Path = '' then begin
      Exit;
   end;
   try
      if TFile.Exists(Path) then begin
         Result := TFile.GetSize(Path);
      end;
   except
      Result := 0;
   end;
end;

function EstimateDurationSeconds(const AOperation: TBackupOperation): Double;
begin
   if AOperation.Level = 0 then begin
      if AOperation.SourceSize <= 0 then begin
         Result := CDefaultFullSeconds;
      end
      else begin
         Result := Max(CMinimumFullSeconds,
            AOperation.SourceSize / CFullBackupBytesPerSecond);
      end;
   end
   else begin
      Result := CIncrementalSeconds;
   end;
end;

function SimulatedPercent(const AOperation: TBackupOperation): Integer;
var
   ElapsedSeconds   : Double;
   EstimatedSeconds : Double;
   Fraction         : Double;
begin
   ElapsedSeconds := (Now - AOperation.StartedAt) * SecsPerDay;
   if ElapsedSeconds < 0 then begin
      ElapsedSeconds := 0;
   end;
   EstimatedSeconds := EstimateDurationSeconds(AOperation);
   if EstimatedSeconds <= 0 then begin
      EstimatedSeconds := 1;
   end;

   { nbackup has no progress output. The bar is advanced with a smooth curve
     based on elapsed time and database size, always stopping below 100%. }
   Fraction := 1 - Exp(-(ElapsedSeconds / EstimatedSeconds) *
      CSimulatedCurveFactor);
   Result := Trunc(CSimulatedMaxPercent * Fraction);
   if Result < 0 then begin
      Result := 0;
   end;
   if Result > Round(CSimulatedMaxPercent) then begin
      Result := Round(CSimulatedMaxPercent);
   end;
end;

function TryBeginBackup(ADatabaseId, ALevel: Integer;
   const ADatabaseName, ADatabasePath: string): Boolean;
var
   Operation : TBackupOperation;
begin
   Operation.DatabaseName := ADatabaseName;
   Operation.Level := ALevel;
   Operation.SourceSize := GetDatabaseFileSize(ADatabasePath);
   Operation.StartedAt := Now;

   FLock.Enter;
   try
      if FBackupOperations.ContainsKey(ADatabaseId) then begin
         Result := False;
         Exit;
      end;
      FBackupOperations.Add(ADatabaseId, Operation);
      Result := True;
   finally
      FLock.Leave;
   end;
end;

procedure EndBackup(ADatabaseId: Integer);
begin
   FLock.Enter;
   try
      if FBackupOperations.ContainsKey(ADatabaseId) then begin
         FBackupOperations.Remove(ADatabaseId);
      end;
   finally
      FLock.Leave;
   end;
end;

function IsAnyBackupRunning: Boolean;
begin
   FLock.Enter;
   try
      Result := FBackupOperations.Count > 0;
   finally
      FLock.Leave;
   end;
end;

function IsDatabaseBackupRunning(ADatabaseId: Integer): Boolean;
begin
   FLock.Enter;
   try
      Result := FBackupOperations.ContainsKey(ADatabaseId);
   finally
      FLock.Leave;
   end;
end;

function GetBackupProgress(ADatabaseId: Integer;
   out AProgress: TBackupProgressInfo): Boolean;
var
   Operation : TBackupOperation;
begin
   AProgress := Default(TBackupProgressInfo);
   FLock.Enter;
   try
      if not FBackupOperations.TryGetValue(ADatabaseId, Operation) then begin
         Result := False;
         Exit;
      end;
      AProgress.DatabaseId := ADatabaseId;
      AProgress.DatabaseName := Operation.DatabaseName;
      AProgress.Level := Operation.Level;
      AProgress.Percent := SimulatedPercent(Operation);
      Result := True;
   finally
      FLock.Leave;
   end;
end;

function GetAnyBackupProgress(out AProgress: TBackupProgressInfo): Boolean;
var
   BestDatabaseId : Integer;
   BestOperation  : TBackupOperation;
   DatabaseId     : Integer;
   Found          : Boolean;
   Operation      : TBackupOperation;
begin
   AProgress := Default(TBackupProgressInfo);
   FLock.Enter;
   try
      Found := False;
      BestDatabaseId := 0;
      BestOperation := Default(TBackupOperation);
      for DatabaseId in FBackupOperations.Keys do begin
         Operation := FBackupOperations[DatabaseId];
         if (not Found) or (Operation.StartedAt < BestOperation.StartedAt) then begin
            Found := True;
            BestDatabaseId := DatabaseId;
            BestOperation := Operation;
         end;
      end;

      if not Found then begin
         Result := False;
         Exit;
      end;
      AProgress.DatabaseId := BestDatabaseId;
      AProgress.DatabaseName := BestOperation.DatabaseName;
      AProgress.Level := BestOperation.Level;
      AProgress.Percent := SimulatedPercent(BestOperation);
      Result := True;
   finally
      FLock.Leave;
   end;
end;

initialization
   FLock := TCriticalSection.Create;
   FBackupOperations := TDictionary<Integer, TBackupOperation>.Create;

finalization
   FBackupOperations.Free;
   FLock.Free;

end.
