unit GetewayKullmann;

interface

uses
  System.Classes, System.SysUtils, IdUDPClient, System.Generics.Collections,
  System.SyncObjs, System.Threading, IdBaseComponent, IdComponent, IdUDPBase,
  IdGlobal, System.math, idstack, System.DateUtils,System.Diagnostics, IdException;

type
  TErrorEvent = procedure(Sender: TObject; const ErrorMsg: string) of object;
  TLogEvent = procedure(Sender: TObject; const Msg: string) of object;


  // Enumerazioni per CAN-Open
  TCANOpenOperation = (
    CO_OPCODE_SDO_CMDWRITE = $01,
    CO_OPCODE_SDO_CMDREAD = $02,
    CO_OPCODE_SDO_REPLY = $10);

  TCANOpenStatus = (
    CO_STATUS_SDO_OK = $00,
    CO_STATUS_SDO_TIMEOUT = $01,
    CO_STATUS_SDO_INDEX = $10,
    CO_STATUS_SDO_SUBINDEX = $11,
    CO_STATUS_SDO_SIZE = $20,
     CO_STATUS_SDO_VALUE = $21);

  // Enumerazioni per UWC-CAN
  TUWCCANOperation = (
    UCAN_OPCODE_SDO_CMDWRITE = $81,
    UCAN_OPCODE_SDO_CMDREAD = $82,
    UCAN_OPCODE_SDO_REPLY = $90);

  TUWCCANStatus = (
    UCAN_STATUS_SDO_OK = $80,
    UCAN_STATUS_SDO_TIMEOUT = $81,
    UCAN_STATUS_SDO_INDEX = $90,
    UCAN_STATUS_SDO_OFFSET = $91,
    UCAN_STATUS_SDO_SIZE = $A0,
    UCAN_STATUS_SDO_VALUE = $A1,
    UCAN_STATUS_SDO_CHANNEL = $A2,
    UCAN_STATUS_SDO_OPERATION = $B0,
    UCAN_STATUS_SDO_NODEID = $B1,
    UCAN_STATUS_SDO_NOTPOSSIBLE = $C0);

  TProtocolMode = (pmCANOpen, pmUWCCAN);

  // Tipi pubblici per facilità d'uso
  TCANOpenOpCode = TCANOpenOperation;
  TCANOpenStatusCode = TCANOpenStatus;
  TUWCCANOpCode = TUWCCANOperation;
  TUWCCANStatusCode = TUWCCANStatus;

  // Struttura record CAN-Open (packed = nessun padding, byte consecutivi per protocollo UDP)
  TCANOpenRecord = packed record
    Operation: Byte;
    Status: Byte;
    BlockNumber: Byte;
    DataSize: Byte;
    NodeID: Byte;
    IndexLo: Byte;
    IndexHI: Byte;
    SubIndex: Byte;
    Spare: array [0 .. 3] of Byte;
    DataBytes: array [0 .. 7] of Byte;
  end;

  // Struttura record UWC-CAN (packed = nessun padding, byte consecutivi per protocollo UDP)
  TUWCCANRecord = packed record
    Operation: Byte;
    Status: Byte;
    BlockNumber: Byte;
    DataSize: Byte;
    NodeID: Byte;
    MUX: Byte;
    DataByteOffset: Byte;
    Channel: Byte;
    Spare: array [0 .. 3] of Byte;
    DataBytes: array [0 .. 7] of Byte;
  end;



  // Callback per operazioni asincrone
//  TAsyncResponseCallback = procedure(Success: Boolean; Status: Byte;
//    const Data: array of Byte; UserData: Pointer) of object;
  TAsyncResponseCallback = procedure(Success: Boolean; Status: Byte; const Data: Tarray<Byte>) of object;

  TAsyncResponseWriteCallback = procedure(CodProprieta: String; Success: Boolean; Status: Byte; const Data: Tarray<Byte>) of object;
  TAsyncResponseWriteCallbackConValore = procedure(
    CodProprieta: String;
    Success: Boolean;
    Status: Byte;
    const ValoreDaStoricizzare: String
  ) of object;



  TResponseCallbackTask = procedure(Success: Boolean; Status: Byte; const Data: Tarray<Byte>) of object;
  TResponseCodicePropietaCallbackTask = procedure( CodProprieta : string; Success: Boolean; Status: Byte; const Data: Tarray<Byte>) of object;


  TGetewayKullmann = class(Tcomponent)
  private
    FUdpClient: TIdUDPClient;
    FProtocolMode: TProtocolMode;
    FPort: Integer;
    FHost: String;
    FBlockNumber: Byte;

    FSocketLock: TCriticalSection;
    FLock: TCriticalSection;
    FActive: Boolean;
    FReceiveTimeOut: Integer;
    FMaxRetries: Integer;
    FCancelReceive: Boolean;
    FOnError: TErrorEvent;
    FOnLog: TLogEvent;

    procedure ParseCANOpenResponse(const AData: TIdBytes; out Status: Byte; out BlockNum: Byte; out Data: TBytes);
    procedure ParseUWCCANResponse(const AData: TIdBytes; out Status: Byte;  out BlockNum: Byte; out Data: TBytes);
    function BuildCANOpenPacket(Operation: TCANOpenOperation; BlockNum: Byte ;  DataSize: Byte; NodeID: Byte; Index: word; SubIndex: Byte; const Data: array of Byte ) : TIdBytes;
    function BuildUWCCANPacket (Operation: TUWCCANOperation; BlockNum: Byte;  DataSize: Byte; NodeID: Byte; MUX: Byte; DataByteOffset: Byte;   Channel: Byte; const Data: array of Byte): TIdBytes;
    // Confronto silenzioso (CompareChecksum fa DoError a ogni mismatch)
    function ChecksumUguale(const A, B: TIdBytes): Boolean;
    function SendAndWaitResponse(const Packet: TIdBytes; const Checksum: TIdBytes; out Status: Byte; out Data: TBytes): Boolean;
    procedure DoLog(const Msg: string);
    procedure DoError(const ErrorMsg: string);
    function CompareChecksum(const Previsti, Ricevuti: TIdBytes): Boolean;
  public
    constructor Create(AOwner: Tcomponent); override;
    destructor Destroy; override;

    procedure Connect;
    procedure Disconnect;
    function IsConnected: Boolean;

//////////////////////////////////////////////////////////////////////
    // PROCOTOCOLLO CAN-Open
//////////////////////////////////////////////////////////////////////
///
    // METODI SINCRONI CAN-Open
    // METODI READ SINCRONI CAN-Open
    function CANOpenReadSync(NodeID: Byte; Index: Word; SubIndex: Byte;  DataSize: Byte; out Data: TBytes; out Status: Byte): Boolean;
    function CANOpenReadRangeSync(NodeID: Byte;Index: Word; SubIndexStart: Byte;  SubIndexEnd: Byte; DataSize: Byte;  out AllData: TBytes; out LastStatus: Byte ): Boolean;
    // METODI WRITE SINCRONI CAN-Open
    function CANOpenWriteSync(NodeID: Byte; Index: Word; SubIndex: Byte; DataSize: Byte; const Data: array of Byte; out Status: Byte): Boolean;
    function CANOpenWriteRangeSync(NodeID: Byte;Index: Word; SubIndexStart: Byte;  SubIndexEnd: Byte;  DataSize: Byte;  const Data: array of Byte;  out LastStatus: Byte;  out SuccessCount: Integer): Boolean;

    // Metodi sincroni in TTask (non bloccano UI) - CAN-Open
    // METODI WRITE IN TTASK CAN-Open
    procedure CANOpenWriteTask(NodeID: Byte; Index: Word; SubIndex: Byte; DataSize: Byte; const Data: array of Byte; Callback: TAsyncResponseCallback); overload;
    procedure CANOpenWriteTask(CodiceProprieta: string;NodeID: Byte; Index: Word; SubIndex: Byte; DataSize: Byte; const Data: array of Byte;ValoreDaStoricizzare :string; Callback: TAsyncResponseWriteCallbackConValore); overload;
    procedure CANOpenWriteRangeTask(NodeID: Byte;Index: Word;SubIndexStart: Byte;SubIndexEnd: Byte;DataSize: Byte;const Data: array of Byte;  Callback: TAsyncResponseCallback); overload;
    procedure CANOpenWriteRangeTask(CodiceProprieta: string;NodeID: Byte;Index: Word;SubIndexStart: Byte;SubIndexEnd: Byte;DataSize: Byte;  const Data: array of Byte;  ValoreDaStoricizzare: string;  Callback: TAsyncResponseWriteCallbackConValore); overload;

    // METODI READ IN TTASK CAN-Open
    procedure CANOpenReadTask(NodeID: Byte; Index: Word; SubIndex: Byte;  DataSize: Byte; Callback: TResponseCallbackTask); overload;
    procedure CANOpenReadRangeTask(NodeID: Byte; Index: Word; SubIndexStart: Byte; SubIndexEnd: Byte; DataSize: Byte; Callback: TResponseCallbackTask); overload;
    procedure CANOpenReadTask(CodiceProprieta : String;  NodeID: Byte; Index: Word; SubIndex: Byte;  DataSize: Byte; Callback: TResponseCodicePropietaCallbackTask); overload;
    procedure CANOpenReadRangeTask(CodiceProprieta : String;  NodeID: Byte; Index: Word; SubIndexStart: Byte; SubIndexEnd: Byte; DataSize: Byte; Callback: TResponseCodicePropietaCallbackTask); overload;

//////////////////////////////////////////////////////////////////////
    // FINE CAN-Open
//////////////////////////////////////////////////////////////////////







//////////////////////////////////////////////////////////////////////
     // PROTOCOLLO UWC-CAN
//////////////////////////////////////////////////////////////////////

    // Metodi sincroni UWC-CAN
    // METODI READ SINCRONI UWC-CAN
    function UWCCANReadSync(NodeID: Byte; MUX: Byte; DataByteOffset: Byte; Channel: Byte; DataSize: Byte; out Data: TBytes; out Status: Byte): Boolean;
    function UWCCANReadRangeSync(NodeID: Byte;MUX: Byte;DataByteOffset: Byte;ChannelStart: Byte;ChannelEnd: Byte;DataSize: Byte; out AllData: TBytes; out LastStatus: Byte ): Boolean;

    // METODI WRITE SINCRONI UWC-CAN
    function UWCCANWriteSync(NodeID: Byte; MUX: Byte; DataByteOffset: Byte; Channel: Byte; DataSize: Byte; const Data: array of Byte; out Status: Byte): Boolean;
    function UWCCANWriteRangeSync(NodeID: Byte;MUX: Byte;DataByteOffset: Byte;ChannelStart: Byte;ChannelEnd: Byte;DataSize: Byte;const Data: array of Byte;  out LastStatus: Byte;  out SuccessCount: Integer): Boolean;

    // Metodi sincroni in TTask (non bloccano UI) - UWC-CAN
    // METODI WRITE IN TTASK UWC-CAN
    procedure UWCCANWriteTask(NodeID: Byte; MUX: Word; DataByteOffset: Byte; Channel: Byte; DataSize: Byte; const Data: array of Byte; Callback: TAsyncResponseCallback );overload;
    procedure UWCCANWriteTask(CodiceProprieta : string; NodeID: Byte; MUX: Word; DataByteOffset: Byte; Channel: Byte; DataSize: Byte; const Data: array of Byte; ValoreDaStoricizzare :string; Callback: TAsyncResponseWriteCallbackConValore );overload;
    procedure UWCCANWriteRangeTask(NodeID: Byte;MUX: Word;DataByteOffset: Byte;ChannelStart: Byte;ChannelEnd: Byte;DataSize: Byte;const Data: array of Byte;Callback: TAsyncResponseCallback); overload;
    procedure UWCCANWriteRangeTask(CodiceProprieta: string;NodeID: Byte;MUX: Word;DataByteOffset: Byte;ChannelStart: Byte;ChannelEnd: Byte; DataSize: Byte; const Data: array of Byte;  ValoreDaStoricizzare: string; Callback: TAsyncResponseWriteCallbackConValore); overload;


    // METODI READ IN TTASK UWC-CAN
    procedure UWCCANReadTask(NodeID: Byte; MUX: Word; DataByteOffset: Byte; Channel: Byte; DataSize: Byte; Callback: TResponseCallbackTask);overload;
    procedure UWCCANReadTask(CodiceProprieta : string;NodeID: Byte; MUX: Word; DataByteOffset: Byte; Channel: Byte; DataSize: Byte; Callback: TResponseCodicePropietaCallbackTask);overload;
    procedure UWCCANReadRangeTask(NodeID: Byte; MUX: Word; DataByteOffset: Byte; ChannelStart: Byte;ChannelEnd: Byte;  DataSize: Byte; Callback: TResponseCallbackTask);overload;
    procedure UWCCANReadRangeTask(CodiceProprieta : string;NodeID: Byte; MUX: Word; DataByteOffset: Byte; ChannelStart: Byte;ChannelEnd: Byte; DataSize: Byte; Callback: TResponseCodicePropietaCallbackTask);overload;




