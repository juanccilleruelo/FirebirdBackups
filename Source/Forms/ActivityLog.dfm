object ActivityLogForm: TActivityLogForm
  Caption = 'Registro de actividad'
  ClientHeight = 540
  ClientWidth = 960
  Color = clBtnFace
  Constraints.MinHeight = 360
  Constraints.MinWidth = 640
  DoubleBuffered = True
  Font.Charset = DEFAULT_CHARSET
  Font.Color = clWindowText
  Font.Height = -12
  Font.Name = 'Segoe UI'
  Font.Style = []
  Position = poMainFormCenter
  OnClose = ActivityLogFormClose
  OnHide = ActivityLogFormHide
  OnShow = ActivityLogFormShow
  TextHeight = 15
  object ListPanel: TPanel
    Left = 0
    Top = 0
    Width = 960
    Height = 370
    Align = alClient
    BevelOuter = bvNone
    ParentBackground = False
    TabOrder = 0
    object ActivityListView: TListView
      Left = 0
      Top = 0
      Width = 960
      Height = 370
      Align = alClient
      Columns = <
        item
          Caption = 'Fecha y hora'
          Width = 145
        end
        item
          Caption = 'Base de datos'
          Width = 150
        end
        item
          Caption = 'Tarea'
          Width = 95
        end
        item
          Caption = 'Resultado'
          Width = 95
        end
        item
          Caption = 'Mensaje'
          Width = 430
        end>
      GridLines = True
      HideSelection = False
      MultiSelect = False
      ReadOnly = True
      RowSelect = True
      TabOrder = 0
      ViewStyle = vsReport
      OnCustomDrawItem = ActivityListViewCustomDrawItem
      OnCustomDrawSubItem = ActivityListViewCustomDrawSubItem
      OnSelectItem = ActivityListViewSelectItem
    end
  end
  object DetailPanel: TPanel
    Left = 0
    Top = 370
    Width = 960
    Height = 170
    Align = alBottom
    BevelOuter = bvNone
    ParentBackground = False
    TabOrder = 1
    object DetailLabel: TLabel
      Left = 8
      Top = 8
      Width = 944
      Height = 18
      Caption = 'Detalle del registro seleccionado'
      Font.Charset = DEFAULT_CHARSET
      Font.Color = clWindowText
      Font.Height = -12
      Font.Name = 'Segoe UI'
      Font.Style = [fsBold]
      ParentFont = False
    end
    object DetailMemo: TMemo
      Left = 8
      Top = 30
      Width = 944
      Height = 96
      Anchors = [akLeft, akTop, akRight, akBottom]
      ReadOnly = True
      ScrollBars = ssBoth
      TabOrder = 0
    end
    object CloseButton: TButton
      Left = 868
      Top = 136
      Width = 84
      Height = 27
      Anchors = [akRight, akBottom]
      Caption = 'Cerrar'
      TabOrder = 1
      OnClick = CloseButtonClick
    end
  end
  object RefreshTimer: TTimer
    Enabled = False
    Interval = 2000
    OnTimer = RefreshTimerTimer
    Left = 24
    Top = 24
  end
end
