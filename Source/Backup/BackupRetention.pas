unit BackupRetention;

interface

uses
   ConfigurationDatabase;

type
  TRetentionCleanupResult = record
    ChainsSelected : Integer;
    ChainsRetired  : Integer;
    FilesDeleted   : Integer;
    FilesMissing   : Integer;
    AffectedFiles  : TArray<string>;
    WarningText    : string;
    ErrorMessage   : string;
  end;

function PerformRetentionCleanup(AConfigurationDatabase: TConfigurationDatabase;
   ADatabaseId: Integer; const ADestinationPath: string;
   ARetentionChains: Integer; ADryRun: Boolean): TRetentionCleanupResult;
procedure LogRetentionCleanup(AConfigurationDatabase: TConfigurationDatabase;
   ADatabaseId: Integer; const ADatabaseName: string;
   const ACleanupResult: TRetentionCleanupResult);

implementation

uses
   System.IOUtils,
   System.SysUtils;

function NormalizeDirectory(const APath: string): string;
var
   FullPath : string;
begin
   Result := '';
   if Trim(APath) = '' then begin
      Exit;
   end;
   try
      FullPath := TPath.GetFullPath(APath);
   except
      Exit;
   end;
   if (Length(FullPath) > 3) and (FullPath[Length(FullPath)] = PathDelim) then begin
      Result := Copy(FullPath, 1, Length(FullPath) - 1);
   end
   else begin
      Result := FullPath;
   end;
end;

procedure AppendString(var AValues: TArray<string>; const AValue: string);
var
   Index : Integer;
begin
   Index := Length(AValues);
   SetLength(AValues, Index + 1);
   AValues[Index] := AValue;
end;

procedure AppendInteger(var AValues: TArray<Integer>; AValue: Integer);
var
   Index : Integer;
begin
   Index := Length(AValues);
   SetLength(AValues, Index + 1);
   AValues[Index] := AValue;
end;

procedure AppendRun(var ARuns: TBackupRunInfos;
   const ARun: TBackupRunInfo);
var
   Index : Integer;
begin
   Index := Length(ARuns);
   SetLength(ARuns, Index + 1);
   ARuns[Index] := ARun;
end;

procedure SortRunsByRunId(var ARuns: TBackupRunInfos);
var
   Index    : Integer;
   Position : Integer;
   Temporary: TBackupRunInfo;
begin
   for Index := 1 to High(ARuns) do begin
      Temporary := ARuns[Index];
      Position := Index - 1;
      while (Position >= 0) and (ARuns[Position].RunId > Temporary.RunId) do begin
         ARuns[Position + 1] := ARuns[Position];
         Dec(Position);
      end;
      ARuns[Position + 1] := Temporary;
   end;
end;

function IsSafeBackupFile(const AFilePath, AExpectedDirectory: string): Boolean;
var
   FileDirectory : string;
begin
   Result := False;
   if Trim(AFilePath) = '' then begin
      Exit;
   end;
   if not SameText(TPath.GetExtension(AFilePath), '.nbk') then begin
      Exit;
   end;
   FileDirectory := NormalizeDirectory(TPath.GetDirectoryName(AFilePath));
   Result := SameText(FileDirectory, AExpectedDirectory);
end;

function PerformRetentionCleanup(AConfigurationDatabase: TConfigurationDatabase;
   ADatabaseId: Integer; const ADestinationPath: string;
   ARetentionChains: Integer; ADryRun: Boolean): TRetentionCleanupResult;
var
   CandidateCount : Integer;
   ChainRuns      : TBackupRunInfos;
   Destination    : string;
   FullRunIndex   : Integer;
   FullRuns       : TBackupRunInfos;
   Index          : Integer;
   Run            : TBackupRunInfo;
   RunIds         : TArray<Integer>;
   Runs           : TBackupRunInfos;
   RunIndex       : Integer;
