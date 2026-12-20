unit FirebirdServerDetection;

interface

type
  TFirebirdServerState = (fssNotInstalled, fssStopped, fssRunning);

  TFirebirdEnvironmentStatus = record
    ServerState      : TFirebirdServerState;
    ServerVersion    : string;
    GbakInstalled    : Boolean;
    NbackupInstalled : Boolean;
    IsqlInstalled    : Boolean;
    GbakPath         : string;
    NbackupPath      : string;
    IsqlPath         : string;
  end;

function DetectFirebirdEnvironment: TFirebirdEnvironmentStatus; overload;
function DetectFirebirdEnvironment(const AGbakPath, ANbackupPath,
   AIsqlPath: string): TFirebirdEnvironmentStatus; overload;

implementation

uses
  System.StrUtils,
  System.SysUtils,
  Winapi.TlHelp32,
  Winapi.Windows,
  Winapi.Winsvc;

const
   CFirebirdServicePrefix = 'FirebirdServer';
   CFirebirdServiceDisplayName = 'Firebird Server';
   CProcessQueryLimitedInformation = $1000;
   CFirebirdProcessNames: array[0..3] of string = (
      'firebird.exe',
      'fbserver.exe',
      'fb_inet_server.exe',
      'fb_smp_server.exe'
   );

function QueryFullProcessImageNameW(hProcess: THandle; dwFlags: DWORD;
   lpExeName: PWideChar; var lpdwSize: DWORD): BOOL; stdcall;
   external 'kernel32.dll' name 'QueryFullProcessImageNameW';

function IsFirebirdServerProcess(const AExecutableName: string): Boolean;
var
   Index : Integer;
begin
   Result := False;
   for Index := Low(CFirebirdProcessNames) to High(CFirebirdProcessNames) do begin
      if SameText(AExecutableName, CFirebirdProcessNames[Index]) then begin
         Result := True;
         Exit;
      end;
   end;
end;

function IsFirebirdServerService(const AServiceName,
   ADisplayName: string): Boolean;
begin
   Result := StartsText(CFirebirdServicePrefix, AServiceName) or
      ContainsText(ADisplayName, CFirebirdServiceDisplayName);
end;

function ExtractExecutablePath(const ACommandLine: string): string;
var
   CommandLine : string;
   EndQuote    : Integer;
   ExeEnd      : Integer;
begin
   Result := '';
   CommandLine := Trim(ACommandLine);
   if CommandLine = '' then begin
      Exit;
   end;

   if CommandLine[1] = '"' then begin
      EndQuote := Pos('"', Copy(CommandLine, 2, MaxInt));
      if EndQuote > 0 then begin
         Result := Copy(CommandLine, 2, EndQuote - 1);
      end
      else begin
         Result := Copy(CommandLine, 2, MaxInt);
      end;
   end
   else begin
      ExeEnd := Pos('.exe', LowerCase(CommandLine));
      if ExeEnd > 0 then begin
         Result := Copy(CommandLine, 1, ExeEnd + 3);
      end
      else begin
         Result := CommandLine;
      end;
   end;
end;

function GetFileProductVersion(const AFileName: string): string;
var
   Handle        : DWORD;
   InfoSize      : DWORD;
   InfoData      : Pointer;
   Value         : Pointer;
   FixedInfo     : PVSFixedFileInfo;
   FixedInfoSize : UINT;
   Major         : Word;
   Minor         : Word;
   Release       : Word;
   Build         : Word;
