<#
.SYNOPSIS
  Builds the Xbox (Game Bar) achievement toast preset for Steam Achievement Notifier from the
  Xbox app and Game Bar installed on this PC, and installs it into SAN.

.DESCRIPTION
  This script reads the animation sprite sheets,
  the Gamerscore glyph and the laurel shapes from your own copies of the Xbox app
  (Microsoft.GamingApp) and Xbox Game Bar (Microsoft.XboxGamingOverlay), builds the preset in
  -OutDir, and copies it over SAN's "xboxone" (XB Modern) preset.

.PARAMETER BuildOnly
  Build the preset and preview page in -OutDir, but don't touch SAN.

.PARAMETER Configure
  Also update SAN's config.json: turn on custom files, set every notification type to the
  XB Modern preset at scale 100, bottom centre, in your Windows accent colours, with the
  Xbox text, estimated 11/13 second durations, still screenshot elements and hardware
  acceleration disabled. A backup of config.json is kept.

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
$Here = $PSScriptRoot
$Version = '1.2.0'
function Info($m) { Write-Host "  $m" }
Write-Host "san-xbox-toast $Version"
. "$Here\lib\Deployment.ps1"
. "$Here\lib\Artwork.ps1"
. "$Here\lib\Settings.ps1"

if ($BuildOnly -and ($Configure -or $Sounds -or $KeepHardwareAcceleration -or $ConfigPath)) {
    throw '-BuildOnly cannot be combined with SAN configuration options.'
}
if (!$Configure -and ($Sounds -or $KeepHardwareAcceleration -or $ConfigPath)) {
    throw '-Sounds, -KeepHardwareAcceleration and -ConfigPath require -Configure.'
}
$defaultSan = Get-LocalPath (Join-Path $env:LOCALAPPDATA 'Steam Achievement Notifier (V2.0)')
$SanDir = Get-LocalPath $SanDir
if (!$OutDir) { $OutDir = Join-Path $Here 'build' }
$OutDir = Get-LocalPath $OutDir
Assert-Separate $OutDir $SanDir
Assert-Separate $OutDir $defaultSan
if ($SanDir -ne $defaultSan) { Assert-Separate $SanDir $defaultSan }
$palette = Get-Palette $Colors
Info "Colours ($Colors): pill $($palette.primary), icon $($palette.secondary), ripple $($palette.tertiary)"
$lock = [Threading.Mutex]::new($false, 'Local\san-xbox-toast-install')
$locked = $false
$stages = [Collections.ArrayList]::new()
$changes = [Collections.ArrayList]::new()

