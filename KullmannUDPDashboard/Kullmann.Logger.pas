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
  private
    FCartellaBase: string;
    FSessioni: TDictionary<string, TSessione>; // nome regola -> sessione corrente
    function EspandiModello(const AModello: string; const ARisolvi: TRisolviValore): string;
    function FileDaScrivere(const ARegola: TRegolaLog; const ARisolvi: TRisolviValore;
      out ANuovaSessione: Boolean): string;
  public
    constructor Create(const ACartellaBase: string);
    destructor Destroy; override;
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
end;

destructor TKullmannLogger.Destroy;
begin
  FSessioni.Free;
  inherited;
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

  // stessa sessione: il nome calcolato non e' cambiato
  if FSessioni.TryGetValue(ARegola.Nome, Sessione) and SameText(Sessione.NomeBase, NomeBase) then
    Exit(Sessione.FileName);

  // nuova sessione: numero in base ai file gia' presenti
  Estensione := ExtractFileExt(NomeBase);
  N := ContaSessioni(ChangeFileExt(NomeBase, ''), Estensione);
  if N > 0 then
    Result := Format('%s_%d%s', [ChangeFileExt(NomeBase, ''), N, Estensione])
  else
    Result := NomeBase;

  Sessione.NomeBase := NomeBase;
  Sessione.FileName := Result;
  FSessioni.AddOrSetValue(ARegola.Nome, Sessione);
  ANuovaSessione := True;
end;

function TKullmannLogger.Scrivi(const ARegola: TRegolaLog; const AValori: TArray<string>;
  const ARisolvi: TRisolviValore; out ANuovaSessione: Boolean): string;
var
  SB: TStringBuilder;
  I: Integer;
begin
  Result := FileDaScrivere(ARegola, ARisolvi, ANuovaSessione);

  SB := TStringBuilder.Create;
  try
    if not TFile.Exists(Result) then
    begin
      SB.Append('DataOra');
      for I := 0 to High(ARegola.CodiciValori) do
        SB.Append(ARegola.Separatore).Append(ARegola.CodiciValori[I]);
      if ARegola.ControlloContatore then
        SB.Append(ARegola.Separatore).Append('Persi');
      SB.AppendLine;
    end;

    SB.Append(FormatDateTime('yyyy-mm-dd hh:nn:ss.zzz', Now));
    for I := 0 to High(AValori) do
      SB.Append(ARegola.Separatore).Append(AValori[I]);
    SB.AppendLine;

    TFile.AppendAllText(Result, SB.ToString, TEncoding.UTF8);
  finally
    SB.Free;
  end;
end;

end.
