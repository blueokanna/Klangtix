# Host template from CPF-Flutter/flutter_flutter 3.47.7+ohos-0.0.1-pre. See ohos\LICENSE.flutter.
[CmdletBinding(DefaultParameterSetName = 'Build')]
param(
    [Parameter(ParameterSetName = 'Build')]
    [Parameter(ParameterSetName = 'Test')]
    [string] $Flutter = 'flutter',
    [Parameter(Mandatory, ParameterSetName = 'Test')]
    [switch] $TestAdapter,
    [Parameter(ParameterSetName = 'Build')]
    [ValidateSet('debug', 'profile', 'release')]
    [string] $Mode = 'release',
    [Parameter(ParameterSetName = 'Build')]
    [string] $SigningProfile,
    [Parameter(Mandatory, ParameterSetName = 'Icons')]
    [switch] $SyncIconsOnly
)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$ohos = Join-Path $root 'ohos'

function Sync-OhosIcons([string] $HostDirectory) {
    Add-Type -AssemblyName System.Drawing
    $branding = Join-Path $root 'assets\branding'
    $icons = @{
        'mark-black.png' = 'AppScope\resources\base\media\icon_foreground.png'
        'mark-white.png' = 'AppScope\resources\dark\media\icon_foreground.png'
        'icon-light.png' = 'entry\src\main\resources\base\media\start_icon.png'
        'icon-dark.png'  = 'entry\src\main\resources\dark\media\start_icon.png'
    }
    foreach ($name in $icons.Keys) {
        $source = Join-Path $branding $name
        if (-not (Test-Path -LiteralPath $source -PathType Leaf)) { throw "Missing branding asset $source" }
        $image = [System.Drawing.Bitmap]::FromFile($source)
        try {
            if ($image.Width -ne 1024 -or $image.Height -ne 1024 -or
                $image.RawFormat.Guid -ne [System.Drawing.Imaging.ImageFormat]::Png.Guid) {
                throw "Expected a 1024 x 1024 PNG at $source"
            }
            if ($name -like 'mark-*' -and $image.GetPixel(0, 0).A -ne 0) {
                throw "Expected a transparent mark at $source"
            }
        } finally {
            $image.Dispose()
        }
    }
    foreach ($name in $icons.Keys) {
        $target = Join-Path $HostDirectory $icons[$name]
        $null = [IO.Directory]::CreateDirectory((Split-Path -Parent $target))
        Copy-Item -LiteralPath (Join-Path $branding $name) -Destination $target -Force
    }
}

function Assert-OhosFlutter([string] $Version, [string] $Repository) {
    $cpf = $Repository -match '^(?:https://|ssh://git@|git@)gitcode\.com[/:]CPF-Flutter/flutter_flutter(?:\.git)?/?$'
    if ($Version -notmatch '^3\.47\.\d+(?:[+-]ohos(?:[-.][a-z0-9]+)*)?$' -or
        (-not $cpf -and $Version -notmatch '[+-]ohos')) {
        throw "Expected CPF-Flutter HarmonyOS 3.47.x, found '$Version'. Pass -Flutter with the CPF SDK bin\flutter.bat path."
    }
}

function Copy-OhosBuildInputs([string] $Destination) {
    # Stage only sources so Flutter can resolve packages and generate platform files in isolation.
    $paths = @(
        'pubspec.yaml', 'LICENSE', 'lib', 'assets\nodes', 'assets\branding\mark-black.png',
        'assets\fonts', 'assets\shaders', 'rust_builder\pubspec.yaml', 'rust_builder\lib',
        'ohos\AppScope', 'ohos\build-profile.json5', 'ohos\oh-package.json5',
        'ohos\hvigorconfig.ts', 'ohos\hvigorfile.ts', 'ohos\hvigor\hvigor-config.json5',
        'ohos\entry\build-profile.json5', 'ohos\entry\hvigorfile.ts',
        'ohos\entry\oh-package.json5', 'ohos\entry\src\main'
    )
    if (Test-Path -LiteralPath (Join-Path $root 'pubspec.lock') -PathType Leaf) { $paths += 'pubspec.lock' }
    foreach ($path in $paths) {
        $target = Join-Path $Destination $path
        $null = [IO.Directory]::CreateDirectory((Split-Path -Parent $target))
        Copy-Item -LiteralPath (Join-Path $root $path) -Destination $target -Recurse
    }

    # Standalone material_ui has exhaustive switches over the upstream platform enum.
    Copy-Item -LiteralPath (Join-Path $ohos 'design.dart') -Destination (Join-Path $Destination 'lib\src\ui\design.dart') -Force
    $manifest = Join-Path $Destination 'pubspec.yaml'
    $original = [IO.File]::ReadAllText($manifest)
    $adapted = $original -replace '(?m)^  material_ui: [^\r\n]+', "  flutter_localizations:`n    sdk: flutter"
    if ($original -eq $adapted) { throw 'Missing material_ui in the application manifest. Check the HarmonyOS adapter.' }
    [IO.File]::WriteAllText($manifest, $adapted, [Text.UTF8Encoding]::new($false))
}

