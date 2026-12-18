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
# enable / uninstall BepInEx 5 + that game's mods, or Raft's RML launcher (see docs/adding-a-game.md; for Raft it can also,
# if asked, set Steam's Play button to open that launcher). Downloads the exact
# versions below and checks their SHA-256 before touching the game.
#
# Usage: double-click, or  LeeChengMods.bat <action> [game]
#   action = install | disable | enable | uninstall | steam (Raft: Steam Play button only)      game = crack | howtofish | raft (default crack)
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
              'The launcher downloads and updates RML itself the first time it runs. Start Raft with "Raft (modded)",',
              'or, if you said yes to the Steam question, with Steam''s Play button (it opens the launcher; click Play there once).',
              'The launcher may first say a new version is available: choose "Update Now" ("Later" closes it).')
    # Server details from Cortana (RDS 0.0.28, 2026-12-17). The world code changes on every server restart, so it is
    # not listed here. The password is left out on purpose: players already know it (Cody, 2026-12-17 03:09Z).
    Server = @('Server name: LeeCheng (password protected)',
               'Start Raft with the Raft (modded) shortcut, open the Server list and search "LeeCheng".',
               'A world code also works, but it changes whenever the server restarts: ask for the current one.')
  }
}
$Version = '1.5.0'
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
    $recFile = Join-Path $dir $RmlRecordName
    $recObj = [pscustomobject]@{ game = $G.Title; loader = 'rml'; launcher = $target; launcherVersion = $G.Launcher.Ver; sha256 = $G.Launcher.Sha
                                 shortcut = $lnk; createdDir = $createdDir; createdRoot = $createdRoot; date = (Get-Date).ToString('s')
                                 steam = $(if ($prev) { $prev.steam } else { $null }) }   # the Steam launch option + config.ini state, if set up earlier
    $recObj | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath $recFile -Encoding ASCII
    Say ""
    Say "Installed the $($G.Title) mod launcher (RML launcher $($G.Launcher.Ver)) in $dir" Green
    Say "Start Menu shortcut: $($G.Title) (modded)"
    foreach ($n in $G.Notes) { Say $n }
    if ($G.Server) { Say ""; Say "Server:" Cyan; foreach ($n in $G.Server) { Say "  $n" } }
    $st = Enable-SteamPlay $G $(if ($prev) { $prev.steam } else { $null }) { param($x) $recObj.steam = $x; $recObj | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath $recFile -Encoding ASCII }
    if ($st) { $recObj.steam = $st; $recObj | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath $recFile -Encoding ASCII }
    if ($env:MP_NORUN -eq '1') { Say "(MP_NORUN=1: not starting the launcher.)" DarkGray }
    elseif ((Read-Host "Run the launcher now? It downloads and installs RML. [Y/n]") -notmatch '^(n|no)$') { Start-Process -FilePath $target -WorkingDirectory $dir }
  } finally { Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue }
}

