# SUBST aliases are invisible to directory reparse-point checks.
function Get-DriveTarget($drive) {
    if (!('SanXbox.Drive' -as [type])) {
        Add-Type -TypeDefinition @"
using System.Runtime.InteropServices;
using System.Text;
namespace SanXbox {
    public static class Drive {
        [DllImport("kernel32.dll", CharSet = CharSet.Unicode)]
        public static extern uint QueryDosDevice(string drive, StringBuilder target, uint length);
    }
}
"@
    }
    $target = [Text.StringBuilder]::new(32768)
    if (![SanXbox.Drive]::QueryDosDevice($drive, $target, 32768)) { throw "Cannot verify drive $drive" }
    $target.ToString()
}

# Resolve against the caller's PowerShell location (not the .NET process directory).
function Get-LocalPath([string]$path) {
    $full = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($path)
    if ($full -notmatch '^[A-Za-z]:\\' -or $full.Substring(2) -match '[:*?]|[. ](?:\\|$)') {
        throw "Expected a local filesystem path without aliases or wildcards: $path"
    }
    $full = [IO.Path]::GetFullPath($full).TrimEnd('\')
    if ($full.Length -lt 4) { throw "Refusing drive root: $path" }
    $drive = $full.Substring(0,2)
    if ((Get-DriveTarget $drive).StartsWith('\??\') -or [IO.DriveInfo]::new($drive).DriveType -eq 'Network') {
        throw "Use a local, unsubstituted drive instead of $drive"
    }
    for ($part = $full; $part; $part = [IO.Path]::GetDirectoryName($part)) {
        if (Test-Path -LiteralPath $part) {
            $item = Get-Item -LiteralPath $part -Force
            if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw "Refusing linked path $part" }
            if ($item.Name -ne [IO.Path]::GetFileName($part) -and $part.Length -gt 3) {
                throw "Use the full directory or file name instead of an alias: $part"
            }
        }
    }
    $full
}

function Assert-Separate($a, $b) {
    if ("$a\".StartsWith("$b\", [StringComparison]::OrdinalIgnoreCase) -or
        "$b\".StartsWith("$a\", [StringComparison]::OrdinalIgnoreCase)) {
        throw "Paths overlap: $a and $b"
    }
}

function Assert-Tree($dir) {
    # Check each level before descending, including Windows PowerShell junctions.
    foreach ($item in Get-ChildItem -LiteralPath $dir -Force) {
        if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw "Linked item: $($item.FullName)" }
        if ($item.PSIsContainer) { Assert-Tree $item.FullName }
    }
}

function Assert-Output($out) {
    $preset = Get-LocalPath "$out\xboxone"
    $preview = Get-LocalPath "$out\preview.html"
    if (Test-Path -LiteralPath $preset) {
        if (![IO.File]::Exists("$preset\index.html") -or
            ![IO.File]::ReadAllText("$preset\index.html").Contains('id="xbLaurelGrad"')) {
            throw "Refusing unrecognized output $preset. Choose a new -OutDir."
        }
        Assert-Tree $preset
        foreach ($child in Get-ChildItem -LiteralPath $preset -Force) {
            if (!$child.PSIsContainer -and $child.Name -in 'index.html','styles.css') { continue }
            if (!$child.PSIsContainer -or $child.Name -ne 'img') { throw "Unrecognized output $($child.Name)" }
            foreach ($asset in Get-ChildItem -LiteralPath $child.FullName -Force) {
                $known = '^(gamerscore\.svg|((trophy|diamond)-(intro|idle|exit)|mythic-(intro|idle|outro)(-highlights)?|aurora|EnhancedShadow(Edge|Center)|gleam|MythicGlow[AB]|MythicPulse|Ripple|ShimmerSparkle)\.png)$'
                if ($asset.PSIsContainer -or $asset.Name -notmatch $known) { throw "Unrecognized output $($asset.FullName)" }
            }
        }
    }
    if ((Test-Path -LiteralPath $preview) -and
        (![IO.File]::Exists($preview) -or ![IO.File]::ReadAllText($preview).Contains('<title>Xbox achievement toast preview</title>'))) {
        throw "Refusing unrecognized preview $preview"
    }
}

function New-Stage($parent, $stages) {
    $path = Join-Path $parent ('.san-toast-' + [guid]::NewGuid().ToString('N'))
    if (Test-Path -LiteralPath $path) { throw "Stage already exists at $path" }
    [void][IO.Directory]::CreateDirectory($path)
    [void]$stages.Add($path)
    $path
}

function Clear-Stages($stages) {
    foreach ($dir in $stages) {
        try {
            if ((Get-LocalPath $dir) -ne $dir -or [IO.Path]::GetFileName($dir) -notmatch '^\.san-toast-[a-f0-9]{32}$') {
                throw "Unexpected staging path $dir"
            }
            Assert-Tree $dir
            [IO.Directory]::Delete($dir, $true)
        } catch { Write-Warning "Could not clean staging directory $dir. $_" }
    }
}

function Copy-Preset($source, $destination) {
    Assert-Tree $source
    Copy-Item -LiteralPath $source -Destination $destination -Recurse -Force
    foreach ($name in 'index.html','styles.css') {
        if (![IO.File]::Exists("$destination\$name")) { throw "Incomplete preset at $destination" }
    }
}

