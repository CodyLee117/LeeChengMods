<# : batch part, PowerShell reads this block as a comment
@echo off
setlocal
set "MP_SELF=%~f0"
set "MP_ARG=%~1"
set "MP_ARG2=%~2"
powershell -NoProfile -ExecutionPolicy Bypass -Command "$s=[IO.File]::ReadAllText($env:MP_SELF); Invoke-Expression $s"
if exist "%~f0.new" (move /y "%~f0.new" "%~f0" >nul & echo. & echo The installer was updated. Run it again to use the new version. & echo. & pause & exit /b)
echo.
pause
exit /b
#>
# ---------------------------------------------------------------------------------------------
# More Players installer, no mod manager needed. Pick a game, then install / disable /
# enable / uninstall BepInEx 5 + that game's More Players mod. Downloads the exact
# versions below and checks their SHA-256 before touching the game.
#
# Usage: double-click, or  MorePlayers-Setup.bat <action> [game]
#   action = install | disable | enable | uninstall      game = crack | howtofish (default crack)
# ---------------------------------------------------------------------------------------------
$ErrorActionPreference = 'Stop'
$BepInEx = @{ Name='BepInExPack 5.4.2305'; Url='https://thunderstore.io/package/download/BepInEx/BepInExPack/5.4.2305/';
              Sha='f99b6302b6bdca5bab26f275c261cca448b29bbac34eaa5cbebb42c4246fb244'; Ver='5.4.2305' }

# Each mod: Src = folder inside its zip to copy from ('' = zip root), Files = what to copy,
# Dir = its folder under BepInEx\plugins. Cfg = config files Uninstall removes.
$Games = [ordered]@{
  crack = @{
    Title = 'CRACK'; AppId = '4312190'; Exe = 'CRACK.exe'
    Mods  = @(
      @{ Name='More Players 0.5.2'; Ver='0.5.2'; Url='https://thunderstore.io/package/download/khovanet/More_Players/0.5.2/';
         Sha='385fb4183df5e5d3a58fae57e82a51669898781fa051f09330c739b4a835b487';
         Src='plugins'; Files=@('*'); Extra=@('manifest.json','README.md'); Dir='khovanet-More_Players'; Clean=$false },
      @{ Name='More Players Incremental Fix 0.1.0'; Ver='0.1.0'; Url='https://github.com/CodyLee117/crack-moreplayers-incrementalfix/releases/download/v0.1.0/crackmods-moreplayers-incrementalfix-0.1.0.zip';
         Sha='e17f9cfa2426d14825d7622224367eceddea5567dc60315da56eefd2b160ed24';
         Src='crackmods-moreplayers-incrementalfix'; Files=@('*'); Extra=@(); Dir='crackmods-moreplayers-incrementalfix'; Clean=$true }
    )
    Cfg   = @('crackmods.moreplayers.cfg')
    Notes = @('Every player in the lobby needs the same versions of both (More Players 0.5.2 + Incremental Fix 0.1.0);',
              'a lobby refuses a player whose versions differ.',
              'Note: CRACK marks modded sessions (no achievements, unranked). Use Disable to play vanilla.')
  }
  howtofish = @{
    Title = 'How to Fish'; AppId = '4001890'; Exe = 'How to Fish.exe'
    Mods  = @(
      @{ Name='More Players (Kalamies) 0.1.1'; Ver='0.1.1'; Url='https://thunderstore.io/package/download/Kalamies/MorePlayers/0.1.1/';
         Sha='e18c4902f3b164cecfd659f6a3463161e03f1876d177bb128350cec0a7611957';
         Src=''; Files=@('MorePlayers.dll'); Extra=@('manifest.json','README.md'); Dir='Kalamies-MorePlayers'; Clean=$true }
    )
    Cfg   = @('kalamies.MorePlayers.cfg')
    Notes = @('Up to 32 players (MaxPlayers in the config, counting the host).',
              'Give everyone in the lobby the same mod version.')
  }
}
$Version = '1.2.1'
# Stable link first (a redirect on cocolee.co, so the repo can be renamed); GitHub raw as fallback.
$SelfUrls = @('https://leechengmods.cocolee.co/setup.bat',
              'https://raw.githubusercontent.com/CodyLee117/crack-moreplayers-incrementalfix/main/installer/MorePlayers-Setup.bat')
$Record  = 'BepInEx\.moreplayers-install.json'