function Uninstall-Rml($G, $game) {
  Assert-NotRunning $G
  $dir = Get-RmlDir $G
  $rec = Read-RmlRecord $G
  if (-not $rec) { Say "Nothing to uninstall: this tool hasn't installed the $($G.Title) launcher." Yellow; return }
  if ((Disable-SteamPlay $G $rec) -eq 'keep') { return }   # first: it must not outlive the launcher exe it points at; if an option of ours may still be set, keep the launcher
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

# ---- rml loader: optional Steam launch option, so Steam's Play button opens the RML launcher ----
# Proven by experiment: the launch option  "<launcher exe>" %command%  works only with startGameFromSteam = False in
# RML's config.ini (True makes the launcher run steam://run/<id>, which Steam refuses). The user still clicks Play once in the launcher.
# Steam keeps launch options in <Steam>\userdata\<account>\config\localconfig.vdf and rewrites that file when it exits,
# so it is edited only while Steam is closed: the text is walked as VDF (never a plain search), changed in one place, and written atomically.
$SteamPath = @('UserLocalConfigStore','Software','Valve','Steam','apps')   # + the game's AppId
$RmlIniSection = 'launcher'; $RmlIniKey = 'startGameFromSteam'

function Get-SteamLaunchValue($G) { '"' + (Join-Path (Get-RmlDir $G) $G.Launcher.File) + '" %command%' }
function Test-OurLaunch($G, [string]$v) { $v.EndsWith(('\LeeChengMods\' + $G.Title + '\' + $G.Launcher.File + '" %command%'), [StringComparison]::OrdinalIgnoreCase) }
function Get-RmlIni { Join-Path $env:APPDATA 'RaftModLoader\config.ini' }

function Read-TextFile([string]$p) {   # UTF-8 only (strict: anything else throws, and nothing is changed); a BOM is remembered, not kept in the text
  $b = [IO.File]::ReadAllBytes($p)
  $bom = ($b.Length -ge 3 -and $b[0] -eq 0xEF -and $b[1] -eq 0xBB -and $b[2] -eq 0xBF)
  $off = if ($bom) { 3 } else { 0 }
  @{ Text = (New-Object Text.UTF8Encoding($false, $true)).GetString($b, $off, $b.Length - $off); Bom = $bom }
}
function Write-TextAtomic([string]$p, [string]$text, [bool]$bom) {   # temp file next to it, then swap: a crash never leaves half a file
  $body = (New-Object Text.UTF8Encoding($false)).GetBytes($text)
  $bytes = if ($bom) { [byte[]](@(0xEF, 0xBB, 0xBF) + $body) } else { $body }
  $tmp = $p + '.lcm-tmp'
  [IO.File]::WriteAllBytes($tmp, $bytes)
  if (Test-Path -LiteralPath $p) { [IO.File]::Replace($tmp, $p, [NullString]::Value) } else { [IO.File]::Move($tmp, $p) }
}
function Backup-File([string]$p) {
  $b = $p + '.lcm-backup-' + (Get-Date).ToString('yyyyMMdd-HHmmss')
  Copy-Item -LiteralPath $p -Destination $b -Force
  $b
}

function Format-Vdf([string]$s) { $s.Replace('\', '\\').Replace('"', '\"') }
function ConvertFrom-Vdf([string]$s) {
  if ($s.IndexOf('\') -lt 0) { return $s }
  [regex]::Replace($s, '\\([\s\S])', [Text.RegularExpressions.MatchEvaluator]{ param($m) switch ($m.Groups[1].Value) { 'n' { "`n" } 't' { "`t" } default { $m.Groups[1].Value } } })
}
function Get-VdfTokens([string]$t) {
  $toks = New-Object System.Collections.ArrayList
  foreach ($m in [regex]::Matches($t, '"((?:[^"\\]|\\[\s\S])*)"|([{}])|//[^\r\n]*')) {
    if ($m.Groups[1].Success) { [void]$toks.Add(@{ K = 's'; Start = $m.Index; End = $m.Index + $m.Length; Val = (ConvertFrom-Vdf $m.Groups[1].Value) }) }
    elseif ($m.Groups[2].Success) { [void]$toks.Add(@{ K = $m.Value; Start = $m.Index; End = $m.Index + $m.Length }) }
  }
  , $toks
}
# Walks the blocks from the root: Open[j]/Close[j] = token index of the { and } of the block for path[j] (-1 = absent),
# Key/Val = the LaunchOptions pair directly inside the full path. Throws if the braces don't balance.
function Find-VdfPath($toks, [string[]]$path) {
  $n = $path.Count
  $open = New-Object 'int[]' $n; $close = New-Object 'int[]' $n
  for ($j = 0; $j -lt $n; $j++) { $open[$j] = -1; $close[$j] = -1 }
  $stack = New-Object System.Collections.ArrayList; $key = -1; $val = -1; $i = 0
  while ($i -lt $toks.Count) {
    $t = $toks[$i]
    $nx = if ($i + 1 -lt $toks.Count) { $toks[$i + 1] } else { $null }
    if ($t.K -eq 's' -and $nx -and $nx.K -eq '{') {
      $parent = if ($stack.Count) { $stack[$stack.Count - 1] } else { 0 }
      $lvl = 0   # = depth while every block above is on the path, else 0
      if ($parent -eq $stack.Count -and $parent -lt $n -and $open[$parent] -lt 0 -and $t.Val -ieq $path[$parent]) { $lvl = $parent + 1; $open[$parent] = $i + 1 }
      [void]$stack.Add($lvl); $i += 2
    } elseif ($t.K -eq 's' -and $nx -and $nx.K -eq 's') {
      if ($stack.Count -eq $n -and $stack[$n - 1] -eq $n -and $val -lt 0 -and $t.Val -ieq 'LaunchOptions') { $key = $i; $val = $i + 1 }
      $i += 2
    } elseif ($t.K -eq '}' -and $stack.Count -gt 0) {
      $lvl = $stack[$stack.Count - 1]
      if ($lvl -gt 0) { $close[$lvl - 1] = $i }
      $stack.RemoveAt($stack.Count - 1); $i++
    } else { throw "localconfig.vdf isn't in the format this tool knows." }
  }
  if ($stack.Count) { throw "localconfig.vdf isn't in the format this tool knows." }
  @{ Open = $open; Close = $close; Key = $key; Val = $val }
}
function Get-LineStart([string]$t, [int]$pos) { if ($pos -le 0) { 0 } else { $t.LastIndexOf("`n", $pos - 1) + 1 } }
function Get-Eol([string]$t) { if ($t.Contains("`r`n") -or -not $t.Contains("`n")) { "`r`n" } else { "`n" } }
function Remove-Span([string]$t, [int]$a, [int]$b) {   # drops a..b, and the whole line when nothing else is on it
  $ls = Get-LineStart $t $a
  $nl = $t.IndexOf("`n", $b); $le = if ($nl -lt 0) { $t.Length } else { $nl + 1 }
  if ($t.Substring($ls, $a - $ls).Trim().Length -eq 0 -and $t.Substring($b, $le - $b).Trim().Length -eq 0) { $a = $ls; $b = $le }
  $t.Remove($a, $b - $a)
}

# Action: added | updated (ours, stale path) | same | foreign (someone else's option: untouched). Levels = blocks created.
# $exact: only this Windows user's own launcher path counts as ours (another user's option, or a stale path, is left alone).
function Add-VdfLaunch([string]$text, [string]$value, [string[]]$path, $G, [bool]$exact = $false) {
  $toks = Get-VdfTokens $text; $f = Find-VdfPath $toks $path; $n = $path.Count
  if ($f.Val -ge 0) {
    $cur = $toks[$f.Val].Val
    if ($cur -ieq $value) { return @{ Text = $text; Action = 'same'; Existing = $cur; Levels = 0 } }
    if ($exact -or -not (Test-OurLaunch $G $cur)) { return @{ Text = $text; Action = 'foreign'; Existing = $cur; Levels = 0 } }
    $v = $toks[$f.Val]
    return @{ Text = $text.Substring(0, $v.Start) + '"' + (Format-Vdf $value) + '"' + $text.Substring($v.End); Action = 'updated'; Existing = $cur; Levels = 0 }
  }
  $k = 0
  for ($j = 0; $j -lt $n; $j++) { if ($f.Open[$j] -ge 0) { $k = $j + 1 } else { break } }
  if ($k -eq 0) { throw "localconfig.vdf isn't in the format this tool knows." }
  $ct = $toks[$f.Close[$k - 1]]
  $ls = Get-LineStart $text $ct.Start
  $ws = $text.Substring($ls, $ct.Start - $ls)
  if ($ws.Trim().Length) { throw "localconfig.vdf isn't in the format this tool knows." }
  $eol = Get-Eol $text; $ind = $ws + "`t"; $sb = ''
  for ($j = $k; $j -lt $n; $j++) { $d = $ind + ("`t" * ($j - $k)); $sb += $d + '"' + (Format-Vdf $path[$j]) + '"' + $eol + $d + '{' + $eol }
  $sb += $ind + ("`t" * ($n - $k)) + '"LaunchOptions"' + "`t`t" + '"' + (Format-Vdf $value) + '"' + $eol
  for ($j = $n - 1; $j -ge $k; $j--) { $sb += $ind + ("`t" * ($j - $k)) + '}' + $eol }
  @{ Text = $text.Insert($ls, $sb); Action = 'added'; Existing = $null; Levels = ($n - $k) }
}
# Action: removed | none | foreign. $levels = blocks Add-VdfLaunch created: they go too, but only while they are still empty.
function Remove-VdfLaunch([string]$text, [string[]]$path, $G, [int]$levels, [bool]$exact = $false) {   # $exact: only this Windows user's own launcher path counts as ours
  $toks = Get-VdfTokens $text; $f = Find-VdfPath $toks $path; $n = $path.Count
  if ($f.Val -lt 0) { return @{ Text = $text; Action = 'none'; Existing = $null } }
  $cur = $toks[$f.Val].Val
  $ours = if ($exact) { $cur -ieq (Get-SteamLaunchValue $G) } else { Test-OurLaunch $G $cur }
  if (-not $ours) { return @{ Text = $text; Action = 'foreign'; Existing = $cur } }
  $t2 = Remove-Span $text $toks[$f.Key].Start $toks[$f.Val].End
  if ($levels -gt 0 -and $levels -le $n) {
    for ($j = $n - 1; $j -ge $n - $levels; $j--) {   # innermost first, each only while it is empty
      $toks = Get-VdfTokens $t2; $f = Find-VdfPath $toks $path
      if ($f.Open[$j] -lt 0 -or $f.Close[$j] -lt 0) { break }
      $o = $toks[$f.Open[$j]]; $c = $toks[$f.Close[$j]]
      if ($t2.Substring($o.End, $c.Start - $o.End).Trim().Length -ne 0) { break }
      $t2 = Remove-Span $t2 $toks[$f.Open[$j] - 1].Start $c.End
    }
  }
  @{ Text = $t2; Action = 'removed'; Existing = $cur }
}

# ---- RML config.ini: one key, everything else byte for byte ----
# Prev = the old value (null if the key wasn't there). Added = the key (or section) was created.
function Set-IniKey([string]$text, [string]$section, [string]$key, [string]$value) {
  $eol = Get-Eol $text
  $lines = @([regex]::Matches($text, '[^\n]*\n|[^\n]+') | ForEach-Object { $_.Value })
  $inSec = $false; $secSeen = $false; $last = -1; $prev = $null; $done = $false
  for ($i = 0; $i -lt $lines.Count; $i++) {
    $s = $lines[$i].TrimEnd("`r", "`n")
    if ($s -match '^\s*\[([^\]]*)\]\s*$') { $inSec = ($Matches[1].Trim() -ieq $section); if ($inSec) { $secSeen = $true; $last = $i }; continue }
    if (-not $inSec) { continue }
    if ($s.Trim().Length -gt 0) { $last = $i }
    if (-not $done -and $s -match ('^(\s*' + [regex]::Escape($key) + '\s*=\s*)(.*?)(\s*)$')) {
      $prev = $Matches[2]; $done = $true
      $lines[$i] = $Matches[1] + $value + $Matches[3] + $lines[$i].Substring($s.Length)
    }
  }
  if ($done) { return @{ Text = ($lines -join ''); Prev = $prev; Added = $false } }
  $new = "$key = $value"
  if ($secSeen) {
    if (-not $lines[$last].EndsWith("`n")) { $lines[$last] += $eol }
    $lines[$last] += $new + $eol
    return @{ Text = ($lines -join ''); Prev = $null; Added = $true }
  }
  $t = $text
  if ($t.Length -gt 0 -and -not $t.EndsWith("`n")) { $t += $eol }
  @{ Text = $t + "[$section]" + $eol + $new + $eol; Prev = $null; Added = $true }
}
function Remove-IniKey([string]$text, [string]$section, [string]$key) {
  $lines = @([regex]::Matches($text, '[^\n]*\n|[^\n]+') | ForEach-Object { $_.Value })
  $inSec = $false; $out = @(); $done = $false
  foreach ($l in $lines) {
    $s = $l.TrimEnd("`r", "`n")
    if ($s -match '^\s*\[([^\]]*)\]\s*$') { $inSec = ($Matches[1].Trim() -ieq $section) }
    elseif ($inSec -and -not $done -and $s -match ('^\s*' + [regex]::Escape($key) + '\s*=')) { $done = $true; continue }
    $out += $l
  }
  $out -join ''
}

# ---- Steam: where it lives, who is signed in, closing and reopening it ----
function Get-SteamRoot {
  if ($env:MP_STEAMROOT) { return $env:MP_STEAMROOT }   # test hook, like MP_GAME
  try { $p = (Get-ItemProperty 'HKCU:\Software\Valve\Steam' -ErrorAction Stop).SteamPath; if ($p) { return ($p -replace '/', '\') } } catch {}
  $null
}
function Get-SteamProcList {   # every steam.exe on the machine: Path is '' when it can't be read (another user, or run as administrator)
  @(Get-Process -Name steam -ErrorAction SilentlyContinue | ForEach-Object { $pp = ''; try { $pp = "$($_.Path)" } catch {}; [pscustomobject]@{ Id = $_.Id; SessionId = $_.SessionId; Path = $pp } })
}
function Get-SteamProcs([string]$root) {   # this user's session only, and only the Steam that lives in $root
  $exe = Join-Path $root 'steam.exe'; $sid = (Get-Process -Id $PID).SessionId
  @(Get-SteamProcList | Where-Object { $_.SessionId -eq $sid -and $_.Path -ieq $exe })
}
# Why we can't be sure $root's Steam is closed (or $null): a steam.exe whose path can't be read, or this same Steam folder running in another
# Windows session. A readable path to a DIFFERENT Steam folder is not our Steam and never blocks.
function Get-SteamBlock([string]$root) {
  $exe = Join-Path $root 'steam.exe'; $sid = (Get-Process -Id $PID).SessionId
  foreach ($q in (Get-SteamProcList)) {
    if (-not $q.Path) { return "a Steam process (id $($q.Id)) can't be inspected (it may be running as administrator or for another user)" }
    if ($q.Path -ieq $exe -and $q.SessionId -ne $sid) { return "this Steam is also running in another Windows session (id $($q.Id))" }
  }
  $null
}
function Get-SteamActiveUser {
  try { [int](Get-ItemProperty 'HKCU:\Software\Valve\Steam\ActiveProcess' -ErrorAction Stop).ActiveUser } catch { 0 }
}
function Get-SteamAccount([string]$root, [int]$active) {
  $ud = Join-Path $root 'userdata'
  if ($active -gt 0 -and (Test-Path -LiteralPath (Join-Path $ud "$active\config"))) { return "$active" }
  $lu = Join-Path $root 'config\loginusers.vdf'
  if (Test-Path -LiteralPath $lu) {
    try {
      $toks = Get-VdfTokens ((Read-TextFile $lu).Text); $names = @(); $i = 0
      while ($i -lt $toks.Count) {
        $t = $toks[$i]; $nx = if ($i + 1 -lt $toks.Count) { $toks[$i + 1] } else { $null }
        if ($t.K -eq 's' -and $nx -and $nx.K -eq '{') { $names += $t.Val; $i += 2 }
        elseif ($t.K -eq 's' -and $nx -and $nx.K -eq 's') {
          if ($t.Val -ieq 'MostRecent' -and $nx.Val -eq '1' -and $names.Count -ge 1 -and $names[-1] -match '^\d{17}$') {
            $id = [string]([uint64]$names[-1] - 76561197960265728)
            if (Test-Path -LiteralPath (Join-Path $ud "$id\config")) { return $id }
          }
          $i += 2
        } elseif ($t.K -eq '}' -and $names.Count -gt 0) { $names = @($names | Select-Object -First ($names.Count - 1)); $i++ } else { $i++ }
      }
    } catch {}
  }
  $dirs = @(Get-ChildItem -LiteralPath $ud -Directory -ErrorAction SilentlyContinue | Where-Object { $_.Name -match '^[1-9]\d*$' -and (Test-Path -LiteralPath (Join-Path $_.FullName 'config')) })
  if ($dirs.Count -eq 1) { return $dirs[0].Name }
  $null
}
function Stop-Steam([string]$root) {   # graceful only, never a kill. Returns 'notrunning' | 'closed' | 'timeout' | 'blocked'
  if (Get-SteamBlock $root) { return 'blocked' }
  if (-not (Get-SteamProcs $root)) { return 'notrunning' }
  Say "Closing Steam (this can take a few seconds)..."
  Start-Process -FilePath (Join-Path $root 'steam.exe') -ArgumentList '-shutdown' -WorkingDirectory $root | Out-Null
  $end = (Get-Date).AddSeconds(90)
  while ((Get-Date) -lt $end) { if (-not (Get-SteamProcs $root)) { Start-Sleep -Seconds 2; return 'closed' }; Start-Sleep -Milliseconds 500 }
  'timeout'
}
function Test-ModdedRunning($G) {   # the game or the launcher, in this session: either one can rewrite config.ini
  $sid = (Get-Process -Id $PID).SessionId
  $names = @(($G.Exe -replace '\.exe$', ''), ($G.Launcher.File -replace '\.exe$', ''), 'HMLCore')
  @(Get-Process -Name $names -ErrorAction SilentlyContinue | Where-Object { $_.SessionId -eq $sid }).Count -gt 0
}
function Ask-SteamStep([string]$q, [bool]$default) {   # MP_STEAMLAUNCH=1/0 answers for scripts and tests
  if ($env:MP_STEAMLAUNCH -eq '1') { return $true }
  if ($env:MP_STEAMLAUNCH -eq '0') { return $false }
  $a = Read-Host $q
  if ($default) { return ($a -notmatch '^(n|no)$') } else { return ($a -match '^(y|yes)$') }
}
function Say-ManualLaunch($G) {
  Say "To do it by hand: Steam > $($G.Title) > Properties > General > Launch options, and set it to:" Yellow
  Say "  $(Get-SteamLaunchValue $G)"
  Say "  and set  $RmlIniKey = False  in $(Get-RmlIni)"
}
function Say-ManualClear($G) {
  Say "To clear it by hand: Steam > $($G.Title) > Properties > General > Launch options, and delete the text there." Yellow
}

function Test-FileEditable([string]$p) {   # readable as UTF-8, not read-only, and its folder takes a new file (the atomic write needs one)
  if (-not (Test-Path -LiteralPath $p)) { return $true }
  if ((Get-Item -LiteralPath $p -Force).IsReadOnly) { return $false }
  [void](Read-TextFile $p)
  $t = $p + '.lcm-probe'
  try { [IO.File]::WriteAllBytes($t, [byte[]]@()); Remove-Item -LiteralPath $t -Force; $true } catch { $false }
}
function Get-FileBytesOrNull([string]$p) { if (Test-Path -LiteralPath $p) { , [IO.File]::ReadAllBytes($p) } else { $null } }
function Restore-FileBytes([string]$p, $bytes) {   # puts a file back exactly (or deletes it if it did not exist). Returns $true when it matches again
  try {
    if ($null -eq $bytes) { if (Test-Path -LiteralPath $p) { Remove-Item -LiteralPath $p -Force } ; return (-not (Test-Path -LiteralPath $p)) }
    if (Test-Path -LiteralPath $p) { (Get-Item -LiteralPath $p -Force).IsReadOnly = $false }
    $tmp = $p + '.lcm-tmp'; [IO.File]::WriteAllBytes($tmp, [byte[]]$bytes)
    if (Test-Path -LiteralPath $p) { [IO.File]::Replace($tmp, $p, [NullString]::Value) } else { [IO.File]::Move($tmp, $p) }
    $now = [IO.File]::ReadAllBytes($p); $now.Length -eq $bytes.Length -and [string]::Join(',', $now) -ceq [string]::Join(',', $bytes)
  } catch { $false }
}

# Returns the record's `steam` object (what uninstall needs), or $null when nothing was changed.
# $prevSteam = the record's earlier `steam` object, so the FIRST recorded original of startGameFromSteam survives later runs.
function Reopen-Steam([string]$root) {   # a failed relaunch is a warning, never an error
  try { Say "Reopening Steam..."; Start-Process -FilePath (Join-Path $root 'steam.exe') -WorkingDirectory $root -ErrorAction Stop | Out-Null }
  catch { Say ("Couldn't reopen Steam (" + $_.Exception.Message + "). Start Steam yourself.") Yellow }
}
# $save (optional) is called with the result BEFORE Steam is relaunched, so the undo record is on disk even if the relaunch fails.
function Enable-SteamPlay($G, $prevSteam, [scriptblock]$save = $null) {
  Say ""
  Say "Steam launch option (optional)" Cyan
  Say "  Steam's Play button will open the Raft Mod Loader launcher; click Play there once to start the game."
  Say "  Nothing changes unless you say yes."
  if (-not (Ask-SteamStep "Make Steam's Play button start modded $($G.Title)? Steam will close and reopen. [y/N]" $false)) { Say "Left as it is. Start $($G.Title) from the Start Menu shortcut."; return $null }
  $result = $null; $closed = $false; $root = $null; $touched = $false; $cfg = $null; $cfgBytes = $null; $ini = $null; $iniBytes = $null; $iniDirNew = $false
  try {
    Assert-NotRunning $G
    if (Test-ModdedRunning $G) { throw "The Raft Mod Loader launcher is open. Close it and run this again." }
    $root = Get-SteamRoot
    if (-not $root -or -not (Test-Path -LiteralPath (Join-Path $root 'steam.exe'))) { throw "Couldn't find Steam." }
    $blk = Get-SteamBlock $root
    if ($blk) { throw "Can't tell whether Steam is closed: $blk. Close Steam completely (all Windows sessions) and run this again." }
    $active = Get-SteamActiveUser   # read before Steam is closed: it resets once Steam exits
    $acct = Get-SteamAccount $root $active
    if (-not $acct) { throw "Couldn't tell which Steam account to change." }
    $cfg = Join-Path $root "userdata\$acct\config\localconfig.vdf"
    if (-not (Test-Path -LiteralPath $cfg)) { throw "Couldn't find $cfg" }
    $ini = Get-RmlIni
    # everything that can fail for a reason we can see is checked BEFORE Steam is closed
    if (-not (Test-FileEditable $cfg)) { throw "$cfg can't be changed (read-only or not writable)." }
    if (-not (Test-FileEditable $ini)) { throw "$ini can't be changed (read-only, not writable or not UTF-8)." }
    $value = Get-SteamLaunchValue $G; $path = $SteamPath + $G.AppId
    $r = Read-TextFile $cfg
    # a stale path of ours is only rewritten for the live signed-in account or the account in our own record; a guess from loginusers.vdf must match exactly
    $exact = -not ($active -gt 0 -or ($prevSteam -and "$($prevSteam.account)" -eq "$acct"))
    $dry = Add-VdfLaunch $r.Text $value $path $G $exact
    if ($dry.Action -eq 'foreign') {
      Say "$($G.Title) already has a Steam launch option that isn't ours, so it was left alone:" Yellow
      Say "  $($dry.Existing)"
      Say-ManualLaunch $G
      return $null
    }
    $levels = if ($prevSteam -and $prevSteam.levels -and $dry.Action -eq 'same') { [int]$prevSteam.levels } else { $dry.Levels }
    $was = @()
    if ($dry.Action -ne 'same') {
      $was = Get-SteamProcs $root
      $st = Stop-Steam $root
      if ($st -eq 'blocked') { throw "Can't tell whether Steam is closed." }
      if ($st -eq 'timeout') { Say "Steam didn't close. Nothing was changed." Red; Say-ManualLaunch $G; return $null }
      $closed = ($st -eq 'closed')
    }
    $cfgBytes = Get-FileBytesOrNull $cfg; $iniBytes = Get-FileBytesOrNull $ini; $iniDirNew = -not (Test-Path -LiteralPath (Split-Path $ini))
    $r = Read-TextFile $cfg   # Steam writes this file as it exits: edit what is there now
    $res = Add-VdfLaunch $r.Text $value $path $G $exact
    if ($res.Action -eq 'foreign') { throw "The $($G.Title) launch option changed while Steam was closing; left alone." }
    $iniState = 'preset'; $iniPrev = ''; $newIni = $null; $iniBom = $true
    if (Test-Path -LiteralPath $ini) {
      $ri = Read-TextFile $ini; $iniBom = $ri.Bom
      $set = Set-IniKey $ri.Text $RmlIniSection $RmlIniKey 'False'
      if ($set.Prev -ieq 'False') {
        if ($prevSteam) { $iniState = $prevSteam.iniState; $iniPrev = $prevSteam.iniPrev }
      } else {
        $newIni = $set.Text
        if ($set.Added) { $iniState = 'added' } else { $iniState = 'value'; $iniPrev = $set.Prev }
      }
    } else { $newIni = (Set-IniKey '' $RmlIniSection $RmlIniKey 'False').Text; $iniState = 'created' }
    if ($res.Action -ne 'same') {
      $bak = Backup-File $cfg; $touched = $true
      Write-TextAtomic $cfg $res.Text $r.Bom
      $chk = Add-VdfLaunch ((Read-TextFile $cfg).Text) $value $path $G $exact
      if ($chk.Action -ne 'same') { throw "The Steam change didn't verify." }
      Say "Steam launch option set (backup: $bak)" Green
      $levels = $res.Levels
    }
    if ($null -ne $newIni) {
      if (Test-Path -LiteralPath $ini) { Backup-File $ini | Out-Null } else { New-Item -ItemType Directory (Split-Path $ini) -Force | Out-Null }
      $touched = $true
      Write-TextAtomic $ini $newIni $iniBom
    }
    Say "Done. In Steam, the $($G.Title) Play button now opens the Raft Mod Loader launcher: click Play there once to start modded $($G.Title)." Green
    $result = [pscustomobject]@{ account = $acct; levels = $levels; iniState = $iniState; iniPrev = $iniPrev }
    if ($save) { try { & $save $result } catch { Say ("Couldn't save the undo record (" + $_.Exception.Message + "). Uninstall may not restore config.ini.") Yellow } }
    return $result
  } catch {
    $why = $_.Exception.Message
    if ($touched) {   # put both files back exactly as they were, and say only what is true
      $a = Restore-FileBytes $cfg $cfgBytes; $b = Restore-FileBytes $ini $iniBytes
      if ($iniDirNew -and $ini -and (Test-Path -LiteralPath (Split-Path $ini)) -and @(Get-ChildItem -LiteralPath (Split-Path $ini) -Force).Count -eq 0) { Remove-Item -LiteralPath (Split-Path $ini) -Force -ErrorAction SilentlyContinue }
      if ($a -and $b) { Say "Steam setup failed and was undone, nothing is left changed: $why" Yellow }
      else { Say "Steam setup failed ($why) and the undo itself did not fully work. Check: $cfg (backups next to it are named localconfig.vdf.lcm-backup-*) and $ini (set $RmlIniKey as you want it)." Red }
    } else { Say "Steam setup skipped, nothing was changed: $why" Yellow }
    Say-ManualLaunch $G
    return $null
  } finally {
    if ($closed -and $root) { Reopen-Steam $root }
  }
}

# Takes the launch option out (only if it is ours, in every account of that Steam folder) and puts config.ini back.
# Returns 'ok' or 'keep': 'keep' = the caller must NOT delete the launcher or the record, because an option of ours may still be set
# (Steam can't be ruled out, an account file couldn't be read, the player said no, Steam wouldn't close). The player has been told what to do.
# The active and the recorded account count as ours by the end of the path; any other account only by an exact match with THIS user's launcher path.
function Disable-SteamPlay($G, $rec) {
  $ss = if ($rec) { $rec.steam } else { $null }
  $stuck = $false; $unreadStuck = $false; $unread = @()
  try {
    $root = Get-SteamRoot; $path = $SteamPath + $G.AppId; $targets = @()
    if ($root -and (Test-Path -LiteralPath (Join-Path $root 'steam.exe'))) {
      $live = Get-SteamActiveUser   # only a live signed-in account, or the one in this user's own record, may match by the end of the path
      $core = @(); foreach ($a in @($(if ($live -gt 0) { "$live" }), $(if ($ss) { $ss.account }))) { if ($a -and $core -notcontains "$a") { $core += "$a" } }
      $accts = @($core)
      foreach ($d in @(Get-ChildItem -LiteralPath (Join-Path $root 'userdata') -Directory -ErrorAction SilentlyContinue)) { if ($accts -notcontains $d.Name) { $accts += $d.Name } }
      foreach ($a in $accts) {
        $cfg = Join-Path $root "userdata\$a\config\localconfig.vdf"
        if (-not (Test-Path -LiteralPath $cfg)) { continue }
        $exact = $core -notcontains $a
        try { if ((Remove-VdfLaunch ((Read-TextFile $cfg).Text) $path $G 0 $exact).Action -eq 'removed') { $targets += [pscustomobject]@{ Cfg = $cfg; Acct = $a; Exact = $exact } } }
        catch { $unread += [pscustomobject]@{ Acct = $a; Cfg = $cfg; Why = $_.Exception.Message } }
      }
    }
    if ($unread.Count) {
      foreach ($u in $unread) { Say "Couldn't read Steam account $($u.Acct): $($u.Cfg) ($($u.Why))" $(if ($ss) { 'Red' } else { 'Yellow' }) }
      if ($ss) {   # this user did the Steam step: an option of ours may be hiding in that file, so the launcher stays
        Say "  The launcher was NOT removed, because Raft's launch option may still be set in an unreadable file. Close Steam, repair that file or move it away (Steam rebuilds it), then run Uninstall again." Red
        $unreadStuck = $true
      } else { Say "  Not blocking the uninstall: this user never set up Steam's Play button here." Yellow }
    }
    if ($targets.Count) {
      Say ""
      Say "Steam's $($G.Title) Play button still starts the launcher that is about to be removed." Yellow
      $blk = Get-SteamBlock $root
      if ($blk) {
        Say "Can't tell whether Steam is closed: $blk." Red
        Say "Nothing was removed. Close Steam completely (all Windows sessions), then run Uninstall again." Red
        Say-ManualClear $G
        return 'keep'
      }
      if (-not (Ask-SteamStep "Take that Steam launch option out now? Steam will close and reopen. [Y/n]" $true)) { $stuck = $true }
      elseif (Test-ModdedRunning $G) { Say "$($G.Title) or its launcher is open." Red; $stuck = $true }
      else {
        $was = Get-SteamProcs $root; $st = Stop-Steam $root
        try {
          if ($st -eq 'blocked' -or $st -eq 'timeout') { Say "Steam didn't close." Red; $stuck = $true }
          else {
            foreach ($t in $targets) {
              $cfg = $t.Cfg
              try {
                $r = Read-TextFile $cfg
                $own = $ss -and $ss.levels -and $cfg -ieq (Join-Path $root "userdata\$($ss.account)\config\localconfig.vdf")
                $res = Remove-VdfLaunch $r.Text $path $G $(if ($own) { [int]$ss.levels } else { 0 }) $t.Exact
                if ($res.Action -eq 'removed') {
                  $bak = Backup-File $cfg
                  Write-TextAtomic $cfg $res.Text $r.Bom
                  if ((Remove-VdfLaunch ((Read-TextFile $cfg).Text) $path $G 0 $t.Exact).Action -eq 'removed') { Copy-Item -LiteralPath $bak -Destination $cfg -Force; $stuck = $true; Say "Couldn't remove the option in account folder $($t.Acct)." Red }
                  else { Say "Steam launch option removed in account $($t.Acct) (backup: $bak)" Green }
                }
              } catch { Say ("Couldn't change account folder " + $t.Acct + ": " + $_.Exception.Message) Red; $stuck = $true }
            }
          }
        } finally { if ($st -eq 'closed') { Reopen-Steam $root } }
      }
    }
  } catch { Say ("Couldn't change Steam: " + $_.Exception.Message) Red; $stuck = $true }
  if ($stuck) {
    Say "WARNING: the Steam launch option for $($G.Title) may still be set, so the launcher was kept. Run Uninstall again once that is sorted out, or clear the option by hand." Red
    Say-ManualClear $G
  }
  if ($stuck -or $unreadStuck) { return 'keep' }   # config.ini stays as it is for as long as our option may remain
  # config.ini goes back to what it was (only if it is still the value we set)
  try {
    $ini = Get-RmlIni
    if ($ss -and $ss.iniState -and (Test-Path -LiteralPath $ini)) {
      $ri = Read-TextFile $ini
      $cur = Set-IniKey $ri.Text $RmlIniSection $RmlIniKey 'False'
      if ($cur.Prev -ieq 'False') {
        if ($ss.iniState -eq 'value' -and $ss.iniPrev) { Write-TextAtomic $ini ((Set-IniKey $ri.Text $RmlIniSection $RmlIniKey $ss.iniPrev).Text) $ri.Bom }
        elseif ($ss.iniState -eq 'added') { Write-TextAtomic $ini (Remove-IniKey $ri.Text $RmlIniSection $RmlIniKey) $ri.Bom }
        elseif ($ss.iniState -eq 'created') {
          if (($ri.Text -replace '\s', '') -ceq (((Set-IniKey '' $RmlIniSection $RmlIniKey 'False').Text) -replace '\s', '')) { Remove-Item -LiteralPath $ini -Force }
          else { Write-TextAtomic $ini ((Set-IniKey $ri.Text $RmlIniSection $RmlIniKey 'True').Text) $ri.Bom }   # the launcher has filled the file in since: back to its default
        }
      }
    }
  } catch { Say ("Couldn't restore $(Get-RmlIni): " + $_.Exception.Message) Yellow; Say "  Set $RmlIniKey back to True there if you want RML to start the game through Steam again." }
  'ok'
}

# Menu choice for a launcher that is already installed (also by 1.4.x): only the Steam step, no download, no reinstall.
function Test-SteamPlaySet($G) {   # $true only when the option is ours for the account that would be changed AND config.ini is already False
  $root = Get-SteamRoot
  if (-not $root -or -not (Test-Path -LiteralPath (Join-Path $root 'steam.exe'))) { return $false }
  $a = Get-SteamAccount $root (Get-SteamActiveUser); if (-not $a) { return $false }
  $cfg = Join-Path $root "userdata\$a\config\localconfig.vdf"; $ini = Get-RmlIni
  if (-not (Test-Path -LiteralPath $cfg) -or -not (Test-Path -LiteralPath $ini)) { return $false }
  $same = (Add-VdfLaunch ((Read-TextFile $cfg).Text) (Get-SteamLaunchValue $G) ($SteamPath + $G.AppId) $G).Action -eq 'same'
  $same -and ((Set-IniKey ((Read-TextFile $ini).Text) $RmlIniSection $RmlIniKey 'False').Prev -ieq 'False')
}
function Setup-SteamPlay($G) {
  if ((Get-Loader $G) -ne 'rml') { Say "The Steam setting only applies to $((($Games.Values | Where-Object { (Get-Loader $_) -eq 'rml' }) | ForEach-Object { $_.Title }) -join ', ')." Yellow; return }
  $rec = Read-RmlRecord $G
  if (-not $rec) { Say "The $($G.Title) launcher isn't installed. Choose Install first." Yellow; return }
  if (Test-SteamPlaySet $G) { Say "Steam's Play button already starts modded $($G.Title) (launch option and startGameFromSteam are set). Nothing changed." Green; return }
  $recFile = Join-Path (Get-RmlDir $G) $RmlRecordName
  $st = Enable-SteamPlay $G $rec.steam { param($x) $rec | Add-Member -NotePropertyName steam -NotePropertyValue $x -Force; $rec | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath $recFile -Encoding ASCII }
  if ($st) {
    $rec | Add-Member -NotePropertyName steam -NotePropertyValue $st -Force
    $rec | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath (Join-Path (Get-RmlDir $G) $RmlRecordName) -Encoding ASCII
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
    if ($rr) { Say "  5) Set up Steam's Play button (launcher already installed; no reinstall)" }
    Say "  Q) Quit"
    $choice = Read-Host "Choose"
  }
  switch -Regex ($choice) {
    '^(1|install)$'   { Install $G $game }
    '^(2|disable)$'   { Disable $G $game }
    '^(3|enable)$'    { Enable $G $game }
    '^(4|uninstall)$' { Uninstall $G $game }
    '^(5|steam)$'     { Setup-SteamPlay $G }
    default           { Say "Nothing changed." }
  }
} catch {
  Say ("ERROR: " + $_.Exception.Message) Red
  exit 1
}
