object ServiceSettingsForm: TServiceSettingsForm
  BorderIcons = [biSystemMenu]
  BorderStyle = bsDialog
  Caption = 'Servicio de Windows'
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
      'Si se activa, FirebirdBackups se registrar'#225' como un servicio de ' +
      'Windows y seguir'#225' ejecutando la agenda aunque se cierre la interfaz ' +
      'gr'#225'fica. Si se desactiva, el servicio se desinstalar'#225'.'
    WordWrap = True
  end
  object ServiceCheckBox: TCheckBox
    Left = 20
    Top = 84
    Width = 500
    Height = 19
    Caption = 'Ejecutar como un Servicio de Windows'
    TabOrder = 0
  end
  object StatusLabel: TLabel
    Left = 20
    Top = 122
    Width = 520
    Height = 18
    Caption = 'Estado actual:'
  end
  object AcceptButton: TButton
    Left = 358
    Top = 206
    Width = 90
    Height = 28
    Caption = 'Aceptar'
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
    Caption = 'Cancelar'
    ModalResult = 2
    TabOrder = 2
  end
end
