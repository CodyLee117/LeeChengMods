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
# Lee Cheng Mod Manager, no mod manager needed. Pick a game, then install / disable /
# enable / uninstall BepInEx 5 + that game's mods, or Raft's RML launcher (see docs/adding-a-game.md). Downloads the exact
# versions below and checks their SHA-256 before touching the game.
#
# Usage: double-click, or  LeeChengMods.bat <action> [game]
#   action = install | disable | enable | uninstall      game = crack | howtofish | raft (default crack)
# ---------------------------------------------------------------------------------------------
$ErrorActionPreference = 'Stop'
$BepInEx = @{ Name='BepInExPack 5.4.2305'; Url='https://thunderstore.io/package/download/BepInEx/BepInExPack/5.4.2305/';
              Sha='f99b6302b6bdca5bab26f275c261cca448b29bbac34eaa5cbebb42c4246fb244'; Ver='5.4.2305' }

# Each mod: Src = folder inside its zip to copy from ('' = zip root), Files = what to copy,
# Dir = its folder under BepInEx\plugins. Cfg = config files Uninstall removes.
# Loader = 'bepinex' (default, when the field is absent) or 'rml' (Raft Mod Loader: Launcher + Server, no mods).
$Games = [ordered]@{
  crack = @{
    Title = 'CRACK'; AppId = '4312190'; Exe = 'CRACK.exe'
    Mods  = @(
      @{ Name='More Players 0.5.2'; Ver='0.5.2'; Url='https://thunderstore.io/package/download/khovanet/More_Players/0.5.2/';
         Sha='385fb4183df5e5d3a58fae57e82a51669898781fa051f09330c739b4a835b487';
         Src='plugins'; Files=@('*'); Extra=@('manifest.json','README.md'); Dir='khovanet-More_Players'; Clean=$false },
      @{ Name='More Players Incremental Fix 0.1.0'; Ver='0.1.0'; Url='https://github.com/CodyLee117/LeeChengMods/releases/download/v0.1.0/crackmods-moreplayers-incrementalfix-0.1.0.zip';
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
  raft = @{
    Title = 'Raft'; AppId = '648800'; Exe = 'Raft.exe'; Loader = 'rml'
    # RML itself can't be pinned: this launcher is pinned, and it downloads the current RML when it runs.
    Launcher = @{ Name='Raft Mod Loader launcher 2.8.15'; Ver='2.8.15'; Url='https://www.raftmodding.com/launcher/2.8.15/download';
                  Sha='0e0d1fbafaf480273459fa604ceda0376b76f9bb1e42080ebdfce7bae64ab3e4'; Raw=$true; File='RMLLauncher.exe' }
    Notes = @('Players need Raft Mod Loader (RML) to join the Raft Dedicated Server (it uses RTCP).',
              'The launcher downloads and updates RML itself the first time it runs. Start Raft with "Raft (modded)".')
    # Server details from Cortana (RDS 0.0.28, 2026-12-17). The world code changes on every server restart, so it is
    # not listed here. The password is left out on purpose: players already know it (Cody, 2026-12-17 03:09Z).
    Server = @('Server name: LeeCheng (password protected)',
               'Start Raft with the Raft (modded) shortcut, open the Server list and search "LeeCheng".',
               'A world code also works, but it changes whenever the server restarts: ask for the current one.')
  }
}
$Version = '1.4.1'
# Stable link first (a redirect on cocolee.co, so the repo can be renamed); GitHub raw as fallback.
$SelfUrls = @('https://leechengmods.cocolee.co/setup.bat',
              'https://raw.githubusercontent.com/CodyLee117/LeeChengMods/main/installer/LeeChengMods.bat')
$Record  = 'BepInEx\.moreplayers-install.json'
$RmlRecordName = '.install.json'   # Raft (rml loader): lives in the launcher folder, nothing is written to the game folder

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
  if ($pkg.Raw) { return $zip }   # a bare file (e.g. an exe), not a zip: hand back the verified download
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

function Get-Loader($G) { if ($G.Loader) { $G.Loader } else { 'bepinex' } }

# ---- rml loader (Raft Mod Loader): one pinned launcher exe + a Start Menu shortcut, no game-folder changes ----
function Get-RmlDir($G) { Join-Path $env:LOCALAPPDATA ('LeeChengMods\' + $G.Title) }
function Get-RmlLnk($G) { Join-Path $env:APPDATA ('Microsoft\Windows\Start Menu\Programs\' + "$($G.Title) (modded).lnk") }
function Read-RmlRecord($G) {
  $p = Join-Path (Get-RmlDir $G) $RmlRecordName
  if (Test-Path -LiteralPath $p) { return Get-Content -LiteralPath $p -Raw | ConvertFrom-Json }
  return $null
}

function Install-Rml($G, $game) {
  Assert-NotRunning $G
  $tmp = Join-Path $env:TEMP ("moreplayers-" + [guid]::NewGuid())
  New-Item -ItemType Directory $tmp | Out-Null
  try {
    $exe = Get-Verified $G.Launcher $tmp 'launcher'
    $dir = Get-RmlDir $G
    $root = Join-Path $env:LOCALAPPDATA 'LeeChengMods'
    $prev = Read-RmlRecord $G
    $createdRoot = if ($prev) { [bool]$prev.createdRoot } else { -not (Test-Path -LiteralPath $root) }
    $createdDir = if ($prev) { [bool]$prev.createdDir } else { -not (Test-Path -LiteralPath $dir) }
    New-Item -ItemType Directory $dir -Force | Out-Null
    $target = Join-Path $dir $G.Launcher.File
    Copy-Item -LiteralPath $exe -Destination $target -Force
    $lnk = Get-RmlLnk $G
    New-Item -ItemType Directory (Split-Path $lnk) -Force | Out-Null
    $sh = New-Object -ComObject WScript.Shell
    $s = $sh.CreateShortcut($lnk)
    $s.TargetPath = $target; $s.WorkingDirectory = $dir; $s.Description = "Start $($G.Title) through Raft Mod Loader"
    $s.Save()
    [pscustomobject]@{ game = $G.Title; loader = 'rml'; launcher = $target; launcherVersion = $G.Launcher.Ver; sha256 = $G.Launcher.Sha
                       shortcut = $lnk; createdDir = $createdDir; createdRoot = $createdRoot; date = (Get-Date).ToString('s') } |
      ConvertTo-Json | Set-Content -LiteralPath (Join-Path $dir $RmlRecordName) -Encoding ASCII
    Say ""
    Say "Installed the $($G.Title) mod launcher (RML launcher $($G.Launcher.Ver)) in $dir" Green
    Say "Start Menu shortcut: $($G.Title) (modded)"
    foreach ($n in $G.Notes) { Say $n }
    if ($G.Server) { Say ""; Say "Server:" Cyan; foreach ($n in $G.Server) { Say "  $n" } }
    if ($env:MP_NORUN -eq '1') { Say "(MP_NORUN=1: not starting the launcher.)" DarkGray }
    elseif ((Read-Host "Run the launcher now? It downloads and installs RML. [Y/n]") -notmatch '^(n|no)$') { Start-Process -FilePath $target -WorkingDirectory $dir }
  } finally { Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue }
}

function Uninstall-Rml($G, $game) {
  Assert-NotRunning $G
  $dir = Get-RmlDir $G
  $rec = Read-RmlRecord $G
  if (-not $rec) { Say "Nothing to uninstall: this tool hasn't installed the $($G.Title) launcher." Yellow; return }
  # Paths are rebuilt here, not read from the record: an ASCII record turns a non-ASCII user folder into '?'.
  $stuck = @()
  foreach ($p in (Join-Path $dir $G.Launcher.File), (Get-RmlLnk $G)) {
    if (Test-Path -LiteralPath $p) { Remove-Item -LiteralPath $p -Force -ErrorAction SilentlyContinue }
    if (Test-Path -LiteralPath $p) { $stuck += $p }
  }
  if ($stuck) { Say "Couldn't remove: $($stuck -join ', ') (is it open?). Nothing else changed." Red; return }
  Remove-Item -LiteralPath (Join-Path $dir $RmlRecordName) -Force
  $left = @(Get-ChildItem -LiteralPath $dir -Force -ErrorAction SilentlyContinue)
  if ($left.Count -eq 0) {
    Remove-Item -LiteralPath $dir -Force
    $root = Split-Path $dir
    if ($rec.createdRoot -and (Test-Path -LiteralPath $root) -and @(Get-ChildItem -LiteralPath $root -Force).Count -eq 0) { Remove-Item -LiteralPath $root -Force }
    Say "Uninstalled the $($G.Title) launcher and its shortcut. Nothing was changed in the game folder." Green
  } else {
    Say "Uninstalled the $($G.Title) launcher and its shortcut. Nothing was changed in the game folder." Green
    Say "Left in place (RML's own files, not ours): $dir" Yellow
    Say "  Delete that folder yourself if you also want RML gone. The Raft folder in Steam is untouched; RML may also keep data elsewhere (unverified: the launcher's strings don't say)."
  }
}

function Install($G, $game) {
  if ((Get-Loader $G) -eq 'rml') { Install-Rml $G $game; return }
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

function Say-RmlNoToggle($G) { Say "$($G.Title) has no disable/enable here: RML loads only when you start the game from the launcher (the Start Menu shortcut), and this tool changes nothing in the game folder. Start $($G.Title) from Steam to play without it, or Uninstall to remove the launcher." Yellow }
function Disable($G, $game) { if ((Get-Loader $G) -eq 'rml') { Say-RmlNoToggle $G; return }; Assert-NotRunning $G; Set-Doorstop $game $false; Say "Disabled: $($G.Title) starts vanilla (BepInEx won't load). Run Enable to turn it back on." Green }
function Enable($G, $game)  { if ((Get-Loader $G) -eq 'rml') { Say-RmlNoToggle $G; return }; Assert-NotRunning $G; Set-Doorstop $game $true;  Say "Enabled: the mods load on the next launch." Green }

function Uninstall($G, $game) {
  if ((Get-Loader $G) -eq 'rml') { Uninstall-Rml $G $game; return }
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
    Say "Uninstalled the $($G.Title) mods and BepInEx. The game folder is back to vanilla." Green
  } else {
    $p = Join-Path $game $Record; if (Test-Path -LiteralPath $p) { Remove-Item -LiteralPath $p -Force }
    if ($others.Count -gt 0) { Say "Uninstalled the $($G.Title) mods. BepInEx stays: other mods are in BepInEx\plugins." Green }
    else { Say "Uninstalled the $($G.Title) mods. BepInEx was not installed by this tool, so it stays." Green }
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
  $game = $null
  if ((Get-Loader $G) -ne 'rml') {  # RML is a standalone launcher: it never touches the game folder
    $game = if ($env:MP_GAME -and (Test-Path -LiteralPath (Join-Path $env:MP_GAME $G.Exe))) { $env:MP_GAME } else { Find-Game $G }
    if (-not $game) { $game = Ask-Game $G }
    Say "$($G.Title) folder: $game"
  }
  if ((Get-Loader $G) -eq 'rml') {
    $rr = Read-RmlRecord $G
    $state = if ($rr) { "installed RML launcher $($rr.launcherVersion)" } else { 'not installed' }
  } else {
    $rec = Read-Record $game
    $what = if ($rec.mods) { $rec.mods } elseif ($rec) { "More Players $($rec.mod)$(if ($rec.fix) {" + fix $($rec.fix)"})" }
    $state = if (-not $rec) { 'not installed' } else {
      $ini = Join-Path $game 'doorstop_config.ini'
      if ((Test-Path -LiteralPath $ini) -and ((Get-Content -LiteralPath $ini -Raw) -match '(?m)^\s*enabled\s*=\s*false')) { "installed $what, DISABLED" } else { "installed $what, enabled" } }
  }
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
