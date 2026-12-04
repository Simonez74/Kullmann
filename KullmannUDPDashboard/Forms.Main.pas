unit Forms.Main;

(*
1. FormShow → (ForceQueue) ConnectToDatabase → se fallisce: messaggio, nessun frame
   └─ CreatePanels
   └─ CaricaConfigMacchine('MacchineUDP.ini')
       └─ per ogni macchina: TabSheet + TFrameCp800.Configure(Cfg) + Start
            └─ TKullmannPoller (un thread per macchina, un socket UDP ciascuno)
                 ├─ legge ogni variabile al suo intervallo → OnValore → label
                 └─ al cambio della variabile trigger rilegge e scrive le pesate
                    su CSV (sessioni _1, _2..., controllo salti contatore)

2. Config / chiusura: StopAllMonitors → frame.Shutdown → FreeAndNil(FPoller)
   (ferma il thread e scarta le notifiche in coda)
*)


interface

uses
  Winapi.Windows, Winapi.Messages, System.SysUtils, System.Variants, System.Classes,
  Vcl.Graphics,  Vcl.Controls, Vcl.Forms, Vcl.Dialogs, Vcl.AppEvnts,
 FireDAC.Comp.DataSet, FireDAC.Comp.Client,
   Vcl.ExtCtrls
  , System.IOUtils, Vcl.Menus, Vcl.PlatformDefaultStyleActnCtrls, Vcl.ActnPopup, System.Actions, Vcl.ActnList,
  Vcl.ComCtrls
  ,system.UITypes, System.ImageList, Vcl.ImgList, Vcl.StdCtrls, Vcl.WinXCtrls, Vcl.ToolWin
  ,FrameMain
  ,System.Generics.Collections
  ,System.Threading
  , MyThreadLog,   funzioni
  , system.DateUtils, Frame.Service, Forms.Licenza
  , Kullmann.Variabili, uDB;

const
  // elenco macchine e variabili UDP (accanto all'eseguibile)
  FILE_MACCHINE = 'MacchineUDP.ini';

type

 { TMioTabSheet = class (TTabSheet)
  private
    FIdCp800 : String;
  public
    property idCp800 : String read FIdCp800 write FIdCp800;
  end;
  }


  TMainForm = class(TForm)
    ApplicationEvents1: TApplicationEvents;
    MainPageControl: TPageControl;
    PanelTop: TPanel;
    ToolBar1: TToolBar;
    PanelConfig: TPanel;
    ImageList1: TImageList;
    LabelDBStatus: TLabel;
    PanelMain: TPanel;
    StatusBar1: TStatusBar;

    // pannello connessione
    PanelConnection: TPanel;
    LabelConnectionStatus: TLabel;
    AnimationConnection: TActivityIndicator;
    MemoConnectionError: TMemo;
    ToolButtonDeleteHistorical: TToolButton;
    ToolButtonLicenza: TToolButton;
    PanelTopLine: TPanel;
    PanelDBStatus: TPanel;
    ShapeDBStatus: TShape;

    // contenitori interni del pannello connessione
    PanelConnectionCard: TPanel;
    PanelConnectionIndicator: TPanel;
    PanelConnectionButtons: TPanel;

    procedure FormCreate(Sender: TObject);
    procedure FormShow(Sender: TObject);
    procedure FormClose(Sender: TObject; var Action: TCloseAction);
    procedure FormDestroy(Sender: TObject);
    procedure ApplicationEvents1Exception(Sender: TObject; E: Exception);
    procedure FormCloseQuery(Sender: TObject; var CanClose: Boolean);
    procedure ToolButtonDeleteHistoricalClick(Sender: TObject);
    procedure ToolButtonLicenzaClick(Sender: TObject);
    procedure PanelCenterResize(Sender: TObject);
  private
    { Private declarations }
    FLicenzaTesto: string;
    FFrameList: TObjectList<TFrameCp800>;
    FFrameService: TFrameService;
    FDatabaseConnected: Boolean;
    FIsClosing: Boolean;
    FAvviato: Boolean;   // connessione DB gia' avviata (OnShow)
    FErroreScritturaDB: Boolean; // una scrittura asincrona nel DB e' fallita

    // ultimo errore nella barra di stato (pannello dedicato, non l'indicatore DB)
    procedure MostraUltimoErrore(const AMsg: string);

    procedure ShowConnectionPanel(const AMessage: string; AShowRetry: Boolean = False);
    procedure HideConnectionPanel;
    procedure UpdateConnectionStatus(const AStatus: string; AColor: TColor);

    procedure AggiornaInfoLicenza;

    procedure ConnectToDatabase;
    procedure CreatePanels;

    procedure UpdateStatusBar;
    procedure StopAllMonitors;

    // callback per liberare FramService
    procedure FrameServiceClose(Sender : TObject);
    // callback pulsante Chiudi del frame configurazione
    procedure MostraVistaPrincipale;
  public
    { Public declarations }
  end;

