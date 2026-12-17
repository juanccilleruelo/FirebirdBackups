object MainForm: TMainForm
  Left = 0
  Top = 0
  Caption = 'FBBackups'
  ClientHeight = 640
  ClientWidth = 1000
  Color = clBtnFace
  Constraints.MinHeight = 480
  Constraints.MinWidth = 720
  Font.Charset = DEFAULT_CHARSET
  Font.Color = clWindowText
  Font.Height = -12
  Font.Name = 'Segoe UI'
  Font.Style = []
  Menu = MainMenu
  Position = poScreenCenter
  TextHeight = 15
  object WorkspacePanel: TPanel
    Left = 0
    Top = 0
    Width = 1000
    Height = 617
    Align = alClient
    BevelOuter = bvNone
    Color = clWindow
    ParentBackground = False
    TabOrder = 0
    object WelcomeLabel: TLabel
      Left = 0
      Top = 0
      Width = 1000
      Height = 617
      Align = alClient
      Alignment = taCenter
      Caption = 'FBBackups'#13#10'Firebird backup manager'
      Font.Charset = DEFAULT_CHARSET
      Font.Color = clGrayText
      Font.Height = -18
      Font.Name = 'Segoe UI'
      Font.Style = []
      Layout = tlCenter
      ParentFont = False
      Transparent = True
    end
  end
  object StatusBar: TStatusBar
    Left = 0
    Top = 617
    Width = 1000
    Height = 23
    Panels = <>
    SimplePanel = True
    SimpleText = 'Ready'
  end
  object MainMenu: TMainMenu
    Left = 40
    Top = 40
    object FileMenuItem: TMenuItem
      Caption = '&File'
      object FileExitMenuItem: TMenuItem
        Caption = 'E&xit'
        OnClick = FileExitMenuItemClick
      end
    end
    object DatabasesMenuItem: TMenuItem
      Caption = '&Databases'
      Enabled = False
    end
    object BackupsMenuItem: TMenuItem
      Caption = '&Backups'
      Enabled = False
    end
    object ToolsMenuItem: TMenuItem
      Caption = '&Tools'
      Enabled = False
    end
    object HelpMenuItem: TMenuItem
      Caption = '&Help'
      object HelpAboutMenuItem: TMenuItem
        Caption = '&About...'
        OnClick = HelpAboutMenuItemClick
      end
    end
  end
end
