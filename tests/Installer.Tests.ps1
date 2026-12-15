BeforeAll {
    $ErrorActionPreference = 'Stop'
    $root = Split-Path $PSScriptRoot
    $installer = Join-Path $root 'install.ps1'
    $defaultSan = Join-Path $env:LOCALAPPDATA 'Steam Achievement Notifier (V2.0)'
    function New-Fixture($path) {
        $target = Join-Path $path 'customfiles\notify\presets\xboxone'
        [void][IO.Directory]::CreateDirectory($target)
        [IO.File]::WriteAllText("$target\index.html", 'stock')
        [IO.File]::WriteAllText("$target\styles.css", 'stock css')
        $types = @{}
        foreach ($name in 'main','semi','rare','plat','set') {
            $types[$name] = @{ usertheme = @(
                @{ enabled = $true; customisation = @{preset='old'} }
                @{ enabled = $false; customisation = @{preset='untouched'} }
            ); displaytime = 8 }
        }
        $types.plat.usertheme[0].set = @{preset='old'}
        $data = @{ customisation = $types; nohwa=$false; keep=@('one'); empty=@(); extra=@{ date='2025-02-03T00:00:00Z' } }
        [IO.File]::WriteAllText("$path\config.json", ($data | ConvertTo-Json -Depth 20))
    }
}
Describe 'command line' {
    BeforeEach {
        $folder = Join-Path $TestDrive ([guid]::NewGuid())
        $san = "$folder\SAN [test] $([char]0x732b)"
        $out = "$folder\build [test]"
        New-Fixture $san
        $target = "$san\customfiles\notify\presets\xboxone"
    }
    It 'rejects incompatible flags before writing output' {
        { & $installer -BuildOnly -Configure -SanDir $san -OutDir $out } | Should -Throw '*BuildOnly*'
        { & $installer -Sounds -SanDir $san -OutDir $out } | Should -Throw '*Configure*'
        Test-Path -LiteralPath $out | Should -BeFalse
    }
    It 'rejects overlapping build paths and foreign data' {
        { & $installer -BuildOnly -OutDir (Split-Path $target) -SanDir $san } | Should -Throw '*overlap*'
        [void][IO.Directory]::CreateDirectory("$out\xboxone")
        [IO.File]::WriteAllText("$out\xboxone\user.txt",'mine')
        { & $installer -BuildOnly -OutDir $out -SanDir $san } | Should -Throw '*unrecognized*'
        [IO.File]::ReadAllText("$out\xboxone\user.txt") | Should -Be 'mine'
        [IO.File]::ReadAllText("$target\index.html") | Should -Be 'stock'
    }
    It 'refuses malformed configuration before changing the preset' {
        foreach ($bad in '{', '{}', '{"customisation":{"main":3}}') {
            [IO.File]::WriteAllText("$san\config.json",$bad)
            { & $installer -SanDir $san -OutDir $out -Configure } | Should -Throw
            [IO.File]::ReadAllText("$target\index.html") | Should -Be 'stock'
        }
    }
    It 'installs and upgrades safely on the installed Xbox packages' {
        $original = [IO.File]::ReadAllText("$san\config.json")
        & $installer -SanDir $san -OutDir $out -Colors Steam -Configure -Sounds -KeepHardwareAcceleration
        $cfg = [IO.File]::ReadAllText("$san\config.json") | ConvertFrom-Json
        $c = $cfg.customisation
        $c.main.displaytime | Should -Be 11
        $c.semi.usertheme[0].customisation.primarycolor | Should -Be '#1B2838'
        $c.rare.usertheme[1].customisation.preset | Should -Be 'untouched'
        $c.rare.customtextunlockmsg | Should -Be $c.rare.usertheme[0].customisation.customtextunlockmsg
        $c.rare.customtextunlockmsg | Should -Not -Match '%'
        $c.plat.displaytime | Should -Be 13
        $c.plat.usertheme[0].customisation.displaytime | Should -Be 13
        $c.plat.usertheme[0].set.displaytime | Should -Be 13
        $c.set.displaytime | Should -Be 13
        $c.set.usertheme[0].customisation.displaytime | Should -Be 13
        $c.plat.usertheme[0].set.customtexttitle | Should -Be '{title}'
        $c.plat.customtexttitle | Should -Be '{game}'
        $c.set.customtextdesc | Should -Be '{game}'
        $c.set.sselems.GetType().IsArray | Should -BeTrue
        $cfg.keep.GetType().IsArray | Should -BeTrue
        $cfg.empty.Count | Should -Be 0
        $cfg.nohwa | Should -BeFalse
        (Test-Path -LiteralPath $c.rare.soundfile) | Should -BeTrue
        (Test-Path -LiteralPath "$target\img\mythic-idle-highlights.png") | Should -BeTrue
        [IO.File]::ReadAllText(([IO.Directory]::GetFiles($san, 'config.json.bak-*'))[0]) | Should -BeExactly $original
        [IO.File]::WriteAllText("$target\styles.css", 'simulate old release')
        [IO.File]::WriteAllText("$target\img\mine.png", 'keep')
        & $installer -SanDir $san -OutDir $out -Colors '112233,445566,778899' -Configure
        $cfg = [IO.File]::ReadAllText("$san\config.json") | ConvertFrom-Json
        [IO.File]::ReadAllText("$target\img\mine.png") | Should -Be 'keep'
        $cfg.customisation.plat.primarycolor | Should -Be '#112233'
        $cfg.nohwa | Should -BeTrue
        [IO.Directory]::GetFiles($san,'config.json.bak-*').Length | Should -Be 2
        [IO.File]::ReadAllText("$san\xboxone-stock-preset\index.html") | Should -Be 'stock'
        [IO.File]::ReadAllText("$target\styles.css") | Should -Not -Be 'simulate old release'
    }
}

