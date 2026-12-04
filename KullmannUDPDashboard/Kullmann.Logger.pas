unit Kullmann.Logger;

(*
  Scrittura su file CSV delle regole di log (TRegolaLog).
  Nessun thread e nessuna UI: viene chiamato solo dal thread di polling.

  Nome file: modello con segnaposto
    {data}     -> yyyymmdd
    {mese}     -> yyyymm
    {<codice>} -> valore corrente della variabile (es. {1102} = nome programma)

  Sessioni (TRegolaLog.NuovaSessione = True), come BuildOutputFileName del
  monitor FTP: al primo scritto dopo l'avvio e ogni volta che il nome
  risultante cambia (es. cambio programma) si apre una nuova sessione:
    20261123_PRG.csv, 20261123_PRG_1.csv, 20261123_PRG_2.csv ...
  Finche' il nome non cambia si continua a scrivere sullo stesso file.

  File condivisi: regole con la stessa Cartella e lo stesso NomeFile scrivono
  nella STESSA sessione (stesso file, stessa numerazione _N). In quel file
  c'e' la colonna "Regola" e l'intestazione unisce i codici per posizione:
    DataOra;Regola;4006/4007;4050/4051;Persi
*)

interface

uses
  System.SysUtils, System.Classes, System.IOUtils, System.Generics.Collections,
  Kullmann.Variabili;

type
  TRisolviValore = reference to function(const ACodice: string): string;

  TKullmannLogger = class
  private type
    TSessione = record
      NomeBase: string;   // percorso calcolato dal modello (senza numerazione)
      FileName: string;   // file effettivo della sessione (con eventuale _N)
    end;
    TGruppo = record
      Condiviso: Boolean;          // piu' regole sullo stesso file
      Intestazioni: TArray<string>; // colonne valori (codici uniti con '/')
      ConPersi: Boolean;           // almeno una regola ha ControlloContatore
    end;
  private
    FCartellaBase: string;
    FCorrente: TDictionary<string, string>;      // nome regola -> NomeBase corrente
    FSessioni: TDictionary<string, TSessione>;   // NomeBase (maiuscolo) -> sessione
    FGruppi: TDictionary<string, TGruppo>;       // nome regola -> gruppo del suo file
    function Gruppo(const ARegola: TRegolaLog): TGruppo;
    function UsataDaAltri(const ARegola, ANomeBase: string): Boolean;
    function EspandiModello(const AModello: string; const ARisolvi: TRisolviValore): string;
    function FileDaScrivere(const ARegola: TRegolaLog; const ARisolvi: TRisolviValore;
      out ANuovaSessione: Boolean): string;
  public
    constructor Create(const ACartellaBase: string);
    destructor Destroy; override;
    // da chiamare una volta con tutte le regole della macchina:
    // individua le regole che scrivono sullo stesso file
    procedure ImpostaRegole(const ARegole: TArray<TRegolaLog>);
    // scrive una riga (con intestazione se il file e' nuovo); ritorna il file scritto.
    // ANuovaSessione = True quando e' stato aperto un nuovo file di sessione.
    function Scrivi(const ARegola: TRegolaLog; const AValori: TArray<string>;
      const ARisolvi: TRisolviValore; out ANuovaSessione: Boolean): string;
  end;

// Conta le sessioni esistenti: Base+Est e Base_*+Est
// (non Base*+Est: il programma "P1" conterebbe anche i file di "P10")
function ContaSessioni(const ANomeBase, AEstensione: string): Integer;

implementation

function ContaSessioni(const ANomeBase, AEstensione: string): Integer;
var
  SR: TSearchRec;
begin
  Result := 0;
  if FileExists(ANomeBase + AEstensione) then
    Inc(Result);
  if FindFirst(ANomeBase + '_*' + AEstensione, faAnyFile and not faDirectory, SR) = 0 then
  try
    repeat
      Inc(Result);
    until FindNext(SR) <> 0;
  finally
    FindClose(SR);
  end;
end;

function PulisciNomeFile(const S: string): string;
var
  C: Char;
