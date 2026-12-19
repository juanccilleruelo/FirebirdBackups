unit ExternalTool;

interface

uses
  Winapi.Windows;

type
  TExternalProcessResult = record
    ProcessStarted : Boolean;
    ExitCode       : Integer;
    StandardOutput : string;
    StandardError  : string;
    ErrorMessage   : string;
  end;

const
  CBackupProcessTimeoutMs = 2 * 60 * 60 * 1000;
  CIsqlProcessTimeoutMs = 5 * 60 * 1000;

function BuildToolEnvironmentBlock(const AUserName,
   APassword: string): string;
function BuildDatabaseTarget(const ADatabasePath: string): string;
function CheckDestinationReady(const ADirectory: string;
   ARequiredBytes: Int64): string;
function GetLocalFileSize(const APath: string; out AFileSize: Int64): Boolean;
function NormalizeDirectoryPath(const APath: string;
   out ANormalizedPath: string): Boolean;
function QuoteArgument(const AValue: string): string;
function RedactSecret(const AText, ASecret: string): string;
function RunExternalProcess(const AExecutablePath, ACommandLine,
   AEnvironmentBlock, AWorkingDirectory: string;
   ATimeoutMs: DWORD): TExternalProcessResult;
function SafeFileNamePart(const AValue: string): string;

implementation

uses
   System.Classes,
   System.IOUtils,
   System.SysUtils;

procedure ReleaseHandle(var AHandle: THandle);
begin
   if AHandle <> 0 then begin
      CloseHandle(AHandle);
      AHandle := 0;
   end;
end;

