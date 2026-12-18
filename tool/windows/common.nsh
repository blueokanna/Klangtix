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
!macro VersionInfo language description
  VIAddVersionKey /LANG=${language} "ProductName" "Klangtix"
  VIAddVersionKey /LANG=${language} "ProductVersion" "${VERSION}"
  VIAddVersionKey /LANG=${language} "FileVersion" "${VERSION}"
  VIAddVersionKey /LANG=${language} "FileDescription" "${description}"
  VIAddVersionKey /LANG=${language} "LegalCopyright" "Copyright (C) 2026 Klangtix"
!macroend
!include /CHARSET=UTF8 languages.nsh

!macro Fail reason
  SetErrorLevel 1
  MessageBox MB_ICONSTOP|MB_OK "${reason}" /SD IDOK
  Abort
!macroend

!macro RequireX64
  ${IfNot} ${RunningX64}
    !insertmacro Fail "$(RequiresX64)"
  ${EndIf}
!macroend

!macro ExtractApp destination
  ClearErrors
  SetOutPath "${destination}"
  IfErrors failed
  File /r "${WORK}\app\*"
  IfErrors failed
!macroend
