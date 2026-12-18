!define KIND "Setup"
!include common.nsh
!include Win\COM.nsh

; Test destinations are compiled into a separate executable, never runtime options.
!ifdef TEST_ID
  OutFile "${WORK}\Test-Setup.exe"
  !define BASE "${TEST_ROOT}"
  !define MENU "${TEST_ROOT}\Menu"
  !define DESK "${TEST_ROOT}\Desktop"
  !define KEY "Software\Klangtix.PackageTest-${TEST_ID}"
!else
  OutFile "${WORK}\Klangtix-Setup.exe"
  !define BASE "$LOCALAPPDATA"
  !define MENU "$SMPROGRAMS"
  !define DESK "$DESKTOP"
  !define KEY "Software\Microsoft\Windows\CurrentVersion\Uninstall\Klangtix"
!endif
!define DEST "${BASE}\Programs\Klangtix"
!define RUNNER "$INSTDIR\klangtix.exe"
!define UNINSTALLER "$INSTDIR\Uninstall.exe"

UninstallIcon "..\..\windows\runner\resources\app_icon.ico"
BrandingText "Klangtix ${VERSION}"
ComponentText "Install Klangtix ${VERSION} for your account in $INSTDIR."
Page components
Page instfiles
UninstallText "Remove Klangtix from your account? Other files in the installation folder will be kept."
UninstPage uninstConfirm
UninstPage instfiles

!macro Initialize
  SetShellVarContext current
  SetRegView 64
  StrCmp "${BASE}" "" invalid
  StrCmp "${MENU}" "" invalid
  StrCmp "${DESK}" "" invalid
  StrCmp $INSTDIR "${DEST}" 0 invalid
  System::Call 'kernel32::CreateMutexW(p 0, i 0, w "Local\Klangtix.Setup")p.r0 ?e'
  Pop $1
  ${If} $0 P= 0
  ${OrIf} $1 = 183
    !insertmacro Fail "Klangtix setup is already running."
  ${EndIf}
  Return
invalid:
  !insertmacro Fail "Cannot verify the Klangtix installation folder for this account."
!macroend

Function .onInit
  !insertmacro RequireX64
  ; Do not let NSIS /D redirect per-user setup to an arbitrary directory.
  StrCpy $INSTDIR "${DEST}"
  !insertmacro Initialize
FunctionEnd

Function un.onInit
  !insertmacro Initialize
FunctionEnd

; Reject junctions and other reparse points before touching any known descendants.
!macro CheckDirectory path
  StrCpy $0 "${path}"
  System::Call 'kernel32::GetFileAttributesW(w r0)i.r1 ?e'
  Pop $2
  ${If} $1 = -1
    ${If} $2 != 2
    ${AndIf} $2 != 3
      Goto unsafe
    ${EndIf}
  ${Else}
    IntOp $1 $1 & 0x410
    StrCmp $1 16 0 unsafe
  ${EndIf}
!macroend

!macro CheckRoot
  !insertmacro CheckDirectory "${BASE}"
  !insertmacro CheckDirectory "${BASE}\Programs"
  !insertmacro CheckDirectory "$INSTDIR"
!macroend

!macro CheckOwnership
  ReadRegStr $0 HKCU "${KEY}" "InstallLocation"
  StrCmp $0 $INSTDIR 0 unsafe
  ReadRegStr $0 HKCU "${KEY}" "KlangtixLayout"
  StrCmp $0 "${LAYOUT}" 0 unsafe
  !insertmacro PayloadDirectories CheckDirectory
!macroend

!macro AddLink folder value
  ${IfNot} ${FileExists} "${folder}\Klangtix.lnk"
    ClearErrors
    CreateShortcut "${folder}\Klangtix.lnk" "${RUNNER}"
    IfErrors failed
    WriteRegStr HKCU "${KEY}" "${value}" "${folder}\Klangtix.lnk"
    IfErrors failed
  ${EndIf}
!macroend

