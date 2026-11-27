unit Unit1;

interface

uses
  Winapi.Windows, Winapi.Messages, System.SysUtils, System.Variants, System.Classes, Vcl.Graphics,
  Vcl.Controls, Vcl.Forms, Vcl.Dialogs, Vcl.StdCtrls, SormaLabelOnChange, IdBaseComponent, IdComponent, IdUDPBase,
  IdUDPClient, GetewayKullmann, Vcl.ComCtrls,System.Diagnostics, Vcl.ExtCtrls, idglobal
  ,system.math, Vcl.Grids, Vcl.Samples.Spin
  ,system.IOUtils;

type
  TForm1 = class(TForm)
    MemoLog: TMemo;
    GroupBox1: TGroupBox;
    btnConnect: TButton;
    btnDisconnect: TButton;
    lblStatus: TLabel;
    Label3: TLabel;
    edtGatewayIP: TEdit;
    Label4: TLabel;
    EditPort: TEdit;
    Label10: TLabel;
    CbTipoProtocollo: TComboBox;
    Label2: TLabel;
    EditRetry: TEdit;
    LblNumrichieste: TLabel;
    edtNumRequests: TEdit;
    Label1: TLabel;
    EditReceiveTimeOut: TEdit;
    Panel1: TPanel;
    Panel2: TPanel;
    btnClear: TButton;
    ProgressBar1: TProgressBar;
    lblCompleted: TLabel;
    StringGrid1: TStringGrid;
    Panel4: TPanel;
    Label8: TLabel;
    Label9: TLabel;
    Label5: TLabel;
    SpinEdit1: TSpinEdit;
    CheckBoxStringa: TCheckBox;
    edtData: TEdit;
    btnLoadCSV: TButton;
    BtnSaveToCSV: TButton;
    btnClearString: TButton;
    GroupBox2: TGroupBox;
    BtnWriteTask: TButton;
    BtnWriteTaskRange: TButton;
    BtnReadTask: TButton;
    GroupBox3: TGroupBox;
    btnReadSync: TButton;
    btnWriteSync: TButton;
    BtnWriteRangeSync: TButton;
    procedure FormCreate(Sender: TObject);
    procedure FormDestroy(Sender: TObject);
    procedure btnConnectClick(Sender: TObject);
    procedure btnDisconnectClick(Sender: TObject);
    procedure btnClearClick(Sender: TObject);
    procedure btnReadSyncClick(Sender: TObject);
    procedure btnWriteSyncClick(Sender: TObject);
    procedure SpinEdit1Change(Sender: TObject);
    procedure CbTipoProtocolloChange(Sender: TObject);
    procedure btnClearStringClick(Sender: TObject);
    procedure BtnWriteTaskClick(Sender: TObject);
    procedure BtnSaveToCSVClick(Sender: TObject);
    procedure btnLoadCSVClick(Sender: TObject);
    procedure BtnWriteRangeSyncClick(Sender: TObject);
    procedure BtnWriteTaskRangeClick(Sender: TObject);
    procedure Button1Click(Sender: TObject);
  private
    { Private declarations }
    FRichiesteCompletate: Integer;
    FRichiesteTotali: Integer;
    FStopwatch: TStopwatch;
    FSuccessCount: Integer;
    FErrorCount: Integer;

    FGateway: TGetewayKullmann;
    procedure Log(const Msg: string);
    procedure AbilitaComponenti ( AAbilita : boolean);
    procedure AzzeraContatori;
    procedure UpdateProgress;
    procedure GatewayOnError(Sender: TObject; const Msg: string);
    procedure GatewayDataReceived ( const Data: TBytes; Status: Byte);
    procedure GatewayOnLog(Sender: TObject; const Msg: string);

    procedure OnReadTaskComplete (Success: Boolean; Status: Byte; const Data: TArray<Byte>);

    procedure OnWriteTaskComplete (Success: Boolean; Status: Byte; const Data: TArray<Byte>);

  public
    { Public declarations }
  end;

var
  Form1: TForm1;

implementation

{$R *.dfm}

{ TForm1 }

procedure TForm1.AbilitaComponenti(AAbilita: boolean);
begin
   edtGatewayIP.Enabled := AAbilita;
   EditPort.Enabled := AAbilita;
   EditReceiveTimeOut.Enabled := AAbilita;
   EditRetry.Enabled := AAbilita;
//   edtNumRequests.Enabled := AAbilita;
   CbTipoProtocollo.Enabled := AAbilita;
end;

procedure TForm1.AzzeraContatori;
begin
  FRichiesteCompletate := 0;
  FRichiesteTotali := 0;
  FSuccessCount := 0;
  FErrorCount := 0;
  ProgressBar1.Position := 0;
  lblCompleted.Caption := '0 / 0';
end;

procedure TForm1.btnClearClick(Sender: TObject);
begin
  memoLog.Clear;
  AzzeraContatori;
end;

procedure TForm1.btnClearStringClick(Sender: TObject);
var
  i ,j : integer;
begin
  for i := 1 to StringGrid1.RowCount  do
    for j := 0 to StringGrid1.ColCount  do
      StringGrid1.Cells[j,i] := string.Empty;
end;

