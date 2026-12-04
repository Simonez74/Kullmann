unit Kullmann.Poller;

{
  Thread di polling di UN gateway Kullmann (una macchina).

  - Possiede il proprio TGetewayKullmann: il socket e' usato solo da questo thread.
  - Ogni variabile ha il suo intervallo: lo scheduler legge sempre quella
    con la scadenza piu' vicina (tipo dashboard: 100 ms, 1 s, 5 s... insieme).
  - Le richieste sono UNA ALLA VOLTA (il protocollo e' domanda/risposta):
    se la somma delle letture richieste supera quello che il gateway riesce a
    servire, gli intervalli si allungano per tutti (nessuna variabile resta
    ferma) e ogni 30 s viene scritto nel log quali variabili sono in ritardo.
  - Alla UI arrivano solo i valori CAMBIATI (OnValore, gia' nel thread principale).
  - Quando una variabile trigger cambia, le variabili della regola vengono
    rilette subito e scritte su file nello stesso thread (nessuna race con la UI).

  Uso:
    P := TKullmannPoller.Create(Cfg, ExtractFilePath(ParamStr(0)));
    P.OnValore := ...;   // assegnare gli eventi PRIMA di Start
    P.Start;
    ...
    P.Free;              // ferma il thread e scarta le notifiche in coda
}

interface

uses
  System.SysUtils, System.Classes, System.SyncObjs, System.Diagnostics,
  System.Generics.Collections,
  GetewayKullmann, Kullmann.Variabili, Kullmann.Logger;

type
  TValoreEvent = procedure(Sender: TObject; const ACodice, AValore: string;
    AValido: Boolean) of object;
  TPollerLogEvent = procedure(Sender: TObject; const AMsg: string) of object;
  TConnessioneEvent = procedure(Sender: TObject; AConnesso: Boolean) of object;
  TRegolaEvent = procedure(Sender: TObject; const ARegola, AFile: string;
    const AValori: TArray<string>) of object;
  // contatore trigger passato da ADa ad AA saltando APersi valori
  TSaltoContatoreEvent = procedure(Sender: TObject; const ARegola: string;
    ADa, AA, APersi: Int64) of object;

  TKullmannPoller = class(TThread)
  private const
    SOGLIA_ERRORI = 5;          // errori consecutivi per considerare il gateway offline
    ATTESA_OFFLINE_MS = 1000;   // da offline: una lettura al secondo
    ATTESA_RICONNESSIONE_MS = 2000;
  private
    FCfg: TConfigMacchina;
    FStopEvent: TEvent;
    FGateway: TGetewayKullmann;   // creato e usato solo dentro Execute
    FLogger: TKullmannLogger;
    FClock: TStopwatch;
    FProssima: TArray<Int64>;     // scadenza (ms) di ogni variabile
    FValido: TArray<Boolean>;     // ultimo esito pubblicato per variabile
    FErroreSegnalato: TArray<Boolean>;
    FUltimo: TDictionary<string, string>; // ultimo valore letto (solo thread)
    FErroriConsecutivi: Integer;
    FConnesso: Boolean;
    FLogGateway: Boolean;

    // statistiche di carico (solo thread)
    FStatUltima: TArray<Int64>;      // ms dell'ultima lettura ciclica (-1 = mai)
    FStatPeriodoMax: TArray<Int64>;  // periodo reale massimo nel periodo statistico
    FStatRichieste: Int64;           // richieste UDP fatte
    FStatOccupatoTicks: Int64;       // tempo passato a leggere
    FStatInizio: Int64;
    FIntervalloStatisticheMs: Integer;

    FOnValore: TValoreEvent;
    FOnLog: TPollerLogEvent;
    FOnConnessione: TConnessioneEvent;
    FOnRegola: TRegolaEvent;
    FOnSaltoContatore: TSaltoContatoreEvent;

    function Attendi(AMs: Int64): Boolean;
    function Connetti: Boolean;
    function ProssimaVariabile(out AAttesaMs: Int64): Integer;
    function LeggiVariabile(AIndice: Integer; out AValore: string): Boolean;
    function ValorePerRegola(const ACodice: string): string;
    procedure LeggiEPubblica(AIndice: Integer);
    procedure ValutaRegole(const ACodice, APrecedente, AValore: string);
    function ControllaContatore(const ARegola: TRegolaLog;
      const APrecedente, AValore: string): Int64;
    procedure AggiornaStatoConnessione(AOk: Boolean);
    procedure ControllaCarico;
    class function NumeroRichieste(const ADef: TDefVariabile): Integer; static;

    procedure PubblicaValore(const ACodice, AValore: string; AValido: Boolean);
    procedure PubblicaLog(const AMsg: string);
    procedure PubblicaConnessione(AConnesso: Boolean);
    procedure PubblicaRegola(const ARegola, AFile: string; const AValori: TArray<string>);
    procedure PubblicaSaltoContatore(const ARegola: string; ADa, AA, APersi: Int64);
    procedure GatewayErrore(Sender: TObject; const ErrorMsg: string);
  protected
    procedure Execute; override;
    procedure TerminatedSet; override;
  public
    constructor Create(const ACfg: TConfigMacchina; const ACartellaLog: string);
    destructor Destroy; override;

    property Config: TConfigMacchina read FCfg;
    // True = inoltra a OnLog anche i messaggi di errore interni del gateway (debug)
    property LogGateway: Boolean read FLogGateway write FLogGateway;
    // ogni quanto verificare se gli intervalli del file ini sono rispettati
    property IntervalloStatisticheMs: Integer read FIntervalloStatisticheMs
      write FIntervalloStatisticheMs;

    // Tutti gli eventi vengono eseguiti nel thread principale
    property OnValore: TValoreEvent read FOnValore write FOnValore;
    property OnLog: TPollerLogEvent read FOnLog write FOnLog;
    property OnConnessione: TConnessioneEvent read FOnConnessione write FOnConnessione;
    property OnRegola: TRegolaEvent read FOnRegola write FOnRegola;
    property OnSaltoContatore: TSaltoContatoreEvent read FOnSaltoContatore write FOnSaltoContatore;
  end;

implementation

{ TKullmannPoller }

constructor TKullmannPoller.Create(const ACfg: TConfigMacchina; const ACartellaLog: string);
begin
  inherited Create(True);
  FreeOnTerminate := False;

  FCfg := ACfg;
  // copia propria degli array (gli array dinamici sono riferimenti condivisi)
  FCfg.Variabili := Copy(ACfg.Variabili);
  FCfg.Regole := Copy(ACfg.Regole);

  // manual reset: una volta segnalato resta segnalato fino alla fine del thread
  FStopEvent := TEvent.Create(nil, True, False, '');
  FLogger := TKullmannLogger.Create(ACartellaLog);
  FLogger.ImpostaRegole(FCfg.Regole); // regole sullo stesso file -> stessa sessione
  FUltimo := TDictionary<string, string>.Create;

  SetLength(FProssima, Length(FCfg.Variabili));
  SetLength(FValido, Length(FCfg.Variabili));
  SetLength(FErroreSegnalato, Length(FCfg.Variabili));
  SetLength(FStatUltima, Length(FCfg.Variabili));
  SetLength(FStatPeriodoMax, Length(FCfg.Variabili));
  for var I := 0 to High(FStatUltima) do
    FStatUltima[I] := -1;
  FIntervalloStatisticheMs := 30000;
end;

destructor TKullmannPoller.Destroy;
begin
  Terminate; // TerminatedSet sveglia subito il thread se e' in attesa
  if Started and not Finished then
    WaitFor;
  // le notifiche gia' in coda non devono arrivare a un frame distrutto
  TThread.RemoveQueuedEvents(Self);
  inherited;
  FUltimo.Free;
  FLogger.Free;
  FStopEvent.Free;
end;

procedure TKullmannPoller.TerminatedSet;
begin
  inherited;
  FStopEvent.SetEvent;
end;

function TKullmannPoller.Attendi(AMs: Int64): Boolean;
begin
  // False = richiesto lo stop
  if AMs <= 0 then
    Exit(not Terminated);
  Result := (FStopEvent.WaitFor(Cardinal(AMs)) = wrTimeout) and not Terminated;
end;

procedure TKullmannPoller.Execute;
var
  I: Integer;
  Attesa, Ora, T0: Int64;
  RichiesteSec: Double;
  Def: TDefVariabile;
begin
  NameThreadForDebugging('KullmannPoller ' + FCfg.Id);
  FClock := TStopwatch.StartNew;

  // stima del carico richiesto dal file ini (un range = una richiesta per SubIndex)
  RichiesteSec := 0;
  for Def in FCfg.Variabili do
    if Def.IntervalloMs > 0 then
      RichiesteSec := RichiesteSec + NumeroRichieste(Def) * 1000 / Def.IntervalloMs;
  if RichiesteSec > 0 then
    PubblicaLog(Format('Letture cicliche previste: %.0f richieste/s, il gateway deve ' +
      'rispondere in meno di %.1f ms per rispettare gli intervalli',
      [RichiesteSec, 1000 / RichiesteSec]));

  FGateway := TGetewayKullmann.Create(nil);
  try
    FGateway.Host := FCfg.Host;
    FGateway.Port := FCfg.Port;
    FGateway.ProtocolMode := pmCANOpen;
    FGateway.ReceiveTimeOut := FCfg.ReceiveTimeoutMs;
    FGateway.MaxRetries := FCfg.MaxRetries;
    FGateway.OnError := GatewayErrore;
    // OnLog non assegnato: CANOpenReadSync scrive un messaggio a ogni lettura riuscita

    while not Terminated do
    begin
      try
        if not FGateway.IsConnected and not Connetti then
        begin
          if not Attendi(ATTESA_RICONNESSIONE_MS) then
            Break;
          Continue;
        end;

        // gateway che non risponde: rallento per non saturare la rete
        if (not FConnesso) and (FErroriConsecutivi >= SOGLIA_ERRORI) then
          if not Attendi(ATTESA_OFFLINE_MS) then
            Break;

        I := ProssimaVariabile(Attesa);
        if I < 0 then
        begin
          // nessuna variabile ciclica configurata
          if not Attendi(1000) then
            Break;
          Continue;
        end;

        if Attesa > 0 then
        begin
          if not Attendi(Attesa) then
            Break;
          Continue;
        end;

        // cadenza fissa: la prossima scadenza parte da quella teorica, cosi'
        // il tempo di lettura non allunga l'intervallo (100 ms restano 100 ms).
        // Se sono indietro di un intervallo intero non recupero le letture perse.
        Ora := FClock.ElapsedMilliseconds;
        Inc(FProssima[I], FCfg.Variabili[I].IntervalloMs);
        if FProssima[I] <= Ora then
          FProssima[I] := Ora + FCfg.Variabili[I].IntervalloMs;

        if FStatUltima[I] >= 0 then
          if Ora - FStatUltima[I] > FStatPeriodoMax[I] then
            FStatPeriodoMax[I] := Ora - FStatUltima[I];
        FStatUltima[I] := Ora;

        T0 := FClock.ElapsedTicks;
        LeggiEPubblica(I);
        Inc(FStatOccupatoTicks, FClock.ElapsedTicks - T0);
        ControllaCarico;
      except
        on E: Exception do
        begin
          PubblicaLog('Errore ciclo di lettura: ' + E.Message);
          if not Attendi(500) then
            Break;
        end;
      end;
    end;
  finally
    try
      FGateway.Disconnect;
    except
    end;
    FreeAndNil(FGateway);
  end;
end;

function TKullmannPoller.Connetti: Boolean;
begin
  try
    FGateway.Connect; // gli errori arrivano gia' da OnError
  except
  end;
  Result := FGateway.IsConnected;
end;

function TKullmannPoller.ProssimaVariabile(out AAttesaMs: Int64): Integer;
var
  I: Integer;
  Minimo, Ora: Int64;
begin
  Result := -1;
  AAttesaMs := 0;
  Minimo := High(Int64);
  for I := 0 to High(FCfg.Variabili) do
    if (FCfg.Variabili[I].IntervalloMs > 0) and (FProssima[I] < Minimo) then
    begin
      Minimo := FProssima[I];
      Result := I;
    end;

  if Result >= 0 then
  begin
    Ora := FClock.ElapsedMilliseconds;
    if Minimo > Ora then
      AAttesaMs := Minimo - Ora;
  end;
end;

function TKullmannPoller.LeggiVariabile(AIndice: Integer; out AValore: string): Boolean;
var
  Def: TDefVariabile;
  Data: TBytes;
  Status: Byte;
  Errore: string;
begin
  AValore := '';
  Errore := '';
  Data := nil;     // azzera array byte
  Status := 0;

  Def := FCfg.Variabili[AIndice];
  Inc(FStatRichieste, NumeroRichieste(Def));
  try
    if Def.IsRange then
      Result := FGateway.CANOpenReadRangeSync(Def.NodeID, Def.Index, Def.SubIndexStart,
        Def.SubIndexEnd, Def.DataSize, Data, Status)
//      Result := FGateway.CANOpenReadRangeSync( inttohex( Def.NodeID), Def.Index, Def.SubIndexStart,
//        Def.SubIndexEnd, Def.DataSize, Data, Status)
    else
      Result := FGateway.CANOpenReadSync(Def.NodeID, Def.Index, Def.SubIndexStart,
        Def.DataSize, Data, Status);

    if Result then
      AValore := DecodificaValore(Def, Data)
    else if Status in [$00, $99] then
      // 0 = mai arrivata una risposta (range), $99 = tentativi esauriti
      Errore := 'nessuna risposta valida dal gateway'
    else
      Errore := CANOpenStatusToString(Status);
  except
    on E: Exception do
    begin
      Result := False;
      Errore := E.Message;
    end;
  end;

  // segnalo l'errore una volta sola, finche' la variabile non torna leggibile
  if Result then
    FErroreSegnalato[AIndice] := False
  else if not FErroreSegnalato[AIndice] then
  begin
    FErroreSegnalato[AIndice] := True;
    PubblicaLog(Format('Lettura %s [%s] fallita: %s', [Def.Codice, Def.Indirizzo, Errore]));
  end;

  AggiornaStatoConnessione(Result);
end;

class function TKullmannPoller.NumeroRichieste(const ADef: TDefVariabile): Integer;
begin
  // CANOpenReadRangeSync fa una richiesta UDP per ogni SubIndex del range
  if ADef.IsRange then
    Result := ADef.SubIndexEnd - ADef.SubIndexStart + 1
  else
    Result := 1;
end;

procedure TKullmannPoller.ControllaCarico;
// Ogni IntervalloStatisticheMs: se qualche variabile e' stata letta molto piu'
// lentamente dell'intervallo impostato, lo segnala con il carico del gateway.
var
  Ora, Durata: Int64;
  OccupatoMs: Double;
  I, N: Integer;
  Lenti: string;
  Def: TDefVariabile;
begin
  Ora := FClock.ElapsedMilliseconds;
  Durata := Ora - FStatInizio;
  if Durata < FIntervalloStatisticheMs then
    Exit;

  if FConnesso and (FStatRichieste > 0) then
  begin
    OccupatoMs := FStatOccupatoTicks * 1000 / TStopwatch.Frequency;
    N := 0;
    Lenti := '';
    for I := 0 to High(FCfg.Variabili) do
    begin
      Def := FCfg.Variabili[I];
      // tolleranza: 50% dell'intervallo + 20 ms
      if (Def.IntervalloMs > 0) and
         (FStatPeriodoMax[I] > Def.IntervalloMs + Def.IntervalloMs div 2 + 20) then
      begin
        Inc(N);
        if N <= 5 then
          Lenti := Lenti + Format(' %s %d->%d ms;', [Def.Codice, Def.IntervalloMs, FStatPeriodoMax[I]]);
      end;
    end;
    if N > 0 then
      PubblicaLog(Format('INTERVALLI NON RISPETTATI: carico gateway %.0f%%, %d richieste in %.0f s ' +
        '(media %.1f ms/richiesta). %d variabili in ritardo (impostato->reale max):%s',
        [100 * OccupatoMs / Durata, FStatRichieste, Durata / 1000,
         OccupatoMs / FStatRichieste, N, Lenti]));
  end;

  FStatInizio := Ora;
  FStatRichieste := 0;
  FStatOccupatoTicks := 0;
  for I := 0 to High(FStatPeriodoMax) do
    FStatPeriodoMax[I] := 0;
end;

procedure TKullmannPoller.AggiornaStatoConnessione(AOk: Boolean);
begin
  if AOk then
  begin
    FErroriConsecutivi := 0;
    if not FConnesso then
    begin
      FConnesso := True;
      PubblicaConnessione(True);
    end;
    Exit;
  end;

  Inc(FErroriConsecutivi);
  if FConnesso and (FErroriConsecutivi >= SOGLIA_ERRORI) then
  begin
    FConnesso := False;
    PubblicaConnessione(False);
    // ricreo il socket al giro successivo (scarta eventuali risposte in ritardo)
    try
      FGateway.Disconnect;
    except
    end;
  end;
end;

procedure TKullmannPoller.LeggiEPubblica(AIndice: Integer);
var
  Codice, Valore, Precedente: string;
  Esiste: Boolean;
begin
  Codice := FCfg.Variabili[AIndice].Codice;

  if not LeggiVariabile(AIndice, Valore) then
  begin
    if FValido[AIndice] then
    begin
      FValido[AIndice] := False;
      FUltimo.TryGetValue(Codice, Precedente);
      PubblicaValore(Codice, Precedente, False);
    end;
    Exit;
  end;

  Esiste := FUltimo.TryGetValue(Codice, Precedente);
  if Esiste and (Precedente = Valore) then
  begin
    // valore invariato: notifico solo se la variabile torna valida
    if not FValido[AIndice] then
    begin
      FValido[AIndice] := True;
      PubblicaValore(Codice, Valore, True);
    end;
    Exit;
  end;

  FUltimo.AddOrSetValue(Codice, Valore);
  FValido[AIndice] := True;
  PubblicaValore(Codice, Valore, True);

  // la prima lettura stabilisce solo il valore iniziale: non e' un cambio
  if Esiste then
    ValutaRegole(Codice, Precedente, Valore);
end;

function TKullmannPoller.ValorePerRegola(const ACodice: string): string;
var
  Idx: Integer;
begin
  // Rileggo SUBITO la variabile: il valore deve essere quello del momento
  // del cambio, non quello dell'ultimo ciclo. Non aggiorno FUltimo: sara'
  // la lettura ciclica a notificare l'eventuale cambio (e le sue regole).
  Idx := FCfg.IndiceVariabile(ACodice);
  if (Idx >= 0) and LeggiVariabile(Idx, Result) then
    Exit;
  if not FUltimo.TryGetValue(ACodice, Result) then
    Result := '';
end;

function TKullmannPoller.ControllaContatore(const ARegola: TRegolaLog;
  const APrecedente, AValore: string): Int64;
// Ritorna quanti valori del contatore sono stati saltati (0 = nessuno)
var
  Da, A: Int64;
begin
  Result := 0;
  if not (TryStrToInt64(APrecedente, Da) and TryStrToInt64(AValore, A)) then
  begin
    PubblicaLog(Format('Regola %s: contatore non numerico ("%s" -> "%s")',
      [ARegola.Nome, APrecedente, AValore]));
    Exit;
  end;

  if A > Da + 1 then
  begin
    Result := A - Da - 1;
    PubblicaLog(Format('Regola %s: SALTO CONTATORE da %d a %d, %d valori persi',
      [ARegola.Nome, Da, A, Result]));
    PubblicaSaltoContatore(ARegola.Nome, Da, A, Result);
  end
  else if A <= Da then
    // azzeramento (cambio programma, reset macchina) o overflow: non e' una perdita
    PubblicaLog(Format('Regola %s: contatore ripartito (%d -> %d)', [ARegola.Nome, Da, A]));
end;

procedure TKullmannPoller.ValutaRegole(const ACodice, APrecedente, AValore: string);
var
  R: TRegolaLog;
  Valori: TArray<string>;
  I: Integer;
  Persi: Int64;
  FileScritto: string;
  NuovaSessione: Boolean;
begin
  for R in FCfg.Regole do
  begin
    if not SameText(R.CodiceTrigger, ACodice) then
      Continue;

    SetLength(Valori, Length(R.CodiciValori));
    for I := 0 to High(R.CodiciValori) do
      if SameText(R.CodiciValori[I], ACodice) then
        Valori[I] := AValore // il trigger appena letto
      else
        Valori[I] := ValorePerRegola(R.CodiciValori[I]);

    if R.ControlloContatore then
    begin
      Persi := ControllaContatore(R, APrecedente, AValore);
      Valori := Valori + [IntToStr(Persi)]; // colonna "Persi"
    end;

    try

      FileScritto := FLogger.Scrivi(R, Valori,
        function(const C: string): string
        begin
          if not FUltimo.TryGetValue(C, Result) then
            Result := '';
        end,
        NuovaSessione);
      if NuovaSessione then
        PubblicaLog(Format('Regola %s: nuovo file %s', [R.Nome, ExtractFileName(FileScritto)]));
      PubblicaRegola(R.Nome, FileScritto, Valori);
    except
      on E: Exception do
        PubblicaLog(Format('Regola %s: errore scrittura file: %s', [R.Nome, E.Message]));
    end;
  end;
end;

procedure TKullmannPoller.GatewayErrore(Sender: TObject; const ErrorMsg: string);
begin
  if FLogGateway then
    PubblicaLog('Gateway: ' + ErrorMsg);
end;

// ---------------------------------------------------------------------------
// Notifiche verso il thread principale. Queue(...) associa la chiamata a
// questo thread: RemoveQueuedEvents(Self) nel destructor le scarta tutte.
// L'evento viene letto al momento dell'esecuzione (nel thread principale).
// ---------------------------------------------------------------------------

procedure TKullmannPoller.PubblicaValore(const ACodice, AValore: string; AValido: Boolean);
var
  C, V: string;
  Ok: Boolean;
begin
  C := ACodice;
  V := AValore;
  Ok := AValido;
  Queue(
    procedure
    begin
      if Assigned(FOnValore) then
        FOnValore(Self, C, V, Ok);
    end);
end;

procedure TKullmannPoller.PubblicaLog(const AMsg: string);
var
  M: string;
begin
  M := Format('[%s] %s', [FCfg.Id, AMsg]);
  Queue(
    procedure
    begin
      if Assigned(FOnLog) then
        FOnLog(Self, M);
    end);
end;

procedure TKullmannPoller.PubblicaConnessione(AConnesso: Boolean);
var
  Stato: Boolean;
begin
  Stato := AConnesso;
  Queue(
    procedure
    begin
      if Assigned(FOnConnessione) then
        FOnConnessione(Self, Stato);
    end);
end;

procedure TKullmannPoller.PubblicaRegola(const ARegola, AFile: string;
  const AValori: TArray<string>);
var
  R, F: string;
  V: TArray<string>;
begin
  R := ARegola;
  F := AFile;
  V := Copy(AValori);
  Queue(
    procedure
    begin
      if Assigned(FOnRegola) then
        FOnRegola(Self, R, F, V);
    end);
end;

procedure TKullmannPoller.PubblicaSaltoContatore(const ARegola: string; ADa, AA, APersi: Int64);
var
  R: string;
  Da, A, Persi: Int64;
begin
  R := ARegola;
  Da := ADa;
  A := AA;
  Persi := APersi;
  Queue(
    procedure
    begin
      if Assigned(FOnSaltoContatore) then
        FOnSaltoContatore(Self, R, Da, A, Persi);
    end);
end;

end.
