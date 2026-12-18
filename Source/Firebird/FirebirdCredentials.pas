unit FirebirdCredentials;

interface

type
  TFirebirdAuthType = (fatServer, fatFile, fatWindows);

  TFirebirdCredential = record
    AuthType     : TFirebirdAuthType;
    UserName     : string;
    Password     : string;
    PasswordFile : string;
  end;

function DeleteFirebirdCredential(ADatabaseId: Integer): Boolean;
function FirebirdAuthTypeFromString(const AValue: string;
   out AAuthType: TFirebirdAuthType): Boolean;
function FirebirdAuthTypeToString(AAuthType: TFirebirdAuthType): string;
function LoadFirebirdCredential(ADatabaseId: Integer;
   out ACredential: TFirebirdCredential; out AErrorMessage: string): Boolean;
function SaveFirebirdCredential(ADatabaseId: Integer;
   const ACredential: TFirebirdCredential; out AErrorMessage: string): Boolean;
function ValidateFirebirdCredential(const ACredential: TFirebirdCredential;
   out AErrorMessage: string): Boolean;

implementation

uses
   System.IOUtils,
   System.JSON,
   System.SysUtils,
   Winapi.Windows,
   Winapi.WinCred;

const
   CErrorNotFound = 1168;
   CCredentialPrefix = 'FirebirdBackups.Database.';
   CCredentialBlobPrefix = 'FBACKUP1:';

function CredentialTargetName(ADatabaseId: Integer): string;
begin
   Result := CCredentialPrefix + IntToStr(ADatabaseId);
end;

function CurrentWindowsUserName: string;
var
   DomainName : string;
   UserName   : string;
begin
   DomainName := GetEnvironmentVariable('USERDOMAIN');
   UserName := GetEnvironmentVariable('USERNAME');
   if (DomainName <> '') and (UserName <> '') then begin
      Result := DomainName + '\' + UserName;
   end
   else if UserName <> '' then begin
      Result := UserName;
   end
   else begin
      Result := 'Windows';
   end;
end;

function ValidateFirebirdCredential(const ACredential: TFirebirdCredential;
   out AErrorMessage: string): Boolean;
begin
   Result := False;
   AErrorMessage := '';
   case ACredential.AuthType of
      fatServer:
         begin
            if Trim(ACredential.UserName) = '' then begin
               AErrorMessage := 'El usuario no puede estar vac'#237'o.';
               Exit;
            end;
            if ACredential.Password = '' then begin
               AErrorMessage := 'La contrase'#241'a no puede estar vac'#237'a.';
               Exit;
            end;
         end;
      fatFile:
         begin
            if Trim(ACredential.UserName) = '' then begin
               AErrorMessage := 'El usuario no puede estar vac'#237'o.';
               Exit;
            end;
            if Trim(ACredential.PasswordFile) = '' then begin
               AErrorMessage :=
                  'El archivo de contrase'#241'a no puede estar vac'#237'o.';
               Exit;
            end;
            if not FileExists(ACredential.PasswordFile) then begin
               AErrorMessage :=
                  'El archivo de contrase'#241'a no existe.';
               Exit;
            end;
            if TFile.GetSize(ACredential.PasswordFile) = 0 then begin
               AErrorMessage :=
                  'El archivo de contrase'#241'a est'#225' vac'#237'o.';
               Exit;
            end;
         end;
      fatWindows:
         ;
   end;
   Result := True;
end;

function FirebirdAuthTypeToString(AAuthType: TFirebirdAuthType): string;
begin
   case AAuthType of
      fatServer: Result := 'server';
      fatFile: Result := 'file';
      fatWindows: Result := 'windows';
   else
      Result := 'server';
   end;
end;

function FirebirdAuthTypeFromString(const AValue: string;
   out AAuthType: TFirebirdAuthType): Boolean;
begin
   Result := True;
   if SameText(AValue, 'server') then begin
      AAuthType := fatServer;
   end
   else if SameText(AValue, 'file') then begin
      AAuthType := fatFile;
   end
   else if SameText(AValue, 'windows') then begin
      AAuthType := fatWindows;
   end
   else begin
      AAuthType := fatServer;
      Result := False;
   end;
