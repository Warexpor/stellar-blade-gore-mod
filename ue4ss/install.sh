#!/usr/bin/env bash
# Install UE4SS (Stellar Blade build) + the Stellar Blade Gore Mod script + the SBSlice native helper (gore).
#   ./ue4ss/install.sh            install
#   ./ue4ss/install.sh --uninstall       this mod only (UE4SS and other mods stay)
#   ./ue4ss/install.sh --uninstall-all   UE4SS too
# Steam launch option needed: WINEDLLOVERRIDES="dwmapi=n,b" ... %command%
set -euo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
GAME=${SB_GAME:-$HOME/.local/share/Steam/steamapps/common/StellarBlade}
BIN=$GAME/SB/Binaries/Win64
URL=https://github.com/Chrisr0/RE-UE4SS/releases/download/3.1.0-6/UE4SS_v3.1.0-6.zip
SHA=7c221c66f84ace0cfbb83130197572c455066a513fe315f3797b1da7f965931c
CACHE=${SB_CACHE:-$ROOT/.cache}/ue4ss
MODS=$BIN/ue4ss/Mods
NEW=$MODS/StellarBladeGore
OLDS=("$MODS/EveRagdollProbe" "$MODS/Severed") # the script's earlier names

[[ -f $BIN/SB-Win64-Shipping.exe ]] || { echo "game not found at $GAME (set SB_GAME)"; exit 1; }

# Check scripts on installation; uninstall does not need the Lua compiler.
if [[ ${1:-} != --uninstall* ]]; then
  bash "$ROOT/ue4ss/check_scripts.sh"
fi

if [[ ${1:-} == --uninstall ]]; then
  # only ours: UE4SS and other mods stay (--uninstall-all removes UE4SS too)
  rm -rf "$NEW" "$MODS/SBSlice" "${OLDS[@]}" && echo "removed StellarBladeGore and SBSlice from $MODS"
  [[ -f $MODS/mods.txt ]] && sed -i -E '/^\s*(SBSlice|StellarBladeGore)\s*:/d' "$MODS/mods.txt"
  rm -fv "$GAME/SB/Content/Paks/~mods/ZZ_StellarBladeGore_P."* "$GAME/SB/Content/Paks/~mods/ZZ_StellarBladeGore_Face_P."*
  exit 0
fi
if [[ ${1:-} == --uninstall-all ]]; then
  rm -fv "$BIN/dwmapi.dll"
  rm -rf "$BIN/ue4ss" && echo "removed $BIN/ue4ss"
  exit 0
fi

mkdir -p "$CACHE"
ZIP=$CACHE/UE4SS_v3.1.0-6.zip
[[ -f $ZIP ]] || curl -sSL "$URL" -o "$ZIP"
echo "$SHA  $ZIP" | sha256sum -c --quiet
rm -rf "$CACHE/x"; unzip -q "$ZIP" -d "$CACHE/x"
SRC=$CACHE/x/UE4SS_v3.1.0-6

if [[ ! -d $BIN/ue4ss ]]; then
  cp "$SRC/dwmapi.dll" "$BIN/"
  cp -r "$SRC/ue4ss" "$BIN/"
  # The pinned archive enables a signature that can crash UE4SS at launch.
  sig="$BIN/ue4ss/UE4SS_Signatures"
  if [[ -f $sig/FText_Constructor.lua ]]; then
    mv "$sig/FText_Constructor.lua" "$sig/dFText_Constructor.lua"
    echo "disabled UE4SS FText constructor signature for a fresh install"
  fi
elif [[ -f $BIN/ue4ss/UE4SS_Signatures/FText_Constructor.lua ]]; then
  echo "WARNING: existing UE4SS has FText_Constructor.lua enabled; it can close the game at launch."
  echo "Rename it to dFText_Constructor.lua after checking other mods that use UE4SS."
fi
# UE4SS 3.1.0-6 frees native hook data immediately when the bundled console mod unregisters
# its own ClientRestart callback. Only patch the exact stock script and keep a backup.
python3 "$ROOT/ue4ss/patch_console_hook.py" \
  "$MODS/ConsoleEnablerMod/Scripts/main.lua" "$SRC/ue4ss/Mods/ConsoleEnablerMod/Scripts/main.lua"
# Keep the current mod's logs in place, without rewriting them. Preserve the schema marker from earlier names.
KEEP=$(mktemp -d)
for d in "${OLDS[@]}" "$NEW"; do
  [[ -f $d/usmap.done ]] && cp "$d/usmap.done" "$KEEP/"
done
# the player's settings.lua and the in-game menu's menu.lua stay as they left them (main.lua makes settings.lua
# from settings.default.lua when there's none)
for f in settings.lua menu.lua; do [[ -f $NEW/Scripts/$f ]] && cp "$NEW/Scripts/$f" "$KEEP/$f"; done
rm -rf "${OLDS[@]}"
if [[ -d $NEW ]]; then
  find "$NEW" -mindepth 1 -maxdepth 1 ! -name stellarbladegore.log ! -name stellarbladegore.log.old -exec rm -rf -- {} +
fi
mkdir -p "$NEW/Scripts"
for script in "$ROOT/ue4ss/StellarBladeGore/Scripts"/*.lua; do
  case ${script##*/} in settings.lua|menu.lua) continue ;; esac
  cp "$script" "$NEW/Scripts/"
done
for f in settings.lua menu.lua; do [[ -f $KEEP/$f ]] && mv "$KEEP/$f" "$NEW/Scripts/$f"; done
cp "$KEEP"/* "$NEW/" 2>/dev/null || true
rm -rf "$KEEP"
touch "$NEW/enabled.txt"
# sbslice.dll makes the gore cuts and unpins the mesh on respawn (see native/sbslice); UE4SS loads it as a C++ mod
"$ROOT/native/sbslice/build.sh" "$CACHE/sbslice" >/dev/null
rm -rf "$MODS/SBSlice"
mkdir -p "$MODS/SBSlice/dlls"
cp "$CACHE/sbslice/main.dll" "$MODS/SBSlice/dlls/main.dll"
# 0.9.0 procedural anatomy atlas (commented out for 0.8.2):
# [[ -f $ROOT/native/sbslice/anatomy_vol.bin ]] && cp "$ROOT/native/sbslice/anatomy_vol.bin" "$MODS/SBSlice/dlls/anatomy_vol.bin"
touch "$MODS/SBSlice/enabled.txt"
# mods.txt: ours out (enabled.txt turns them on, as the release zip does), every other mod's line kept as it is,
# Keybinds last (UE4SS wants it there)
python3 - "$MODS/mods.txt" <<'PY'
import os, re, sys
p = sys.argv[1]
lines = open(p).read().splitlines() if os.path.exists(p) else []
ours = ("SBSlice", "StellarBladeGore", "Keybinds")
keep = [l for l in lines if re.split(r"\s*:", l.strip(), maxsplit=1)[0] not in ours
        and not l.strip().startswith("; Built-in keybinds")]
while keep and not keep[-1].strip():
    keep.pop()
out = keep + ([""] if keep else []) + ["; Built-in keybinds, do not move up!", "Keybinds : 1"]
open(p, "w").write("\n".join(out) + "\n")
PY
echo "installed UE4SS + StellarBladeGore into $BIN"
echo "log: $NEW/stellarbladegore.log (and $BIN/ue4ss/UE4SS.log)"