var
  MainForm: TMainForm;


/// il flusso è : ConnectToDatabase -> crea i frame → ogni frame si gestisce da solo.
//  FormDestroy → libera la lista → ogni frame si distrugge → ogni monitor si ferma.

implementation

{$R *.dfm}

uses
  System.Math, LicenseCore;

//uses Myfunc.Utils, Myfunc.Strings;
//uses Myfunc.Utils;

const
  // palette interfaccia (BGR)
  CLR_OK       = $004A9E2E; // verde
  CLR_ERR      = $003834D1; // rosso
  CLR_WAIT     = $0000A1E0; // ambra
  CLR_ACCENT   = $00C06700; // blu icone
  CLR_DISABLED = $00A0A0A0;

  // pannelli della barra di stato
  SB_DATABASE    = 0;
  SB_ERRORE      = 4; // aggiunto in FormCreate





{ TMainForm }

procedure TMainForm.AggiornaInfoLicenza;
var
  Info: TLicenseInfo;
  Stato: TLicenseState;
begin
  try
    Stato := StatoLicenza(Info);
    if Stato = lsValid then
      FLicenzaTesto := 'Licenza: ' + Info.Cliente
    else
      FLicenzaTesto := 'Licenza: ' + LicenseStateText(Stato);
  except
    on E: Exception do
    begin
      FLicenzaTesto := 'Licenza: n/d';
      LogToFile('Errore lettura stato licenza: ' + E.Message);
    end;
  end;
end;



procedure TMainForm.PanelCenterResize(Sender: TObject);
var
  Panel: TWinControl;
  C: TControl;
  I: Integer;
begin
  // centra i controlli figli (indicatore di attivita' / pulsante Riprova)
  Panel := Sender as TWinControl;
  for I := 0 to Panel.ControlCount - 1 do
  begin
    C := Panel.Controls[I];
    C.SetBounds((Panel.ClientWidth - C.Width) div 2, (Panel.ClientHeight - C.Height) div 2,
      C.Width, C.Height);
  end;
end;


procedure TMainForm.FormCreate(Sender: TObject);
begin
  FDatabaseConnected := False;
  FIsClosing := False;

  FFrameList := TObjectList<TFrameCp800>.Create(true);

  // Setup pannello connessione (inizialmente nascosto)
  PanelConnection.Visible := False;

  // Configurazione degli ApplicationEvents
  ApplicationEvents1.OnException := ApplicationEvents1Exception;

  // pannello "ultimo errore" in fondo alla barra di stato (l'ultimo pannello
  // occupa lo spazio rimasto); il testo intero e' anche nel suggerimento
  while StatusBar1.Panels.Count <= SB_ERRORE do
    StatusBar1.Panels.Add;
  // la licenza (pannello 3) non e' piu' l'ultimo: larghezza fissa
  StatusBar1.Panels[3].Width := 200;
  StatusBar1.ShowHint := True;

  UpdateConnectionStatus('Database: Non connesso', CLR_ERR);
  // il servizio storico usa il DB: attivo solo a connessione riuscita
  ToolButtonDeleteHistorical.Enabled := False;
  AggiornaInfoLicenza;
