object ScheduleForm: TScheduleForm
  BorderIcons = [biSystemMenu]
  BorderStyle = bsDialog
  Caption = 'Backup settings'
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
    Caption = 'Database:'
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
    Caption = 'Physical schedule active'
    TabOrder = 0
  end
  object CredentialsStatusLabel: TLabel
    Left = 238
    Top = 64
    Width = 220
    Height = 18
    Alignment = taRightJustify
    AutoSize = False
    Caption = 'No stored credentials'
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
    Caption = 'Credentials...'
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
      'If the physical schedule is disabled, scheduled backups with nbackup will not run.'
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
    Caption = 'Destination directory'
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
      Caption = 'Browse...'
      TabOrder = 1
      OnClick = BrowseDestinationButtonClick
    end
  end
  object FullBackupGroup: TGroupBox
    Left = 20
    Top = 196
    Width = 280
    Height = 144
    Caption = 'Full backup (weekly)'
    TabOrder = 3
    object FullWeekdayLabel: TLabel
      Left = 16
      Top = 28
      Width = 80
      Height = 16
      Caption = 'Day:'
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
      Caption = 'Time:'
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
      Caption = 'Run now'
      TabOrder = 2
      OnClick = RunFullNowButtonClick
    end
  end
  object IncrementalGroup: TGroupBox
    Left = 320
    Top = 196
    Width = 280
    Height = 144
    Caption = 'Incremental backup (daily)'
    TabOrder = 4
    object IncrementalEnabledCheckBox: TCheckBox
      Left = 16
      Top = 28
      Width = 240
      Height = 21
      Caption = 'Enable incremental backup'
      TabOrder = 0
    end
    object IncrementalTimeLabel: TLabel
      Left = 16
      Top = 64
      Width = 80
      Height = 16
      Caption = 'Time:'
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
      Caption = 'Run now'
      TabOrder = 2
      OnClick = RunIncrementalNowButtonClick
    end
  end
  object RetentionGroup: TGroupBox
    Left = 20
    Top = 352
    Width = 580
    Height = 78
    Caption = 'Retention'
    TabOrder = 5
    object RetentionLabel: TLabel
      Left = 16
      Top = 26
      Width = 230
      Height = 16
      Caption = 'Complete chains to keep:'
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
      Caption = 'Number of complete chains to keep.'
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
    Caption = 'Ready'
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
    Caption = 'OK'
    Default = True
    TabOrder = 6
    OnClick = AcceptButtonClick
  end
  object CancelButton: TButton
    Left = 516
    Top = 496
    Width = 84
    Height = 27
    Caption = 'Cancel'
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
