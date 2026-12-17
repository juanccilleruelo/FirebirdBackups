object AboutForm: TAboutForm
  BorderIcons = [biSystemMenu]
  BorderStyle = bsDialog
  Caption = 'About FirebirdBackups'
  ClientHeight = 266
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
    Caption = 'Firebird backup manager'
  end
  object VersionLabel: TLabel
    Left = 24
    Top = 82
    Width = 75
    Height = 15
    Caption = 'Version 0.1.0'
  end
  object NoticesLabel: TLabel
    Left = 24
    Top = 118
    Width = 119
    Height = 15
    Caption = 'Third-party notices'
    Font.Charset = DEFAULT_CHARSET
    Font.Color = clWindowText
    Font.Height = -12
    Font.Name = 'Segoe UI'
    Font.Style = [fsBold]
    ParentFont = False
  end
  object AttributionLabel: TLabel
    Left = 24
    Top = 142
    Width = 548
    Height = 15
    Caption = 
      'Some icons by Yusuke Kamiyamane. Licensed under a Creative Commons Attri' +
      'bution 3.0 License.'
  end
  object AuthorUrlLabel: TLabel
    Left = 24
    Top = 166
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
    Top = 190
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
    Top = 220
    Width = 75
    Height = 25
    Caption = 'Close'
    Default = True
    ModalResult = 1
    TabOrder = 0
  end
end