end;

function JsonStringValue(AObject: TJSONObject; const AName: string;
   out AValue: string): Boolean;
var
   Value : TJSONValue;
begin
   Result := False;
   AValue := '';
   Value := AObject.GetValue(AName);
   if (Value <> nil) and (Value is TJSONString) then begin
      AValue := TJSONString(Value).Value;
      Result := True;
   end;
end;

function BuildCredentialJson(const ACredential: TFirebirdCredential;
   const AStoredUserName: string): string;
var
   Json : TJSONObject;
begin
   Json := TJSONObject.Create;
   try
      Json.AddPair('auth_type', FirebirdAuthTypeToString(ACredential.AuthType));
      Json.AddPair('user_name', AStoredUserName);
      if ACredential.AuthType = fatServer then begin
         Json.AddPair('password', ACredential.Password);
      end
      else begin
         Json.AddPair('password', '');
      end;
      if ACredential.AuthType = fatFile then begin
         Json.AddPair('password_file', ACredential.PasswordFile);
      end
      else begin
         Json.AddPair('password_file', '');
      end;
      Result := CCredentialBlobPrefix + Json.ToJSON;
   finally
      Json.Free;
   end;
end;

function ParseCredentialJson(const AJsonText: string;
   out ACredential: TFirebirdCredential; out AErrorMessage: string): Boolean;
var
   AuthTypeText : string;
   Root         : TJSONValue;
begin
   Result := False;
   AErrorMessage := '';
   ACredential.AuthType := fatServer;
   ACredential.UserName := '';
   ACredential.Password := '';
   ACredential.PasswordFile := '';
   Root := nil;
   try
      try
         Root := TJSONObject.ParseJSONValue(AJsonText);
      except
         on E: Exception do begin
            AErrorMessage :=
               'El formato de las credenciales guardadas no es v'#225'lido: ' +
               E.Message;
            Exit;
         end;
      end;
      if (Root = nil) or not (Root is TJSONObject) then begin
         AErrorMessage :=
            'El formato de las credenciales guardadas no es v'#225'lido.';
         Exit;
      end;
      if not JsonStringValue(TJSONObject(Root), 'auth_type',
         AuthTypeText) then begin
         AErrorMessage :=
            'El tipo de autenticaci'#243'n guardado no es v'#225'lido.';
         Exit;
      end;
      if not FirebirdAuthTypeFromString(AuthTypeText,
         ACredential.AuthType) then begin
         AErrorMessage :=
            'El tipo de autenticaci'#243'n guardado no es v'#225'lido.';
         Exit;
      end;
      JsonStringValue(TJSONObject(Root), 'user_name',
         ACredential.UserName);
      JsonStringValue(TJSONObject(Root), 'password',
         ACredential.Password);
      JsonStringValue(TJSONObject(Root), 'password_file',
         ACredential.PasswordFile);
      Result := True;
   finally
      if Root <> nil then begin
         Root.Free;
      end;
   end;
end;

function SaveFirebirdCredential(ADatabaseId: Integer;
   const ACredential: TFirebirdCredential; out AErrorMessage: string): Boolean;
var
   BlobBytes  : TBytes;
   BlobText   : string;
   Credential : CREDENTIALW;
   ErrorCode  : DWORD;
   StoredName : string;
   TargetName : string;
