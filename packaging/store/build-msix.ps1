# Packs devicedeck.exe into an MSIX for the Microsoft Store.
# First: npx tauri build --no-bundle. The Store signs the package, so it is left unsigned here.
# Name, Publisher and PublisherName: Partner Center > DeviceDeck > Product identity.
param(
  [string]$Name = 'DhiaEddineMahdaoui.DeviceDeck',
  [string]$Publisher = 'CN=0D3D4CC0-1DC6-4CF4-8258-743E95B03DF8',
  [string]$PublisherName = 'Dhia Eddine Mahdaoui',
  [string]$Exe,
  [string]$Out
)
$ErrorActionPreference = 'Stop'
# Set here, not in param(): Windows PowerShell 5.1 has no $PSScriptRoot there.
if (-not $Exe) { $Exe = "$PSScriptRoot\..\..\src-tauri\target\release\devicedeck.exe" }
if (-not $Out) { $Out = "$PSScriptRoot\out" }
$root = (Resolve-Path "$PSScriptRoot\..\..").Path
$version = (Get-Content "$root\src-tauri\tauri.conf.json" -Raw | ConvertFrom-Json).version + '.0'
$sdk = Get-ChildItem "${env:ProgramFiles(x86)}\Windows Kits\10\bin\10.*\x64\makeappx.exe" | Sort-Object { [version]$_.Directory.Parent.Name } | Select-Object -Last 1
if (-not $sdk) { throw 'Install the Windows SDK (makeappx.exe).' }
$bin = $sdk.DirectoryName

$pkg = Join-Path $Out 'package'
if (Test-Path $pkg) { Remove-Item $pkg -Recurse -Force }
New-Item -ItemType Directory -Force "$pkg\Assets" | Out-Null
Copy-Item $Exe "$pkg\devicedeck.exe"
Copy-Item "$root\LICENSE" "$pkg\LICENSE.txt"

$x = [IO.File]::ReadAllText("$PSScriptRoot\AppxManifest.xml")
$esc = { param($v) [Security.SecurityElement]::Escape($v) }
$x = $x.Replace('{{NAME}}', (& $esc $Name)).Replace('{{PUBLISHER}}', (& $esc $Publisher)).Replace('{{PUBLISHER_NAME}}', (& $esc $PublisherName)).Replace('{{VERSION}}', $version)
[IO.File]::WriteAllText("$pkg\AppxManifest.xml", $x)

Add-Type -AssemblyName System.Drawing
$icon = [Drawing.Image]::FromFile("$root\src-tauri\icons\icon.png")
function Save-Logo([string]$file, [int]$w, [int]$h, [double]$part) {
  $b = New-Object Drawing.Bitmap $w, $h
  $g = [Drawing.Graphics]::FromImage($b)
  $g.InterpolationMode = 'HighQualityBicubic'; $g.PixelOffsetMode = 'HighQuality'; $g.CompositingQuality = 'HighQuality'
  $s = [Math]::Round([Math]::Min($w, $h) * $part)
  $g.DrawImage($icon, [int](($w - $s) / 2), [int](($h - $s) / 2), [int]$s, [int]$s)
  $b.Save("$pkg\Assets\$file.png", [Drawing.Imaging.ImageFormat]::Png)
  $g.Dispose(); $b.Dispose()
}
foreach ($scale in 100, 125, 150, 200, 400) {
  $k = $scale / 100
  Save-Logo "StoreLogo.scale-$scale" ([Math]::Round(50 * $k)) ([Math]::Round(50 * $k)) 1
  Save-Logo "Square44x44Logo.scale-$scale" ([Math]::Round(44 * $k)) ([Math]::Round(44 * $k)) 1
  Save-Logo "Square71x71Logo.scale-$scale" ([Math]::Round(71 * $k)) ([Math]::Round(71 * $k)) 0.7
  Save-Logo "Square150x150Logo.scale-$scale" ([Math]::Round(150 * $k)) ([Math]::Round(150 * $k)) 0.6
  Save-Logo "Wide310x150Logo.scale-$scale" ([Math]::Round(310 * $k)) ([Math]::Round(150 * $k)) 0.6
  Save-Logo "Square310x310Logo.scale-$scale" ([Math]::Round(310 * $k)) ([Math]::Round(310 * $k)) 0.6
}
foreach ($t in 16, 20, 24, 32, 40, 48, 64, 256) {
  foreach ($form in '', '_altform-unplated', '_altform-lightunplated') { Save-Logo "Square44x44Logo.targetsize-$t$form" $t $t 1 }
}
$icon.Dispose()

$cfg = Join-Path $Out 'priconfig.xml'
& "$bin\makepri.exe" createconfig /cf $cfg /dq en-US /pv 10.0.0 /o | Out-Null
if ($LASTEXITCODE) { throw 'makepri createconfig failed' }
# One resources.pri with every size, instead of separate per-scale packages.
$c = [xml](Get-Content $cfg -Raw); $p = $c.SelectSingleNode('//packaging'); if ($p) { [void]$p.ParentNode.RemoveChild($p) }; $c.Save($cfg)
& "$bin\makepri.exe" new /pr $pkg /cf $cfg /mn "$pkg\AppxManifest.xml" /of "$pkg\resources.pri" /o | Out-Null
if ($LASTEXITCODE) { throw 'makepri new failed' }

$msix = Join-Path $Out "DeviceDeck_${version}_x64.msix"
& "$bin\makeappx.exe" pack /d $pkg /p $msix /o | Select-Object -Last 2
if ($LASTEXITCODE) { throw 'makeappx failed' }
Get-Item $msix | Select-Object FullName, Length
