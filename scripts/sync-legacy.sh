#!/usr/bin/env bash
# Old installer copies update themselves from these two paths, so each must stay a byte copy of
# installer/LeeChengMods.bat. Run after every edit to it; CI fails if they drift.
set -euo pipefail
cd "$(dirname "$0")/../installer"
for f in MorePlayers-Setup.bat CRACK-MorePlayers-Setup.bat; do cp LeeChengMods.bat "$f"; done
echo "legacy copies synced"
