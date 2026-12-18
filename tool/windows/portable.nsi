!define KIND "Portable"
!include common.nsh
OutFile "${WORK}\Klangtix-Portable.exe"
SilentInstall silent
AutoCloseWindow true

Section
  !insertmacro RequireX64
  InitPluginsDir
  StrCmp $PLUGINSDIR "" failed

  ; Restrict the fresh app directory to its owner and SYSTEM, even under a shared TEMP.
  StrCpy $3 "$PLUGINSDIR\app"
  System::Call 'advapi32::ConvertStringSecurityDescriptorToSecurityDescriptorW(w "D:P(A;OICI;FA;;;OW)(A;OICI;FA;;;SY)", i 1, *p.r1, p 0)i.r0'
  StrCmp $0 0 failed
  System::Call '*(i 12, p r1, i 0)p.r2'
  System::Call 'kernel32::CreateDirectoryW(w r3, p r2)i.r0'
  System::Free $2
  System::Call 'kernel32::LocalFree(p r1)'
  StrCmp $0 0 failed

  !insertmacro ExtractApp "$PLUGINSDIR\app"
  ExecWait '"$OUTDIR\klangtix.exe"' $0
  IfErrors failed
  ; Leave the working directory before NSIS removes this launch's plugin tree.
  SetOutPath "$SYSDIR"
  SetErrorLevel $0
  Quit
failed:
  SetOutPath "$SYSDIR"
  SetErrorLevel 1
  Abort
SectionEnd
