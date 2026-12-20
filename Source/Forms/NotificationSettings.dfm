object NotificationSettingsForm: TNotificationSettingsForm
  BorderIcons = [biSystemMenu]
  BorderStyle = bsDialog
  Caption = 'Configuraci'#243'n de notificaciones y alertas'
  ClientHeight = 620
  ClientWidth = 620
  Color = clBtnFace
  Font.Charset = DEFAULT_CHARSET
  Font.Color = clWindowText
  Font.Height = -12
  Font.Name = 'Segoe UI'
  Font.Style = []
  Position = poOwnerFormCenter
  TextHeight = 15
  object EnabledCheckBox: TCheckBox
    Left = 20
    Top = 18
    Width = 320
    Height = 19
    Caption = 'Activar notificaciones de Windows'
    TabOrder = 0
    OnClick = EnabledCheckBoxClick
  end
  object InfoLabel: TLabel
    Left = 20
    Top = 44
    Width = 580
    Height = 32
    AutoSize = False
    Caption =
      'Las notificaciones se muestran al usuario actual mediante el '#225'rea ' +
      'de notificaciones de Windows.'
    WordWrap = True
  end
  object ResultsGroup: TGroupBox
    Left = 20
    Top = 92
    Width = 580
    Height = 92
    Caption = 'Notificar seg'#250'n el resultado'
    TabOrder = 1
    object SuccessCheckBox: TCheckBox
      Left = 20
      Top = 30
      Width = 160
      Height = 19
      Caption = 'Correcto'
      TabOrder = 0
    end
    object WarningCheckBox: TCheckBox
      Left = 200
      Top = 30
      Width = 160
      Height = 19
      Caption = 'Atenci'#243'n'
      TabOrder = 1
    end
    object ErrorCheckBox: TCheckBox
      Left = 380
      Top = 30
      Width = 160
      Height = 19
      Caption = 'Error'
      TabOrder = 2
    end
  end
  object CategoriesGroup: TGroupBox
    Left = 20
    Top = 200
    Width = 580
    Height = 200
    Caption = 'Notificar seg'#250'n la tarea'
    TabOrder = 2
    object BackupCheckBox: TCheckBox
      Left = 20
      Top = 30
      Width = 240
      Height = 19
      Caption = 'Copia f'#237'sica (nbackup)'
      TabOrder = 0
    end
    object LogicalCheckBox: TCheckBox
      Left = 300
      Top = 30
      Width = 240
      Height = 19
      Caption = 'Copia l'#243'gica (gbak)'
      TabOrder = 1
    end
    object RestoreCheckBox: TCheckBox
      Left = 20
      Top = 62
      Width = 240
      Height = 19
      Caption = 'Restauraci'#243'n'
      TabOrder = 2
    end
    object VerifyCheckBox: TCheckBox
      Left = 300
      Top = 62
      Width = 240
      Height = 19
      Caption = 'Verificaci'#243'n'
      TabOrder = 3
    end
    object ScheduleCheckBox: TCheckBox
      Left = 20
      Top = 94
      Width = 240
      Height = 19
      Caption = 'Agenda'
      TabOrder = 4
    end
    object RetentionCheckBox: TCheckBox
      Left = 300
      Top = 94
      Width = 240
      Height = 19
      Caption = 'Retenci'#243'n'
      TabOrder = 5
    end
    object ConnectionCheckBox: TCheckBox
      Left = 20
      Top = 126
      Width = 240
      Height = 19
      Caption = 'Conexi'#243'n'
      TabOrder = 6
    end
  end
  object HintLabel: TLabel
    Left = 20
    Top = 526
    Width = 580
    Height = 32
    AutoSize = False
    Caption =
      'Las notificaciones solo se muestran mientras FirebirdBackups est'#233' ' +
      'abierto. Los cambios se aplican al aceptar.'
    WordWrap = True
  end
  object AcceptButton: TButton
    Left = 410
    Top = 580
    Width = 90
    Height = 28
    Caption = 'Aceptar'
    Default = True
    TabOrder = 4
    OnClick = AcceptButtonClick
  end
  object CancelButton: TButton
    Left = 510
    Top = 580
    Width = 90
    Height = 28
    Cancel = True
    Caption = 'Cancelar'
    ModalResult = 2
    TabOrder = 5
  end
  object MaxAgeGroup: TGroupBox
    Left = 20
    Top = 414
    Width = 580
    Height = 100
    Caption = 'Antig'#252'edad m'#225'xima de la '#250'ltima copia correcta'
    TabOrder = 3
    object MaxAgeEnabledCheckBox: TCheckBox
      Left = 20
      Top = 30
      Width = 370
      Height = 19
      Caption = 'Avisar si la '#250'ltima copia correcta tiene m'#225's de'
      TabOrder = 0
      OnClick = MaxAgeEnabledCheckBoxClick
    end
    object MaxAgeDaysEdit: TEdit
      Left = 400
      Top = 27
      Width = 50
      Height = 23
      TabOrder = 1
      Text = '7'
    end
    object MaxAgeDaysLabel: TLabel
      Left = 456
      Top = 31
      Width = 40
      Height = 15
      Caption = 'd'#237'as.'
    end
    object MaxAgeHintLabel: TLabel
      Left = 20
      Top = 62
      Width = 540
      Height = 28
      AutoSize = False
      Caption =
        'Tambi'#233'n se avisa si una base lleva m'#225's de ese tiempo sin ninguna copia correcta. ' +
        'La alerta se registra aunque las notificaciones de Windows est'#233'n desactivadas.'
      WordWrap = True
    end
  end
end
