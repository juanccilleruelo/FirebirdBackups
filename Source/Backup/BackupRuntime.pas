unit BackupRuntime;

interface

uses
   ConfigurationDatabase,
   Winapi.Windows;

type
  TBackupOperationKind = (bokBackup, bokRestore, bokVerificationRestore);

  TBackupProgressInfo = record
    DatabaseId   : Integer;
    DatabaseName : string;
    Method       : TBackupMethod;
    Kind         : TBackupOperationKind;
    Level        : Integer;
    Percent      : Integer;
  end;

procedure EndBackup(ADatabaseId: Integer);
function GetAnyBackupProgress(out AProgress: TBackupProgressInfo): Boolean;
function GetBackupProgress(ADatabaseId: Integer;
   out AProgress: TBackupProgressInfo): Boolean;
function IsAnyBackupRunning: Boolean;
function IsDatabaseOperationActive(ADatabaseId: Integer): Boolean;
function IsDatabaseBackupRunning(ADatabaseId: Integer): Boolean;
procedure ReleaseDatabaseLock(ALockHandle: THandle);
function TryAcquireDatabaseLock(ADatabaseId: Integer;
   out ALockHandle: THandle): Boolean;
function TryBeginBackup(ADatabaseId: Integer; AMethod: TBackupMethod;
   ALevel: Integer;
   const ADatabaseName, ADatabasePath: string): Boolean;
function TryBeginRestore(ADatabaseId: Integer; AMethod: TBackupMethod;
   const ADatabaseName: string; AEstimatedBytes: Int64;
   AKind: TBackupOperationKind = bokRestore): Boolean;

implementation

uses
   System.Generics.Collections,
   System.IOUtils,
   System.Math,
   System.SyncObjs,
   System.SysUtils;

type
   TBackupOperation = record
      LockHandle   : THandle;
      DatabaseName : string;
      Method       : TBackupMethod;
      Kind         : TBackupOperationKind;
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
   CRestoreBytesPerSecond = 10 * 1024 * 1024;
   CMinimumRestoreSeconds = 3.0;
   CDefaultRestoreSeconds = 15.0;
   CDeleteAccess = $00010000;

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
   if AOperation.Kind <> bokBackup then begin
      if AOperation.SourceSize <= 0 then begin
         Result := CDefaultRestoreSeconds;
      end
      else begin
         Result := Max(CMinimumRestoreSeconds,
            AOperation.SourceSize / CRestoreBytesPerSecond);
      end;
   end
   else if AOperation.Level = 0 then begin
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

   { Firebird utilities have no progress output. The bar is advanced with a
     smooth curve based on elapsed time and size, always stopping below 100%. }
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

function OperationLockFileName(ADatabaseId: Integer): string;
begin
   Result := TPath.Combine(ExtractFilePath(ParamStr(0)),
      'FirebirdBackups.operation.' + IntToStr(ADatabaseId) + '.lock');
end;

function TryAcquireOperationLock(ADatabaseId: Integer;
   out AHandle: THandle): Boolean;
var
   FileName : string;
begin
   Result := False;
   AHandle := 0;
   FileName := OperationLockFileName(ADatabaseId);
   AHandle := CreateFile(PChar(FileName),
      GENERIC_READ or GENERIC_WRITE or CDeleteAccess, 0, nil, OPEN_ALWAYS,
      FILE_ATTRIBUTE_HIDDEN or FILE_FLAG_DELETE_ON_CLOSE, 0);
   if AHandle = INVALID_HANDLE_VALUE then begin
      AHandle := 0;
      Exit;
   end;
   Result := True;
end;

function TryAcquireDatabaseLock(ADatabaseId: Integer;
   out ALockHandle: THandle): Boolean;
begin
   Result := TryAcquireOperationLock(ADatabaseId, ALockHandle);
end;

procedure ReleaseDatabaseLock(ALockHandle: THandle);
begin
   if ALockHandle <> 0 then begin
      CloseHandle(ALockHandle);
   end;
end;

function IsDatabaseOperationActive(ADatabaseId: Integer): Boolean;
begin
   if IsDatabaseBackupRunning(ADatabaseId) then begin
      Result := True;
      Exit;
   end;
   Result := TFile.Exists(OperationLockFileName(ADatabaseId));
end;

function TryBeginBackup(ADatabaseId: Integer; AMethod: TBackupMethod;
   ALevel: Integer;
   const ADatabaseName, ADatabasePath: string): Boolean;
var
   Operation : TBackupOperation;
begin
   Operation.DatabaseName := ADatabaseName;
   Operation.Method := AMethod;
   Operation.Kind := bokBackup;
   Operation.Level := ALevel;
   Operation.SourceSize := GetDatabaseFileSize(ADatabasePath);
   Operation.StartedAt := Now;

   FLock.Enter;
   try
      if FBackupOperations.ContainsKey(ADatabaseId) then begin
         Result := False;
         Exit;
      end;
      if not TryAcquireOperationLock(ADatabaseId, Operation.LockHandle) then begin
         Result := False;
         Exit;
      end;
      FBackupOperations.Add(ADatabaseId, Operation);
      Result := True;
   finally
      FLock.Leave;
   end;
end;

function TryBeginRestore(ADatabaseId: Integer; AMethod: TBackupMethod;
   const ADatabaseName: string; AEstimatedBytes: Int64;
   AKind: TBackupOperationKind): Boolean;
var
   Operation : TBackupOperation;
begin
   Operation.DatabaseName := ADatabaseName;
   Operation.Method := AMethod;
   Operation.Kind := AKind;
   Operation.Level := 0;
   Operation.SourceSize := AEstimatedBytes;
   Operation.StartedAt := Now;

   FLock.Enter;
   try
      if FBackupOperations.ContainsKey(ADatabaseId) then begin
         Result := False;
         Exit;
      end;
      if not TryAcquireOperationLock(ADatabaseId, Operation.LockHandle) then begin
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
var
   LockHandle : THandle;
begin
   LockHandle := 0;
   FLock.Enter;
   try
      if FBackupOperations.ContainsKey(ADatabaseId) then begin
         LockHandle := FBackupOperations[ADatabaseId].LockHandle;
         FBackupOperations.Remove(ADatabaseId);
      end;
   finally
      FLock.Leave;
   end;
   if LockHandle <> 0 then begin
      CloseHandle(LockHandle);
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
      AProgress.Method := Operation.Method;
      AProgress.Kind := Operation.Kind;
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
      AProgress.Method := BestOperation.Method;
      AProgress.Kind := BestOperation.Kind;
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
