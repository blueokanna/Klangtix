# Invoked by package_windows.ps1 -Verify with a fresh, private build directory.
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$Work,
    [Parameter(Mandatory)][ValidatePattern('^[a-f0-9]{32}$')][string]$TestId
)
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$expected = [IO.Path]::GetFullPath("$PSScriptRoot\..\..\build\distribution\.nsis-$TestId")
if ($Work -ne $expected -or $env:TEMP -ne "$Work\temp") { throw 'Unexpected test directory.' }
$testHome = "$Work\Profile with spaces"
$install = "$testHome\Programs\Klangtix"
$other = "$testHome\Unrelated"
$key = "HKCU:\Software\Klangtix.PackageTest-$TestId"
$setup = "$Work\Test-Setup.exe"
$uninstall = "$install\Uninstall.exe"
$app = "$install\klangtix.exe"
$menu = "$testHome\Menu\Klangtix.lnk"
$desktop = "$testHome\Desktop\Klangtix.lnk"

function Get-PortableApps {
    Get-Process -Name klangtix -ErrorAction SilentlyContinue | Where-Object {
        $_.Path -and $_.Path.StartsWith("$Work\temp\", [StringComparison]::OrdinalIgnoreCase)
    }
}

function Test-Portable {
    $hosts = @()
    try {
        foreach ($arguments in '', '/S') {
            $start = [Diagnostics.ProcessStartInfo]::new("$Work\Klangtix-Portable.exe", $arguments)
            $start.UseShellExecute = $false
            $hosts += [Diagnostics.Process]::Start($start)
        }
        $deadline = [DateTime]::UtcNow.AddSeconds(45)
        do {
            Start-Sleep -Milliseconds 250
            $windows = @(Get-PortableApps | Where-Object { $_.MainWindowHandle -ne 0 -and $_.Responding })
            if ($hosts[0].HasExited -or $hosts[1].HasExited) { throw 'Portable wrapper exited early.' }
            if ([DateTime]::UtcNow -gt $deadline) { throw 'Timed out waiting for both portable windows.' }
        } until ($windows.Count -eq 2)
        $directories = @($windows | ForEach-Object { Split-Path -Parent $_.Path })
        if ($directories[0] -eq $directories[1]) { throw 'Portable launches shared an app directory.' }
        foreach ($dir in $directories) {
            if (!(Get-Acl -LiteralPath $dir).AreAccessRulesProtected) { throw 'Portable ACL is inherited.' }
            if (![IO.File]::Exists("$dir\data\app.so")) { throw 'Portable payload missing.' }
        }
        foreach ($window in $windows) {
            if (!$window.CloseMainWindow() -or !$window.WaitForExit(15000)) { throw 'App did not close.' }
        }
        foreach ($launcher in $hosts) {
            if (!$launcher.WaitForExit(15000) -or $launcher.ExitCode -ne 0) { throw 'Portable launch failed.' }
        }
        if (Get-ChildItem -LiteralPath $env:TEMP -Force) { throw 'Portable extraction survived exit.' }
        Write-Host 'PASS  Two concurrent portable windows, private extraction, normal exit and automatic cleanup'
    } finally {
        foreach ($window in Get-PortableApps) {
            if (!$window.HasExited) { Stop-Process -Id $window.Id; [void]$window.WaitForExit(5000) }
        }
        foreach ($launcher in $hosts) {
            if (!$launcher.WaitForExit(5000)) { Stop-Process -Id $launcher.Id }
        }
    }
}

function Invoke-Installer([string]$File, [string]$Arguments = '/S', [switch]$ExpectFailure) {
    $process = Start-Process -FilePath $File -ArgumentList $Arguments -Wait -PassThru
    if (($process.ExitCode -ne 0) -ne $ExpectFailure.IsPresent) {
        throw "Unexpected exit $($process.ExitCode) for $File $Arguments"
    }
}

function Test-Setup {
    foreach ($folder in "$testHome\Menu", "$testHome\Desktop", $install) {
        [void][IO.Directory]::CreateDirectory($folder)
    }
    [IO.File]::WriteAllText("$install\example.txt", 'keep')
    Invoke-Installer $setup -ExpectFailure
    if (![IO.File]::Exists("$install\example.txt") -or (Test-Path $key)) { throw 'Setup claimed an unrelated folder.' }
    [IO.Directory]::Move($install, $other)
    Invoke-Installer $setup "/S /D=$other"
    if ([IO.File]::Exists("$other\klangtix.exe")) { throw 'Install path override was accepted.' }
    $registration = Get-ItemProperty -LiteralPath $key
    if ($registration.InstallLocation -ne $install -or $registration.QuietUninstallString -ne "`"$uninstall`" /S") {
        throw 'Incorrect uninstall registration.'
    }
    $shell = New-Object -ComObject WScript.Shell
    foreach ($file in $menu, $desktop) {
        $link = $shell.CreateShortcut($file)
        if ($link.TargetPath -ne $app -or $link.WorkingDirectory -ne $install) { throw "Invalid shortcut $file" }
    }
    $lock = [IO.File]::OpenRead($app)
    try { Invoke-Installer $setup -ExpectFailure } finally { $lock.Dispose() }
    if (![IO.File]::Exists("$install\flutter_windows.dll")) { throw 'Locked repair removed dependencies.' }
    Invoke-Installer $setup
    $payload = @(Get-ChildItem -LiteralPath "$Work\app" -Recurse -File -Force)
    foreach ($source in $payload) {
        $path = $install + $source.FullName.Substring("$Work\app".Length)
        if ((Get-FileHash -LiteralPath $source.FullName).Hash -ne (Get-FileHash -LiteralPath $path).Hash) {
            throw "Payload mismatch at $path"
        }
    }
    Write-Host "PASS  Isolated /S setup and repair, $($payload.Count) file hashes, shortcuts, registration and path protection"

    Invoke-Installer $uninstall "/S _?=$other" -ExpectFailure
    [IO.Directory]::Move("$install\data", "$install\saved-data")
    [IO.File]::WriteAllText("$other\app.so", 'keep')
    [void](New-Item -ItemType Junction -Path "$install\data" -Target $other)
    try {
        Invoke-Installer $uninstall "/S _?=$install" -ExpectFailure
        if (![IO.File]::Exists("$other\app.so") -or ![IO.File]::Exists($app)) { throw 'Unsafe junction handling.' }
    } finally {
        [IO.Directory]::Delete("$install\data")
        [IO.Directory]::Move("$install\saved-data", "$install\data")
    }
    [IO.File]::WriteAllText("$install\data\user.txt", 'keep')
    $link = $shell.CreateShortcut($desktop)
    $link.TargetPath = "$other\example.txt"
    $link.Save()
    Invoke-Installer $uninstall
    if ((Test-Path $key) -or (Test-Path -LiteralPath $menu) -or !(Test-Path -LiteralPath $desktop)) {
        throw 'Uninstall did not honor registry or shortcut ownership.'
    }
    $remaining = @(Get-ChildItem -LiteralPath $install -Recurse -File -Force)
    if ($remaining.Count -ne 1 -or $remaining[0].FullName -ne "$install\data\user.txt") {
        throw 'Uninstall left packaged files or removed user content.'
    }
    Write-Host 'PASS  Silent uninstall, junction refusal, preservation of user files and retargeted shortcut'

    [IO.Directory]::Move($install, "$testHome\Preserved")
    [IO.File]::Delete($desktop)
    Invoke-Installer $setup
    Invoke-Installer $uninstall
    foreach ($path in $key, $menu, $desktop, $install) {
        if (Test-Path -LiteralPath $path) { throw "Clean uninstall left $path" }
    }
    Write-Host 'PASS  Clean uninstall removed both shortcuts, registration and the entire empty app folder'
}

if (Test-Path -LiteralPath $key) { throw 'Test key already exists.' }
try {
    Test-Portable
    Test-Setup
} finally {
    if (Test-Path -LiteralPath $key) { Remove-Item -LiteralPath $key -Force }
}
