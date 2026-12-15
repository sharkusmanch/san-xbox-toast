# Xbox app and Game Bar source geometry. Padding cells at sheet ends are intentional.
function Get-SourceFile($dir, $name) {
    $path = Join-Path $dir $name
    if (![IO.File]::Exists($path) -or !(Get-Item -LiteralPath $path).Length) {
        throw "Missing or empty $path. Check the Xbox app and Game Bar versions."
    }
    $path
}

function Assert-Size($bitmap, $path, $width, $height) {
    if ($bitmap.Width -ne $width -or $bitmap.Height -ne $height) {
        throw "Unexpected image dimensions for $path. Expected $width x $height, found $($bitmap.Width) x $($bitmap.Height)."
    }
}

function Write-Strip($source, $destination, $width, $height, $cols, $rows, $frames, [int[]]$order) {
    $sheet = $strip = $g = $check = $null
    try {
        $sheet = [Drawing.Bitmap]::new($source)
        Assert-Size $sheet $source ($width*$cols) ($height*$rows)
        if ($frames -gt $cols*$rows -or !$order.Count) { throw "Invalid frame count for $source" }
        $strip = [Drawing.Bitmap]::new(($width*$order.Count), $height, [Drawing.Imaging.PixelFormat]::Format32bppArgb)
        $g = [Drawing.Graphics]::FromImage($strip)
        $g.InterpolationMode = [Drawing.Drawing2D.InterpolationMode]::NearestNeighbor
        $g.PixelOffsetMode = [Drawing.Drawing2D.PixelOffsetMode]::Half
        $g.CompositingMode = [Drawing.Drawing2D.CompositingMode]::SourceCopy
        for ($k=0; $k -lt $order.Count; $k++) {
            $i = $order[$k]
            if ($i -lt 0 -or $i -ge $frames) { throw "Invalid frame $i in $source" }
            $src = [Drawing.Rectangle]::new(($i % $cols)*$width, [math]::Floor($i/$cols)*$height, $width, $height)
            $dst = [Drawing.Rectangle]::new($k*$width, 0, $width, $height)
            $g.DrawImage($sheet, $dst, $src, [Drawing.GraphicsUnit]::Pixel)
        }
        $g.Dispose()
        $g = $null
        $strip.Save($destination, [Drawing.Imaging.ImageFormat]::Png)
        $check = [Drawing.Bitmap]::new($destination)
        Assert-Size $check $destination ($width*$order.Count) $height
    } finally {
        foreach ($item in $g, $sheet, $strip, $check) { if ($item) { $item.Dispose() } }
    }
}

function Write-Artwork($notif, $assets, $img, $expected) {
    [void][IO.Directory]::CreateDirectory($img)
    # name, sheet, frame size, columns, rows, source frame count
    $sheets = @(
        ,@('trophy-intro','TrophyIntro',68,6,8,43)
        ,@('trophy-idle','TrophyIdle',68,1,1,1)
        ,@('trophy-exit','TrophyOutro',68,5,7,32)
        ,@('diamond-intro','DiamondIntroV2',84,6,8,42)
        ,@('diamond-idle','DiamondIdleV2',84,4,5,20)
        ,@('diamond-exit','DiamondOutroV2',84,5,7,32)
        ,@('mythic-intro','MythicV2Intro',160,10,12,120)
        ,@('mythic-idle','MythicV2Idle',160,7,9,60)
        ,@('mythic-outro','MythicV2Outro',160,6,7,41)
        ,@('aurora','Aurora',260,7,9,60)
    )
    foreach ($entry in $sheets) {
        $name,$file,$w,$cols,$rows,$n = $entry
        $h = $w
        $dir = $notif
        $order = @(0..($n-1))
        if ($name -eq 'aurora') {
            $dir = $assets
            $h = 120
            $order += @(58..1)
        } elseif ($name -match '^(trophy|diamond)-intro$') {
            $order = @(0,1) + (@(1)*36) + @(2..($n-1))
        } elseif ($name -like '*-exit') { $order += @(31)*10 }
        if ($expected.$name -ne $order.Count) { throw "Frame count mismatch for $name in dev/counts.json" }
        Write-Strip (Get-SourceFile $dir "$file.png") "$img\$name.png" $w $h $cols $rows $n $order
        if ($name -like 'mythic-*') {
            Write-Strip (Get-SourceFile $dir "$($file)Highlights.png") "$img\$name-highlights.png" $w $h $cols $rows $n $order
        }
    }
    $sizes = @{
        MythicGlowA=@(270,270); MythicGlowB=@(270,270); MythicPulse=@(130,130); Ripple=@(310,310)
        ShimmerSparkle=@(64,100); gleam=@(600,100); EnhancedShadowEdge=@(56,110); EnhancedShadowCenter=@(1,110)
    }
    foreach ($key in $sizes.Keys) {
        $path = Get-SourceFile $assets "$key.png"
        $bitmap = [Drawing.Bitmap]::new($path)
        try { Assert-Size $bitmap $path $sizes[$key][0] $sizes[$key][1] }
        finally { $bitmap.Dispose() }
        [IO.File]::Copy($path, "$img\$key.png")
    }
}

