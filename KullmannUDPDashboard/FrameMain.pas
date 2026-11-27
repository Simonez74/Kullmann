unit FrameMain;

(*
  Frame di una macchina: mostra le variabili lette via UDP (CAN-Open)
  dal TKullmannPoller.

  - Ogni label con Tag > 0 e nome lblNNNN mostra la variabile con codice NNNN
    definita in MacchineUDP.ini (sezione [<Id>.Variabili]).
  - Il poller invia solo i valori cambiati, gia' nel thread principale.
  - La scrittura su file delle pesate la fa il poller (regole [<Id>.Log.*]):
    il frame mostra solo log, salti di contatore e ultimo valore scritto.
  - Il cambio di lbl5001 (start/stop) scrive lo storico su database (come prima).
*)

interface

uses
  Winapi.Windows
  , Winapi.Messages
  , System.SysUtils
  , System.Variants
  , System.Classes
  , Vcl.Graphics
  , Vcl.Controls
  , Vcl.Forms
  , Vcl.Dialogs
  , Vcl.Imaging.pngimage
  , Vcl.ExtCtrls
  , Vcl.StdCtrls
  , Vcl.ComCtrls
  , System.ImageList
  , Vcl.ImgList
  , Vcl.BaseImageCollection
  , Vcl.ImageCollection
  , Vcl.VirtualImageList
  , FireDAC.Stan.Intf
  , FireDAC.Stan.Option
  , FireDAC.Stan.Param
  , FireDAC.Stan.Error
  , FireDAC.DatS
  , FireDAC.Phys.Intf
  , FireDAC.DApt.Intf
  , FireDAC.Stan.Async
  , FireDAC.DApt
  , Data.DB
  , FireDAC.Comp.DataSet
  , FireDAC.Comp.Client
  , Vcl.Grids
  , Vcl.DBGrids
  , Vcl.Buttons
  , Vcl.DBCtrls
  , Vcl.Mask
  , VCLTee.TeeProcs
  , System.StrUtils
  , Vcl.WinXCtrls
  , System.IOUtils
  , System.Threading
  , System.Types
  , System.Generics.Collections
  , Math
  , System.UITypes
  , Vcl.VirtualImage
  , SormaLabelOnChange
  , Vcl.WinXPickers, Vcl.WinXPanels, VclTee.TeeGDIPlus, VCLTee.Series, VCLTee.TeEngine, VCLTee.Chart
  , Vcl.ButtonStylesAttributes, Vcl.StyledDbNavigator
  , Vcl.StyledButton, Vcl.Menus
  , Kullmann.Variabili
  , Kullmann.Poller
  , MyThreadLog
  ;

