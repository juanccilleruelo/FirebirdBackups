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
  System.Character,
  System.Generics.Collections,
  System.Generics.Defaults,
  System.SysUtils,
  System.TypInfo,
  Vcl.ComCtrls,
  Vcl.Dialogs,
  Vcl.Menus,
  Vcl.ToolWin,
  Winapi.Windows;

type
  TTranslation = record
    Source: string;
    Target: string;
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
  FLegacyExact          : TDictionary<string, string>;
  FLegacyPhrases        : TList<TTranslation>;
  FLanguageLoaded       : Boolean;
  FLocalizationNotifier : TLocalizationNotifier;
  FSpanishExact         : TDictionary<string, string>;
  FSpanishPhrases       : TList<TTranslation>;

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
   Result := Length(ARight.Source) - Length(ALeft.Source);
end;

function ShouldUseLegacyPhrase(const ASpanish: string): Boolean;
begin
   Result := (ASpanish <> '-') and (ASpanish <> ' a ') and
      (ASpanish <> '  DO');
end;

function ShouldUseSpanishPhrase(const AEnglish: string): Boolean;
begin
   Result := (AEnglish <> '-') and (AEnglish <> ' to ') and
      (AEnglish <> '  DO') and (AEnglish <> '.') and (AEnglish <> 'OK');
end;

procedure EnsureData;
var
   English      : string;
   Index        : Integer;
   Spanish      : string;
   Translation  : TTranslation;
   Translations : TStringList;
begin
   if FDataLoaded then begin
      Exit;
   end;
   FLegacyExact := TDictionary<string, string>.Create;
   FLegacyPhrases := TList<TTranslation>.Create;
   FSpanishExact := TDictionary<string, string>.Create;
   FSpanishPhrases := TList<TTranslation>.Create;
   Translations := TStringList.Create;
   try
      Translations.NameValueSeparator := #9;
      Translations.StrictDelimiter := True;
      RegisterTranslations(Translations);
      for Index := 0 to Translations.Count - 1 do begin
         English := Translations.Names[Index];
         Spanish := Translations.ValueFromIndex[Index];
         FSpanishExact.AddOrSetValue(English, Spanish);
         if ShouldUseSpanishPhrase(English) then begin
            Translation.Source := English;
            Translation.Target := Spanish;
            FSpanishPhrases.Add(Translation);
         end;
         FLegacyExact.AddOrSetValue(Spanish, English);
         if ShouldUseLegacyPhrase(Spanish) then begin
            Translation.Source := Spanish;
            Translation.Target := English;
            FLegacyPhrases.Add(Translation);
         end;
      end;
   finally
      Translations.Free;
   end;
   FSpanishPhrases.Sort(TComparer<TTranslation>.Construct(CompareTranslations));
   FLegacyPhrases.Sort(TComparer<TTranslation>.Construct(CompareTranslations));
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

function IsWordChar(const AChar: Char): Boolean;
begin
   Result := AChar.IsLetterOrDigit or (AChar = '_');
end;

function ReplacePhrase(const AText, AOld, ANew: string): string;
var
   Index     : Integer;
   MatchPos  : Integer;
   NeedLeft  : Boolean;
   NeedRight : Boolean;
   SearchPos : Integer;
begin
   if AOld = '' then begin
      Exit(AText);
   end;
   NeedLeft := IsWordChar(AOld[1]);
   NeedRight := IsWordChar(AOld[Length(AOld)]);
   if (not NeedLeft) and (not NeedRight) then begin
      Exit(StringReplace(AText, AOld, ANew, [rfReplaceAll]));
   end;
   Result := '';
   SearchPos := 1;
   while SearchPos <= Length(AText) do begin
      Index := Pos(AOld, Copy(AText, SearchPos, MaxInt));
      if Index = 0 then begin
         Result := Result + Copy(AText, SearchPos, MaxInt);
         Break;
      end;
      MatchPos := SearchPos + Index - 1;
      Result := Result + Copy(AText, SearchPos, MatchPos - SearchPos);
      if NeedLeft and (MatchPos > 1) and
         IsWordChar(AText[MatchPos - 1]) then begin
         Result := Result + AText[MatchPos];
         SearchPos := MatchPos + 1;
         Continue;
      end;
      if NeedRight and (MatchPos + Length(AOld) <= Length(AText)) and
         IsWordChar(AText[MatchPos + Length(AOld)]) then begin
         Result := Result + AText[MatchPos];
         SearchPos := MatchPos + 1;
         Continue;
      end;
      Result := Result + ANew;
      SearchPos := MatchPos + Length(AOld);
   end;
end;

function TranslatePhrases(const AText: string;
   APhrases: TList<TTranslation>; ALegacy: Boolean): string;
var
   PhraseIndex : Integer;
begin
   Result := AText;
   if ALegacy then begin
      if Pos('se reducir'#225' de ', Result) > 0 then begin
         Result := StringReplace(Result, ' a ', ' to ', [rfReplaceAll]);
      end;
   end
   else begin
      if Pos('will be reduced from ', Result) > 0 then begin
         Result := StringReplace(Result, ' to ', ' a ', [rfReplaceAll]);
      end;
   end;
   for PhraseIndex := 0 to APhrases.Count - 1 do begin
      if Pos(APhrases[PhraseIndex].Source, Result) > 0 then begin
         Result := ReplacePhrase(Result, APhrases[PhraseIndex].Source,
            APhrases[PhraseIndex].Target);
      end;
   end;
end;

function LocalizePhrases(const AText: string;
   APhrases: TList<TTranslation>; ALegacy: Boolean): string;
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
         Result := Result + TranslatePhrases(Prefix, APhrases, ALegacy) + Suffix;
      end
      else begin
         Result := Result + TranslatePhrases(LineText, APhrases, ALegacy);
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
   EnsureData;
   // Current UI strings are English. English mode also translates legacy
   // Spanish activity-log entries; Spanish mode applies the reverse map.
   if CurrentLanguage = alSpanish then begin
      if FSpanishExact.TryGetValue(AText, Result) then begin
         Exit;
      end;
      Result := LocalizePhrases(AText, FSpanishPhrases, False);
   end
   else begin
      if FLegacyExact.TryGetValue(AText, Result) then begin
         Exit;
      end;
      Result := LocalizePhrases(AText, FLegacyPhrases, True);
   end;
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
   if not (AComponent is TToolBar) then begin
      LocalizeStringProperty(AComponent, 'Caption');
   end;
   LocalizeStringProperty(AComponent, 'Title');
   LocalizeStringProperty(AComponent, 'Hint');
   LocalizeStringProperty(AComponent, 'Filter');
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
   FSpanishPhrases.Free;
   FSpanishExact.Free;
   FLegacyPhrases.Free;
   FLegacyExact.Free;

end.
