; Inno Setup script for luma.
;
; Installs to %LOCALAPPDATA%\Programs\luma (per-user, no admin rights needed —
; this is what lets the in-app updater (lib/app/update/) run the installer
; silently and swap files without a UAC prompt).
;
; MyAppVersion is passed from CI via: ISCC /DMyAppVersion=1.0.42 luma.iss
#define MyAppName "luma"
#define MyAppExeName "luma.exe"
#ifndef MyAppVersion
  #define MyAppVersion "0.0.0"
#endif

[Setup]
AppId={{8F1B2C3D-4E5F-4A6B-9C7D-1E2F3A4B5C6D}
AppName={#MyAppName}
AppVersion={#MyAppVersion}
AppPublisher=Hyperlinkhyper1
DefaultDirName={localappdata}\Programs\{#MyAppName}
DefaultGroupName={#MyAppName}
DisableProgramGroupPage=yes
; Per-user install — no UAC prompt, and the updater can silently re-run this
; installer to update itself.
PrivilegesRequired=lowest
OutputBaseFilename=luma-setup
OutputDir=..\..\dist
Compression=lzma2
SolidCompression=yes
; Closes a running luma.exe before copying files, and we relaunch it via the
; [Run] entry below — together this makes silent updates seamless.
; Flutter does not answer Restart Manager's cooperative close message. Force
; closure so a second luma window cannot make a silent update abort.
CloseApplications=force
UninstallDisplayIcon={app}\{#MyAppExeName}
SetupIconFile=..\runner\resources\app_icon.ico

[Files]
Source: "..\..\build\windows\x64\runner\Release\*"; DestDir: "{app}"; Flags: recursesubdirs createallsubdirs ignoreversion

[Tasks]
Name: "desktopicon"; Description: "Create a &desktop shortcut"; GroupDescription: "Additional icons:"

[Icons]
Name: "{group}\{#MyAppName}"; Filename: "{app}\{#MyAppExeName}"
; {userdesktop}, not {commondesktop}: this install is always non-admin
; (PrivilegesRequired=lowest above), and {commondesktop} is the all-users
; desktop, which a non-admin process can never write to. With the wrong
; constant this failed silently on every single install — logged as
; "IPersistFile::Save failed; code 0x80070005" (access denied) under
; /VERYSILENT, where the message box that would normally surface it is
; suppressed — without ever stopping the install or being visible anywhere.
Name: "{userdesktop}\{#MyAppName}"; Filename: "{app}\{#MyAppExeName}"; Tasks: desktopicon

[Run]
; No "skipifsilent" — this must also fire during a silent updater-driven
; install so the app relaunches itself automatically after updating.
;
; Delayed briefly rather than launching luma.exe immediately:
; CloseApplications kills the outgoing process right before the file copy,
; and launching the new luma.exe within the same instant
; intermittently crashed on startup (Event Viewer: dcomp.dll, exception
; 0xE0464645) because the old window's DirectComposition/GPU compositor
; state hadn't been torn down yet. A couple of seconds gives Windows time to
; release it first. Running the executable directly avoids cmd.exe quoting
; bugs and prevents a terminal window from appearing during an update.
Filename: "{app}\{#MyAppExeName}"; Description: "Launch luma"; Flags: nowait postinstall runhidden; BeforeInstall: DelayLumaRelaunch

[Registry]
; luma writes this itself when the user lets Windows start it at sign-in.
Root: HKCU; Subkey: "Software\Microsoft\Windows\CurrentVersion\Run"; ValueType: none; ValueName: "luma"; Flags: dontcreatekey uninsdeletevalue

[UninstallRun]
; Audio Tools' system-wide mic EQ lives outside {app} (Program Files and the
; mic's audio registry keys), so put every microphone back before the files
; go. The helper exits at once, without a UAC prompt, when it was never
; enabled.
Filename: "{app}\luma_apo_setup.exe"; Parameters: "uninstall-all"; Flags: runhidden waituntilterminated; RunOnceId: "LumaApoUninstall"
; Plugin shortcuts on the desktop and the taskbar are made by luma itself.
Filename: "{app}\{#MyAppExeName}"; Parameters: "--remove-shortcuts"; Flags: runhidden waituntilterminated; RunOnceId: "LumaPluginShortcuts"

[Code]
procedure DelayLumaRelaunch;
begin
  Sleep(2000);
end;
