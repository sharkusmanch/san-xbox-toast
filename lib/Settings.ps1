function Get-Palette($Colors) {
    # AccentPalette: 8 RGBA entries, lightest to darkest (Light3, Light2, Light1, Accent, Dark1, Dark2, Dark3, -).
    $accent = @{ primary = '#486172'; secondary = '#5C7B8C'; tertiary = '#6F91A0' }
    try {
      $pal = (Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Accent').AccentPalette
      if ($pal.Length -lt 20) { throw 'Invalid palette' }
      $hex = { param($i) '#{0:X2}{1:X2}{2:X2}' -f $pal[$i * 4], $pal[$i * 4 + 1], $pal[$i * 4 + 2] }
      $accent = @{ primary = (& $hex 4); secondary = (& $hex 3); tertiary = (& $hex 2) }
    } catch { Info 'Could not read the Windows accent colour; using the default palette.' }
    $named = @{ steam = '#1B2838,#2A475E,#66C0F4' }
    if ($Colors -and $Colors -ne 'Accent') {
      $spec = if ($named.ContainsKey($Colors.ToLowerInvariant())) { $named[$Colors.ToLowerInvariant()] } else { $Colors }
      $parts = @($spec -split '\s*,\s*')
      if ($parts.Count -ne 3 -or @($parts | Where-Object { $_ -notmatch '^#?[0-9A-Fa-f]{6}$' }).Count) {
        throw "-Colors takes Accent, Steam, or three hex colours for pill, icon and ripple, e.g. '#1B2838,#2A475E,#66C0F4'."
      }
      $parts = @($parts | ForEach-Object { '#' + $_.TrimStart('#').ToUpper() })
      $accent = @{ primary = $parts[0]; secondary = $parts[1]; tertiary = $parts[2] }
    }
    $accent
}

function Get-ToastDefaults($app) {
    if (!('SanXbox.Resources' -as [type])) {
        Add-Type -TypeDefinition @"
using System.Runtime.InteropServices;
using System.Text;
namespace SanXbox {
    public static class Resources {
        [DllImport("shlwapi.dll", CharSet = CharSet.Unicode)]
        public static extern int SHLoadIndirectString(string source, StringBuilder result, uint size, System.IntPtr reserved);
    }
}
"@
    }
    function Read-Label($key, $fallback) {
        $id = "@{$($app.PackageFullName)?ms-resource://Microsoft.GamingApp/SocialResources/$key}"
        $text = [Text.StringBuilder]::new(1024)
        if ([SanXbox.Resources]::SHLoadIndirectString($id, $text, 1024, [IntPtr]::Zero) -eq 0 -and $text.Length) {
            return $text.ToString()
        }
        $fallback
    }
    function New-Toast($duration, $message, $title, $desc, $sound) {
        @{ displaytime=$duration; customtextunlockmsg=$message; customtexttitle=$title; customtextdesc=$desc; sound=$sound }
    }
    $normal = Read-Label EnhancedAchievementToastTitle 'Achievement unlocked'
    $rare = Read-Label EnhancedRareAchievementToastTitleNoPercentage 'Rare Achievement unlocked'
    $mythic = Read-Label AchievementGroupCompletionNotificationTitle 'Mythic Achievement unlocked!'
    $detail = Read-Label EnhancedAchievementGroupCompletionToastDetailFallback 'Completed all original achievements'
    # SAN window lifetimes include the chime decay after the last visible ripple.
    @{
        main = New-Toast 11 $normal '{title}' '{desc}' 'AchievementUnlocked.mp3'
        semi = New-Toast 11 $normal '{title}' '{desc}' 'AchievementUnlocked.mp3'
        rare = New-Toast 11 $rare '{title}' '{desc}' 'RareAchievementUnlocked.mp3'
        plat = New-Toast 13 $mythic '{game}' $detail 'MythicAchievementUnlocked.mp3'
        set  = New-Toast 13 'Achievement set complete' '{title}' '{game}' 'MythicAchievementUnlocked.mp3'
    }
}

function Set-Setting($obj, $name, $value) {
    if ($obj.psobject.Properties[$name]) { $obj.$name = $value }
    else { $obj | Add-Member -NotePropertyName $name -NotePropertyValue $value }
}

function Read-Settings($path) {
    $options = @{}
    if ((Get-Command ConvertFrom-Json).Parameters.ContainsKey('DateKind')) { $options.DateKind = 'String' }
    $raw = [IO.File]::ReadAllText($path)
    if (!$raw.TrimStart().StartsWith('{')) { throw "Expected a SAN config object at $path" }
    $cfg = ConvertFrom-Json -InputObject $raw @options -ErrorAction Stop
    if ($cfg.customisation -isnot [pscustomobject]) { throw "Missing SAN customisation at $path" }
    $cfg
}

function Write-Settings($source, $destination, $defaults, $palette, $soundDir, $keepAcceleration) {
    $cfg = Read-Settings $source
    Set-Setting $cfg usecustomfiles $true
    if (!$keepAcceleration) { Set-Setting $cfg nohwa $true }
    $look = @{
        preset='xboxone'; scale=100; pos='bottomcenter'; usecustompos=$false
        primarycolor=$palette.primary; secondarycolor=$palette.secondary; tertiarycolor=$palette.tertiary
        fontcolor='#ffffff'; glow=$false; elems=@('unlockmsg','title','desc')
        elemsmatch=$false; sselems=@('title','desc'); usecustomtext=$true
    }
    function Set-Look($obj, $type) {
        if ($obj -isnot [pscustomobject]) { throw "Invalid SAN settings for $type" }
        foreach ($k in $look.Keys) { Set-Setting $obj $k $look[$k] }
        foreach ($k in 'displaytime','customtextunlockmsg','customtexttitle','customtextdesc') {
            Set-Setting $obj $k $defaults[$type][$k]
        }
        if ($soundDir) {
            Set-Setting $obj soundmode 'file'
            Set-Setting $obj soundfile ((Join-Path $soundDir $defaults[$type].sound).Replace('\','/'))
        }
    }
    foreach ($type in 'main','semi','rare','plat','set') {
        $item = $cfg.customisation.$type
        # Older SAN versions may not have the additional Semi and Set categories.
        if (!$cfg.customisation.psobject.Properties[$type] -and $type -in 'semi','set') { continue }
        Set-Look $item $type
        if ($null -ne $item.usertheme -and $item.usertheme -isnot [array]) { throw "Invalid $type usertheme list" }
        foreach ($theme in $item.usertheme) {
            if ($theme.enabled -isnot [bool]) { throw "Invalid $type usertheme flag" }
            if (!$theme.enabled) { continue }
            Set-Look $theme.customisation $type
            if ($null -ne $theme.set) { Set-Look $theme.set 'set' }
        }
    }
    $json = ConvertTo-Json -InputObject $cfg -Depth 100 -WarningAction Stop
    [IO.File]::WriteAllText($destination, $json, [Text.UTF8Encoding]::new($false))
    $check = Read-Settings $destination
    foreach ($type in 'main','semi','rare','plat','set') {
        $v = $check.customisation.$type
        if ($null -ne $v -and ($v.sselems -isnot [array] -or $v.sselems.Count -ne 2 -or $v.preset -ne 'xboxone')) {
            throw "SAN settings did not round-trip for $type"
        }
    }
}
