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

  TBackupDeletionResult = record
    RunsRetired    : Integer;
    FilesDeleted   : Integer;
    FilesMissing   : Integer;
    AffectedFiles  : TArray<string>;
    ErrorMessage   : string;
  end;

function PerformRetentionCleanup(AConfigurationDatabase: TConfigurationDatabase;
   ADatabaseId: Integer; const ADestinationPath: string;
   ARetentionChains: Integer; ADryRun: Boolean): TRetentionCleanupResult;
function BuildRetentionChangeWarning(const APreview: TRetentionCleanupResult;
   AOldRetention, ANewRetention: Integer; AMethod: TBackupMethod;
   const ADestination: string): string;
function PerformLogicalRetentionCleanup(
   AConfigurationDatabase: TConfigurationDatabase; ADatabaseId: Integer;
   const ADestinationPath: string; ARetentionCopies: Integer;
   ADryRun: Boolean): TRetentionCleanupResult;
function PerformBackupDeletion(AConfigurationDatabase: TConfigurationDatabase;
   ADatabaseId, ARunId: Integer; ADeleteIncrementals: Boolean): TBackupDeletionResult;
function PruneAllRetiredBackupHistory(
   AConfigurationDatabase: TConfigurationDatabase): Integer;
function PruneRetiredBackupHistory(AConfigurationDatabase: TConfigurationDatabase;
   ADatabaseId, ARetentionChains: Integer): Integer;
function PruneRetiredLogicalHistory(
   AConfigurationDatabase: TConfigurationDatabase;
   ADatabaseId, ARetentionCopies: Integer): Integer;
procedure LogRetentionCleanup(AConfigurationDatabase: TConfigurationDatabase;
   ADatabaseId: Integer; const ADatabaseName: string;
   const ACleanupResult: TRetentionCleanupResult;
   AMethod: TBackupMethod = bmNBackup);

implementation

uses
   System.IOUtils,
   System.SysUtils;

const
   CMaxListedRetentionFiles = 15;

function BuildRetentionChangeWarning(const APreview: TRetentionCleanupResult;
   AOldRetention, ANewRetention: Integer; AMethod: TBackupMethod;
   const ADestination: string): string;
var
   FileCount : Integer;
   Index     : Integer;
   Listed    : Integer;
begin
   if AMethod = bmGbak then begin
      Result := 'La retenci'#243'n l'#243'gica se reducir'#225' de ' +
         IntToStr(AOldRetention) + ' a ' + IntToStr(ANewRetention) +
         ' copias.' + sLineBreak + sLineBreak +
         'Copias l'#243'gicas que se eliminar'#225'n del destino ' + ADestination +
         ': ' + IntToStr(APreview.ChainsSelected) + '.';
   end
   else begin
      Result := 'La retenci'#243'n f'#237'sica se reducir'#225' de ' +
         IntToStr(AOldRetention) + ' a ' + IntToStr(ANewRetention) +
         ' cadenas.' + sLineBreak + sLineBreak +
         'Cadenas que se eliminar'#225'n del destino ' + ADestination +
         ': ' + IntToStr(APreview.ChainsSelected) + '.';
   end;

   FileCount := Length(APreview.AffectedFiles);
   if FileCount > 0 then begin
      Result := Result + sLineBreak + sLineBreak + 'Archivos afectados:';
      Listed := FileCount;
      if Listed > CMaxListedRetentionFiles then begin
         Listed := CMaxListedRetentionFiles;
      end;
      for Index := 0 to Listed - 1 do begin
         Result := Result + sLineBreak + '  ' + APreview.AffectedFiles[Index];
      end;
      if Listed < FileCount then begin
         Result := Result + sLineBreak + '  ... y ' +
            IntToStr(FileCount - Listed) + ' archivos m'#225's.';
      end;
   end
   else begin
      Result := Result + sLineBreak + sLineBreak +
         'No hay archivos existentes que eliminar.';
   end;

   if APreview.FilesMissing > 0 then begin
      Result := Result + sLineBreak + 'Adem'#225's, ' +
         IntToStr(APreview.FilesMissing) +
         ' archivo(s) de las copias ya no existen.';
   end;
   Result := Result + sLineBreak + sLineBreak +
      'Los archivos se eliminar'#225'n definitivamente del disco.' +
      sLineBreak + sLineBreak +
      #191'Es consciente de que se perder'#225'n estas copias?';
end;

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

function IsSafeBackupFile(const AFilePath, AExpectedDirectory: string;
   AMethod: TBackupMethod): Boolean;
var
   FileDirectory : string;
