unit GbakExecutor;

interface

uses
  FirebirdCredentials,
  System.SysUtils;

type
  TGbakBackupRequest = record
    DatabaseId     : Integer;
    DatabaseName   : string;
    DatabasePath   : string;
    DestinationPath: string;
    AuthType       : TFirebirdAuthType;
    UserName       : string;
    Password       : string;
    PasswordFile   : string;
  end;

  TGbakBackupResult = record
    ProcessStarted : Boolean;
    Success        : Boolean;
    ExitCode       : Integer;
    StartedAt      : TDateTime;
    FinishedAt     : TDateTime;
    DestinationPath: string;
    BackupFilePath : string;
    SourceSize     : Int64;
    OutputSize     : Int64;
    StandardOutput : string;
    StandardError  : string;
    ErrorMessage   : string;
  end;

  TGbakRestoreRequest = record
    BackupFilePath       : string;
    RestoredDatabasePath : string;
    AuthType             : TFirebirdAuthType;
    UserName             : string;
    Password             : string;
    PasswordFile         : string;
  end;

  TGbakRestoreResult = record
    ProcessStarted       : Boolean;
    Success              : Boolean;
    ExitCode             : Integer;
    StartedAt            : TDateTime;
    FinishedAt           : TDateTime;
    RestoredDatabasePath : string;
    OutputSize           : Int64;
    StandardOutput       : string;
    StandardError        : string;
    ErrorMessage         : string;
  end;

function RunGbakBackup(const AExecutablePath: string;
   const ARequest: TGbakBackupRequest): TGbakBackupResult;
function RunGbakRestore(const AExecutablePath: string;
   const ARequest: TGbakRestoreRequest): TGbakRestoreResult;
function BuildGbakBackupDiagnostics(
   const AResult: TGbakBackupResult): string;
function BuildGbakRestoreDiagnostics(
   const AResult: TGbakRestoreResult): string;

implementation

uses
   ExternalTool,
   System.IOUtils,
   System.StrUtils;

function BuildGbakBackupFilePath(const ARequest: TGbakBackupRequest;
   const ADestinationPath: string; AStartedAt: TDateTime): string;
var
   BaseName  : string;
   Candidate : string;
   Counter   : Integer;
   FileName  : string;
   Timestamp : string;
begin
   BaseName := SafeFileNamePart(ARequest.DatabaseName);
   if Trim(ARequest.DatabaseName) = '' then begin
      BaseName := SafeFileNamePart(
         TPath.GetFileNameWithoutExtension(ARequest.DatabasePath));
   end;

   Counter := 1;
   Timestamp := FormatDateTime('yyyymmdd_hhnnss_zzz', AStartedAt);
   repeat
      if Counter = 1 then begin
         FileName := Format('%s_DB%d_%s_LOGICAL.fbk',
            [Timestamp, ARequest.DatabaseId, BaseName]);
      end
      else begin
         FileName := Format('%s_DB%d_%s_LOGICAL_%d.fbk',
            [Timestamp, ARequest.DatabaseId, BaseName, Counter]);
      end;
      Candidate := TPath.Combine(ADestinationPath, FileName);
      Inc(Counter);
   until not FileExists(Candidate);

   Result := Candidate;
end;

function BuildGbakEnvironmentBlock(AAuthType: TFirebirdAuthType;
   const AUserName, APassword: string): string;
begin
   case AAuthType of
      fatServer:
         Result := BuildToolEnvironmentBlock(AUserName, APassword);
      fatFile:
         Result := BuildToolEnvironmentBlock(AUserName, '');
      fatWindows:
         Result := BuildToolEnvironmentBlock('', '');
   end;
end;

function BuildGbakAuthOptions(AAuthType: TFirebirdAuthType;
   const APasswordFile: string): string;
begin
   case AAuthType of
      fatFile:
         Result := ' -FE ' + QuoteArgument(APasswordFile);
      fatWindows:
         Result := ' -TRUSTED';
      else
         Result := '';
   end;
end;

function RunGbakBackup(const AExecutablePath: string;
   const ARequest: TGbakBackupRequest): TGbakBackupResult;
var
   CommandLine       : string;
   DestinationPath   : string;
   EnvironmentBlock  : string;
   ProcessResult     : TExternalProcessResult;
   SourceSize        : Int64;
