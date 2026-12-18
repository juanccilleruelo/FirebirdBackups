object CredentialsForm: TCredentialsForm
  BorderIcons = [biSystemMenu]
  BorderStyle = bsDialog
  Caption = 'Credenciales de Firebird'
  ClientHeight = 356
  ClientWidth = 560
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
    Top = 14
    Width = 528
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
  object AuthTypeLabel: TLabel
    Left = 16
    Top = 48
    Width = 528
    Height = 16
    Caption = 'Tipo de credenciales:'
  end
  object AuthTypeCombo: TComboBox
    Left = 16
    Top = 66
    Width = 528
    Height = 23
    Style = csDropDownList
    TabOrder = 0
    OnChange = AuthTypeComboChange
  end
  object UserLabel: TLabel
    Left = 16
    Top = 100
    Width = 528
    Height = 16
    Caption = 'Usuario:'
  end
  object UserNameEdit: TEdit
    Left = 16
    Top = 118
    Width = 528
    Height = 23
    TabOrder = 1
    OnChange = CredentialEditChange
  end
  object PasswordLabel: TLabel
    Left = 16
    Top = 150
    Width = 528
    Height = 16
    Caption = 'Contrase'#241'a:'
  end
  object PasswordEdit: TEdit
    Left = 16
    Top = 168
    Width = 430
    Height = 23
    PasswordChar = '*'
    TabOrder = 2
    OnChange = CredentialEditChange
  end
  object ShowPasswordButton: TButton
    Left = 454
    Top = 167
    Width = 90
    Height = 25
    Caption = 'Mostrar'
    TabOrder = 3
    Visible = False
    OnClick = ShowPasswordButtonClick
  end
  object PasswordFileLabel: TLabel
    Left = 16
    Top = 150
    Width = 528
    Height = 16
    Caption = 'Archivo de contrase'#241'a:'
  end
  object PasswordFileEdit: TEdit
    Left = 16
    Top = 168
    Width = 430
    Height = 23
    TabOrder = 4
    OnChange = CredentialEditChange
  end
  object BrowsePasswordFileButton: TButton
    Left = 454
    Top = 167
    Width = 90
    Height = 25
    Caption = 'Examinar...'
    TabOrder = 5
    OnClick = BrowsePasswordFileButtonClick
  end
  object InfoLabel: TLabel
    Left = 16
    Top = 198
    Width = 528
    Height = 46
    AutoSize = False
    Caption = ''
    Font.Charset = DEFAULT_CHARSET
    Font.Color = clGrayText
    Font.Height = -11
    Font.Name = 'Segoe UI'
    Font.Style = []
    ParentFont = False
    WordWrap = True
  end
  object ConnectionStatusLabel: TLabel
    Left = 16
    Top = 198
    Width = 528
    Height = 96
    AutoSize = False
    Caption = ''
    Font.Charset = DEFAULT_CHARSET
    Font.Color = clWindowText
    Font.Height = -12
    Font.Name = 'Segoe UI'
    Font.Style = []
    ParentFont = False
    Visible = False
    WordWrap = True
  end
  object DeleteButton: TButton
    Left = 16
    Top = 306
    Width = 84
    Height = 27
    Caption = 'Eliminar'
    TabOrder = 8
    OnClick = DeleteButtonClick
  end
  object ConnectionCheckButton: TButton
    Left = 108
    Top = 306
    Width = 140
    Height = 27
    Caption = 'Comprobar conexi'#243'n'
    TabOrder = 6
    OnClick = ConnectionCheckButtonClick
  end
  object SaveButton: TButton
    Left = 364
    Top = 306
    Width = 84
    Height = 27
    Caption = 'Guardar'
    Default = True
    TabOrder = 7
    OnClick = SaveButtonClick
  end
  object CancelButton: TButton
    Left = 460
    Top = 306
    Width = 84
    Height = 27
    Caption = 'Cancelar'
    Cancel = True
    ModalResult = 2
    TabOrder = 9
  end
  object PasswordFileDialog: TOpenDialog
    Filter = 'Archivos de texto (*.txt)|*.txt|Todos los archivos (*.*)|*.*'
    Options = [ofHideReadOnly, ofFileMustExist, ofEnableSizing]
    Title = 'Seleccionar archivo de contrase'#241'a'
    Left = 16
    Top = 312
  end
end
