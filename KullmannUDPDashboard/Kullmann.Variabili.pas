unit Kullmann.Variabili;

(*
  Definizione delle variabili CAN-Open da leggere e delle regole di log,
  caricate da file INI.

  Formato di una variabile (sezione [<IdMacchina>.Variabili]):

    Codice = Node Index SubIndexStart SubIndexEnd DataSize ; Tipo ; IntervalloMs [; Decimali ; Descrizione ; UM]

    - indirizzo in esadecimale, separato da spazi    es. 08 4E80 01 01 01
    - Tipo: uint | int | bool | string | hex
    - IntervalloMs: ogni quanto leggerla; 0 = mai ciclicamente
      (viene letta solo quando serve a una regola di log)

  Formato di una regola (sezione [<IdMacchina>.Log.<Nome>]):

    Trigger   = codice della variabile che, quando CAMBIA, fa scrivere la riga
    Valori    = codici da scrivere (letti di nuovo al momento del cambio)
    Cartella  = cartella dei file (relativa all'exe se non assoluta)
    NomeFile  = modello: {data}=yyyymmdd, {mese}=yyyymm, {<codice>}=valore corrente
    Separatore= carattere separatore CSV (default ;)
    NuovaSessione = 1 (default): a ogni avvio e a ogni cambio del nome file
                    risultante si apre una nuova sessione numerata
                    (nome.csv, nome_1.csv, nome_2.csv ...)
    ControlloContatore = 1: il trigger e' un contatore; i salti (es. 10 -> 13)
                    vengono segnalati e scritti nella colonna "Persi"

  Sezione comune [<IdMacchina>.Log]:
    Elenco = nomi delle regole
    Cartella, NomeFile, Separatore, NuovaSessione, ControlloContatore
      = valori validi per TUTTE le regole; una regola li puo' ridefinire
        nella propria sezione. Regole con stessa Cartella e NomeFile
        scrivono nello stesso file (vedi Kullmann.Logger).
*)

interface

uses
  System.SysUtils, System.Classes, System.IniFiles, uFunzioniKullmann;

type
  TTipoVariabile = (tvUInt, tvInt, tvBool, tvString, tvHex);

  TDefVariabile = record
    Codice: string;
    NodeID: Byte;
    Index: Word;
    SubIndexStart: Byte;
    SubIndexEnd: Byte;
    DataSize: Byte;          // byte per ogni SubIndex
    Tipo: TTipoVariabile;
    IntervalloMs: Cardinal;  // 0 = letta solo su richiesta
    Decimali: Integer;       // valore / 10^Decimali (solo int/uint)
    Descrizione: string;
    UnitaMisura: string;
    function IsRange: Boolean;
    function Indirizzo: string;
  end;

  TRegolaLog = record
    Nome: string;
    CodiceTrigger: string;
    CodiciValori: TArray<string>;
    Cartella: string;
    NomeFile: string;
    Separatore: Char;
    NuovaSessione: Boolean;
    ControlloContatore: Boolean;
  end;

  TConfigMacchina = record
    Id: string;
    Nome: string;
    Host: string;
    Port: Integer;
    ReceiveTimeoutMs: Integer;
    MaxRetries: Integer;
    Variabili: TArray<TDefVariabile>;
    Regole: TArray<TRegolaLog>;
    function IndiceVariabile(const ACodice: string): Integer;
  end;

const
  SEPARATORE_RANGE = '|'; // separa i valori numerici letti da un range di SubIndex

function ParseDefVariabile(const ACodice, ATesto: string): TDefVariabile;
function DecodificaValore(const ADef: TDefVariabile; const AData: TBytes): string;
function CaricaConfigMacchine(const AFileIni: string): TArray<TConfigMacchina>;

implementation

uses
  System.Math;

const
  NomiTipo: array [TTipoVariabile] of string = ('uint', 'int', 'bool', 'string', 'hex');

function HexToInt(const S: string): Integer;
begin
  Result := StrToInt('$' + Trim(S));
end;

function TipoDaTesto(const S: string): TTipoVariabile;
var
  T: TTipoVariabile;
begin
  for T := Low(TTipoVariabile) to High(TTipoVariabile) do
    if SameText(Trim(S), NomiTipo[T]) then
      Exit(T);
  raise EConvertError.CreateFmt('Tipo variabile sconosciuto: "%s"', [S]);
end;

function SplitElenco(const S: string): TArray<string>;
var
  Parti: TArray<string>;
  P: string;
begin
  Result := nil;
  Parti := S.Split([',']);
  for P in Parti do
    if Trim(P) <> '' then
      Result := Result + [Trim(P)];
end;

{ TDefVariabile }

function TDefVariabile.IsRange: Boolean;
begin
  Result := SubIndexEnd > SubIndexStart;
end;

function TDefVariabile.Indirizzo: string;
begin
  Result := Format('%.2x %.4x %.2x %.2x %.2x',
    [NodeID, Index, SubIndexStart, SubIndexEnd, DataSize]);
end;

{ TConfigMacchina }

function TConfigMacchina.IndiceVariabile(const ACodice: string): Integer;
var
  I: Integer;
begin
  for I := 0 to High(Variabili) do
    if SameText(Variabili[I].Codice, ACodice) then
      Exit(I);
  Result := -1;
end;

function ParseDefVariabile(const ACodice, ATesto: string): TDefVariabile;
var
  Campi, Ind: TArray<string>;
  Valore: Integer;
begin
  Result := Default(TDefVariabile);
  Result.Codice := Trim(ACodice);

  Campi := ATesto.Split([';']);
  if Length(Campi) < 3 then
    raise EConvertError.CreateFmt(
      'Variabile %s: formato atteso "Node Index SubStart SubEnd DataSize;Tipo;IntervalloMs"', [ACodice]);

  Ind := Trim(Campi[0]).Split([' ', #9], TStringSplitOptions.ExcludeEmpty);
  if Length(Ind) <> 5 then
    raise EConvertError.CreateFmt(
      'Variabile %s: indirizzo "%s" non valido (attesi 5 campi esadecimali)', [ACodice, Campi[0]]);

  try
{    Result.NodeID := HexToInt(Ind[0]);
    Result.Index := HexToInt(Ind[1]);
    Result.SubIndexStart := HexToInt(Ind[2]);
    Result.SubIndexEnd := HexToInt(Ind[3]);
    Valore := HexToInt(Ind[4]);
 }
    Result.NodeID := StrtoInt('$' + Ind[0]);
    Result.Index := StrtoInt('$' + Ind[1]);
    Result.SubIndexStart := StrtoInt('$' + Ind[2]);
    Result.SubIndexEnd := StrtoInt('$' + Ind[3]);
    Valore := strtoint(Ind[4]);


  except
    on E: EConvertError do
      raise EConvertError.CreateFmt('Variabile %s: indirizzo "%s" non esadecimale', [ACodice, Campi[0]]);
  end;

  if Result.SubIndexEnd < Result.SubIndexStart then
    raise EConvertError.CreateFmt('Variabile %s: SubIndexEnd < SubIndexStart', [ACodice]);
  if (Valore < 1) or (Valore > 8) then
    raise EConvertError.CreateFmt('Variabile %s: DataSize deve essere tra 1 e 8', [ACodice]);
  Result.DataSize :=  Valore;

  Result.Tipo := TipoDaTesto(Campi[1]);
  Result.IntervalloMs := StrToInt(Trim(Campi[2]));

  if Length(Campi) > 3 then
    Result.Decimali := StrToIntDef(Trim(Campi[3]), 0);
  if Length(Campi) > 4 then
    Result.Descrizione := Trim(Campi[4]);
  if Length(Campi) > 5 then
    Result.UnitaMisura := Trim(Campi[5]);
end;

// I byte arrivano gia' con il piu' significativo per primo
// (TGetewayKullmann.ParseCANOpenResponse li inverte).
function DecodificaNumero(const ADef: TDefVariabile; const AData: TBytes;
  AStart, ALen: Integer): string;
var
  V: UInt64;
  S: Int64;
  I: Integer;
begin
  V := 0;
  for I := AStart to AStart + ALen - 1 do
    V := (V shl 8) or AData[I];

  case ADef.Tipo of
    tvBool:
      begin
        if V <> 0 then
          Result := 'TRUE'
        else
          Result := 'FALSE';
        Exit;
      end;
    tvHex:
      Exit(IntToHex(V, ALen * 2));
    tvInt:
      // estensione del segno sulla dimensione reale del dato
      if (ALen < 8) and ((V and (UInt64(1) shl (ALen * 8 - 1))) <> 0) then
        S := Int64(V) - Int64(UInt64(1) shl (ALen * 8))
      else
        S := Int64(V);
  else
    S := Int64(V);
  end;

  if ADef.Decimali > 0 then
    Result := FormatFloat('0.' + StringOfChar('0', ADef.Decimali),
      S / IntPower(10, ADef.Decimali))
  else
    Result := IntToStr(S);
end;

function DecodificaValore(const ADef: TDefVariabile; const AData: TBytes): string;
var
  N, Blocco, I: Integer;
  Parti: TArray<string>;
  SB: TStringBuilder;
  B: Byte;
begin
  if Length(AData) = 0 then
    Exit('');

  if ADef.Tipo = tvString then
  begin
    SB := TStringBuilder.Create;
    try
      result := TFunzioniKullmann.HexToString(AData, true);
{      for B in AData do
      begin
        if B = 0 then
          Break;
        SB.Append(Char(B));
      end;
      Result := Trim(SB.ToString);
      }
    finally
      SB.Free;
    end;
    Exit;
  end;

  N := ADef.SubIndexEnd - ADef.SubIndexStart + 1;
  if N <= 1 then
    Exit(DecodificaNumero(ADef, AData, 0, Length(AData)));

  // range numerico: un valore per SubIndex
  Blocco := Length(AData) div N;
  if Blocco = 0 then
    Exit('');
  SetLength(Parti, N);
  for I := 0 to N - 1 do
    Parti[I] := DecodificaNumero(ADef, AData, I * Blocco, Blocco);
  Result := string.Join(SEPARATORE_RANGE, Parti);
end;

function CaricaConfigMacchine(const AFileIni: string): TArray<TConfigMacchina>;
var
  Ini: TMemIniFile;
  Chiavi: TStringList;
  Id, NomeRegola, Sez, Sep, Codice: string;
  SezComune, ComCartella, ComNomeFile, ComSeparatore: string;
  ComNuovaSessione, ComControllo: Boolean;
  M: TConfigMacchina;
  R: TRegolaLog;
  I: Integer;
begin
  Result := nil;
  if not FileExists(AFileIni) then
    raise Exception.CreateFmt('File di configurazione non trovato: %s', [AFileIni]);

  Ini := TMemIniFile.Create(AFileIni, TEncoding.UTF8);
  Chiavi := TStringList.Create;
  try
    for Id in SplitElenco(Ini.ReadString('Macchine', 'Elenco', '')) do
    begin
      M := Default(TConfigMacchina);
      M.Id := Id;
      M.Nome := Ini.ReadString(Id, 'Nome', Id);
      M.Host := Ini.ReadString(Id, 'Host', '');
      M.Port := Ini.ReadInteger(Id, 'Port', 0);
      M.ReceiveTimeoutMs := Ini.ReadInteger(Id, 'ReceiveTimeoutMs', 200);
      M.MaxRetries := Ini.ReadInteger(Id, 'MaxRetries', 1);

      if (M.Host = '') or (M.Port <= 0) then
        raise Exception.CreateFmt('Macchina %s: Host/Port mancanti', [Id]);

      // variabili
      Chiavi.Clear;
      Ini.ReadSection(Id + '.Variabili', Chiavi);
      SetLength(M.Variabili, Chiavi.Count);
      for I := 0 to Chiavi.Count - 1 do
        M.Variabili[I] := ParseDefVariabile(Chiavi[I],
          Ini.ReadString(Id + '.Variabili', Chiavi[I], ''));

      // regole di log: [<Id>.Log] contiene l'elenco e le impostazioni comuni,
      // [<Id>.Log.<Nome>] il Trigger, i Valori e le eventuali eccezioni
      SezComune := Id + '.Log';
      ComCartella := Ini.ReadString(SezComune, 'Cartella', 'Log\' + Id);
      ComNomeFile := Ini.ReadString(SezComune, 'NomeFile', '');
      ComSeparatore := Ini.ReadString(SezComune, 'Separatore', ';');
      ComNuovaSessione := Ini.ReadBool(SezComune, 'NuovaSessione', True);
      ComControllo := Ini.ReadBool(SezComune, 'ControlloContatore', False);

      for NomeRegola in SplitElenco(Ini.ReadString(SezComune, 'Elenco', '')) do
      begin
        Sez := Id + '.Log.' + NomeRegola;
        R := Default(TRegolaLog);
        R.Nome := NomeRegola;
        R.CodiceTrigger := Trim(Ini.ReadString(Sez, 'Trigger', ''));
        R.CodiciValori := SplitElenco(Ini.ReadString(Sez, 'Valori', ''));
        R.Cartella := Ini.ReadString(Sez, 'Cartella', ComCartella);
        if ComNomeFile <> '' then
          R.NomeFile := Ini.ReadString(Sez, 'NomeFile', ComNomeFile)
        else
          R.NomeFile := Ini.ReadString(Sez, 'NomeFile', '{data}_' + NomeRegola + '.csv');
        Sep := Ini.ReadString(Sez, 'Separatore', ComSeparatore);
        if Sep = '' then
          R.Separatore := ';'
        else
          R.Separatore := Sep[1];
        R.NuovaSessione := Ini.ReadBool(Sez, 'NuovaSessione', ComNuovaSessione);
        R.ControlloContatore := Ini.ReadBool(Sez, 'ControlloContatore', ComControllo);

        if M.IndiceVariabile(R.CodiceTrigger) < 0 then
          raise Exception.CreateFmt('Macchina %s, regola %s: variabile trigger "%s" non definita',
            [Id, NomeRegola, R.CodiceTrigger]);
        if Length(R.CodiciValori) = 0 then
          raise Exception.CreateFmt('Macchina %s, regola %s: nessun valore da scrivere',
            [Id, NomeRegola]);
        for Codice in R.CodiciValori do
          if M.IndiceVariabile(Codice) < 0 then
            raise Exception.CreateFmt('Macchina %s, regola %s: variabile "%s" non definita',
              [Id, NomeRegola, Codice]);

        M.Regole := M.Regole + [R];
      end;

      Result := Result + [M];
    end;
  finally
    Chiavi.Free;
    Ini.Free;
  end;
end;

end.