type

  TFrameCp800 = class(TFrame)
    ScrollBox1: TScrollBox;
    Memo1: TMemo;
    PanelMain: TPanel;
    LabelProgramNo: TLabel;
    Lbl1101: TLabel;
    LblDescProgram: TLabel;
    LblDescProgram3: TLabel;
    lbl2005: TLabel;
    LabelStatus: TLabel;
    VirtualImageList1: TVirtualImageList;
    ImageCollection1: TImageCollection;
    SplitView1: TSplitView;
    BtnDati: TButton;
    BtnLog: TButton;
    PanelMenu: TPanel;
    VirtualImage2: TVirtualImage;
    CardPanel1: TCardPanel;
    CardAltriDati: TCard;
    CardDati: TCard;
    Image1: TImage;
    StatusBar: TStatusBar;
    MemoProd: TMemo;
    CardStorico: TCard;
    Panel5: TPanel;
    Label1: TLabel;
    BtnStorico: TButton;
    DsStorico: TDataSource;
    QStorico: TFDQuery;
    DateTimeStorico: TDateTimePicker;
    cbDescrProgram: TComboBox;
    CbSessionId: TComboBox;
    Label2: TLabel;
    Label3: TLabel;
    DBNavigator2: TDBNavigator;
    DBGridStorico: TDBGrid;
    lbl1102: TSimonLabel;
    Splitter1: TSplitter;
    Splitter2: TSplitter;
    Lbl4015: TLabel;
    lbl4019: TLabel;
    lbl4023: TLabel;
    lbl4005: TLabel;
    lbl4006: TLabel;
    LabelTime: TLabel;
    lbl2008: TSimonLabel;
    LblBelt: TLabel;
    LblBeltA: TLabel;
    LblSpeed: TLabel;
    LblTotalsKg: TLabel;
    LblTotalPacks: TLabel;
    LblDescProgram2: TLabel;
    lbl2003: TLabel;
    lbl2004: TLabel;
    lbl2002: TLabel;
    lbl2001: TLabel;
    LblDescProgram1: TLabel;
    LblSetPoint: TLabel;
    LblDescProgram9: TLabel;
    LblTotals: TLabel;
    lblTotSpeed: TLabel;
    Bevel1: TBevel;
    lbl5001: TSimonLabel;
    Bevel2: TBevel;
    Bevel3: TBevel;
    Bevel4: TBevel;
    PanelBeltBenabled: TPanel;
    LblBeltB: TLabel;
    lbl4016: TLabel;
    lbl4020: TLabel;
    lbl4024: TLabel;
    PanelBeltCenabled: TPanel;
    LblBeltC: TLabel;
    lbl4017: TLabel;
    lbl4021: TLabel;
    lbl4025: TLabel;
    PanelBeltDenabled: TPanel;
    lbl4018: TLabel;
    lbl4022: TLabel;
    lbl4026: TLabel;
    LblBeltD: TLabel;
    lbl9001: TLabel;
    lbl4027: TLabel;
    lbl4028: TLabel;
    lbl4029: TLabel;
    lbl4030: TLabel;
    procedure BtnDatiClick(Sender: TObject);
    procedure VirtualImage2Click(Sender: TObject);
    procedure lbl5001CaptionChange(Sender: TObject; const NewCaption: string);
    procedure DateTimeStoricoCloseUp(Sender: TObject);
    procedure cbDescrProgramChange(Sender: TObject);
    procedure lbl1102CaptionChange(Sender: TObject; const NewCaption: string);
    procedure DBGridStoricoDrawColumnCell(Sender: TObject; const Rect: TRect; DataCol: Integer; Column: TColumn;
      State: TGridDrawState);
  private
    // legge le variabili via UDP e scrive i file delle regole di log
    FPoller: TKullmannPoller;
    FCfg: TConfigMacchina;

    // codice variabile -> label (es. '1102' -> lbl1102)
    FLabels: TDictionary<string, TLabel>;

    FIsRunning: Boolean;
    FIsShuttingDown: Boolean;
    FGatewayOnline: Boolean;
    FPesatePerse: Int64;

    // eventi del poller (gia' nel thread principale)
    procedure PollerValore(Sender: TObject; const ACodice, AValore: string; AValido: Boolean);
    procedure PollerLog(Sender: TObject; const AMsg: string);
    procedure PollerConnessione(Sender: TObject; AConnesso: Boolean);
    procedure PollerRegola(Sender: TObject; const ARegola, AFile: string; const AValori: TArray<string>);
    procedure PollerSaltoContatore(Sender: TObject; const ARegola: string; ADa, AA, APersi: Int64);

    procedure AddLog(AMemo: TMemo; const Msg: string);
    procedure AggiornaStatusBar;
    procedure AggiornaTotaleVelocita;
    procedure AggiornaColoreStato;

    function ExtractNumberInString(Stringa: String): String;
    // Estrae il codice numerico dal nome di una label (es. "lbl4001" -> "4001")
    function ExtractCodeFromName(const AName: string): string;
    procedure VerificaLabelRicorsivo(AControl: TWinControl);
    procedure SegnalaVariabiliSenzaLabel;

    // procedure per gestione storico
    procedure CaricaComboBox(Combo: TComboBox; Campo, Tabella: string);
    procedure ElaboraStorico;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    procedure Configure(const ACfg: TConfigMacchina);
    procedure Start;
    procedure Shutdown;

    property IsRunning: Boolean read FIsRunning;
    property Config: TConfigMacchina read FCfg;
  end;

implementation

{$R *.dfm}

uses
  DMI_Console;

const
  CLR_STATO_START = $0039EA42;