//////////////////////////////////////////////////////////////////////
     // FINE UWC-CAN
//////////////////////////////////////////////////////////////////////

    property Active: Boolean read FActive;

  published
    property Host: String Read FHost write FHost;
    property Port: Integer Read FPort write FPort;
    property ReceiveTimeOut: Integer Read FReceiveTimeOut write FReceiveTimeOut;
    // property ProtocolMode: TProtocolMode read FProtocolMode write FProtocolMode default pmCANOpen;
    property ProtocolMode: TProtocolMode read FProtocolMode write FProtocolMode  default pmCANOpen;
    property MaxRetries: Integer read FMaxRetries write FMaxRetries default 3;
    property OnError: TErrorEvent read FOnError write FOnError;
    property OnLog: TLogEvent read FOnLog write FOnLog;
  end;

procedure Register;



// ═══════════════════════════════════════════════════════════════════════════
// Funzioni Helper per convertire Status in stringhe
// ═══════════════════════════════════════════════════════════════════════════

  // Converte status code CAN-Open in stringa descrittiva
  function CANOpenStatusToString(Status: Byte): string;

  // Converte status code UWC-CAN in stringa descrittiva
  function UWCCANStatusToString(Status: Byte): string;

  // Converte status code in stringa con nome simbolico
  function CANOpenStatusToSymbolicName(Status: Byte): string;
  function UWCCANStatusToSymbolicName(Status: Byte): string;

  // Verifica se lo status indica successo
  function IsStatusOK(Status: Byte; ProtocolMode: TProtocolMode): Boolean;


// ═══════════════════════════════════════════════════════════════════════════
// Funzioni Helper per conversione dati stringa in array bytes
// ═══════════════════════════════════════════════════════════════════════════

// converte 2 caratteri a word
function Convert2CharToWord(const S: string): Word;

// valore intero in array bytes
function IntToArrayOfBytes(const Value, LunghezzaArray : integer ; const MsbFisrt : boolean ) :tbytes;

function ValueToByteArray(const AValue, ALunghezzaArray : integer ; const AMsb : boolean ) :tbytes;

// inverto un array di byte (cioè passare da LSB→MSB o viceversa):
procedure ReverseBytes(var Bytes: TBytes);

function BytesToHex(const ABytes: TIdBytes; ALength: Integer): string;




implementation

procedure Register;
begin
  RegisterComponents('Sorma Componenti', [TGetewayKullmann]);
end;


// ═══════════════════════════════════════════════════════════════════════════
// Implementazione funzioni helper per Status
// ═══════════════════════════════════════════════════════════════════════════

function CANOpenStatusToString(Status: Byte): string;
begin
  case Status of
    $00: Result := 'Operazione completata con successo';
    $01: Result := 'Timeout - Nessuna risposta dal nodo CAN';
    $10: Result := 'Errore: Index non esistente';
    $11: Result := 'Errore: SubIndex non esistente';
    $20: Result := 'Errore: Dimensione variabile non corretta';
    $21: Result := 'Errore: Valore fuori range';

    $99: Result := 'Error: No response';
  else
    Result := Format('Errore sconosciuto (0x%s)', [IntToHex(Status, 2)]);
  end;
end;

function UWCCANStatusToString(Status: Byte): string;
begin
  case Status of
    $80: Result := 'Operazione completata con successo';
    $81: Result := 'Timeout - Nessuna risposta dal nodo UWC';
    $90: Result := 'Errore: MUX non esistente';
    $91: Result := 'Errore: Offset invalido';
    $A0: Result := 'Errore: Dimensione variabile non corretta';
    $A1: Result := 'Errore: Valore fuori range';
    $A2: Result := 'Errore: Channel fuori range';
    $B0: Result := 'Errore: Operation fuori range';
    $B1: Result := 'Errore: NodeId fuori range';
    $C0: Result := 'Errore: Not possible';

    $99: Result := 'Error: No response';


  else
    Result := Format('Errore sconosciuto (0x%s)', [IntToHex(Status, 2)]);
  end;

end;

function CANOpenStatusToSymbolicName(Status: Byte): string;
begin
  case Status of
    $00: Result := 'CO_STATUS_SDO_OK';
    $01: Result := 'CO_STATUS_SDO_TIMEOUT';
    $10: Result := 'CO_STATUS_SDO_INDEX';
    $11: Result := 'CO_STATUS_SDO_SUBINDEX';
    $20: Result := 'CO_STATUS_SDO_SIZE';
    $21: Result := 'CO_STATUS_SDO_VALUE';
  else
    Result := Format('UNKNOWN_STATUS_0x%s', [IntToHex(Status, 2)]);
  end;
end;

function UWCCANStatusToSymbolicName(Status: Byte): string;
begin
  case Status of
    $80: Result := 'UCAN_STATUS_SDO_OK';
    $81: Result := 'UCAN_STATUS_SDO_TIMEOUT';
    $90: Result := 'UCAN_STATUS_SDO_INDEX';
    $91: Result := 'UCAN_STATUS_SDO_OFFSET';
    $A0: Result := 'UCAN_STATUS_SDO_SIZE';
    $A1: Result := 'UCAN_STATUS_SDO_VALUE';
    $A2: Result := 'UCAN_STATUS_SDO_CHANNEL';
    $B0: Result := 'UCAN_STATUS_SDO_OPERATION';
    $B1: Result := 'UCAN_STATUS_SDO_NODEID';
    $C0: Result := 'UCAN_STATUS_SDO_NOTPOSSIBLE';
  else
    Result := Format('UNKNOWN_STATUS_0x%s', [IntToHex(Status, 2)]);
  end;
end;

function IsStatusOK(Status: Byte; ProtocolMode: TProtocolMode): Boolean;
begin
  if ProtocolMode = pmCANOpen then
    Result := (Status = $00)
  else
    Result := (Status = $80);
end;

// converte 2 caratteri a word
function Convert2CharToWord(const S: string): Word;
var c1, c2 : char;
begin
  c1 := #0;
  c2 := #0;
  if Length(S) > 2 then
    raise Exception.Create('Inserire al massimo 2 caratteri.');

  If Length(s) = 0 then
  begin
    c1 := #0;
    c2 := #0;
  end
  else If Length(s) = 1 then
  begin
    c1 := S[1];
    c2 := #0;
  end
  else If Length(s) = 2 then
  begin
    c1 := S[1];
    c2 := S[2];
  end;

//  Result := (Ord(S[1]) shl 8) or Ord(S[2]);
  Result := (Ord(c1) shl 8) or Ord(c2);
end;


// stringa in array bytes
function IntToArrayOfBytes(const Value, LunghezzaArray : integer; const MsbFisrt : boolean) :tBYtes;
var i : integer;
    appo : integer;
begin
  SetLength(result , LunghezzaArray);
  // Estrae i n byte in ordine MSB first
  if MsbFisrt then
  begin
    appo := LunghezzaArray -1  ;
    for I := 0 to  LunghezzaArray -1  do
    begin
      result[i] := (Value shr (appo*8)) and $FF; // Byte più significativo
      dec(appo);
    end;
      (*
  Bytes[0] := (Value shr 24) and $FF; // Byte più significativo
  Bytes[1] := (Value shr 16) and $FF;
  Bytes[2] := (Value shr 8)  and $FF;
  Bytes[3] := Value and $FF;          // Byte meno significativo
      *)
  end
  else
  begin
    for I := 0 to  LunghezzaArray -1  do
      result[i] := (Value shr (i*8)) and $FF; // Byte più significativo
(*  Bytes[0] := Value and $FF;          // Byte meno significativo
  Bytes[1] := (Value shr 8)  and $FF;
  Bytes[2] := (Value shr 16) and $FF;
  Bytes[3] := (Value shr 24) and $FF;
  *)
  end;
  //  Result := (Ord(C1) shl 8) or Ord(C2);
    {
  Bytes[0] := (Value shr 24) and $FF; // Byte più significativo
  Bytes[1] := (Value shr 16) and $FF;
  Bytes[2] := (Value shr 8)  and $FF;
  Bytes[3] := Value and $FF;          // Byte meno significativo

  Bytes[0] := Value and $FF;          // Byte meno significativo
  Bytes[1] := (Value shr 8)  and $FF;
  Bytes[2] := (Value shr 16) and $FF;
  Bytes[3] := (Value shr 24) and $FF; // Byte più significativo
  }
end;

function ValueToByteArray(const AValue, ALunghezzaArray : integer ; const AMsb : boolean ) :tbytes;
var
  i: Integer;
  lValue : integer;
begin
  lvalue := AValue;
  SetLength(Result, ALunghezzaArray);

  if NOT AMSB then
  begin
    // LSB first (Little-endian)
    for i := 0 to ALunghezzaArray - 1 do
    begin
      Result[ALunghezzaArray - 1 - i] := Byte(LValue and $FF);
      LValue := LValue shr 8;
    end;
  end
  else
  begin
    // MSB first (Big-endian)

    for i := 0 to ALunghezzaArray - 1 do
    begin
      Result[i] := Byte(LValue and $FF);
      LValue := LValue shr 8;
    end;
  end;
end;

function BytesToHex(const ABytes: TIdBytes; ALength: Integer): string;
var
  i: Integer;
begin
  Result := '';
  for i := 0 to ALength - 1 do
    Result := Result + IntToHex(ABytes[i], 2) + ' ';
end;

procedure ReverseBytes(var Bytes: TBytes);
var
  i, j: Integer;
  Temp: Byte;
begin
  i := 0;
  j := High(Bytes);
  while i < j do
  begin
    Temp := Bytes[i];
    Bytes[i] := Bytes[j];
    Bytes[j] := Temp;
    Inc(i);
    Dec(j);
  end;

end;



{ TGetewayKullmann }

