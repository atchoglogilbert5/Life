Unicode True
!include "MUI2.nsh"
!ifndef PAYLOAD
!define PAYLOAD "..\build\windows\x64\runner\Release"
!endif
!define REGKEY "Software\Microsoft\Windows\CurrentVersion\Uninstall\AG5Life"
Name "life app"
OutFile "Life-Setup.exe"
InstallDir "$LOCALAPPDATA\Programs\AG5\life app"
RequestExecutionLevel user
SetCompressor /SOLID lzma
!define MUI_ICON "runner\resources\app_icon.ico"
!define MUI_UNICON "runner\resources\app_icon.ico"
!define MUI_FINISHPAGE_RUN "$INSTDIR\life.exe"
!insertmacro MUI_PAGE_WELCOME
!insertmacro MUI_PAGE_INSTFILES
!insertmacro MUI_PAGE_FINISH
!insertmacro MUI_UNPAGE_CONFIRM
!insertmacro MUI_UNPAGE_INSTFILES
!insertmacro MUI_LANGUAGE "English"

Section "life app"
  SetOutPath "$INSTDIR"
  File /r "${PAYLOAD}\*.*"
  WriteUninstaller "$INSTDIR\Uninstall.exe"
  CreateShortcut "$SMPROGRAMS\life app.lnk" "$INSTDIR\life.exe"
  WriteRegStr HKCU "${REGKEY}" "DisplayName" "life app"
  WriteRegStr HKCU "${REGKEY}" "DisplayVersion" "0.1.0"
  WriteRegStr HKCU "${REGKEY}" "DisplayIcon" "$INSTDIR\life.exe"
  WriteRegStr HKCU "${REGKEY}" "UninstallString" '"$INSTDIR\Uninstall.exe"'
SectionEnd

Section "Uninstall"
  Delete "$SMPROGRAMS\life app.lnk"
  Delete "$INSTDIR\life.exe"
  Delete "$INSTDIR\flutter_windows.dll"
  Delete "$INSTDIR\data\app.so"
  Delete "$INSTDIR\data\icudtl.dat"
  RMDir /r "$INSTDIR\data\flutter_assets"
  RMDir "$INSTDIR\data"
  Delete "$INSTDIR\Uninstall.exe"
  RMDir "$INSTDIR"
  DeleteRegKey HKCU "${REGKEY}"
SectionEnd

