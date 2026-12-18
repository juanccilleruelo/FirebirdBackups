unit NBackupExecutor;

interface

type
  TNBackupRequest = record
    DatabaseId     : Integer;
    DatabaseName   : string;
    DatabasePath   : string;
    DestinationPath: string;
    Level          : Integer;
    UserName       : string;
    Password       : string;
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

function RunNBackup(const AExecutablePath: string;
   const ARequest: TNBackupRequest): TNBackupResult;

implementation

uses
   System.Classes,
   System.IOUtils,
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

function MakeSafeFilePart(const AValue: string): string;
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
begin
   if ARequest.Level = 0 then begin
      LevelText := 'FULL';
   end
   else begin
      LevelText := 'INC';
   end;

   BaseName := MakeSafeFilePart(ARequest.DatabaseName);
   if Trim(ARequest.DatabaseName) = '' then begin
      BaseName := MakeSafeFilePart(
         TPath.GetFileNameWithoutExtension(ARequest.DatabasePath));
   end;

   Counter := 1;
   repeat
      if Counter = 1 then begin
         FileName := Format('DB%d_%s_%s_%s.nbk',
            [ARequest.DatabaseId, BaseName, LevelText,
             FormatDateTime('yyyymmdd_hhnnss_zzz', AStartedAt)]);
      end
      else begin
         FileName := Format('DB%d_%s_%s_%s_%d.nbk',
            [ARequest.DatabaseId, BaseName, LevelText,
             FormatDateTime('yyyymmdd_hhnnss_zzz', AStartedAt), Counter]);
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

function RunHiddenProcess(const AExecutablePath, ACommandLine,
   AEnvironmentBlock, AWorkingDirectory: string): TProcessRunResult;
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
         Result.ErrorMessage := 'No se pudo crear el canal de salida de nbackup: ' +
            SysErrorMessage(GetLastError);
         Exit;
      end;
      if not CreatePipe(StandardErrorRead, StandardErrorWrite,
         @SecurityAttributes, 0) then begin
         Result.ErrorMessage := 'No se pudo crear el canal de error de nbackup: ' +
            SysErrorMessage(GetLastError);
         Exit;
      end;
      if not SetHandleInformation(StandardOutputRead, HANDLE_FLAG_INHERIT, 0) then begin
         Result.ErrorMessage := 'No se pudo configurar el canal de salida de nbackup: ' +
            SysErrorMessage(GetLastError);
         Exit;
      end;
      if not SetHandleInformation(StandardErrorRead, HANDLE_FLAG_INHERIT, 0) then begin
         Result.ErrorMessage := 'No se pudo configurar el canal de error de nbackup: ' +
            SysErrorMessage(GetLastError);
         Exit;
      end;

      NullHandle := CreateFile('NUL', GENERIC_READ, FILE_SHARE_READ or FILE_SHARE_WRITE,
         @SecurityAttributes, OPEN_EXISTING, FILE_ATTRIBUTE_NORMAL, 0);
      if NullHandle = INVALID_HANDLE_VALUE then begin
         NullHandle := 0;
         Result.ErrorMessage := 'No se pudo preparar la entrada de nbackup: ' +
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
         Result.ErrorMessage := 'No se pudo iniciar nbackup: ' +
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

      repeat
         DrainPipe(StandardOutputRead, OutputStream);
         DrainPipe(StandardErrorRead, ErrorStream);
         WaitResult := WaitForSingleObject(ProcessInfo.hProcess, 50);
         if WaitResult = WAIT_FAILED then begin
            Result.ErrorMessage := 'No se pudo esperar a que terminara nbackup: ' +
               SysErrorMessage(GetLastError);
            Break;
         end;
      until WaitResult = WAIT_OBJECT_0;

      DrainPipe(StandardOutputRead, OutputStream);
      DrainPipe(StandardErrorRead, ErrorStream);

      if GetExitCodeProcess(ProcessInfo.hProcess, ExitCode) then begin
         Result.ExitCode := Integer(ExitCode);
      end
      else begin
         Result.ErrorMessage := 'No se pudo obtener el c'#243'digo de salida de nbackup: ' +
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

function RunNBackup(const AExecutablePath: string;
   const ARequest: TNBackupRequest): TNBackupResult;
var
   CommandLine       : string;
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
   if Trim(ARequest.UserName) = '' then begin
      Result.ErrorMessage := 'No se ha indicado el usuario de Firebird.';
      Exit;
   end;
   if ARequest.Password = '' then begin
      Result.ErrorMessage := 'No se ha indicado la contrase'#241'a de Firebird.';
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
   EnvironmentBlock := BuildEnvironmentBlock(ARequest.UserName, ARequest.Password);
   ToolsDirectory := ExtractFileDir(AExecutablePath);

   ProcessResult := RunHiddenProcess(AExecutablePath, CommandLine, EnvironmentBlock,
      ToolsDirectory);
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

end.