# A user can add files after the first stock backup. Only overwrite managed assets.
function Copy-Extras($source, $destination) {
    foreach ($item in Get-ChildItem -LiteralPath $source -Force) {
        if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw "Linked item: $($item.FullName)" }
        $dest = Join-Path $destination $item.Name
        if ($item.PSIsContainer) {
            [void][IO.Directory]::CreateDirectory($dest)
            Copy-Extras $item.FullName $dest
        } elseif (![IO.File]::Exists($dest)) {
            [IO.File]::Copy($item.FullName, $dest)
        }
    }
}

# Keep each previous version on the destination volume until the entire operation succeeds.
function Publish-Path($changes, $source, $destination, $backup) {
    $isDir = [IO.Directory]::Exists($source)
    $exists = Test-Path -LiteralPath $destination
    $change = @{ src=$source; dest=$destination; backup=$backup; directory=$isDir; saved=$false; installed=$false }
    if ($exists -and $isDir -ne [IO.Directory]::Exists($destination)) { throw "Unexpected target type at $destination" }
    [void]$changes.Add($change)
    if ($isDir) {
        if ($exists) {
            [IO.Directory]::Move($destination, $backup)
            $change.saved = $true
        }
        [IO.Directory]::Move($source, $destination)
    } elseif ($exists) {
        [IO.File]::Replace($source, $destination, $backup)
        $change.saved = $true
    } else {
        [IO.File]::Move($source, $destination)
    }
    $change.installed = $true
}

function Undo-Changes($changes) {
    $failures = @()
    for ($i=$changes.Count-1; $i -ge 0; $i--) {
        $c = $changes[$i]
        try {
            if ($c.directory) {
                if ($c.installed) { [IO.Directory]::Move($c.dest, $c.src) }
                if ($c.saved) { [IO.Directory]::Move($c.backup, $c.dest) }
            } elseif ($c.saved) {
                [IO.File]::Replace($c.backup, $c.dest, $c.src)
            } elseif ($c.installed) { [IO.File]::Move($c.dest, $c.src) }
        } catch { $failures += "$($c.dest) from $($c.backup): $_" }
    }
    if ($failures.Count) { throw "Rollback incomplete. Recover from the retained backups. $($failures -join ' / ')" }
}

function Get-SanInstance {
    $name = 'Steam Achievement Notifier (V2.0).exe'
    $all = @(Get-CimInstance Win32_Process -Filter "Name = '$name'")
    if (!$all.Count) { return }
    $roots = @($all | Where-Object { $_.ParentProcessId -notin $all.ProcessId -and $_.CommandLine -notmatch '--type=' })
    if ($roots.Count -ne 1 -or !$roots[0].ExecutablePath) { throw 'Cannot identify one SAN 2.x instance. Exit SAN and retry.' }
    $exe = $roots[0].ExecutablePath
    $version = (Get-Item -LiteralPath $exe).VersionInfo
    if ($version.ProductName -ne [IO.Path]::GetFileNameWithoutExtension($name) -or $version.FileMajorPart -ne 2 -or
        @($all | Where-Object { $_.ExecutablePath -ne $exe }).Count) {
        throw 'Ambiguous SAN installation. Exit SAN and retry.'
    }
    $process = Get-Process -Id $roots[0].ProcessId
    if ($process.Path -ne $exe) { throw 'SAN instance changed during detection.' }
    $children = @(Get-Process -Id $all.ProcessId -ErrorAction SilentlyContinue | Where-Object {
        $_.Id -ne $process.Id -and $_.Path -eq $exe
    })
    @{ Process=$process; Exe=$exe; Children=$children }
}

function Wait-SanExit($instance, $timeout = 30) {
    $timer = [Diagnostics.Stopwatch]::StartNew()
    $process = $instance.Process
    if (!$process.HasExited -and $process.MainWindowHandle) { [void]$process.CloseMainWindow() }
    if (!$process.HasExited) {
        Write-Host "Choose Exit from SAN's tray menu within $timeout seconds. SAN will restart automatically."
        if (!$process.WaitForExit($timeout*1000)) { throw 'SAN is still running. Installation cancelled.' }
    }
    foreach ($child in $instance.Children) {
        $remaining = [math]::Max(0.0, $timeout*1000 - $timer.ElapsedMilliseconds)
        if (!$child.HasExited -and !$child.WaitForExit([int]$remaining)) { throw 'SAN helpers are still running. Installation cancelled.' }
    }
}

function Start-San($exe) {
    $process = Start-Process -FilePath $exe -PassThru
    if (!$process -or $process.WaitForExit(1500)) { throw "SAN exited immediately after launching $exe" }
}

function Invoke-Deployment($useRunningSan, $commit, $changes) {
    $instance = if ($useRunningSan) { Get-SanInstance }
    $restart = $false
    try {
        if ($instance) {
            try { Wait-SanExit $instance }
            catch { $restart = $instance.Process.HasExited; throw }
            $restart = $true
        }
        if ($useRunningSan -and (Get-SanInstance)) { throw 'SAN is running again. Installation cancelled.' }
        & $commit
        if ($restart) { Start-San $instance.Exe; $restart = $false }
    } catch {
        $reason = $_
        try { Undo-Changes $changes }
        catch { $restart = $false; throw "Install failed: $reason. $_" }
        $changes.Clear()
        throw $reason
    } finally {
        if ($restart) {
            try { if (!(Get-SanInstance)) { Start-San $instance.Exe } }
            catch { Write-Warning "Restart SAN manually using $($instance.Exe). $_" }
        }
    }
}
