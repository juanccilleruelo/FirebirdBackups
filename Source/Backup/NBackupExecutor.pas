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

implementation

uses
   ExternalTool,
   System.Classes,
   System.IOUtils,
   System.StrUtils,
   System.SysUtils,
   Winapi.Windows;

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


function RunNBackup(const AExecutablePath: string;
   const ARequest: TNBackupRequest): TNBackupResult;
var
   CommandLine       : string;
   Credential        : TFirebirdCredential;
   CredentialError   : string;
   DestinationPath   : string;
   EnvironmentBlock  : string;
   ProcessResult     : TExternalProcessResult;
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
         EnvironmentBlock := BuildToolEnvironmentBlock(ARequest.UserName,
            ARequest.Password);
      fatFile:
         EnvironmentBlock := BuildToolEnvironmentBlock(ARequest.UserName, '');
      fatWindows:
         EnvironmentBlock := BuildToolEnvironmentBlock('', '');
   end;
   ToolsDirectory := ExtractFileDir(AExecutablePath);

   ProcessResult := RunExternalProcess(AExecutablePath, CommandLine,
      EnvironmentBlock, ToolsDirectory, CBackupProcessTimeoutMs);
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
   ProcessResult    : TExternalProcessResult;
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
   EnvironmentBlock := BuildToolEnvironmentBlock('', '');
   ToolsDirectory := ExtractFileDir(AExecutablePath);

   ProcessResult := RunExternalProcess(AExecutablePath, CommandLine,
      EnvironmentBlock, ToolsDirectory, CBackupProcessTimeoutMs);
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
   ProcessResult    : TExternalProcessResult;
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
               EnvironmentBlock := BuildToolEnvironmentBlock(
                  ACredential.UserName, ACredential.Password);
            end;
         fatFile:
            begin
               CommandLine := CommandLine + ' -fet ' +
                  QuoteArgument(ACredential.PasswordFile) +
                  ' -i ' + QuoteArgument(ScriptFile);
               EnvironmentBlock := BuildToolEnvironmentBlock(
                  ACredential.UserName, '');
            end;
         fatWindows:
            begin
               CommandLine := CommandLine + ' -tr -i ' +
                  QuoteArgument(ScriptFile);
               EnvironmentBlock := BuildToolEnvironmentBlock('', '');
            end;
      end;
      CommandLine := CommandLine + ' ' +
         QuoteArgument(BuildDatabaseTarget(ADatabasePath));

      ProcessResult := RunExternalProcess(AIsqlPath, CommandLine,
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