function SafeFileNamePart(const AValue: string): string;
const
   InvalidChars = ['<', '>', ':', '"', '/', '\', '|', '?', '*'];
var
   Index   : Integer;
   Invalid : Boolean;
begin
   Result := AValue;
   for Index := 1 to Length(Result) do begin
      Invalid := (Result[Index] < ' ') or
         CharInSet(Result[Index], InvalidChars);
      if Invalid then begin
         Result[Index] := '_';
      end;
   end;
   while (Length(Result) > 0) and
      ((Result[Length(Result)] = '.') or (Result[Length(Result)] = ' ')) do begin
      Delete(Result, Length(Result), 1);
   end;
   Result := Trim(Result);
   if Result = '' then begin
      Result := 'Database';
   end;
   if Length(Result) > 60 then begin
      Result := Copy(Result, 1, 60);
   end;
end;

function QuoteArgument(const AValue: string): string;
begin
   Result := '"' + AValue + '"';
end;

function BuildDatabaseTarget(const ADatabasePath: string): string;
begin
   { The database registry currently holds a local path. Prefixing it forces
     Firebird tools to use the running server and its authentication instead
     of the embedded engine. }
   if SameText(Copy(ADatabasePath, 1, Length('localhost:')), 'localhost:') then begin
      Result := ADatabasePath;
   end
   else begin
      Result := 'localhost:' + ADatabasePath;
   end;
end;

function IsEnvironmentEntry(const AEntry, AName: string): Boolean;
var
   EqualPos : Integer;
begin
   EqualPos := Pos('=', AEntry);
   Result := (EqualPos > 1) and
      SameText(Copy(AEntry, 1, EqualPos - 1), AName);
end;

function BuildToolEnvironmentBlock(const AUserName,
   APassword: string): string;
var
   Entries     : TStringList;
   Entry       : string;
   Environment : LPWSTR;
   Index       : Integer;
   Current     : PWideChar;
begin
   Entries := TStringList.Create;
   try
      Entries.CaseSensitive := False;
      Entries.Sorted := True;

      Environment := GetEnvironmentStringsW;
      if Environment <> nil then begin
         try
            Current := Environment;
            while Current^ <> #0 do begin
               Entry := Current;
               Entries.Add(Entry);
               Inc(Current, Length(Entry) + 1);
            end;
         finally
            FreeEnvironmentStringsW(Environment);
         end;
      end;

      for Index := Entries.Count - 1 downto 0 do begin
         if IsEnvironmentEntry(Entries[Index], 'ISC_USER') or
            IsEnvironmentEntry(Entries[Index], 'ISC_PASSWORD') then begin
            Entries.Delete(Index);
         end;
      end;

      if AUserName <> '' then begin
         Entries.Add('ISC_USER=' + AUserName);
      end;
      if APassword <> '' then begin
         Entries.Add('ISC_PASSWORD=' + APassword);
      end;

      Result := '';
      for Index := 0 to Entries.Count - 1 do begin
         Result := Result + Entries[Index] + #0;
      end;
      Result := Result + #0;
   finally
      Entries.Free;
   end;
end;

procedure DrainPipe(AHandle: THandle; AStream: TMemoryStream);
var
   Available : DWORD;
   Buffer    : TBytes;
   BytesRead : DWORD;
begin
   while PeekNamedPipe(AHandle, nil, 0, nil, @Available, nil) and
      (Available > 0) do begin
      SetLength(Buffer, Available);
      if not ReadFile(AHandle, Buffer[0], Available, BytesRead, nil) then begin
         Exit;
      end;
      if BytesRead = 0 then begin
         Exit;
      end;
      AStream.WriteBuffer(Buffer[0], BytesRead);
   end;
end;

function StreamToText(AStream: TMemoryStream): string;
var
   Bytes : TBytes;
begin
   Result := '';
   if AStream.Size = 0 then begin
      Exit;
   end;
   SetLength(Bytes, AStream.Size);
   Move(AStream.Memory^, Bytes[0], AStream.Size);
   Result := TEncoding.ANSI.GetString(Bytes);
end;

function RedactSecret(const AText, ASecret: string): string;
begin
   if ASecret = '' then begin
      Result := AText;
      Exit;
   end;
   Result := StringReplace(AText, ASecret, '********', [rfReplaceAll]);
end;

function RunExternalProcess(const AExecutablePath, ACommandLine,
   AEnvironmentBlock, AWorkingDirectory: string;
   ATimeoutMs: DWORD): TExternalProcessResult;
var
   CommandLine       : string;
   ErrorStream       : TMemoryStream;
   ExitCode          : DWORD;
   NullHandle        : THandle;
   OutputStream      : TMemoryStream;
   ProcessInfo       : TProcessInformation;
   SecurityAttributes: TSecurityAttributes;
   StandardErrorRead : THandle;
   StandardErrorWrite: THandle;
   StandardOutputRead: THandle;
   StandardOutputWrite: THandle;
   StartupInfo       : TStartupInfo;
   StartTick         : UInt64;
   WaitResult        : DWORD;
begin
   { There is no user cancellation. When a timeout expires the child process is
     terminated and the operation reports an error. }
   Result := Default(TExternalProcessResult);
   Result.ExitCode := -1;
   OutputStream := nil;
   ErrorStream := nil;
   NullHandle := 0;
   ProcessInfo.hProcess := 0;
   ProcessInfo.hThread := 0;
   StandardErrorRead := 0;
   StandardErrorWrite := 0;
   StandardOutputRead := 0;
   StandardOutputWrite := 0;

   FillChar(SecurityAttributes, SizeOf(SecurityAttributes), 0);
   SecurityAttributes.nLength := SizeOf(SecurityAttributes);
   SecurityAttributes.bInheritHandle := True;

   try
      if not CreatePipe(StandardOutputRead, StandardOutputWrite,
         @SecurityAttributes, 0) then begin
         Result.ErrorMessage := 'No se pudo crear el canal de salida del proceso: ' +
            SysErrorMessage(GetLastError);
         Exit;
      end;
      if not CreatePipe(StandardErrorRead, StandardErrorWrite,
         @SecurityAttributes, 0) then begin
         Result.ErrorMessage := 'No se pudo crear el canal de error del proceso: ' +
            SysErrorMessage(GetLastError);
         Exit;
      end;
      if not SetHandleInformation(StandardOutputRead, HANDLE_FLAG_INHERIT, 0) then begin
         Result.ErrorMessage := 'No se pudo configurar el canal de salida del proceso: ' +
            SysErrorMessage(GetLastError);
         Exit;
      end;
      if not SetHandleInformation(StandardErrorRead, HANDLE_FLAG_INHERIT, 0) then begin
         Result.ErrorMessage := 'No se pudo configurar el canal de error del proceso: ' +
            SysErrorMessage(GetLastError);
         Exit;
      end;

      NullHandle := CreateFile('NUL', GENERIC_READ, FILE_SHARE_READ or FILE_SHARE_WRITE,
         @SecurityAttributes, OPEN_EXISTING, FILE_ATTRIBUTE_NORMAL, 0);
      if NullHandle = INVALID_HANDLE_VALUE then begin
         NullHandle := 0;
         Result.ErrorMessage := 'No se pudo preparar la entrada del proceso: ' +
            SysErrorMessage(GetLastError);
         Exit;
      end;

      FillChar(StartupInfo, SizeOf(StartupInfo), 0);
      StartupInfo.cb := SizeOf(StartupInfo);
      StartupInfo.dwFlags := STARTF_USESTDHANDLES;
      StartupInfo.hStdInput := NullHandle;
      StartupInfo.hStdOutput := StandardOutputWrite;
      StartupInfo.hStdError := StandardErrorWrite;

      FillChar(ProcessInfo, SizeOf(ProcessInfo), 0);
      CommandLine := ACommandLine;

      if not CreateProcess(PChar(AExecutablePath), PChar(CommandLine), nil, nil,
         True, CREATE_NO_WINDOW or CREATE_UNICODE_ENVIRONMENT,
         Pointer(PChar(AEnvironmentBlock)), PChar(AWorkingDirectory),
         StartupInfo, ProcessInfo) then begin
         Result.ErrorMessage := 'No se pudo iniciar el proceso: ' +
            SysErrorMessage(GetLastError);
         Exit;
      end;
      Result.ProcessStarted := True;

      ReleaseHandle(StandardOutputWrite);
      ReleaseHandle(StandardErrorWrite);
      ReleaseHandle(NullHandle);
      ReleaseHandle(ProcessInfo.hThread);

      OutputStream := TMemoryStream.Create;
      ErrorStream := TMemoryStream.Create;
      StartTick := GetTickCount64;

      repeat
         DrainPipe(StandardOutputRead, OutputStream);
         DrainPipe(StandardErrorRead, ErrorStream);
         WaitResult := WaitForSingleObject(ProcessInfo.hProcess, 50);
         if WaitResult = WAIT_FAILED then begin
            Result.ErrorMessage := 'No se pudo esperar a que terminara el proceso: ' +
               SysErrorMessage(GetLastError);
            Break;
         end;
         if (WaitResult = WAIT_TIMEOUT) and (ATimeoutMs > 0) and
            (GetTickCount64 - StartTick >= ATimeoutMs) then begin
            Result.ErrorMessage := Format(
               'El proceso excedi'#243' el tiempo m'#225'ximo permitido (%d segundos).',
               [Integer(ATimeoutMs div 1000)]);
            TerminateProcess(ProcessInfo.hProcess, 1);
            WaitForSingleObject(ProcessInfo.hProcess, 5000);
            Break;
         end;
      until WaitResult = WAIT_OBJECT_0;

      DrainPipe(StandardOutputRead, OutputStream);
      DrainPipe(StandardErrorRead, ErrorStream);

      if GetExitCodeProcess(ProcessInfo.hProcess, ExitCode) then begin
         Result.ExitCode := Integer(ExitCode);
      end
      else begin
         Result.ErrorMessage := 'No se pudo obtener el c'#243'digo de salida del proceso: ' +
            SysErrorMessage(GetLastError);
      end;

      Result.StandardOutput := StreamToText(OutputStream);
      Result.StandardError := StreamToText(ErrorStream);
   finally
      FreeAndNil(OutputStream);
      FreeAndNil(ErrorStream);
      ReleaseHandle(StandardOutputRead);
      ReleaseHandle(StandardErrorRead);
      ReleaseHandle(StandardOutputWrite);
      ReleaseHandle(StandardErrorWrite);
      ReleaseHandle(NullHandle);
      ReleaseHandle(ProcessInfo.hThread);
      ReleaseHandle(ProcessInfo.hProcess);
   end;
end;

function NormalizeDirectoryPath(const APath: string;
   out ANormalizedPath: string): Boolean;
var
   FullPath : string;
begin
   Result := False;
   ANormalizedPath := '';
   if Trim(APath) = '' then begin
      Exit;
   end;
   try
      FullPath := TPath.GetFullPath(APath);
      if (Length(FullPath) > 3) and (FullPath[Length(FullPath)] = PathDelim) then begin
         ANormalizedPath := Copy(FullPath, 1, Length(FullPath) - 1);
      end
      else begin
         ANormalizedPath := FullPath;
      end;
      Result := TDirectory.Exists(ANormalizedPath);
   except
      Result := False;
   end;
end;

function FormatByteSize(ABytes: Int64): string;
begin
   if ABytes >= 1024 * 1024 * 1024 then begin
      Result := Format('%.2f GB',
         [ABytes / (1024.0 * 1024.0 * 1024.0)]);
   end
   else if ABytes >= 1024 * 1024 then begin
      Result := Format('%.2f MB', [ABytes / (1024.0 * 1024.0)]);
   end
   else if ABytes >= 1024 then begin
      Result := Format('%.2f KB', [ABytes / 1024.0]);
   end
   else begin
      Result := Format('%d bytes', [ABytes]);
   end;
end;

function RequiredSpaceWithMargin(ABytes: Int64): Int64;
var
   Margin : Int64;
begin
   if ABytes <= 0 then begin
      Result := 0;
      Exit;
   end;
   Margin := ABytes div 10;
   if Margin < 1024 * 1024 then begin
      Margin := 1024 * 1024;
   end;
   Result := ABytes + Margin;
end;

function CheckDestinationReady(const ADirectory: string;
   ARequiredBytes: Int64): string;
var
   FreeAvailable : TLargeInteger;
   Normalized    : string;
   ProbeFile     : string;
   ProbeGuid     : TGUID;
   RequiredBytes : Int64;
   TotalBytes    : TLargeInteger;
   TotalFree     : TLargeInteger;
   WriteError    : string;
   Written       : Boolean;
begin
   Result := '';
   if not NormalizeDirectoryPath(ADirectory, Normalized) then begin
      Result := 'El directorio de destino no existe o no es accesible: ' +
         ADirectory;
      Exit;
   end;

   CreateGUID(ProbeGuid);
   ProbeFile := TPath.Combine(Normalized,
      '.firebirdbackups_write_' + GUIDToString(ProbeGuid) + '.tmp');
   Written := False;
   WriteError := '';
   try
      TFile.WriteAllText(ProbeFile, 'check', TEncoding.ASCII);
      Written := True;
   except
      on E: Exception do begin
         WriteError := E.Message;
      end;
   end;
   if FileExists(ProbeFile) then begin
      try
         TFile.Delete(ProbeFile);
      except
         on E: Exception do begin
            if WriteError = '' then begin
               WriteError :=
                  'No se pudo eliminar el archivo de prueba: ' + E.Message;
            end;
         end;
      end;
   end;
   if (not Written) or (WriteError <> '') then begin
      if WriteError = '' then begin
         WriteError := 'acceso de escritura denegado.';
      end;
      Result := 'No se puede escribir en el directorio de destino "' +
         Normalized + '": ' + WriteError;
      Exit;
   end;

   FreeAvailable := 0;
   TotalBytes := 0;
   TotalFree := 0;
   if not GetDiskFreeSpaceEx(PChar(Normalized), FreeAvailable, TotalBytes,
      @TotalFree) then begin
      Result := 'No se pudo obtener el espacio libre del directorio de destino: ' +
         SysErrorMessage(GetLastError);
      Exit;
   end;
   RequiredBytes := RequiredSpaceWithMargin(ARequiredBytes);
   if (RequiredBytes > 0) and (FreeAvailable < RequiredBytes) then begin
      Result := Format(
         'No hay espacio libre suficiente en el destino. Se necesitan %s y hay %s disponibles.',
         [FormatByteSize(RequiredBytes), FormatByteSize(FreeAvailable)]);
   end;
end;

function GetLocalFileSize(const APath: string; out AFileSize: Int64): Boolean;
var
   LocalPath : string;
begin
   Result := False;
   AFileSize := 0;
   LocalPath := APath;
   if SameText(Copy(LocalPath, 1, Length('localhost:')), 'localhost:') then begin
      Delete(LocalPath, 1, Length('localhost:'));
   end;
   if Trim(LocalPath) = '' then begin
      Exit;
   end;
   try
      if TFile.Exists(LocalPath) then begin
         AFileSize := TFile.GetSize(LocalPath);
         Result := True;
      end;
   except
      AFileSize := 0;
      Result := False;
   end;
end;

end.
