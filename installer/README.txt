Lee Cheng Mod Manager: co-op mods for CRACK and How to Fish, plus Raft Mod Loader for Raft. You don't need a mod manager.

1. Close the game.
2. Unzip this folder anywhere, then double-click LeeChengMods.bat.
   If Windows says "Windows protected your PC", click More info > Run anyway.
3. Pick the game, then 1 to install. It finds the game through Steam and downloads BepInEx 5.4.2305 and the game's mods. It checks every download's SHA-256 against a pinned value:
     CRACK       - More Players 0.5.2 (khovanet, thunderstore.io) + More Players Incremental Fix 0.1.0 (GitHub). 8-player crews.
     How to Fish - More Players 0.1.1 (Kalamies, thunderstore.io). Up to 32 players.
     Raft        - Raft Mod Loader launcher 2.8.15 (raftmodding.com). Needed to join the Raft Dedicated Server.
                   Installs to %LOCALAPPDATA%\LeeChengMods\Raft and adds a "Raft (modded)" Start Menu shortcut;
                   start Raft from that shortcut. The launcher downloads RML itself. No Disable/Enable for Raft.
                   After installing it asks "Make Steam's Play button start modded Raft?". Only on a yes: Steam closes,
                   Raft's Steam launch option is set so Play opens the launcher (click Play there once), and RML's
                   startGameFromSteam is set to False. Uninstall undoes both, with the same Steam close-and-reopen.
                   If Steam won't close, nothing is changed and the line to set by hand is shown.
                   Already installed (also by an older version)? Run the installer again, pick Raft and choose
                   "Set up Steam's Play button": no download, nothing reinstalled; it says so if it is already set.
4. Launch the game from Steam as usual (Raft: use the "Raft (modded)" shortcut, or Steam's Play button if you said yes).

Run the same file again to:
  2 = Disable (play vanilla)
  3 = Enable
  4 = Uninstall (removes the mods; removes BepInEx too if this tool installed it)

Everyone in the lobby needs the same mod versions. It needs internet for the install, and runs on Windows 10/11 only.
It checks for a newer version of itself when it starts, and asks before updating.
CRACK mod by khovanet: https://thunderstore.io/c/crack/p/khovanet/More_Players/
How to Fish mod by Kalamies: https://thunderstore.io/c/how-to-fish/p/Kalamies/MorePlayers/
Installer and Incremental Fix: https://github.com/CodyLee117/LeeChengMods
