object Form1: TForm1
  Left = 0
  Top = 0
  Caption = 'Explorer - UDP Kulmann UWC-CAN / CAN-OPEN GATEWAY'
  ClientHeight = 677
  ClientWidth = 752
  Color = clBtnFace
  Font.Charset = DEFAULT_CHARSET
  Font.Color = clWindowText
  Font.Height = -12
  Font.Name = 'Segoe UI'
  Font.Style = []
  OnCreate = FormCreate
  OnDestroy = FormDestroy
  TextHeight = 15
  object MemoLog: TMemo
    Left = 0
    Top = 428
    Width = 752
    Height = 249
    Align = alBottom
    ScrollBars = ssVertical
    TabOrder = 0
  end
  object GroupBox1: TGroupBox
    Left = 0
    Top = 0
    Width = 752
    Height = 106
    Align = alTop
    Caption = 'Parametri connessione'
    TabOrder = 1
    object lblStatus: TLabel
      Left = 327
      Top = 77
      Width = 32
      Height = 15
      Caption = 'Status'
    end
    object Label3: TLabel
      Left = 6
      Top = 21
      Width = 28
      Height = 15
      Caption = 'Host:'
    end
    object Label4: TLabel
      Left = 148
      Top = 21
      Width = 25
      Height = 15
      Caption = 'Port:'
    end
    object Label10: TLabel
      Left = 265
      Top = 21
      Width = 58
      Height = 15
      Caption = 'Protocollo:'
    end
    object Label2: TLabel
      Left = 7
      Top = 49
      Width = 76
      Height = 15
      Caption = 'Num. tentativi'
    end
    object LblNumrichieste: TLabel
      Left = 175
      Top = 49
      Width = 77
      Height = 15
      Caption = 'Num. richieste'
    end
    object Label1: TLabel
      Left = 367
      Top = 49
      Width = 93
      Height = 15
      Caption = 'Receive TimeOut:'
    end
    object btnConnect: TButton
      Left = 9
      Top = 73
      Width = 75
      Height = 25
      Caption = 'Connect'
      TabOrder = 6
      OnClick = btnConnectClick
    end
    object btnDisconnect: TButton
      Left = 142
      Top = 74
      Width = 75
      Height = 25
      Caption = 'Disconnect'
      Enabled = False
      TabOrder = 7
      OnClick = btnDisconnectClick
    end
    object edtGatewayIP: TEdit
      Left = 40
      Top = 17
      Width = 102
      Height = 23
      TabOrder = 0
      Text = '172.17.30.51'
    end
    object EditPort: TEdit
      Left = 188
      Top = 17
      Width = 66
      Height = 23
      TabOrder = 1
      Text = '58473'
    end
    object CbTipoProtocollo: TComboBox
      Left = 334
      Top = 17
      Width = 145
      Height = 23
      Font.Charset = DEFAULT_CHARSET
      Font.Color = clWindowText
      Font.Height = -12
      Font.Name = 'Segoe UI'
      Font.Style = [fsBold]
      ItemIndex = 1
      ParentFont = False
      TabOrder = 2
      Text = 'Uwc-can'
      OnChange = CbTipoProtocolloChange
      Items.Strings = (
        'Can-open'
        'Uwc-can')
    end
    object EditRetry: TEdit
      Left = 90
      Top = 45
      Width = 69
      Height = 23
      TabOrder = 3
      Text = '3'
    end
    object edtNumRequests: TEdit
      Left = 258
      Top = 45
      Width = 65
      Height = 23
      TabOrder = 4
      Text = '100'
    end
    object EditReceiveTimeOut: TEdit
      Left = 473
      Top = 45
      Width = 58
      Height = 23
      TabOrder = 5
      Text = '300'
    end
  end
  object Panel1: TPanel
    Left = 0
    Top = 173
    Width = 752
    Height = 171
    Align = alClient
    Caption = 'Panel1'
    TabOrder = 2
    object StringGrid1: TStringGrid
      Left = 1
      Top = 1
      Width = 750
      Height = 169
      Align = alClient
      ColCount = 6
      FixedCols = 0
      RowCount = 2
      Options = [goFixedVertLine, goFixedHorzLine, goVertLine, goHorzLine, goRangeSelect, goColSizing, goEditing, goTabs, goFixedRowDefAlign]
      TabOrder = 0
      ColWidths = (
        64
        64
        84
        83
        79
        64)
    end
  end
  object Panel2: TPanel
    Left = 0
    Top = 344
    Width = 752
    Height = 84
    Align = alBottom
    BevelOuter = bvNone
    TabOrder = 3
    object lblCompleted: TLabel
      Left = 8
      Top = 55
      Width = 59
      Height = 15
      Caption = 'Completed'
    end
    object btnClear: TButton
      Left = 604
      Top = 54
      Width = 75
      Height = 25
      Caption = 'Clear log'
      TabOrder = 0
      OnClick = btnClearClick
    end
    object ProgressBar1: TProgressBar
      Left = 73
      Top = 55
      Width = 517
      Height = 17
      TabOrder = 1
    end
    object GroupBox2: TGroupBox
      Left = 1
      Top = 1
      Width = 395
      Height = 50
      Caption = 'Asincrone'
      TabOrder = 2
      object BtnWriteTask: TButton
        Left = 106
        Top = 18
        Width = 75
        Height = 25
        Caption = 'Write Task'
        TabOrder = 0
        OnClick = BtnWriteTaskClick
      end
      object BtnWriteTaskRange: TButton
        Left = 187
        Top = 18
        Width = 110
        Height = 25
        Caption = 'Write range Task '
        TabOrder = 1
        OnClick = BtnWriteTaskRangeClick
      end
      object BtnReadTask: TButton
        Left = 8
        Top = 18
        Width = 88
        Height = 25
        Caption = 'Read Task'
        TabOrder = 2
        OnClick = Button1Click
      end
    end
    object GroupBox3: TGroupBox
      Left = 402
      Top = 1
      Width = 338
      Height = 51
      Caption = 'Sincrone'
      TabOrder = 3
      object btnReadSync: TButton
        Left = 7
        Top = 18
        Width = 104
        Height = 25
        Caption = 'Read N Sync'
        TabOrder = 0
        OnClick = btnReadSyncClick
      end
      object btnWriteSync: TButton
        Left = 117
        Top = 18
        Width = 92
        Height = 25
        Caption = 'Write Sync'
        TabOrder = 1
        OnClick = btnWriteSyncClick
      end
      object BtnWriteRangeSync: TButton
        Left = 226
        Top = 18
        Width = 92
        Height = 25
        Caption = 'Write range Sync'
        TabOrder = 2
        OnClick = BtnWriteRangeSyncClick
      end
    end
  end
  object Panel4: TPanel
    Left = 0
    Top = 106
    Width = 752
    Height = 67
    Align = alTop
    BevelOuter = bvNone
    TabOrder = 4
    object Label8: TLabel
      Left = 6
      Top = 5
      Width = 116
      Height = 15
      Caption = 'Inserire Valori in HEX'
      Font.Charset = DEFAULT_CHARSET
      Font.Color = clRed
      Font.Height = -12
      Font.Name = 'Segoe UI'
      Font.Style = [fsBold]
      ParentFont = False
    end
    object Label9: TLabel
      Left = 12
      Top = 38
      Width = 74
      Height = 15
      Caption = 'Value to write:'
    end
    object Label5: TLabel
      Left = 134
      Top = 9
      Width = 69
      Height = 15
      Caption = 'Righe griglia:'
    end
    object SpinEdit1: TSpinEdit
      Left = 215
      Top = 6
      Width = 61
      Height = 24
      MaxValue = 100
      MinValue = 1
      TabOrder = 0
      Value = 1
      OnChange = SpinEdit1Change
    end
    object CheckBoxStringa: TCheckBox
      Left = 106
      Top = 38
      Width = 97
      Height = 17
      Caption = 'Stringa'
      TabOrder = 1
    end
    object edtData: TEdit
      Left = 183
      Top = 36
      Width = 526
      Height = 23
      TabOrder = 2
    end
    object btnLoadCSV: TButton
      Left = 297
      Top = 5
      Width = 75
      Height = 25
      Caption = 'Carica CSV'
      TabOrder = 3
      OnClick = btnLoadCSVClick
    end
    object BtnSaveToCSV: TButton
      Left = 393
      Top = 5
      Width = 75
      Height = 25
      Caption = 'Save to CSV'
      TabOrder = 4
      OnClick = BtnSaveToCSVClick
    end
    object btnClearString: TButton
      Left = 497
      Top = 6
      Width = 75
      Height = 25
      Caption = 'Pulisci griglia'
      TabOrder = 5
      OnClick = btnClearStringClick
    end
  end
end