begin
   Result := False;
   if Trim(AFilePath) = '' then begin
      Exit;
   end;
   if AMethod = bmGbak then begin
      if not SameText(TPath.GetExtension(AFilePath), '.fbk') then begin
         Exit;
      end;
   end
   else if not SameText(TPath.GetExtension(AFilePath), '.nbk') then begin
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
      if (Runs[Index].BackupMethod = bmNBackup) and
         (Runs[Index].BackupLevel = 0) and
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
         if (Runs[RunIndex].BackupMethod = bmNBackup) and
            (Runs[RunIndex].BackupLevel = 1) and
            (Runs[RunIndex].ChainBaseRunId = Run.RunId) then begin
            AppendRun(ChainRuns, Runs[RunIndex]);
            AppendInteger(RunIds, Runs[RunIndex].RunId);
         end;
      end;
      AppendRun(ChainRuns, Run);
      AppendInteger(RunIds, Run.RunId);

      for RunIndex := Low(ChainRuns) to High(ChainRuns) do begin
         if not IsSafeBackupFile(ChainRuns[RunIndex].BackupFilePath,
            Destination, bmNBackup) then begin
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

function PerformLogicalRetentionCleanup(
   AConfigurationDatabase: TConfigurationDatabase; ADatabaseId: Integer;
   const ADestinationPath: string; ARetentionCopies: Integer;
   ADryRun: Boolean): TRetentionCleanupResult;
var
   CandidateCount : Integer;
   Destination    : string;
   Index          : Integer;
   LogicalRuns    : TBackupRunInfos;
   Run            : TBackupRunInfo;
   RunIds         : TArray<Integer>;
   Runs           : TBackupRunInfos;
begin
   Result := Default(TRetentionCleanupResult);
   Destination := NormalizeDirectory(ADestinationPath);
   if Destination = '' then begin
      Result.ErrorMessage :=
         'El directorio de destino de la retenci'#243'n no es v'#225'lido.';
      Exit;
   end;
   if ARetentionCopies < 1 then begin
      Result.ErrorMessage :=
         'El n'#250'mero de copias a conservar no es v'#225'lido.';
      Exit;
   end;

   Runs := AConfigurationDatabase.GetSuccessfulBackupRuns(ADatabaseId);
   SetLength(LogicalRuns, 0);
   for Index := Low(Runs) to High(Runs) do begin
      if (Runs[Index].BackupMethod = bmGbak) and
         SameText(NormalizeDirectory(Runs[Index].DestinationPath),
            Destination) then begin
         AppendRun(LogicalRuns, Runs[Index]);
      end;
   end;
   SortRunsByRunId(LogicalRuns);

   CandidateCount := Length(LogicalRuns) - ARetentionCopies;
   if CandidateCount <= 0 then begin
      Exit;
   end;
   Result.ChainsSelected := CandidateCount;

   for Index := 0 to CandidateCount - 1 do begin
      Run := LogicalRuns[Index];
      if not IsSafeBackupFile(Run.BackupFilePath, Destination, bmGbak) then begin
         Result.ErrorMessage :=
            'Ruta de copia no v'#225'lida: ' + Run.BackupFilePath;
         Break;
      end;

      SetLength(RunIds, 0);
      if ADryRun then begin
         if FileExists(Run.BackupFilePath) then begin
            AppendString(Result.AffectedFiles, Run.BackupFilePath);
         end
         else begin
            Inc(Result.FilesMissing);
         end;
         Continue;
      end;

      if FileExists(Run.BackupFilePath) then begin
         try
            TFile.Delete(Run.BackupFilePath);
            if FileExists(Run.BackupFilePath) then begin
               Result.ErrorMessage :=
                  'No se pudo eliminar "' + Run.BackupFilePath + '".';
               Break;
            end;
            Inc(Result.FilesDeleted);
            AppendString(Result.AffectedFiles, Run.BackupFilePath);
         except
            on E: Exception do begin
               Result.ErrorMessage :=
                  'No se pudo eliminar "' + Run.BackupFilePath + '": ' +
                  E.Message;
               Break;
            end;
         end;
      end
      else begin
         Inc(Result.FilesMissing);
      end;

      AppendInteger(RunIds, Run.RunId);
      try
         AConfigurationDatabase.RetireBackupRuns(RunIds);
      except
         on E: Exception do begin
            Result.ErrorMessage :=
               'No se pudo marcar la copia como retirada: ' + E.Message;
            Break;
         end;
      end;
      Inc(Result.ChainsRetired);
   end;
end;