constructor TFrameCp800.Create(AOwner: TComponent);
begin
  inherited;
  FLabels := TDictionary<string, TLabel>.Create;
  FPoller := nil;
  FIsRunning := False;
end;

destructor TFrameCp800.Destroy;
begin
  // Ferma il thread di lettura prima di liberare le label
  try
    Shutdown;
  except
  end;

  FIsShuttingDown := True;
  FreeAndNil(FLabels);
  inherited;
end;

procedure TFrameCp800.Configure(const ACfg: TConfigMacchina);
begin
  FCfg := ACfg;

  SplitView1.Opened := False;

  PanelBeltBenabled.Visible := FCfg.NastroB;
  PanelBeltCenabled.Visible := FCfg.NastroC;
  PanelBeltDenabled.Visible := FCfg.NastroD;

  FLabels.Clear;
  VerificaLabelRicorsivo(PanelMain);

  FGatewayOnline := False;
  FPesatePerse := 0;
  AggiornaStatusBar;

  CardPanel1.ActiveCard := CardDati;

  AddLog(Memo1, Format('Configurata: %s  %s:%d  (%d variabili, %d regole di log)',
    [FCfg.Nome, FCfg.Host, FCfg.Port, Length(FCfg.Variabili), Length(FCfg.Regole)]));
  SegnalaVariabiliSenzaLabel;
end;

procedure TFrameCp800.Start;
begin
  if Assigned(FPoller) then
  begin
    AddLog(Memo1, 'Poller gia'' avviato');
    Exit;
  end;

  FPoller := TKullmannPoller.Create(FCfg, ExtractFilePath(ParamStr(0)));
  // eventi assegnati PRIMA di Start
  FPoller.OnValore := PollerValore;
  FPoller.OnLog := PollerLog;
  FPoller.OnConnessione := PollerConnessione;
  FPoller.OnRegola := PollerRegola;
  FPoller.OnSaltoContatore := PollerSaltoContatore;
  FPoller.LogGateway := true;
  FPoller.Start;

  FIsRunning := True;
  AddLog(Memo1, 'Poller avviato');
end;

procedure TFrameCp800.Shutdown;
begin
  if FIsShuttingDown then
    Exit;

  FIsShuttingDown := True;
  try
    if Assigned(FPoller) then
    try
      // Il destructor ferma il thread (attende la lettura in corso)
      // e scarta le notifiche ancora in coda: nessun evento dopo questo punto.
      FreeAndNil(FPoller);
    except
      on E: Exception do
        LogToFile('Shutdown error: FreeAndNil FPoller ' + E.Message);
    end;
    FIsRunning := False;
  finally
    FIsShuttingDown := False;
  end;
end;

procedure TFrameCp800.AddLog(AMemo: TMemo; const Msg: string);
begin
  // chiamata sempre dal thread principale
  if FIsShuttingDown or not Assigned(AMemo) or (csDestroying in AMemo.ComponentState) then
    Exit;
  try
    AMemo.Lines.Add(Format('[%s] %s', [FormatDateTime('hh:nn:ss:zzz', Now), Msg]));
    if AMemo.Lines.Count > 1000 then
      AMemo.Lines.Delete(0);
    AMemo.SelStart := Length(AMemo.Text);
    AMemo.Perform(EM_SCROLLCARET, 0, 0);
  except
    // ignoro errori di logging
  end;
end;

procedure TFrameCp800.AggiornaStatusBar;
const
  TESTO_STATO: array [Boolean] of string = ('OFFLINE', 'ONLINE');
begin
  StatusBar.Panels.Items[0].Text := Format('%s (%s:%d) - %s',
    [FCfg.Nome, FCfg.Host, FCfg.Port, TESTO_STATO[FGatewayOnline]]);
end;

// ---------------------------------------------------------------------------
// Eventi del poller
// ---------------------------------------------------------------------------

procedure TFrameCp800.PollerValore(Sender: TObject; const ACodice, AValore: string; AValido: Boolean);
var
  L: TLabel;
