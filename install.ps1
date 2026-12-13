<#
.SYNOPSIS
  Builds the Xbox (Game Bar) achievement toast preset for Steam Achievement Notifier from the
  Xbox app and Game Bar installed on this PC, and installs it into SAN.

.DESCRIPTION
  The repository contains no Microsoft files. This script reads the animation sprite sheets,
  the Gamerscore glyph and the laurel shapes from your own copies of the Xbox app
  (Microsoft.GamingApp) and Xbox Game Bar (Microsoft.XboxGamingOverlay), builds the preset in
  -OutDir, and copies it over SAN's "xboxone" (XB Modern) preset.

.PARAMETER BuildOnly
  Build the preset and preview page in -OutDir, but don't touch SAN.

.PARAMETER Configure
  Also update SAN's config.json: turn on custom files, set every notification type to the
  XB Modern preset at scale 100, bottom centre, in your Windows accent colours, with the
  achievement name in screenshots, and turn off hardware acceleration (needed on HDR
  displays). A backup of config.json is kept.

.PARAMETER Sounds
  With -Configure: copy the Xbox app's achievement sounds and use them for each type.

.PARAMETER Colors
  The toast colours: Accent (default, your Windows accent colour, as Game Bar does), Steam
  (Steam's navy, steel blue and light blue), or three hex colours for the pill, the icon
  circle and the first ripple, e.g. '#1B2838,#2A475E,#66C0F4'. They reach SAN with
  -Configure; the preview page uses them either way.

.PARAMETER KeepHardwareAcceleration
  With -Configure: leave SAN's hardware acceleration setting alone.

.EXAMPLE
  powershell -ExecutionPolicy Bypass -File .\install.ps1 -Configure -Sounds
#>
[CmdletBinding()]
param(
  [string]$SanDir = (Join-Path $env:LOCALAPPDATA 'Steam Achievement Notifier (V2.0)'),
  [string]$OutDir,
  [switch]$BuildOnly,
  [switch]$Configure,
  [switch]$Sounds,
  [string]$Colors = 'Accent',
  [switch]$KeepHardwareAcceleration,
  [string]$ConfigPath
)
$ErrorActionPreference = 'Stop'
$Here = Split-Path -Parent $MyInvocation.MyCommand.Path
if (-not $OutDir) { $OutDir = Join-Path $Here 'build' }
Add-Type -AssemblyName System.Drawing
$Version = '1.1.0'

function Info($m) { Write-Host "  $m" }
function Step($m) { Write-Host "`n$m" -ForegroundColor Cyan }

Write-Host "san-xbox-toast $Version"

# ---------------------------------------------------------------- sources
Step 'Finding the Xbox app and Game Bar'
$app = Get-AppxPackage -Name Microsoft.GamingApp | Sort-Object Version -Descending | Select-Object -First 1
$bar = Get-AppxPackage -Name Microsoft.XboxGamingOverlay | Sort-Object Version -Descending | Select-Object -First 1
if (-not $app) { throw 'The Xbox app (Microsoft.GamingApp) is not installed. Install it from the Microsoft Store and run this again.' }
if (-not $bar) { throw 'Xbox Game Bar (Microsoft.XboxGamingOverlay) is not installed. Install it from the Microsoft Store and run this again.' }
Info "Xbox app $($app.Version)"
Info "Game Bar $($bar.Version)"
$notif = Join-Path $app.InstallLocation 'SocialPublicAssets\Notifications'
$barAssets = Join-Path $bar.InstallLocation 'Assets'
function Src($dir, $name) {
  $p = Join-Path $dir $name
  if (-not (Test-Path -LiteralPath $p)) { throw "Missing $p. The Xbox app or Game Bar has changed; please open an issue." }
  $p
}

# ---------------------------------------------------------------- sprite strips
$preset = Join-Path $OutDir 'xboxone'
$img = Join-Path $preset 'img'
if (Test-Path -LiteralPath $preset) { Remove-Item -LiteralPath $preset -Recurse -Force }
New-Item -ItemType Directory -Force -Path $img | Out-Null

function Open-Bitmap($path) {
  $bytes = [IO.File]::ReadAllBytes($path)
  $ms = New-Object IO.MemoryStream(, $bytes)
  New-Object Drawing.Bitmap($ms)
}
# A sheet of $n frames of $fw x $fh, left to right then top to bottom.
function Get-Sheet($path, $fw, $fh, $n) {
  $bmp = Open-Bitmap $path
  $cols = [math]::Floor($bmp.Width / $fw); $rows = [math]::Floor($bmp.Height / $fh)
  if ($cols * $rows -lt $n) { throw "$path holds $($cols * $rows) frames of ${fw}x$fh, expected $n. The Xbox app has changed; please open an issue." }
  @{ Bmp = $bmp; W = $fw; H = $fh; Cols = $cols; N = $n }
}
# Writes a horizontal strip of the given frame indexes; $over = sheet drawn on top (same indexes).
function Write-Strip($sheet, [int[]]$order, $name, $over) {
  $w = $sheet.W; $h = $sheet.H
  $out = New-Object Drawing.Bitmap(($w * $order.Count), $h, [Drawing.Imaging.PixelFormat]::Format32bppArgb)
  $g = [Drawing.Graphics]::FromImage($out)
  $g.InterpolationMode = [Drawing.Drawing2D.InterpolationMode]::NearestNeighbor
  $g.PixelOffsetMode = [Drawing.Drawing2D.PixelOffsetMode]::Half
  $layers = @($sheet); if ($over) { $layers += $over }
  for ($l = 0; $l -lt $layers.Count; $l++) {
    $s = $layers[$l]
    if ($l -eq 0) { $g.CompositingMode = [Drawing.Drawing2D.CompositingMode]::SourceCopy } else { $g.CompositingMode = [Drawing.Drawing2D.CompositingMode]::SourceOver }
    for ($k = 0; $k -lt $order.Count; $k++) {
      $i = $order[$k]
      $src = New-Object Drawing.Rectangle((($i % $s.Cols) * $w), ([math]::Floor($i / $s.Cols) * $h), $w, $h)
      $dst = New-Object Drawing.Rectangle(($k * $w), 0, $w, $h)
      $g.DrawImage($s.Bmp, $dst, $src, [Drawing.GraphicsUnit]::Pixel)
    }
  }
  $g.Dispose()
  $out.Save((Join-Path $img $name), [Drawing.Imaging.ImageFormat]::Png); $out.Dispose()
  $order.Count
}
# FlipBook HoldFrame: frame $idx is shown for $count extra frames.
function Get-Hold($n, $idx, $count) {
  $o = @(0..$idx) + @(@($idx) * $count)
  if ($idx + 1 -le $n - 1) { $o += @(($idx + 1)..($n - 1)) }
  , [int[]]$o
}

Step 'Building sprite strips'
$counts = [ordered]@{}
$s = Get-Sheet (Src $notif 'TrophyIntro.png') 68 68 43;   $counts['trophy-intro'] = Write-Strip $s (Get-Hold 43 1 36) 'trophy-intro.png'
$s = Get-Sheet (Src $notif 'TrophyIdle.png') 68 68 1;     $counts['trophy-idle'] = Write-Strip $s @(0) 'trophy-idle.png'
$s = Get-Sheet (Src $notif 'TrophyOutro.png') 68 68 32;   $counts['trophy-exit'] = Write-Strip $s (Get-Hold 32 31 10) 'trophy-exit.png'
$s = Get-Sheet (Src $notif 'DiamondIntroV2.png') 84 84 42; $counts['diamond-intro'] = Write-Strip $s (Get-Hold 42 1 36) 'diamond-intro.png'
$s = Get-Sheet (Src $notif 'DiamondIdleV2.png') 84 84 20;  $counts['diamond-idle'] = Write-Strip $s (0..19) 'diamond-idle.png'
$s = Get-Sheet (Src $notif 'DiamondOutroV2.png') 84 84 32; $counts['diamond-exit'] = Write-Strip $s (Get-Hold 32 31 10) 'diamond-exit.png'
foreach ($p in @(@('Intro', 120), @('Idle', 60), @('Outro', 41))) {
  $n = $p[1]
  $base = Get-Sheet (Src $notif "MythicV2$($p[0]).png") 160 160 $n
  $hi = Get-Sheet (Src $notif "MythicV2$($p[0])Highlights.png") 160 160 $n
  $counts["mythic-$($p[0].ToLower())"] = Write-Strip $base (0..($n - 1)) "mythic-$($p[0].ToLower()).png" $hi
}
$s = Get-Sheet (Src $barAssets 'Aurora.png') 260 120 60   # Boomerang: forward, then back
$counts['aurora'] = Write-Strip $s (@(0..59) + @(58..1)) 'aurora.png'
foreach ($f in 'MythicGlowA', 'MythicGlowB', 'MythicPulse', 'Ripple', 'ShimmerSparkle', 'gleam', 'EnhancedShadowEdge', 'EnhancedShadowCenter') {
  Copy-Item -LiteralPath (Src $barAssets "$f.png") -Destination (Join-Path $img "$f.png")
}
$expected = Get-Content -Raw (Join-Path $Here 'dev\counts.json') | ConvertFrom-Json
foreach ($k in $counts.Keys) {
  if ($expected.$k -ne $counts[$k]) { throw "Frame count for $k is $($counts[$k]), styles.css expects $($expected.$k)." }
}
Info ("{0} strips" -f $counts.Count)

# ---------------------------------------------------------------- Gamerscore glyph
$svg = [IO.File]::ReadAllText((Src (Join-Path $app.InstallLocation 'Assets\Svg') 'GamerScore.svg'))
if ($svg -notmatch 'xmlns=') { $svg = $svg -replace '<svg ', '<svg xmlns="http://www.w3.org/2000/svg" ' }
$svg = ([regex]'<g ').Replace($svg, '<g fill="#ffffff" ', 1)
[IO.File]::WriteAllText((Join-Path $img 'gamerscore.svg'), $svg)

# ---------------------------------------------------------------- laurels
# Game Bar draws its laurels in code (GameBar.LaurelHalf); the leaf and stem paths are strings in GameBar.exe.
Step 'Reading laurel shapes from Game Bar'
$exeBytes = [IO.File]::ReadAllBytes((Src $bar.InstallLocation 'GameBar.exe'))
$leaves = @(); $stems = @()
foreach ($off in 0, 1) {
  $text = [Text.Encoding]::Unicode.GetString($exeBytes, $off, $exeBytes.Length - $off)
  $leaves += [regex]::Matches($text, 'M4\d\.\d+,-\d+\.\d+ C[-\d., C]+?z') | ForEach-Object { $_.Value }
  $stems += [regex]::Matches($text, 'M56\.273,100\.737 C[-\d.,]+') | ForEach-Object { $_.Value }
}
$exeBytes = $null
if ($leaves.Count -lt 10 -or $stems.Count -lt 2) { throw "Found $($leaves.Count) laurel leaves and $($stems.Count) stems in GameBar.exe, expected 10 and 2. Game Bar has changed; please open an issue." }
# Shorter stem = rare (type 1), longer = Mythic (type 2): sort by the stem's end x.
$leaves = @($leaves | Select-Object -Unique); $stems = @($stems | Select-Object -Unique)
$stems = @($stems | Sort-Object { [double]::Parse(($_ -split '[ ,]')[-2], [Globalization.CultureInfo]::InvariantCulture) })
Info "$($leaves.Count) leaves, $($stems.Count) stems"
$c = [Globalization.CultureInfo]::InvariantCulture
$baseAngle = [math]::Atan2(-11.183, 47.626) * 180 / [math]::PI   # where a leaf's base sits before rotation
$angles = @{ 1 = @(86, 72, 58, 44); 2 = @(86, 72, 58, 44, 30, 16) }   # leaf bases along each stem (degrees, clockwise from +x)
function Get-Half($t) {
  $sb = New-Object Text.StringBuilder
  [void]$sb.Append("<path class=`"stem`" pathLength=`"1`" d=`"$($stems[$t - 1])`"/>")
  $a = $angles[$t]
  for ($i = 0; $i -lt $a.Count; $i++) {
    $d = $leaves[($i + $(if ($t -eq 1) { 0 } else { 4 })) % 10]
    $rot = ($a[$i] - $baseAngle).ToString('0.0', $c)
    [void]$sb.Append("<g transform=`"translate(56 56) rotate($rot)`"><path class=`"leaf l$i`" d=`"$d`"/></g>")
  }
  $sb.ToString()
}
function Get-Laurel($t) {
  $h = Get-Half $t
  $g = { param($cls) "<g class=`"$cls`"><g transform=`"translate(112 0) scale(-1 1)`">$h</g><g>$h</g></g>" }
  "<svg class=`"t$t`" viewBox=`"0 0 112 112`" width=`"112`" height=`"112`">$(& $g 'base')$(& $g 'ov')</svg>"
}
$html = [IO.File]::ReadAllText((Join-Path $Here 'preset\index.template.html'))
$html = $html.Replace('<!--LAUREL-->', (Get-Laurel 1) + (Get-Laurel 2))
$utf8 = New-Object Text.UTF8Encoding($false)
[IO.File]::WriteAllText((Join-Path $preset 'index.html'), $html, $utf8)
Copy-Item -LiteralPath (Join-Path $Here 'preset\styles.css') -Destination (Join-Path $preset 'styles.css')

# ---------------------------------------------------------------- accent colours
# AccentPalette: 8 RGBA entries, lightest to darkest (Light3, Light2, Light1, Accent, Dark1, Dark2, Dark3, -).
$accent = @{ primary = '#486172'; secondary = '#5C7B8C'; tertiary = '#6F91A0' }
try {
  $pal = (Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Accent').AccentPalette
  $hex = { param($i) '#{0:X2}{1:X2}{2:X2}' -f $pal[$i * 4], $pal[$i * 4 + 1], $pal[$i * 4 + 2] }
  $accent = @{ primary = (& $hex 4); secondary = (& $hex 3); tertiary = (& $hex 2) }
} catch { Info 'Could not read the Windows accent colour; using the default palette.' }
$named = @{ steam = '#1B2838,#2A475E,#66C0F4' }
if ($Colors -and $Colors -ne 'Accent') {
  $spec = if ($named.ContainsKey($Colors.ToLower())) { $named[$Colors.ToLower()] } else { $Colors }
  $parts = @($spec -split '\s*,\s*')
  if ($parts.Count -ne 3 -or @($parts | Where-Object { $_ -notmatch '^#?[0-9A-Fa-f]{6}$' }).Count) {
    throw "-Colors takes Accent, Steam, or three hex colours for pill, icon and ripple, e.g. '#1B2838,#2A475E,#66C0F4'."
  }
  $parts = @($parts | ForEach-Object { '#' + $_.TrimStart('#').ToUpper() })
  $accent = @{ primary = $parts[0]; secondary = $parts[1]; tertiary = $parts[2] }
}
Info "Colours ($Colors): pill $($accent.primary), icon $($accent.secondary), ripple $($accent.tertiary)"

# ---------------------------------------------------------------- preview page
$preview = @"
<!DOCTYPE html>
<html><head><meta charset="utf-8"><title>Xbox achievement toast preview</title>
<link rel="stylesheet" href="xboxone/styles.css">
<style>
html, body { margin: 0; height: 100%; background: linear-gradient(160deg, #39434d, #15191d 70%); }
body { display: grid; place-content: center; }
.wrapper#outerwrapper { position: relative; width: 860px; height: 440px; }
#bar { position: fixed; top: 12px; left: 12px; font: 14px "Segoe UI", sans-serif; color: #fff; z-index: 9; }
#bar a { color: #9fd; margin-right: 10px; }
</style></head>
<body>
<div id="bar"><a href="?type=main">Achievement</a><a href="?type=rare">Rare</a><a href="?type=plat">Mythic</a>
 &middot; add <code>&amp;t=2.6</code> to freeze at 2.6 s</div>
$(([IO.File]::ReadAllText((Join-Path $preset 'index.html'))).Replace('<meta width="860" height="440" offset="0">', ''))
<script>
const q = new URLSearchParams(location.search), type = q.get('type') || 'main', dt = 8;
const vars = { '--displaytime': dt + 's', '--scale': '1', '--primarycolor': '$($accent.primary)', '--secondarycolor': '$($accent.secondary)', '--tertiarycolor': '$($accent.tertiary)', '--fontcolor': '#ffffff' };
for (const k in vars) document.documentElement.style.setProperty(k, vars[k]);
document.body.setAttribute(type, '');
const text = { main: ['Achievement unlocked', 'First Steps', 'Finish the prologue.'],
  rare: ['Rare achievement unlocked', 'Against All Odds', 'Beat the final boss without taking damage.'],
  plat: ['Mythic Achievement Unlocked', 'Game Title', '50/50 achievements'] }[type] || ['', '', ''];
['unlockmsg', 'title', 'desc'].forEach((id, i) => document.getElementById(id).textContent = text[i]);
['title', 'desc'].forEach(id => document.getElementById(id).setAttribute('gs', type === 'rare' ? '90' : '15'));
if (q.has('t')) { const seek = () => document.getAnimations().forEach(a => { a.pause(); a.currentTime = parseFloat(q.get('t')) * 1000; }); seek(); requestAnimationFrame(seek); setTimeout(seek, 300); }
else setTimeout(() => location.reload(), (dt + 1) * 1000);
</script></body></html>
"@
[IO.File]::WriteAllText((Join-Path $OutDir 'preview.html'), $preview, $utf8)
Info "Built $preset"
Info "Preview: $(Join-Path $OutDir 'preview.html')"
if ($BuildOnly) { return }

# ---------------------------------------------------------------- install into SAN
Step 'Installing into Steam Achievement Notifier'
$presets = Join-Path $SanDir 'customfiles\notify\presets'
if (-not (Test-Path -LiteralPath (Join-Path $presets 'xboxone'))) {
  throw "No $presets\xboxone. Start SAN 2.x, turn on Settings > Advanced > Use Custom App Files once (it creates that folder), then run this again."
}
$san = @(Get-Process | Where-Object { $_.Path -and (Split-Path $_.Path -Leaf) -like 'Steam Achievement Notifier*.exe' })
$sanExe = $null
if ($san.Count) { $sanExe = $san[0].Path; Info 'Stopping SAN'; $san | Stop-Process -Force; Start-Sleep -Seconds 2 }
$stock = Join-Path $SanDir 'xboxone-stock-preset'
if (-not (Test-Path -LiteralPath $stock)) { Copy-Item -LiteralPath (Join-Path $presets 'xboxone') -Destination $stock -Recurse; Info "Saved SAN's own XB Modern preset in $stock" }
$target = Join-Path $presets 'xboxone'
Get-ChildItem -LiteralPath $target -Force | Remove-Item -Recurse -Force
Copy-Item -Path (Join-Path $preset '*') -Destination $target -Recurse
Info "Installed into $target"

if ($Configure) {
  Step 'Updating SAN settings'
  if (-not $ConfigPath) { $ConfigPath = Join-Path $SanDir 'config.json' }
  $backup = "$ConfigPath.bak-$(Get-Date -Format yyyyMMdd-HHmmss)"
  Copy-Item -LiteralPath $ConfigPath -Destination $backup
  Info "Backup: $backup"
  $cfg = [IO.File]::ReadAllText($ConfigPath) | ConvertFrom-Json
  function Set-Key($o, $k, $v, [switch]$Add) {
    if ($null -eq $o) { return }
    if ($o.PSObject.Properties[$k]) { $o.$k = $v } elseif ($Add) { $o | Add-Member -NotePropertyName $k -NotePropertyValue $v }
  }
  Set-Key $cfg 'usecustomfiles' $true -Add
  if (-not $KeepHardwareAcceleration) { Set-Key $cfg 'nohwa' $true -Add }
  $look = [ordered]@{ preset = 'xboxone'; scale = 100; pos = 'bottomcenter'; primarycolor = $accent.primary; secondarycolor = $accent.secondary; tertiarycolor = $accent.tertiary; fontcolor = '#ffffff'; glow = $false; sselems = @('title', 'desc') }
  $sound = @{}
  if ($Sounds) {
    $sdir = Join-Path $SanDir 'xbox-toast-sounds'
    New-Item -ItemType Directory -Force -Path $sdir | Out-Null
    foreach ($f in 'AchievementUnlocked.mp3', 'RareAchievementUnlocked.mp3', 'MythicAchievementUnlocked.mp3') { Copy-Item -LiteralPath (Src $notif $f) -Destination (Join-Path $sdir $f) -Force }
    $sp = { param($f) (Join-Path $sdir $f) -replace '\\', '/' }
    $sound = @{ main = (& $sp 'AchievementUnlocked.mp3'); semi = (& $sp 'AchievementUnlocked.mp3'); rare = (& $sp 'RareAchievementUnlocked.mp3'); plat = (& $sp 'MythicAchievementUnlocked.mp3'); set = (& $sp 'MythicAchievementUnlocked.mp3') }
  }
  foreach ($type in 'main', 'semi', 'rare', 'plat', 'set') {
    $t = $cfg.customisation.$type
    if ($null -eq $t) { continue }
    # the type's own settings and its enabled theme (SAN keeps Set's look in the 100% theme's .set)
    $targets = @($t) + @($t.usertheme | Where-Object { $_.enabled } | ForEach-Object { $_.customisation; $_.set } | Where-Object { $_ })
    foreach ($o in $targets) {
      foreach ($k in $look.Keys) { Set-Key $o $k $look[$k] }
      if ($sound[$type]) { Set-Key $o 'soundmode' 'file'; Set-Key $o 'soundfile' $sound[$type] }
    }
  }
  # Windows PowerShell 5.1 can serialise arrays as {value, Count} unless this type data is removed.
  Remove-TypeData System.Array -ErrorAction SilentlyContinue
  $json = $cfg | ConvertTo-Json -Depth 100
  [IO.File]::WriteAllText($ConfigPath, $json, $utf8)
  Info "Updated $ConfigPath"
}

if ($sanExe) { Info 'Starting SAN'; Start-Process -FilePath $sanExe }
Step 'Done'
if (-not $Configure) {
  Info 'In SAN: turn on Settings > Advanced > Use Custom App Files, pick the XB Modern preset for each type, set Scale to 100.'
  Info 'On an HDR display also turn on Settings > OS > Disable Hardware Acceleration, or the toast renders too bright.'
}
