unit NBackupExecutor;

interface

uses
  FirebirdCredentials;

type
  TNBackupRequest = record
    DatabaseId     : Integer;
    DatabaseName   : string;
    DatabasePath   : string;
    DestinationPath: string;
    Level          : Integer;
    AuthType       : TFirebirdAuthType;
    UserName       : string;
    Password       : string;
    PasswordFile   : string;
  end;

  TNBackupResult = record
    ProcessStarted : Boolean;
    Success        : Boolean;
    ExitCode       : Integer;
    StartedAt      : TDateTime;
    FinishedAt     : TDateTime;
    DestinationPath: string;
    BackupFilePath : string;
    StandardOutput : string;
    StandardError  : string;
    ErrorMessage   : string;
  end;

  TNBackupRestoreResult = record
    ProcessStarted : Boolean;
    Success        : Boolean;
    ExitCode       : Integer;
    StartedAt      : TDateTime;
    FinishedAt     : TDateTime;
    RestoredDatabasePath: string;
    StandardOutput : string;
    StandardError  : string;
    ErrorMessage   : string;
  end;

  TFirebirdConnectionCheckResult = record
    ProcessStarted : Boolean;
    Success        : Boolean;
    ExitCode       : Integer;
    Output         : string;
    ErrorMessage   : string;
  end;

function CheckFirebirdConnection(const AIsqlPath, ADatabasePath: string;
   const ACredential: TFirebirdCredential): TFirebirdConnectionCheckResult;
function CheckDestinationReady(const ADirectory: string;
   ARequiredBytes: Int64): string;
function BuildNBackupDiagnostics(const AResult: TNBackupResult): string;
function BuildNBackupRestoreDiagnostics(
   const AResult: TNBackupRestoreResult): string;
function CheckRestoredDatabase(const AIsqlPath, ADatabasePath: string;
   const ACredential: TFirebirdCredential): TFirebirdConnectionCheckResult;
function RunNBackup(const AExecutablePath: string;
   const ARequest: TNBackupRequest): TNBackupResult;
function RunNBackupRestore(const AExecutablePath,
   ARestoredDatabasePath: string;
   const ABackupFiles: array of string): TNBackupRestoreResult;
function GetLocalFileSize(const APath: string; out AFileSize: Int64): Boolean;
function SafeFileNamePart(const AValue: string): string;

implementation

uses
   System.Classes,
   System.IOUtils,
   System.StrUtils,
   System.SysUtils,
   Winapi.Windows;

type
  TProcessRunResult = record
    ProcessStarted : Boolean;
    ExitCode       : Integer;
    StandardOutput : string;
    StandardError  : string;
    ErrorMessage   : string;
  end;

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

function BuildBackupFilePath(const ARequest: TNBackupRequest;
   const ADestinationPath: string; AStartedAt: TDateTime): string;
var
   BaseName    : string;
   Candidate   : string;
   Counter     : Integer;
   FileName    : string;
   LevelText   : string;
   Timestamp   : string;
begin
   if ARequest.Level = 0 then begin
      LevelText := 'FULL';
   end
   else begin
      LevelText := 'INC';
   end;

   BaseName := SafeFileNamePart(ARequest.DatabaseName);
   if Trim(ARequest.DatabaseName) = '' then begin
      BaseName := SafeFileNamePart(
         TPath.GetFileNameWithoutExtension(ARequest.DatabasePath));
   end;

   Counter := 1;
   Timestamp := FormatDateTime('yyyymmdd_hhnnss_zzz', AStartedAt);
   repeat
      if Counter = 1 then begin
         FileName := Format('%s_DB%d_%s_%s.nbk',
            [Timestamp, ARequest.DatabaseId, BaseName, LevelText]);
      end
      else begin
         FileName := Format('%s_DB%d_%s_%s_%d.nbk',
            [Timestamp, ARequest.DatabaseId, BaseName, LevelText, Counter]);
      end;
      Candidate := TPath.Combine(ADestinationPath, FileName);
      Inc(Counter);
   until not FileExists(Candidate);

   Result := Candidate;
end;

function QuoteArgument(const AValue: string): string;
begin
   Result := '"' + AValue + '"';
end;