begin
  Result := '';
  for C in S do
    if (C < ' ') or CharInSet(C, ['\', '/', ':', '*', '?', '"', '<', '>', '|']) then
      Result := Result + '_'
    else
      Result := Result + C;
  Result := Trim(Result);
end;

{ TKullmannLogger }

constructor TKullmannLogger.Create(const ACartellaBase: string);
begin
  inherited Create;
  FCartellaBase := ACartellaBase;
  FSessioni := TDictionary<string, TSessione>.Create;
  FCorrente := TDictionary<string, string>.Create;
  FGruppi := TDictionary<string, TGruppo>.Create;
end;

destructor TKullmannLogger.Destroy;
begin
  FGruppi.Free;
  FCorrente.Free;
  FSessioni.Free;
  inherited;
end;

procedure TKullmannLogger.ImpostaRegole(const ARegole: TArray<TRegolaLog>);

  function ChiaveFile(const R: TRegolaLog): string;
  begin
    Result := AnsiUpperCase(ExcludeTrailingPathDelimiter(Trim(R.Cartella)) + '|' + Trim(R.NomeFile));
  end;

var
  I, J, K: Integer;
  G: TGruppo;
  Codici: TArray<string>;
begin
  FGruppi.Clear;
  for I := 0 to High(ARegole) do
  begin
    G := Default(TGruppo);
    for J := 0 to High(ARegole) do
    begin
      if ChiaveFile(ARegole[J]) <> ChiaveFile(ARegole[I]) then
        Continue;
      if J <> I then
        G.Condiviso := True;
      G.ConPersi := G.ConPersi or ARegole[J].ControlloContatore;
      Codici := ARegole[J].CodiciValori;
      if Length(Codici) > Length(G.Intestazioni) then
        SetLength(G.Intestazioni, Length(Codici));
      for K := 0 to High(Codici) do
        if G.Intestazioni[K] = '' then
          G.Intestazioni[K] := Codici[K]
        else if not SameText(G.Intestazioni[K], Codici[K]) then
          G.Intestazioni[K] := G.Intestazioni[K] + '/' + Codici[K];
    end;
    FGruppi.AddOrSetValue(ARegole[I].Nome, G);
  end;
end;

function TKullmannLogger.Gruppo(const ARegola: TRegolaLog): TGruppo;
begin
  // regola non registrata: file solo suo
  if not FGruppi.TryGetValue(ARegola.Nome, Result) then
  begin
    Result := Default(TGruppo);
    Result.Intestazioni := Copy(ARegola.CodiciValori);
    Result.ConPersi := ARegola.ControlloContatore;
  end;
end;

function TKullmannLogger.UsataDaAltri(const ARegola, ANomeBase: string): Boolean;
var
  P: TPair<string, string>;
begin
  for P in FCorrente do
    if (not SameText(P.Key, ARegola)) and SameText(P.Value, ANomeBase) then
      Exit(True);
  Result := False;
end;

function TKullmannLogger.EspandiModello(const AModello: string;
  const ARisolvi: TRisolviValore): string;
var
  P, Q: Integer;
  Token, Valore: string;
begin
  Result := '';
  P := 1;
  while P <= Length(AModello) do
  begin
    if AModello[P] = '{' then
    begin
      Q := Pos('}', AModello, P + 1);
      if Q = 0 then
      begin
        Result := Result + Copy(AModello, P, MaxInt);
        Break;
      end;
      Token := Copy(AModello, P + 1, Q - P - 1);
      if SameText(Token, 'data') then
        Valore := FormatDateTime('yyyymmdd', Now)
      else if SameText(Token, 'mese') then
        Valore := FormatDateTime('yyyymm', Now)
      else if Assigned(ARisolvi) then
        Valore := PulisciNomeFile(ARisolvi(Token))
      else
        Valore := '';
      if Valore = '' then
        Valore := 'ND';
      Result := Result + Valore;
      P := Q + 1;
    end
    else
    begin
      Result := Result + AModello[P];
      Inc(P);
    end;
  end;
end;

function TKullmannLogger.FileDaScrivere(const ARegola: TRegolaLog;
  const ARisolvi: TRisolviValore; out ANuovaSessione: Boolean): string;
var
  Cartella, NomeBase, Estensione: string;
  Sessione: TSessione;
  N: Integer;
begin
  ANuovaSessione := False;

  Cartella := ARegola.Cartella;
  if TPath.IsRelativePath(Cartella) then
    Cartella := TPath.Combine(FCartellaBase, Cartella);
  ForceDirectories(Cartella);

  NomeBase := TPath.Combine(Cartella, EspandiModello(ARegola.NomeFile, ARisolvi));

  if not ARegola.NuovaSessione then
    Exit(NomeBase);

  // la sessione e' del FILE, non della regola: le regole con lo stesso
  // nome calcolato scrivono nello stesso file
  if FSessioni.TryGetValue(AnsiUpperCase(NomeBase), Sessione) then
  begin
    // stessa sessione: il nome calcolato della regola non e' cambiato
    // oppure un'altra regola sta gia' scrivendo su questo file
    if FCorrente.ContainsKey(ARegola.Nome) and SameText(FCorrente[ARegola.Nome], NomeBase) then
      Exit(Sessione.FileName);
    if UsataDaAltri(ARegola.Nome, NomeBase) then
    begin
      FCorrente.AddOrSetValue(ARegola.Nome, NomeBase);
      Exit(Sessione.FileName);
    end;
    // il nome torna uguale a uno usato in passato (PRGA -> PRGB -> PRGA)
    // e nessuno lo sta usando: nuova sessione, come prima
  end;

  // nuova sessione: numero in base ai file gia' presenti
  Estensione := ExtractFileExt(NomeBase);
  N := ContaSessioni(ChangeFileExt(NomeBase, ''), Estensione);
  if N > 0 then
    Result := Format('%s_%d%s', [ChangeFileExt(NomeBase, ''), N, Estensione])
  else
    Result := NomeBase;

  Sessione.NomeBase := NomeBase;
  Sessione.FileName := Result;
  FSessioni.AddOrSetValue(AnsiUpperCase(NomeBase), Sessione);
  FCorrente.AddOrSetValue(ARegola.Nome, NomeBase);
  ANuovaSessione := True;
end;

function TKullmannLogger.Scrivi(const ARegola: TRegolaLog; const AValori: TArray<string>;
  const ARisolvi: TRisolviValore; out ANuovaSessione: Boolean): string;
var
  SB: TStringBuilder;
  I, NValori: Integer;
  G: TGruppo;
  Sep: string;
begin
  Result := FileDaScrivere(ARegola, ARisolvi, ANuovaSessione);
  G := Gruppo(ARegola);
  Sep := ARegola.Separatore;
  // AValori = valori della regola + eventuale "Persi" in fondo
  NValori := Length(ARegola.CodiciValori);

  SB := TStringBuilder.Create;
  try
    if not TFile.Exists(Result) then
    begin
      SB.Append('DataOra');
      if G.Condiviso then
        SB.Append(Sep).Append('Regola');
      for I := 0 to High(G.Intestazioni) do
        SB.Append(Sep).Append(G.Intestazioni[I]);
      if G.ConPersi then
        SB.Append(Sep).Append('Persi');
      SB.AppendLine;
    end;

    SB.Append(FormatDateTime('yyyy-mm-dd hh:nn:ss.zzz', Now));
    if G.Condiviso then
      SB.Append(Sep).Append(ARegola.Nome);
    // valori allineati alle colonne del file (vuoti se la regola ne ha meno)
    for I := 0 to High(G.Intestazioni) do
    begin
      SB.Append(Sep);
      if (I < NValori) and (I < Length(AValori)) then
        SB.Append(AValori[I]);
    end;
    if G.ConPersi then
    begin
      SB.Append(Sep);
      if ARegola.ControlloContatore and (Length(AValori) > NValori) then
        SB.Append(AValori[NValori]);
    end;
    SB.AppendLine;

    TFile.AppendAllText(Result, SB.ToString, TEncoding.UTF8);
  finally
    SB.Free;
  end;
end;

end.