try {
    try { $locked = $lock.WaitOne(0) } catch [Threading.AbandonedMutexException] { $locked = $true }
    if (!$locked) { throw 'Another san-xbox-toast installer is running.' }
    Assert-Output $OutDir
    Add-Type -AssemblyName System.Drawing
    $app = Get-AppxPackage -Name Microsoft.GamingApp | Sort-Object Version -Descending | Select-Object -First 1
    $bar = Get-AppxPackage -Name Microsoft.XboxGamingOverlay | Sort-Object Version -Descending | Select-Object -First 1
    if (!$app) { throw 'Install the Xbox app (Microsoft.GamingApp) from the Microsoft Store.' }
    if (!$bar) { throw 'Install Xbox Game Bar (Microsoft.XboxGamingOverlay) from the Microsoft Store.' }
    Info "Xbox app $($app.Version), Game Bar $($bar.Version)"
    $defaults = Get-ToastDefaults $app
    $custom = "$SanDir\customfiles"
    $soundDir = $null
    if (!$BuildOnly) {
        $target = Get-LocalPath "$custom\notify\presets\xboxone"
        $stock = Get-LocalPath "$SanDir\xboxone-stock-preset"
        if (![IO.File]::Exists("$target\index.html") -or ![IO.File]::Exists("$target\styles.css")) {
            throw "Missing XB Modern preset in $target. Enable Use Custom App Files in SAN 2.x first."
        }
        Assert-Tree $target
        if (Test-Path -LiteralPath $stock) {
            if (![IO.File]::Exists("$stock\index.html") -or ![IO.File]::Exists("$stock\styles.css")) {
                throw "Incomplete stock backup at $stock"
            }
        }
        if ([IO.File]::Exists("$custom\package.json")) {
            $sanVersion = ([IO.File]::ReadAllText("$custom\package.json") | ConvertFrom-Json).version
            if ($sanVersion -notmatch '^2\.') { throw "Unsupported SAN version $sanVersion" }
            Info "SAN $sanVersion"
        }
        if ($Sounds) { $soundDir = Get-LocalPath "$SanDir\xbox-toast-sounds" }
        if ($Configure) {
            if (!$ConfigPath) { $ConfigPath = Join-Path $SanDir 'config.json' }
            $ConfigPath = Get-LocalPath $ConfigPath
            foreach ($dir in $OutDir,$target,$stock,"$SanDir\xbox-toast-sounds") { Assert-Separate $dir $ConfigPath }
            if ($SanDir -ne $defaultSan) { Assert-Separate $ConfigPath $defaultSan }
            $configStage = New-Stage ([IO.Path]::GetDirectoryName($ConfigPath)) $stages
            $pending = "$configStage\config.json"
            Write-Settings $ConfigPath $pending $defaults $palette $soundDir $KeepHardwareAcceleration
        }
    }

    $build = New-Stage $OutDir $stages
    Info 'Building preset and preview'
    New-Preset $Here "$build\xboxone" $app $bar
    $styles = foreach ($name in 'dist\app\global.css','notify\base.css','notify\baseanim.css') {
        $path = "$custom\$name"
        if ([IO.File]::Exists($path)) { '<link rel="stylesheet" href="' + ([uri]$path).AbsoluteUri + '">' }
    }
    $palettes = @{ build=$palette; steam=Get-Palette Steam; accent=Get-Palette Accent }
    $html = [IO.File]::ReadAllText("$build\xboxone\index.html") -replace '^<meta [^>]+>',''
    $preview = [IO.File]::ReadAllText("$Here\dev\preview.html").Replace('<!--PRESET-->', $html)
    $preview = $preview.Replace('<!--SAN-STYLES-->', ($styles -join [Environment]::NewLine))
    $preview = $preview.Replace('/*DEFAULTS*/', (($defaults | ConvertTo-Json -Depth 5 -Compress).Replace('<','\u003c')))
    $preview = $preview.Replace('/*PALETTES*/', ($palettes | ConvertTo-Json -Depth 5 -Compress))
    $audioBase = ([uri]"$($app.InstallLocation)\SocialPublicAssets\Notifications\").AbsoluteUri
    $preview = $preview.Replace('/*AUDIOBASE*/', ($audioBase | ConvertTo-Json -Compress))
    [IO.File]::WriteAllText("$build\preview.html", $preview)

    if (!$BuildOnly) {
        $live = New-Stage $SanDir $stages
        Copy-Preset "$build\xboxone" "$live\xboxone"
        if ($Sounds) {
            $tracks = @($defaults.Values.sound | Sort-Object -Unique)
            [void][IO.Directory]::CreateDirectory("$live\sounds")
            foreach ($track in $tracks) {
                $source = Get-SourceFile "$($app.InstallLocation)\SocialPublicAssets\Notifications" $track
                [void](Get-LocalPath "$soundDir\$track")
                [IO.File]::Copy($source, "$live\sounds\$track")
            }
        }
    }
    $commit = {
        if (!$BuildOnly) {
            # SAN saves its settings during exit. Re-read before taking the final snapshot.
            if ($Configure) {
                Write-Settings $ConfigPath $pending $defaults $palette $soundDir $KeepHardwareAcceleration
                $backup = "$ConfigPath.bak-$(Get-Date -Format yyyyMMdd-HHmmss)-$([guid]::NewGuid().ToString('N'))"
            }
            Copy-Extras $target "$live\xboxone"
            if (!(Test-Path -LiteralPath $stock)) {
                Copy-Preset $target "$live\stock"
                Publish-Path $changes "$live\stock" $stock "$live\old-stock"
            }
            Publish-Path $changes "$live\xboxone" $target "$live\old-preset"
            if ($Sounds) {
                if ([IO.Directory]::Exists($soundDir)) {
                    foreach ($track in $tracks) {
                        Publish-Path $changes "$live\sounds\$track" "$soundDir\$track" "$live\old-$track"
                    }
                } else { Publish-Path $changes "$live\sounds" $soundDir "$live\old-sounds" }
            }
            if ($Configure) {
                Publish-Path $changes $pending $ConfigPath $backup
                Info "Config backup: $backup"
            }
        }
        Assert-Output $OutDir
        Publish-Path $changes "$build\xboxone" "$OutDir\xboxone" "$build\old-preset"
        Publish-Path $changes "$build\preview.html" "$OutDir\preview.html" "$build\old-preview.html"
    }
    Invoke-Deployment (!$BuildOnly -and $SanDir -eq $defaultSan) $commit $changes
    $changes.Clear()
    Info "Preview: $OutDir\preview.html"
    if (!$BuildOnly) { Info "Installed into $target" }
    if (!$BuildOnly -and !$Configure) { Info 'Select XB Modern at scale 100 for each type in SAN.' }
} finally {
    try {
        if (!$changes.Count) { Clear-Stages $stages }
        else { Write-Warning "Recovery files retained in $($stages -join ', ')" }
    } finally {
        if ($locked) { $lock.ReleaseMutex() }
        $lock.Dispose()
    }
}