begin
  if FIsShuttingDown then
    Exit;

  if FLabels.TryGetValue(ACodice, L) then
  begin
    // per le TSimonLabel (1102, 2008, 5001) scatta OnCaptionChange
    L.Caption := AValore;
    // valore non aggiornato (lettura fallita): testo in grigio
    L.Enabled := AValido;
  end;

  // valori derivati
  if (ACodice = '4015') or (ACodice = '4016') or (ACodice = '4017') or (ACodice = '4018') then
    AggiornaTotaleVelocita
  else if ACodice = '5001' then
    AggiornaColoreStato;
end;

procedure TFrameCp800.PollerLog(Sender: TObject; const AMsg: string);
begin
  AddLog(Memo1, AMsg);
end;

procedure TFrameCp800.PollerConnessione(Sender: TObject; AConnesso: Boolean);
begin
  FGatewayOnline := AConnesso;
  AggiornaStatusBar;
  if AConnesso then
    AddLog(Memo1, 'Gateway ONLINE')
  else
    AddLog(Memo1, 'Gateway OFFLINE (nessuna risposta)');
end;

procedure TFrameCp800.PollerRegola(Sender: TObject; const ARegola, AFile: string;
  const AValori: TArray<string>);
var
  Testo: string;
begin
  if FIsShuttingDown then
    Exit;
  Testo := Format('%s %s: %s', [FormatDateTime('hh:nn:ss', Now), ARegola,
    string.Join(' ', AValori)]);
  if FPesatePerse > 0 then
    Testo := Testo + Format('  (persi: %d)', [FPesatePerse]);
  StatusBar.Panels.Items[1].Text := Testo;
end;

procedure TFrameCp800.PollerSaltoContatore(Sender: TObject; const ARegola: string;
  ADa, AA, APersi: Int64);
begin
  Inc(FPesatePerse, APersi);
  AddLog(MemoProd, Format('ATTENZIONE %s: contatore da %d a %d, %d valori persi (totale persi: %d)',
    [ARegola, ADa, AA, APersi, FPesatePerse]));
end;

procedure TFrameCp800.AggiornaTotaleVelocita;
var
  TotSpeed: Integer;
begin
  // un nastro senza valore (non gestito) vale 0
  TotSpeed := StrToIntDef(Lbl4015.Caption, 0) +
              StrToIntDef(lbl4016.Caption, 0) +
              StrToIntDef(lbl4017.Caption, 0) +
              StrToIntDef(lbl4018.Caption, 0);
  lblTotSpeed.Caption := IntToStr(TotSpeed);
end;

procedure TFrameCp800.AggiornaColoreStato;
begin
  if UpperCase(lbl5001.Caption) = 'TRUE' then
    lbl9001.Color := CLR_STATO_START
  else
    lbl9001.Color := clMedGray;
end;

// ---------------------------------------------------------------------------
// Label
// ---------------------------------------------------------------------------

procedure TFrameCp800.VerificaLabelRicorsivo(AControl: TWinControl);
var
  i: Integer;
  lbl: TLabel;
  code: string;
begin
  for i := 0 to AControl.ControlCount - 1 do
  begin
    if AControl.Controls[i] is TLabel then
    begin
      lbl := TLabel(AControl.Controls[i]);
      if lbl.Tag > 0 then
      begin
        lbl.Caption := string.Empty;
        code := ExtractCodeFromName(lbl.Name);
        if code <> '' then
          FLabels.AddOrSetValue(code, lbl);
      end;
    end
    else if AControl.Controls[i] is TWinControl then
      VerificaLabelRicorsivo(TWinControl(AControl.Controls[i]));
  end;
end;

procedure TFrameCp800.SegnalaVariabiliSenzaLabel;
var
  V: TDefVariabile;
begin
  // non e' un errore (es. il peso serve solo al file), ma aiuta a trovare refusi nell'ini
  for V in FCfg.Variabili do
    if (V.IntervalloMs > 0) and not FLabels.ContainsKey(V.Codice) then
      AddLog(Memo1, Format('Variabile %s [%s] senza label lbl%s: non visualizzata',
        [V.Codice, V.Indirizzo, V.Codice]));
end;

function TFrameCp800.ExtractCodeFromName(const AName: string): string;
// Estrae la sequenza di cifre finale dal nome della label.
//   "lbl4001" -> "4001"     "LabelTime" -> ""
var
  i: Integer;
  CodeStart: Integer;