procedure TForm1.btnConnectClick(Sender: TObject);
begin
  if edtGatewayIP.Text = string.Empty then
  begin
    ShowMessage('Inserire host');
    exit;
  end;
  if EditPort.Text = string.Empty then
  begin
    ShowMessage('Inserire porta');
    exit;
  end;

  try
    FGateway.Host := edtGatewayIP.Text;
    FGateway.Port := strtoint(EditPort.Text);
    if CbTipoProtocollo.ItemIndex = 1 then
      FGateway.ProtocolMode := pmUWCCAN
    else
      FGateway.ProtocolMode := pmCANOpen;

    FGateway.ReceiveTimeOut := strtoint(EditReceiveTimeOut.Text);
    FGateway.MaxRetries := strtoint(EditRetry.Text);
    FGateway.OnError := GatewayOnError;
    FGateway.OnLog := GatewayOnLog;
    FGateway.Connect;
    Log('Connesso a ' + FGateway.Host + ':' + IntToStr(FGateway.Port));

    btnConnect.Enabled := False;
    btnDisconnect.Enabled := True;
    AbilitaComponenti(false);

    lblStatus.Caption := 'Stato: Connesso';
    lblStatus.Font.Color := clGreen;
  except
    on E: Exception do
    begin
      ShowMessage('Errore connessione: ' + E.Message);
      Log('ERRORE: ' + E.Message);
    end;
  end;
end;

procedure TForm1.btnDisconnectClick(Sender: TObject);
begin
  FGateway.Disconnect;
  Log('✓ Disconnesso');

  btnConnect.Enabled := True;
  btnDisconnect.Enabled := False;
  AbilitaComponenti(true);
  lblStatus.Caption := 'Stato: Disconnesso';
  lblStatus.Font.Color := clRed;
end;

procedure TForm1.btnLoadCSVClick(Sender: TObject);
var
  SlCSV : tstringlist;
  riga, colonna : integer;
  S , appo : string;
  NomeFile : String;
begin
  if CbTipoProtocollo.ItemIndex = 1 then
    NomeFile := ExtractFilePath(paramstr(0))+'ValoriGrigliaUWC.csv'
  else
    NomeFile := ExtractFilePath(paramstr(0))+'ValoriGrigliaCAN.csv';

  if not TFile.Exists(NomeFile) then
  begin
    ShowMessage('File ValoriGriglia*.csv inesistente!' );
    exit;
  end;
  SlCSV := TStringList.Create;
  try
    SlCSV.LoadFromFile(NomeFile);
    btnClear.Click;
    StringGrid1.RowCount := SlCSV.Count + 1;
    SpinEdit1.Value := SlCSV.count;
    for riga := 0 to SlCSV.Count -1 do
    begin
      S := SlCSV[riga];
      for colonna := 0 to StringGrid1.ColCount -1 do
      begin
        appo := copy(s,1, pos(';', s)-1);
        StringGrid1.Cells[colonna ,riga+1] := appo;
        s := copy (s , pos(';', s)+1, length(s));
      end;
      SlCSV.Add(s);
    end;

  finally
    SlCSV.Free;
  end;

end;

procedure TForm1.btnReadSyncClick(Sender: TObject);
var
  i,j: Integer;
  NumRequests: Integer;
  Data: TBytes;
  Status: Byte;
  Success: Boolean;