function Say($m, $c='Gray') { Write-Host $m -ForegroundColor $c }

function Find-Game($G) {
  $roots = @()
  foreach ($k in 'HKCU:\Software\Valve\Steam','HKLM:\SOFTWARE\WOW6432Node\Valve\Steam') {
    try { $p = (Get-ItemProperty $k -ErrorAction Stop); if ($p.SteamPath) { $roots += $p.SteamPath }; if ($p.InstallPath) { $roots += $p.InstallPath } } catch {}
  }
  $libs = @()
  foreach ($r in ($roots | Select-Object -Unique)) {
    $r = $r -replace '/', '\'
    $libs += $r
    $vdf = Join-Path $r 'steamapps\libraryfolders.vdf'
    if (Test-Path $vdf) {
      foreach ($m in [regex]::Matches((Get-Content $vdf -Raw), '"path"\s+"([^"]+)"')) { $libs += ($m.Groups[1].Value -replace '\\\\', '\') }
    }
  }
  foreach ($l in ($libs | Select-Object -Unique)) {
    $acf = Join-Path $l "steamapps\appmanifest_$($G.AppId).acf"
    if (Test-Path $acf) {
      $dir = [regex]::Match((Get-Content $acf -Raw), '"installdir"\s+"([^"]+)"').Groups[1].Value
      $gd = Join-Path $l "steamapps\common\$dir"
      if (Test-Path -LiteralPath (Join-Path $gd $G.Exe)) { return $gd }
      # Some games keep the exe one folder down (How to Fish\How to Fish\How to Fish.exe).
      $sub = Get-ChildItem -LiteralPath $gd -Directory -ErrorAction SilentlyContinue |
             Where-Object { Test-Path -LiteralPath (Join-Path $_.FullName $G.Exe) } | Select-Object -First 1
      if ($sub) { return $sub.FullName }
    }
  }
  return $null
}

function Ask-Game($G) {
  Say "Couldn't find $($G.Title) through Steam." Yellow
  while ($true) {
    $gd = Read-Host "Paste the $($G.Title) game folder (the one with $($G.Exe)), or leave empty to quit"
    if (-not $gd) { exit 1 }
    $gd = $gd.Trim('"', ' ')
    if (Test-Path -LiteralPath (Join-Path $gd $G.Exe)) { return $gd }
    Say "No $($G.Exe) in that folder." Red
  }
}

function Assert-NotRunning($G) {
  if (Get-Process -Name ($G.Exe -replace '\.exe$','') -ErrorAction SilentlyContinue) {
    throw "$($G.Title) is running. Close it and run this again."
  }
}

function Get-Verified($pkg, $tmp, $tag) {
  $zip = Join-Path $tmp ($tag + '.zip')
  Say "Downloading $($pkg.Name)..."
  [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
  Invoke-WebRequest -Uri $pkg.Url -OutFile $zip -UseBasicParsing
  $h = (Get-FileHash $zip -Algorithm SHA256).Hash.ToLower()
  if ($h -ne $pkg.Sha) { throw "$($pkg.Name): download doesn't match the expected file (sha256 $h). Nothing was changed." }
  $out = Join-Path $tmp $tag
  Expand-Archive -LiteralPath $zip -DestinationPath $out -Force
  return $out
}

function Read-Record($game) {
  $p = Join-Path $game $Record
  if (Test-Path -LiteralPath $p) { return Get-Content -LiteralPath $p -Raw | ConvertFrom-Json }
  return $null
}

function Set-Doorstop($game, [bool]$on) {
  $ini = Join-Path $game 'doorstop_config.ini'
  if (-not (Test-Path -LiteralPath $ini)) { throw "BepInEx isn't installed here (no doorstop_config.ini)." }
  $t = Get-Content -LiteralPath $ini -Raw
  $t = [regex]::Replace($t, '(?m)^(\s*enabled\s*=\s*)(true|false)', ('${1}' + ($(if ($on) {'true'} else {'false'}))), 1)
  Set-Content -LiteralPath $ini -Value $t -NoNewline -Encoding ASCII
}

function Install($G, $game) {
  Assert-NotRunning $G
  $tmp = Join-Path $env:TEMP ("moreplayers-" + [guid]::NewGuid())
  New-Item -ItemType Directory $tmp | Out-Null
  try {
    # Download and verify everything before changing anything in the game folder.
    $bep = Get-Verified $BepInEx $tmp 'bepinex'
    $got = @()
    for ($i = 0; $i -lt $G.Mods.Count; $i++) { $got += ,(Get-Verified $G.Mods[$i] $tmp "mod$i") }
    $rec = Read-Record $game
    $weOwnBepInEx = $false
    if ($rec) { $weOwnBepInEx = [bool]$rec.installedBepInEx }
    $hasBepInEx = Test-Path -LiteralPath (Join-Path $game 'BepInEx\core\BepInEx.dll')
    if (-not $hasBepInEx -or $weOwnBepInEx) {
      Say "Installing BepInEx $($BepInEx.Ver)..."
      Copy-Item -Path (Join-Path ([WildcardPattern]::Escape($bep)) 'BepInExPack\*') -Destination $game -Recurse -Force
      $weOwnBepInEx = $true
    } else {
      Say "BepInEx is already installed here (not by this installer); leaving it as it is." Yellow
    }
    for ($i = 0; $i -lt $G.Mods.Count; $i++) {
      $m = $G.Mods[$i]
      $src = if ($m.Src) { Join-Path $got[$i] $m.Src } else { $got[$i] }
      $dst = Join-Path $game ('BepInEx\plugins\' + $m.Dir)
      if ($m.Clean -and (Test-Path -LiteralPath $dst)) { Remove-Item -LiteralPath $dst -Recurse -Force }
      New-Item -ItemType Directory $dst -Force | Out-Null
      foreach ($f in $m.Files) { Copy-Item -Path (Join-Path ([WildcardPattern]::Escape($src)) $f) -Destination $dst -Recurse -Force }
      foreach ($f in $m.Extra) { $p = Join-Path $got[$i] $f; if (Test-Path -LiteralPath $p) { Copy-Item -LiteralPath $p -Destination $dst -Force } }
    }
    Set-Doorstop $game $true
    [pscustomobject]@{ game = $G.Title; installedBepInEx = $weOwnBepInEx; bepinex = $BepInEx.Ver
                       mods = ($G.Mods | ForEach-Object { $_.Name }) -join ' + '; date = (Get-Date).ToString('s') } |
      ConvertTo-Json | Set-Content -LiteralPath (Join-Path $game $Record) -Encoding ASCII
    Say ""
    Say "Installed. Launch $($G.Title) from Steam as usual." Green
    foreach ($n in $G.Notes) { Say $n }
    Say "The config file appears after the first launch:"
    foreach ($c in $G.Cfg) { Say "  $game\BepInEx\config\$c" }
  } finally { Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue }
}

function Check-Update {
  if ($env:MP_ARG -or $env:MP_NOUPDATE -eq '1') { return }
  try {
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
    $new = $null
    foreach ($u in $SelfUrls) { try { $new = (Invoke-WebRequest -Uri $u -UseBasicParsing -TimeoutSec 10).Content; break } catch { if ($u -eq $SelfUrls[-1]) { throw } } }
    if ($new -is [byte[]]) { $new = [Text.Encoding]::ASCII.GetString($new) }
    $cur = [IO.File]::ReadAllText($env:MP_SELF)
    $norm = { param($x) ($x -replace "`r`n", "`n").TrimEnd() }
    if (-not $new.StartsWith('<# : batch part') -or (& $norm $new) -eq (& $norm $cur)) { return }
    $nv = [regex]::Match($new, '(?m)^\$Version = ''([^'']+)''').Groups[1].Value
    if ($nv) { Say "Update available: version $nv (you have $Version)." Yellow } else { Say "Update available (you have $Version)." Yellow }
    if ((Read-Host 'Update the installer now? [Y/n]') -match '^(n|no)$') { return }
    [IO.File]::WriteAllText($env:MP_SELF + '.new', ((& $norm $new) -replace "`n", "`r`n") + "`r`n", [Text.Encoding]::ASCII)
    exit 0
  } catch { Say "(Couldn't check for an installer update: $($_.Exception.Message))" DarkGray }
}

function Disable($G, $game) { Assert-NotRunning $G; Set-Doorstop $game $false; Say "Disabled: $($G.Title) starts vanilla (BepInEx won't load). Run Enable to turn it back on." Green }
function Enable($G, $game)  { Assert-NotRunning $G; Set-Doorstop $game $true;  Say "Enabled: More Players loads on the next launch." Green }

function Uninstall($G, $game) {
  Assert-NotRunning $G
  $rec = Read-Record $game
  foreach ($m in $G.Mods) { $d = Join-Path $game ('BepInEx\plugins\' + $m.Dir); if (Test-Path -LiteralPath $d) { Remove-Item -LiteralPath $d -Recurse -Force } }
  foreach ($c in $G.Cfg) { $p = Join-Path $game "BepInEx\config\$c"; if (Test-Path -LiteralPath $p) { Remove-Item -LiteralPath $p -Force } }
  $others = @()
  $plug = Join-Path $game 'BepInEx\plugins'
  if (Test-Path -LiteralPath $plug) { $others = @(Get-ChildItem -LiteralPath $plug -Force) }
  if ($rec -and $rec.installedBepInEx -and $others.Count -eq 0) {
    foreach ($f in 'winhttp.dll','doorstop_config.ini','.doorstop_version') { $p = Join-Path $game $f; if (Test-Path -LiteralPath $p) { Remove-Item -LiteralPath $p -Force } }
    Remove-Item -LiteralPath (Join-Path $game 'BepInEx') -Recurse -Force
    Say "Uninstalled More Players and BepInEx. The game folder is back to vanilla." Green
  } else {
    $p = Join-Path $game $Record; if (Test-Path -LiteralPath $p) { Remove-Item -LiteralPath $p -Force }
    if ($others.Count -gt 0) { Say "Uninstalled More Players. BepInEx stays: other mods are in BepInEx\plugins." Green }
    else { Say "Uninstalled More Players. BepInEx was not installed by this tool, so it stays." Green }
  }
  Say "Tip: Steam > $($G.Title) > Properties > Installed Files > Verify integrity also restores vanilla files."
}

function Pick-Game {
  $keys = @($Games.Keys)
  if ($env:MP_ARG) { $k = if ($env:MP_ARG2) { $env:MP_ARG2.ToLower() -replace '[^a-z]','' } else { 'crack' }; if ($Games.Contains($k)) { return $k }; throw "Unknown game '$env:MP_ARG2'. Use one of: $($keys -join ', ')" }
  Say ""
  Say "Which game?"
  for ($i = 0; $i -lt $keys.Count; $i++) { Say "  $($i + 1)) $($Games[$keys[$i]].Title)" }
  Say "  Q) Quit"
  $c = Read-Host "Choose"
  if ($c -match '^\d+$' -and [int]$c -ge 1 -and [int]$c -le $keys.Count) { return $keys[[int]$c - 1] }
  return $null
}

# ------------------------------------------------- main -------------------------------------------------
try {
  Say "Lee Cheng Mod Manager v$Version" Cyan
  Check-Update
  $key = Pick-Game
  if (-not $key) { Say "Nothing changed."; exit 0 }
  $G = $Games[$key]
  $game = if ($env:MP_GAME -and (Test-Path -LiteralPath (Join-Path $env:MP_GAME $G.Exe))) { $env:MP_GAME } else { Find-Game $G }
  if (-not $game) { $game = Ask-Game $G }
  Say "$($G.Title) folder: $game"
  $rec = Read-Record $game
  $what = if ($rec.mods) { $rec.mods } elseif ($rec) { "More Players $($rec.mod)$(if ($rec.fix) {" + fix $($rec.fix)"})" }
  $state = if (-not $rec) { 'not installed' } else {
    $ini = Join-Path $game 'doorstop_config.ini'
    if ((Test-Path -LiteralPath $ini) -and ((Get-Content -LiteralPath $ini -Raw) -match '(?m)^\s*enabled\s*=\s*false')) { "installed $what, DISABLED" } else { "installed $what, enabled" } }
  Say "Status: $state"
  $choice = $env:MP_ARG
  if (-not $choice) {
    Say ""
    Say "  1) Install / update"
    Say "  2) Disable (play vanilla)"
    Say "  3) Enable"
    Say "  4) Uninstall"
    Say "  Q) Quit"
    $choice = Read-Host "Choose"
  }
  switch -Regex ($choice) {
    '^(1|install)$'   { Install $G $game }
    '^(2|disable)$'   { Disable $G $game }
    '^(3|enable)$'    { Enable $G $game }
    '^(4|uninstall)$' { Uninstall $G $game }
    default           { Say "Nothing changed." }
  }
} catch {
  Say ("ERROR: " + $_.Exception.Message) Red
  exit 1
}