procedure TGetewayKullmann.DoLog(const Msg: string);
begin
  if Assigned(FOnLog) then
    FOnLog(Self, Msg);
end;

procedure TGetewayKullmann.DoError(const ErrorMsg: string);
begin
  DoLog('ERRORE: ' + ErrorMsg);
  if Assigned(FOnError) then
    FOnError(Self, ErrorMsg);
end;


constructor TGetewayKullmann.Create(AOwner: Tcomponent);
begin
  inherited;
  FUdpClient := TIdUDPClient.Create(nil);
  FUdpClient.ReceiveTimeout := 100;

  FLock := TCriticalSection.Create;
  FSocketLock := TCriticalSection.Create;

  FBlockNumber := 0;
  FActive := False;
  FReceiveTimeOut := 200;
  FMaxRetries := 3;
  FCancelReceive := False;


//  DoLog('TUDPCANGateway creato');
end;

destructor TGetewayKullmann.Destroy;
begin
//  DoLog('TUDPCANGateway.Destroy - inizio');
  if FActive then
   Disconnect;
  FUdpClient.Free;
  FLock.Free;
  FSocketLock.Free;

//  DoLog('TUDPCANGateway.Destroy - fine');
  inherited;

end;



function TGetewayKullmann.ChecksumUguale(const A, B: TIdBytes): Boolean;
begin
  // Confronto silenzioso (CompareChecksum fa DoError a ogni mismatch)
  Result := (Length(A) = Length(B)) and
    ((Length(A) = 0) or CompareMem(@A[0], @B[0], Length(A)));
end;


function TGetewayKullmann.CompareChecksum(const Previsti, Ricevuti: TIdBytes): Boolean;
var
  i: Integer;
begin
  Result := False;

  // Verifica lunghezza
  if Length(Previsti) <> Length(Ricevuti) then
  begin
    DoError(Format('Lunghezza checksum diversa: prevista=%d, ricevuta=%d', [Length(Previsti), Length(Ricevuti)]));
    Exit;
  end;

  // Confronta byte per byte
  for i := 0 to High(Previsti) do
  begin
    if Previsti[i] <> Ricevuti[i] then
    begin
      DoError(Format('Checksum differente al byte[%d]: Previsto=0x%s, Ricevuto=0x%s',
        [i, IntToHex(Previsti[i], 2), IntToHex(Ricevuti[i], 2)]));
      Exit;
    end;
  end;
  Result := True;
  (*
     Result := (Length(A) = Length(B)) and
    ((Length(A) = 0) or CompareMem(@A[0], @B[0], Length(A)));
  *)

end;

procedure TGetewayKullmann.Connect;
begin
  if FActive then
  begin
//    DoLog('Connect: già connesso, ignoro');
    Exit;
  end;

  try
    FUdpClient.Host := FHost;
    FUdpClient.Port := FPort;
    FUdpClient.ReceiveTimeout := FReceiveTimeOut;

//    DoLog('Connect: attivazione UDP client...');
    FUDPClient.Active := True;
//    DoLog('Connect: UDP client attivo');

    // Forza la risoluzione DNS e binding della porta
//    DoLog('Connect: associazione socket al gateway...');
    FUdpClient.Connect;
//    DoLog('Connect: socket associata');

    // Verifica connessione
    if not FUDPClient.Connected then
    begin
      DoError('Connect: FUDPClient.Connected = False dopo Connect!');
      FUDPClient.Active := False;
      raise Exception.Create('Impossibile connettersi al gateway');
    end;


//    DoLog('Connect: FUDPClient.Connected = True');

    // Verifica che l’IP sia risolto correttamente
    if FUdpClient.Binding = nil then
      raise Exception.Create('UDP socket binding failed');

    FActive := True;
    DoLog('Getway Kullmann CONNESSO con successo!');
  except
    on E: Exception do
    begin
      DoError('Getway Kullmann: eccezione durante connessione: ' + E.Message);
      FActive := False;
      if FUDPClient.Active then
        FUDPClient.Active := False;
      raise;
    end;
  end;
end;


procedure TGetewayKullmann.Disconnect;
begin
  if not FActive then
  begin
//    DoLog('Disconnect: non connesso, ignoro');
    Exit;
  end;

//  DoLog('Disconnect: inizio disconnessione');

  try
    // Termina task di ricezione
//    DoLog('Disconnect: stop receive task...');

    if FUdpClient.Connected then
    begin
//      DoLog('Disconnect: disconnessione socket...');
      FUdpClient.Disconnect;
    end;

    if FUdpClient.Active then
    begin
//      DoLog('Disconnect: disattivazione UDP client...');
      FUdpClient.Active := False;
    end;
  //  FUdpClient.Disconnect;
    FActive := False;

//    DoLog('Disconnect: ✅ disconnesso');
  except
    on E: Exception do
    begin
      DoError('Getway Kullmann Disconnect: eccezione: ' + E.Message);
    end;
  end;
end;


function TGetewayKullmann.IsConnected: Boolean;
begin
  Result := FActive and FUDPClient.Active and FUDPClient.Connected;
end;


function TGetewayKullmann.BuildCANOpenPacket(Operation: TCANOpenOperation;BlockNum: Byte
  ;DataSize: Byte; NodeID: Byte; Index: word; SubIndex: Byte; const Data: array of Byte): TIdBytes;
var
  Rec: TCANOpenRecord;
  i, lunghezza: Integer;
begin
  FillChar(Rec, SizeOf(Rec), 0);

  Rec.Operation := Byte(Operation);
  Rec.Status := 0;
  Rec.BlockNumber := BlockNum;
  Rec.DataSize :=DataSize;
  lunghezza := Length(Data);
  Rec.NodeID := NodeID;
  Rec.Indexlo := lo(Index);
  Rec.IndexHI := Hi(Index);
  Rec.SubIndex := SubIndex;



  for i := 0 to  High(Rec.Spare)  do
  Rec.Spare[i] := 0;

  for i := 0 to lunghezza-1  do
  Rec.DataBytes[i] := data[i];

  for i := lunghezza to 7 do
  Rec.DataBytes[i] := 0;


      {
  // CAN-Open: massimo 4 byte di dati, LSB first
  for i := 0 to Min(Length(Data) - 1, 3) do
    Rec.DataBytes[i] := Data[i];
       }

{
// Copia dei dati (massimo 8 byte nel frame CANopen)
  L := Min(DataSize, Length(Rec.DataBytes));
  for i := 0 to L - 1 do
    Rec.DataBytes[i] := Data[i];

  // Padding con zeri se serve
  for i := L to High(Rec.DataBytes) do
    Rec.DataBytes[i] := 0;
}




  SetLength(Result, SizeOf(Rec));
  Move(Rec, Result[0], SizeOf(Rec));

end;




function TGetewayKullmann.BuildUWCCANPacket(Operation: TUWCCANOperation;BlockNum: Byte ; DataSize : byte; NodeID: Byte;
  MUX: Byte; DataByteOffset,  Channel: Byte; const Data: array of Byte ): TIdBytes;
var
Rec: TUWCCANRecord;
i, lunghezza: Integer;
begin
  FillChar(Rec, SizeOf(Rec), 0);

  Rec.Operation := Byte(Operation);
  Rec.Status := 0;
  Rec.BlockNumber := BlockNum;
  Rec.DataSize := DataSize;
  //  Rec.DataSize := Length(Data);
  lunghezza := Length(Data);
  Rec.NodeID := NodeID;
  Rec.MUX := MUX;
  Rec.DataByteOffset := DataByteOffset;
  Rec.Channel := Channel;

  for i := 0 to 3  do
  Rec.Spare[i] := 0;

  for i := 0 to lunghezza-1  do
  Rec.DataBytes[i] := data[i];

  for i := lunghezza to 7 do
  Rec.DataBytes[i] := 0;


  (*
  // UWC-CAN: massimo 7 byte di dati, MSB first
  for i := 0 to Min(Length(Data) - 1, 6) do
  Rec.DataBytes[i] := Data[i];
  *)



  SetLength(Result, SizeOf(Rec));
  Move(Rec, Result[0], SizeOf(Rec));

end;

 {

function TGetewayKullmann.BuildUWCCANPacket(Operation: TUWCCANOperation;
  BlockNum: Byte; DataSize: Byte; NodeID: Byte; MUX: Byte; DataByteOffset: Byte;
  Channel: Byte; const Data: array of Byte): TIdBytes;
var
  Rec: array [0 .. 19] of Byte;
  i: Integer;
begin
  FillChar(Rec, SizeOf(Rec), 0);

  Rec[0] := Byte(Operation);
  Rec[1] := 0; // Status
  Rec[2] := BlockNum;
  Rec[3] := DataSize;
  Rec[4] := NodeID;
  Rec[5] := MUX;
  Rec[6] := DataByteOffset;
  Rec[7] := Channel;
  Rec[8] := 0; // Spare
  // Rec[8] := $FF; // Spare

  for i := 0 to Min(Length(Data) - 1, 6) do
    Rec[9 + i] := Data[i];

  SetLength(Result, SizeOf(Rec));
  Move(Rec[0], Result[0], SizeOf(Rec));
end;
   }


procedure TGetewayKullmann.ParseCANOpenResponse(const AData: TIdBytes;
  out Status, BlockNum: Byte; out Data: TBytes);
var
  Rec: TCANOpenRecord;
  i, num: Integer;
//     Num: Integer;
begin
  Move(AData[0], Rec, Min(Length(AData), SizeOf(Rec)));

  Status := Rec.Status;
  BlockNum := Rec.BlockNumber;

  SetLength(Data, Rec.DataSize);
 { for i := 0 to Min(Rec.DataSize - 1, 3) do
    Data[i] := Rec.DataBytes[i];
  }
  num := 0;
  FOR i := REC.DataSize -1  downto 0 do
  begin
    data[num] := rec.DataBytes[i] ;
    inc (num);
  end;
end;

procedure TGetewayKullmann.ParseUWCCANResponse(const AData: TIdBytes;
  out Status, BlockNum: Byte; out Data: TBytes);
var
  Rec: TUWCCANRecord;
  i, Num: Integer;
begin

{
  TUWCCANRecord = packed record
    Operation: Byte;
    Status: Byte;
    BlockNumber: Byte;
    DataSize: Byte;
    NodeID: Byte;
    MUX: Byte;
    DataByteOffset: Byte;
    Channel: Byte;
    Spare: array [0 .. 3] of Byte;
    DataBytes: array [0 .. 7] of Byte;
  end;
}


  Move(AData[0], Rec, Min(Length(AData), SizeOf(Rec)));

  Status := Rec.Status;
  BlockNum := Rec.BlockNumber;

  SetLength(Data, Rec.DataSize);
//  for i := 0 to Min(Rec.DataSize - 1, 6) do
{  for i := 0 to Min(Rec.DataSize - 1, 3) do
    Data[i] := Rec.DataBytes[i];
 }
//  i := REC.DataSize;
  num := 0;
  FOR i := REC.DataSize -1  downto 0 do
  begin
    data[num] := rec.DataBytes[i] ;
    inc (num);
  end;


end;


function TGetewayKullmann.SendAndWaitResponse(const Packet: TIdBytes;
const Checksum: TIdBytes;  out Status: Byte; out Data: TBytes): Boolean;
var
  ResponseData, DatiRifiutati, ReceiveChecksum: TIdBytes;
  RecvStatus, RecvBlockNum: Byte;
  RecvData: TBytes;
  lenUDP,Remaining, Scartati: Integer;