begin
  Result := '';
  if AName = '' then
    Exit;

  CodeStart := 0;
  for i := Length(AName) downto 1 do
  begin
    if CharInSet(AName[i], ['0'..'9']) then
      CodeStart := i
    else
      Break;
  end;

  if CodeStart > 0 then
    Result := Copy(AName, CodeStart, Length(AName) - CodeStart + 1);
end;

function TFrameCp800.ExtractNumberInString(Stringa: String): String;
var
  i: Integer;
begin
  Result := '';
  for i := 1 to Length(Stringa) do
    if CharInSet(Stringa[i], ['0'..'9']) then
      Result := Result + Stringa[i];
end;

// ---------------------------------------------------------------------------
// Eventi UI
// ---------------------------------------------------------------------------

procedure TFrameCp800.VirtualImage2Click(Sender: TObject);
begin
  if SplitView1.Opened then
    SplitView1.Close
  else
    SplitView1.Open;
end;

procedure TFrameCp800.BtnDatiClick(Sender: TObject);
begin
  if Sender = BtnDati then
    CardPanel1.ActiveCard := CardDati
  else if Sender = BtnLog then
    CardPanel1.ActiveCard := CardAltriDati
  else if Sender = BtnStorico then
  begin
    DateTimeStorico.Date := Now;
    CaricaComboBox(cbDescrProgram, 'DsProgram', 'cp800storico');
    CaricaComboBox(CbSessionId, 'Session_ID', 'cp800storico');
    DateTimeStoricoCloseUp(DateTimeStorico);
    CardPanel1.ActiveCard := CardStorico;
  end;
end;

procedure TFrameCp800.lbl1102CaptionChange(Sender: TObject; const NewCaption: string);
begin
  // il cambio file delle pesate lo gestisce il poller (NomeFile={data}_{1102}.csv)
  AddLog(Memo1, Format('Programma: %s', [NewCaption]));
end;

procedure TFrameCp800.lbl5001CaptionChange(Sender: TObject; const NewCaption: string);
var
  LCp800StoricoRecord: TCP800StoricoRecord;
begin
  if FIsShuttingDown then
    Exit;

  // Prepara il record nel thread principale (accesso sicuro alle label)
  LCp800StoricoRecord.Start := UpperCase(NewCaption) = 'TRUE';
  LCp800StoricoRecord.Cp800_id := FCfg.Id;
  LCp800StoricoRecord.NumPrg := ExtractNumberInString(Lbl1101.Caption);
  LCp800StoricoRecord.DsPrg := lbl1102.Caption;
  LCp800StoricoRecord.TotalWeight := ExtractNumberInString(lbl4005.Caption);
  LCp800StoricoRecord.TotalPacks := ExtractNumberInString(lbl4006.Caption);

  // Scrittura DB in background (connessione dedicata dentro ScriviRecordCp800Storico)
  TTask.Run(
    procedure
    var
      RecordCopy: TCP800StoricoRecord;
      Success: Boolean;
      ErrorMsg: string;
    begin
      RecordCopy := LCp800StoricoRecord;
      Success := False;
      ErrorMsg := '';
      try
        DMIConsole.ScriviRecordCp800Storico(RecordCopy);
        Success := True;
      except
        on E: Exception do
          ErrorMsg := E.Message;
      end;

      // log su file: non tocca il frame, che potrebbe essere gia' distrutto
      if Success then
        LogToFile(Format('Storico salvato %s: %s - %s',
          [RecordCopy.Cp800_id, RecordCopy.NumPrg, RecordCopy.DsPrg]))
      else
        LogToFile(Format('ERRORE scrittura storico %s: %s', [RecordCopy.Cp800_id, ErrorMsg]));
    end);
end;

// ---------------------------------------------------------------------------
// Storico
// ---------------------------------------------------------------------------

