program Wd4sDashboard;

uses
  {$IFDEF DEBUG}
  FastMM4 in 'FastMM4.pas',
  {$ENDIF }
  Vcl.Forms,
  Forms.Main in 'Forms.Main.pas' {MainForm},
  FrameMain in 'FrameMain.pas' {FrameCp800: TFrame},
  Frame.Service in 'Frame.Service.pas' {FrameService: TFrame},
  Forms.Licenza in 'Forms.Licenza.pas' {FormLicenza},
  GetewayKullmann in 'GetewayKullmann.pas',
  Kullmann.Variabili in 'Kullmann.Variabili.pas',
  Kullmann.Logger in 'Kullmann.Logger.pas',
  Kullmann.Poller in 'Kullmann.Poller.pas',
  funzioni in '\\172.17.0.14\UT_Elettrico\Sorgenti_Delphi\DelphiSorma\Common\funzioni.pas',
  MyThreadLog in '\\172.17.0.14\UT_Elettrico\Sorgenti_Delphi\DelphiSorma\Common\MyThreadLog.pas',
  LicenseCore in '\\172.17.0.14\UT_Elettrico\Sorgenti_Delphi\DelphiSorma\LicenzeDelphi\Common\LicenseCore.pas',
  LicensePublicKey in '\\172.17.0.14\UT_Elettrico\Sorgenti_Delphi\DelphiSorma\LicenzeDelphi\Common\LicensePublicKey.pas',
  uFunzioniKullmann in '\\172.17.0.14\UT_Elettrico\Sorgenti_Delphi\DelphiSorma\Kullmann\Kullmann_Module\uFunzioniKullmann.pas',
  uDB in 'uDB.pas',
  ThreadSafety in '\\172.17.0.14\UT_Elettrico\Sorgenti_Delphi\DelphiSorma\Common\ThreadSafety.pas';

{$R *.res}

begin
  {$IFDEF DEBUG}
  ReportMemoryLeaksOnShutdown := true;
  {$ENDIF}
  Application.Initialize;
  Application.MainFormOnTaskbar := True;

  // Licenza: se non valida mostro la form licenza (ID macchina + importazione).
  // Senza licenza valida il programma non parte (niente DB, niente monitor FTP).
  if not VerificaLicenza then
    Exit;

  Application.CreateForm(TMainForm, MainForm);
  Application.Run;
end.