//  LNodeId , LMux, LOffset: byte;
begin
  //  n RICHIESTE SINCRONE SEQUENZIALI
  if not FGateway.Active then
  begin
    ShowMessage('Connetti prima il gateway!');
    Exit;
  end;

  if StringGrid1.Cells[0,1] = string.empty then
  begin
    ShowMessage('Inserisci riga/righe!');
    Exit;
  end;

  NumRequests := StrToIntDef(edtNumRequests.Text, 100);

  AzzeraContatori;
  FRichiesteTotali := NumRequests* (StringGrid1.RowCount - 1) ;
  ProgressBar1.Max := NumRequests * (StringGrid1.RowCount - 1);

  Log('═══════════════════════════════════════════════════════════');
  Log(Format('INIZIO TEST SINCRONO: %d richieste sequenziali', [FRichiesteTotali]));
  Log('═══════════════════════════════════════════════════════════');

  btnReadTask.Enabled := False;
  btnReadSync.Enabled := False;

  FStopwatch := TStopwatch.StartNew;

  // ═══════════════════════════════════════════════════════════════
  // UNA SOLA CONNESSIONE - Invio sequenziale
  // Ogni richiesta attende la risposta prima di inviare la successiva
  // ═══════════════════════════════════════════════════════════════
  for i := 0 to NumRequests - 1 do
  begin
    Data := nil;     // azzera array byte
    Status := 0;     // stato neutro
    for j := 1 to StringGrid1.RowCount - 1  do
    begin
      if CbTipoProtocollo.ItemIndex = 1  then // UWC-Can
      begin
        log(format('%d%d%d%d%d%d' , [
                   strtoint('$'+ StringGrid1.Cells[0,j]) , // node id
           strtoint('$'+ StringGrid1.Cells[1,j]) , // mux
           strtoint('$'+ StringGrid1.Cells[2,j]) , // offset
           strtoint('$'+ StringGrid1.Cells[3,j]) , // channelStart
           strtoint('$'+ StringGrid1.Cells[4,j]) , // channelEnd
           strtoint('$'+ StringGrid1.Cells[5,j])  // dataSize
        ]));
        Success :=  FGateway.UWCCANReadRangeSync(
           strtoint('$'+ StringGrid1.Cells[0,j]) , // node id
           strtoint('$'+ StringGrid1.Cells[1,j]) , // mux
           strtoint('$'+ StringGrid1.Cells[2,j]) , // offset
           strtoint('$'+ StringGrid1.Cells[3,j]) , // channelStart
           strtoint('$'+ StringGrid1.Cells[4,j]) , // channelEnd
           strtoint('$'+ StringGrid1.Cells[5,j]) , // dataSize
            data,
            status
            )
{      Success :=  FGateway.UWCCANReadSync(
         strtoint('$'+ StringGrid1.Cells[0,j]) , // node id
         strtoint('$'+ StringGrid1.Cells[1,j]) , // mux
         strtoint('$'+ StringGrid1.Cells[2,j]) , // offset
         strtoint('$'+ StringGrid1.Cells[3,j]) , // channel
         strtoint('$'+ StringGrid1.Cells[5,j]) , // dataSize
          data,
          status
          )
          }
      end
      else
      begin
{       log(format('%d%d%d%d%d%d%d' , [
                   strtoint('$'+ StringGrid1.Cells[0,j]) , // node id
           strtoint('$'+ StringGrid1.Cells[1,j]) , // index
           strtoint('$'+ StringGrid1.Cells[2,j]) , // subindex
           strtoint('$'+ StringGrid1.Cells[3,j]) , // subindex
           strtoint('$'+ StringGrid1.Cells[4,j]) , // dataSize
            data,
            status

        ]));
 }
       log(format('%d%d%d%d%d' , [
                   strtoint('$'+ StringGrid1.Cells[0,j]),  // node id
                   strtoint('$'+ StringGrid1.Cells[1,j]),  // index
                   strtoint('$'+ StringGrid1.Cells[2,j]) , // subindex
                   strtoint('$'+ StringGrid1.Cells[3,j]),  // subindex
                   strtoint('$'+ StringGrid1.Cells[4,j])  // dataSize


        ]));

        Success :=  FGateway.CANOpenReadRangeSync(
         strtoint('$'+ StringGrid1.Cells[0,j]) , // node id
         strtoint('$'+ StringGrid1.Cells[1,j]) , // index
         strtoint('$'+ StringGrid1.Cells[2,j]) , // subindex
         strtoint('$'+ StringGrid1.Cells[3,j]) , // subindex
         strtoint('$'+ StringGrid1.Cells[4,j]) , // dataSize
          data,
          status
          )  ;
       {
      Success :=  FGateway.CANOpenReadSync(
         strtoint('$'+ StringGrid1.Cells[0,j]) , // node id
         strtoint('$'+ StringGrid1.Cells[1,j]) , // index
         strtoint('$'+ StringGrid1.Cells[2,j]) , // subindex
         strtoint('$'+ StringGrid1.Cells[4,j]) , // dataSize
          data,
          status
          )  ;
       }

      end;
      Inc(FRichiesteCompletate);

      if Success then
      begin
        Inc(FSuccessCount);
      //      if (i mod 10 = 0) or (i < 5) then
          Log(Format('  ✓ Richiesta #%d completata - Status: 0x%s',
            [i, IntToHex(Status, 2)]));
         GatewayDataReceived (data, Status ) ;
      end
      else
      begin
        Inc(FErrorCount);
        Log(Format('  ✗ Richiesta #%d ERRORE - Status: 0x%s',
          [i, IntToHex(Status, 2)]));
      end;

      UpdateProgress;

    end;
      (*
    if CbTipoProtocollo.ItemIndex = 1  then // UWC-Can
      Success :=  FGateway.UWCCANReadSync(
         strtoint('$'+ edtNodeId.Text) , // node id
         strtoint('$'+ edtMux.Text) , // mux
         strtoint('$'+edtOffSet.Text) , // offeset
         strtoint('$'+edtChannel.Text) , // channel
         strtoint('$'+edtDataSize.Text) , // dataSize
          data,
          status
          )
    else
      Success :=  FGateway.CANOpenReadSync(
         strtoint('$'+ edtNodeId.Text) , // node id
         strtoint('$'+ EdtIndex.Text) , // index
         strtoint('$'+edtChannel.Text) , // channel
         strtoint('$'+edtDataSize.Text) , // dataSize
          data,
          status
          )  ;


    Inc(FRichiesteCompletate);

    if Success then
    begin
      Inc(FSuccessCount);
//      if (i mod 10 = 0) or (i < 5) then
        Log(Format('  ✓ Richiesta #%d completata - Status: 0x%s',
          [i, IntToHex(Status, 2)]));
       GatewayDataReceived (data, Status ) ;
    end
    else
    begin
      Inc(FErrorCount);
      Log(Format('  ✗ Richiesta #%d ERRORE - Status: 0x%s',
        [i, IntToHex(Status, 2)]));
    end;

    UpdateProgress;

      *)
  end;
  FStopwatch.Stop;

  Log('═══════════════════════════════════════════════════════════');
  Log(Format('TEST COMPLETATO in %d ms', [FStopwatch.ElapsedMilliseconds]));
  Log(Format('Successi: %d | Errori: %d | Totale: %d',
    [FSuccessCount, FErrorCount, FRichiesteTotali]));
  Log(Format('Velocità media: %.2f richieste/secondo',
    [FRichiesteTotali / (FStopwatch.ElapsedMilliseconds / 1000)]));
  Log('═══════════════════════════════════════════════════════════');

  btnReadTask.Enabled := True;
  btnReadSync.Enabled := True;
