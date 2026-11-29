# Generates the MSIX image assets from src/Resources/Rest.ico.
# Run once; the output PNGs are committed so CI does not depend on this step.
#   powershell -ExecutionPolicy Bypass -File New-MsixAssets.ps1

param(
    [string]$IconPath = (Join-Path $PSScriptRoot '../../src/Resources/Rest.ico'),
    [string]$OutDir   = (Join-Path $PSScriptRoot 'Assets')
)

$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing

$IconPath = (Resolve-Path $IconPath).Path
if (-not (Test-Path $OutDir)) { New-Item -ItemType Directory -Path $OutDir | Out-Null }

# Source frame: the 256x256 entry of the .ico. It is stored PNG-compressed, and
# System.Drawing.Icon.ToBitmap() throws on those frames ("requested range extends
# past the end of the array"), so pull the PNG payload out of the ICONDIR by hand.
$bytes = [System.IO.File]::ReadAllBytes($IconPath)
$count = [BitConverter]::ToUInt16($bytes, 4)
$srcBmp = $null
for ($i = 0; $i -lt $count; $i++) {
    $entry = 6 + 16 * $i
    $w     = $bytes[$entry]
    $size  = [BitConverter]::ToUInt32($bytes, $entry + 8)
    $off   = [BitConverter]::ToUInt32($bytes, $entry + 12)
    # width 0 encodes 256 in the ICONDIR
    if ($w -ne 0) { continue }

    $isPng = $bytes[$off] -eq 0x89 -and $bytes[$off + 1] -eq 0x50
    if (-not $isPng) { continue }

    $ms = New-Object System.IO.MemoryStream($bytes, [int]$off, [int]$size)
    $srcBmp = New-Object System.Drawing.Bitmap($ms)
    break
}
if ($null -eq $srcBmp) { throw "no 256x256 PNG frame found in $IconPath" }
Write-Host "source frame: $($srcBmp.Width)x$($srcBmp.Height)"

$targets = @(
    @{ Name = 'StoreLogo.png';          W = 50;  H = 50  },
    @{ Name = 'Square44x44Logo.png';    W = 44;  H = 44  },
    @{ Name = 'Square71x71Logo.png';    W = 71;  H = 71  },
    @{ Name = 'Square150x150Logo.png';  W = 150; H = 150 },
    @{ Name = 'Square310x310Logo.png';  W = 310; H = 310 },
    @{ Name = 'Wide310x150Logo.png';    W = 310; H = 150 }
)

foreach ($t in $targets) {
    $bmp = New-Object System.Drawing.Bitmap($t.W, $t.H, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    try {
        $g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
        $g.PixelOffsetMode   = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
        $g.SmoothingMode     = [System.Drawing.Drawing2D.SmoothingMode]::HighQuality
        $g.Clear([System.Drawing.Color]::Transparent)

        # Wide tile: centre the square artwork, leave the sides transparent.
        if ($t.W -gt $t.H) {
            $side = $t.H
            $g.DrawImage($srcBmp, [int](($t.W - $side) / 2), 0, $side, $side)
        } else {
            $g.DrawImage($srcBmp, 0, 0, $t.W, $t.H)
        }
    } finally {
        $g.Dispose()
    }

    $path = Join-Path $OutDir $t.Name
    $bmp.Save($path, [System.Drawing.Imaging.ImageFormat]::Png)
    $bmp.Dispose()
    Write-Host ("  {0,-24} {1}x{2}" -f $t.Name, $t.W, $t.H)
}

$srcBmp.Dispose()
Write-Host "assets written to $OutDir"
