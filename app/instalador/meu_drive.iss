; Instalador do app de Windows. Só para o usuário atual: não pede administrador.
; ISCC /DVersao=0.1.0 instalador\meu_drive.iss
#ifndef Versao
  #define Versao "0.1.0"
#endif

[Setup]
AppId={{6E0D5B0A-7B0E-4C39-9B57-2F6C5E1D8A41}
AppName=Meu Drive
AppVersion={#Versao}
DefaultDirName={autopf}\Meu Drive
DisableProgramGroupPage=yes
DisableDirPage=yes
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
OutputDir=..\build\instalador
OutputBaseFilename=Instalar Meu Drive
Compression=lzma2
SolidCompression=yes
WizardStyle=modern
UninstallDisplayIcon={app}\meu_drive.exe
CloseApplications=yes

[Languages]
Name: "pt"; MessagesFile: "compiler:Languages\BrazilianPortuguese.isl"

[Files]
Source: "..\build\windows\x64\runner\Release\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs

[InstallDelete]
Type: filesandordirs; Name: "{app}\data"

[Icons]
Name: "{autoprograms}\Meu Drive"; Filename: "{app}\meu_drive.exe"; AppUserModelID: "MeuDrive.App"
Name: "{autoprograms}\Meu Drive (dados de exemplo)"; Filename: "{app}\meu_drive.exe"; Parameters: "--mostra"
Name: "{autodesktop}\Meu Drive"; Filename: "{app}\meu_drive.exe"

[Run]
Filename: "{app}\meu_drive.exe"; Description: "Abrir o Meu Drive"; Flags: nowait postinstall skipifsilent
; A atualizacao pedida dentro do app roda com /SILENT /REABRE=1.
Filename: "{app}\meu_drive.exe"; Flags: nowait; Check: Reabre

[Code]
function Reabre: Boolean;
begin
  Result := WizardSilent and (ExpandConstant('{param:REABRE|0}') = '1');
end;