//  FStopwatch: TStopwatch;
  Trovata: Boolean;
  Sw: TStopwatch;
  // diagnostica
  Vecchi, Corti, LenCorto, LenVecchio: Integer;
  OraInvio, ChiaveVecchio, ChiaveScartato, Msg: string;

  // Chiave leggibile: Node/Index/SubIndex (+ DataSize e BlockNumber)
  // da byte 2..7 di un pacchetto (o direttamente dalla Checksum)
  function Chiave(const B: TIdBytes; AOffset: Integer): string;
  begin
    if Length(B) < AOffset + 6 then
      Exit('?');
    Result := Format('Node %.2x Index %.2x%.2x Sub %.2x Size %d Block %d',
      [B[AOffset + 2], B[AOffset + 4], B[AOffset + 3], B[AOffset + 5],
       B[AOffset + 1], B[AOffset]]);
  end;

begin
  Result := False;
  Status := 0; // stato neutro
  Data := nil;
  Trovata := False;
  Scartati := 0;
  Vecchi := 0;
  Corti := 0;
  LenCorto := 0;
  ChiaveVecchio := '';
  ChiaveScartato := '';

  FSocketLock.Enter;
  try
    try
      if not FUdpClient.Connected then
        FUdpClient.Connect;


      // 1) Svuoto i dati rimasti nel buffer da richieste precedenti
      //    (risposte tardive). Timeout 0 esplicito = controllo non bloccante.
      //    Di solito sono risposte arrivate DOPO il timeout del tentativo
      //    precedente: le segnalo con DoError perche' compaiano nel log.
      SetLength(DatiRifiutati, 512);
      LenVecchio := FUdpClient.ReceiveBuffer(DatiRifiutati, 0);
      while LenVecchio > 0 do
      begin
        Inc(Vecchi);
        ChiaveVecchio := Format('%s, %d byte', [Chiave(DatiRifiutati, 2), LenVecchio]);
        LenVecchio := FUdpClient.ReceiveBuffer(DatiRifiutati, 0);
      end;
      if Vecchi > 0 then
        DoError(Format('Getway Kullmann: RISPOSTA IN RITARDO, scartati %d datagrammi ' +
          'arrivati dopo il timeout precedente (ultimo: %s)', [Vecchi, ChiaveVecchio]));

      // 2) Invio
      OraInvio := FormatDateTime('hh:nn:ss.zzz', Now);
      FUdpClient.SendBuffer(Packet);

      // 3) Attesa: si legge finche' arriva la risposta GIUSTA (Trovata) o
      //    scade il tempo totale (Break). Le altre risposte vengono scartate.
      Sw := TStopwatch.StartNew;
      while not Trovata do
      begin
        Remaining := FReceiveTimeOut - Integer(Sw.ElapsedMilliseconds);
        if Remaining <= 0 then
          Break; // tempo scaduto

        // Imposta buffer ricezione (come nel test manuale)
        SetLength(ResponseData, 20);
        lenUDP := FUdpClient.ReceiveBuffer (ResponseData,Remaining);

        // lenUDP = 0: timeout della receive (o datagramma vuoto);
        // lenUDP < 20: pacchetto corto. In entrambi i casi si torna in cima:
        // la scadenza la decide lo stopwatch, non il valore di ritorno.
        if lenUDP < 20 then
        begin
          // 0 = timeout della receive; > 0 = pacchetto corto (lo conto)
          if lenUDP > 0 then
          begin
            Inc(Corti);
            LenCorto := lenUDP;
          end;
          Continue; // pacchetto corto: scarta
        end;

//      doLog(Format('attesa recevive buffer in %d ms ReceiveTimeOut %d, ', [FStopwatch.ElapsedMilliseconds , ReceiveTimeOut ]));

        // Chiave di correlazione: byte 2..7 (BlockNumber, DataSize, NodeID,
        // Index/MUX, SubIndex/Offset, SubIndex/Channel), uguale nei due protocolli
        ReceiveChecksum := Copy(ResponseData, 2, 6);

        if ChecksumUguale(Checksum, ReceiveChecksum) then
        begin

          // se arrivo qui -> significa che abbiamo ricevuto dei dati
//          if lenUDP >= 20 then
//          begin
    //        doLog('Dati ricevuti (hex): ' + BytesToHex(ResponseData,lenUDP));


          // Parse della risposta
          if FProtocolMode = pmCANOpen then
            ParseCANOpenResponse(ResponseData, RecvStatus, RecvBlockNum, RecvData)
          else
            ParseUWCCANResponse(ResponseData, RecvStatus, RecvBlockNum, RecvData);

          Trovata := True;
          Status := RecvStatus;
          Data := RecvData;
          Result := (RecvStatus = $00) or (RecvStatus = $80);

        end
        else
        begin
          inc(Scartati);  // risposta a un'altra richiesta: scartata, si continua ad aspettare
          ChiaveScartato := Chiave(ResponseData, 2);
//            DoError(FORMAT('Getway Kullmann pacchetto inferiore a 20 bytes o Timeout o nessun dato ricevuto (LenUDP=0) %d %s ', [lenUDP,  tohex( Packet)]));
        end;

      end;
//  DoLog(Format('SendAndWaitResponse END (Result=%s, Status=0x%s)',[BoolToStr(Result, True), IntToHex(Status, 2)]));
      if not Trovata then
      begin
        Msg := Format('Getway Kullmann: nessuna risposta valida entro %d ms alla richiesta ' +
          'inviata alle %s [%s]', [FReceiveTimeOut, OraInvio, Chiave(Checksum, 0)]);
        if Scartati > 0 then
          Msg := Msg + Format(' - %d risposte con chiave diversa (ultima: %s)',
            [Scartati, ChiaveScartato]);
        if Corti > 0 then
          Msg := Msg + Format(' - %d pacchetti corti (ultimo %d byte)', [Corti, LenCorto]);
        if (Scartati = 0) and (Corti = 0) then
          Msg := Msg + ' - nessun datagramma ricevuto';
        DoError(Msg);
      end
      else if (Scartati > 0) or (Corti > 0) then
        // lettura riuscita, ma prima sono arrivati datagrammi non attesi:
        // tipicamente la risposta in ritardo alla richiesta precedente
        DoError(Format('Getway Kullmann: RISPOSTA IN RITARDO, richiesta delle %s [%s] riuscita ' +
          'dopo aver scartato %d risposte con chiave diversa (ultima: %s) e %d pacchetti corti',
          [OraInvio, Chiave(Checksum, 0), Scartati, ChiaveScartato, Corti]));
    except
      on E: EIdSocketError do
      begin
        DoError('SendAndWaitResponse: socket error: ' + E.Message);
      end;
      on E: Exception do
      begin
        DoError('SendAndWaitResponse: eccezione imprevista: ' + E.Message);
      end;
    end;
  finally
    FSocketLock.Leave;
  end;
end;


function TGetewayKullmann.CANOpenReadRangeSync(NodeID: Byte; Index: Word; SubIndexStart, SubIndexEnd, DataSize: Byte;
  out AllData: TBytes; out LastStatus: Byte): Boolean;
var
  CurrentSubIndex: Byte;
  Status: Byte;
//  Success: Boolean;
//  TotalCount: Integer;
//  DataChunk: array of Byte;
  DataOffset: Integer;
//  ChunkSize: Integer;
//  BytesToCopy: Integer;
//  i: Integer;


  Data: TBytes;
  ReadSuccess: Boolean;
begin
//  Result := False;
  LastStatus := 0;

  if not FActive then
    raise Exception.Create('Gateway not connected');

  if not IsConnected then
  begin
    DoError('CANOpenReadRangeSync: gateway non connesso');
    raise Exception.Create('Gateway not connected');
  end;

  if SubIndexEnd < SubIndexStart then
  begin
    DoError('CANOpenReadRangeSync: SubIndexEnd deve essere >= SubIndexStart');
    raise Exception.Create('SubIndexEnd deve essere >= SubIndexStart');
  end;

  // Calcola dimensione totale
  SetLength(AllData, (SubIndexEnd - SubIndexStart + 1) * DataSize);

  DataOffset := 0;
  ReadSuccess := True;

//  DoLog(Format('CANOpenReadRangeSync: NodeID=%d, Index=0x%s, SubIndex da %d a %d, DataSize=%d byte, TotalData=%d byte',
//    [NodeID, IntToHex(Index, 4), SubIndexStart, SubIndexEnd, DataSize, Length(AllData)]));



  // Itera su tutti i SubIndex nel range
  for CurrentSubIndex := SubIndexStart to SubIndexEnd do
  begin
    if CANOpenReadSync(NodeID, Index, CurrentSubIndex, DataSize, data, Status) then
    begin
      // Copia i dati letti nell'array totale
      Move(Data[0], AllData[DataOffset], Length(Data));
      DataOffset := DataOffset + Length(Data);
    end
    else
    begin
      DoError(Format('Getway Kullmann Channel=%d ERRORE - Status: 0x%s',[CurrentSubIndex, IntToHex(Status, 2)]));
      ReadSuccess := False;
      Break;
    end;

    LastStatus := Status;

    // Pausa opzionale tra le scritture
    if CurrentSubIndex < SubIndexEnd then
      Sleep(10);
  end;

  Result := ReadSuccess;

//  DoLog(Format('CANOpenReadRangeSync  completato: %d byte totali letti', [ DataOffset]));
end;

procedure TGetewayKullmann.CANOpenReadRangeTask(NodeID: Byte; Index: Word; SubIndexStart, SubIndexEnd, DataSize: Byte;
  Callback: TResponseCallbackTask);
begin
  // Cattura tutti i parametri in variabili locali
  var LocalNodeID := NodeID;
  var LocalIndex := Index;
  var LocalSubIndexStart := SubIndexStart;
  var LocalSubIndexEnd := SubIndexEnd;
  var LocalDataSize := DataSize;
  var LocalCallback := Callback;


  TTask.Run(
    procedure
    var
      Data: TBytes;
      Status: Byte;
      Success: Boolean;
    begin
      // Esegue la chiamata sincrona nel task (non blocca UI)
      Success := CANOpenReadRangeSync(LocalNodeID, LocalIndex, LocalSubIndexStart, LocalSubIndexEnd, LocalDataSize,
        Data, Status);

      // Callback nel thread principale
      if Assigned(LocalCallback) then
      begin
        TThread.Queue(nil,
          procedure
          begin
            LocalCallback(Success, Status, Data);
          end);
      end;
    end);
end;

procedure TGetewayKullmann.CANOpenReadRangeTask(CodiceProprieta: String; NodeID: Byte; Index: Word; SubIndexStart,
  SubIndexEnd, DataSize: Byte; Callback: TResponseCodicePropietaCallbackTask);
begin
// Cattura tutti i parametri in variabili locali
  var LocalCodiceProprieta := CodiceProprieta;
  var LocalNodeID := NodeID;
  var LocalIndex := Index;
  var LocalSubIndexStart := SubIndexStart;
  var LocalSubIndexEnd := SubIndexEnd;
  var LocalDataSize := DataSize;
  var LocalCallback := Callback;


  TTask.Run(
    procedure
    var
      Data: TBytes;
      Status: Byte;
      Success: Boolean;
    begin
      // Esegue la chiamata sincrona nel task (non blocca UI)
      Success := CANOpenReadRangeSync(LocalNodeID, LocalIndex, LocalSubIndexStart, LocalSubIndexEnd, LocalDataSize,
        Data, Status);

      // Callback nel thread principale
      if Assigned(LocalCallback) then
      begin
        TThread.Queue(nil,
          procedure
          begin
            LocalCallback(LocalCodiceProprieta, Success, Status, Data);
          end);
      end;
    end);