begin
   Result := Default(TGbakBackupResult);
   Result.ProcessStarted := False;
   Result.Success := False;
   Result.ExitCode := -1;
   Result.StartedAt := Now;
   Result.FinishedAt := Result.StartedAt;
   Result.DestinationPath := ARequest.DestinationPath;

   if not GetLocalFileSize(ARequest.DatabasePath, SourceSize) or
      (SourceSize <= 0) then begin
      Result.ErrorMessage :=
         'No se pudo determinar el tama'#241'o de la base de datos.';
      Exit;
   end;
   Result.SourceSize := SourceSize;

   if not NormalizeDirectoryPath(ARequest.DestinationPath,
      DestinationPath) then begin
      Result.ErrorMessage :=
         'El directorio de destino no existe o no es v'#225'lido.';
      Exit;
   end;
   Result.DestinationPath := DestinationPath;
   Result.BackupFilePath := BuildGbakBackupFilePath(ARequest,
      DestinationPath, Result.StartedAt);

   EnvironmentBlock := BuildGbakEnvironmentBlock(ARequest.AuthType,
      ARequest.UserName, ARequest.Password);
   CommandLine := QuoteArgument(AExecutablePath) + ' -b ' +
      QuoteArgument(BuildDatabaseTarget(ARequest.DatabasePath)) + ' ' +
      QuoteArgument(Result.BackupFilePath) +
      BuildGbakAuthOptions(ARequest.AuthType, ARequest.PasswordFile);

   ProcessResult := RunExternalProcess(AExecutablePath, CommandLine,
      EnvironmentBlock, ExtractFileDir(AExecutablePath),
      CBackupProcessTimeoutMs);
   Result.FinishedAt := Now;
   Result.ProcessStarted := ProcessResult.ProcessStarted;
   Result.ExitCode := ProcessResult.ExitCode;
   Result.StandardOutput := RedactSecret(ProcessResult.StandardOutput,
      ARequest.Password);
   Result.StandardError := RedactSecret(ProcessResult.StandardError,
      ARequest.Password);
   Result.ErrorMessage := ProcessResult.ErrorMessage;

   if not Result.ProcessStarted then begin
      Exit;
   end;
   if Result.ErrorMessage <> '' then begin
      Exit;
   end;
   if Result.ExitCode <> 0 then begin
      Result.ErrorMessage := 'gbak finaliz'#243' con c'#243'digo ' +
         IntToStr(Result.ExitCode) + '.';
      Exit;
   end;
   if not FileExists(Result.BackupFilePath) then begin
      Result.ErrorMessage :=
         'gbak termin'#243' correctamente pero no se cre'#243' el archivo de copia.';
      Exit;
   end;
   if not GetLocalFileSize(Result.BackupFilePath, Result.OutputSize) or
      (Result.OutputSize <= 0) then begin
      Result.ErrorMessage := 'La copia generada est'#225' vac'#237'a.';
      Exit;
   end;
   Result.Success := True;
end;

function RunGbakRestore(const AExecutablePath: string;
   const ARequest: TGbakRestoreRequest): TGbakRestoreResult;
var
   CommandLine      : string;
   EnvironmentBlock : string;
   ProcessResult    : TExternalProcessResult;
begin
   Result := Default(TGbakRestoreResult);
   Result.ProcessStarted := False;
   Result.Success := False;
   Result.ExitCode := -1;
   Result.StartedAt := Now;
   Result.FinishedAt := Result.StartedAt;
   Result.RestoredDatabasePath := ARequest.RestoredDatabasePath;

   EnvironmentBlock := BuildGbakEnvironmentBlock(ARequest.AuthType,
      ARequest.UserName, ARequest.Password);
   CommandLine := QuoteArgument(AExecutablePath) + ' -c ' +
      QuoteArgument(ARequest.BackupFilePath) + ' ' +
      QuoteArgument(BuildDatabaseTarget(ARequest.RestoredDatabasePath)) +
      BuildGbakAuthOptions(ARequest.AuthType, ARequest.PasswordFile);

   ProcessResult := RunExternalProcess(AExecutablePath, CommandLine,
      EnvironmentBlock, ExtractFileDir(AExecutablePath),
      CBackupProcessTimeoutMs);
   Result.FinishedAt := Now;
   Result.ProcessStarted := ProcessResult.ProcessStarted;
   Result.ExitCode := ProcessResult.ExitCode;
   Result.StandardOutput := RedactSecret(ProcessResult.StandardOutput,
      ARequest.Password);
   Result.StandardError := RedactSecret(ProcessResult.StandardError,
      ARequest.Password);
   Result.ErrorMessage := ProcessResult.ErrorMessage;

   if not Result.ProcessStarted then begin
      Exit;
   end;
   if Result.ErrorMessage <> '' then begin
      Exit;
   end;
   if Result.ExitCode <> 0 then begin
      Result.ErrorMessage := 'gbak finaliz'#243' con c'#243'digo ' +
         IntToStr(Result.ExitCode) + '.';
      Exit;
   end;
   if not FileExists(Result.RestoredDatabasePath) then begin
      Result.ErrorMessage :=
         'gbak termin'#243' correctamente pero no se cre'#243' la base restaurada.';
      Exit;
   end;
   if not GetLocalFileSize(Result.RestoredDatabasePath, Result.OutputSize) or
      (Result.OutputSize <= 0) then begin
      Result.ErrorMessage := 'La base restaurada est'#225' vac'#237'a.';
      Exit;
   end;
   Result.Success := True;
end;

function BuildGbakBackupDiagnostics(
   const AResult: TGbakBackupResult): string;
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

function BuildGbakRestoreDiagnostics(
   const AResult: TGbakRestoreResult): string;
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

end.
