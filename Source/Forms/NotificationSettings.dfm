object NotificationSettingsForm: TNotificationSettingsForm
  BorderIcons = [biSystemMenu]
  BorderStyle = bsDialog
  Caption = 'Notification and alert settings'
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
    Caption = 'Enable Windows notifications'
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
      'Notifications are shown to the current user through the Windows notification area.'
    WordWrap = True
  end
  object ResultsGroup: TGroupBox
    Left = 20
    Top = 92
    Width = 580
    Height = 92
    Caption = 'Notify by result'
    TabOrder = 1
    object SuccessCheckBox: TCheckBox
      Left = 20
      Top = 30
      Width = 160
      Height = 19
      Caption = 'Success'
      TabOrder = 0
    end
    object WarningCheckBox: TCheckBox
      Left = 200
      Top = 30
      Width = 160
      Height = 19
      Caption = 'Warning'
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
    Caption = 'Notify by task'
    TabOrder = 2
    object BackupCheckBox: TCheckBox
      Left = 20
      Top = 30
      Width = 240
      Height = 19
      Caption = 'Physical backup (nbackup)'
      TabOrder = 0
    end
    object LogicalCheckBox: TCheckBox
      Left = 300
      Top = 30
      Width = 240
      Height = 19
      Caption = 'Logical backup (gbak)'
      TabOrder = 1
    end
    object RestoreCheckBox: TCheckBox
      Left = 20
      Top = 62
      Width = 240
      Height = 19
      Caption = 'Restore'
      TabOrder = 2
    end
    object VerifyCheckBox: TCheckBox
      Left = 300
      Top = 62
      Width = 240
      Height = 19
      Caption = 'Verification'
      TabOrder = 3
    end
    object ScheduleCheckBox: TCheckBox
      Left = 20
      Top = 94
      Width = 240
      Height = 19
      Caption = 'Schedule'
      TabOrder = 4
    end
    object RetentionCheckBox: TCheckBox
      Left = 300
      Top = 94
      Width = 240
      Height = 19
      Caption = 'Retention'
      TabOrder = 5
    end
    object ConnectionCheckBox: TCheckBox
      Left = 20
      Top = 126
      Width = 240
      Height = 19
      Caption = 'Connection'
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
      'Notifications are only shown while FirebirdBackups is open. Changes are applied when you accept.'
    WordWrap = True
  end
  object AcceptButton: TButton
    Left = 410
    Top = 580
    Width = 90
    Height = 28
    Caption = 'OK'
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
    Caption = 'Cancel'
    ModalResult = 2
    TabOrder = 5
  end
  object MaxAgeGroup: TGroupBox
    Left = 20
    Top = 414
    Width = 580
    Height = 100
    Caption = 'Maximum age of the latest successful backup'
    TabOrder = 3
    object MaxAgeEnabledCheckBox: TCheckBox
      Left = 20
      Top = 30
      Width = 370
      Height = 19
      Caption = 'Warn if the latest successful backup is older than'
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
      Caption = 'days.'
    end
    object MaxAgeHintLabel: TLabel
      Left = 20
      Top = 62
      Width = 540
      Height = 28
      AutoSize = False
      Caption =
        'A warning is also shown if a database has gone longer than that without any successful backup. The alert is recorded even if Windows notifications are disabled.'
      WordWrap = True
    end
  end
end
