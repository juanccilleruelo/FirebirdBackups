object CredentialsForm: TCredentialsForm
  BorderIcons = [biSystemMenu]
  BorderStyle = bsDialog
  Caption = 'Firebird credentials'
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
    Caption = 'Database:'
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
    Caption = 'Credential type:'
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
    Caption = 'User:'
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
    Caption = 'Password:'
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
    Caption = 'Show'
    TabOrder = 3
    Visible = False
    OnClick = ShowPasswordButtonClick
  end
  object PasswordFileLabel: TLabel
    Left = 16
    Top = 150
    Width = 528
    Height = 16
    Caption = 'Password file:'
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
    Caption = 'Browse...'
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
    Caption = 'Delete'
    TabOrder = 8
    OnClick = DeleteButtonClick
  end
  object ConnectionCheckButton: TButton
    Left = 108
    Top = 306
    Width = 140
    Height = 27
    Caption = 'Test connection'
    TabOrder = 6
    OnClick = ConnectionCheckButtonClick
  end
  object SaveButton: TButton
    Left = 364
    Top = 306
    Width = 84
    Height = 27
    Caption = 'Save'
    Default = True
    TabOrder = 7
    OnClick = SaveButtonClick
  end
  object CancelButton: TButton
    Left = 460
    Top = 306
    Width = 84
    Height = 27
    Caption = 'Cancel'
    Cancel = True
    ModalResult = 2
    TabOrder = 9
  end
  object PasswordFileDialog: TOpenDialog
    Filter = 'Text files (*.txt)|*.txt|All files (*.*)|*.*'
    Options = [ofHideReadOnly, ofFileMustExist, ofEnableSizing]
    Title = 'Select password file'
    Left = 16
    Top = 312
  end
end