end;

// Metodi sincroni CAN-Open

function TGetewayKullmann.CANOpenReadSync(NodeID: Byte; Index: Word;
  SubIndex, DataSize: Byte; out Data: TBytes; out Status: Byte): Boolean;
var
  Checksum : TIdBytes;
  BlockNum: Byte;
  Packet: TIdBytes;
  Retries: Integer;
  Timer: TStopwatch;
//  ElapsedMs: Int64;
begin
  Result := False;
//  EmptyData[0] := DataSize;
  try
    if not FActive then
      raise Exception.Create('Gateway not connected');

    if not IsConnected then
    begin
      DoError('CANOpenReadSync: gateway non connesso');
      raise Exception.Create('Gateway not connected');
    end;


    Retries := 1;
    while Retries <= FMaxRetries do
    begin
  //    DoLog(Format('CANOpenReadSync: NodeID=%d, Index=0x%s, Subindex=0x%s, Size=%d  tentativo %d di %d' ,
///////        [NodeID, IntToHex(Index, 4), IntToHex(SubIndex, 2), DataSize, Retries , FMaxRetries]));


  //    BlockNum := GetNextBlockNumber;
//      BlockNum := Retries;

      // inviamo sempre lo stesso block number
      // perchè impostando 300 ms come tempo di ReceiveTimeOut ,
      // la risposta arriva qualche volta dopo i 300 ms per cui rimandando lo stresso block number
      // se la risposta arriva dopo i 300 il block number corrisponde a quallo inviato.
      BlockNum := 1 ;
      Packet := BuildCANOpenPacket(
        CO_OPCODE_SDO_CMDREAD,
        BlockNum,
        DataSize,
        NodeID,
        Index,
        SubIndex,
        data
      );

      // preparo checsum per validazione
      SetLength(Checksum,  6);
      Checksum[0] := BlockNum ;
      Checksum[1] := DataSize ;
      Checksum[2] := NodeID ;
      Checksum[3] := lo(Index) ;
      Checksum[4] := Hi(Index);
      Checksum[5] := SubIndex ;

      Timer := TStopwatch.StartNew;
      if SendAndWaitResponse(Packet, Checksum, Status, Data) then
      begin
//        ElapsedMs := Timer.ElapsedMilliseconds;
//        DoLog(Format('CANOpenReadSync: Tentativo %d di %d OK in %d ms , Status=0x%s' ,
//              [ Retries , FMaxRetries , ElapsedMs,  IntToHex(Status, 2) ]));

        Result := True;

        Break;
      end
      else
      begin
//        ElapsedMs := Timer.ElapsedMilliseconds;
//        DoLog(Format('CANOpenReadSync: Tentativo %d di %d fallito (Timeout o errore) dopo %d ms',
//            [Retries, FMaxRetries ,  ElapsedMs]));


        Inc(Retries);
        status := $99;
        sleep(50) ; // pausa opzionale !!!!!!!!!!!!!!!!!!!!!!!!

     //   DoLog('UWCCANReadSync retry num:' + IntToStr(Retries));
      end;

    end;

    if not Result then
      DoError('Getway Kullmann CANOpenReadSync: fallito dopo ' + IntToStr(FMaxRetries) + ' tentativi')
    else
      doLog('Getaway Kullman Richiesta eseguita');

  except
    on E: Exception do
      if Assigned(FOnError) then
        FOnError(Self, 'Errore CANOpenReadSync: ' + E.Message)
      else
        raise;
  end;
end;

procedure TGetewayKullmann.CANOpenReadTask(CodiceProprieta: String; NodeID: Byte; Index: Word; SubIndex, DataSize: Byte;
  Callback: TResponseCodicePropietaCallbackTask);
begin
// Cattura tutti i parametri in variabili locali
  var LocalCodiceProprieta := CodiceProprieta;
  var LocalNodeID := NodeID;
  var LocalIndex := Index;
  var LocalSubIndex := SubIndex;
  var LocalDataSize := DataSize;
  var LocalCallback := Callback;


  TTask.Run(
    procedure
    var
      Data: TBytes;
      Status: Byte;
      Success: Boolean;
    begin
      // Esegue la chiamata sincrona nel task (non blocca UI)
      Success := CANOpenReadSync(LocalNodeID, LocalIndex, LocalSubIndex, LocalDataSize,
        Data, Status);

      // Callback nel thread principale
      if Assigned(LocalCallback) then
      begin
        TThread.Queue(nil,
          procedure
          begin
            LocalCallback(LocalCodiceProprieta, Success, Status, Data);
          end);
      end;
    end);
end;

function TGetewayKullmann.CANOpenWriteRangeSync(NodeID: Byte; Index: Word; SubIndexStart, SubIndexEnd, DataSize: Byte;
  const Data: array of Byte; out LastStatus: Byte; out SuccessCount: Integer): Boolean;
var
  CurrentSubIndex: Byte;
  Status: Byte;
  Success: Boolean;
//  TotalCount: Integer;
  DataChunk: array of Byte;
  DataOffset: Integer;
  ChunkSize: Integer;
  BytesToCopy: Integer;
  TotaleBytesNecessari: Integer;
  ExtendedData: TBytes;
  i: Integer;
begin
////////  Result := False;
  LastStatus := 0;
  SuccessCount := 0;
//  TotalCount := 0;

  if not FActive then
    raise Exception.Create('Gateway not connected');

  if not IsConnected then
  begin
    DoError('CANOpenWriteRangeSync: gateway non connesso');
    raise Exception.Create('Gateway not connected');
  end;

  if SubIndexEnd < SubIndexStart then
  begin
    DoError('CANOpenWriteRangeSync: SubIndexEnd deve essere >= SubIndexStart');
    raise Exception.Create('SubIndexEnd deve essere >= SubIndexStart');
  end;

  ChunkSize := DataSize;
  SetLength(DataChunk, ChunkSize);

  // Calcolo quanti byte totali servono per coprire tutti i SubIndex
  TotaleBytesNecessari := (SubIndexEnd - SubIndexStart + 1) * ChunkSize;

  // Se l'array Data è più corto, estendilo con zeri
  if Length(Data) < TotaleBytesNecessari then
  begin
    DoLog(Format('Array Data troppo corto: %d byte forniti, %d byte necessari. Estensione con zeri.',
      [Length(Data), TotaleBytesNecessari]));

    SetLength(ExtendedData, TotaleBytesNecessari);

    // Copia i dati esistenti
    for i := 0 to High(Data) do
      ExtendedData[i] := Data[i];

    // Riempi il resto con spazi
    for i := Length(Data) to TotaleBytesNecessari - 1 do
      ExtendedData[i] := $20;
  end
  else
  begin
    // Usa i dati originali
    SetLength(ExtendedData, Length(Data));
    for i := 0 to High(Data) do
      ExtendedData[i] := Data[i];
  end;

//  DoLog(Format('CANOpenWriteRangeSync: NodeID=%d, Index=0x%s, SubIndex da %d a %d, ChunkSize=%d byte, TotalData=%d byte (necessari=%d)',
//    [NodeID, IntToHex(Index, 4), SubIndexStart, SubIndexEnd, ChunkSize, Length(ExtendedData), TotaleBytesNecessari]));

  DataOffset := 0;

  // Itera su tutti i SubIndex nel range
  for CurrentSubIndex := SubIndexStart to SubIndexEnd do
  begin
//    Inc(TotalCount);

    // Calcola quanti byte copiare per questo chunk
    BytesToCopy := Min(ChunkSize, Length(ExtendedData) - DataOffset);

    if BytesToCopy <= 0 then
    begin
//      DoLog(Format('SubIndex=%d: nessun dato rimanente (non dovrebbe accadere)', [CurrentSubIndex]));
      Break; // Nessun dato rimanente da scrivere
    end;

    // Copia il chunk di dati
    FillChar(DataChunk[0], ChunkSize, 0); // Azzera il buffer
    for i := 0 to BytesToCopy - 1 do
      DataChunk[i] := ExtendedData[DataOffset + i];

//    DoLog(Format('  Scrittura %d/%d - SubIndex=%d, Offset=%d, Bytes=%d',
//      [TotalCount, SubIndexEnd - SubIndexStart + 1, CurrentSubIndex, DataOffset, BytesToCopy]));

    Success := CANOpenWriteSync(NodeID, Index, CurrentSubIndex, DataSize, DataChunk, Status);

    LastStatus := Status;

    if Success then
    begin
      Inc(SuccessCount);
//      DoLog(Format('  ✓ SubIndex=%d scritto con successo (%d byte)', [CurrentSubIndex, BytesToCopy]));
//      DataOffset := DataOffset + BytesToCopy;
    end
    else
    begin
      DoError(Format('  ✗ SubIndex=%d ERRORE - Status: 0x%s', [CurrentSubIndex, IntToHex(Status, 2)]));
      // Posso decidere se continuare o fermarti al primo errore
      // Per fermarmi: Break;
    end;

    DataOffset := DataOffset + BytesToCopy;
    // Pausa opzionale tra le scritture
    if CurrentSubIndex < SubIndexEnd then
      Sleep(10);
  end;

  Result := (SuccessCount > 0);

//  DoLog(Format('CANOpenWriteRangeSync completato: %d/%d scritture riuscite, %d byte totali scritti',
//    [SuccessCount, TotalCount, DataOffset]));
end;

procedure TGetewayKullmann.CANOpenWriteRangeTask(CodiceProprieta: string; NodeID: Byte; Index: Word; SubIndexStart,
  SubIndexEnd, DataSize: Byte; const Data: array of Byte; ValoreDaStoricizzare: string;
  Callback: TAsyncResponseWriteCallbackConValore);
var
  DataCopy: TArray<Byte>;
  i: Integer;
begin
  var LocalCodiceProprieta := CodiceProprieta;
  var LocalNodeID := NodeID;
  var LocalIndex := Index;
  var LocalSubIndexStart := SubIndexStart;
  var LocalSubIndexEnd := SubIndexEnd;
  var LocalDataSize := DataSize;
  var LocalValoreDaStoricizzare := ValoreDaStoricizzare;
  var LocalCallback := Callback;

  SetLength(DataCopy, Length(Data));
  for i := 0 to High(Data) do
    DataCopy[i] := Data[i];

  TTask.Run(
    procedure
    var
      LastStatus: Byte;
      SuccessCount: Integer;
      Success: Boolean;
    begin
      Success := CANOpenWriteRangeSync(
        LocalNodeID,
        LocalIndex,
        LocalSubIndexStart,
        LocalSubIndexEnd,
        LocalDataSize,
        DataCopy,
        LastStatus,
        SuccessCount);

      if Assigned(LocalCallback) then
      begin
        TThread.Queue(nil,
          procedure
          begin
            LocalCallback(LocalCodiceProprieta, Success, LastStatus, LocalValoreDaStoricizzare);
          end);
      end;
    end);
end;

procedure TGetewayKullmann.CANOpenWriteRangeTask(NodeID: Byte; Index: Word; SubIndexStart, SubIndexEnd, DataSize: Byte;
  const Data: array of Byte; Callback: TAsyncResponseCallback);
