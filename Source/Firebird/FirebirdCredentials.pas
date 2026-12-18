unit FirebirdCredentials;

interface

type
  TFirebirdCredential = record
    UserName : string;
    Password : string;
  end;

function SaveFirebirdCredential(ADatabaseId: Integer;
   const ACredential: TFirebirdCredential; out AErrorMessage: string): Boolean;
function LoadFirebirdCredential(ADatabaseId: Integer;
   out ACredential: TFirebirdCredential; out AErrorMessage: string): Boolean;
function DeleteFirebirdCredential(ADatabaseId: Integer): Boolean;

implementation

uses
   System.SysUtils,
   Winapi.Windows,
   Winapi.WinCred;

const
   CErrorNotFound = 1168;
   CCredentialPrefix = 'FirebirdBackups.Database.';

function CredentialTargetName(ADatabaseId: Integer): string;
begin
   Result := CCredentialPrefix + IntToStr(ADatabaseId);
end;

function SaveFirebirdCredential(ADatabaseId: Integer;
   const ACredential: TFirebirdCredential; out AErrorMessage: string): Boolean;
var
   Credential : CREDENTIALW;
   Password   : array of Byte;
   TargetName : string;
   UserName   : string;
   ErrorCode  : DWORD;
begin
   Result := False;
   AErrorMessage := '';

   if Trim(ACredential.UserName) = '' then begin
      AErrorMessage := 'El usuario no puede estar vac'#237'o.';
      Exit;
   end;
   if ACredential.Password = '' then begin
      AErrorMessage := 'La contrase'#241'a no puede estar vac'#237'a.';
      Exit;
   end;

   TargetName := CredentialTargetName(ADatabaseId);
   UserName := ACredential.UserName;
   SetLength(Password, Length(ACredential.Password) * SizeOf(Char));
   if Length(Password) > CRED_MAX_CREDENTIAL_BLOB_SIZE then begin
      AErrorMessage := 'La contrase'#241'a es demasiado larga.';
      Exit;
   end;
   if Length(Password) > 0 then begin
      Move(ACredential.Password[1], Password[0], Length(Password));
   end;

   FillChar(Credential, SizeOf(Credential), 0);
   Credential.&Type := CRED_TYPE_GENERIC;
   Credential.TargetName := PChar(TargetName);
   Credential.UserName := PChar(UserName);
   Credential.CredentialBlobSize := Length(Password);
   if Length(Password) > 0 then begin
      Credential.CredentialBlob := @Password[0];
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
   Credential : PCREDENTIALW;
   TargetName : string;
   ErrorCode  : DWORD;
begin
   Result := False;
   AErrorMessage := '';
   ACredential.UserName := '';
   ACredential.Password := '';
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