Section "Klangtix and Start menu shortcut"
  SectionIn RO
  !insertmacro CheckRoot
  ${If} HKCU ${RegKeyIsEmpty} "${KEY}"
    ; Atomic creation refuses even an unregistered directory with the same name.
    CreateDirectory "${BASE}\Programs"
    StrCpy $0 $INSTDIR
    System::Call 'kernel32::CreateDirectoryW(w r0, p 0)i.r1'
    StrCmp $1 0 unsafe
  ${Else}
    !insertmacro CheckOwnership
    ClearErrors
    !insertmacro DeletePayload
    Delete "${UNINSTALLER}"
    IfErrors locked
  ${EndIf}

  !insertmacro ExtractApp "$INSTDIR"
  WriteUninstaller "${UNINSTALLER}"
  IfErrors failed
  WriteRegStr HKCU "${KEY}" "InstallLocation" "$INSTDIR"
  WriteRegStr HKCU "${KEY}" "KlangtixLayout" "${LAYOUT}"
  WriteRegStr HKCU "${KEY}" "DisplayName" "Klangtix"
  WriteRegStr HKCU "${KEY}" "DisplayVersion" "${VERSION}"
  WriteRegStr HKCU "${KEY}" "Publisher" "Klangtix"
  WriteRegStr HKCU "${KEY}" "DisplayIcon" '"${RUNNER}",0'
  WriteRegStr HKCU "${KEY}" "UninstallString" '"${UNINSTALLER}"'
  WriteRegStr HKCU "${KEY}" "QuietUninstallString" '"${UNINSTALLER}" /S'
  WriteRegDWORD HKCU "${KEY}" "EstimatedSize" ${SIZE_KB}
  WriteRegDWORD HKCU "${KEY}" "NoModify" 1
  WriteRegDWORD HKCU "${KEY}" "NoRepair" 1
  IfErrors failed
  !insertmacro AddLink "${MENU}" "StartLink"
  Return
unsafe:
  !insertmacro Fail "The install folder is in use, redirected, or belongs to a different installation. Uninstall any previous version first."
locked:
  !insertmacro Fail "Close Klangtix and retry setup."
failed:
  !insertmacro Fail "Unable to complete setup. Check free space and your account permissions."
SectionEnd

Section "Desktop shortcut"
  !insertmacro AddLink "${DESK}" "DesktopLink"
  Return
failed:
  !insertmacro Fail "Klangtix was installed but the desktop shortcut could not be created."
SectionEnd

; Only remove links created by setup that still point to this installation.
!macro RemoveLink folder value
  ReadRegStr $4 HKCU "${KEY}" "${value}"
  ${If} $4 == "${folder}\Klangtix.lnk"
  ${AndIf} ${FileExists} "$4"
    !insertmacro ComHlpr_CreateInProcInstance ${CLSID_ShellLink} ${IID_IShellLink} r0 ""
    ${If} $0 P<> 0
      ${IUnknown::QueryInterface} $0 '("${IID_IPersistFile}",.r1)'
      ${If} $1 P<> 0
        ${IPersistFile::Load} $1 '(r4,0).r2'
        ${If} $2 = 0
          ${IShellLink::GetPath} $0 '(.r3,${NSIS_MAX_STRLEN},0,4).r2'
          ${If} $2 = 0
          ${AndIf} $3 == "${RUNNER}"
            Delete "$4"
          ${EndIf}
        ${EndIf}
        ${IUnknown::Release} $1 ""
      ${EndIf}
      ${IUnknown::Release} $0 ""
    ${EndIf}
  ${EndIf}
!macroend

!macro RemoveEmpty path
  RMDir "${path}"
!macroend

Section "Uninstall"
  !insertmacro CheckRoot
  !insertmacro CheckOwnership
  SetOutPath "$SYSDIR"
  ClearErrors
  !insertmacro DeletePayload
  !insertmacro RemoveLink "${MENU}" "StartLink"
  !insertmacro RemoveLink "${DESK}" "DesktopLink"
  ClearErrors
  Delete "${UNINSTALLER}"
  IfErrors locked
  DeleteRegKey /ifnosubkeys HKCU "${KEY}"
  IfErrors failed
  !insertmacro PayloadDirectories RemoveEmpty
  RMDir "$INSTDIR"
  Return
unsafe:
  !insertmacro Fail "Cannot verify this Klangtix installation. No files were removed."
locked:
  !insertmacro Fail "Close Klangtix and retry uninstall."
failed:
  !insertmacro Fail "Unable to remove the Klangtix uninstall registration."
SectionEnd