end;

procedure TMainForm.FormShow(Sender: TObject);
begin
  Caption :=  Application.title +  ' Version: ' +  VersionInformation;

  // OnShow puo' scattare piu' volte (es. finestra ricreata): avvio una volta sola
  if FAvviato then
    Exit;
  FAvviato := True;

  ShowConnectionPanel('Connessione al database in corso...', False);

  // Connessione DOPO che la form e' stata disegnata: in OnShow la finestra
  // non e' ancora visibile e un MessageDlg di errore comparirebbe "nel vuoto"
  TThread.ForceQueue(nil,
    procedure
    begin
      if not FIsClosing then
        ConnectToDatabase;
    end);
end;

procedure TMainForm.MostraVistaPrincipale;
begin
  PanelConfig.Visible := False;
  PanelMain.Visible := True;
  PanelMain.BringToFront;
  // il pannello connessione (se visibile) deve restare sopra le tab
  if PanelConnection.Visible then
    PanelConnection.BringToFront;
end;

procedure TMainForm.FrameServiceClose(Sender: TObject);
begin
  // nascondo il frame
  if Assigned(FFrameService) then
    FFrameService.Visible := False;


  // Nascondo pannello configurazione
  MostraVistaPrincipale;


  ToolButtonDeleteHistorical.Enabled := true;
end;

procedure TMainForm.ShowConnectionPanel(const AMessage: string; AShowRetry: Boolean);
begin
  LabelConnectionStatus.Caption := AMessage;

  // in attesa: solo indicatore; in errore: dettaglio + pulsante Riprova
  AnimationConnection.Animate := not AShowRetry;
  PanelConnectionIndicator.Visible := not AShowRetry;
  PanelConnectionButtons.Visible := AShowRetry;
  MemoConnectionError.Visible := AShowRetry;

  if not AShowRetry then
  begin
    MemoConnectionError.Lines.Clear;
    UpdateConnectionStatus('Database: connessione in corso...', CLR_WAIT);
  end;

  PanelConnection.Visible := True;

  PanelConnection.BringToFront;
end;

procedure TMainForm.StopAllMonitors;
var
  frame : TFrameCp800;
  i: Integer;
  ErrorCount, StoppedCount: Integer;
  StartTime: TDateTime;
const
  MAX_WAIT_MS = 5000; // 5 secondi max per frame
begin
  if not Assigned(FFrameList) or (FFrameList.Count = 0) then
  begin
    LogToFile('StopAllMonitors: No frames to stop');
    Exit;
  end;

  StoppedCount := 0;
  ErrorCount := 0;

  Screen.Cursor := crHourGlass;
  try
    LogToFile(Format('Stopping %d monitors...', [FFrameList.Count]));

    // PASSO 1:
    // Fermo tutti i monitor in ordine inverso (ultimo creato, primo fermato)
    for i := FFrameList.Count - 1 downto 0 do
    begin
      frame := FFrameList[i];
      if Assigned(frame) then
      begin
        try
          StartTime := Now;
