object ToolPathsForm: TToolPathsForm
  BorderIcons = [biSystemMenu]
  BorderStyle = bsDialog
  Caption = 'Rutas de herramientas'
  ClientHeight = 320
  ClientWidth = 660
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
    Width = 620
    Height = 32
    AutoSize = False
    Caption =
      'Las rutas se detectan autom'#225'ticamente a partir de la instalaci'#243'n de ' +
      'Firebird. Si deja una ruta vac'#237'a o pulsa Restaurar autom'#225'tico, se usar'#225' ' +
      'la detecci'#243'n autom'#225'tica.'
    WordWrap = True
  end
  object GbakPathLabel: TLabel
    Left = 20
    Top = 62
    Width = 200
    Height = 15
    Caption = 'gbak.exe:'
  end
  object GbakPathEdit: TEdit
    Left = 20
    Top = 82
    Width = 520
    Height = 23
    TabOrder = 0
  end
  object GbakBrowseButton: TButton
    Left = 550
    Top = 80
    Width = 90
    Height = 27
    Caption = 'Examinar...'
    TabOrder = 1
    OnClick = GbakBrowseButtonClick
  end
  object NbackupPathLabel: TLabel
    Left = 20
    Top = 122
    Width = 200
    Height = 15
    Caption = 'nbackup.exe:'
  end
  object NbackupPathEdit: TEdit
    Left = 20
    Top = 142
    Width = 520
    Height = 23
    TabOrder = 2
  end
  object NbackupBrowseButton: TButton
    Left = 550
    Top = 140
    Width = 90
    Height = 27
    Caption = 'Examinar...'
    TabOrder = 3
    OnClick = NbackupBrowseButtonClick
  end
  object IsqlPathLabel: TLabel
    Left = 20
    Top = 182
    Width = 200
    Height = 15
    Caption = 'isql.exe:'
  end
  object IsqlPathEdit: TEdit
    Left = 20
    Top = 202
    Width = 520
    Height = 23
    TabOrder = 4
  end
  object IsqlBrowseButton: TButton
    Left = 550
    Top = 200
    Width = 90
    Height = 27
    Caption = 'Examinar...'
    TabOrder = 5
    OnClick = IsqlBrowseButtonClick
  end
  object RestoreDefaultsButton: TButton
    Left = 20
    Top = 244
    Width = 200
    Height = 27
    Caption = 'Restaurar autom'#225'tico'
    TabOrder = 6
    OnClick = RestoreDefaultsButtonClick
  end
  object AcceptButton: TButton
    Left = 460
    Top = 282
    Width = 90
    Height = 28
    Caption = 'Aceptar'
    Default = True
    TabOrder = 7
    OnClick = AcceptButtonClick
  end
  object CancelButton: TButton
    Left = 560
    Top = 282
    Width = 90
    Height = 28
    Cancel = True
    Caption = 'Cancelar'
    ModalResult = 2
    TabOrder = 8
  end
  object ToolPathDialog: TOpenDialog
    Filter =
      'Ejecutables (*.exe)|*.exe|Todos los archivos (*.*)|*.*'
    Options = [ofHideReadOnly, ofFileMustExist, ofEnableSizing]
    Left = 600
    Top = 248
  end
end
