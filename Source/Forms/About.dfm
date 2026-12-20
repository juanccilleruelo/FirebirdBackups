object AboutForm: TAboutForm
  BorderIcons = [biSystemMenu]
  BorderStyle = bsDialog
  Caption = 'Acerca de FirebirdBackups'
  ClientHeight = 348
  ClientWidth = 620
  Color = clBtnFace
  Font.Charset = DEFAULT_CHARSET
  Font.Color = clWindowText
  Font.Height = -12
  Font.Name = 'Segoe UI'
  Font.Style = []
  Position = poOwnerFormCenter
  TextHeight = 15
  object ApplicationNameLabel: TLabel
    Left = 24
    Top = 20
    Width = 141
    Height = 24
    Caption = 'FirebirdBackups'
    Font.Charset = DEFAULT_CHARSET
    Font.Color = clWindowText
    Font.Height = -19
    Font.Name = 'Segoe UI'
    Font.Style = [fsBold]
    ParentFont = False
  end
  object DescriptionLabel: TLabel
    Left = 24
    Top = 58
    Width = 143
    Height = 15
    Caption = 'Gestor de copias de seguridad de Firebird'
  end
  object VersionLabel: TLabel
    Left = 24
    Top = 82
    Width = 75
    Height = 15
    Caption = 'Versi'#243'n 0.1.0'
  end
  object CopyrightLabel: TLabel
    Left = 24
    Top = 106
    Width = 199
    Height = 15
    Caption = #169' 2027 Juan C.Cilleruelo Gonzalo'
  end
  object ApplicationLicenseLabel: TLabel
    Left = 24
    Top = 130
    Width = 115
    Height = 15
    Caption = 'Licencia Apache 2.0'
    Font.Charset = DEFAULT_CHARSET
    Font.Color = clHotLight
    Font.Height = -12
    Font.Name = 'Segoe UI'
    Font.Style = [fsUnderline]
    ParentFont = False
    Cursor = crHandPoint
    OnClick = ApplicationLicenseLabelClick
  end
  object RepositoryUrlLabel: TLabel
    Left = 24
    Top = 154
    Width = 267
    Height = 15
    Caption = 'github.com/juanccilleruelo/FirebirdBackups'
    Font.Charset = DEFAULT_CHARSET
    Font.Color = clHotLight
    Font.Height = -12
    Font.Name = 'Segoe UI'
    Font.Style = [fsUnderline]
    ParentFont = False
    Cursor = crHandPoint
    OnClick = RepositoryUrlLabelClick
  end
  object NoticesLabel: TLabel
    Left = 24
    Top = 194
    Width = 119
    Height = 15
    Caption = 'Avisos de terceros'
    Font.Charset = DEFAULT_CHARSET
    Font.Color = clWindowText
    Font.Height = -12
    Font.Name = 'Segoe UI'
    Font.Style = [fsBold]
    ParentFont = False
  end
  object AttributionLabel: TLabel
    Left = 24
    Top = 218
    Width = 548
    Height = 15
    Caption = 
      'Algunos iconos por Yusuke Kamiyamane. Licenciados bajo Creative ' +
      'Commons Attribution 3.0 License.'
  end
  object AuthorUrlLabel: TLabel
    Left = 24
    Top = 242
    Width = 267
    Height = 15
    Caption = 'https://p.yusukekamiyamane.com/icon/attribution/'
    Font.Charset = DEFAULT_CHARSET
    Font.Color = clHotLight
    Font.Height = -12
    Font.Name = 'Segoe UI'
    Font.Style = [fsUnderline]
    ParentFont = False
    Cursor = crHandPoint
    OnClick = AuthorUrlLabelClick
  end
  object LicenseUrlLabel: TLabel
    Left = 24
    Top = 266
    Width = 235
    Height = 15
    Caption = 'https://creativecommons.org/licenses/by/3.0/'
    Font.Charset = DEFAULT_CHARSET
    Font.Color = clHotLight
    Font.Height = -12
    Font.Name = 'Segoe UI'
    Font.Style = [fsUnderline]
    ParentFont = False
    Cursor = crHandPoint
    OnClick = LicenseUrlLabelClick
  end
  object CloseButton: TButton
    Left = 521
    Top = 300
    Width = 75
    Height = 25
    Caption = 'Cerrar'
    Default = True
    ModalResult = 1
    TabOrder = 0
  end
end