function BuildDatabaseTarget(const ADatabasePath: string): string;
begin
   { The database registry currently holds a local path. Prefixing it forces
     nbackup to use the running Firebird server and its authentication instead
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

function BuildEnvironmentBlock(const AUserName, APassword: string): string;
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

function RemoveTemporaryScriptDiagnostics(const AText: string): string;
var
   Index    : Integer;
   LineText : string;
   Lines    : TStringList;
begin
   Result := AText;
   if AText = '' then begin
      Exit;
   end;

   Lines := TStringList.Create;
   try
      Lines.Text := AText;
      for Index := Lines.Count - 1 downto 0 do begin
         LineText := Lines[Index];
         if (Pos('After line', LineText) > 0) and
            (Pos('fbcheck_', LineText) > 0) then begin
            Lines.Delete(Index);
         end;
      end;
      Result := Trim(Lines.Text);
   finally
      Lines.Free;
   end;
end;

const
   { There is no user cancellation. When a timeout expires the child process is
     terminated and the operation reports an error. }
   CNBackupProcessTimeoutMs = 2 * 60 * 60 * 1000;
   CIsqlProcessTimeoutMs = 5 * 60 * 1000;

function RunHiddenProcess(const AExecutablePath, ACommandLine,
   AEnvironmentBlock, AWorkingDirectory: string;
   ATimeoutMs: DWORD): TProcessRunResult;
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
   Result := Default(TProcessRunResult);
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

function RunNBackup(const AExecutablePath: string;
   const ARequest: TNBackupRequest): TNBackupResult;
var
   CommandLine       : string;
   Credential        : TFirebirdCredential;
   CredentialError   : string;
   DestinationPath   : string;
   EnvironmentBlock  : string;
   ProcessResult     : TProcessRunResult;
   ToolsDirectory    : string;
begin
   Result := Default(TNBackupResult);
   Result.ProcessStarted := False;
   Result.Success := False;
   Result.ExitCode := -1;
   Result.StartedAt := Now;
   Result.FinishedAt := Result.StartedAt;

   if (ARequest.Level < 0) or (ARequest.Level > 1) then begin
      Result.ErrorMessage := 'Nivel de copia no v'#225'lido.';
      Exit;
   end;
   Credential.AuthType := ARequest.AuthType;
   Credential.UserName := ARequest.UserName;
   Credential.Password := ARequest.Password;
   Credential.PasswordFile := ARequest.PasswordFile;
   if not ValidateFirebirdCredential(Credential, CredentialError) then begin
      Result.ErrorMessage := CredentialError;
      Exit;
   end;
   if not FileExists(AExecutablePath) then begin
      Result.ErrorMessage := 'No se encontr'#243' nbackup.exe en la instalaci'#243'n local de Firebird.';
      Exit;
   end;
   if not NormalizeDirectoryPath(ARequest.DestinationPath, DestinationPath) then begin
      Result.ErrorMessage := 'El directorio de destino no existe o no es v'#225'lido.';
      Exit;
   end;

   Result.DestinationPath := DestinationPath;
   Result.BackupFilePath := BuildBackupFilePath(ARequest, DestinationPath,
      Result.StartedAt);

   CommandLine := QuoteArgument(AExecutablePath) + ' -B ' +
      IntToStr(ARequest.Level) + ' ' +
      QuoteArgument(BuildDatabaseTarget(ARequest.DatabasePath)) + ' ' +
      QuoteArgument(Result.BackupFilePath);
   if ARequest.AuthType = fatFile then begin
      CommandLine := CommandLine + ' -FE ' +
         QuoteArgument(ARequest.PasswordFile);
   end;
   case ARequest.AuthType of
      fatServer:
         EnvironmentBlock := BuildEnvironmentBlock(ARequest.UserName,
            ARequest.Password);
      fatFile:
         EnvironmentBlock := BuildEnvironmentBlock(ARequest.UserName, '');
      fatWindows:
         EnvironmentBlock := BuildEnvironmentBlock('', '');
   end;
   ToolsDirectory := ExtractFileDir(AExecutablePath);

   ProcessResult := RunHiddenProcess(AExecutablePath, CommandLine,
      EnvironmentBlock, ToolsDirectory, CNBackupProcessTimeoutMs);
   Result.ProcessStarted := ProcessResult.ProcessStarted;
   Result.ExitCode := ProcessResult.ExitCode;
   Result.StandardOutput := RedactSecret(ProcessResult.StandardOutput,
      ARequest.Password);
   Result.StandardError := RedactSecret(ProcessResult.StandardError,
      ARequest.Password);
   Result.ErrorMessage := ProcessResult.ErrorMessage;
   Result.FinishedAt := Now;

   if not Result.ProcessStarted then begin
      Exit;
   end;

   if Result.ErrorMessage <> '' then begin
      Exit;
   end;

   Result.Success := Result.ExitCode = 0;
   if Result.Success and
      (not FileExists(Result.BackupFilePath) or
       (TFile.GetSize(Result.BackupFilePath) = 0)) then begin
      Result.Success := False;
      Result.ErrorMessage :=
         'nbackup finaliz'#243' correctamente, pero no se gener'#243' el archivo de copia.';
   end
   else if not Result.Success then begin
      Result.ErrorMessage := 'nbackup finaliz'#243' con c'#243'digo ' +
         IntToStr(Result.ExitCode) + '.';
   end;
end;

function RunNBackupRestore(const AExecutablePath,
   ARestoredDatabasePath: string;
   const ABackupFiles: array of string): TNBackupRestoreResult;
var
   CommandLine      : string;
   EnvironmentBlock : string;
   Index            : Integer;
   ProcessResult    : TProcessRunResult;
   TargetDirectory  : string;
   ToolsDirectory   : string;
begin
   Result := Default(TNBackupRestoreResult);
   Result.ExitCode := -1;
   Result.StartedAt := Now;
   Result.FinishedAt := Result.StartedAt;
   Result.RestoredDatabasePath := ARestoredDatabasePath;

   if not FileExists(AExecutablePath) then begin
      Result.ErrorMessage :=
         'No se encontr'#243' nbackup.exe en la instalaci'#243'n local de Firebird.';
      Exit;
   end;
   if Trim(ARestoredDatabasePath) = '' then begin
      Result.ErrorMessage := 'No se indic'#243' el archivo de base de datos de destino.';
      Exit;
   end;
   if FileExists(ARestoredDatabasePath) then begin
      Result.ErrorMessage := 'El archivo de destino ya existe.';
      Exit;
   end;
   TargetDirectory := TPath.GetDirectoryName(ARestoredDatabasePath);
   if (TargetDirectory = '') or (not TDirectory.Exists(TargetDirectory)) then begin
      Result.ErrorMessage := 'El directorio de destino no existe o no es v'#225'lido.';
      Exit;
   end;
   if Length(ABackupFiles) = 0 then begin
      Result.ErrorMessage := 'No hay archivos de copia para restaurar.';
      Exit;
   end;
   for Index := Low(ABackupFiles) to High(ABackupFiles) do begin
      if not FileExists(ABackupFiles[Index]) then begin
         Result.ErrorMessage := 'No se encontr'#243' el archivo de copia: ' +
            ABackupFiles[Index];
         Exit;
      end;
      if TFile.GetSize(ABackupFiles[Index]) = 0 then begin
         Result.ErrorMessage := 'El archivo de copia est'#225' vac'#237'o: ' +
            ABackupFiles[Index];
         Exit;
      end;
   end;

   CommandLine := QuoteArgument(AExecutablePath) + ' -R ' +
      QuoteArgument(ARestoredDatabasePath);
   for Index := Low(ABackupFiles) to High(ABackupFiles) do begin
      CommandLine := CommandLine + ' ' + QuoteArgument(ABackupFiles[Index]);
   end;
   EnvironmentBlock := BuildEnvironmentBlock('', '');
   ToolsDirectory := ExtractFileDir(AExecutablePath);

   ProcessResult := RunHiddenProcess(AExecutablePath, CommandLine,
      EnvironmentBlock, ToolsDirectory, CNBackupProcessTimeoutMs);
   Result.ProcessStarted := ProcessResult.ProcessStarted;
   Result.ExitCode := ProcessResult.ExitCode;
   Result.StandardOutput := ProcessResult.StandardOutput;
   Result.StandardError := ProcessResult.StandardError;
   Result.ErrorMessage := ProcessResult.ErrorMessage;
   Result.FinishedAt := Now;

   if not Result.ProcessStarted then begin
      Exit;
   end;
   if Result.ErrorMessage <> '' then begin
      Exit;
   end;

   Result.Success := Result.ExitCode = 0;
   if Result.Success and
      (not FileExists(ARestoredDatabasePath) or
       (TFile.GetSize(ARestoredDatabasePath) = 0)) then begin
      Result.Success := False;
      Result.ErrorMessage :=
         'nbackup finaliz'#243' correctamente, pero no se gener'#243' la base de datos.';
   end
   else if not Result.Success then begin
      Result.ErrorMessage := 'nbackup finaliz'#243' con c'#243'digo ' +
         IntToStr(Result.ExitCode) + '.';
   end;
end;

function BuildNBackupDiagnostics(const AResult: TNBackupResult): string;
begin
   Result := '';
   if AResult.ErrorMessage <> '' then begin
      Result := AResult.ErrorMessage;
   end;
   if Trim(AResult.StandardError) <> '' then begin
      if Result <> '' then begin
         Result := Result + sLineBreak;
      end;
      Result := Result + Trim(AResult.StandardError);
   end;
   if Trim(AResult.StandardOutput) <> '' then begin
      if Result <> '' then begin
         Result := Result + sLineBreak;
      end;
      Result := Result + Trim(AResult.StandardOutput);
   end;
   if AResult.ProcessStarted then begin
      if Result <> '' then begin
         Result := Result + sLineBreak;
      end;
      Result := Result + 'C'#243'digo de salida: ' +
         IntToStr(AResult.ExitCode);
   end;
end;

function BuildNBackupRestoreDiagnostics(
   const AResult: TNBackupRestoreResult): string;
begin
   Result := '';
   if AResult.ErrorMessage <> '' then begin
      Result := AResult.ErrorMessage;
   end;
   if Trim(AResult.StandardError) <> '' then begin
      if Result <> '' then begin
         Result := Result + sLineBreak;
      end;
      Result := Result + Trim(AResult.StandardError);
   end;
   if Trim(AResult.StandardOutput) <> '' then begin
      if Result <> '' then begin
         Result := Result + sLineBreak;
      end;
      Result := Result + Trim(AResult.StandardOutput);
   end;
   if AResult.ProcessStarted then begin
      if Result <> '' then begin
         Result := Result + sLineBreak;
      end;
      Result := Result + 'C'#243'digo de salida: ' +
         IntToStr(AResult.ExitCode);
   end;
end;

function TryWriteSqlScript(const ADirectory, AScriptText: string;
   out AFileName: string): Boolean;
var
   Guid : TGUID;
begin
   Result := False;
   AFileName := '';
   if Trim(ADirectory) = '' then begin
      Exit;
   end;
   try
      CreateGUID(Guid);
      AFileName := TPath.Combine(ADirectory,
         'fbcheck_' + GUIDToString(Guid) + '.sql');
      TFile.WriteAllText(AFileName, AScriptText, TEncoding.ASCII);
      Result := True;
   except
      AFileName := '';
   end;
end;

function RunIsqlScriptCheck(const AIsqlPath, ADatabasePath, AScriptText: string;
   const ACredential: TFirebirdCredential): TFirebirdConnectionCheckResult;
var
   CommandLine      : string;
   CredentialError  : string;
   EnvironmentBlock : string;
   OutputText       : string;
   ProcessResult    : TProcessRunResult;
   ScriptFile       : string;
   TempDirectory    : string;
begin
   Result := Default(TFirebirdConnectionCheckResult);
   Result.ExitCode := -1;
   ScriptFile := '';

   if not FileExists(AIsqlPath) then begin
      Result.ErrorMessage :=
         'No se encontr'#243' isql.exe en la instalaci'#243'n local de Firebird.';
      Exit;
   end;
   if Trim(ADatabasePath) = '' then begin
      Result.ErrorMessage :=
         'No se ha indicado la base de datos para comprobar la conexi'#243'n.';
      Exit;
   end;
   if not ValidateFirebirdCredential(ACredential, CredentialError) then begin
      Result.ErrorMessage := CredentialError;
      Exit;
   end;

   TempDirectory := '';
   try
      TempDirectory := TPath.GetTempPath;
   except
      TempDirectory := '';
   end;
   if not TryWriteSqlScript(TempDirectory, AScriptText, ScriptFile) then begin
      if not TryWriteSqlScript(ExtractFilePath(ParamStr(0)), AScriptText,
         ScriptFile) then begin
         Result.ErrorMessage :=
            'No se pudo preparar la comprobaci'#243'n de conexi'#243'n.';
         Exit;
      end;
   end;

   try
      CommandLine := QuoteArgument(AIsqlPath) + ' -q -b';
      case ACredential.AuthType of
         fatServer:
            begin
               CommandLine := CommandLine + ' -i ' +
                  QuoteArgument(ScriptFile);
               EnvironmentBlock := BuildEnvironmentBlock(
                  ACredential.UserName, ACredential.Password);
            end;
         fatFile:
            begin
               CommandLine := CommandLine + ' -fet ' +
                  QuoteArgument(ACredential.PasswordFile) +
                  ' -i ' + QuoteArgument(ScriptFile);
               EnvironmentBlock := BuildEnvironmentBlock(
                  ACredential.UserName, '');
            end;
         fatWindows:
            begin
               CommandLine := CommandLine + ' -tr -i ' +
                  QuoteArgument(ScriptFile);
               EnvironmentBlock := BuildEnvironmentBlock('', '');
            end;
      end;
      CommandLine := CommandLine + ' ' +
         QuoteArgument(BuildDatabaseTarget(ADatabasePath));

      ProcessResult := RunHiddenProcess(AIsqlPath, CommandLine,
         EnvironmentBlock, ExtractFileDir(AIsqlPath), CIsqlProcessTimeoutMs);
      Result.ProcessStarted := ProcessResult.ProcessStarted;
      Result.ExitCode := ProcessResult.ExitCode;
      Result.ErrorMessage := ProcessResult.ErrorMessage;

      OutputText := ProcessResult.StandardError;
      if Trim(ProcessResult.StandardOutput) <> '' then begin
         if OutputText <> '' then begin
            OutputText := OutputText + sLineBreak;
         end;
         OutputText := OutputText + Trim(ProcessResult.StandardOutput);
      end;
      OutputText := RedactSecret(OutputText, ACredential.Password);
      OutputText := RemoveTemporaryScriptDiagnostics(OutputText);
      Result.Output := OutputText;

      if not Result.ProcessStarted then begin
         Exit;
      end;
      if Result.ErrorMessage <> '' then begin
         Exit;
      end;

      Result.Success := Result.ExitCode = 0;
      if Result.Success and
         (ContainsText(OutputText, 'Statement failed') or
          ContainsText(OutputText, 'SQLSTATE') or
          ContainsText(OutputText, 'SQLCODE')) then begin
         Result.Success := False;
      end;
      if not Result.Success then begin
         Result.ErrorMessage :=
            'No se pudo comprobar la conexi'#243'n con Firebird.';
      end;
   finally
      if (ScriptFile <> '') and FileExists(ScriptFile) then begin
         try
            TFile.Delete(ScriptFile);
         except
            { Ignore cleanup failures of the temporary SQL file. }
         end;
      end;
   end;
end;

function BuildConnectionCheckScript: string;
begin
   Result :=
      'SELECT 1 FROM RDB$DATABASE;' + sLineBreak +
      'QUIT;' + sLineBreak;
end;

function BuildRestoredDatabaseCheckScript: string;
begin
   Result :=
      'SET TERM ^ ;' + sLineBreak +
      'EXECUTE BLOCK AS' + sLineBreak +
      'DECLARE VARIABLE TABLE_NAME VARCHAR(63);' + sLineBreak +
      'DECLARE VARIABLE CHECK_VALUE INTEGER;' + sLineBreak +
      'BEGIN' + sLineBreak +
      '  FOR SELECT TRIM(RDB$RELATION_NAME) FROM RDB$RELATIONS' +
      sLineBreak +
      '      WHERE RDB$SYSTEM_FLAG = 0 AND RDB$RELATION_TYPE = 0' +
      sLineBreak +
      '      INTO :TABLE_NAME' + sLineBreak +
      '  DO' + sLineBreak +
      '  BEGIN' + sLineBreak +
      '    EXECUTE STATEMENT ''SELECT COALESCE((SELECT FIRST 1 1 FROM "'' || ' +
      sLineBreak +
      '      REPLACE(:TABLE_NAME, ''"'', ''""'') || ''"), 0) FROM RDB$DATABASE''' +
      sLineBreak +
      '      INTO :CHECK_VALUE;' + sLineBreak +
      '  END' + sLineBreak +
      'END^' + sLineBreak +
      'SET TERM ; ^' + sLineBreak +
      'SELECT 1 FROM RDB$DATABASE;' + sLineBreak +
      'QUIT;' + sLineBreak;
end;

function CheckFirebirdConnection(const AIsqlPath, ADatabasePath: string;
   const ACredential: TFirebirdCredential): TFirebirdConnectionCheckResult;
begin
   Result := RunIsqlScriptCheck(AIsqlPath, ADatabasePath,
      BuildConnectionCheckScript, ACredential);
end;

function CheckRestoredDatabase(const AIsqlPath, ADatabasePath: string;
   const ACredential: TFirebirdCredential): TFirebirdConnectionCheckResult;
begin
   Result := RunIsqlScriptCheck(AIsqlPath, ADatabasePath,
      BuildRestoredDatabaseCheckScript, ACredential);
   if (not Result.Success) and
      (Result.ErrorMessage = 'No se pudo comprobar la conexi'#243'n con Firebird.') then begin
      Result.ErrorMessage :=
         'No se pudo comprobar la base de datos restaurada con Firebird.';
   end;
end;

end.