function Build-OhosRust([string] $Directory) {
    $native = $env:OHOS_SDK_HOME
    if (!$native) { throw 'Set OHOS_SDK_HOME to the HarmonyOS SDK native directory containing llvm and sysroot.' }
    $clang = Join-Path $native 'llvm\bin\clang.exe'
    $sysroot = Join-Path $native 'sysroot'
    if (!(Test-Path -LiteralPath $clang) -or !(Test-Path -LiteralPath $sysroot)) { throw 'The HarmonyOS native toolchain is incomplete.' }
    $linker = $env:CARGO_TARGET_AARCH64_UNKNOWN_LINUX_OHOS_LINKER
    $flags = $env:CARGO_ENCODED_RUSTFLAGS
    try {
        $env:CARGO_TARGET_AARCH64_UNKNOWN_LINUX_OHOS_LINKER = $clang
        $env:CARGO_ENCODED_RUSTFLAGS = @('-C','link-arg=--target=aarch64-linux-ohos','-C','link-arg=-fuse-ld=lld','-C',"link-arg=--sysroot=$sysroot") -join [char]31
        $target = 'aarch64-unknown-linux-ohos'
        $output = Join-Path $root 'build\ohos-rust'
        & cargo build --locked --release --manifest-path (Join-Path $root 'rust\Cargo.toml') --target $target --target-dir $output
        if ($LASTEXITCODE -ne 0) { throw 'Rust build for HarmonyOS arm64 failed.' }
        $libs = Join-Path $Directory 'ohos\entry\libs\arm64-v8a'
        $null = [IO.Directory]::CreateDirectory($libs)
        Copy-Item -LiteralPath (Join-Path $output "$target\release\librust_lib_klangtix.so") -Destination $libs
    } finally {
        $env:CARGO_TARGET_AARCH64_UNKNOWN_LINUX_OHOS_LINKER = $linker
        $env:CARGO_ENCODED_RUSTFLAGS = $flags
    }
}

function Remove-OhosStage([string] $Directory) {
    # File watchers can briefly hold newly generated files open on Windows.
    for ($retry = 0; [IO.Directory]::Exists($Directory); $retry++) {
        try {
            [IO.Directory]::Delete($Directory, $true)
            return
        } catch [IO.IOException], [UnauthorizedAccessException] {
            if ($retry -ge 12) { throw }
            Start-Sleep -Milliseconds 400
        }
    }
}

if ($SyncIconsOnly) {
    Sync-OhosIcons $ohos
    return
}

$executable = Get-Command -Name $Flutter -CommandType Application | Select-Object -First 1 -ExpandProperty Source
if (-not $TestAdapter) {
    $machine = & $executable --version --machine
    if ($LASTEXITCODE -ne 0) { throw "Flutter version check failed with exit code $LASTEXITCODE." }
    $sdk = ($machine -join "`n") | ConvertFrom-Json
    Assert-OhosFlutter $sdk.frameworkVersion $sdk.repositoryUrl
}

$mode = $Mode.ToLowerInvariant()
$signature = 'unsigned'
$signFlag = '--no-codesign'
if ($SigningProfile) {
    # Supply a complete private DevEco project build-profile.json5 with absolute signing paths.
    $SigningProfile = (Get-Item -LiteralPath $SigningProfile).FullName
    $signature = 'signed'
    $signFlag = '--codesign'
}

$work = Join-Path $ohos ('.klangtix-' + [IO.Path]::GetRandomFileName())
$null = New-Item -ItemType Directory -Path $work
try {
    Copy-OhosBuildInputs $work
    Push-Location -LiteralPath $work
    try {
        if ($TestAdapter) {
            Copy-Item -LiteralPath (Join-Path $root 'test') -Destination (Join-Path $work 'test') -Recurse
            & $executable test --concurrency=1 --reporter expanded
            if ($LASTEXITCODE -ne 0) { throw "Adapter tests failed with exit code $LASTEXITCODE." }
            return
        }
        $helpText = & $executable build hap --help
        if ($LASTEXITCODE -ne 0 -or ($helpText -join "`n") -notmatch 'codesign') {
            throw 'The selected Flutter SDK lacks CPF-Flutter 3.47.x HAP build support.'
        }
        Sync-OhosIcons (Join-Path $work 'ohos')
        Build-OhosRust $work
        if ($SigningProfile) {
            Copy-Item -LiteralPath $SigningProfile -Destination (Join-Path $work 'ohos\build-profile.json5') -Force
        }
        & $executable build hap "--$mode" $signFlag
        if ($LASTEXITCODE -ne 0) { throw "Flutter HAP build failed with exit code $LASTEXITCODE." }
    } finally {
        Pop-Location
    }

    $fileName = "entry-default-$signature.hap"
    $hap = Join-Path $work "ohos\entry\build\default\outputs\default\$fileName"
    if (-not (Test-Path -LiteralPath $hap -PathType Leaf) -or (Get-Item -LiteralPath $hap).Length -eq 0) {
        throw "The build did not produce $hap"
    }
    $output = Join-Path $ohos "build\hap\$mode\$fileName"
    $null = [IO.Directory]::CreateDirectory((Split-Path -Parent $output))
    Copy-Item -LiteralPath $hap -Destination $output -Force
    Write-Output $output
} finally {
    Remove-OhosStage $work
}