//          frame.StopAllMonitoring;

          // Shutdown ferma i thread e libera FMonitor/FMonitorWeight
          frame.Shutdown;

          // aspetto che il cleanup finisca
          while frame.IsRunning and
                (MilliSecondsBetween(Now, StartTime) < MAX_WAIT_MS) do
          begin
            Application.ProcessMessages;
            Sleep(50);
          end;


          if frame.IsRunning then
          begin
            LogToFile(Format('  WARNING: Frame %d still running after timeout', [i]));
            Inc(ErrorCount);
          end
          else
          begin
            Inc(StoppedCount);
            LogToFile(Format('  Frame %d stopped successfully', [i]));
          end;

        except
          on E: Exception do
          begin
            Inc(ErrorCount);
            LogToFile(Format('Errore durante stop monitor %d: %s', [i, E.Message]));
            // Log dell'errore (opzionale)
            // ShowMessage('Error stopping monitor: ' + E.Message);
          end;
        end;
      end;
    end;


    // Log finale
    LogToFile(Format('StopAllMonitors completed: %d stopped, %d error',
                     [StoppedCount, ErrorCount]));

    // mostro un messaggio se ci sono stati errori
    if ErrorCount > 0 then
      ShowMessage(Format('Attention: %d monitors generated errors during shutdown.' +
                         sLineBreak + 'See log for details.',
                         [ErrorCount]));
//    else
//      ShowMessage('Tutti i monitor sono stati fermati correttamente.');


  finally
    Screen.Cursor := crDefault;
    // Aggiorna la status bar
    UpdateStatusBar;
  end;


end;

procedure TMainForm.MostraUltimoErrore(const AMsg: string);
var
  Testo: string;
begin
  Testo := Format('Last error %s: %s', [FormatDateTime('dd/mm hh:nn:ss', Now),
    StringReplace(AMsg, sLineBreak, ' ', [rfReplaceAll])]);
  if StatusBar1.Panels.Count > SB_ERRORE then
    StatusBar1.Panels[SB_ERRORE].Text := Testo;
  StatusBar1.Hint := Testo;
end;

procedure TMainForm.HideConnectionPanel;
begin
  AnimationConnection.Animate := False;
  PanelConnection.Visible := False;
end;

procedure TMainForm.UpdateConnectionStatus(const AStatus: string; AColor: TColor);
begin
  // testo sempre leggibile, lo stato e' dato dal colore del pallino
  LabelDBStatus.Caption := AStatus;
  LabelDBStatus.Hint := AStatus;
  ShapeDBStatus.Brush.Color := AColor;

  if Assigned(StatusBar1) and (StatusBar1.Panels.Count > 0) then
    StatusBar1.Panels[0].Text := AStatus;
end;



procedure TMainForm.CreatePanels;
var
  FileMacchine: string;
  Macchine: TArray<TConfigMacchina>;
  Cfg: TConfigMacchina;
  FFrame: TFrameCp800;
  TabSheet: TTabSheet;
begin
  FFrameList.Clear;

  // Rimuovo tutte le tab esistenti
  while MainPageControl.PageCount > 0 do
    MainPageControl.Pages[0].Free;

  // Macchine e variabili dal file di configurazione (riletto a ogni CreatePanels:
  // le modifiche all'ini si applicano uscendo dalla configurazione)
  FileMacchine := TPath.Combine(ExtractFilePath(ParamStr(0)), FILE_MACCHINE);
  try
    Macchine := CaricaConfigMacchine(FileMacchine);
  except
    on E: Exception do
    begin
      LogToFile('Errore lettura ' + FileMacchine + ': ' + E.Message);
      MessageDlg('Errore nel file di configurazione macchine:' + sLineBreak +
        FileMacchine + sLineBreak + sLineBreak + E.Message, mtError, [mbOK], 0);
      UpdateStatusBar;
      Exit;
    end;
  end;

  if Length(Macchine) = 0 then
  begin
    ShowMessage('Attention. No machines configured in ' + FILE_MACCHINE + ' ([Macchine] Elenco=...).');
    UpdateStatusBar;
    Exit;
  end;

  for Cfg in Macchine do
  begin
    TabSheet := nil;
    FFrame := nil;
    try
      TabSheet := TTabSheet.Create(MainPageControl);
      TabSheet.Caption := Cfg.Nome;
      TabSheet.PageControl := MainPageControl;

      FFrame := TFrameCp800.Create(nil);
      FFrame.Align := alClient;
      FFrame.Parent := TabSheet;
      FFrame.Name := Format('ServerFrame_%d', [FFrameList.Count + 1]);

      FFrame.Configure(Cfg);

      // Start crea il TKullmannPoller della macchina e lo avvia
      FFrame.Start;

      FFrameList.Add(FFrame);
    except
      on E: Exception do
      begin
        LogToFile(Format('Errore configurazione frame macchina %s: %s', [Cfg.Id, E.Message]));
        // Libero ENTRAMBI in caso di errore
        if Assigned(FFrame) then
          FFrame.Free;
        if Assigned(TabSheet) then
          TabSheet.Free;
      end;
    end;
  end;

  LogToFile(Format('Caricate %d macchine da %s', [FFrameList.Count, FILE_MACCHINE]));

  UpdateStatusBar;

  // Seleziona la prima tab
  if MainPageControl.PageCount > 0 then
    MainPageControl.ActivePageIndex := 0;
