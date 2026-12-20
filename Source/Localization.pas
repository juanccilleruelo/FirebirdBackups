unit Localization;

interface

uses
  System.Classes,
  Vcl.Forms;

type
  TAppLanguage = (alSpanish, alEnglish);

function CurrentLanguage: TAppLanguage;
function InitializeLanguage: TAppLanguage;
function IsEnglishLanguage: Boolean;
function Localize(const AText: string): string;
procedure InstallFormLocalization;
procedure LocalizeForm(AForm: TCustomForm);
procedure SetAppLanguage(ALanguage: TAppLanguage);

implementation

uses
  LocalizationData,
  System.Generics.Collections,
  System.Generics.Defaults,
  System.SysUtils,
  System.TypInfo,
  Vcl.ComCtrls,
  Vcl.Dialogs,
  Vcl.Menus,
  Winapi.Windows;

type
  TTranslation = record
    Spanish: string;
    English: string;
  end;

  TLocalizationNotifier = class
  private
    procedure ActiveFormChanged(Sender: TObject);
  end;

const
  CLocalizedFormTag = $40000000;

var
  FAppLanguage          : TAppLanguage;
  FDataLoaded           : Boolean;
  FExact                : TDictionary<string, string>;
  FLocalizationNotifier : TLocalizationNotifier;
  FPhrases              : TList<TTranslation>;
  FLanguageLoaded       : Boolean;

function DetectSystemLanguage: TAppLanguage;
var
   LanguageId : LANGID;
begin
   LanguageId := GetUserDefaultUILanguage;
   if PRIMARYLANGID(LanguageId) = LANG_SPANISH then begin
      Result := alSpanish;
   end
   else begin
      Result := alEnglish;
   end;
end;

function CompareTranslations(const ALeft, ARight: TTranslation): Integer;
begin
   Result := Length(ARight.Spanish) - Length(ALeft.Spanish);
end;

procedure EnsureData;
var
   Index        : Integer;
   Translations : TStringList;
   Translation  : TTranslation;
begin
   if FDataLoaded then begin
      Exit;
   end;
   FExact := TDictionary<string, string>.Create;
   FPhrases := TList<TTranslation>.Create;
   Translations := TStringList.Create;
   try
      Translations.NameValueSeparator := #9;
      Translations.StrictDelimiter := True;
      RegisterTranslations(Translations);
      for Index := 0 to Translations.Count - 1 do begin
         Translation.Spanish := Translations.Names[Index];
         Translation.English := Translations.ValueFromIndex[Index];
         FExact.AddOrSetValue(Translation.Spanish, Translation.English);
         if (Translation.Spanish <> '-') and
            (Translation.Spanish <> ' a ') and
            (Translation.Spanish <> '  DO') then begin
            FPhrases.Add(Translation);
         end;
      end;
   finally
      Translations.Free;
   end;
   FPhrases.Sort(TComparer<TTranslation>.Construct(CompareTranslations));
   FDataLoaded := True;
end;

function CurrentLanguage: TAppLanguage;
begin
   if not FLanguageLoaded then begin
      FAppLanguage := DetectSystemLanguage;
      FLanguageLoaded := True;
   end;
   Result := FAppLanguage;
end;

function InitializeLanguage: TAppLanguage;
begin
   FAppLanguage := DetectSystemLanguage;
   FLanguageLoaded := True;
   EnsureData;
   Result := FAppLanguage;
end;

function IsEnglishLanguage: Boolean;
begin
   Result := CurrentLanguage = alEnglish;
end;

function FindPathStart(const ALine: string): Integer;
var
   Index : Integer;