function PerformBackupDeletion(AConfigurationDatabase: TConfigurationDatabase;
   ADatabaseId, ARunId: Integer; ADeleteIncrementals: Boolean): TBackupDeletionResult;
var
   Index         : Integer;
   Runs          : TBackupRunInfos;
   RunIds        : TArray<Integer>;
   SelectedFound : Boolean;
   SelectedRun   : TBackupRunInfo;
   Target        : TBackupRunInfos;
begin
   Result := Default(TBackupDeletionResult);
   SelectedFound := False;
   SelectedRun := Default(TBackupRunInfo);
   SetLength(Target, 0);

   Runs := AConfigurationDatabase.GetSuccessfulBackupRuns(ADatabaseId, True);
   for Index := Low(Runs) to High(Runs) do begin
      if Runs[Index].RunId = ARunId then begin
         SelectedRun := Runs[Index];
         SelectedFound := True;
         Break;
      end;
   end;
   if not SelectedFound then begin
      Result.ErrorMessage := 'No se encontr'#243' la copia seleccionada.';
      Exit;
   end;

   if (SelectedRun.BackupMethod = bmNBackup) and ADeleteIncrementals then begin
      for Index := Low(Runs) to High(Runs) do begin
         if (Runs[Index].BackupMethod = bmNBackup) and
            (Runs[Index].BackupLevel <> 0) and
            (Runs[Index].ChainBaseRunId = ARunId) then begin
            AppendRun(Target, Runs[Index]);
         end;
      end;
   end;
   AppendRun(Target, SelectedRun);

   for Index := Low(Target) to High(Target) do begin
      if not IsSafeBackupFile(Target[Index].BackupFilePath,
         NormalizeDirectory(Target[Index].DestinationPath),
         Target[Index].BackupMethod) then begin
         Result.ErrorMessage :=
            'Ruta de copia no v'#225'lida: ' + Target[Index].BackupFilePath;
         Exit;
      end;
   end;

   for Index := Low(Target) to High(Target) do begin
      if FileExists(Target[Index].BackupFilePath) then begin
         try
            TFile.Delete(Target[Index].BackupFilePath);
            if FileExists(Target[Index].BackupFilePath) then begin
               Result.ErrorMessage :=
                  'No se pudo eliminar "' +
                  Target[Index].BackupFilePath + '".';
               Exit;
            end;
            Inc(Result.FilesDeleted);
            AppendString(Result.AffectedFiles,
               Target[Index].BackupFilePath);
         except
            on E: Exception do begin
               Result.ErrorMessage :=
                  'No se pudo eliminar "' +
                  Target[Index].BackupFilePath + '": ' + E.Message;
               Exit;
            end;
         end;
      end
      else begin
         Inc(Result.FilesMissing);
      end;
   end;

   SetLength(RunIds, 0);
   for Index := Low(Target) to High(Target) do begin
      if Target[Index].RetiredAt <= 0 then begin
         AppendInteger(RunIds, Target[Index].RunId);
      end;
   end;
   if Length(RunIds) > 0 then begin
      try
         AConfigurationDatabase.RetireBackupRuns(RunIds);
      except
         on E: Exception do begin
            Result.ErrorMessage :=
               'No se pudieron marcar las copias como retiradas: ' + E.Message;
            Exit;
         end;
      end;
   end;
   Result.RunsRetired := Length(RunIds);
end;

function PruneRetiredBackupHistory(AConfigurationDatabase: TConfigurationDatabase;
   ADatabaseId, ARetentionChains: Integer): Integer;
var
   ChainRetired : Boolean;
   FullRun      : TBackupRunInfo;
   FullRuns     : TBackupRunInfos;
   Index        : Integer;
   KeepLimit    : Integer;
   RunIds       : TArray<Integer>;
   RunIndex     : Integer;
   Runs         : TBackupRunInfos;