end;


procedure TMainForm.UpdateStatusBar;
begin
  if not Assigned(StatusBar1) then
    Exit;

  if StatusBar1.Panels.Count < 4 then
    Exit;

  // Pannello 0: Stato connessione
  if not FDatabaseConnected then
    StatusBar1.Panels[SB_DATABASE].Text := 'Database: Not connected'
  else if FErroreScritturaDB then
    StatusBar1.Panels[SB_DATABASE].Text := 'Database: write error'
  else
    StatusBar1.Panels[SB_DATABASE].Text := 'Database: Connected';

  // Pannello 1: Numero macchine
  StatusBar1.Panels[1].Text := Format('wd4s Active: %d', [FFrameList.Count]);

  // Pannello 2: Ultimo aggiornamento
  StatusBar1.Panels[2].Text := 'Last update: ' + FormatDateTime('hh:nn:ss', Now);

  // Pannello 3: cliente della licenza
  StatusBar1.Panels[3].Text := FLicenzaTesto;
end;


procedure TMainForm.ConnectToDatabase;
// SQLite e' un file locale: apertura e creazione delle tabelle durano pochi ms,
// quindi si fa nel thread principale, senza task. Se fallisce: messaggio,
// pannello con i dettagli e NESSUN frame (i frame scrivono lo storico nel DB).
// Cause tipiche: sqlite3.dll mancante o di architettura diversa (32/64 bit),
// cartella non scrivibile, file .db bloccato o danneggiato.
var
  Cfg: TDBConfig;
begin
  Cfg := TDBConfig.Make(dbSQLite);
  try
    // InitDB apre la connessione (Setup) e crea le tabelle: e' qui che fallisce
    TDM.InitDB(Cfg);
    // scrittura asincrona fallita (eseguito nel thread principale):
    // indicatore DB rosso fino al riavvio, i dati di quella scrittura sono persi
    TDM.Instance.OnWriteError :=
      procedure(Msg: string)
      begin
        LogToFile('Database write error: ' + Msg);
        if FIsClosing then
          Exit;
        FErroreScritturaDB := True;
        UpdateConnectionStatus('Database: write error', CLR_ERR);
        MostraUltimoErrore('Database: ' + Msg);
      end;
    FDatabaseConnected := True;
  except
    on E: Exception do
    begin
      FDatabaseConnected := False;
      // InitDB assegna l'istanza PRIMA di Setup: se Setup fallisce resta un TDM
      // a meta' (e un nuovo InitDB non farebbe nulla). La libero.
      try
        TDM.DoneDB;
      except
      end;

      LogToFile(Format('Database connection failed [%s] %s - file %s',
        [E.ClassName, E.Message, Cfg.DatabaseFile]));

      UpdateConnectionStatus('Database: Not connected', CLR_ERR);
      ToolButtonDeleteHistorical.Enabled := False;

      MemoConnectionError.Lines.Clear;
      MemoConnectionError.Lines.Add('Error detail:');
      MemoConnectionError.Lines.Add(Format('[%s] %s', [E.ClassName, E.Message]));
      MemoConnectionError.Lines.Add('');
      MemoConnectionError.Lines.Add('Database: ' + Cfg.DatabaseFile);
      MemoConnectionError.Lines.Add('Library:  ' + Cfg.VendorLib);
      ShowConnectionPanel('Impossibile connettersi al database', True);
      UpdateStatusBar;

      MessageDlg('Unable to connect to the database.' + sLineBreak +
        'The machine monitors do not start up.' + sLineBreak + sLineBreak +
        E.Message + sLineBreak + sLineBreak +
        'Database: ' + Cfg.DatabaseFile, mtError, [mbOK], 0);
      Exit;
    end;
  end;

  HideConnectionPanel;
  UpdateConnectionStatus('Database: Connected', CLR_OK);
  ToolButtonDeleteHistorical.Enabled := True;

  // Database pronto: creo un frame per ogni macchina del file ini
  CreatePanels;
  UpdateStatusBar;
