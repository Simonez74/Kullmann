unit uDB;

{ Accesso dati unificato: SQLite oppure Firebird Embedded (FireDAC).

  THREAD PRINCIPALE   : DM.Conn  (connessione unica, usata da tutti i frame)
                        DM.Exec(...)
  THREAD SECONDARI    : DM.Enqueue(...)       scrittura asincrona (consigliato)
                        DM.NewConnection      connessione propria, da liberare
                                              nel thread che la usa

  DLL
  - SQLite  : con SQLITE_STATIC definito NON serve nessuna DLL.
              Senza SQLITE_STATIC serve sqlite3.dll (stessa architettura
              32/64 bit dell'exe), percorso in TDBConfig.VendorLib.
  - Firebird: serve sempre fbclient.dll + file embedded (vedi note) }

//  {$DEFINE SQLITE_STATIC}   // commenta questa riga per usare sqlite3.dll esterna

interface

uses
  System.SysUtils, System.Classes, System.SyncObjs, System.Generics.Collections,
  System.Variants, System.StrUtils, Data.DB, system.IOUtils,
  FireDAC.Stan.Intf, FireDAC.Stan.Option, FireDAC.Stan.Error, FireDAC.UI.Intf,
  FireDAC.Phys.Intf, FireDAC.Stan.Def, FireDAC.Stan.Pool, FireDAC.Stan.Async,
  FireDAC.Phys, FireDAC.Phys.SQLite, FireDAC.Phys.SQLiteDef,
  {$IFDEF SQLITE_STATIC}
//  FireDAC.Phys.SQLiteWrapper.Stat,
  {$ENDIF}
  FireDAC.Phys.FB, FireDAC.Phys.FBDef, FireDAC.Stan.Param, FireDAC.DatS,
  FireDAC.DApt.Intf, FireDAC.DApt, FireDAC.VCLUI.Wait,
  FireDAC.Comp.Client, FireDAC.Comp.DataSet, MyThreadLog;

type

  TStoricoProgrammiRecord = record
    Start : boolean;
    Idmacchina : String;
    TotalWeight: String;
    TotalPacks: String;
    DsPrg : string;
  end;


  TConnectionResult = record
    Success: Boolean;
    ErrorMessage: string;
    ErrorClass: string;
  end;


  TDBBackend = (dbSQLite, dbFirebird);

  TDBConfig = record
    Backend: TDBBackend;
    DatabaseFile: string;
    VendorLib: string;  // sqlite3.dll (solo se non statico) o fbclient.dll
    class function Make(ABackend: TDBBackend; const ADatabaseFile: string = '';
      const AVendorLib: string = ''): TDBConfig; static;
  end;

  TDBJob = record
    SQL: string;
    Params: TArray<Variant>;
    Types: TArray<TFieldType>;
  end;

  TDM = class;

  TDBWriterThread = class(TThread)
  private
    FOwner: TDM;
    FQueue: TThreadedQueue<TDBJob>;
  protected
    procedure Execute; override;
  public
    constructor Create(AOwner: TDM);
    destructor Destroy; override;
    procedure Push(const AJob: TDBJob);
  end;

  TDM = class(TDataModule)
  private

    FConfig: TDBConfig;
    FConn: TFDConnection;
    FSQLiteLink: TFDPhysSQLiteDriverLink;
    FFBLink: TFDPhysFBDriverLink;
    FWriter: TDBWriterThread;
    FOnWriteError: TProc<string>;
    class var FInstance: TDM;
    procedure ConfigureDriver;
    procedure ConfigureConnection(AConn: TFDConnection);
    procedure EnsureFirebirdDatabase;
    procedure CreateSchema;
    procedure LogConnectionInfo(const AMessage: string);
  public
    procedure Setup(const AConfig: TDBConfig);
    Function SetupAndConnect(const AConfig: TDBConfig): TConnectionResult;
    destructor Destroy; override;

    { Thread principale }
    procedure Exec(const ASQL: string; const AParams: array of Variant;
      const ATypes: array of TFieldType);
    property Conn: TFDConnection read FConn;

    { Thread secondari }
    function NewConnection: TFDConnection;  // chi la crea la libera (Free)
    procedure Enqueue(const ASQL: string; const AParams: array of Variant;
      const ATypes: array of TFieldType);
    procedure ReportError(const AMsg: string);


    class procedure InitDB(const AConfig: TDBConfig);
    class procedure DoneDB;
    class property Instance: TDM read FInstance;

    { Chiamato nel thread principale quando una scrittura asincrona fallisce }
    property OnWriteError: TProc<string> read FOnWriteError write FOnWriteError;
    property Config: TDBConfig read FConfig;
  end;

// var
////////  DM: TDM;



implementation

{ TDBConfig }

class function TDBConfig.Make(ABackend: TDBBackend; const ADatabaseFile,
  AVendorLib: string): TDBConfig;
var
  Base: string;
begin
  Base := ExtractFilePath(ParamStr(0));
  Result.Backend := ABackend;
  case ABackend of
    dbSQLite:
      begin
//        Result.DatabaseFile := IfThen(ADatabaseFile <> '', ADatabaseFile, Base + 'dati.db');
        Result.DatabaseFile := IfThen(ADatabaseFile <> '', ADatabaseFile, Base + TPath.GetFileNameWithoutExtension(ParamStr(0)) + '.db');

        Result.VendorLib := IfThen(AVendorLib <> '', AVendorLib, Base + 'sqlite3.dll');
      end;
    dbFirebird:
      begin
        Result.DatabaseFile := IfThen(ADatabaseFile <> '', ADatabaseFile, Base + 'dati.fdb');
        Result.VendorLib := IfThen(AVendorLib <> '', AVendorLib, Base + 'firebird\fbclient.dll');
      end;
  end;
end;

{ TDBWriterThread }

constructor TDBWriterThread.Create(AOwner: TDM);
begin
  FOwner := AOwner;
  FQueue := TThreadedQueue<TDBJob>.Create(10000, 2000, 200);
  inherited Create(False);
end;

destructor TDBWriterThread.Destroy;
begin
  FQueue.Free;
  inherited;
end;

procedure TDBWriterThread.Push(const AJob: TDBJob);
begin
  if FQueue.PushItem(AJob) <> wrSignaled then
    raise Exception.Create('Coda scritture DB piena');
end;

{
procedure TDBWriterThread.Execute;
var
  Conn: TFDConnection;
  Job: TDBJob;
  Size: NativeInt;
  N: Integer;
begin
  Conn := nil;
  // Continua finche' non e' stato richiesto lo stop E la coda e' vuota
  while (not Terminated) or (FQueue.QueueSize > 0) do
  begin
    if FQueue.PopItem(Size, Job) <> wrSignaled then
      Continue;
    try
      if Conn = nil then
        Conn := FOwner.NewConnection;
      Conn.StartTransaction;
      try
        N := 0;
        // Raggruppa fino a 200 scritture in un'unica transazione
        repeat
          Conn.ExecSQL(Job.SQL, Job.Params, Job.Types);
          Inc(N);
        until (N >= 200) or (FQueue.QueueSize = 0) or
              (FQueue.PopItem(Size, Job) <> wrSignaled);
        Conn.Commit;
      except
        try Conn.Rollback; except end;
        raise;
      end;
    except
      on E: Exception do
      begin
        FreeAndNil(Conn);          // si riconnette al prossimo giro
        FOwner.ReportError(E.Message);
      end;
    end;
  end;
  FreeAndNil(Conn);
end;
   }


procedure TDBWriterThread.Execute;
var
  Conn: TFDConnection;
  Job: TDBJob;
  Size: NativeInt;
  N: Integer;
begin
  Conn := nil;
  // Continua finche' non e' stato richiesto lo stop E la coda e' vuota
  while (not Terminated) or (FQueue.QueueSize > 0) do
  begin
    if FQueue.PopItem(Size, Job) <> wrSignaled then
      Continue;
    try
      if Conn = nil then
        Conn := FOwner.NewConnection;
      Conn.StartTransaction;
      try
        // Il primo job è già stato estratto dalla coda
        Conn.ExecSQL(Job.SQL, Job.Params, Job.Types);
        N := 1;
        // Raggruppa fino a 200 scritture in un'unica transazione
        while (N < 200) and (FQueue.QueueSize > 0) and
              (FQueue.PopItem(Size, Job) = wrSignaled) do
        begin
          Conn.ExecSQL(Job.SQL, Job.Params, Job.Types);
          Inc(N);
        end;

        Conn.Commit;
      except
        try Conn.Rollback; except end;
        raise;
      end;
    except
      on E: Exception do
      begin
        FreeAndNil(Conn);          // si riconnette al prossimo giro
        FOwner.ReportError(E.Message);
      end;
    end;
  end;
  FreeAndNil(Conn);
end;


{ TDM }

procedure TDM.Setup(const AConfig: TDBConfig);
begin
  FConfig := AConfig;
  ConfigureDriver;
  if FConfig.Backend = dbFirebird then
    EnsureFirebirdDatabase
  else
    ForceDirectories(ExtractFilePath(FConfig.DatabaseFile));

  FConn := TFDConnection.Create(Self);
  ConfigureConnection(FConn);
  FConn.Connected := True;
  CreateSchema;

  FWriter := TDBWriterThread.Create(Self);
end;

destructor TDM.Destroy;
begin
  if Assigned(FWriter) then
  begin
    FWriter.Terminate;
    FWriter.WaitFor;     // svuota la coda prima di chiudere
    FreeAndNil(FWriter);
  end;
  inherited;
end;

class procedure TDM.DoneDB;
begin
//  FreeAndNil(DM);
  FreeAndNil(FInstance);
end;

procedure TDM.ConfigureDriver;
begin
  case FConfig.Backend of
    dbSQLite:
      begin
        FSQLiteLink := TFDPhysSQLiteDriverLink.Create(Self);
        {$IFNDEF SQLITE_STATIC}
        FSQLiteLink.VendorLib := FConfig.VendorLib;
        {$ENDIF}
      end;
    dbFirebird:
      begin
        FFBLink := TFDPhysFBDriverLink.Create(Self);
        FFBLink.VendorLib := FConfig.VendorLib;
      end;
  end;
end;

procedure TDM.ConfigureConnection(AConn: TFDConnection);
begin
  AConn.LoginPrompt := False;
  AConn.Params.Clear;
  case FConfig.Backend of
    dbSQLite:
      begin
        AConn.DriverName := 'SQLite';
        AConn.Params.Values['Database'] := FConfig.DatabaseFile;
        AConn.Params.Values['OpenMode'] := 'CreateUTF8';
        AConn.Params.Values['JournalMode'] := 'WAL';
        AConn.Params.Values['Synchronous'] := 'Normal';
        AConn.Params.Values['LockingMode'] := 'Normal';
        AConn.Params.Values['BusyTimeout'] := '5000';
        AConn.Params.Values['SharedCache'] := 'False';
      end;
    dbFirebird:
      begin
        AConn.DriverName := 'FB';
        AConn.Params.Values['Database'] := FConfig.DatabaseFile;
        AConn.Params.Values['Protocol'] := 'Local';   // embedded
        AConn.Params.Values['User_Name'] := 'SYSDBA';
        AConn.Params.Values['Password'] := 'masterkey';
        AConn.Params.Values['CharacterSet'] := 'UTF8';
      end;
  end;
end;

procedure TDM.EnsureFirebirdDatabase;
var
  C: TFDConnection;
begin
  if FileExists(FConfig.DatabaseFile) then
    Exit;
  ForceDirectories(ExtractFilePath(FConfig.DatabaseFile));
  C := TFDConnection.Create(nil);
  try
    ConfigureConnection(C);
    C.Params.Values['CreateDatabase'] := 'Yes';
    C.Connected := True;
  finally
    C.Free;
  end;
end;

procedure TDM.CreateSchema;
begin
  case FConfig.Backend of
    dbSQLite:
      FConn.ExecSQL(
        'CREATE TABLE IF NOT EXISTS StoricoProgrammi (' +
        ' id INTEGER PRIMARY KEY AUTOINCREMENT,' +
        ' IdMacchina  TEXT (50) NOT NULL,' +
        ' [dataora]  TEXT DEFAULT (datetime(''now'', ''localtime'') ) ' +
                         '  NOT NULL, ' +
        ' StartStop   INTEGER, ' +
        ' DsProgramma TEXT (50), ' +
        ' TotalWeight REAL, ' +
        ' TotalPacks  INTEGER, ' +
        ' Session_Id  INTEGER' +
        ')');
    dbFirebird:
      if FConn.ExecSQLScalar(
           'SELECT COUNT(*) FROM RDB$RELATIONS WHERE RDB$RELATION_NAME = ''MISURE''') = 0 then
        FConn.ExecSQL(
          'CREATE TABLE misure (' +
          ' id INTEGER GENERATED BY DEFAULT AS IDENTITY PRIMARY KEY,' +
          ' data_ora TIMESTAMP NOT NULL,' +
          ' origine VARCHAR(50),' +
          ' valore DOUBLE PRECISION)');
  end;
end;

procedure TDM.Exec(const ASQL: string; const AParams: array of Variant;
  const ATypes: array of TFieldType);
begin
  FConn.ExecSQL(ASQL, AParams, ATypes);
end;

class procedure TDM.InitDB(const AConfig: TDBConfig);
begin
{  if DM <> nil then Exit; // evita doppia inizializzazione
  DM := TDM.CreateNew(nil);
  DM.Setup(AConfig);}
  if FInstance <> nil then Exit; // evita doppia inizializzazione
  FInstance := TDM.CreateNew(nil);
  FInstance.Setup(AConfig);
end;

procedure TDM.LogConnectionInfo(const AMessage: string);
begin
  try
     LogToFile('[Data module] ' + AMessage);
  except
    // Ignoro errori di logging
  end;
end;

function TDM.NewConnection: TFDConnection;
begin
  Result := TFDConnection.Create(nil);
  try
    ConfigureConnection(Result);
    Result.Connected := True;
  except
    Result.Free;
    raise;
  end;
end;

procedure TDM.Enqueue(const ASQL: string; const AParams: array of Variant;
  const ATypes: array of TFieldType);
var
  Job: TDBJob;
  I: Integer;
begin
  Job.SQL := ASQL;
  SetLength(Job.Params, Length(AParams));
  for I := 0 to High(AParams) do
    Job.Params[I] := AParams[I];
  SetLength(Job.Types, Length(ATypes));
  for I := 0 to High(ATypes) do
    Job.Types[I] := ATypes[I];
  FWriter.Push(Job);
end;

procedure TDM.ReportError(const AMsg: string);
begin
  if Assigned(FOnWriteError) then
    TThread.Queue(nil,
      procedure
      begin
        if Assigned(FOnWriteError) then
          FOnWriteError(AMsg);
      end);
end;




function TDM.SetupAndConnect(const AConfig: TDBConfig): TConnectionResult;
begin
  Result.Success := False;
  Result.ErrorMessage := '';
  Result.ErrorClass := '';

  try
    // Disconnetto se già connesso
    if FConn.Connected then
      FConn.Connected := False;

    LogConnectionInfo('Tentativo connessione al database');

    // Tento la connessione
    FConn.Connected := True;

    Result.Success := True;
    LogConnectionInfo('Connessione al dtabase riuscita');

  except
    on E: Exception do
    begin
      Result.Success := False;
      Result.ErrorMessage := E.Message;
      Result.ErrorClass := E.ClassName;
      LogConnectionInfo(Format('Connessione fallita: [%s] %s',
                              [E.ClassName, E.Message]));    end;
  end;
end;

end.