end;

procedure TForm1.BtnSaveToCSVClick(Sender: TObject);
var
  SlCSV : tstringlist;
  riga, colonna : integer;
  S : string;
begin
  SlCSV := TStringList.Create;
  try
    for riga := 2 to StringGrid1.RowCount  do
    begin
      S := string.empty;
      for colonna := 1 to StringGrid1.ColCount do
        s := s + StringGrid1.Cells[colonna-1 ,riga-1] + ';';
      SlCSV.Add(s);
    end;
    if CbTipoProtocollo.ItemIndex = 1 then
      SlCSV.SaveToFile(ExtractFilePath(paramstr(0))+'ValoriGrigliaUWC.csv')
    else
      SlCSV.SaveToFile(ExtractFilePath(paramstr(0))+'ValoriGrigliaCAN.csv');
    ShowMessage('File ValoriGriglia.csv creato correttamente' );
  finally
    SlCSV.Free;
  end;
end;

procedure TForm1.btnWriteSyncClick(Sender: TObject);
var
  i: Integer;
  Datas: tbytes;
  Status: Byte;
  Success: Boolean;
  Value : cardinal;
begin
  if not FGateway.Active then
  begin
    ShowMessage('Connetti prima il gateway!');
    Exit;
  end;

  if StringGrid1.Cells[0,1] = string.empty then
  begin
    ShowMessage('Inserisci riga!');
    Exit;
  end;

  if not CheckBoxStringa.Checked then
  begin
    value := StrToIntDef(edtData.Text, 0) ;
    if CbTipoProtocollo.ItemIndex = 1  then  // UWC CAN
//      datas :=  IntToArrayOfBytes(value, STRTOINT( StringGrid1.Cells[4,1]), true)
      datas :=  ValueToByteArray(value, STRTOINT( StringGrid1.Cells[4,1]), TRUE)
    else
//      datas :=  IntToArrayOfBytes(value, STRTOINT( StringGrid1.Cells[3,1]), FALSE);
////// 03/12/25      datas :=  ValueToByteArray(value, STRTOINT( StringGrid1.Cells[3,1]), FALSE);
      datas :=  ValueToByteArray(value, STRTOINT( StringGrid1.Cells[3,1]), TRUE);
  end
  else
  begin
    if CbTipoProtocollo.ItemIndex = 1  then  // UWC CAN
    begin
      datas :=  TEncoding.UTF8.GetBytes(edtData.Text);
//      ReverseBytes(datas);
    end
    else
    BEGIN
      datas :=  TEncoding.UTF8.GetBytes(edtData.Text);
//      ReverseBytes(datas);
    END;

  end;
  FOR I := 0 TO High(Datas) do
    MemoLog.Lines.Add(Format('Bytes: %.2x', [Datas[i]] ));
{
 // Estrae i 4 byte in ordine MSB first
  Datas[0] := (Value shr 24) and $FF; // Byte più significativo
  Datas[1] := (Value shr 16) and $FF;
  Datas[2] := (Value shr 8)  and $FF;
  Datas[3] := Value and $FF;          // Byte meno significativo

 // Esempio di output (in formato esadecimale)
  MemoLog.Lines.Add(Format('Bytes: %.2x %.2x %.2x %.2x', [Datas[0], Datas[1], Datas[2], Datas[3]]));
 }

  AzzeraContatori;
  FRichiesteTotali := 1;
  ProgressBar1.Max := 1;

  SpinEdit1.Value := 1;
//  SpinEdit1.Enabled := false;

  Log('═══════════════════════════════════════════════════════════');
  Log('INIZIO SCRITTURA SINCRONO');


  btnWriteSync.Enabled := False;
  btnReadSync.Enabled := False;

  FStopwatch := TStopwatch.StartNew;

  if CbTipoProtocollo.ItemIndex = 1  then // UWC-Can
  Success :=  FGateway.UWCCANWriteSync(
         strtoint('$'+ StringGrid1.Cells[0,1]) , // node id
         strtoint('$'+ StringGrid1.Cells[1,1]) , // mux
         strtoint('$'+ StringGrid1.Cells[2,1]) , // offeset
         strtoint('$'+ StringGrid1.Cells[3,1]) , // channel
         strtoint('$'+ StringGrid1.Cells[5,1]) , // dataSize
          datas,
          status
          )
    else
      Success :=  FGateway.CANOpenWriteSync(
         strtoint('$'+ StringGrid1.Cells[0,1]) , // node id
         strtoint('$'+ StringGrid1.Cells[1,1]) , // index
         strtoint('$'+ StringGrid1.Cells[2,1]) , // channel
         strtoint('$'+ StringGrid1.Cells[4,1]) , // dataSize
          datas,
          status
          )  ;

  FStopwatch.Stop;
  Inc(FRichiesteCompletate);


  if Success then
  begin
    Inc(FSuccessCount);
