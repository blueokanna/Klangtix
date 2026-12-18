<#
.SYNOPSIS
Builds Klangtix-Portable.exe and Klangtix-Setup.exe from the existing x64 Release.
.DESCRIPTION
Run .\tool\package_windows.ps1 after building Windows Release. Add -Verify to open
and close two portable windows and exercise a separate, isolated /S setup build.
Supply -RuntimeDirectory for a local x64 Microsoft.VC*.CRT redistributable folder
if Visual Studio cannot be discovered. No tools are downloaded or installed.
Setup installs under the current user's LocalAppData\Programs\Klangtix. Setup and
Uninstall.exe accept /S. Uninstall the old build before a file layout change.
.EXAMPLE
powershell.exe -NoProfile -ExecutionPolicy RemoteSigned -File .\tool\package_windows.ps1 -Verify
#>
[CmdletBinding()]
param(
    [string]$MakeNSIS,
    [string]$RuntimeDirectory,
    [switch]$Verify
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$release = Join-Path $root 'build\windows\x64\runner\Release'
$output = Join-Path $root 'build\distribution'
if (!$MakeNSIS) { $MakeNSIS = Join-Path $root 'build\nsis\nsis-3.13\makensis.exe' }
$MakeNSIS = (Get-Item -LiteralPath $MakeNSIS).FullName
if ((& $MakeNSIS /VERSION) -ne 'v3.13') { throw 'NSIS 3.13 is required.' }

function Find-RuntimeDirectory {
    $vswhere = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio\Installer\vswhere.exe'
    if (Test-Path -LiteralPath $vswhere) {
        $vs = & $vswhere -latest -products '*' -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
        if ($vs) {
            $version = (Get-Content -LiteralPath "$vs\VC\Auxiliary\Build\Microsoft.VCRedistVersion.default.txt" -Raw).Trim()
            $crt = Get-ChildItem -LiteralPath "$vs\VC\Redist\MSVC\$version\x64" -Directory -Filter 'Microsoft.VC*.CRT' | Select-Object -First 1
            if ($crt) { return $crt.FullName }
        }
    }
    throw 'Specify -RuntimeDirectory pointing to the Visual Studio x64 redistributable CRT folder.'
}

function Assert-X64Image([string]$Path) {
    $reader = [IO.BinaryReader]::new([IO.File]::OpenRead($Path))
    try {
        $reader.BaseStream.Position = 0x3c
        $reader.BaseStream.Position = $reader.ReadUInt32()
        if ($reader.ReadUInt32() -ne 0x4550 -or $reader.ReadUInt16() -ne 0x8664) {
            throw "Expected x64 Windows image at $Path"
        }
    } finally { $reader.Dispose() }
}

function Copy-Payload([string]$Source, [string]$Destination) {
    foreach ($item in Get-ChildItem -Force -LiteralPath $Source) {
        if (($item.Attributes -band [IO.FileAttributes]::ReparsePoint) -or $item.Name.Contains('$')) {
            throw "Unsupported link or NSIS path in Release at $($item.FullName)"
        }
        $target = Join-Path $Destination $item.Name
        if ($item.PSIsContainer) {
            [void][IO.Directory]::CreateDirectory($target)
            Copy-Payload $item.FullName $target
        } else {
            [IO.File]::Copy($item.FullName, $target)
        }
    }
}

function Build-Package([string]$Name, [string[]]$Defines = @()) {
    $script = Join-Path $PSScriptRoot "windows\$Name.nsi"
    & $MakeNSIS /NOCONFIG /WX /V2 "/DWORK=..\..\build\distribution\$workName" @Defines $script
    if ($LASTEXITCODE -ne 0) { throw "NSIS failed building $Name ($LASTEXITCODE)." }
}

$id = [guid]::NewGuid().ToString('N')
$workName = ".nsis-$id"
$work = Join-Path $output $workName
$payload = Join-Path $work 'app'
$originalTemp, $originalTmp = $env:TEMP, $env:TMP
try {
    [void][IO.Directory]::CreateDirectory($payload)
    $env:TEMP = $env:TMP = [IO.Directory]::CreateDirectory("$work\temp").FullName
    Copy-Payload $release $payload
    foreach ($name in 'klangtix.exe','flutter_windows.dll','rust_lib_klangtix.dll','data\app.so','data\icudtl.dat','data\flutter_assets\AssetManifest.bin','data\flutter_assets\assets\shaders\liquid.frag') {
        if (![IO.File]::Exists("$payload\$name")) { throw "Missing Release file $name" }
    }
    $assets = Join-Path $payload 'data\flutter_assets\assets'
    foreach ($tag in '', 'Arabic', 'SC', 'TC', 'JP', 'KR') {
        $folder = if ($tag -in 'SC','TC','JP','KR') { 'fonts\ui' } else { 'fonts' }
        foreach ($asset in "$folder\NotoSans$tag.ttf", "fonts\NotoSans$tag-OFL.txt") {
            if (![IO.File]::Exists("$assets\$asset")) { throw "Missing font or license $asset" }
        }
    }
    foreach ($asset in 'nodes\cn.json','nodes\taier.json','nodes\regional.json','nodes\LICENSE') {
        if (![IO.File]::Exists("$assets\$asset")) { throw "Missing directory resource $asset" }
    }
    if (Test-Path -LiteralPath "$payload\Uninstall.exe") { throw 'Uninstall.exe is reserved for setup.' }
    foreach ($dll in 'msvcp140.dll','vcruntime140.dll','vcruntime140_1.dll') {
        if (![IO.File]::Exists("$payload\$dll")) {
            if (!$RuntimeDirectory) { $RuntimeDirectory = Find-RuntimeDirectory }
            Copy-Item -LiteralPath (Join-Path $RuntimeDirectory $dll) -Destination $payload
        }
    }
    foreach ($image in Get-ChildItem -LiteralPath $payload -File) {
        if ($image.Extension -in '.exe','.dll') { Assert-X64Image $image.FullName }
    }

    $info = (Get-Item -LiteralPath "$payload\klangtix.exe").VersionInfo
    $version = $info.ProductVersion
    if ($version -notmatch '^\d+\.\d+\.\d+([-+][0-9A-Za-z.+-]+)?$') { throw 'Invalid runner version.' }
    $quad = $info.FileMajorPart, $info.FileMinorPart, $info.FileBuildPart, $info.FilePrivatePart -join '.'
    $items = Get-ChildItem -LiteralPath $payload -Force -Recurse
    $files = $items | Where-Object { !$_.PSIsContainer } | Sort-Object FullName
    $size = [math]::Ceiling(($files | Measure-Object Length -Sum).Sum / 1KB)
    $paths = $files | ForEach-Object { $_.FullName.Substring($payload.Length + 1) }
    $dirs = $items | Where-Object PSIsContainer | Sort-Object FullName -Descending
    $hash = [Security.Cryptography.SHA256]::Create()
    try {
        $layout = [BitConverter]::ToString($hash.ComputeHash([Text.Encoding]::UTF8.GetBytes($paths -join "`n"))) -replace '-',''
    } finally { $hash.Dispose() }

    # Embed the exact removal list in the uninstaller, never read it from a writable file.
    $header = @(
        "!define VERSION $version"
        "!define QUAD $quad"
        "!define SIZE_KB $size"
        "!define LAYOUT $layout"
        '!macro PayloadDirectories Action'
        foreach ($dir in $dirs) {
            '  !insertmacro ${Action} "$INSTDIR\' + $dir.FullName.Substring($payload.Length + 1) + '"'
        }
        '!macroend'
        '!macro DeletePayload'
        '  Delete "$INSTDIR\klangtix.exe"'
        '  IfErrors locked'
        foreach ($path in $paths) {
            if ($path -ne 'klangtix.exe') { '  Delete "$INSTDIR\' + $path + '"' }
        }
        '  IfErrors locked'
        '!macroend'
    )
    [IO.File]::WriteAllLines("$work\payload.nsh", [string[]]$header, [Text.Encoding]::UTF8)
    Build-Package portable
    Build-Package setup
    if ($Verify) {
        if (![Environment]::Is64BitProcess) { throw 'Use 64-bit PowerShell for -Verify.' }
        Build-Package setup @("/DTEST_ID=$id", "/DTEST_ROOT=$work\Profile with spaces")
        & "$PSScriptRoot\windows\verify.ps1" -Work $work -TestId $id
    }
    foreach ($name in 'Klangtix-Portable.exe','Klangtix-Setup.exe') {
        Move-Item -LiteralPath "$work\$name" -Destination "$output\$name" -Force
        Get-Item -LiteralPath "$output\$name" | Select-Object FullName, Length
    }
} finally {
    $env:TEMP, $env:TMP = $originalTemp, $originalTmp
    if (Test-Path -LiteralPath $work) { Remove-Item -LiteralPath $work -Recurse -Force }
}