procedure TFrameCp800.ElaboraStorico;
begin
  if QStorico.Active then
    QStorico.Close;
  QStorico.SQL.Clear;
  QStorico.SQL.Add('select NumProgram,DsProgram,'
                 + ' max(case when startstop = 1 then dataTime end) as StartTime, '
                 + ' max(case when startstop = 0 then dataTime end) as EndTime, '
                 + ' max(case when startstop = 1 then TotalWeight end) as StartWeight,'
                 + ' max(case when startstop = 0 then TotalWeight end) as EndtWeight, '
                 + ' max(case when startstop = 1 then TotalPacks end) as StartPacks, '
                 + ' max(case when startstop = 0 then TotalPacks end) as EndPacks, '
                 + ' max(case WHEN StartStop = 0 THEN TotalWeight END) - '
                 + ' max(case WHEN StartStop = 1 THEN TotalWeight END) AS WeightDifference, '
                 + ' max(case WHEN StartStop = 0 THEN TotalPacks END) - '
                 + ' max(case WHEN StartStop = 1 THEN TotalPacks END) AS PacksDifference, '
                 + ' ( TIMESTAMPDIFF(MINUTE,  max(case when startstop = 1 then dataTime end), max(case when startstop = 0 then dataTime end)  ) ) as DurationMinute, '
                 + ' (MAX(CASE WHEN StartStop = 0 THEN TotalPacks END) -  MAX(CASE WHEN StartStop = 1 THEN TotalPacks END) ) / '
                 + ' ( TIMESTAMPDIFF(MINUTE,  max(case when startstop = 1 then dataTime end), max(case when startstop = 0 then dataTime end)  ) ) as packMin, '
                 + ' ( MAX(CASE WHEN StartStop = 0 THEN TotalWeight END) -   MAX(CASE WHEN StartStop = 1 THEN TotalWeight END) ) '
                 + ' / ( TIMESTAMPDIFF(MINUTE,  max(case when startstop = 1 then dataTime end), max(case when startstop = 0 then dataTime end)  ) ) as WeightMin '
                 + ' from cp800Storico '
                 + ' where '
                 + ' cp800_ID = :id');
  if DateTimeStorico.Checked then
    QStorico.SQL.Add(' and date( datatime) = :giorno');
  if cbDescrProgram.ItemIndex > 0 then
    QStorico.SQL.Add(' and DsProgram = :dsprogram');
  if CbSessionId.ItemIndex > 0 then
    QStorico.SQL.Add(' and Session_ID = :session');

  QStorico.SQL.Add(' group by NumProgram,DsProgram, session_id ');

  // parametri invece di concatenare i valori nella SQL
  QStorico.ParamByName('id').AsString := FCfg.Id;
  if DateTimeStorico.Checked then
    QStorico.ParamByName('giorno').AsDate := DateTimeStorico.Date;
  if cbDescrProgram.ItemIndex > 0 then
    QStorico.ParamByName('dsprogram').AsString := cbDescrProgram.Items[cbDescrProgram.ItemIndex];
  if CbSessionId.ItemIndex > 0 then
    QStorico.ParamByName('session').AsInteger := StrToIntDef(CbSessionId.Items[CbSessionId.ItemIndex], 0);
  QStorico.Open;
end;

procedure TFrameCp800.CaricaComboBox(Combo: TComboBox; Campo, Tabella: string);
var
  Query: TFDQuery;
begin
  Query := TFDQuery.Create(nil);
  try
    Query.Connection := DMIConsole.FDConnection;
    Query.SQL.Text := Format('SELECT DISTINCT %s FROM %s ORDER BY %s', [Campo, Tabella, Campo]);
    Query.Open;

    Combo.Clear;
    Combo.Items.Add('Tutti');

    while not Query.Eof do
    begin
      Combo.Items.Add(Query.FieldByName(Campo).AsString);
      Query.Next;
    end;
  finally
    Query.Free;
  end;
  Combo.ItemIndex := 0;
end;

procedure TFrameCp800.cbDescrProgramChange(Sender: TObject);
begin
  ElaboraStorico;
end;

procedure TFrameCp800.DateTimeStoricoCloseUp(Sender: TObject);
begin
  ElaboraStorico;
end;

procedure TFrameCp800.DBGridStoricoDrawColumnCell(Sender: TObject; const Rect: TRect; DataCol: Integer; Column: TColumn;
  State: TGridDrawState);
begin
  DBGridStorico.Canvas.Brush.Color := $00FCE7BE;
  DBGridStorico.DefaultDrawColumnCell(Rect, DataCol, Column, State);
end;

end.
