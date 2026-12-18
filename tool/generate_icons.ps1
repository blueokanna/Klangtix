#requires -Version 5.1
using namespace System.Windows
using namespace System.Windows.Media
using namespace System.Windows.Media.Imaging

# Run with Windows PowerShell. WPF and Android share the same circular path commands.
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName WindowsBase, PresentationCore
$root = Split-Path -Parent $PSScriptRoot
$branding = Join-Path $root 'assets\branding'
$res = Join-Path $root 'android\app\src\main\res'
$ios = Join-Path $root 'ios\Runner\Assets.xcassets\AppIcon.appiconset'
$mac = Join-Path $root 'macos\Runner\Assets.xcassets\AppIcon.appiconset'

# 1024 square, center (512,592), radius 320. Clockwise from +x: 150..292 and 345..390.
$dial = 'M234.872,752 A320,320 0 0 1 631.874,295.301 M821.096,509.178 A320,320 0 0 1 789.128,752'
$weight = 88
# Tangents from the two heel radii (56, 80) to a 10-unit tip centered at (840,306).
$needle = 'M385.515,589.025 L834.556,297.612 A10,10 0 0 1 847.492,312.624 L535.932,664.992 A80,80 0 0 1 476,692 H416 A56,56 0 0 1 385.515,589.025 Z'
$tile = [Geometry]::Parse(@'
M350,0 H674 C799,0 861,0 918,36 C946,54 970,78 988,106 C1024,163 1024,225 1024,350
V674 C1024,799 1024,861 988,918 C970,946 946,970 918,988 C861,1024 799,1024 674,1024
H350 C225,1024 163,1024 106,988 C78,970 54,946 36,918 C0,861 0,799 0,674
V350 C0,225 0,163 36,106 C54,78 78,54 106,36 C163,0 225,0 350,0 Z
'@)

function New-IconPng {
    param([int]$Size, [int]$TileWidth = 0, [switch]$Dark, [switch]$Mark, [switch]$Tinted)

    $ink, $paper = [Brushes]::Black, [Brushes]::White
    if ($Dark) { $ink, $paper = $paper, $ink }
    $format = [PixelFormats]::Bgra32
    $stroke = $weight
    $samples = if ($Size -le 128) { 16 } else { 4 }
    $pixels = $Size * $samples
    $visual = [DrawingVisual]::new()
    $draw = $visual.RenderOpen()
    $draw.PushTransform([ScaleTransform]::new($pixels / 1024, $pixels / 1024))
    if ($TileWidth) {
        # Keep the inset on whole pixels, with a thin inside edge for light desktops.
        $inset = [Math]::Round(($Size * (1024 - $TileWidth)) / 2048)
        $scale = 1 - 2 * $inset / $Size
        $draw.PushTransform([ScaleTransform]::new($scale, $scale, 512, 512))
        $draw.DrawGeometry($paper, $null, $tile)
        $edge = $ink.Clone()
        $edge.Opacity = 0.16
        $draw.PushClip($tile)
        $draw.DrawGeometry($null, [Pen]::new($edge, [Math]::Max(6, 2048 / ($Size * $scale))), $tile)
        $draw.Pop()
        # The 16px Mac icon has only 12px of usable tile after the inset.
        if ($Size * $scale -lt 16) {
            $draw.PushTransform([ScaleTransform]::new(1.075, 1.075, 512, 512))
            $stroke = 96
        }
    } elseif (!$Mark) {
        $draw.DrawRectangle($paper, $null, [Rect]::new(0, 0, 1024, 1024))
        $format = if ($Tinted) { [PixelFormats]::Gray8 } else { [PixelFormats]::Rgb24 }
    }
    $pen = [Pen]::new($ink, $stroke)
    $pen.StartLineCap = $pen.EndLineCap = [PenLineCap]::Round
    $draw.DrawGeometry($null, $pen, [Geometry]::Parse($dial))
    $draw.DrawGeometry($ink, $null, [Geometry]::Parse($needle))
    $draw.Close()

    $render = [RenderTargetBitmap]::new($pixels, $pixels, 96, 96, [PixelFormats]::Pbgra32)
    $render.Render($visual)
    $image = [TransformedBitmap]::new($render, [ScaleTransform]::new(1 / $samples, 1 / $samples))
    $converted = [FormatConvertedBitmap]::new($image, $format, $null, 0)
    if ($Mark -and $Dark) {
        # Unpremultiplying can round white to 254. Keep coverage solely in alpha.
        $rgba = [byte[]]::new($Size * $Size * 4)
        $converted.CopyPixels($rgba, 4 * $Size, 0)
        for ($i = 3; $i -lt $rgba.Length; $i += 4) {
            $rgba[$i-1] = $rgba[$i-2] = $rgba[$i-3] = 255
        }
        $converted = [BitmapSource]::Create($Size, $Size, 96, 96, $format, $null, $rgba, 4 * $Size)
    }
    $png = [PngBitmapEncoder]::new()
    $png.Frames.Add([BitmapFrame]::Create($converted))
    $stream = [IO.MemoryStream]::new()
    try {
        $png.Save($stream)
        return ,$stream.ToArray()
    } finally {
        $stream.Dispose()
    }
}

function Write-LauncherXml([string]$Resource, [string]$Xml) {
    $path = Join-Path $res $Resource
    [void][IO.Directory]::CreateDirectory((Split-Path -Parent $path))
    [IO.File]::WriteAllText($path, $Xml.Trim().Replace("`r`n", "`n") + "`n")
}

[void][IO.Directory]::CreateDirectory($branding)
$svg = @"
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1024 1024">
  <path d="$dial" fill="none" stroke="currentColor" stroke-width="$weight" stroke-linecap="round" />
  <path d="$needle" fill="currentColor" />
</svg>
"@
[IO.File]::WriteAllText("$branding\mark.svg", $svg.Replace("`r`n", "`n") + "`n")
[IO.File]::WriteAllBytes("$branding\icon-light.png", (New-IconPng 1024))
[IO.File]::WriteAllBytes("$branding\icon-dark.png", (New-IconPng 1024 -Dark))
[IO.File]::WriteAllBytes("$branding\mark-black.png", (New-IconPng 1024 -Mark))
[IO.File]::WriteAllBytes("$branding\mark-white.png", (New-IconPng 1024 -Mark -Dark))

# iOS supplies the dark background and maps grayscale luminance to the user's tint.
Copy-Item "$branding\icon-light.png" "$ios\icon-light.png"
Copy-Item "$branding\mark-white.png" "$ios\icon-dark.png"
[IO.File]::WriteAllBytes("$ios\icon-tinted.png", (New-IconPng 1024 -Dark -Tinted))
foreach ($size in 16, 32, 64, 128, 256, 512, 1024) {
    [IO.File]::WriteAllBytes("$mac\app_icon_$size.png", (New-IconPng $size -TileWidth 824))
}
[IO.File]::WriteAllBytes("$root\linux\runner\klangtix.png", (New-IconPng 512 -TileWidth 896))

# Center the 72dp artwork on the 108dp adaptive layer, inside the 66dp safe circle.
Write-LauncherXml 'drawable-v26\ic_launcher_foreground.xml' @"
<vector xmlns:android="http://schemas.android.com/apk/res/android"
    android:width="108dp" android:height="108dp"
    android:viewportWidth="1536" android:viewportHeight="1536">
    <group android:translateX="256" android:translateY="256">
        <path android:pathData="$dial"
            android:strokeColor="@color/ic_launcher_ink"
            android:strokeWidth="$weight" android:strokeLineCap="round" />
        <path android:pathData="$needle"
            android:fillColor="@color/ic_launcher_ink" />
    </group>
</vector>
"@
$densities = @{ mdpi = 48; hdpi = 72; xhdpi = 96; xxhdpi = 144; xxxhdpi = 192 }
foreach ($mode in '', '-night') {
    $dark = $mode -eq '-night'
    $ink, $paper = '#000000', '#FFFFFF'
    if ($dark) { $ink, $paper = $paper, $ink }
    Write-LauncherXml "values$mode\ic_launcher.xml" @"
<resources>
    <color name="ic_launcher_ink">$ink</color>
    <color name="ic_launcher_background">$paper</color>
</resources>
"@
    # Night outranks density and API level, so both modes need adaptive resources.
    foreach ($api in 26, 33) {
        $mono = if ($api -eq 33) { '    <monochrome android:drawable="@drawable/ic_launcher_foreground" />' + "`n" }
        Write-LauncherXml "mipmap$mode-anydpi-v$api\ic_launcher.xml" @"
<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">
    <background android:drawable="@color/ic_launcher_background" />
    <foreground android:drawable="@drawable/ic_launcher_foreground" />
${mono}</adaptive-icon>
"@
    }
    foreach ($density in $densities.Keys) {
        $directory = "$res\mipmap$mode-$density"
        [void][IO.Directory]::CreateDirectory($directory)
        $png = New-IconPng $densities[$density] -TileWidth 896 -Dark:$dark
        [IO.File]::WriteAllBytes("$directory\ic_launcher.png", $png)
    }
}

# ICO directory entries point at independent PNG frames. A zero dimension means 256.
$sizes = 16, 20, 24, 28, 32, 40, 48, 64, 80, 96, 128, 256
$frames = foreach ($size in $sizes) { New-IconPng $size -TileWidth 960 }
$ico = [IO.BinaryWriter]::new([IO.File]::Create("$root\windows\runner\resources\app_icon.ico"))
try {
    $ico.Write([uint16]0)
    $ico.Write([uint16]1)
    $ico.Write([uint16]$sizes.Count)
    $offset = 6 + 16 * $sizes.Count
    for ($i = 0; $i -lt $sizes.Count; $i++) {
        $dimension = $sizes[$i] % 256
        $ico.Write([byte[]]@($dimension, $dimension, 0, 0))
        $ico.Write([uint16]1)
        $ico.Write([uint16]32)
        $ico.Write([uint32]$frames[$i].Length)
        $ico.Write([uint32]$offset)
        $offset += $frames[$i].Length
    }
    foreach ($frame in $frames) { $ico.Write($frame) }
} finally {
    $ico.Dispose()
}