end;


procedure TMainForm.ToolButtonDeleteHistoricalClick(Sender: TObject);
begin
  // Creo frame Service solo se non esiste
  if not Assigned(FFrameService) then
  begin
//    FFrameService := TFrameService.Create(nil);
    FFrameService := TFrameService.Create(self);
    FFrameService.Parent := PanelConfig;
    FFrameService.Align := alClient;
    FFrameService.OnCloseRequest := FrameServiceClose;
  end;

  // PanelConfig contiene anche il frame configurazione: mostro solo il Service
  // (dopo una prima chiusura il Service era rimasto nascosto)
  FFrameService.Visible := True;
  FFrameService.BringToFront;

  PanelConfig.Visible := True;
  PanelConfig.Align := alClient;
  PanelConfig.BringToFront;
  PanelMain.Visible := False;

  ToolButtonDeleteHistorical.Enabled := false;
end;

procedure TMainForm.ToolButtonLicenzaClick(Sender: TObject);
begin
  // Consultazione / sostituzione della licenza: i monitor continuano a girare
  MostraLicenza;
  AggiornaInfoLicenza;
  UpdateStatusBar;
end;

procedure TMainForm.ApplicationEvents1Exception(Sender: TObject; E: Exception);
var
  ErrorMsg: string;
//  IsShutdownException: Boolean;
//  IsCritical: Boolean;
begin
  // ═══════════════════════════════════════════════════════════
  // 1. LOGGO SEMPRE L'ERRORE
  // ═══════════════════════════════════════════════════════════
  try
    ErrorMsg := Format('ERRORE [%s] %s', [E.ClassName, E.Message]);
    LogToFile( 'Eccezione non gestita -> ' +  ErrorMsg);
  except
    // Se anche il log fallisce, ignoro
  end;

  // Durante shutdown: esco im maniera silenziosa
 { IsShutdownException :=
    Application.Terminated or
    FIsClosing or
    (csDestroying in ComponentState);
  }

  if Application.Terminated or
    FIsClosing or
    (csDestroying in ComponentState) then
      exit;





{  if IsShutdownException and
     ((E is EAccessViolation) or
      (E is EInvalidPointer) or
      (E.Message.Contains('canvas')) or
      (E.Message.Contains('destroyed')) or
      (E.Message.Contains('cannot focus')))  then
  begin
    try
      LogToFile('Eccezione ignorata durante chiusura applicazione: ' + ErrorMsg);
    except
    end;
    Exit;
  end;
}

  // EAccessViolation / EOutOfMemory: stato potenzialmente corrotto
  // meglio riavviare che continuare a rischio
  if (E is EAccessViolation) or (E is EOutOfMemory) then
  begin
    LogToFile('CRITICAL - forcing application close' + e.Message);
    // Mostra un messaggio di errore all'utente
    MessageBox(Handle,
                 PChar('Critical Error' + sLineBreak + ErrorMsg + sLineBreak +
                       'The application will close' ),
                 'Critical Error',
                 MB_OK or MB_ICONERROR or MB_SYSTEMMODAL );

    Application.Terminate;
    exit;
  end;

  // Per tutto il resto: loggo e notifico senza bloccare.
  // NON nell'indicatore del database: un errore qualsiasi lo farebbe
  // sembrare scollegato.
  MostraUltimoErrore(E.Message);
  LogToFile('Non-critical exception handled, continuing.');