var
  DataCopy: TArray<Byte>;
  i: Integer;
begin
  var LocalNodeID := NodeID;
  var LocalIndex := Index;
  var LocalSubIndexStart := SubIndexStart;
  var LocalSubIndexEnd := SubIndexEnd;
  var LocalDataSize := DataSize;
  var LocalCallback := Callback;

  SetLength(DataCopy, Length(Data));
  for i := 0 to High(Data) do
    DataCopy[i] := Data[i];

  TTask.Run(
    procedure
    var
      LastStatus: Byte;
      SuccessCount: Integer;
      Success: Boolean;
    begin
      Success := CANOpenWriteRangeSync(
        LocalNodeID,
        LocalIndex,
        LocalSubIndexStart,
        LocalSubIndexEnd,
        LocalDataSize,
        DataCopy,
        LastStatus,
        SuccessCount);

      if Assigned(LocalCallback) then
      begin
        TThread.Queue(nil,
          procedure
          begin
            LocalCallback(Success, LastStatus, DataCopy);
          end);
      end;
    end);

end;

function TGetewayKullmann.CANOpenWriteSync(NodeID: Byte; Index: Word;
  SubIndex: Byte; DataSize: Byte; const Data: array of Byte; out Status: Byte): Boolean;
var
  BlockNum: Byte;
  Packet: TIdBytes;
  Retries: Integer;
  ResponseData: TBytes;
  Checksum: TIdBytes;
begin
  Result := False;

  if not FActive then
    raise Exception.Create('Gateway not connected');

  if not IsConnected then
  begin
    DoError('CANOpenWriteSync: gateway non connesso');
    raise Exception.Create('Gateway not connected');
  end;

  DoLog(Format('CANOpenWriteSync: NodeID=%d, Index=0x%s, SubIndex=%d',
    [NodeID, IntToHex(Index, 4), SubIndex]));

  Retries := 1;
  while Retries <= FMaxRetries do
  begin
//    DoLog(Format('CANOpenWriteSync: tentativo %d di %d', [Retries , FMaxRetries]));

//    BlockNum := Retries ;
//    BlockNum := GetNextBlockNumber;

    // inviamo sempre lo stesso block number
    // perchè impostando 300 ms come tempo di ReceiveTimeOut ,
    // la risposta arriva qualche volta dopo i 300 ms per cui rimandando lo stresso block number
    // se la risposta arriva dopo i 300 il block number corrisponde a quallo inviato.
    BlockNum := 1 ;
    Packet := BuildCANOpenPacket(
      CO_OPCODE_SDO_CMDWRITE,
      BlockNum,
      DataSize,
      NodeID,
      Index,
      SubIndex,
      Data
    );


     // Prepara checksum per validazione (6 byte per CAN-Open)
    SetLength(Checksum, 6);
    Checksum[0] := BlockNum;
    Checksum[1] := DataSize;
    Checksum[2] := NodeID;
    Checksum[3] := Lo(Index);
    Checksum[4] := Hi(Index);
    Checksum[5] := SubIndex;


    if SendAndWaitResponse(Packet, Checksum, Status, ResponseData) then
    begin
      Result := True;

//////      DoLog('CANOpenWriteSync: ✅ successo');
      Break;
    end;

    Inc(Retries);
    status := $99;
    if Retries < FMaxRetries then
      DoLog('UWCCANWriteSync: retry...');
  end;


  if not Result then
    DoError('Getway Kullmann CANOpenWriteSync: fallito dopo ' + IntToStr(FMaxRetries) + ' tentativi')
  else
    doLog('Getaway Kullman Richiesta eseguita');
end;


procedure TGetewayKullmann.CANOpenWriteTask(CodiceProprieta: string; NodeID: Byte; Index: Word; SubIndex,
  DataSize: Byte; const Data: array of Byte; ValoreDaStoricizzare :string; Callback: TAsyncResponseWriteCallbackConValore);
var
  DataCopy: TArray<Byte>;
  i: Integer;
  LocalCodiceProprieta : String;
  LocalValoreDaStoricizzare : String;
begin
  // Cattura tutti i parametri in variabili locali
  var LocalNodeID := NodeID;
  var LocalIndex := Index;
  var LocalSubIndex := SubIndex;
  var LocalDataSize := DataSize;
  var LocalCallback := Callback;
  LocalCodiceProprieta := CodiceProprieta;
  LocalValoreDaStoricizzare := ValoreDaStoricizzare;
  // Copia i dati per passarli al task in modo thread-safe
  SetLength(DataCopy, Length(Data));
  for i := 0 to High(Data) do
    DataCopy[i] := Data[i];

  TTask.Run(
    procedure
    var
      Status: Byte;
      Success: Boolean;
    begin
      // Esegue la chiamata sincrona nel task (non blocca UI)
      Success := CANOpenWriteSync(LocalNodeID, LocalIndex, LocalSubIndex,LocalDataSize, DataCopy, Status);

      // Callback nel thread principale
      if Assigned(LocalCallback) then
      begin
        TThread.Queue(nil,
          procedure
          begin
//            LocalCallback(Success, Status, []);
            LocalCallback(LocalCodiceProprieta, Success, Status, LocalValoreDaStoricizzare);

          end);
      end;
    end);
end;

function TGetewayKullmann.UWCCANReadRangeSync(NodeID, MUX, DataByteOffset, ChannelStart, ChannelEnd, DataSize: Byte;
    out AllData: TBytes; out LastStatus: Byte ): Boolean;
var
  CurrentChannel: Byte;
  Status: Byte;
  DataOffset: Integer;
//  i: Integer;
//  LData: TBytes;
  Data: TBytes;
  ReadSuccess: Boolean;
begin
//  Result := False;
  LastStatus := 0;
//  SuccessCount := 0;


  if not FActive then
    raise Exception.Create('Gateway not connected');

  if not IsConnected then
  begin
    DoError('UWCCANReadRangeSync: gateway non connesso');
    raise Exception.Create('Gateway not connected');
  end;

  if ChannelEnd < ChannelStart then
  begin
    DoError('UWCCANReadRangeSync: ChannelEnd deve essere >= ChannelStart');
    raise Exception.Create('ChannelEnd deve essere >= ChannelStart');
  end;

  // Calcola dimensione totale
  SetLength(AllData, (ChannelEnd - ChannelStart + 1) * DataSize);

  DataOffset := 0;
  ReadSuccess := True;

//  DoLog(Format('UWCCANReadRangeSync: NodeID=%d, MUX=0x%s, Channel da %d a %d, ChunkSize=%d byte, TotalData=%d byte ',
//    [NodeID, IntToHex(MUX, 2), ChannelStart, ChannelEnd, DataSize, Length(AllData)]));

  // ciclo su tutti i Channel nel range
  for CurrentChannel := ChannelStart to ChannelEnd do
  begin
    if UWCCANReadSync(NodeID, MUX, DataByteOffset, CurrentChannel, DataSize, Data, Status) then
    begin
      // Copia i dati letti nell'array totale
      Move(Data[0], AllData[DataOffset], Length(Data));
      DataOffset := DataOffset + Length(Data);
    end
    else
    begin
      DoError(Format('Getway Kullmann Channel=%d ERRORE - Status: 0x%s',[CurrentChannel, IntToHex(Status, 2)]));
      ReadSuccess := False;
      Break;
    end;

    LastStatus := Status;

    // Piccola pausa tra letture
    if CurrentChannel < ChannelEnd then
      Sleep(10);

  end;

  result := ReadSuccess;

//  DoLog(Format('UWCCANReadRangeSync completato: %d byte totali letti', [ DataOffset]));

end;



procedure TGetewayKullmann.UWCCANReadRangeTask(CodiceProprieta: string; NodeID: Byte; MUX: Word; DataByteOffset,
  ChannelStart, ChannelEnd, DataSize: Byte; Callback: TResponseCodicePropietaCallbackTask);
begin
// Cattura tutti i parametri in variabili locali
  var LocalCodiceProprieta := CodiceProprieta;
  var LocalNodeID := NodeID;
  var LocalMUX := MUX;
  var LocalDataByteOffset := DataByteOffset;
  var LocalChannelStart := ChannelStart;
  var LocalChannelEnd := ChannelEnd;
  var LocalDataSize := DataSize;
  var LocalCallback := Callback;

  TTask.Run(
    procedure
    var
      Data: TBytes;
      Status: Byte;
      Success: Boolean;
    begin
      // Esegue la chiamata sincrona nel task (non blocca UI)
      Success := UWCCANReadRangeSync(LocalNodeID, LocalMUX, LocalDataByteOffset, LocalChannelStart,LocalChannelEnd, LocalDataSize,
        Data, Status);

      // Callback nel thread principale
      if Assigned(LocalCallback) then
      begin
        TThread.Queue(nil,
          procedure
          begin
            LocalCallback(LocalCodiceProprieta, Success, Status, Data);
          end);
      end;
    end);
end;

procedure TGetewayKullmann.UWCCANReadRangeTask(NodeID: Byte; MUX: Word; DataByteOffset, ChannelStart, ChannelEnd,  DataSize: Byte;
  Callback: TResponseCallbackTask);
begin
 // Cattura tutti i parametri in variabili locali
  var LocalNodeID := NodeID;
  var LocalMUX := MUX;
  var LocalDataByteOffset := DataByteOffset;
  var LocalChannelStart := ChannelStart;
  var LocalChannelEnd := ChannelEnd;
  var LocalDataSize := DataSize;
  var LocalCallback := Callback;

  TTask.Run(
    procedure
    var
      Data: TBytes;
      Status: Byte;
      Success: Boolean;
    begin
      // Esegue la chiamata sincrona nel task (non blocca UI)
      Success := UWCCANReadRangeSync(LocalNodeID, LocalMUX, LocalDataByteOffset, LocalChannelStart,LocalChannelEnd, LocalDataSize,
        Data, Status);

      // Callback nel thread principale
      if Assigned(LocalCallback) then
      begin
        TThread.Queue(nil,
          procedure
          begin
            LocalCallback(Success, Status, Data);
          end);
      end;
    end);
end;

// Metodi sincroni UWC-CAN
function TGetewayKullmann.UWCCANReadSync(NodeID: Byte; MUX: Byte;
DataByteOffset, Channel, DataSize: Byte; out Data: TBytes;
out Status: Byte): Boolean;
var
  BlockNum: Byte;
  Packet: TIdBytes;
  Retries: Integer;
  Checksum: TIdBytes;
  Timer: TStopwatch;
begin
  Result := False;
  // EmptyData[0] := DataSize;
  try
    if not FActive then
      raise Exception.Create('Gateway not connected');

    if not IsConnected then
    begin
      DoError('UWCCANReadSync: gateway non connesso');
      raise Exception.Create('Gateway not connected');
    end;

//    DoLog(Format('UWCCANReadSync: NodeID=%d, MUX=0x%s, Offset=%d, Channel=0x%s, Size=%d',
//      [NodeID, IntToHex(MUX, 2), DataByteOffset, IntToHex(Channel, 2), DataSize]));



    Retries := 1;
    while Retries <= FMaxRetries do
    begin
