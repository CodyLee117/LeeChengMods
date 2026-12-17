# Offline tests for the Raft Steam launch option (VDF + config.ini editing), against synthetic fixtures and scratch copies only.
# Run under Windows PowerShell 5.1:
#   powershell -NoProfile -ExecutionPolicy Bypass -File tests\steam-launch.tests.ps1 [-Work D:\scratch] [-RealCopy D:\scratch\copy.vdf] [-Mutate <name>]
# -RealCopy: also runs the VDF cases against a COPY of a real localconfig.vdf. That file holds private account data: never commit it or anything derived from it.
# -Mutate: breaks the installer on purpose (see $Mutations) to show the tests go red; it fails if the mutation did not land.
param([string]$Installer = (Join-Path $PSScriptRoot '..\installer\LeeChengMods.bat'), [string]$Work = (Join-Path $env:TEMP 'lcm-steam-tests'),
      [string]$RealCopy, [string]$Mutate)
$ErrorActionPreference = 'Stop'
$src = [IO.File]::ReadAllText($Installer)
$Mutations = @{
  'ignore-path'  = @('$t.Val -ieq $path[$parent]', '$true')                         # first "648800" block wins, wherever it is
  'lf-only'      = @('$eol = Get-Eol $text; $ind', '$eol = "`n"; $ind')            # inserts LF into a CRLF file
  'keep-block'   = @('$levels -gt 0 -and $levels -le $n', '$false')                # leaves the block we created behind
}
if ($Mutate) {
  $m = $Mutations[$Mutate]; if (-not $m) { throw "unknown mutation $Mutate" }
  if (([regex]::Matches($src, [regex]::Escape($m[0]))).Count -ne 1) { throw "mutation '$Mutate' did not land: its target text is not in the installer exactly once" }
  $src = $src.Replace($m[0], $m[1])
  Write-Host "MUTATION $Mutate applied" -ForegroundColor Magenta
}
$cut = $src.IndexOf('# ------------------------------------------------- main')
if ($cut -lt 0) { throw 'main marker not found' }
Invoke-Expression $src.Substring(0, $cut)   # defines the functions and $Games; does not run the installer
$ErrorActionPreference = 'Continue'

$script:pass = 0; $script:fail = 0; $script:log = New-Object System.Collections.ArrayList
function Say($m, $c = 'Gray') { [void]$script:log.Add("$m") }   # captured, so flows can be asserted on
function Check([string]$name, [bool]$ok, [string]$detail = '') {
  if ($ok) { $script:pass++; Write-Host "PASS  $name" -ForegroundColor Green } else { $script:fail++; Write-Host "FAIL  $name  $detail" -ForegroundColor Red }
}
function Bytes([string]$t, [bool]$bom = $false) { $b = (New-Object Text.UTF8Encoding($false)).GetBytes($t); if ($bom) { [byte[]](@(0xEF,0xBB,0xBF) + $b) } else { $b } }
function Same([byte[]]$a, [byte[]]$b) { $a.Length -eq $b.Length -and [string]::Join(',', $a) -ceq [string]::Join(',', $b) }

$zoe = 'Zo' + [char]0xEB
$cjk = -join ([char]0x30C6, [char]0x30B9, [char]0x30C8, [char]0x540D)
$G = $Games['raft']
$path = $SteamPath + $G.AppId
if (Test-Path $Work) { Remove-Item $Work -Recurse -Force }
New-Item -ItemType Directory $Work | Out-Null

