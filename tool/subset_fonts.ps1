[CmdletBinding()]
param([string]$Python = 'python')

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$fonts = Join-Path $root 'assets\fonts'
$output = Join-Path $fonts 'ui'
$null = [IO.Directory]::CreateDirectory($output)
$text = [IO.Path]::GetTempFileName()
try {
    $sources = @(Get-ChildItem (Join-Path $root 'lib') -File -Recurse -Filter '*.dart') +
        @(Get-ChildItem (Join-Path $root 'assets\nodes') -File -Filter '*.json')
    $characters = [Collections.Generic.SortedSet[char]]::new()
    foreach ($file in $sources) {
        foreach ($c in [IO.File]::ReadAllText($file.FullName).ToCharArray()) {
            if (![char]::IsSurrogate($c)) { [void]$characters.Add($c) }
        }
    }
    [IO.File]::WriteAllText($text, ($characters -join ''), [Text.UTF8Encoding]::new($false))
    foreach ($tag in 'SC', 'TC', 'JP', 'KR') {
        $filename = "NotoSans$tag.ttf"
        $target = Join-Path $output $filename
        & $Python -m fontTools.subset (Join-Path $fonts $filename) "--text-file=$text" `
            '--unicodes=U+0020-007E,U+2000-206F,U+3000-30FF,U+FF00-FFEF' `
            '--layout-features=*' '--name-IDs=*' '--name-languages=*' '--no-recalc-timestamp' `
            "--output-file=$target"
        if ($LASTEXITCODE -ne 0) { throw "Unable to subset $filename. Install fonttools 4.69.1 in the selected Python environment." }
        Get-Item -LiteralPath $target | Select-Object Name,Length
    }
} finally {
    [IO.File]::Delete($text)
}
