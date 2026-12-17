# Releasing the installer

1. Edit `installer/LeeChengMods.bat`, bump `$Version`, run `scripts/sync-legacy.sh`. If you touched the Steam launch-option code, run `tests/steam-launch.tests.ps1` under Windows PowerShell 5.1 first.
2. Commit and push to `main`. Pushing to main **is** the update: every copy offers it on its next run (GitHub's raw cache can take about 5 minutes).
3. Release it: zip `installer/LeeChengMods.bat` + `installer/README.txt` as **LeeChengMods.zip**, then
   `gh release create installer-vX.Y.Z LeeChengMods.zip --title "Lee Cheng Mod Manager X.Y.Z" --notes "..."`.

The update link `leechengmods.cocolee.co/setup.bat` is a Cloudflare redirect rule on the cocolee.co zone, pointing at `installer/LeeChengMods.bat` on `main`. Change it only if the repo or the file moves.