Describe 'deployment safety' {
    BeforeAll {
        . "$root\lib\Deployment.ps1"
        . "$root\lib\Artwork.ps1"
        Add-Type -AssemblyName System.Drawing
    }
    BeforeEach {
        $dir = Join-Path $TestDrive ([guid]::NewGuid())
        [void][IO.Directory]::CreateDirectory("$dir\preset")
        [void][IO.Directory]::CreateDirectory("$dir\pending")
        [IO.File]::WriteAllText("$dir\preset\index.html", 'previous')
        [IO.File]::WriteAllText("$dir\pending\index.html", 'next')
        [IO.File]::WriteAllText("$dir\config.json", 'previous config')
        [IO.File]::WriteAllText("$dir\new.json", 'next config')
        $changes = [Collections.ArrayList]::new()
        $publish = {
            Publish-Path $changes "$dir\pending" "$dir\preset" "$dir\backup"
            Publish-Path $changes "$dir\new.json" "$dir\config.json" "$dir\config.bak"
        }
    }
    It 'restores replaced files and directories after interruption' {
        { Invoke-Deployment $false { & $publish; throw 'injected failure' } $changes } | Should -Throw '*injected failure*'
        [IO.File]::ReadAllText("$dir\config.json") | Should -Be 'previous config'
        [IO.File]::ReadAllText("$dir\preset\index.html") | Should -Be 'previous'
    }
    It 'rolls back a preset when the config cannot be replaced' {
        $handle = [IO.File]::Open("$dir\config.json", 'Open','Read','None')
        try { { Invoke-Deployment $false $publish $changes } | Should -Throw }
        finally { $handle.Dispose() }
        [IO.File]::ReadAllText("$dir\config.json") | Should -Be 'previous config'
        [IO.File]::ReadAllText("$dir\preset\index.html") | Should -Be 'previous'
    }
    It 'refuses missing artwork and unexpected sheet geometry or indices' {
        { Get-SourceFile $dir 'missing.png' } | Should -Throw '*Missing*'
        $tiny = [Drawing.Bitmap]::new(10,10)
        try { $tiny.Save("$dir\tiny.png", [Drawing.Imaging.ImageFormat]::Png) }
        finally { $tiny.Dispose() }
        { Write-Strip "$dir\tiny.png" "$dir\out.png" 5 5 1 1 1 @(0) } | Should -Throw '*dimensions*'
        { Write-Strip "$dir\tiny.png" "$dir\out.png" 5 5 2 2 3 @(3) } | Should -Throw '*Invalid frame*'
        [IO.File]::Move("$dir\tiny.png","$dir\free.png")
    }
    It 'never publishes on graceful shutdown refusal' {
        Mock Get-SanInstance {
            $p = [pscustomobject]@{ HasExited=$false; MainWindowHandle=0 }
            $p | Add-Member -MemberType ScriptMethod -Name WaitForExit -Value { return $false }
            @{ Process=$p; Exe='test.exe' }
        }
        Mock Start-San { throw 'Unexpected start' }
        { Invoke-Deployment $true $publish $changes } | Should -Throw '*still running*'
        Should -Invoke Start-San -Times 0
        [IO.File]::ReadAllText("$dir\preset\index.html") | Should -Be 'previous'
    }
    It 'recovers if the root exits but the last helper times out' {
        $script:firstCheck = $true
        Mock Get-SanInstance {
            if ($script:firstCheck) {
                $script:firstCheck = $false
                @{ Exe='test.exe'; Process=@{ HasExited=$true } }
            }
        }
        Mock Wait-SanExit { throw 'helper timeout' }
        Mock Start-San {}
        { Invoke-Deployment $true $publish $changes } | Should -Throw '*helper timeout*'
        Should -Invoke Start-San -Times 1 -Exactly
        [IO.File]::ReadAllText("$dir\preset\index.html") | Should -Be 'previous'
    }
    It 'restores the previous preset before retrying a failed restart' {
        $script:running = $true
        $script:attempts = 0
        Mock Get-SanInstance { if ($script:running) { @{ Exe='test.exe' } } }
        Mock Wait-SanExit { $script:running = $false }
        Mock Start-San {
            $script:attempts++
            if ($script:attempts -eq 1) { throw 'restart failed' }
            $script:recovered = [IO.File]::ReadAllText("$dir\preset\index.html")
        }
        { Invoke-Deployment $true $publish $changes } | Should -Throw '*restart failed*'
        $script:recovered | Should -Be 'previous'
        Should -Invoke Start-San -Times 2 -Exactly
    }
    It 'rejects concurrent execution from a separate runspace' {
        $mutex = [Threading.Mutex]::new($true, 'Local\san-xbox-toast-install')
        $ps = [powershell]::Create()
        try {
            [void]$ps.AddCommand($installer).AddParameter('BuildOnly').AddParameter('OutDir',"$dir\out")
            try { [void]$ps.Invoke() } catch { $_.Exception.Message | Should -BeLike '*Another*' }
            ($ps.InvocationStateInfo.Reason.Message + ($ps.Streams.Error -join ' ')) | Should -BeLike '*Another*'
            Test-Path -LiteralPath "$dir\out" | Should -BeFalse
        } finally { $ps.Dispose(); $mutex.ReleaseMutex(); $mutex.Dispose() }
    }
    It 'rejects a substituted drive before comparing output paths' {
        Mock Get-DriveTarget { '\??\C:\SAN' }
        { Get-LocalPath $dir } | Should -Throw '*drive*'
    }
    It 'does not replace a build containing user content inside img' {
        [void][IO.Directory]::CreateDirectory("$dir\xboxone\img")
        [IO.File]::WriteAllText("$dir\xboxone\index.html",'<g id="xbLaurelGrad">')
        [IO.File]::WriteAllText("$dir\xboxone\img\mine.txt",'mine')
        { Assert-Output $dir } | Should -Throw '*Unrecognized*'
    }
}
