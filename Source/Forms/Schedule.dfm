object ScheduleForm: TScheduleForm
  BorderIcons = [biSystemMenu]
  BorderStyle = bsDialog
  Caption = 'Editar programaci'#243'n'
  ClientHeight = 165
  ClientWidth = 460
  Color = clBtnFace
  Font.Charset = DEFAULT_CHARSET
  Font.Color = clWindowText
  Font.Height = -12
  Font.Name = 'Segoe UI'
  Font.Style = []
  Position = poOwnerFormCenter
  TextHeight = 15
  object DatabaseLabel: TLabel
    Left = 20
    Top = 20
    Width = 420
    Height = 20
    AutoSize = False
    Caption = 'Base de datos:'
    EllipsisPosition = epEndEllipsis
    Font.Charset = DEFAULT_CHARSET
    Font.Color = clWindowText
    Font.Height = -13
    Font.Name = 'Segoe UI'
    Font.Style = [fsBold]
    ParentFont = False
  end
  object PendingLabel: TLabel
    Left = 20
    Top = 54
    Width = 420
    Height = 40
    AutoSize = False
    Caption = 'Pendiente de implementar en la siguiente fase.'
    WordWrap = True
  end
  object AcceptButton: TButton
    Left = 280
    Top = 120
    Width = 75
    Height = 25
    Caption = 'Aceptar'
    Default = True
    ModalResult = 1
    TabOrder = 0
  end
  object CancelButton: TButton
    Left = 365
    Top = 120
    Width = 75
    Height = 25
    Caption = 'Cancelar'
    Cancel = True
    ModalResult = 2
    TabOrder = 1
  end
end
