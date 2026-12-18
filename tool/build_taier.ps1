[CmdletBinding()]
param([string] $Cache = (Join-Path $PSScriptRoot '..\build\taier-sources'))

$ErrorActionPreference = 'Stop'
$null = [IO.Directory]::CreateDirectory($Cache)
function Read-PinnedFile([string] $Repo, [string] $Revision, [string] $File, [string] $Digest) {
    $path = Join-Path $Cache "$Revision-$File"
    if (!(Test-Path -LiteralPath $path)) {
        $tmp = "$path.$([guid]::NewGuid()).tmp"
        try {
            Invoke-WebRequest "https://raw.githubusercontent.com/$Repo/$Revision/$File" -UseBasicParsing -TimeoutSec 60 -OutFile $tmp
            if ((Get-FileHash -LiteralPath $tmp).Hash -ne $Digest) { throw "Digest mismatch for $Revision" }
            Move-Item -LiteralPath $tmp -Destination $path
        } finally {
            [IO.File]::Delete($tmp)
        }
    }
    if ((Get-FileHash -LiteralPath $path).Hash -ne $Digest) { throw "Digest mismatch for $Revision" }
    [IO.File]::ReadAllText($path)
}
function Read-Snapshot([string] $Revision, [string] $Digest) {
    Read-PinnedFile 'transflo/speedtaier' $Revision 'serverlist_decrypted.json' $Digest | ConvertFrom-Json
}
function Get-LocationKey($Row) {
    @($Row.p,$Row.c,$Row.o,$Row.name,$Row.port) -join '|'
}
function Convert-IPv4Number([string] $Address) {
    $ip = [Net.IPAddress]::Parse($Address)
    if ($ip.AddressFamily -ne 'InterNetwork' -or $ip.ToString() -cne $Address) { throw "Invalid IPv4 address $Address" }
    $bytes = $ip.GetAddressBytes()
    if ([BitConverter]::IsLittleEndian) { [Array]::Reverse($bytes) }
    [long][BitConverter]::ToUInt32($bytes, 0)
}

$first = Read-Snapshot 'a8d887be68b0cfc1512e55a8e19bf0703802ab88' 'ad925d5d34db1734777b1c29eb6037f13390e463ae9eba1ad853eec6049dcb79'
$second = Read-Snapshot '321295933f6ee67f381f37cd612d3e1c085f301d' '6df2557af3887c0825b84ff89b3f97ad89ea8058a115576711dcd21d3ee377cd'
$labels = Read-Snapshot 'bfde30a732420d883b289781bed3fb149706b9a1' '78c07ab80162789bbd7271655acc5625573a264e840ab82348327e78a39ea9dd'
$cidrs = Read-PinnedFile '17mon/china_ip_list' 'ad969874df17c5e15e437c682cd928309db5059c' 'china_ip_list.txt' '1e855b2493221becffe6261c97efce005f2cea65bf506e3c6ca1687d7e7551ad'
$ranges = @{}
foreach ($line in ($cidrs -split '\s+')) {
    if (!$line) { continue }
    $address, $prefix = $line.Split('/')
    $mask = (0xffffffffL -shl (32 - [int]$prefix)) -band 0xffffffffL
    if (!$ranges.ContainsKey($mask)) { $ranges[$mask] = [Collections.Generic.HashSet[long]]::new() }
    [void]$ranges[$mask].Add((Convert-IPv4Number $address))
}
function Test-MainlandRange([string] $Address) {
    $number = Convert-IPv4Number $Address
    foreach ($mask in $ranges.Keys) {
        if ($ranges[$mask].Contains(($number -band $mask))) { return $true }
    }
    return $false
}

# The latest snapshot supplies labels only. Never infer an address from its row position.
$names = @{}
foreach ($entry in $labels) { $names[(Get-LocationKey $entry)] = $true }
$baseline = @{}
foreach ($entry in $first) { $baseline[$entry.ip] = Get-LocationKey $entry }
$lines = [Collections.Generic.SortedDictionary[string,string]]::new([StringComparer]::Ordinal)
$seen = [Collections.Generic.HashSet[string]]::new()
foreach ($entry in $second) {
    $key = Get-LocationKey $entry
    if (!$names.ContainsKey($key) -or $baseline[$entry.ip] -cne $key) { continue }
    if ($entry.port -notin '65499','9443' -or !(Test-MainlandRange $entry.ip)) { throw "Unexpected endpoint at $key" }
    if (!$seen.Add($entry.ip)) { throw "Duplicate address at $key" }
    $carrier = $entry.o
    if (!$carrier -and $entry.name.StartsWith($entry.c)) { $carrier = $entry.name.Substring($entry.c.Length) }
    if (!$carrier -or !$entry.c -or !$entry.p) { throw "Incomplete location at $key" }
    $values = @($entry.p,$entry.c,$carrier,$entry.ip,[int]$entry.port)
    $lines.Add(($values -join '|'), (ConvertTo-Json -InputObject $values -Compress))
}
if (!$lines.Count) { throw 'No matching endpoints' }
$output = Join-Path $PSScriptRoot '..\assets\nodes\taier.json'
$content = "[`n" + ($lines.Values -join ",`n") + "`n]`n"
[IO.File]::WriteAllText($output, $content, [Text.UTF8Encoding]::new($false))
Write-Output "$($lines.Count) distinct TCP endpoints"