begin
   Result := 0;
   if (AConfigurationDatabase = nil) or (ARetentionChains < 1) then begin
      Exit;
   end;

   { Keep twice the retention chains in history; only fully retired chains
     outside that window may be removed. }
   KeepLimit := ARetentionChains * 2;
   Runs := AConfigurationDatabase.GetSuccessfulBackupRuns(ADatabaseId, True);
   SetLength(FullRuns, 0);
   for Index := Low(Runs) to High(Runs) do begin
      if (Runs[Index].BackupMethod = bmNBackup) and
         (Runs[Index].BackupLevel = 0) then begin
         AppendRun(FullRuns, Runs[Index]);
      end;
   end;
   SortRunsByRunId(FullRuns);
   if Length(FullRuns) <= KeepLimit then begin
      Exit;
   end;

   for Index := 0 to Length(FullRuns) - KeepLimit - 1 do begin
      FullRun := FullRuns[Index];
      SetLength(RunIds, 0);
      ChainRetired := FullRun.RetiredAt > 0;
      for RunIndex := Low(Runs) to High(Runs) do begin
         if (Runs[RunIndex].BackupMethod = bmNBackup) and
            (Runs[RunIndex].BackupLevel <> 0) and
            (Runs[RunIndex].ChainBaseRunId = FullRun.RunId) then begin
            AppendInteger(RunIds, Runs[RunIndex].RunId);
            if Runs[RunIndex].RetiredAt <= 0 then begin
               ChainRetired := False;
            end;
         end;
      end;
      if not ChainRetired then begin
         Continue;
      end;
      AppendInteger(RunIds, FullRun.RunId);
      AConfigurationDatabase.DeleteRetiredBackupRuns(RunIds);
      Inc(Result);
   end;
end;

function PruneRetiredLogicalHistory(
   AConfigurationDatabase: TConfigurationDatabase;
   ADatabaseId, ARetentionCopies: Integer): Integer;
var
   Index      : Integer;
   KeepLimit  : Integer;
   LogicalRuns: TBackupRunInfos;
   Run        : TBackupRunInfo;
   RunIds     : TArray<Integer>;
   Runs       : TBackupRunInfos;
begin
   Result := 0;
   if (AConfigurationDatabase = nil) or (ARetentionCopies < 1) then begin
      Exit;
   end;

   KeepLimit := ARetentionCopies * 2;
   Runs := AConfigurationDatabase.GetSuccessfulBackupRuns(ADatabaseId, True);
   SetLength(LogicalRuns, 0);
   for Index := Low(Runs) to High(Runs) do begin
      if Runs[Index].BackupMethod = bmGbak then begin
         AppendRun(LogicalRuns, Runs[Index]);
      end;
   end;
   SortRunsByRunId(LogicalRuns);
   if Length(LogicalRuns) <= KeepLimit then begin
      Exit;
   end;

   for Index := 0 to Length(LogicalRuns) - KeepLimit - 1 do begin
      Run := LogicalRuns[Index];
      if Run.RetiredAt <= 0 then begin
         Continue;
      end;
      SetLength(RunIds, 0);
      AppendInteger(RunIds, Run.RunId);
      AConfigurationDatabase.DeleteRetiredBackupRuns(RunIds);
      Inc(Result);
   end;
end;

function PruneAllRetiredBackupHistory(
   AConfigurationDatabase: TConfigurationDatabase): Integer;
var
   DatabaseReference  : TDatabaseReference;
   DatabaseReferences : TDatabaseReferences;
   Schedule           : TBackupSchedule;
begin
   Result := 0;
   if AConfigurationDatabase = nil then begin
      Exit;
   end;

   DatabaseReferences := AConfigurationDatabase.GetDatabases;
   for DatabaseReference in DatabaseReferences do begin
      Schedule := AConfigurationDatabase.GetBackupSchedule(
         DatabaseReference.DatabaseId);
      Inc(Result, PruneRetiredBackupHistory(AConfigurationDatabase,
         DatabaseReference.DatabaseId, Schedule.RetentionChains));
      Inc(Result, PruneRetiredLogicalHistory(AConfigurationDatabase,
         DatabaseReference.DatabaseId, Schedule.LogicalRetention));
   end;
end;

procedure LogRetentionCleanup(AConfigurationDatabase: TConfigurationDatabase;
   ADatabaseId: Integer; const ADatabaseName: string;
   const ACleanupResult: TRetentionCleanupResult;
   AMethod: TBackupMethod);
var
   Detail    : string;
   Index     : Integer;
   MessageText: string;
   Severity  : string;
   UnitText  : string;
begin
   if ACleanupResult.ErrorMessage <> '' then begin
      Severity := CActivitySeverityError;
      if AMethod = bmGbak then begin
         MessageText :=
            'La limpieza de retenci'#243'n l'#243'gica ha fallado.';
      end
      else begin
         MessageText := 'La limpieza de retenci'#243'n ha fallado.';
      end;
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
      if AMethod = bmGbak then begin
         UnitText := 'copia(s) l'#243'gica(s)';
      end
      else begin
         UnitText := 'cadena(s)';
      end;
      MessageText := Format(
         'Limpieza de retenci'#243'n completada: %d %s retirada(s), ' +
         '%d archivo(s) eliminado(s).',
         [ACleanupResult.ChainsRetired, UnitText,
          ACleanupResult.FilesDeleted]);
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
