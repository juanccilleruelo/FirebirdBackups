object LogicalScheduleForm: TLogicalScheduleForm
  BorderIcons = [biSystemMenu]
  BorderStyle = bsDialog
  Caption = 'Configuraci'#243'n de copias l'#243'gicas'
  ClientHeight = 580
  ClientWidth = 620
  Color = clBtnFace
  Font.Charset = DEFAULT_CHARSET
  Font.Color = clWindowText
  Font.Height = -12
  Font.Name = 'Segoe UI'
  Font.Style = []
  Position = poOwnerFormCenter
  OnCloseQuery = LogicalScheduleFormCloseQuery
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
  object LogicalActiveCheckBox: TCheckBox
    Left = 20
    Top = 62
    Width = 220
    Height = 21
    Caption = 'Copias l'#243'gicas activadas'
    TabOrder = 0
  end
  object CredentialsStatusLabel: TLabel
    Left = 274
    Top = 64
    Width = 184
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
      'Si las copias l'#243'gicas est'#225'n desactivadas no se ejecutar'#225'n copias programadas con gbak.'
    EllipsisPosition = epEndEllipsis
    Font.Charset = DEFAULT_CHARSET
    Font.Color = clGrayText
    Font.Height = -11
    Font.Name = 'Segoe UI'
    Font.Style = []
    ParentFont = False
  end
  object ScheduleGroup: TGroupBox
    Left = 20
    Top = 112
    Width = 580
    Height = 182
    Caption = 'Programaci'#243'n'
    TabOrder = 2
    object WeeklyRadioButton: TRadioButton
      Left = 16
      Top = 28
      Width = 100
      Height = 21
      Caption = 'Semanal'
      TabOrder = 0
      OnClick = FrequencyChange
    end
    object MonthlyRadioButton: TRadioButton
      Left = 130
      Top = 28
      Width = 100
      Height = 21
      Caption = 'Mensual'
      TabOrder = 1
      OnClick = FrequencyChange
    end
    object WeekdayLabel: TLabel
      Left = 16
      Top = 62
      Width = 120
      Height = 16
      Caption = 'D'#237'a de la semana:'
    end
    object WeekdayCombo: TComboBox
      Left = 140
      Top = 59
      Width = 160
      Height = 23
      Style = csDropDownList
      TabOrder = 2
    end
    object DayOfMonthLabel: TLabel
      Left = 16
      Top = 96
      Width = 120
      Height = 16
      Caption = 'D'#237'a del mes:'
    end
    object DayOfMonthCombo: TComboBox
      Left = 140
      Top = 93
      Width = 70
      Height = 23
      Style = csDropDownList
      TabOrder = 3
    end
    object TimeLabel: TLabel
      Left = 320
      Top = 62
      Width = 40
      Height = 16
      Caption = 'Hora:'
    end
    object TimePicker: TDateTimePicker
      Left = 370
      Top = 59
      Width = 100
      Height = 23
      Format = 'HH:mm'
      Kind = dtkTime
      TabOrder = 4
    end
    object RunNowButton: TButton
      Left = 16
      Top = 136
      Width = 120
      Height = 27
      Caption = 'Ejecutar ahora'
      TabOrder = 5
      OnClick = RunNowButtonClick
    end
    object FrequencyHintLabel: TLabel
      Left = 150
      Top = 140
      Width = 414
      Height = 30
      AutoSize = False
      Caption = 
        'Si el d'#237'a del mes no existe, se ejecutar'#225' el '#250'ltimo d'#237'a del mes.'
      EllipsisPosition = epEndEllipsis
      Font.Charset = DEFAULT_CHARSET
      Font.Color = clGrayText
      Font.Height = -11
      Font.Name = 'Segoe UI'
      Font.Style = []
      ParentFont = False
    end
  end
  object DestinationGroup: TGroupBox
    Left = 20
    Top = 306
    Width = 580
    Height = 72
    Caption = 'Directorio de destino'
    TabOrder = 3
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
  object RetentionGroup: TGroupBox
    Left = 20
    Top = 390
    Width = 580
    Height = 78
    Caption = 'Retenci'#243'n'
    TabOrder = 4
    object RetentionLabel: TLabel
      Left = 16
      Top = 26
      Width = 230
      Height = 16
      Caption = 'Copias l'#243'gicas a conservar:'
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
      Caption = 'N'#250'mero de copias l'#243'gicas completas que se conservar'#225'n.'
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
    Top = 482
    Width = 580
    Height = 18
    AutoSize = False
    Caption = 'Listo'
    EllipsisPosition = epEndEllipsis
  end
  object BackupProgressBar: TProgressBar
    Left = 20
    Top = 506
    Width = 580
    Height = 17
    TabOrder = 8
    Visible = False
  end
  object AcceptButton: TButton
    Left = 416
    Top = 536
    Width = 84
    Height = 27
    Caption = 'Aceptar'
    Default = True
    TabOrder = 5
    OnClick = AcceptButtonClick
  end
  object CancelButton: TButton
    Left = 516
    Top = 536
    Width = 84
    Height = 27
    Caption = 'Cancelar'
    Cancel = True
    ModalResult = 2
    TabOrder = 6
  end
  object ProgressTimer: TTimer
    Enabled = False
    Interval = 250
    OnTimer = ProgressTimerTimer
    Left = 24
    Top = 24
  end
end