function New-Preset($Here, $preset, $app, $bar) {
  $img = Join-Path $preset 'img'
  $expected = [IO.File]::ReadAllText((Join-Path $Here 'dev\counts.json')) | ConvertFrom-Json
  Write-Artwork "$($app.InstallLocation)\SocialPublicAssets\Notifications" "$($bar.InstallLocation)\Assets" $img $expected
  # ---------------------------------------------------------------- Gamerscore glyph
  $svg = [IO.File]::ReadAllText((Get-SourceFile (Join-Path $app.InstallLocation 'Assets\Svg') 'GamerScore.svg'))
  if ($svg -notmatch 'xmlns=') { $svg = $svg -replace '<svg ', '<svg xmlns="http://www.w3.org/2000/svg" ' }
  $svg = ([regex]'<g ').Replace($svg, '<g fill="#ffffff" ', 1)
  if (!([xml]$svg).svg.g.path) { throw 'Invalid Gamerscore glyph.' }
  [IO.File]::WriteAllText((Join-Path $img 'gamerscore.svg'), $svg)

  # ---------------------------------------------------------------- laurels
  # Game Bar draws its laurels in code (GameBar.LaurelHalf); the leaf and stem paths are strings in GameBar.exe.

  $exeBytes = [IO.File]::ReadAllBytes((Get-SourceFile $bar.InstallLocation 'GameBar.exe'))
  $leaves = @(); $stems = @()
  foreach ($off in 0, 1) {
    $text = [Text.Encoding]::Unicode.GetString($exeBytes, $off, $exeBytes.Length - $off)
    $leaves += [regex]::Matches($text, 'M4\d\.\d+,-\d+\.\d+ C[-\d., C]+?z') | ForEach-Object { $_.Value }
    $stems += [regex]::Matches($text, 'M56\.273,100\.737 C[-\d.,]+') | ForEach-Object { $_.Value }
  }
  $exeBytes = $null
  $leaves = @($leaves | Select-Object -Unique)
  $stems = @($stems | Select-Object -Unique)
  if ($leaves.Count -ne 10 -or $stems.Count -ne 2) { throw "Found $($leaves.Count) laurel leaves and $($stems.Count) stems in GameBar.exe, expected 10 and 2. Game Bar has changed; please open an issue." }
  # Shorter stem = rare (type 1), longer = Mythic (type 2): sort by the stem's end x.
  $num = '-?\d+(?:\.\d+)?'
  foreach ($leaf in $leaves) {
    if ($leaf -notmatch "^M$num,$num( C$num(,$num){5}){2}z$") { throw 'Unexpected laurel leaf geometry.' }
  }
  foreach ($stem in $stems) {
    if ($stem -notmatch "^M$num,$num C$num(,$num){5}$") { throw 'Unexpected laurel stem geometry.' }
  }
  $stems = @($stems | Sort-Object { [double]::Parse(($_ -split '[ ,]')[-2], [Globalization.CultureInfo]::InvariantCulture) })
  Info "$($leaves.Count) leaves, $($stems.Count) stems"
  # Estimated from the recording in the 112 px viewBox. The blades alternate
  # outside and inside the stem. Each row gives path index, base x/y and rotation.
  $lower = @(
    @(0, 58,101, 99), @(1, 62,100, 44),
    @(2, 72, 98, 79), @(3, 77, 96, 28)
  )
  $branches = @{
    1 = $lower + ,@(4, 87, 90, 47)
    2 = $lower + @(
      @(5, 86, 91, 62), @(6, 90, 87, 11),
      @(7, 96, 81, 42), @(8,100, 75, -9),
      @(9,104, 70,  3)
    )
  }
  function Get-Half($t) {
    $sb = New-Object Text.StringBuilder
    [void]$sb.Append("<path class=`"stem`" pathLength=`"1`" d=`"$($stems[$t - 1])`"/>")
    $branch = $branches[$t]
    for ($i = 0; $i -lt $branch.Count; $i++) {
      $index,$x,$y,$rot = $branch[$i]
      $d = $leaves[$index]
      [void]$sb.Append("<g transform=`"translate($x $y) rotate($rot) translate(-47.6 11.2)`"><path class=`"leaf l$i`" d=`"$d`"/></g>")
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
  [IO.File]::Copy("$Here\preset\styles.css", "$preset\styles.css")
}
