Unicode true
RequestExecutionLevel user
!include "MUI2.nsh"
!include "FileFunc.nsh"
!include "x64.nsh"

!define NOM "L'Arène Turbo"
!define CLE "Software\Microsoft\Windows\CurrentVersion\Uninstall\Julien94k.AreneTurbo"
Name "${NOM}"
OutFile "..\build\Arene-Turbo-Setup-x64.exe"
InstallDir "$LOCALAPPDATA\Programs\Arene-Turbo"
InstallDirRegKey HKCU "${CLE}" "InstallLocation"
SetCompressor /SOLID zlib
VIProductVersion "${VERSION}.0"
VIAddVersionKey "ProductName" "${NOM}"
VIAddVersionKey "FileDescription" "Installation de ${NOM}"
VIAddVersionKey "FileVersion" "${VERSION}"
VIAddVersionKey "LegalCopyright" "Julien94k"

!insertmacro MUI_PAGE_DIRECTORY
!insertmacro MUI_PAGE_INSTFILES
!define MUI_FINISHPAGE_RUN "$INSTDIR\Arene-Turbo.exe"
!insertmacro MUI_PAGE_FINISH
!insertmacro MUI_UNPAGE_CONFIRM
!insertmacro MUI_UNPAGE_INSTFILES
!insertmacro MUI_LANGUAGE "French"

Function .onInit
  ${IfNot} ${RunningX64}
    MessageBox MB_ICONSTOP "Ce jeu nécessite Windows 64 bits."
    Abort
  ${EndIf}
FunctionEnd

Section
  SetOutPath "$INSTDIR"
  File "..\build\windows\Arene-Turbo.exe"
  File "..\build\windows\turbo.dll"
  SetOutPath "$INSTDIR\licences"
  !include "..\build\ajout-licences.nsh"
  SetOutPath "$INSTDIR"
  ${GetParameters} $0
  ${GetOptions} $0 "/PORTABLE" $1
  ${If} ${Errors}
    WriteUninstaller "$INSTDIR\Desinstaller.exe"
    CreateShortcut "$SMPROGRAMS\Arene-Turbo.lnk" "$INSTDIR\Arene-Turbo.exe"
    WriteRegStr HKCU "${CLE}" "DisplayName" "${NOM}"
    WriteRegStr HKCU "${CLE}" "DisplayVersion" "${VERSION}"
    WriteRegStr HKCU "${CLE}" "DisplayIcon" "$INSTDIR\Arene-Turbo.exe"
    WriteRegStr HKCU "${CLE}" "Publisher" "Julien94k"
    WriteRegStr HKCU "${CLE}" "InstallLocation" "$INSTDIR"
    WriteRegStr HKCU "${CLE}" "UninstallString" '"$INSTDIR\Desinstaller.exe"'
  ${EndIf}
SectionEnd

Section "Uninstall"
  Delete "$SMPROGRAMS\Arene-Turbo.lnk"
  Delete "$INSTDIR\Arene-Turbo.exe"
  Delete "$INSTDIR\turbo.dll"
  Delete "$INSTDIR\Desinstaller.exe"
  !include "..\build\retrait-licences.nsh"
  RMDir "$INSTDIR\licences"
  RMDir "$INSTDIR"
  DeleteRegKey HKCU "${CLE}"
SectionEnd
