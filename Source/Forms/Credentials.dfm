object CredentialsForm: TCredentialsForm
  BorderIcons = [biSystemMenu]
  BorderStyle = bsDialog
  Caption = 'Credenciales de Firebird'
  ClientHeight = 234
  ClientWidth = 436
  Color = clBtnFace
  Font.Charset = DEFAULT_CHARSET
  Font.Color = clWindowText
  Font.Height = -12
  Font.Name = 'Segoe UI'
  Font.Style = []
  Position = poOwnerFormCenter
  TextHeight = 15
  object DatabaseLabel: TLabel
    Left = 16
    Top = 16
    Width = 404
    Height = 18
    AutoSize = False
    Caption = 'Base de datos:'
    EllipsisPosition = epEndEllipsis
    Font.Charset = DEFAULT_CHARSET
    Font.Color = clWindowText
    Font.Height = -13
    Font.Name = 'Segoe UI'
    Font.Style = [fsBold]
    ParentFont = False
  end
  object UserLabel: TLabel
    Left = 16
    Top = 48
    Width = 404
    Height = 16
    Caption = 'Usuario:'
  end
  object UserNameEdit: TEdit
    Left = 16
    Top = 66
    Width = 404
    Height = 23
    TabOrder = 0
  end
  object PasswordLabel: TLabel
    Left = 16
    Top = 96
    Width = 404
    Height = 16
    Caption = 'Contrase'#241'a:'
  end
  object PasswordEdit: TEdit
    Left = 16
    Top = 114
    Width = 404
    Height = 23
    PasswordChar = '*'
    TabOrder = 1
  end
  object InfoLabel: TLabel
    Left = 16
    Top = 142
    Width = 404
    Height = 32
    AutoSize = False
    Caption = 
      'Las credenciales se guardan en el Administrador de credenciales de' +
      ' Windows.'
    Font.Charset = DEFAULT_CHARSET
    Font.Color = clGrayText
    Font.Height = -11
    Font.Name = 'Segoe UI'
    Font.Style = []
    ParentFont = False
    WordWrap = True
  end
  object DeleteButton: TButton
    Left = 152
    Top = 188
    Width = 84
    Height = 27
    Caption = 'Eliminar'
    TabOrder = 3
    OnClick = DeleteButtonClick
  end
  object SaveButton: TButton
    Left = 244
    Top = 188
    Width = 84
    Height = 27
    Caption = 'Guardar'
    Default = True
    TabOrder = 2
    OnClick = SaveButtonClick
  end
  object CancelButton: TButton
    Left = 336
    Top = 188
    Width = 84
    Height = 27
    Caption = 'Cancelar'
    Cancel = True
    ModalResult = 2
    TabOrder = 4
  end
end
