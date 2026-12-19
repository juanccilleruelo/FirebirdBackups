object ScheduleForm: TScheduleForm
  BorderIcons = [biSystemMenu]
  BorderStyle = bsDialog
  Caption = 'Configuraci'#243'n de copias'
  ClientHeight = 540
  ClientWidth = 620
  Color = clBtnFace
  Font.Charset = DEFAULT_CHARSET
  Font.Color = clWindowText
  Font.Height = -12
  Font.Name = 'Segoe UI'
  Font.Style = []
  Position = poOwnerFormCenter
  OnCloseQuery = ScheduleFormCloseQuery
  TextHeight = 15
  object DatabaseLabel: TLabel
    Left = 20
    Top = 14
    Width = 580
    Height = 20
    AutoSize = False
    Caption = 'Base de datos:'
    EllipsisPosition = epEndEllipsis
    Font.Charset = DEFAULT_CHARSET
    Font.Color = clWindowText
    Font.Height = -14
    Font.Name = 'Segoe UI'
    Font.Style = [fsBold]
    ParentFont = False
  end
  object DatabasePathLabel: TLabel
    Left = 20
    Top = 38
    Width = 580
    Height = 16
    AutoSize = False
    Caption = ''
    EllipsisPosition = epEndEllipsis
    Font.Charset = DEFAULT_CHARSET
    Font.Color = clGrayText
    Font.Height = -11
    Font.Name = 'Segoe UI'
    Font.Style = []
    ParentFont = False
  end
  object ActiveCheckBox: TCheckBox
    Left = 20
    Top = 62
    Width = 200
    Height = 21
    Caption = 'Agenda f'#237'sica activa'
    TabOrder = 0
  end
  object CredentialsStatusLabel: TLabel
    Left = 238
    Top = 64
    Width = 220
    Height = 18
    Alignment = taRightJustify
    AutoSize = False
    Caption = 'Sin credenciales guardadas'
    EllipsisPosition = epEndEllipsis
    Font.Charset = DEFAULT_CHARSET
    Font.Color = clGrayText
    Font.Height = -11
    Font.Name = 'Segoe UI'
    Font.Style = []
    ParentFont = False
  end
  object CredentialsButton: TButton
    Left = 470
    Top = 60
    Width = 130
    Height = 25
    Caption = 'Credenciales...'
    TabOrder = 1
    OnClick = CredentialsButtonClick
  end
  object ActiveHintLabel: TLabel
    Left = 20
    Top = 88
    Width = 580
    Height = 16
    AutoSize = False
    Caption = 
      'Si la agenda f'#237'sica est'#225' desactivada no se ejecutar'#225'n copias programadas con nbackup.'
    EllipsisPosition = epEndEllipsis
    Font.Charset = DEFAULT_CHARSET
    Font.Color = clGrayText
    Font.Height = -11
    Font.Name = 'Segoe UI'
    Font.Style = []
    ParentFont = False
  end
  object DestinationGroup: TGroupBox
    Left = 20
    Top = 112
    Width = 580
    Height = 72
    Caption = 'Directorio de destino'
    TabOrder = 2
    object DestinationEdit: TEdit
      Left = 16
      Top = 28
      Width = 444
      Height = 23
      TabOrder = 0
      OnChange = DestinationEditChange
    end
    object BrowseDestinationButton: TButton
      Left = 470
      Top = 26
      Width = 94
      Height = 25
      Caption = 'Examinar...'
      TabOrder = 1
      OnClick = BrowseDestinationButtonClick
    end
  end
  object FullBackupGroup: TGroupBox
    Left = 20
    Top = 196
    Width = 280
    Height = 144
    Caption = 'Copia completa (semanal)'
    TabOrder = 3
    object FullWeekdayLabel: TLabel
      Left = 16
      Top = 28
      Width = 80
      Height = 16
      Caption = 'D'#237'a:'
    end
    object FullWeekdayCombo: TComboBox
      Left = 104
      Top = 25
      Width = 160
      Height = 23
      Style = csDropDownList
      TabOrder = 0
    end
    object FullTimeLabel: TLabel
      Left = 16
      Top = 64
      Width = 80
      Height = 16
      Caption = 'Hora:'
    end
    object FullTimePicker: TDateTimePicker
      Left = 104
      Top = 60
      Width = 160
      Height = 23
      Format = 'HH:mm'
      Kind = dtkTime
      TabOrder = 1
    end
    object RunFullNowButton: TButton
      Left = 16
      Top = 100
      Width = 120
      Height = 27
      Caption = 'Ejecutar ahora'
      TabOrder = 2
      OnClick = RunFullNowButtonClick
    end
  end
  object IncrementalGroup: TGroupBox
    Left = 320
    Top = 196
    Width = 280
    Height = 144
    Caption = 'Copia incremental (diaria)'
    TabOrder = 4
    object IncrementalEnabledCheckBox: TCheckBox
      Left = 16
      Top = 28
      Width = 240
      Height = 21
      Caption = 'Activar copia incremental'
      TabOrder = 0
    end
    object IncrementalTimeLabel: TLabel
      Left = 16
      Top = 64
      Width = 80
      Height = 16
      Caption = 'Hora:'
    end
    object IncrementalTimePicker: TDateTimePicker
      Left = 104
      Top = 60
      Width = 160
      Height = 23
      Format = 'HH:mm'
      Kind = dtkTime
      TabOrder = 1
    end
    object RunIncrementalNowButton: TButton
      Left = 16
      Top = 100
      Width = 120
      Height = 27
      Caption = 'Ejecutar ahora'
      TabOrder = 2
      OnClick = RunIncrementalNowButtonClick
    end
  end
  object RetentionGroup: TGroupBox
    Left = 20
    Top = 352
    Width = 580
    Height = 78
    Caption = 'Retenci'#243'n'
    TabOrder = 5
    object RetentionLabel: TLabel
      Left = 16
      Top = 26
      Width = 230
      Height = 16
      Caption = 'Cadenas completas a conservar:'
    end
    object RetentionEdit: TEdit
      Left = 254
      Top = 22
      Width = 56
      Height = 23
      MaxLength = 3
      TabOrder = 0
    end
    object RetentionHintLabel: TLabel
      Left = 16
      Top = 54
      Width = 548
      Height = 16
      AutoSize = False
      Caption = 'N'#250'mero de cadenas completas que se conservar'#225'n.'
      EllipsisPosition = epEndEllipsis
      Font.Charset = DEFAULT_CHARSET
      Font.Color = clGrayText
      Font.Height = -11
      Font.Name = 'Segoe UI'
      Font.Style = []
      ParentFont = False
    end
  end
  object StatusLabel: TLabel
    Left = 20
    Top = 438
    Width = 580
    Height = 18
    AutoSize = False
    Caption = 'Listo'
    EllipsisPosition = epEndEllipsis
  end
  object BackupProgressBar: TProgressBar
    Left = 20
    Top = 462
    Width = 580
    Height = 17
    TabOrder = 8
    Visible = False
  end
  object AcceptButton: TButton
    Left = 416
    Top = 496
    Width = 84
    Height = 27
    Caption = 'Aceptar'
    Default = True
    TabOrder = 6
    OnClick = AcceptButtonClick
  end
  object CancelButton: TButton
    Left = 516
    Top = 496
    Width = 84
    Height = 27
    Caption = 'Cancelar'
    Cancel = True
    ModalResult = 2
    TabOrder = 7
  end
  object ProgressTimer: TTimer
    Enabled = False
    Interval = 250
    OnTimer = ProgressTimerTimer
    Left = 24
    Top = 24
  end
end
