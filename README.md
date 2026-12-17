# Lee Cheng Mods

**Lee Cheng Mod Manager** is a one-file Windows installer for co-op game mods. You don't need a mod manager. It finds the game through Steam, downloads BepInEx 5 and the game's mods at pinned versions (Raft is different: it gets the Raft Mod Loader launcher), checks every download's SHA-256 against a pinned value, and can install, disable, enable or uninstall them.

## Get it

1. Download **LeeChengMods.zip** from the [latest release](https://github.com/CodyLee117/LeeChengMods/releases/latest) and unzip it anywhere.
2. Close the game, then double-click **LeeChengMods.bat**. If Windows says "Windows protected your PC", click More info > Run anyway.
3. Pick the game, then **1** to install. Launch the game from Steam as usual.

Raft installs a "Raft (modded)" Start Menu shortcut instead of touching the game folder; start Raft from it. After installing it can also, only if you say yes, make Steam's Play button open the launcher (Steam closes and reopens; you still click Play once in the launcher). Disable/Enable don't apply to Raft; Uninstall removes the launcher, shortcut and, with the same Steam close-and-reopen, that Steam setting.

Run it again to disable (play vanilla), re-enable or uninstall. Everyone in a lobby needs the same mod versions.

## Games

| Game | Mods | Players |
|------|------|---------|
| CRACK | [More Players](https://thunderstore.io/c/crack/p/khovanet/More_Players/) 0.5.2 (khovanet) + More Players Incremental Fix 0.1.0 (this repo) | 8 |
| How to Fish | [MorePlayers](https://thunderstore.io/c/how-to-fish/p/Kalamies/MorePlayers/) 0.1.1 (Kalamies) | up to 32 |
| Raft | [Raft Mod Loader](https://www.raftmodding.com/) launcher 2.8.15 (RML itself is fetched by the launcher, not pinned). Needed to join the Raft Dedicated Server | n/a |

Adding a game: [docs/adding-a-game.md](docs/adding-a-game.md).

## Updates

At startup the installer checks `https://leechengmods.cocolee.co/setup.bat`, a redirect to `installer/LeeChengMods.bat` on `main`. If that link fails, it checks the GitHub raw URL directly. It asks before updating and keeps your filename. Because of the redirect, the repo can move without breaking anyone's copy.

`installer/MorePlayers-Setup.bat` and `installer/CRACK-MorePlayers-Setup.bat` are byte copies kept for copies older than 1.3. Run `scripts/sync-legacy.sh` after every edit; CI fails if they drift. The previous repo, `crack-moreplayers-incrementalfix`, is archived at 1.2.1 so its copies still update. **Never delete it.**

## Repo

- `installer/`: the installer and the README that ships in the zip
- `MorePlayersIncrementalFix/`: the CRACK plugin's source and its [README](MorePlayersIncrementalFix/README.md)
- `docs/`: how to add a game, and how to release
