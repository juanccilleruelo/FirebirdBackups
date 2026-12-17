object MainForm: TMainForm
  Left = 0
  Top = 0
  Caption = 'FirebirdBackups'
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
  object DatabaseSplitter: TSplitter
    Left = 300
    Top = 0
    Width = 5
    Height = 617
    MinSize = 220
  end
  object DatabasePanel: TPanel
    Left = 0
    Top = 0
    Width = 300
    Height = 617
    Align = alLeft
    BevelOuter = bvNone
    ParentBackground = False
    TabOrder = 0
    object DatabaseToolBar: TToolBar
      Left = 0
      Top = 0
      Width = 300
      Height = 29
      ButtonHeight = 30
      ButtonWidth = 30
      Caption = 'DatabaseToolBar'
      EdgeBorders = [ebBottom]
      ShowCaptions = True
      TabOrder = 0
      object AddDatabaseToolButton: TToolButton
        Left = 0
        Top = 0
        Hint = 'Add database'
        Caption = '+'
        ParentShowHint = False
        ShowHint = True
        Style = tbsTextButton
        OnClick = AddDatabaseToolButtonClick
      end
    end
    object DatabaseTreeView: TTreeView
      Left = 0
      Top = 29
      Width = 300
      Height = 565
      Align = alClient
      HideSelection = False
      Indent = 19
      ReadOnly = True
      TabOrder = 1
    end
    object DatabaseStatusBar: TStatusBar
      Left = 0
      Top = 594
      Width = 300
      Height = 23
      Panels = <>
      SimplePanel = True
      SimpleText = 'No databases registered'
    end
  end
  object WorkspacePanel: TPanel
    Left = 305
    Top = 0
    Width = 695
    Height = 617
    Align = alClient
    BevelOuter = bvNone
    Color = clWindow
    ParentBackground = False
    TabOrder = 1
    object WelcomeLabel: TLabel
      Left = 0
      Top = 0
      Width = 695
      Height = 617
      Align = alClient
      Alignment = taCenter
      Caption = 'FirebirdBackups'#13#10'Firebird backup manager'
      Font.Charset = DEFAULT_CHARSET
      Font.Color = clGrayText
      Font.Height = -18
      Font.Name = 'Segoe UI'
      Font.Style = []
      ParentFont = False
      Transparent = True
      Layout = tlCenter
      ExplicitWidth = 198
      ExplicitHeight = 50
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
  object OpenDatabaseDialog: TFileOpenDialog
    DefaultExtension = 'fdb'
    FavoriteLinks = <>
    FileTypes = <
      item
        DisplayName = 'Firebird databases (*.fdb)'
        FileMask = '*.fdb'
      end>
    Options = [fdoStrictFileTypes, fdoForceFileSystem, fdoPathMustExist, fdoFileMustExist]
    Title = 'Select Firebird database'
    Left = 144
    Top = 40
  end
end