//      DoLog(Format('UWCCANReadSync: NodeID=%d, MUX=0x%s, Offset=%d, Channel=0x%s, Size=%d  tentativo %d di %d' ,
////      [NodeID, IntToHex(MUX, 2), DataByteOffset, IntToHex(Channel, 2), DataSize, Retries , FMaxRetries]));


  //    DoLog(Format('UWCCANReadSync: tentativo %d di %d', [Retries + 1, FMaxRetries]));


      // BlockNum := GetNextBlockNumber;

      // ATTENZIONE !!!
      // 18/11/25      BlockNum := Retries ;
      // inviamo sempre lo stesso block number
      // perchè impostando 300 ms come tempo di ReceiveTimeOut ,
      // la risposta arriva qualche volta dopo i 300 ms per cui rimandando lo stresso block number
      // se la risposta arriva dopo i 300 il block number corrisponde a quallo inviato.
      BlockNum := 1 ;
      Packet := BuildUWCCANPacket(
        UCAN_OPCODE_SDO_CMDREAD,
        BlockNum,
        DataSize,
        NodeID,
        MUX,
        DataByteOffset,
        Channel,
         Data
      );

//      for b in Packet do
//        s := s + IntToHex(b, 2);
//      DoLog(s);

      // Preparo checksum per UWC-CAN (5 byte)
      SetLength(Checksum, 6);
      Checksum[0] := BlockNum;
      Checksum[1] := DataSize;
      Checksum[2] := NodeID;
      Checksum[3] := MUX;
      Checksum[4] := DataByteOffset;
      Checksum[5] := Channel;

      Timer := TStopwatch.StartNew;
      if SendAndWaitResponse(Packet, Checksum, Status, Data) then
      begin
//        DoLog(Format('UWCCANReadSync: Tentativo 0x%s OK  , Status=0x%s' , [ IntToHex(BlockNum, 2) , IntToHex(Status, 2) ]));
        Result := True;

        Break;
      end
      else
      begin
//        DoError(Format('Getway Kullmann UWCCANReadSync: Tentativo %d fallito (Timeout o errore) ',  [Retries]));
        Inc(Retries);
        status := $99;
        sleep(50) ; // pausa opzionale !!!!!!!!!!!!!!!!!!!!!!!!

   //   DoLog('UWCCANReadSync retry num:' + IntToStr(Retries));
      end;
    end;

    if not Result then
      DoError('Getway Kullmann UWCCANReadSync: Fallito dopo ' + IntToStr(FMaxRetries) + ' tentativi');
//    else
//        doLog('Getaway Kullman Richiesta eseguita');


  except
    on E: Exception do
      if Assigned(FOnError) then
        FOnError(Self, 'Errore UWCCANReadSync: ' + E.Message)
      else
        raise;
  end;
end;

procedure TGetewayKullmann.UWCCANReadTask(CodiceProprieta : string; NodeID: Byte; MUX: Word; DataByteOffset, Channel,
  DataSize: Byte; Callback: TResponseCodicePropietaCallbackTask);
begin
  // Cattura tutti i parametri in variabili locali
  var LocalCodiceProprieta := CodiceProprieta;
  var LocalNodeID := NodeID;
  var LocalMUX := MUX;
  var LocalDataByteOffset := DataByteOffset;
  var LocalChannel := Channel;
  var LocalDataSize := DataSize;
  var LocalCallback := Callback;
  TTask.Run(
    procedure
    var
      Data: TBytes;
      Status: Byte;
      Success: Boolean;
    begin
      // Esegue la chiamata sincrona nel task (non blocca UI)
      Success := UWCCANReadSync(LocalNodeID, LocalMUX, LocalDataByteOffset, LocalChannel, LocalDataSize,
        Data, Status);

      // Callback nel thread principale
      if Assigned(LocalCallback) then
      begin
        TThread.Queue(nil,
          procedure
          begin
            LocalCallback(LocalCodiceProprieta, Success, Status, Data);
          end);
      end;
    end);
end;

function TGetewayKullmann.UWCCANWriteRangeSync(NodeID, MUX, DataByteOffset, ChannelStart, ChannelEnd, DataSize: Byte;
  const Data: array of Byte; out LastStatus: Byte; out SuccessCount: Integer): Boolean;
var
  CurrentChannel: Byte;
  Status: Byte;
  Success: Boolean;
//  TotalCount: Integer;
  DatiBlocco: array of Byte;
  DataOffset: Integer;
  LunghezzaBlocco: Integer;
  BytesToCopy: Integer;
  TotaleBytesNcessari: Integer;
  ExtendedData: TBytes;
  i: Integer;
begin
//  Result := False;
  LastStatus := 0;
  SuccessCount := 0;
// TotalCount := 0;

  if not FActive then
    raise Exception.Create('Gateway not connected');

  if not IsConnected then
  begin
    DoError('Getway Kullmann UWCCANWriteRangeSync: gateway non connesso');
    raise Exception.Create('Gateway not connected');
  end;

  if ChannelEnd < ChannelStart then
  begin
    DoError('Getway Kullmann UWCCANWriteRangeSync: ChannelEnd deve essere >= ChannelStart');
    raise Exception.Create('ChannelEnd deve essere >= ChannelStart');
  end;

  LunghezzaBlocco := DataSize;
  SetLength(DatiBlocco, LunghezzaBlocco);


  // Calcolo quanti byte totali servono per coprire tutti i channel/SubIndex
  TotaleBytesNcessari := (ChannelEnd - ChannelStart + 1) * LunghezzaBlocco;

  // Se l'array Data è più corto, aggiungo caaratteri space
  if Length(Data) < TotaleBytesNcessari then
  begin
//    DoLog(Format('Array Data troppo corto: %d byte forniti, %d byte necessari. Estensione con spazi.',
//      [Length(Data), TotaleBytesNcessari]));

    SetLength(ExtendedData, TotaleBytesNcessari);

    // Copia i dati esistenti
    for i := 0 to High(Data) do
      ExtendedData[i] := Data[i];

    // Riempi il resto con spazi
    for i := Length(Data) to TotaleBytesNcessari - 1 do
      ExtendedData[i] := $20;
  end
  else
  begin
    // Usa i dati originali
    SetLength(ExtendedData, Length(Data));
    for i := 0 to High(Data) do
      ExtendedData[i] := Data[i];
  end;


//  DoLog(Format('UWCCANWriteRangeSync: NodeID=%d, MUX=0x%s, Channel da %d a %d, ChunkSize=%d byte, TotalData=%d byte (necessari=%d)',
//    [NodeID, IntToHex(MUX, 2), ChannelStart, ChannelEnd, LunghezzaBlocco, Length(ExtendedData), TotaleBytesNcessari]));


  DataOffset := 0;

  // Itera su tutti i Channel nel range
  for CurrentChannel := ChannelStart to ChannelEnd do
  begin
//    Inc(TotalCount);

    // Calcola quanti byte copiare per questo blocco
    BytesToCopy := Min(LunghezzaBlocco, Length(ExtendedData) - DataOffset);

    if BytesToCopy <= 0 then
    begin
//      DoLog(Format('attenzione Channel=%d: nessun dato rimanente (non dovrebbe accadere)', [CurrentChannel]));
      Break; // Nessun dato rimanente da scrivere
    end;

    // Copia il blocco di dati
    FillChar(DatiBlocco[0], LunghezzaBlocco, 0); // Azzera il buffer
    for i := 0 to BytesToCopy - 1 do
      DatiBlocco[i] := ExtendedData[DataOffset + i];

//    DoLog(Format('  Scrittura %d/%d - Channel=%d, Offset=%d, Bytes=%d',
//      [TotalCount, ChannelEnd - ChannelStart + 1, CurrentChannel, DataOffset, BytesToCopy]));

    Success := UWCCANWriteSync(NodeID, MUX, DataByteOffset, CurrentChannel,
                               DataSize, DatiBlocco, Status);

    LastStatus := Status;

    if Success then
    begin
      Inc(SuccessCount);
     // DoLog(Format('  ✓ Channel=%d scritto con successo (%d byte)', [CurrentChannel, BytesToCopy]));
//      DataOffset := DataOffset + BytesToCopy;
    end
    else
    begin
      DoError(Format('Getway Kullmann Channel=%d ERRORE - Status: 0x%s',
        [CurrentChannel, IntToHex(Status, 2)]));
      // qui posso decidere se contnuare o fermarmi al primo errore
      // se voglio fermarmi : Break;
    end;

    DataOffset := DataOffset + BytesToCopy;
    // Pausa opzionale tra le scritture
    if CurrentChannel < ChannelEnd then
      Sleep(10);
  end;

  Result := (SuccessCount > 0);

  if Result then
    doLog('Getaway Kullman Richiesta eseguita');
//  DoLog(Format('UWCCANWriteRangeSync completato: %d/%d scritture riuscite, %d byte totali scritti',
//    [SuccessCount, TotalCount, DataOffset]));
end;

procedure TGetewayKullmann.UWCCANWriteRangeTask(NodeID: Byte; MUX: Word; DataByteOffset, ChannelStart, ChannelEnd,
  DataSize: Byte; const Data: array of Byte; Callback: TAsyncResponseCallback);
var
  DataCopy: TArray<Byte>;
  i: Integer;
begin
  var LocalNodeID := NodeID;
  var LocalMUX := MUX;
  var LocalDataByteOffset := DataByteOffset;
  var LocalChannelStart := ChannelStart;
  var LocalChannelEnd := ChannelEnd;
  var LocalDataSize := DataSize;
  var LocalCallback := Callback;

  SetLength(DataCopy, Length(Data));
  for i := 0 to High(Data) do
    DataCopy[i] := Data[i];

  TTask.Run(
    procedure
    var
      LastStatus: Byte;
      SuccessCount: Integer;
      Success: Boolean;
    begin
      Success := UWCCANWriteRangeSync(
        LocalNodeID,
        LocalMUX,
        LocalDataByteOffset,
        LocalChannelStart,
        LocalChannelEnd,
        LocalDataSize,
        DataCopy,
        LastStatus,
        SuccessCount);

      if Assigned(LocalCallback) then
      begin
        TThread.Queue(nil,
          procedure
          begin
            LocalCallback(Success, LastStatus, DataCopy);
          end);
      end;
    end);

end;

procedure TGetewayKullmann.UWCCANWriteRangeTask(CodiceProprieta: string; NodeID: Byte; MUX: Word; DataByteOffset,
  ChannelStart, ChannelEnd, DataSize: Byte; const Data: array of Byte; ValoreDaStoricizzare: string;
  Callback: TAsyncResponseWriteCallbackConValore);
var
  DataCopy: TArray<Byte>;
  i: Integer;
begin
  var LocalCodiceProprieta := CodiceProprieta;
  var LocalNodeID := NodeID;
  var LocalMUX := MUX;
  var LocalDataByteOffset := DataByteOffset;
  var LocalChannelStart := ChannelStart;
  var LocalChannelEnd := ChannelEnd;
  var LocalDataSize := DataSize;
  var LocalValoreDaStoricizzare := ValoreDaStoricizzare;
  var LocalCallback := Callback;

  SetLength(DataCopy, Length(Data));
  for i := 0 to High(Data) do
    DataCopy[i] := Data[i];

  TTask.Run(
    procedure
    var
      LastStatus: Byte;
      SuccessCount: Integer;
      Success: Boolean;
    begin
      Success := UWCCANWriteRangeSync(
        LocalNodeID,
        LocalMUX,
        LocalDataByteOffset,
        LocalChannelStart,
        LocalChannelEnd,
        LocalDataSize,
        DataCopy,
        LastStatus,
        SuccessCount);

      if Assigned(LocalCallback) then
      begin
        TThread.Queue(nil,
          procedure
          begin
            LocalCallback(LocalCodiceProprieta, Success, LastStatus, LocalValoreDaStoricizzare);
          end);
      end;
    end);