//      if (i mod 10 = 0) or (i < 5) then
      Log(Format('  ✓ Richiesta completata - Status: 0x%s',
        [IntToHex(Status, 2)]));
    ////// GatewayDataReceived (datas, Status ) ;
  end
  else
  begin
    Inc(FErrorCount);
    Log(Format('  ✗ Richiesta ERRORE - Status: 0x%s',
      [IntToHex(Status, 2)]));
  end;

  UpdateProgress;

  Log('═══════════════════════════════════════════════════════════');
  Log(Format('TEST COMPLETATO in %d ms', [FStopwatch.ElapsedMilliseconds]));
  Log(Format('Successi: %d | Errori: %d | Totale: %d',
    [FSuccessCount, FErrorCount, FRichiesteTotali]));
  Log(Format('Velocità media: %.2f richieste/secondo',
    [FRichiesteTotali / (FStopwatch.ElapsedMilliseconds / 1000)]));
  Log('═══════════════════════════════════════════════════════════');

  btnWriteSync.Enabled := True;
  btnReadSync.Enabled := True;

end;

procedure TForm1.BtnWriteTaskClick(Sender: TObject);
var
  i: Integer;

//  Data: TBytes;
  Datas: tbytes;
  Value : cardinal;
begin
  //  WRITE ASINCRONA
  if not FGateway.Active then
  begin
    ShowMessage('Connetti prima il gateway!');
    Exit;
  end;

  if StringGrid1.Cells[0,1] = string.empty then
  begin
    ShowMessage('Inserisci riga');
    Exit;
  end;

  if not CheckBoxStringa.Checked then
  begin
    value := StrToIntDef(edtData.Text, 0) ;
    if CbTipoProtocollo.ItemIndex = 1  then  // UWC CAN
//      datas :=  IntToArrayOfBytes(value, STRTOINT( StringGrid1.Cells[4,1]), true)
      datas :=  ValueToByteArray(value, STRTOINT( StringGrid1.Cells[4,1]), TRUE)
    else
// 10/12/25     datas :=  ValueToByteArray(value, STRTOINT( StringGrid1.Cells[3,1]), FALSE);
      datas :=  ValueToByteArray(value, STRTOINT( StringGrid1.Cells[3,1]), true);
  end
  else
  begin
    if CbTipoProtocollo.ItemIndex = 1  then  // UWC CAN
    begin
      datas :=  TEncoding.UTF8.GetBytes(edtData.Text);
///////////      ReverseBytes(datas);
    end
    else
      datas :=  TEncoding.UTF8.GetBytes(edtData.Text);

  end;
  FOR I := 0 TO High(Datas) do
    MemoLog.Lines.Add(Format('Bytes: %.2x', [Datas[i]] ));


  AzzeraContatori;
  FRichiesteTotali := 1;
  ProgressBar1.Max := 1;

  Log('═══════════════════════════════════════════════════════════');
  Log('INIZIO write TASK ASINCRONO');
//  Log('═══════════════════════════════════════════════════════════');


  btnReadTask.Enabled := False;
  btnReadSync.Enabled := False;

  FStopwatch := TStopwatch.StartNew;

  if CbTipoProtocollo.ItemIndex = 1 then
    FGateway.UWCCANWriteTask(
     strtoint('$'+ StringGrid1.Cells[0,1] ) , // node id
     strtoint('$'+ StringGrid1.Cells[1,1]) , // mux
     strtoint('$'+ StringGrid1.Cells[2,1] ) , // offeset
     strtoint('$'+ StringGrid1.Cells[3,1] ) , // channel
     strtoint('$'+ StringGrid1.Cells[5,1]) , // dataSize
     datas,
     OnWriteTaskComplete
    )
  else
    FGateway.CANOpenWriteTask(
     strtoint('$'+ StringGrid1.Cells[0,1] ) , // node id
     strtoint('$'+ StringGrid1.Cells[1,1]) , // index
     strtoint('$'+ StringGrid1.Cells[2,1] ) , // subindex
     strtoint('$'+ StringGrid1.Cells[4,1]) , // dataSize
     datas,
     OnWriteTaskComplete
    );

  FStopwatch.Stop;


  Log(Format('TEST ATTIVATO in %d ms', [FStopwatch.ElapsedMilliseconds]));
  Log('═══════════════════════════════════════════════════════════');
{
  Log(Format('Velocità media: %.2f richieste/secondo',
    [FRichiesteTotali / (FStopwatch.ElapsedMilliseconds / 1000)]));
  Log('═══════════════════════════════════════════════════════════');
 }
  btnReadTask.Enabled := True;
  btnReadSync.Enabled := True;

end;

procedure TForm1.BtnWriteTaskRangeClick(Sender: TObject);
var
  i: Integer;

//  Data: TBytes;
  Datas: tbytes;
//  Value : cardinal;
begin
  //  WRITE ASINCRONA
  if not FGateway.Active then
  begin
    ShowMessage('Connetti prima il gateway!');
    Exit;
  end;

  if StringGrid1.Cells[0,1] = string.empty then
  begin
    ShowMessage('Inserisci riga');
    Exit;
  end;

  datas :=  TEncoding.UTF8.GetBytes(edtData.Text);

  FOR I := 0 TO High(Datas) do
    MemoLog.Lines.Add(Format('Bytes: %.2x', [Datas[i]] ));


  AzzeraContatori;
  FRichiesteTotali := 1;
  ProgressBar1.Max := 1;

  Log('═══════════════════════════════════════════════════════════');
  Log('INIZIO write TASK ASINCRONO');