begin
   for Index := 1 to Length(ALine) - 2 do begin
      if CharInSet(ALine[Index], ['A'..'Z', 'a'..'z']) and
         (ALine[Index + 1] = ':') and (ALine[Index + 2] = '\') then begin
         Exit(Index);
      end;
   end;
   for Index := 1 to Length(ALine) - 1 do begin
      if (ALine[Index] = '\') and (ALine[Index + 1] = '\') and
         ((Index = 1) or CharInSet(ALine[Index - 1],
            [' ', #9, '"', '''', '(', ':'])) then begin
         Exit(Index);
      end;
   end;
   Result := 0;
end;

function TranslatePhrases(const AText: string): string;
var
   PhraseIndex : Integer;
begin
   Result := AText;
   if Pos('se reducir'#225' de ', Result) > 0 then begin
      Result := StringReplace(Result, ' a ', ' to ', [rfReplaceAll]);
   end;
   for PhraseIndex := 0 to FPhrases.Count - 1 do begin
      if Pos(FPhrases[PhraseIndex].Spanish, Result) > 0 then begin
         Result := StringReplace(Result,
            FPhrases[PhraseIndex].Spanish, FPhrases[PhraseIndex].English,
            [rfReplaceAll]);
      end;
   end;
end;

function LocalizePhrases(const AText: string): string;
var
   LineEnd   : Integer;
   LineStart : Integer;
   LineText  : string;
   PathStart : Integer;
   Prefix    : string;
   Suffix    : string;
begin
   Result := '';
   LineStart := 1;
   while LineStart <= Length(AText) do begin
      LineEnd := LineStart;
      while (LineEnd <= Length(AText)) and
         (AText[LineEnd] <> #13) and (AText[LineEnd] <> #10) do begin
         Inc(LineEnd);
      end;
      LineText := Copy(AText, LineStart, LineEnd - LineStart);
      PathStart := FindPathStart(LineText);
      if PathStart > 0 then begin
         Prefix := Copy(LineText, 1, PathStart - 1);
         Suffix := Copy(LineText, PathStart, MaxInt);
         Result := Result + TranslatePhrases(Prefix) + Suffix;
      end
      else begin
         Result := Result + TranslatePhrases(LineText);
      end;
      if LineEnd <= Length(AText) then begin
         if AText[LineEnd] = #13 then begin
            Result := Result + #13;
            if (LineEnd < Length(AText)) and
               (AText[LineEnd + 1] = #10) then begin
               Result := Result + #10;
               Inc(LineEnd);
            end;
         end
         else begin
            Result := Result + #10;
         end;
      end;
      LineStart := LineEnd + 1;
   end;
end;

function Localize(const AText: string): string;
begin
   if AText = '' then begin
      Exit('');
   end;
   if CurrentLanguage = alSpanish then begin
      Exit(AText);
   end;
   EnsureData;
   if FExact.TryGetValue(AText, Result) then begin
      Exit;
   end;
   Result := LocalizePhrases(AText);
end;

procedure LocalizeStringProperty(AComponent: TComponent;
   const APropertyName: string);
var
   PropertyInfo : PPropInfo;
begin
   PropertyInfo := GetPropInfo(AComponent, APropertyName);
   if PropertyInfo = nil then begin
      Exit;
   end;
   if PropertyInfo^.PropType^.Kind in
      [tkString, tkLString, tkWString, tkUString] then begin
      SetStrProp(AComponent, PropertyInfo,
         Localize(GetStrProp(AComponent, PropertyInfo)));
   end;
end;

procedure LocalizeMenuItems(AItems: TMenuItem);
var
   Index : Integer;
begin
   if AItems = nil then begin
      Exit;
   end;
   for Index := 0 to AItems.Count - 1 do begin
      LocalizeStringProperty(AItems[Index], 'Caption');
      LocalizeStringProperty(AItems[Index], 'Hint');
      LocalizeMenuItems(AItems[Index]);
   end;
end;

procedure LocalizeComponent(AComponent: TComponent);
var
   Index : Integer;
   ListView : TListView;
   StatusBar : TStatusBar;
begin
   if AComponent = nil then begin
      Exit;
   end;
   LocalizeStringProperty(AComponent, 'Caption');
   LocalizeStringProperty(AComponent, 'Title');
   LocalizeStringProperty(AComponent, 'Hint');
   LocalizeStringProperty(AComponent, 'SimpleText');
   if AComponent is TCustomFileDialog then begin
      for Index := 0 to TCustomFileDialog(AComponent).FileTypes.Count - 1 do begin
         TCustomFileDialog(AComponent).FileTypes[Index].DisplayName :=
            Localize(TCustomFileDialog(AComponent).FileTypes[Index].DisplayName);
      end;
   end
   else if AComponent is TListView then begin
      ListView := TListView(AComponent);
      for Index := 0 to ListView.Columns.Count - 1 do begin
         ListView.Columns[Index].Caption :=
            Localize(ListView.Columns[Index].Caption);
      end;
   end
   else if AComponent is TStatusBar then begin
      StatusBar := TStatusBar(AComponent);
      for Index := 0 to StatusBar.Panels.Count - 1 do begin
         StatusBar.Panels[Index].Text :=
            Localize(StatusBar.Panels[Index].Text);
      end;
   end;
end;

procedure LocalizeForm(AForm: TCustomForm);
var
   Index : Integer;
begin
   if AForm = nil then begin
      Exit;
   end;
   if (AForm.Tag and CLocalizedFormTag) <> 0 then begin
      Exit;
   end;
   LocalizeComponent(AForm);
   for Index := 0 to AForm.ComponentCount - 1 do begin
      if AForm.Components[Index] is TMenuItem then begin
         Continue;
      end;
      if AForm.Components[Index] is TMainMenu then begin
         LocalizeMenuItems(TMainMenu(AForm.Components[Index]).Items);
      end
      else if AForm.Components[Index] is TPopupMenu then begin
         LocalizeMenuItems(TPopupMenu(AForm.Components[Index]).Items);
      end
      else begin
         LocalizeComponent(AForm.Components[Index]);
      end;
   end;
   AForm.Tag := AForm.Tag or CLocalizedFormTag;
end;

procedure TLocalizationNotifier.ActiveFormChanged(Sender: TObject);
begin
   if Screen.ActiveForm <> nil then begin
      LocalizeForm(Screen.ActiveForm);
   end;
end;

procedure InstallFormLocalization;
begin
   if FLocalizationNotifier = nil then begin
      FLocalizationNotifier := TLocalizationNotifier.Create;
   end;
   Screen.OnActiveFormChange := FLocalizationNotifier.ActiveFormChanged;
end;

procedure SetAppLanguage(ALanguage: TAppLanguage);
begin
   FAppLanguage := ALanguage;
   FLanguageLoaded := True;
   EnsureData;
end;

initialization
   FDataLoaded := False;
   FLanguageLoaded := False;

finalization
   if FLocalizationNotifier <> nil then begin
      Screen.OnActiveFormChange := nil;
      FLocalizationNotifier.Free;
   end;
   FPhrases.Free;
   FExact.Free;

end.