begin
   Result := Default(TRetentionCleanupResult);
   Destination := NormalizeDirectory(ADestinationPath);
   if Destination = '' then begin
      Result.ErrorMessage :=
         'El directorio de destino de la retenci'#243'n no es v'#225'lido.';
      Exit;
   end;
   if ARetentionChains < 1 then begin
      Result.ErrorMessage :=
         'El n'#250'mero de cadenas a conservar no es v'#225'lido.';
      Exit;
   end;

   Runs := AConfigurationDatabase.GetSuccessfulBackupRuns(ADatabaseId);
   SetLength(FullRuns, 0);
   for Index := Low(Runs) to High(Runs) do begin
      if (Runs[Index].BackupLevel = 0) and
         SameText(NormalizeDirectory(Runs[Index].DestinationPath), Destination) then begin
         FullRunIndex := Length(FullRuns);
         SetLength(FullRuns, FullRunIndex + 1);
         FullRuns[FullRunIndex] := Runs[Index];
      end;
   end;
   SortRunsByRunId(FullRuns);

   CandidateCount := Length(FullRuns) - ARetentionChains;
   if CandidateCount <= 0 then begin
      Exit;
   end;
   Result.ChainsSelected := CandidateCount;

   for Index := 0 to CandidateCount - 1 do begin
      Run := FullRuns[Index];
      SetLength(RunIds, 0);
      SetLength(ChainRuns, 0);

      { Build the chain with incrementals first. They must be removed
        before the full backup, so an interrupted cleanup never destroys
        the base while an incremental still depends on it. }
      for RunIndex := Low(Runs) to High(Runs) do begin
         if (Runs[RunIndex].BackupLevel = 1) and
            (Runs[RunIndex].ChainBaseRunId = Run.RunId) then begin
            AppendRun(ChainRuns, Runs[RunIndex]);
            AppendInteger(RunIds, Runs[RunIndex].RunId);
         end;
      end;
      AppendRun(ChainRuns, Run);
      AppendInteger(RunIds, Run.RunId);

      for RunIndex := Low(ChainRuns) to High(ChainRuns) do begin
         if not IsSafeBackupFile(ChainRuns[RunIndex].BackupFilePath,
            Destination) then begin
            Result.ErrorMessage :=
               'Ruta de copia no v'#225'lida: ' +
               ChainRuns[RunIndex].BackupFilePath;
            Break;
         end;
      end;
      if Result.ErrorMessage <> '' then begin
         Break;
      end;

      if ADryRun then begin
         for RunIndex := Low(ChainRuns) to High(ChainRuns) do begin
            if FileExists(ChainRuns[RunIndex].BackupFilePath) then begin
               AppendString(Result.AffectedFiles,
                  ChainRuns[RunIndex].BackupFilePath);
            end
            else begin
               Inc(Result.FilesMissing);
            end;
         end;
         Continue;
      end;

      for RunIndex := Low(ChainRuns) to High(ChainRuns) do begin
         if FileExists(ChainRuns[RunIndex].BackupFilePath) then begin
            try
               TFile.Delete(ChainRuns[RunIndex].BackupFilePath);
               if FileExists(ChainRuns[RunIndex].BackupFilePath) then begin
                  Result.ErrorMessage :=
                     'No se pudo eliminar "' +
                     ChainRuns[RunIndex].BackupFilePath + '".';
                  Break;
               end;
               Inc(Result.FilesDeleted);
               AppendString(Result.AffectedFiles,
                  ChainRuns[RunIndex].BackupFilePath);
            except
               on E: Exception do begin
                  Result.ErrorMessage :=
                     'No se pudo eliminar "' +
                     ChainRuns[RunIndex].BackupFilePath + '": ' + E.Message;
                  Break;
               end;
            end;
         end
         else begin
            Inc(Result.FilesMissing);
         end;
      end;
      if Result.ErrorMessage <> '' then begin
         Break;
      end;

      try
         AConfigurationDatabase.RetireBackupRuns(RunIds);
      except
         on E: Exception do begin
            Result.ErrorMessage :=
               'No se pudieron marcar las copias como retiradas: ' + E.Message;
            Break;
         end;
      end;
      Inc(Result.ChainsRetired);
      SetLength(RunIds, 0);
   end;
end;

procedure LogRetentionCleanup(AConfigurationDatabase: TConfigurationDatabase;
   ADatabaseId: Integer; const ADatabaseName: string;
   const ACleanupResult: TRetentionCleanupResult);
var
   Detail    : string;
   Index     : Integer;
   MessageText: string;
   Severity  : string;
begin
   if ACleanupResult.ErrorMessage <> '' then begin
      Severity := CActivitySeverityError;
      MessageText := 'La limpieza de retenci'#243'n ha fallado.';
      Detail := ACleanupResult.ErrorMessage;
   end
   else begin
      if (ACleanupResult.ChainsRetired = 0) and
         (ACleanupResult.FilesDeleted = 0) and
         (ACleanupResult.FilesMissing = 0) then begin
         Exit;
      end;
      if ACleanupResult.FilesMissing > 0 then begin
         Severity := CActivitySeverityWarning;
      end
      else begin
         Severity := CActivitySeveritySuccess;
      end;
      MessageText := Format(
         'Limpieza de retenci'#243'n completada: %d cadena(s) retirada(s), ' +
         '%d archivo(s) eliminado(s).',
         [ACleanupResult.ChainsRetired, ACleanupResult.FilesDeleted]);
      if ACleanupResult.FilesMissing > 0 then begin
         MessageText := MessageText + Format(
            ' Archivos ausentes: %d.', [ACleanupResult.FilesMissing]);
      end;
      Detail := '';
   end;

   if ACleanupResult.WarningText <> '' then begin
      Detail := ACleanupResult.WarningText;
   end;
   for Index := Low(ACleanupResult.AffectedFiles) to
      High(ACleanupResult.AffectedFiles) do begin
      if Detail <> '' then begin
         Detail := Detail + sLineBreak;
      end;
      Detail := Detail + ACleanupResult.AffectedFiles[Index];
   end;

   AConfigurationDatabase.AddActivityLog(ADatabaseId, ADatabaseName,
      Severity, 'retention', MessageText, Detail);
end;

end.