//  Log('═══════════════════════════════════════════════════════════');


  btnReadTask.Enabled := False;
  btnReadSync.Enabled := False;

  FStopwatch := TStopwatch.StartNew;

  if CbTipoProtocollo.ItemIndex = 1 then
    FGateway.UWCCANWriteRangeTask(
     strtoint('$'+ StringGrid1.Cells[0,1] ) , // node id
     strtoint('$'+ StringGrid1.Cells[1,1]) , // mux
     strtoint('$'+ StringGrid1.Cells[2,1] ) , // offeset
     strtoint('$'+ StringGrid1.Cells[3,1] ) , // channel/subindex start
     strtoint('$'+ StringGrid1.Cells[4,1] ) , // channel/subindex end
     strtoint('$'+ StringGrid1.Cells[5,1]) , // dataSize
     datas,
     OnWriteTaskComplete
    )

    {
     if CbTipoProtocollo.ItemIndex = 1 then
    FGateway.UWCCANWriteRangeTask(
     strtoint('$'+ StringGrid1.Cells[0,1] ) , // node id
     strtoint('$'+ StringGrid1.Cells[1,1]) , // mux
     strtoint('$'+ StringGrid1.Cells[2,1] ) , // offeset
     strtoint('$'+ StringGrid1.Cells[3,1] ) , // channel/subindex start
     strtoint('$'+ StringGrid1.Cells[4,1] ) , // channel/subindex end
     strtoint('$'+ StringGrid1.Cells[5,1]) , // dataSize
     datas,
     procedure(Success: Boolean; Status: Byte; const RetData: TArray<Byte>)
      begin
        if Success then
          LogMessage('✓ Scrittura 32 byte su 8 subindex completata')
        else
          LogMessage(Format('✗ Scrittura fallita - Status: 0x%s',
            [IntToHex(Status, 2)]));
      end
    }




  else
    FGateway.CANOpenWriteRangeTask(
     strtoint('$'+ StringGrid1.Cells[0,1] ) , // node id
     strtoint('$'+ StringGrid1.Cells[1,1]) , // index
     strtoint('$'+ StringGrid1.Cells[2,1] ) , // subindex start
     strtoint('$'+ StringGrid1.Cells[3,1] ) , // subindex start
     strtoint('$'+ StringGrid1.Cells[4,1]) , // dataSize
     datas,
     OnWriteTaskComplete
    );

  FStopwatch.Stop;


  Log(Format('TEST ATTIVATO in %d ms', [FStopwatch.ElapsedMilliseconds]));
  Log('═══════════════════════════════════════════════════════════');
{
  Log(Format('Velocità media: %.2f richieste/secondo',
    [FRichiesteTotali / (FStopwatch.ElapsedMilliseconds / 1000)]));
  Log('═══════════════════════════════════════════════════════════');
 }
  btnReadTask.Enabled := True;
  btnReadSync.Enabled := True;

end;

procedure TForm1.Button1Click(Sender: TObject);
var
  i: Integer;
  NumRequests: Integer;
//  Data: TBytes;
begin
  //  n RICHIESTE ASINCRONE
  if not FGateway.Active then
  begin
    ShowMessage('Connetti prima il gateway!');
    Exit;
  end;

  if StringGrid1.Cells[0,1] = string.empty then
  begin
    ShowMessage('Inserisci riga/righe!');
    Exit;
  end;

  NumRequests := StringGrid1.RowCount - 1;

  AzzeraContatori;
  FRichiesteTotali := NumRequests;
  ProgressBar1.Max := NumRequests;

  Log('═══════════════════════════════════════════════════════════');
  Log(Format('INIZIO TEST TASK ASINCRONO: %d richieste task', [NumRequests]));
  Log('═══════════════════════════════════════════════════════════');

  btnReadTask.Enabled := False;
  btnReadSync.Enabled := False;

  FStopwatch := TStopwatch.StartNew;

//  for i := 0 to NumRequests - 1 do
  for I := 1 to StringGrid1.RowCount -1  do

  begin
    if CbTipoProtocollo.ItemIndex = 1 then
      FGateway.UWCCANReadRangeTask(
       strtoint('$'+ StringGrid1.Cells[0,i] ) , // node id
       strtoint('$'+ StringGrid1.Cells[1,i]) , // mux
       strtoint('$'+ StringGrid1.Cells[2,i] ) , // offeset
       strtoint('$'+ StringGrid1.Cells[3,i] ) , // channel start
       strtoint('$'+ StringGrid1.Cells[4,i] ) , // channel end
       strtoint('$'+ StringGrid1.Cells[5,i]) , // dataSize
       OnReadTaskComplete
      )
    else
      FGateway.CANOpenReadRangeTask(
       strtoint('$'+ StringGrid1.Cells[0,i] ) , // node id
       strtoint('$'+ StringGrid1.Cells[1,i]) , // index
       strtoint('$'+ StringGrid1.Cells[2,i] ) , // subindex start
       strtoint('$'+ StringGrid1.Cells[3,i] ) , // subindex end
       strtoint('$'+ StringGrid1.Cells[4,i]) , // dataSize
       OnReadTaskComplete
      )
  end;
  FStopwatch.Stop;

  Log('═══════════════════════════════════════════════════════════');
  Log(Format('task avviati  in %d ms', [FStopwatch.ElapsedMilliseconds]));
  Log('═══════════════════════════════════════════════════════════');

  btnReadTask.Enabled := True;
  btnReadSync.Enabled := True;
end;

procedure TForm1.BtnWriteRangeSyncClick(Sender: TObject);
var
  i: Integer;
  Datas: tbytes;
  Status: Byte;
  Success: Boolean;
//  Value : cardinal;
  SuccessCount: Integer;
begin
  if not FGateway.Active then
  begin
    ShowMessage('Connetti prima il gateway!');
    Exit;
  end;


  if StringGrid1.Cells[0,1] = string.empty then
  begin
    ShowMessage('Inserisci riga!');
    Exit;
  end;


  datas :=  TEncoding.UTF8.GetBytes(edtData.Text);

  FOR I := 0 TO High(Datas) do
    MemoLog.Lines.Add(Format('Bytes: %.2x', [Datas[i]] ));

  AzzeraContatori;
  FRichiesteTotali := 1;
  ProgressBar1.Max := 1;

  SpinEdit1.Value := 1;
//  SpinEdit1.Enabled := false;

  Log('═══════════════════════════════════════════════════════════');
  Log('INIZIO SCRITTURA SINCRONO');


  btnWriteSync.Enabled := False;
  btnReadSync.Enabled := False;

  FStopwatch := TStopwatch.StartNew;

  if CbTipoProtocollo.ItemIndex = 1  then // UWC-Can
  Success :=  FGateway.UWCCANWriteRangeSync(
         strtoint('$'+ StringGrid1.Cells[0,1]) , // node id
         strtoint('$'+ StringGrid1.Cells[1,1]) , // mux
         strtoint('$'+ StringGrid1.Cells[2,1]) , // offeset
         strtoint('$'+ StringGrid1.Cells[3,1]) , // channel/subindex start
         strtoint('$'+ StringGrid1.Cells[4,1]) , // channel/subindex end
         strtoint('$'+ StringGrid1.Cells[5,1]) , // dataSize
          datas,
          status ,
          SuccessCount
          )
    else
      Success :=  FGateway.CANOpenWriteRangeSync(
         strtoint('$'+ StringGrid1.Cells[0,1]) , // node id
         strtoint('$'+ StringGrid1.Cells[1,1]) , // index
         strtoint('$'+ StringGrid1.Cells[2,1]) , // channel/subindex start
         strtoint('$'+ StringGrid1.Cells[3,1]) , // channel/subindex end
         strtoint('$'+ StringGrid1.Cells[4,1]) , // dataSize
          datas,
          status,
          SuccessCount
          )  ;

  FStopwatch.Stop;
  Inc(FRichiesteCompletate);


  if Success then
  begin
    Inc(FSuccessCount);
//      if (i mod 10 = 0) or (i < 5) then
      Log(Format('  ✓ Richiesta completata - Status: 0x%s',
        [IntToHex(Status, 2)]));
    ////// GatewayDataReceived (datas, Status ) ;
  end
  else
  begin
    Inc(FErrorCount);
    Log(Format('  ✗ Richiesta ERRORE - Status: 0x%s',
      [IntToHex(Status, 2)]));
  end;

  UpdateProgress;




  Log('═══════════════════════════════════════════════════════════');
  Log(Format('TEST COMPLETATO in %d ms', [FStopwatch.ElapsedMilliseconds]));
  Log(Format('Successi: %d | Errori: %d | Totale: %d',
    [FSuccessCount, FErrorCount, FRichiesteTotali]));
  Log(Format('Velocità media: %.2f richieste/secondo',
    [FRichiesteTotali / (FStopwatch.ElapsedMilliseconds / 1000)]));
  Log('═══════════════════════════════════════════════════════════');

  btnWriteSync.Enabled := True;
  btnReadSync.Enabled := True;

end;

procedure TForm1.CbTipoProtocolloChange(Sender: TObject);
var
  r, c: Integer;
begin
  for r := 0 to StringGrid1.RowCount - 1 do
    for c := 0 to StringGrid1.ColCount - 1 do
      StringGrid1.Cells[c, r] := '';
  IF TComboBox(sender).ItemIndex = 1 then
  begin
    EditPort.Text := '58473';
    StringGrid1.ColCount := 6;
    // Imposta le intestazioni di colonna
    StringGrid1.Cells[0, 0] := 'Node Id';
    StringGrid1.Cells[1, 0] := 'Mux';
    StringGrid1.Cells[2, 0] := 'OffSet';
    StringGrid1.Cells[3, 0] := 'Channel/SubIndex start';
    StringGrid1.Cells[4, 0] := 'Channel/SubIndex end';
    StringGrid1.Cells[5, 0] := 'Data size';
  end
  else
  begin
    EditPort.Text := '50000';
    StringGrid1.ColCount := 5;
    // Imposta le intestazioni di colonna
    StringGrid1.Cells[0, 0] := 'Node Id';
    StringGrid1.Cells[1, 0] := 'Index';
    StringGrid1.Cells[2, 0] := 'Channel/SubIndex start';
    StringGrid1.Cells[3, 0] := 'Channel/SubIndex end';
    StringGrid1.Cells[4, 0] := 'Data size';
  end;
end;

procedure TForm1.FormCreate(Sender: TObject);
begin
  FGateway := TGetewayKullmann.Create(Self);
{  FGateway.GatewayIP := '192.168.1.100';
  FGateway.GatewayPort := 50000;
  FGateway.DefaultTimeout := 5000;
  FGateway.MaxRetries := 3;
  FGateway.ProtocolMode := pmCANOpen;

  edtGatewayIP.Text := FGateway.GatewayIP;
  }
  edtNumRequests.Text := '100';

  AzzeraContatori;
  AbilitaComponenti(true);

  CbTipoProtocolloChange(CbTipoProtocollo);

  Log('Applicazione avviata');
end;

procedure TForm1.FormDestroy(Sender: TObject);
begin
  if FGateway.Active then
    FGateway.Disconnect;
end;

procedure TForm1.GatewayDataReceived(const Data: TBytes; Status: Byte);
var
  S: string;
  I: Integer;
begin
  if CbTipoProtocollo.ItemIndex = 1 then
  begin
    log('Risposta: ' +UWCCANStatusToString(Status) + ' ' + UWCCANStatusToSymbolicName(Status) );

    if  (Status <> $80) then
    begin
      log('Errore nella risposta: ' + IntToHex(Status, 2));
  //     Memolog.Lines.Add('Errore nella risposta: ' + IntToHex(Status, 2));
      Exit;
    end;
  end
  else
  begin
    log('Risposta: ' + CANOpenStatusToString(Status) + ' ' + CANOpenStatusToSymbolicName(Status) );

    if (Status <> $00) then
    begin
      log('Errore nella risposta: ' + IntToHex(Status, 2));
  //     Memolog.Lines.Add('Errore nella risposta: ' + IntToHex(Status, 2));
      Exit;
    end;

  end;
  S := '';
  for I := 0 to High(Data) do
    S := S + IntToHex(Data[I], 2) + ' ';

//  MemoLog.Lines.Add('Dati ricevuti: ' + S);
  log( 'Dati ricevuti: ' + S);
end;

procedure TForm1.GatewayOnError(Sender: TObject; const Msg: string);
begin
   // Esempio: scrivi in un log o visualizza un messaggio
  MemoLog.Lines.Add('Errore Gateway: ' + Msg);

  // Oppure per debug:
/////  ShowMessage('Errore UDP: ' + Msg);
end;

procedure TForm1.GatewayOnLog(Sender: TObject; const Msg: string);
begin
  MemoLog.Lines.Add(FormatDateTime('hh:nn:ss.zzz', Now) + ' - ' + Msg);
  SendMessage(memoLog.Handle, EM_SCROLLCARET, 0, 0);
  Application.ProcessMessages;
end;

procedure TForm1.Log(const Msg: string);
begin
  memoLog.Lines.Add(FormatDateTime('hh:nn:ss.zzz', Now) + ' - ' + Msg);
  SendMessage(memoLog.Handle, EM_SCROLLCARET, 0, 0);
  Application.ProcessMessages;
end;

procedure TForm1.OnReadTaskComplete(Success: Boolean; Status: Byte; const Data: TArray<Byte>);
begin
  IF Success then
  begin
    Log(Format('  ✓ Richiesta completata - Status: 0x%s',[ IntToHex(Status, 2)]));
    GatewayDataReceived (data, Status ) ;
  end
  else
    Log(Format('  ✗ Richiesta completata con ERRORE - Status: 0x%s', [IntToHex(Status, 2)]));
{
    Inc(FRichiesteCompletate);
    if Success then
    begin
      Inc(FSuccessCount);
//      if (i mod 10 = 0) or (i < 5) then
        Log(Format('  ✓ Richiesta #%d completata - Status: 0x%s',
          [FRichiesteCompletate  , IntToHex(Status, 2)]));
       GatewayDataReceived (data, Status ) ;
    end
    else
    begin
      Inc(FErrorCount);
      Log(Format('  ✗ Richiesta #%d ERRORE - Status: 0x%s',
        [FRichiesteCompletate, IntToHex(Status, 2)]));
    end;

    UpdateProgress;
    }
end;

procedure TForm1.OnWriteTaskComplete(Success: Boolean; Status: Byte; const Data: TArray<Byte>);
begin
  IF Success then
  begin
    Log(Format('  ✓ Richiesta completata - Status: 0x%s',[ IntToHex(Status, 2)]));
    GatewayDataReceived (data, Status ) ;
  end
  else
    Log(Format('  ✗ Richiesta completata con ERRORE - Status: 0x%s', [IntToHex(Status, 2)]));
{
    Inc(FRichiesteCompletate);
    if Success then
    begin
      Inc(FSuccessCount);
//      if (i mod 10 = 0) or (i < 5) then
        Log(Format('  ✓ Richiesta #%d completata - Status: 0x%s',
          [FRichiesteCompletate  , IntToHex(Status, 2)]));
       GatewayDataReceived (data, Status ) ;
    end
    else
    begin
      Inc(FErrorCount);
      Log(Format('  ✗ Richiesta #%d ERRORE - Status: 0x%s',
        [FRichiesteCompletate, IntToHex(Status, 2)]));
    end;

    UpdateProgress;
    }
end;

procedure TForm1.SpinEdit1Change(Sender: TObject);
begin
  StringGrid1.RowCount := SpinEdit1.Value+1;
end;

procedure TForm1.UpdateProgress;
begin
  ProgressBar1.Position := FRichiesteCompletate;
  lblCompleted.Caption := Format('%d / %d completate',
    [FRichiesteCompletate, FRichiesteTotali]);
  Application.ProcessMessages;
end;

end.