end;

function TGetewayKullmann.UWCCANWriteSync(NodeID: Byte; MUX: Byte;
DataByteOffset, Channel: Byte; DataSize: Byte; const Data: array of Byte;
out Status: Byte): Boolean;
var
  BlockNum: Byte;
  Packet: TIdBytes;
  Retries: Integer;
  ResponseData: TBytes;
  Checksum: TIdBytes;
begin
  Result := False;

  if not FActive then
    raise Exception.Create('Gateway not connected');

  if not IsConnected then
  begin
    DoError('UWCCANWriteSync: gateway non connesso');
    raise Exception.Create('Gateway not connected');
  end;

//  DoLog(Format('UWCCANWriteSync: NodeID=%d, MUX=0x%s, Offset=%d, Channel=0x%s',
//    [NodeID, IntToHex(MUX, 4), DataByteOffset, IntToHex(Channel, 2)]));


  Retries := 1;
  while Retries <= FMaxRetries do
  begin
//    DoLog(Format('UWCCANWriteSync: tentativo %d di %d', [Retries , FMaxRetries]));




    // ATTENZIONE !!!
    // 18/11/25      BlockNum := Retries ;
    // inviamo sempre lo stesso block number
    // perchè impostando 300 ms come tempo di ReceiveTimeOut ,
    // la risposta arriva qualche volta dopo i 300 ms per cui rimandando lo stresso block number
    // se la risposta arriva dopo i 300 il block number corrisponde a quallo inviato.
    BlockNum := 1 ;
//    BlockNum := GetNextBlockNumber;
    // Packet := BuildUWCCANPacket(UCAN_OPCODE_SDO_CMDWRITE, NodeID, MUX, DataByteOffset, Channel, Data, BlockNum);
    Packet := BuildUWCCANPacket(UCAN_OPCODE_SDO_CMDWRITE, BlockNum, DataSize,
      NodeID, MUX, DataByteOffset, Channel, Data);

    SetLength(Checksum, 6);
    Checksum[0] := BlockNum; // BlockNumber
    Checksum[1] := DataSize; // DataSize
    Checksum[2] := NodeID; // NodeID
    Checksum[3] := MUX; // MUX
    Checksum[4] := DataByteOffset; // DataByteOffset
    Checksum[5] := Channel; // Chanel/SubIndex

    if SendAndWaitResponse(Packet, Checksum, Status, ResponseData) then
    begin
      Result := True;

//      DoLog('UWCCANWriteSync: ✅ successo');
      Break;
    end ;


    sleep(50) ; // pausa opzionale !!!!!!!!!!!!!!!!!!!!!!!!

    Inc(Retries);
    status := $99;
//    if Retries < FMaxRetries then
//      DoLog('UWCCANWriteSync: retry...');
  end;

  if not Result then
    DoError('Getway Kullmann UWCCANWriteSync: fallito dopo ' + IntToStr(FMaxRetries) + ' tentativi');
//  else
//    doLog('Getaway Kullman Richiesta eseguita');

end;


procedure TGetewayKullmann.UWCCANWriteTask(CodiceProprieta: string; NodeID: Byte; MUX: Word; DataByteOffset, Channel,
  DataSize: Byte; const Data: array of Byte; ValoreDaStoricizzare: string;
  Callback: TAsyncResponseWriteCallbackConValore);
var
  DataCopy: TArray<Byte>;
  i: Integer;
  LocalValoreDaStoricizzare : string ;
begin
  var LocalNodeID := NodeID;
  var LocalMUX := MUX;
  var LocalDataByteOffset := DataByteOffset;
  var LocalChannel := Channel;
  var LocalDataSize := DataSize;
  var LocalCallback := Callback;
  var LocalCodiceProprieta := CodiceProprieta;
  LocalValoreDaStoricizzare := ValoreDaStoricizzare;
  // Copia i dati per passarli al task in modo thread-safe
  SetLength(DataCopy, Length(Data));
  for i := 0 to High(Data) do
    DataCopy[i] := Data[i];

  TTask.Run(
    procedure
    var
      Status: Byte;
      Success: Boolean;
    begin
      // Esegue la chiamata sincrona nel task (non blocca UI)
      Success := UWCCANWriteSync(LocalNodeID, LocalMUX, LocalDataByteOffset, LocalChannel,
//        Length(DataCopy), DataCopy, Status);
        LocalDataSize, DataCopy, Status);

      // Callback nel thread principale
      if Assigned(LocalCallback) then
      begin
        TThread.Queue(nil,
          procedure
          begin
//            LocalCallback(CodiceProprieta, Success, Status, []);
            LocalCallback(LocalCodiceProprieta, Success, Status,  LocalValoreDaStoricizzare);
          end);
      end;
    end);

end;

procedure TGetewayKullmann.UWCCANWriteTask(NodeID: Byte; MUX: Word; DataByteOffset, Channel, DataSize: Byte;
  const Data: array of Byte; Callback: TAsyncResponseCallback);
var
  DataCopy: TArray<Byte>;
  i: Integer;
begin
  var LocalNodeID := NodeID;
  var LocalMUX := MUX;
  var LocalDataByteOffset := DataByteOffset;
  var LocalChannel := Channel;
  var LocalDataSize := DataSize;
  var LocalCallback := Callback;

  // Copia i dati per passarli al task in modo thread-safe
  SetLength(DataCopy, Length(Data));
  for i := 0 to High(Data) do
    DataCopy[i] := Data[i];

  TTask.Run(
    procedure
    var
      Status: Byte;
      Success: Boolean;
    begin
      // Esegue la chiamata sincrona nel task (non blocca UI)
      Success := UWCCANWriteSync(LocalNodeID, LocalMUX, LocalDataByteOffset, LocalChannel,
//        Length(DataCopy), DataCopy, Status);
        LocalDataSize, DataCopy, Status);

      // Callback nel thread principale
      if Assigned(LocalCallback) then
      begin
        TThread.Queue(nil,
          procedure
          begin
//            LocalCallback(CodiceProprieta, Success, Status, []);
            LocalCallback( Success, Status, DataCopy);
          end);
      end;
    end);

end;

// ═══════════════════════════════════════════════════════════════════════════
// Metodi sincroni eseguiti in TTask (non bloccano UI)
// Questi metodi sono perfetti per aggiornare griglie o UI senza freeze
// ═══════════════════════════════════════════════════════════════════════════

// Metodi sincroni in TTask (non bloccano UI) - UWC-CAN
{
procedure TGetewayKullmann.UWCCANWriteTask(CodiceProprieta : string; NodeID: Byte; MUX: Word;
DataByteOffset, Channel: Byte; DataSize: Byte; const Data: array of Byte;
Callback: TAsyncResponseWriteCallback);
var
  DataCopy: TArray<Byte>;
  i: Integer;
begin
  var LocalNodeID := NodeID;
  var LocalMUX := MUX;
  var LocalDataByteOffset := DataByteOffset;
  var LocalChannel := Channel;
  var LocalDataSize := DataSize;
  var LocalCallback := Callback;
  var LocalCodiceProprieta := CodiceProprieta;
  // Copia i dati per passarli al task in modo thread-safe
  SetLength(DataCopy, Length(Data));
  for i := 0 to High(Data) do
    DataCopy[i] := Data[i];

  TTask.Run(
    procedure
    var
      Status: Byte;
      Success: Boolean;
    begin
      // Esegue la chiamata sincrona nel task (non blocca UI)
      Success := UWCCANWriteSync(LocalNodeID, LocalMUX, LocalDataByteOffset, LocalChannel,
//        Length(DataCopy), DataCopy, Status);
        LocalDataSize, DataCopy, Status);

      // Callback nel thread principale
      if Assigned(LocalCallback) then
      begin
        TThread.Queue(nil,
          procedure
          begin
//            LocalCallback(CodiceProprieta, Success, Status, []);
            LocalCallback(LocalCodiceProprieta, Success, Status, DataCopy);
          end);
      end;
    end);

end;
}
procedure TGetewayKullmann.UWCCANReadTask(NodeID: Byte; MUX: Word;
DataByteOffset, Channel, DataSize: Byte; Callback: TResponseCallbackTask);
begin
  // Cattura tutti i parametri in variabili locali
  var LocalNodeID := NodeID;
  var LocalMUX := MUX;
  var LocalDataByteOffset := DataByteOffset;
  var LocalChannel := Channel;
  var LocalDataSize := DataSize;
  var LocalCallback := Callback;

  TTask.Run(
    procedure
    var
      Data: TBytes;
      Status: Byte;
      Success: Boolean;
    begin
      // Esegue la chiamata sincrona nel task (non blocca UI)
      Success := UWCCANReadSync(LocalNodeID, LocalMUX, LocalDataByteOffset, LocalChannel, LocalDataSize,
        Data, Status);

      // Callback nel thread principale
      if Assigned(LocalCallback) then
      begin
        TThread.Queue(nil,
          procedure
          begin
            LocalCallback(Success, Status, Data);
          end);
      end;
    end);
end;

procedure TGetewayKullmann.CANOpenWriteTask(NodeID: Byte; Index: Word;
SubIndex: Byte; DataSize: Byte; const Data: array of Byte; Callback: TAsyncResponseCallback);
var
  DataCopy: TArray<Byte>;
  i: Integer;
begin
  // Cattura tutti i parametri in variabili locali
  var LocalNodeID := NodeID;
  var LocalIndex := Index;
  var LocalSubIndex := SubIndex;
  var LocalDataSize := DataSize;
  var LocalCallback := Callback;


  // Copia i dati per passarli al task in modo thread-safe
  SetLength(DataCopy, Length(Data));
  for i := 0 to High(Data) do
    DataCopy[i] := Data[i];

  TTask.Run(
    procedure
    var
      Status: Byte;
      Success: Boolean;
    begin
      // Esegue la chiamata sincrona nel task (non blocca UI)
      Success := CANOpenWriteSync(LocalNodeID, LocalIndex, LocalSubIndex,LocalDataSize, DataCopy, Status);

      // Callback nel thread principale
      if Assigned(LocalCallback) then
      begin
        TThread.Queue(nil,
          procedure
          begin
//            LocalCallback(Success, Status, []);
            LocalCallback(Success, Status, DataCopy);

          end);
      end;
    end);

end;

// Metodi sincroni in TTask (non bloccano UI) - CAN-Open
procedure TGetewayKullmann.CANOpenReadTask(NodeID: Byte; Index: Word;
SubIndex, DataSize: Byte; Callback: TResponseCallbackTask);
begin
  // Cattura tutti i parametri in variabili locali
  var LocalNodeID := NodeID;
  var LocalIndex := Index;
  var LocalSubIndex := SubIndex;
  var LocalDataSize := DataSize;
  var LocalCallback := Callback;


  TTask.Run(
    procedure
    var
      Data: TBytes;
      Status: Byte;
      Success: Boolean;
    begin
      // Esegue la chiamata sincrona nel task (non blocca UI)
      Success := CANOpenReadSync(LocalNodeID, LocalIndex, LocalSubIndex, LocalDataSize,
        Data, Status);

      // Callback nel thread principale
      if Assigned(LocalCallback) then
      begin
        TThread.Queue(nil,
          procedure
          begin
            LocalCallback(Success, Status, Data);
          end);
      end;
    end);
end;

end.