# ---- synthetic localconfig.vdf (same shape as a real one: tabs, decoy 648800s, a second "apps", binary-ish ticket lines) ----
function New-Vdf([string]$eol, [string]$mode, [string]$persona = 'Player', [string]$launch = '') {
  $L = New-Object System.Collections.ArrayList
  function A($s) { [void]$L.Add($s) }
  A '"UserLocalConfigStore"'; A '{'
  A "`t`"friends`""; A "`t{"; A "`t`t`"PersonaName`"`t`t`"$persona`""; A "`t`t`"648800`"`t`t`"{}`""; A "`t}"
  A "`t`"apps`""; A "`t{"; A "`t`t`"648800`""; A "`t`t{"; A "`t`t`t`"LaunchOptions`"`t`t`"decoy-toplevel.exe`""; A "`t`t}"; A "`t}"
  A "`t`"Software`""; A "`t{"; A "`t`t`"Valve`""; A "`t`t{"
  A "`t`t`t`"apps`""; A "`t`t`t{"; A "`t`t`t`t`"648800`""; A "`t`t`t`t{"; A "`t`t`t`t`t`"LaunchOptions`"`t`t`"decoy-wrong-parent.exe`""; A "`t`t`t`t}"; A "`t`t`t}"
  A "`t`t`t`"Steam`""; A "`t`t`t{"
  A "`t`t`t`t`"shortcuts`""; A "`t`t`t`t{"; A "`t`t`t`t`t`"648800`""; A "`t`t`t`t`t{"; A "`t`t`t`t`t`t`"LaunchOptions`"`t`t`"decoy-sibling.exe`""; A "`t`t`t`t`t}"; A "`t`t`t`t}"
  if ($mode -ne 'noapps') {
    A "`t`t`t`t`"apps`""; A "`t`t`t`t{"
    A "`t`t`t`t`t`"4001890`""; A "`t`t`t`t`t{"; A "`t`t`t`t`t`t`"LastPlayed`"`t`t`"1700000001`""; A "`t`t`t`t`t`t`"cloud`""; A "`t`t`t`t`t`t{"; A "`t`t`t`t`t`t`t`"last_sync_state`"`t`t`"synchronized`""; A "`t`t`t`t`t`t}"; A "`t`t`t`t`t}"
    if ($mode -ne 'noapp') {
      A "`t`t`t`t`t`"648800`""; A "`t`t`t`t`t{"; A "`t`t`t`t`t`t`"LastPlayed`"`t`t`"1700000001`""; A "`t`t`t`t`t`t`"Playtime`"`t`t`"7`""
      if ($mode -eq 'foreign') { A "`t`t`t`t`t`t`"LaunchOptions`"`t`t`"-windowed -novid`"" }
      if ($mode -eq 'ours') { A "`t`t`t`t`t`t`"LaunchOptions`"`t`t`"$(Format-Vdf $launch)`"" }
      if ($mode -eq 'stale') { A "`t`t`t`t`t`t`"LaunchOptions`"`t`t`"$(Format-Vdf ('"C:\Users\Old Name\AppData\Local\LeeChengMods\Raft\RMLLauncher.exe" %command%'))`"" }
      A "`t`t`t`t`t`t`"autocloud`""; A "`t`t`t`t`t`t{"; A "`t`t`t`t`t`t`t`"lastexit`"`t`t`"1700000002`""; A "`t`t`t`t`t`t}"; A "`t`t`t`t`t}"
    }
    A "`t`t`t`t`t`"228980`""; A "`t`t`t`t`t{"; A "`t`t`t`t`t`t`"Playtime`"`t`t`"1`""; A "`t`t`t`t`t}"
    A "`t`t`t`t}"
  }
  A "`t`t`t}"; A "`t`t}"; A "`t}"
  A "`t`"nettickets`""; A "`t{"; A "`t`t`"648800`"`t`t`"0100000000000000000000000`""; A "`t}"
  A '}'
  ($L -join $eol) + $eol
}
function Added-Lines([string]$a, [string]$b) {   # lines in b not in a, as a count (b only ever inserts)
  $la = @($a -split "`n"); $lb = @($b -split "`n"); $lb.Count - $la.Count
}

$launch = Get-SteamLaunchValue $G
$unitLaunch = '"C:\Users\' + $zoe + '\AppData\Local\LeeChengMods\Raft\RMLLauncher.exe" %command%'

function Run-VdfCases([string]$label, [string]$eolName, [string]$mode, [string]$persona, [bool]$bom) {
  $eol = if ($eolName -eq 'CRLF') { "`r`n" } else { "`n" }
  $text = New-Vdf $eol $mode $persona $unitLaunch
  $orig = Bytes $text $bom
  $r = Add-VdfLaunch $text $unitLaunch $path $G
  $nm = "$label [$eolName $mode]"
  switch ($mode) {
    'foreign' { Check "$nm foreign option left alone, text unchanged" ($r.Action -eq 'foreign' -and $r.Text -ceq $text) $r.Action; $rm = Remove-VdfLaunch $text $path $G 0; Check "$nm remove refuses a foreign option" ($rm.Action -eq 'foreign' -and $rm.Text -ceq $text); return }
    'ours'    { Check "$nm already ours is a no-op" ($r.Action -eq 'same' -and $r.Text -ceq $text) $r.Action }
    'stale'   { Check "$nm our option with an old path is updated in place" ($r.Action -eq 'updated' -and -not $r.Text.Contains('Old Name') -and (Added-Lines $text $r.Text) -eq 0) $r.Action }
    default   {
      Check "$nm option added" ($r.Action -eq 'added') $r.Action
      $f = Find-VdfPath (Get-VdfTokens $r.Text) $path
      Check "$nm option sits on the real path with the exact value" ($f.Val -ge 0 -and (Get-VdfTokens $r.Text)[$f.Val].Val -ceq $unitLaunch)
      $expectLevels = switch ($mode) { 'noapp' { 1 } 'noapps' { 2 } default { 0 } }
      Check "$nm created $expectLevels block(s)" ($r.Levels -eq $expectLevels) "levels=$($r.Levels)"
      # only one region changed: the text before and after it is the original, and it is inside the full-path (or its parent) block
      $pre = 0; while ($pre -lt $text.Length -and $text[$pre] -ceq $r.Text[$pre]) { $pre++ }
      $suf = 0; while ($suf -lt $text.Length - $pre -and $text[$text.Length - 1 - $suf] -ceq $r.Text[$r.Text.Length - 1 - $suf]) { $suf++ }
      $ins = $r.Text.Substring($pre, $r.Text.Length - $pre - $suf)
      Check "$nm change is one contiguous insert, nothing else touched" (($r.Text.Length - $text.Length) -eq $ins.Length -and $r.Text.Remove($pre, $ins.Length) -ceq $text)
      $deco = $text.IndexOf('decoy-sibling.exe'); Check "$nm decoy 648800 blocks untouched (insert is after them)" ($pre -gt $deco -and $r.Text.Contains('decoy-toplevel.exe') -and $r.Text.Contains('decoy-wrong-parent.exe'))
      if ($eolName -eq 'CRLF') { Check "$nm no bare LF in a CRLF file" (-not [regex]::IsMatch($r.Text, '(?<!\r)\n')) } else { Check "$nm no CR in an LF file" (-not $r.Text.Contains("`r")) }
    }
  }
  # through the file path: bytes, BOM, encoding
  $p = Join-Path $Work "case-$([guid]::NewGuid().ToString('N')).vdf"
  [IO.File]::WriteAllBytes($p, $orig)
  $rd = Read-TextFile $p
  $w = Add-VdfLaunch $rd.Text $unitLaunch $path $G
  Write-TextAtomic $p $w.Text $rd.Bom
  $now = [IO.File]::ReadAllBytes($p)
  Check "$nm file keeps its BOM state ($bom) and non-ASCII text" (($now.Length -ge 3 -and $now[0] -eq 0xEF) -eq $bom -and ((Read-TextFile $p).Text.Contains($persona))) 
  Check "$nm no temp file left behind" (-not (Test-Path ($p + '.lcm-tmp')))
  $rm = Remove-VdfLaunch ((Read-TextFile $p).Text) $path $G $w.Levels
  if ($mode -eq 'ours' -or $mode -eq 'stale') { Check "$nm remove takes our option out" ($rm.Action -eq 'removed' -and -not $rm.Text.Contains('LeeChengMods')) }
  else {
    Write-TextAtomic $p $rm.Text $rd.Bom
    Check "$nm install then uninstall gives the original bytes back" (Same ([IO.File]::ReadAllBytes($p)) $orig)
  }
}

Write-Host "== VDF cases" -ForegroundColor Cyan
foreach ($eol in 'CRLF', 'LF') { foreach ($mode in 'normal', 'noapp', 'noapps', 'foreign', 'ours', 'stale') {
  Run-VdfCases 'ascii' $eol $mode 'Player' $false } }
Run-VdfCases 'accented' 'CRLF' 'noapp' $zoe $false
Run-VdfCases 'accented' 'LF' 'normal' $cjk $true
Run-VdfCases 'accented+bom' 'CRLF' 'normal' ($zoe + $cjk) $true

# value with backslashes and quotes survives the VDF escaping both ways
$esc = Format-Vdf $unitLaunch
Check 'VDF escape/unescape round-trips an accented path with quotes' ((ConvertFrom-Vdf $esc) -ceq $unitLaunch -and $esc.Contains('\\' + $zoe) -and $esc.StartsWith('\"'))
# unbalanced file: refused, not guessed at
$bad = (New-Vdf "`n" 'normal').TrimEnd() ; $bad = $bad.Substring(0, $bad.Length - 1)
$threw = $false; try { Add-VdfLaunch $bad $unitLaunch $path $G | Out-Null } catch { $threw = $true }
Check 'unbalanced braces: refused, nothing changed' $threw
# invalid UTF-8: refused
$badp = Join-Path $Work 'latin1.vdf'; [IO.File]::WriteAllBytes($badp, [byte[]](0x22, 0xEB, 0x22)); $threw = $false; try { Read-TextFile $badp | Out-Null } catch { $threw = $true }
Check 'non-UTF-8 file: refused' $threw

if ($RealCopy) {
  Write-Host "== real-file copy" -ForegroundColor Cyan
  $rp = Join-Path $Work 'real-copy.vdf'; Copy-Item -LiteralPath $RealCopy -Destination $rp
  $rb = [IO.File]::ReadAllBytes($rp); $rd = Read-TextFile $rp
  $nl = ([regex]::Matches($rd.Text, '648800')).Count
  $w = Add-VdfLaunch $rd.Text $launch $path $G
  $f = Find-VdfPath (Get-VdfTokens $w.Text) $path
  $tk = Get-VdfTokens $w.Text
  Check "real copy: '648800' appears $nl times in the file; the option still lands in the Steam>apps>648800 block" ($w.Action -eq 'added' -and $f.Val -ge 0 -and $tk[$f.Val].Val -ceq $launch -and $tk[$f.Open[5]].Start -lt $tk[$f.Val].Start -and $tk[$f.Val].Start -lt $tk[$f.Close[5]].Start)
  Check 'real copy: exactly one line added' ((Added-Lines $rd.Text $w.Text) -eq 1)
  $rm = Remove-VdfLaunch $w.Text $path $G 0
  Write-TextAtomic $rp $rm.Text $rd.Bom
  Check 'real copy: install then uninstall gives the original bytes back' (Same ([IO.File]::ReadAllBytes($rp)) $rb)
  Remove-Item -LiteralPath $rp -Force
}

# ---- config.ini ----
Write-Host "== config.ini cases" -ForegroundColor Cyan
foreach ($eolName in 'CRLF', 'LF') {
  $eol = if ($eolName -eq 'CRLF') { "`r`n" } else { "`n" }
  $ini = "[launcher]${eol}gamePath = D:\Games\Raft $zoe${eol}coreVersion = 2.8.15${eol}agreeWithTOS = 1${eol}skipSplashScreen = False${eol}startGameFromSteam = True${eol}branch = public${eol}gameStartCommand = steam://run/648800${eol}"
  $s = Set-IniKey $ini 'launcher' 'startGameFromSteam' 'False'
  $expect = $ini.Replace('startGameFromSteam = True', 'startGameFromSteam = False')
  Check "ini [$eolName] only that value changes, other keys (incl. agreeWithTOS) untouched" ($s.Text -ceq $expect -and $s.Prev -eq 'True' -and -not $s.Added)
  $back = Set-IniKey $s.Text 'launcher' 'startGameFromSteam' $s.Prev
  Check "ini [$eolName] restore gives the original text back" ($back.Text -ceq $ini)
  $noKey = $ini.Replace("startGameFromSteam = True$eol", '')
  $s2 = Set-IniKey $noKey 'launcher' 'startGameFromSteam' 'False'
  Check "ini [$eolName] missing key is added inside [launcher], Prev is null" ($s2.Added -and $null -eq $s2.Prev -and $s2.Text.Contains("startGameFromSteam = False$eol") -and (Remove-IniKey $s2.Text 'launcher' 'startGameFromSteam') -ceq $noKey)
  $s3 = Set-IniKey "[other]${eol}a = 1${eol}" 'launcher' 'startGameFromSteam' 'False'
  Check "ini [$eolName] missing section is appended" ($s3.Text -ceq "[other]${eol}a = 1${eol}[launcher]${eol}startGameFromSteam = False${eol}")
  $s4 = Set-IniKey "[launcher]${eol}a = 1" 'launcher' 'startGameFromSteam' 'False'   # no trailing newline
  Check "ini [$eolName] no trailing newline handled" ($s4.Text -ceq "[launcher]${eol}a = 1${eol}startGameFromSteam = False${eol}")
}
$s5 = Set-IniKey "[x]`r`nstartGameFromSteam = True`r`n[launcher]`r`nstartGameFromSteam = True`r`n" 'launcher' 'startGameFromSteam' 'False'
Check 'ini: same key in another section is not touched' ($s5.Text -ceq "[x]`r`nstartGameFromSteam = True`r`n[launcher]`r`nstartGameFromSteam = False`r`n")

# ---- whole flow, fake Steam + fake profile (accented user folder with a space) ----
Write-Host "== flow cases" -ForegroundColor Cyan
$saved = @{ A = $env:APPDATA; L = $env:LOCALAPPDATA; R = $env:MP_STEAMROOT; Q = $env:MP_STEAMLAUNCH }
function New-World([string]$name, [string]$mode, [string]$iniMode) {
  $w = Join-Path $Work $name
  $user = Join-Path $w "Users\$zoe Name"
  $steam = Join-Path $w "Steam Dir $zoe"
  foreach ($d in "$user\AppData\Roaming", "$user\AppData\Local", "$steam\config", "$steam\userdata\111\config", "$steam\userdata\12345678\config") { New-Item -ItemType Directory $d -Force | Out-Null }
  [IO.File]::WriteAllBytes("$steam\steam.exe", [byte[]]@())
  $acct = '12345678'; $sid = [string]([uint64]76561197960265728 + [uint64]$acct)
  $lu = "`"users`"`n{`n`t`"76561197960265839`"`n`t{`n`t`t`"MostRecent`"`t`t`"0`"`n`t}`n`t`"$sid`"`n`t{`n`t`t`"PersonaName`"`t`t`"$zoe`"`n`t`t`"MostRecent`"`t`t`"1`"`n`t}`n}`n"
  [IO.File]::WriteAllBytes("$steam\config\loginusers.vdf", (Bytes $lu))
  $other = New-Vdf "`n" 'normal' 'Other'; [IO.File]::WriteAllBytes("$steam\userdata\111\config\localconfig.vdf", (Bytes $other))
  $main = New-Vdf "`n" $mode $zoe; [IO.File]::WriteAllBytes("$steam\userdata\$acct\config\localconfig.vdf", (Bytes $main $true))
  $iniPath = "$user\AppData\Roaming\RaftModLoader\config.ini"
  if ($iniMode -ne 'none') {
    New-Item -ItemType Directory (Split-Path $iniPath) -Force | Out-Null
    $t = "[launcher]`r`ngamePath = D:\SteamLibrary\steamapps\common\Raft`r`ncoreVersion = 2.8.15`r`nagreeWithTOS = 1`r`n" + $(if ($iniMode -eq 'true') { "startGameFromSteam = True`r`n" } else { '' }) + "branch = public`r`n"
    [IO.File]::WriteAllBytes($iniPath, (Bytes $t $true))
  }
  New-Item -ItemType Directory (Join-Path "$user\AppData\Local" 'LeeChengMods\Raft') -Force | Out-Null
  @{ Root = $w; User = $user; Steam = $steam; Cfg = "$steam\userdata\$acct\config\localconfig.vdf"; Other = "$steam\userdata\111\config\localconfig.vdf"; Ini = $iniPath }
}
function Enter-World($w) { $env:APPDATA = "$($w.User)\AppData\Roaming"; $env:LOCALAPPDATA = "$($w.User)\AppData\Local"; $env:MP_STEAMROOT = $w.Steam; $script:log.Clear() }

# ---- end to end through Install-Rml / Uninstall-Rml, with the REAL process checks fed from a fake process list ----
Write-Host "== end-to-end cases (Install-Rml / Uninstall-Rml)" -ForegroundColor Cyan
function Assert-NotRunning($G) {}
function Test-ModdedRunning($G) { $false }
function Get-Verified($pkg, $tmp, $tag) { $f = Join-Path $tmp 'l.exe'; [IO.File]::WriteAllBytes($f, [byte[]](1, 2, 3)); $f }
$script:active = 0; function Get-SteamActiveUser { $script:active }
$script:procs = @(); function Get-SteamProcList { @($script:procs) }
$script:steamUp = $false; $script:started = @(); $script:onShutdown = $null
$script:failRelaunch = $false
function Start-Process { [CmdletBinding()] param($FilePath, $ArgumentList, $WorkingDirectory)
  if ($script:failRelaunch -and "$ArgumentList" -notmatch '-shutdown') { throw 'cannot start steam (test)' }
  $script:started += "$FilePath $ArgumentList"
  if ("$ArgumentList" -match '-shutdown') { $script:steamUp = $false; $script:procs = @(); if ($script:onShutdown) { & $script:onShutdown } } }
$mySid = (Get-Process -Id $PID).SessionId
function E2E-World([string]$name, [string]$mode, [string]$iniMode) {
  $w = New-World $name $mode $iniMode; Enter-World $w; $env:MP_STEAMLAUNCH = '1'; $env:MP_NORUN = '1'
  $script:procs = @(); $script:started = @(); $script:onShutdown = $null; $script:active = 0; $w
}
function Rec($w) { $f = Join-Path $w.User 'AppData\Local\LeeChengMods\Raft\.install.json'; if (Test-Path $f) { Get-Content $f -Raw | ConvertFrom-Json } }
function Said { $script:log -join "`n" }
function OptOf($cfg) { $t = Read-TextFile $cfg; $f = Find-VdfPath (Get-VdfTokens $t.Text) $path; if ($f.Val -ge 0) { (Get-VdfTokens $t.Text)[$f.Val].Val } else { $null } }
function B($p) { [IO.File]::ReadAllBytes($p) }
$cfgB = { param($w) "$($w.Steam)\userdata\111\config\localconfig.vdf" }

# 1a. two Steam accounts: set up for A, then for B; Uninstall must clear BOTH
$w = E2E-World 'e1a' 'normal' 'true'
$a0 = B $w.Cfg; $b0 = B $w.Other
$script:active = 12345678; Install-Rml $G $null
$script:active = 111;      Install-Rml $G $null
Check '1a: set up for account A then B: both have our option' ((OptOf $w.Cfg) -ceq (Get-SteamLaunchValue $G) -and (OptOf $w.Other) -ceq (Get-SteamLaunchValue $G))
Uninstall-Rml $G $null
Check '1a: uninstall clears the option in BOTH accounts (A gets its file back byte for byte)' ($null -eq (OptOf $w.Cfg) -and $null -eq (OptOf $w.Other) -and (Same (B $w.Cfg) $a0) -and -not (Test-Path (Join-Path $w.User 'AppData\Local\LeeChengMods\Raft\RMLLauncher.exe')))

# 1b. reinstall and say yes again: the FIRST recorded original of startGameFromSteam survives
$w = E2E-World 'e1b' 'normal' 'true'
$ini0 = B $w.Ini
Install-Rml $G $null
$r1 = Rec $w
Install-Rml $G $null
$r2 = Rec $w
Check '1b: reinstall keeps the first recorded original value' ($r1.steam.iniState -eq 'value' -and $r1.steam.iniPrev -eq 'True' -and $r2.steam.iniState -eq 'value' -and $r2.steam.iniPrev -eq 'True')
Uninstall-Rml $G $null
Check '1b: uninstall after a reinstall puts startGameFromSteam back to its original value (config.ini byte for byte)' (Same (B $w.Ini) $ini0)

# 2. Steam-running check must not fail open
$other = Join-Path $w.Root 'Some Other Steam\steam.exe'
foreach ($case in @(
    @('unreadable path', [pscustomobject]@{ Id = 4242; SessionId = $mySid; Path = '' }),
    @('same Steam in another session', $null))) {
  $w = E2E-World ('e2-' + ($case[0] -replace ' ', '')) 'normal' 'true'
  $cfg0 = B $w.Cfg; $ini0 = B $w.Ini
  $bad = if ($case[1]) { $case[1] } else { [pscustomobject]@{ Id = 4343; SessionId = $mySid + 1; Path = (Join-Path $w.Steam 'steam.exe') } }
  $script:procs = @($bad)
  Install-Rml $G $null
  $rr = Rec $w
  Check "2 ($($case[0])): install answered yes changes nothing, records nothing, says why" ((Same (B $w.Cfg) $cfg0) -and (Same (B $w.Ini) $ini0) -and -not $rr.steam -and (Said) -match "tell whether Steam is closed" -and $script:started.Count -eq 0)
  # uninstall: set it up with Steam closed, then Steam appears in a way we can't rule out
  $script:procs = @(); $w2 = $w; Remove-Item (Join-Path $w.User 'AppData\Local\LeeChengMods') -Recurse -Force; Install-Rml $G $null
  $set = B $w.Cfg; $exe = Join-Path $w.User 'AppData\Local\LeeChengMods\Raft\RMLLauncher.exe'
  $script:procs = @($bad); $script:log.Clear()
  Uninstall-Rml $G $null
  Check "2 ($($case[0])): uninstall keeps the launcher and the option, and tells the player what to do" ((Test-Path $exe) -and (Test-Path (Join-Path $w.User 'AppData\Local\LeeChengMods\Raft\.install.json')) -and (Same (B $w.Cfg) $set) -and (Said) -match "Nothing was removed" -and (Said) -match 'Close Steam completely')
}
# a readable path to a DIFFERENT Steam folder (any session) is not our Steam and must not block
$w = E2E-World 'e2-diff' 'normal' 'true'
$script:procs = @([pscustomobject]@{ Id = 1; SessionId = $mySid + 1; Path = 'D:\Another Steam\steam.exe' }, [pscustomobject]@{ Id = 2; SessionId = $mySid; Path = 'D:\Another Steam\steam.exe' })
Install-Rml $G $null
Check '2: a different Steam folder running (readable path) does not block' ((OptOf $w.Cfg) -ceq (Get-SteamLaunchValue $G) -and $script:started.Count -eq 0)
Uninstall-Rml $G $null
Check '2: ... and uninstall works too' ($null -eq (OptOf $w.Cfg))

# 3. errors around closing Steam: refuse before, roll back after, always reopen what we closed
$w = E2E-World 'e3a' 'normal' 'true'; $cfg0 = B $w.Cfg
[IO.File]::WriteAllBytes($w.Ini, [byte[]](0x5B, 0x6C, 0xC3, 0x28, 0x5D, 0x0D, 0x0A))   # not UTF-8
$ini0 = B $w.Ini
$script:steamUp = $true; $script:procs = @([pscustomobject]@{ Id = 7; SessionId = $mySid; Path = (Join-Path $w.Steam 'steam.exe') })
Install-Rml $G $null
Check '3a: config.ini not UTF-8: refused before Steam is touched, nothing changed, honest message' ((Same (B $w.Cfg) $cfg0) -and (Same (B $w.Ini) $ini0) -and $script:started.Count -eq 0 -and -not (Rec $w).steam -and (Said) -match 'nothing was changed' -and (Said) -notmatch 'left half')
$w = E2E-World 'e3b' 'normal' 'true'; $cfg0 = B $w.Cfg; $ini0 = B $w.Ini
(Get-Item $w.Cfg).IsReadOnly = $true
$script:steamUp = $true; $script:procs = @([pscustomobject]@{ Id = 7; SessionId = $mySid; Path = (Join-Path $w.Steam 'steam.exe') })
Install-Rml $G $null
(Get-Item $w.Cfg).IsReadOnly = $false
Check '3b: read-only localconfig.vdf: refused before Steam is closed, both files unchanged' ((Same (B $w.Cfg) $cfg0) -and (Same (B $w.Ini) $ini0) -and $script:started.Count -eq 0 -and -not (Rec $w).steam -and (Said) -match "can't be changed")
# an error after Steam was closed: both files rolled back, Steam reopened, message true
$w = E2E-World 'e3c' 'normal' 'true'; $cfg0 = B $w.Cfg; $ini0 = B $w.Ini
$script:steamUp = $true; $script:procs = @([pscustomobject]@{ Id = 7; SessionId = $mySid; Path = (Join-Path $w.Steam 'steam.exe') })
$origWrite = ${function:Write-TextAtomic}
${function:Write-TextAtomic} = { param([string]$p, [string]$text, [bool]$bom) if ($p -like '*config.ini') { throw 'disk full (test)' }; & $origWrite $p $text $bom }
Install-Rml $G $null
${function:Write-TextAtomic} = $origWrite
Check '3c: config.ini write fails after the vdf was written: vdf and ini both back byte for byte' ((Same (B $w.Cfg) $cfg0) -and (Same (B $w.Ini) $ini0) -and -not (Rec $w).steam)
Check '3c: Steam was closed and is reopened; the message says it was undone' (@($script:started | ? { $_ -match '-shutdown' }).Count -eq 1 -and @($script:started | ? { $_ -notmatch '-shutdown' -and $_ -match 'steam.exe' }).Count -eq 1 -and (Said) -match 'was undone' -and (Said) -notmatch 'left half')
# Steam rewrites the file as it exits with someone else's option: we stop, Steam is reopened anyway
$w = E2E-World 'e3d' 'normal' 'true'; $cfg0 = B $w.Cfg; $ini0 = B $w.Ini
$script:steamUp = $true; $script:procs = @([pscustomobject]@{ Id = 7; SessionId = $mySid; Path = (Join-Path $w.Steam 'steam.exe') })
$script:onShutdown = { $t = (Read-TextFile $w.Cfg); $r = Add-VdfLaunch $t.Text '-novid' $path $G; Write-TextAtomic $w.Cfg $r.Text $t.Bom }
Install-Rml $G $null
Check '3d: error after Steam closed (option changed under us): Steam reopened, ini untouched, nothing recorded' (@($script:started | ? { $_ -notmatch '-shutdown' -and $_ -match 'steam.exe' }).Count -eq 1 -and (Same (B $w.Ini) $ini0) -and -not (Rec $w).steam -and (OptOf $w.Cfg) -ceq '-novid')

# round 2. an unreadable account file must not strand the launcher; Bob must not remove Alice's option; a failed relaunch must not lose the record
$w = E2E-World 'e5' 'normal' 'true'
$script:active = 12345678; Install-Rml $G $null
$exe = Join-Path $w.User 'AppData\Local\LeeChengMods\Raft\RMLLauncher.exe'; $recf = Join-Path $w.User 'AppData\Local\LeeChengMods\Raft\.install.json'
$good111 = B $w.Other
[IO.File]::WriteAllBytes($w.Other, [byte[]](0x22, 0xC3, 0x28, 0x22))   # account 111: damaged
$script:log.Clear(); Uninstall-Rml $G $null
Check '4a: one damaged account file: launcher and record are kept, the account folder is named, the player is told what to do' ((Test-Path $exe) -and (Test-Path $recf) -and (Said) -match '111' -and (Said) -match 'run Uninstall again')
[IO.File]::WriteAllBytes($w.Other, $good111); $script:log.Clear(); Uninstall-Rml $G $null
Check '4a: after repairing it, a second uninstall finishes the job' (-not (Test-Path $exe) -and $null -eq (OptOf $w.Cfg))

$w = E2E-World 'e6' 'normal' 'true'
$alice = '"C:\Users\Alice\AppData\Local\LeeChengMods\Raft\RMLLauncher.exe" %command%'
[IO.File]::WriteAllBytes($w.Other, (Bytes (New-Vdf "`n" 'ours' 'Other' $alice) $false))
$other0 = B $w.Other
$script:active = 12345678; Install-Rml $G $null
Uninstall-Rml $G $null
Check "4b: on a shared Steam folder, another Windows user's option (other account) is left alone; ours is removed" ((Same (B $w.Other) $other0) -and $null -eq (OptOf $w.Cfg) -and -not (Test-Path (Join-Path $w.User 'AppData\Local\LeeChengMods\Raft\RMLLauncher.exe')))

$w = E2E-World 'e7' 'normal' 'true'
$script:steamUp = $true; $script:procs = @([pscustomobject]@{ Id = 7; SessionId = $mySid; Path = (Join-Path $w.Steam 'steam.exe') }); $script:failRelaunch = $true
$script:active = 12345678
try { Install-Rml $G $null } catch { Write-Host "  (threw: $($_.Exception.Message))" }
$script:failRelaunch = $false
$rr = Rec $w
Check '4c: Steam relaunch fails: undo record still saved, only a warning, the player is told to start Steam' ($rr.steam.account -eq '12345678' -and $rr.steam.iniState -eq 'value' -and (Said) -match 'Start Steam yourself' -and (OptOf $w.Cfg) -ceq (Get-SteamLaunchValue $G))

# round 3. Steam closed (ActiveUser 0): the account is a guess from the shared loginusers.vdf, so only an exact match is ours
$alice = '"C:\Users\Alice\AppData\Local\LeeChengMods\Raft\RMLLauncher.exe" %command%'
$w = E2E-World 'e8' 'normal' 'true'
[IO.File]::WriteAllBytes($w.Cfg, (Bytes (New-Vdf "`n" 'ours' 'Other' $alice) $true))
$cfg0 = B $w.Cfg; $ini0 = B $w.Ini; $script:active = 0; $script:log.Clear()
Install-Rml $G $null
Check "5a: Steam closed, the guessed account holds another user's launcher option: left alone, not repointed, line to add shown" ((Same (B $w.Cfg) $cfg0) -and (Same (B $w.Ini) $ini0) -and -not (Rec $w).steam -and (Said).Contains((Get-SteamLaunchValue $G)))
$w = E2E-World 'e9' 'normal' 'true'
$env:MP_STEAMLAUNCH = '0'; Install-Rml $G $null; $env:MP_STEAMLAUNCH = '1'   # Bob installs, never uses the Steam step
[IO.File]::WriteAllBytes($w.Cfg, (Bytes (New-Vdf "`n" 'ours' 'Other' $alice) $true)); $cfg0 = B $w.Cfg; $script:active = 0
Uninstall-Rml $G $null
Check "5b: Steam closed, Bob never used the Steam step: uninstall leaves Alice's option alone and still removes his launcher" ((Same (B $w.Cfg) $cfg0) -and -not (Test-Path (Join-Path $w.User 'AppData\Local\LeeChengMods\Raft\RMLLauncher.exe')))

# config.ini stays as it is while our option remains
$w = E2E-World 'e10' 'normal' 'true'; $ini0 = B $w.Ini
$script:active = 12345678; Install-Rml $G $null
$iniSet = B $w.Ini; $cfgSet = B $w.Cfg
$env:MP_STEAMLAUNCH = '0'; Uninstall-Rml $G $null
Check '6: uninstall answered no: option stays, launcher and record stay, and config.ini keeps startGameFromSteam = False' ((Same (B $w.Cfg) $cfgSet) -and (Same (B $w.Ini) $iniSet) -and (Test-Path (Join-Path $w.User 'AppData\Local\LeeChengMods\Raft\RMLLauncher.exe')) -and (Rec $w).steam)
$env:MP_STEAMLAUNCH = '1'; Uninstall-Rml $G $null
Check '6: a later uninstall answered yes restores everything (config.ini back to its original)' ((Same (B $w.Ini) $ini0) -and $null -eq (OptOf $w.Cfg) -and -not (Rec $w))

# an unreadable account file: harmless for a user with no Steam record, blocking (with the full path) for one with a record
$w = E2E-World 'e11' 'normal' 'true'
$env:MP_STEAMLAUNCH = '0'; Install-Rml $G $null; $env:MP_STEAMLAUNCH = '1'
[IO.File]::WriteAllBytes($w.Other, [byte[]](0x22, 0xC3, 0x28, 0x22)); $script:log.Clear()
Uninstall-Rml $G $null
Check '7a: no Steam record: the unreadable file is warned about but the uninstall finishes' (-not (Test-Path (Join-Path $w.User 'AppData\Local\LeeChengMods\Raft\RMLLauncher.exe')) -and (Said) -match 'Not blocking')
$w = E2E-World 'e12' 'normal' 'true'; $script:active = 12345678; Install-Rml $G $null
[IO.File]::WriteAllBytes($w.Other, [byte[]](0x22, 0xC3, 0x28, 0x22)); $script:log.Clear()
Uninstall-Rml $G $null
Check '7b: with a Steam record: uninstall is blocked, prints the file path, and does not suggest clearing the option in Steam' ((Test-Path (Join-Path $w.User 'AppData\Local\LeeChengMods\Raft\RMLLauncher.exe')) -and (Said).Contains($w.Other) -and (Said) -notmatch 'clear Raft.s launch options in Steam' -and (Said) -notmatch 'clear the option by hand')
$script:active = 0
$script:onShutdown = $null; $script:procs = @(); $script:steamUp = $false; $script:active = 0; $script:started = @()
$env:MP_STEAMLAUNCH = $saved.Q

# stand-ins for the machine checks: Raft not running, launcher not running, Steam not running, Steam closes
function Assert-NotRunning($G) {}
function Test-ModdedRunning($G) { $false }
function Get-SteamProcs([string]$root) { @() }
$script:started = @()
function Start-Process { param($FilePath, $ArgumentList, $WorkingDirectory) $script:started += "$FilePath $ArgumentList" }

foreach ($case in @(@('value', 'normal', 'true'), @('added', 'normal', 'nokey'), @('created', 'noapp', 'none'), @('value', 'noapps', 'true'))) {
  $name = "$($case[0])-$($case[1])"
  $w = New-World ("w-" + $name) $case[1] $case[2]; Enter-World $w
  $cfg0 = [IO.File]::ReadAllBytes($w.Cfg); $oth0 = [IO.File]::ReadAllBytes($w.Other)
  $ini0 = if (Test-Path $w.Ini) { [IO.File]::ReadAllBytes($w.Ini) } else { $null }
  $env:MP_STEAMLAUNCH = '1'
  $st = Enable-SteamPlay $G $null
  $now = Read-TextFile $w.Cfg
  $f = Find-VdfPath (Get-VdfTokens $now.Text) $path
  Check "flow $name : launch option set for the most recent account only (path with space and accent)" ($st -and $st.account -eq '12345678' -and $f.Val -ge 0 -and (Get-VdfTokens $now.Text)[$f.Val].Val -ceq (Get-SteamLaunchValue $G) -and (Same ([IO.File]::ReadAllBytes($w.Other)) $oth0))
  Check "flow $name : BOM kept, a backup sits next to the file" ($now.Bom -and @(Get-ChildItem "$($w.Steam)\userdata\12345678\config" -Filter 'localconfig.vdf.lcm-backup-*').Count -eq 1 -and (Same ([IO.File]::ReadAllBytes((Get-ChildItem "$($w.Steam)\userdata\12345678\config" -Filter 'localconfig.vdf.lcm-backup-*')[0].FullName)) $cfg0))
  $it = Read-TextFile $w.Ini
  Check "flow $name : config.ini has startGameFromSteam = False, agreeWithTOS untouched, state '$($case[0])'" ($st.iniState -eq $case[0] -and $it.Text -match '(?m)^startGameFromSteam = False\r?$' -and ($case[2] -eq 'none' -or $it.Text -match '(?m)^agreeWithTOS = 1\r?$') -and ($case[2] -eq 'none' -or $it.Bom))
  Check "flow $name : Steam was not running, so it was not started" ($script:started.Count -eq 0)
  # run it again: no-op, record state is kept
  $st2 = Enable-SteamPlay $G $st
  Check "flow $name : second run changes nothing and keeps the restore info" ($st2.iniState -eq $st.iniState -and $st2.iniPrev -eq $st.iniPrev -and $st2.levels -eq $st.levels -and @(Get-ChildItem "$($w.Steam)\userdata\12345678\config" -Filter 'localconfig.vdf.lcm-backup-*').Count -eq 1)
  # uninstall
  $rec = [pscustomobject]@{ steam = $st }
  [void](Disable-SteamPlay $G $rec)
  $cfgBack = [IO.File]::ReadAllBytes($w.Cfg)
  Check "flow $name : uninstall gives localconfig.vdf back byte for byte" (Same $cfgBack $cfg0)
  if ($case[0] -eq 'created') { Check "flow $name : uninstall removes the config.ini it created" (-not (Test-Path $w.Ini)) }
  else { Check "flow $name : uninstall gives config.ini back byte for byte" (Same ([IO.File]::ReadAllBytes($w.Ini)) $ini0) }
}

# Steam won't close: nothing is changed, the manual line is shown
$w = New-World 'w-stuck' 'normal' 'true'; Enter-World $w
$cfg0 = [IO.File]::ReadAllBytes($w.Cfg); $ini0 = [IO.File]::ReadAllBytes($w.Ini)
function Stop-Steam([string]$root) { 'timeout' }
function Get-SteamProcs([string]$root) { @([pscustomobject]@{ Id = 1 }) }
$st = Enable-SteamPlay $G $null
Check "Steam won't close: nothing changed, nothing recorded, manual line shown" ($null -eq $st -and (Same ([IO.File]::ReadAllBytes($w.Cfg)) $cfg0) -and (Same ([IO.File]::ReadAllBytes($w.Ini)) $ini0) -and (($script:log -join "`n") -match 'Steam didn.t close') -and (($script:log -join "`n").Contains('RMLLauncher.exe" %command%')))
# Steam closes, was running: it is reopened afterwards
function Stop-Steam([string]$root) { 'closed' }
$script:started = @(); $script:log.Clear()
$st = Enable-SteamPlay $G $null
Check 'Steam was running: it is reopened after the change' ($st -and $script:started.Count -eq 1 -and $script:started[0] -like '*steam.exe*')
# uninstall, Steam won't close: warns clearly, the option is still there
function Stop-Steam([string]$root) { 'timeout' }
$cfgSet = [IO.File]::ReadAllBytes($w.Cfg); $script:log.Clear()
[void](Disable-SteamPlay $G ([pscustomobject]@{ steam = $st }))
$sayText = $script:log -join "`n"
Check 'uninstall with Steam stuck: option left, loud warning with the manual step' ((Same ([IO.File]::ReadAllBytes($w.Cfg)) $cfgSet) -and $sayText -match 'WARNING: the Steam launch option' -and $sayText -match 'Launch options')
# user says no at uninstall: same
$env:MP_STEAMLAUNCH = '0'; $script:log.Clear()
[void](Disable-SteamPlay $G ([pscustomobject]@{ steam = $st }))
Check 'uninstall, user declines: option left, warned' ((Same ([IO.File]::ReadAllBytes($w.Cfg)) $cfgSet) -and ($script:log -join "`n") -match 'WARNING')
# user says no at install: nothing happens
$w = New-World 'w-no' 'normal' 'true'; Enter-World $w; $env:MP_STEAMLAUNCH = '0'
$cfg0 = [IO.File]::ReadAllBytes($w.Cfg); $ini0 = [IO.File]::ReadAllBytes($w.Ini)
$st = Enable-SteamPlay $G $null
Check 'install, answer no: nothing changes' ($null -eq $st -and (Same ([IO.File]::ReadAllBytes($w.Cfg)) $cfg0) -and (Same ([IO.File]::ReadAllBytes($w.Ini)) $ini0) -and @(Get-ChildItem "$($w.Steam)\userdata\12345678\config" -Filter '*.lcm-*').Count -eq 0)
# Raft running: refused with the reason
$env:MP_STEAMLAUNCH = '1'; function Assert-NotRunning($G) { throw "Raft is running. Close it and run this again." }
$st = Enable-SteamPlay $G $null
Check 'Raft running: nothing changes, reason shown' ($null -eq $st -and (Same ([IO.File]::ReadAllBytes($w.Cfg)) $cfg0) -and ($script:log -join "`n") -match 'Raft is running')
function Assert-NotRunning($G) {}
# someone else's launch option: left alone, manual line shown, config.ini not touched
$w = New-World 'w-foreign' 'foreign' 'true'; Enter-World $w
function Stop-Steam([string]$root) { 'notrunning' }; function Get-SteamProcs([string]$root) { @() }
$cfg0 = [IO.File]::ReadAllBytes($w.Cfg); $ini0 = [IO.File]::ReadAllBytes($w.Ini)
$st = Enable-SteamPlay $G $null
Check 'foreign launch option: left alone, shown, config.ini untouched' ($null -eq $st -and (Same ([IO.File]::ReadAllBytes($w.Cfg)) $cfg0) -and (Same ([IO.File]::ReadAllBytes($w.Ini)) $ini0) -and ($script:log -join "`n") -match 'novid')
# uninstall never removes a foreign option
[void](Disable-SteamPlay $G ([pscustomobject]@{ steam = $null }))
Check 'uninstall leaves a foreign launch option alone' (Same ([IO.File]::ReadAllBytes($w.Cfg)) $cfg0)
# set-up-only menu choice (Setup-SteamPlay): launcher already installed, no download
function Write-Rec($w, $steam) {
  $d = Join-Path $w.User 'AppData\Local\LeeChengMods\Raft'
  $o = [pscustomobject]@{ game = 'Raft'; loader = 'rml'; launcherVersion = '2.8.15' }
  if ($steam) { $o | Add-Member -NotePropertyName steam -NotePropertyValue $steam }
  $o | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath (Join-Path $d '.install.json') -Encoding ASCII
}
function Bak($w) { @(Get-ChildItem "$($w.Steam)\userdata\12345678\config" -Filter 'localconfig.vdf.lcm-backup-*').Count }
$env:MP_STEAMLAUNCH = '1'
$w = New-World 'w-su-none' 'normal' 'true'; Enter-World $w   # no .install.json
$cfg0 = [IO.File]::ReadAllBytes($w.Cfg); $ini0 = [IO.File]::ReadAllBytes($w.Ini)
Setup-SteamPlay $G
Check 'set-up only, launcher not installed: says so, changes nothing' ((Same ([IO.File]::ReadAllBytes($w.Cfg)) $cfg0) -and (Same ([IO.File]::ReadAllBytes($w.Ini)) $ini0) -and ($script:log -join "`n") -match "isn.t installed")
$w = New-World 'w-su-ok' 'normal' 'true'; Enter-World $w; Write-Rec $w $null   # a 1.4.x record: no steam member
$cfg0 = [IO.File]::ReadAllBytes($w.Cfg); $oth0 = [IO.File]::ReadAllBytes($w.Other)
Check 'set-up only: not set yet is reported as not set' (-not (Test-SteamPlaySet $G))
Setup-SteamPlay $G
$rec = Read-RmlRecord $G
$now = Read-TextFile $w.Cfg; $f = Find-VdfPath (Get-VdfTokens $now.Text) $path
Check 'set-up only: option set, config.ini False, backup written, other account untouched, record keeps the restore info' ($f.Val -ge 0 -and (Get-VdfTokens $now.Text)[$f.Val].Val -ceq (Get-SteamLaunchValue $G) -and (Read-TextFile $w.Ini).Text -match '(?m)^startGameFromSteam = False\r?$' -and (Bak $w) -eq 1 -and (Same ([IO.File]::ReadAllBytes($w.Other)) $oth0) -and $rec.steam.account -eq '12345678' -and $rec.steam.iniState -eq 'value')
Check 'set-up only: Test-SteamPlaySet is now true' (Test-SteamPlaySet $G)
$cfg1 = [IO.File]::ReadAllBytes($w.Cfg); $ini1 = [IO.File]::ReadAllBytes($w.Ini); $script:log.Clear(); $script:started = @()
Setup-SteamPlay $G
Check 'set-up only, already set: says so, no new backup, files and Steam untouched' ((Same ([IO.File]::ReadAllBytes($w.Cfg)) $cfg1) -and (Same ([IO.File]::ReadAllBytes($w.Ini)) $ini1) -and (Bak $w) -eq 1 -and $script:started.Count -eq 0 -and ($script:log -join "`n") -match 'already starts modded')
# uninstall for an install that has no saved previous value (a 1.4.x record): removes our option, gives the file back
[void](Disable-SteamPlay $G ([pscustomobject]@{ game = 'Raft' }))
Check 'uninstall, 1.4.x install with no saved value: our option removed, localconfig.vdf back byte for byte' (Same ([IO.File]::ReadAllBytes($w.Cfg)) $cfg0)
# only if it is ours
$w = New-World 'w-su-foreign' 'foreign' 'true'; Enter-World $w; Write-Rec $w $null
$cfg0 = [IO.File]::ReadAllBytes($w.Cfg); $ini0 = [IO.File]::ReadAllBytes($w.Ini); $script:log.Clear()
Setup-SteamPlay $G
$t = $script:log -join "`n"
Check "set-up only, player's own launch option: left alone, their line and the line to add shown, nothing written" ((Same ([IO.File]::ReadAllBytes($w.Cfg)) $cfg0) -and (Same ([IO.File]::ReadAllBytes($w.Ini)) $ini0) -and (Bak $w) -eq 0 -and $t -match 'novid' -and $t.Contains((Get-SteamLaunchValue $G)))
Check 'foreign option: Test-SteamPlaySet is false' (-not (Test-SteamPlaySet $G))
[void](Disable-SteamPlay $G ([pscustomobject]@{ game = 'Raft' }))
Check '1.4.x uninstall leaves a player-owned option alone' (Same ([IO.File]::ReadAllBytes($w.Cfg)) $cfg0)
# account choice
$w = New-World 'w-acct' 'normal' 'none'
Check 'account: signed-in user wins when its folder exists' ((Get-SteamAccount $w.Steam 111) -eq '111')
Check 'account: otherwise loginusers MostRecent, converted to an account id' ((Get-SteamAccount $w.Steam 0) -eq '12345678')
Remove-Item "$($w.Steam)\config\loginusers.vdf"
Check 'account: two accounts and no hint: refuses to guess' ($null -eq (Get-SteamAccount $w.Steam 0))
Remove-Item "$($w.Steam)\userdata\111" -Recurse -Force
Check 'account: a single account is used' ((Get-SteamAccount $w.Steam 0) -eq '12345678')

$env:APPDATA = $saved.A; $env:LOCALAPPDATA = $saved.L; $env:MP_STEAMROOT = $saved.R; $env:MP_STEAMLAUNCH = $saved.Q
Remove-Item $Work -Recurse -Force -ErrorAction SilentlyContinue
Write-Host ""
Write-Host "$script:pass passed, $script:fail failed" -ForegroundColor $(if ($script:fail) { 'Red' } else { 'Green' })
exit $(if ($script:fail) { 1 } else { 0 })
