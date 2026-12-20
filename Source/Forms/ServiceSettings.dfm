object ServiceSettingsForm: TServiceSettingsForm
  BorderIcons = [biSystemMenu]
  BorderStyle = bsDialog
  Caption = 'Windows service'
  ClientHeight = 250
  ClientWidth = 560
  Color = clBtnFace
  Font.Charset = DEFAULT_CHARSET
  Font.Color = clWindowText
  Font.Height = -12
  Font.Name = 'Segoe UI'
  Font.Style = []
  Position = poOwnerFormCenter
  TextHeight = 15
  object InfoLabel: TLabel
    Left = 20
    Top = 16
    Width = 520
    Height = 48
    AutoSize = False
    Caption = 
      'If enabled, FirebirdBackups will be registered as a Windows service and will keep running the schedule even if the graphical interface is closed. If disabled, the service will be uninstalled.'
    WordWrap = True
  end
  object ServiceCheckBox: TCheckBox
    Left = 20
    Top = 84
    Width = 500
    Height = 19
    Caption = 'Run as a Windows service'
    TabOrder = 0
  end
  object StatusLabel: TLabel
    Left = 20
    Top = 122
    Width = 520
    Height = 18
    Caption = 'Current status:'
  end
  object AcceptButton: TButton
    Left = 358
    Top = 206
    Width = 90
    Height = 28
    Caption = 'OK'
    Default = True
    TabOrder = 1
    OnClick = AcceptButtonClick
  end
  object CancelButton: TButton
    Left = 458
    Top = 206
    Width = 90
    Height = 28
    Cancel = True
    Caption = 'Cancel'
    ModalResult = 2
    TabOrder = 2
  end
end
