unit Frame.Service;

interface

uses
  Winapi.Windows, Winapi.Messages, System.SysUtils, System.Variants, System.Classes,
  Vcl.Graphics, Vcl.Controls, Vcl.Forms,
  // Vcl.Dialogs,
  // Data.DB,
//  Vcl.Samples.Spin,
  Vcl.ComCtrls, Vcl.StdCtrls,
  Vcl.DBCtrls, Vcl.Mask, Vcl.ExtCtrls, Vcl.Buttons
  ,system.UITypes
  ,  System.Threading
, FireDAC.Stan.Intf, FireDAC.Stan.Option, FireDAC.Stan.Param, FireDAC.Stan.Error, FireDAC.DatS
  ,  FireDAC.Phys.Intf, FireDAC.DApt.Intf, FireDAC.Stan.Async, FireDAC.DApt, Data.DB, FireDAC.Comp.DataSet,
  FireDAC.Comp.Client, uDB, VCL.Dialogs, ThreadSafety

  ;

type

//  TLogEvent = procedure(Sender: TObject; const Msg: string) of object;

  TFrameService = class(TFrame)
    DeleteOlds_DateTimePicker: TDateTimePicker;
    BtnDeleteOlds: TButton;
    Memo1: TMemo;
    btnChiudi: TButton;
    lblResult: TLabel;
    ComboBox1: TComboBox;
    Label1: TLabel;
    Label2: TLabel;
    procedure BtnDeleteOldsClick(Sender: TObject);
    procedure btnChiudiClick(Sender: TObject);
  private
    FToken : IAliveToken;
    FOnCloseRequest: TNotifyEvent;
    procedure CaricaComboBox (Combo: TComboBox; Campo, Tabella: string);

    { Private declarations }
  public
    { Public declarations }
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    property OnCloseRequest: TNotifyEvent read FOnCloseRequest write FOnCloseRequest;
  end;

implementation

{$R *.dfm}

procedure TFrameService.btnChiudiClick(Sender: TObject);
begin
  if assigned (FOnCloseRequest) then
    FOnCloseRequest(self);
end;

procedure TFrameService.BtnDeleteOldsClick(Sender: TObject);
var
  LDataLimite: TDate;
  LThread: TThread;
  LRigheEliminate: Integer;
  LToken: IAliveToken;
begin
  // Copia LOCALE del token: la closure deve catturare l'interfaccia, non Self.
  // Scrivendo FToken dentro la closure si legge Self.FToken, cioe' la memoria
  // del frame: se il frame e' gia' distrutto e' un accesso a memoria liberata.
  // LToken invece tiene vivo l'oggetto token (conteggio riferimenti) anche
  // dopo la distruzione del frame, e IsAlive risponde False.
  LToken := FToken;
  // Leggo il controllo VCL nel thread principale, NON dentro il task
  LDataLimite := DeleteOlds_DateTimePicker.Date;
  BtnDeleteOlds.Enabled := False;
  lblResult.Caption := 'work in progress.......';
  LRigheEliminate := 0;

//  tdm.Instance.Enqueue('DELETE FROM StoricoProgrammi where Date(DataOra) < :datalimite',
//                    FormatDateTime('yyyy-mm-dd', LDataLimite), [ftString])

  LThread := TThread.CreateAnonymousThread(
    procedure
    var
      LConn: TFDConnection;
      LQDelete : TFDQuery;
      Err : String;
    begin
      err := '';
      try
        LConn := TDM.Instance.NewConnection ;
        try
          LQdelete := TFDQuery.Create(nil);
          try
            LQDelete.Connection := LConn;
            LQDelete.SQL.Text := 'delete from StoricoProgrammi where Date(DataOra) < :datalimite';
            LQDelete.ParamByName('datalimite').Asstring := FormatDateTime('yyyy-mm-dd', LDataLimite);
            LQDelete.ExecSQL;
            LRigheEliminate := LQDelete.RowsAffected;
          finally
            LQDelete.Free;
          end;
        finally
          LConn.Free;
        end;
      except
        on E: Exception do
          Err := E.Message;
      end;

      TThread.Queue(nil,
        procedure
        begin
          // PRIMA cosa da fare, prima di toccare qualsiasi campo o controllo
          if not LToken.IsAlive then
            exit;

          BtnDeleteOlds.Enabled := True;
          if err <> '' then
          begin
            lblResult.Caption := 'Error during deletion: ' + Err;
            exit;
          end;
          lblResult.Caption := Format('Completed: %d row deleted:', [LRigheEliminate]);
        end
        );
    end);

    // Thread starts suspended; must call Start
    LThread.Start;
end;


procedure TFrameService.CaricaComboBox(Combo: TComboBox; Campo, Tabella: string);
var
  Query: TFDQuery;
begin
  Query := TFDQuery.Create(nil);
  try
    Query.Connection := TDM.Instance.Conn;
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

constructor TFrameService.Create(AOwner: TComponent);
begin
  inherited;
  DeleteOlds_DateTimePicker.Date := now;
  CaricaComboBox(ComboBox1,'IdMacchina','StoricoProgrammi');
  FToken := TAliveToken.Create;
end;

destructor TFrameService.Destroy;
begin
  FToken.Invalidate;
  inherited;
end;

end.