begin
   Result := '';
   if not FileExists(AFileName) then begin
      Exit;
   end;

   Handle := 0;
   InfoSize := GetFileVersionInfoSize(PChar(AFileName), Handle);
   if InfoSize = 0 then begin
      Exit;
   end;

   GetMem(InfoData, InfoSize);
   try
      if not GetFileVersionInfo(PChar(AFileName), 0, InfoSize, InfoData) then begin
         Exit;
      end;

      Value := nil;
      FixedInfoSize := 0;
      if not VerQueryValue(InfoData, PChar('\'), Value, FixedInfoSize) then begin
         Exit;
      end;

      FixedInfo := PVSFixedFileInfo(Value);
      if (FixedInfo = nil) or (FixedInfoSize < SizeOf(TVSFixedFileInfo)) then begin
         Exit;
      end;

      Major := HiWord(FixedInfo^.dwProductVersionMS);
      Minor := LoWord(FixedInfo^.dwProductVersionMS);
      Release := HiWord(FixedInfo^.dwProductVersionLS);
      Build := LoWord(FixedInfo^.dwProductVersionLS);
      if (Major = 0) and (Minor = 0) and (Release = 0) and (Build = 0) then begin
         Major := HiWord(FixedInfo^.dwFileVersionMS);
         Minor := LoWord(FixedInfo^.dwFileVersionMS);
         Release := HiWord(FixedInfo^.dwFileVersionLS);
         Build := LoWord(FixedInfo^.dwFileVersionLS);
      end;
      if (Major = 0) and (Minor = 0) and (Release = 0) and (Build = 0) then begin
         Exit;
      end;

      Result := Format('%d.%d.%d.%d', [Major, Minor, Release, Build]);
   finally
      FreeMem(InfoData);
   end;
end;

function QueryServiceExecutable(AServiceManager: SC_HANDLE;
   const AServiceName: string): string;
var
   ServiceHandle : SC_HANDLE;
   BytesNeeded   : DWORD;
   Buffer        : Pointer;
   ServiceConfig : PQueryServiceConfig;
begin
   Result := '';
   ServiceHandle := OpenService(AServiceManager, PChar(AServiceName),
      SERVICE_QUERY_CONFIG);
   if ServiceHandle = 0 then begin
      Exit;
   end;
   try
      BytesNeeded := 0;
      QueryServiceConfig(ServiceHandle, nil, 0, BytesNeeded);
      if BytesNeeded = 0 then begin
         Exit;
      end;

      GetMem(Buffer, BytesNeeded);
      try
         if QueryServiceConfig(ServiceHandle, PQueryServiceConfig(Buffer),
            BytesNeeded, BytesNeeded) then begin
            ServiceConfig := PQueryServiceConfig(Buffer);
            Result := ExtractExecutablePath(ServiceConfig^.lpBinaryPathName);
         end;
      finally
         FreeMem(Buffer);
      end;
   finally
      CloseServiceHandle(ServiceHandle);
   end;
end;

procedure FindFirebirdService(AServiceManager: SC_HANDLE;
   var AInstalled, ARunning: Boolean;
   var AInstalledExecutable, ARunningExecutable: string);
const
   CInitialBufferSize = 64 * 1024;
var
   Services         : LPENUM_SERVICE_STATUS;
   BufferSize       : DWORD;
   BytesNeeded      : DWORD;
   ServicesReturned : DWORD;
   ResumeHandle     : DWORD;
   ServiceEntry     : LPENUM_SERVICE_STATUS;
   Index            : Integer;
   ServiceName      : string;
   DisplayName      : string;
   ServiceExe       : string;
begin
   BufferSize := CInitialBufferSize;
   repeat
      GetMem(Services, BufferSize);
      try
         ResumeHandle := 0;
         if not EnumServicesStatus(AServiceManager, SERVICE_WIN32, SERVICE_STATE_ALL,
            Services, BufferSize, BytesNeeded, ServicesReturned, ResumeHandle) then begin
            if (GetLastError = ERROR_MORE_DATA) and (BytesNeeded > BufferSize) then begin
               BufferSize := BytesNeeded;
               Continue;
            end;
            Exit;
         end;

         ServiceEntry := Services;
         for Index := 0 to Integer(ServicesReturned) - 1 do begin
            ServiceName := ServiceEntry^.lpServiceName;
            DisplayName := ServiceEntry^.lpDisplayName;
            if IsFirebirdServerService(ServiceName, DisplayName) then begin
               AInstalled := True;
               ServiceExe := '';
               if AInstalledExecutable = '' then begin
                  ServiceExe := QueryServiceExecutable(AServiceManager, ServiceName);
                  AInstalledExecutable := ServiceExe;
               end;
               if ServiceEntry^.ServiceStatus.dwCurrentState = SERVICE_RUNNING then begin
                  ARunning := True;
                  if ARunningExecutable = '' then begin
                     if ServiceExe <> '' then begin
                        ARunningExecutable := ServiceExe;
                     end
                     else begin
                        ARunningExecutable := QueryServiceExecutable(AServiceManager,
                           ServiceName);
                     end;
                  end;
               end;
            end;
            Inc(ServiceEntry);
         end;
         Exit;
      finally
         FreeMem(Services);
      end;
   until False;
end;

function GetProcessExecutablePath(AProcessId: DWORD): string;
var
   ProcessHandle : THandle;
   Buffer        : array[0..1023] of Char;
   BufferSize    : DWORD;
begin
   Result := '';
   ProcessHandle := OpenProcess(CProcessQueryLimitedInformation, False, AProcessId);
   if ProcessHandle = 0 then begin
      Exit;
   end;
   try
      BufferSize := Length(Buffer);
      if QueryFullProcessImageNameW(ProcessHandle, 0, @Buffer[0], BufferSize) then begin
         SetString(Result, PChar(@Buffer[0]), BufferSize);
      end;
   finally
      CloseHandle(ProcessHandle);
   end;
end;

function FindFirebirdServerProcess(out AExecutablePath: string): Boolean;
var
   Snapshot       : THandle;
   ProcessEntry   : TProcessEntry32;
   ExecutableName : string;
begin
   Result := False;
   AExecutablePath := '';
   Snapshot := CreateToolhelp32Snapshot(TH32CS_SNAPPROCESS, 0);
   if Snapshot = INVALID_HANDLE_VALUE then begin
      Exit;
   end;
   try
      ProcessEntry.dwSize := SizeOf(ProcessEntry);
      if not Process32First(Snapshot, ProcessEntry) then begin
         Exit;
      end;
      repeat
         ExecutableName := ProcessEntry.szExeFile;
         if IsFirebirdServerProcess(ExecutableName) then begin
            Result := True;
            if AExecutablePath = '' then begin
               AExecutablePath := GetProcessExecutablePath(ProcessEntry.th32ProcessID);
            end;
            if AExecutablePath <> '' then begin
               Exit;
            end;
         end;
      until not Process32Next(Snapshot, ProcessEntry);
   finally
      CloseHandle(Snapshot);
   end;
end;

function DetectFirebirdEnvironment: TFirebirdEnvironmentStatus;
begin
   Result := DetectFirebirdEnvironment('', '', '');
end;

function DetectFirebirdEnvironment(const AGbakPath, ANbackupPath,
   AIsqlPath: string): TFirebirdEnvironmentStatus;
var
   ServiceManager          : SC_HANDLE;
   ServiceInstalled        : Boolean;
   ServiceRunning          : Boolean;
   ServiceInstalledExe     : string;
   ServiceRunningExe       : string;
   ProcessRunning          : Boolean;
   ProcessExecutable       : string;
   ExecutablePath          : string;
   ToolsDirectory          : string;
begin
   Result.ServerState := fssNotInstalled;
   Result.ServerVersion := '';
   Result.GbakInstalled := False;
   Result.NbackupInstalled := False;
   Result.IsqlInstalled := False;
   Result.GbakPath := '';
   Result.NbackupPath := '';
   Result.IsqlPath := '';

   ServiceInstalled := False;
   ServiceRunning := False;
   ServiceInstalledExe := '';
   ServiceRunningExe := '';

   ServiceManager := OpenSCManager(nil, nil, SC_MANAGER_ENUMERATE_SERVICE);
   if ServiceManager <> 0 then begin
      try
         FindFirebirdService(ServiceManager, ServiceInstalled, ServiceRunning,
            ServiceInstalledExe, ServiceRunningExe);
      finally
         CloseServiceHandle(ServiceManager);
      end;
   end;

   ProcessRunning := FindFirebirdServerProcess(ProcessExecutable);

   if ServiceRunning or ProcessRunning then begin
      Result.ServerState := fssRunning;
   end
   else if ServiceInstalled then begin
      Result.ServerState := fssStopped;
   end;

   ExecutablePath := '';
   if Result.ServerState = fssRunning then begin
      if ServiceRunningExe <> '' then begin
         ExecutablePath := ServiceRunningExe;
      end
      else if ProcessExecutable <> '' then begin
         ExecutablePath := ProcessExecutable;
      end
      else begin
         ExecutablePath := ServiceInstalledExe;
      end;
   end
   else if Result.ServerState = fssStopped then begin
      ExecutablePath := ServiceInstalledExe;
   end;

   if ExecutablePath <> '' then begin
      Result.ServerVersion := GetFileProductVersion(ExecutablePath);
      ToolsDirectory := ExtractFileDir(ExecutablePath);
   end
   else begin
      ToolsDirectory := '';
   end;

   if Trim(AGbakPath) <> '' then begin
      Result.GbakPath := Trim(AGbakPath);
   end
   else if ToolsDirectory <> '' then begin
      Result.GbakPath := IncludeTrailingPathDelimiter(ToolsDirectory) +
         'gbak.exe';
   end;
   if Trim(ANbackupPath) <> '' then begin
      Result.NbackupPath := Trim(ANbackupPath);
   end
   else if ToolsDirectory <> '' then begin
      Result.NbackupPath := IncludeTrailingPathDelimiter(ToolsDirectory) +
         'nbackup.exe';
   end;
   if Trim(AIsqlPath) <> '' then begin
      Result.IsqlPath := Trim(AIsqlPath);
   end
   else if ToolsDirectory <> '' then begin
      Result.IsqlPath := IncludeTrailingPathDelimiter(ToolsDirectory) +
         'isql.exe';
   end;

   Result.GbakInstalled := (Result.GbakPath <> '') and
      FileExists(Result.GbakPath);
   Result.NbackupInstalled := (Result.NbackupPath <> '') and
      FileExists(Result.NbackupPath);
   Result.IsqlInstalled := (Result.IsqlPath <> '') and
      FileExists(Result.IsqlPath);
   if not Result.GbakInstalled then begin
      Result.GbakPath := '';
   end;
   if not Result.NbackupInstalled then begin
      Result.NbackupPath := '';
   end;
   if not Result.IsqlInstalled then begin
      Result.IsqlPath := '';
   end;
end;

end.