end;


// =================================================================
// CHIUSURA - ordine corretto:
//   1) FormCloseQuery  → chiedi conferma
//   2) FormClose       → fermoa i monitor (Clear), poi il database
//   3) FormDestroy     → libero le liste (già vuote)
// =================================================================
procedure TMainForm.FormClose(Sender: TObject; var Action: TCloseAction);
//var
//  i : integer;
begin
  FIsClosing := True;

  LogToFile('═══ Application closing ═══');

  // PASSO 1: Fermo tutti i monitor
  try
    StopAllMonitors;



  except
    on E: Exception do
      LogToFile('FormClose - Errore durante StopAllMonitors: ' + E.Message);
  end;


  // Piccola pausa per assicurarsi che tutti i thread siano terminati
  Sleep(500);
  Application.ProcessMessages;

  // PASSO 2: Ora posso liberare i frame (i monitor sono fermati)
  if Assigned(FFrameList) then
  begin
    try
      FFrameList.Clear;
      LogToFile('Frame list cleared successfully');
    except
      on E: Exception do
      begin
        LogToFile('FormClose - Errore durante FormClose: ' + E.Message);
        // Forzo svuotamento
        try
          while FFrameList.Count > 0 do
          begin
            FFrameList.Delete(0);
            LogToFile('FormClose - Errore durante FormClose svuotamento forzato: ' + E.Message);
          end;
        except
        end;
      end;
    end;
  end;

  // PASSO 3: ora libero le tab (a questo punto i frame non ci sono più).
  try
    while MainPageControl.PageCount > 0 do
      MainPageControl.Pages[0].Free;
    LogToFile(' FormClose - All tabs destroyed');
  except
    on E: Exception do
      LogToFile('FormClose - Errore durante clear tab pages: ' + E.Message);
  end;


 LogToFile('═══ FormClose completed ═══');

//  action := TCloseAction.caFree;
end;

procedure TMainForm.FormCloseQuery(Sender: TObject; var CanClose: Boolean);
var
  response: Integer;
begin
  // Chiedi conferma prima di chiudere se ci sono monitor attivi
   if Assigned(FFrameList) and ( FFrameList.Count > 0 ) then
  begin
   response := AskConfirmation('UDP monitors are still active. Do you want to stop them and close the application?',
                [], 5000) ;



    {
    response := MessageDlg(
      'FTP monitors are still active. Do you want to stop them and close the application?',
      mtConfirmation,
      [mbYes, mbNo],
      0
    );
    }

    if response = mrYes then
    begin
      // Ferma tutti i monitor prima di chiudere
   ///////// 03/02   StopAllMonitors;
      CanClose := True;
      FIsClosing := True;
    end
    else
    begin
      CanClose := False;
     FIsClosing := False;
    end;
  end
  else
  begin
    CanClose := True;
    FIsClosing := True;
  end;
end;

procedure TMainForm.FormDestroy(Sender: TObject);
begin
  // FFrameList è già stato svuotato in FormClose.
  // Qui libero solo la lista stessa e gli altri oggetti.
{  try
    if DMIConsole.FDConnection.Connected then
      DMIConsole.FDConnection.Connected := False;
  except
  end;
 }
  // A questo punto FFrameList dovrebbe già essere vuota
  try
    if assigned(FFrameList) then
      FreeAndNil(FFrameList);
  except
    on E: Exception do
      LogToFile('FormDestroy - Errore free frame list: ' + E.Message);
  end;


  TDM.DoneDB;
  LogToFile('Applicazione chiusa normalmente');
end;

end.
