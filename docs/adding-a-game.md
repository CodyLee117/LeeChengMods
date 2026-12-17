# Adding a game

A game is one entry in the `$Games` table at the top of `installer/LeeChengMods.bat`. It needs no other code: the game picker, Steam lookup, install, disable/enable and uninstall all read that entry.

## Does the game fit?

The installer only handles games that fit these limits:

- **Unity Mono, 64-bit Windows** (for the default `bepinex` loader). It installs the BepInEx 5 x64 pack (`winhttp.dll` doorstop). An IL2CPP game (one with `GameAssembly.dll` in the game folder) needs BepInEx 6, which the installer does not support yet; it would be a new `Loader` value (see Loader types).
- **On Steam.** The installer finds the game through its Steam app id. If that fails, it asks for the folder.
- **Mods ship as a zip at a stable URL.** Pin an exact version, never "latest". Thunderstore's `/package/download/<team>/<name>/<version>/` URLs and GitHub release assets both work.

## The entry

```powershell
mygame = @{                      # key: lowercase letters only; also the CLI name (LeeChengMods.bat install mygame)
  Title = 'My Game'              # shown in the picker and messages
  AppId = '1234560'              # Steam app id (store URL / steamdb)
  Exe   = 'MyGame.exe'           # must sit in the install folder or one folder below it
  Mods  = @(
    @{ Name='Some Mod 1.2.3'; Ver='1.2.3'; Url='https://thunderstore.io/package/download/Team/SomeMod/1.2.3/';
       Sha='<sha256 of that exact zip, lowercase>';
       Src='plugins'             # folder inside the zip to copy from ('' = zip root)
       Files=@('*')              # what to copy from Src
       Extra=@('manifest.json','README.md')   # files from the zip root to keep alongside it
       Dir='Team-SomeMod'        # its folder under BepInEx\plugins
       Clean=$true }             # wipe Dir before copying (false only if the mod keeps user files there)
  )
  Cfg   = @('team.somemod.cfg')  # BepInEx\config files that Uninstall removes
  Notes = @('Shown after install: player cap, everyone needs the same version, etc.')
}
```

Get the hash with `curl -sL <Url> | sha256sum`. Open the zip to check `Src` and `Files`. Thunderstore zips vary: some keep their DLLs under `plugins/`, others at the root.

## Checklist

1. Add the entry. Bump `$Version` (minor for a new game) and run `scripts/sync-legacy.sh`.
2. Add the game to the table in `README.md` and the list in `installer/README.txt`.
3. Test on Windows against a scratch copy of the game folder, never the real install. Copy the folder (the exe is enough for install and uninstall), then run:
   `set MP_GAME=C:\scratch\MyGame&& set MP_NOUPDATE=1&& LeeChengMods.bat install mygame`
   Repeat with `disable`, `enable` and `uninstall`. Uninstall must leave the folder exactly as it was.
4. Do one real launch on the actual install, confirming that `BepInEx\LogOutput.log` shows the mod loaded, and one real lobby if the mod is multiplayer.
5. Release it (`docs/releasing.md`).

## Loader types

An entry's optional `Loader` field picks how the game is modded. Absent means `'bepinex'`, which is everything above.

- **`bepinex`** (default): BepInEx 5 plus `Mods`, written into the game folder. Disable/Enable flip `doorstop_config.ini`.
- **`rml`** (Raft Mod Loader): the game folder is never touched. The entry has no `Mods`/`Cfg`; instead `Launcher` (`Name`, `Ver`, `Url`, pinned `Sha`, `Raw=$true` for a bare exe rather than a zip, `File` name) is downloaded through the same hash check into `%LOCALAPPDATA%\LeeChengMods\<Title>\`, with a "<Title> (modded)" Start Menu shortcut and an `.install.json` record. The launcher fetches the current RML itself, so RML can't be pinned. `Server` (optional) is shown after install for connection details. Uninstall removes only the exe, shortcut and record (and the folder if it is then empty); Disable/Enable print a message and do nothing. Test with `LOCALAPPDATA` and `APPDATA` set to a scratch folder and `MP_NORUN=1` so the launcher is not started.

  After a Raft install the installer asks "Make Steam's Play button start modded Raft?" and does nothing on a no. On a yes (`MP_STEAMLAUNCH=1` answers yes, `0` no, for scripts) it sets the app's `LaunchOptions` to `"<launcher exe>" %command%` and RML's `startGameFromSteam = False` in `%APPDATA%\RaftModLoader\config.ini` (with `True`, the launcher's Play runs `steam://run/<id>`, which Steam refuses with the option set). The option lives in `<Steam>\userdata\<account>\config\localconfig.vdf`, which Steam rewrites on exit, so the installer closes Steam gracefully (`steam.exe -shutdown`, never a kill; if it won't close, nothing changes and the line to set by hand is shown), walks the VDF by path (the app id appears elsewhere in the file), backs the file up next to itself, writes it atomically with its encoding and line endings kept, and reopens Steam only if it was running. The account is the signed-in one (`ActiveProcess\ActiveUser`, read before Steam closes), else `loginusers.vdf` `MostRecent`. A launch option that isn't ours is left alone. The previous `startGameFromSteam` value is kept in `.install.json`; Uninstall removes our option (same prompt and flow) and restores the setting. A leftover option pointing at a deleted exe would stop Raft starting, so if Steam can't be closed Uninstall says so and shows how to clear it. `MP_STEAMROOT` overrides the registry Steam path for tests. The Raft menu also shows "5) Set up Steam's Play button" (action `steam`) only when the launcher is already installed, including by 1.4.x: it runs the same step with no download or reinstall, and says so (changing nothing) if the option and `startGameFromSteam = False` are already set. The offline tests are `tests/steam-launch.tests.ps1` (Windows PowerShell 5.1, synthetic fixtures only, about 5 seconds).

A new loader is a new `Loader` value with its own Install/Uninstall branch in the .bat, selected through `Get-Loader`.

## Later, if the list grows

Keep the table in the .bat while it stays readable. Every copy updates itself, so a new game reaches everyone on its next run. Consider moving the table to a `games.json` fetched at startup only once there are about 10 games, or once games need different loaders.
