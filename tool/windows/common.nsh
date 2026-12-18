Unicode true
RequestExecutionLevel user
ManifestSupportedOS Win10
ManifestDPIAware true
CRCCheck force
SetCompressor /SOLID lzma
AllowSkipFiles off
!include LogicLib.nsh
!include x64.nsh
!include "${WORK}\payload.nsh"

Name "Klangtix"
Icon "..\..\windows\runner\resources\app_icon.ico"
VIProductVersion "${QUAD}"
VIAddVersionKey /LANG=1033 "ProductName" "Klangtix"
VIAddVersionKey /LANG=1033 "ProductVersion" "${VERSION}"
VIAddVersionKey /LANG=1033 "FileVersion" "${VERSION}"
VIAddVersionKey /LANG=1033 "FileDescription" "Klangtix ${KIND}"
VIAddVersionKey /LANG=1033 "LegalCopyright" "Copyright (C) 2026 Klangtix"

!macro Fail reason
  SetErrorLevel 1
  MessageBox MB_ICONSTOP|MB_OK "${reason}" /SD IDOK
  Abort
!macroend

!macro RequireX64
  ${IfNot} ${RunningX64}
    !insertmacro Fail "Klangtix requires 64-bit Windows."
  ${EndIf}
!macroend

!macro ExtractApp destination
  ClearErrors
  SetOutPath "${destination}"
  IfErrors failed
  File /r "${WORK}\app\*"
  IfErrors failed
!macroend