begin
   Result := False;
   AErrorMessage := '';
   if not ValidateFirebirdCredential(ACredential, AErrorMessage) then begin
      Exit;
   end;
   StoredName := Trim(ACredential.UserName);
   if (ACredential.AuthType = fatWindows) and (StoredName = '') then begin
      StoredName := CurrentWindowsUserName;
   end;

   BlobText := BuildCredentialJson(ACredential, StoredName);
   BlobBytes := TEncoding.UTF8.GetBytes(BlobText);
   if Length(BlobBytes) > CRED_MAX_CREDENTIAL_BLOB_SIZE then begin
      AErrorMessage := 'Las credenciales son demasiado largas.';
      Exit;
   end;

   TargetName := CredentialTargetName(ADatabaseId);
   FillChar(Credential, SizeOf(Credential), 0);
   Credential.&Type := CRED_TYPE_GENERIC;
   Credential.TargetName := PChar(TargetName);
   Credential.UserName := PChar(StoredName);
   Credential.CredentialBlobSize := Length(BlobBytes);
   if Length(BlobBytes) > 0 then begin
      Credential.CredentialBlob := @BlobBytes[0];
   end;
   Credential.Persist := CRED_PERSIST_LOCAL_MACHINE;

   if not CredWriteW(@Credential, 0) then begin
      ErrorCode := GetLastError;
      AErrorMessage := 'No se pudieron guardar las credenciales: ' +
         SysErrorMessage(ErrorCode);
      Exit;
   end;
   Result := True;
end;

function LoadFirebirdCredential(ADatabaseId: Integer;
   out ACredential: TFirebirdCredential; out AErrorMessage: string): Boolean;
var
   BlobBytes  : TBytes;
   BlobText   : string;
   Credential : PCREDENTIALW;
   ErrorCode  : DWORD;
   TargetName : string;
begin
   Result := False;
   AErrorMessage := '';
   ACredential.AuthType := fatServer;
   ACredential.UserName := '';
   ACredential.Password := '';
   ACredential.PasswordFile := '';
   Credential := nil;
   TargetName := CredentialTargetName(ADatabaseId);

   if not CredReadW(PChar(TargetName), CRED_TYPE_GENERIC, 0, Credential) then begin
      ErrorCode := GetLastError;
      if ErrorCode <> CErrorNotFound then begin
         AErrorMessage := 'No se pudieron leer las credenciales: ' +
            SysErrorMessage(ErrorCode);
      end;
      Exit;
   end;

   try
      if Credential = nil then begin
         Exit;
      end;

      if Credential^.CredentialBlobSize > 0 then begin
         SetLength(BlobBytes, Credential^.CredentialBlobSize);
         Move(Credential^.CredentialBlob^, BlobBytes[0],
            Credential^.CredentialBlobSize);
         BlobText := TEncoding.UTF8.GetString(BlobBytes);
      end
      else begin
         BlobText := '';
      end;

      if Copy(BlobText, 1, Length(CCredentialBlobPrefix)) =
         CCredentialBlobPrefix then begin
         if not ParseCredentialJson(
            Copy(BlobText, Length(CCredentialBlobPrefix) + 1, MaxInt),
            ACredential, AErrorMessage) then begin
            Exit;
         end;
         if ACredential.UserName = '' then begin
            ACredential.UserName := Credential^.UserName;
         end;
         Result := True;
         Exit;
      end;

      { Backwards compatibility with the first storage format, which kept
        only the password in a UTF-16 credential blob. }
      ACredential.AuthType := fatServer;
      ACredential.UserName := Credential^.UserName;
      if Credential^.CredentialBlobSize > 0 then begin
         SetLength(ACredential.Password,
            Credential^.CredentialBlobSize div SizeOf(Char));
         if Length(ACredential.Password) > 0 then begin
            Move(Credential^.CredentialBlob^, ACredential.Password[1],
               Length(ACredential.Password) * SizeOf(Char));
         end;
      end;
      Result := True;
   finally
      if Credential <> nil then begin
         CredFree(Credential);
      end;
   end;
end;

function DeleteFirebirdCredential(ADatabaseId: Integer): Boolean;
var
   TargetName : string;
   ErrorCode  : DWORD;
begin
   TargetName := CredentialTargetName(ADatabaseId);
   if CredDeleteW(PChar(TargetName), CRED_TYPE_GENERIC, 0) then begin
      Result := True;
      Exit;
   end;
   ErrorCode := GetLastError;
   Result := ErrorCode = CErrorNotFound;
end;

end.
