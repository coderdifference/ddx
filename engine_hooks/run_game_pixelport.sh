#!/usr/bin/env bash
# Launch the Windows Darkest Dungeon installed in a PixelPort prefix, with ddx.dll injected (ddxlaunch.exe), using
# PixelPort's own Wine runtime. The counterpart of run_game_windows.sh (CrossOver) for PixelPort installs.
#   PIXELPORT_DATA  PixelPort's GameData folder (default ~/Library/Application Support/PixelPort/GameData)
#   PP_RUNTIME      the Wine runtime under runtimes/ (default mgp-wine: the one that owns the free-steam prefix)
#   PP_PREFIX       the prefix under prefixes/ (default free-steam: Windows Steam and the game live there)
#   DD_WIN_GAME     the game folder, Windows path (default C:\Program Files (x86)\Steam\steamapps\common\DarkestDungeon)
#   DD_INTRO=1      keep the intro videos (default: skipped)
#   DD_NO_STEAM=1   don't start the prefix's Windows Steam first (the game then runs without Steam features)
#   DD_LOG          Wine's output (default: GameData/logs/ddx-darkest-dungeon.log; "-" for the terminal)
#   DD_DRY_RUN=1    check the setup and print the command without starting anything
#   WINEDLLOVERRIDES, WINEDEBUG and the other Wine variables pass through.
# Extra arguments are passed to the game.
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"

PIXELPORT_DATA="${PIXELPORT_DATA:-$HOME/Library/Application Support/PixelPort/GameData}"
PP_RUNTIME="${PP_RUNTIME:-mgp-wine}"
PP_PREFIX="${PP_PREFIX:-free-steam}"
RUNTIME="$PIXELPORT_DATA/runtimes/$PP_RUNTIME"
WINE="$RUNTIME/bin/wine"
export WINEPREFIX="$PIXELPORT_DATA/prefixes/$PP_PREFIX"
DD_WIN_GAME="${DD_WIN_GAME:-C:\\Program Files (x86)\\Steam\\steamapps\\common\\DarkestDungeon}"
STEAM_WIN='C:\Program Files (x86)\Steam\steam.exe'

[[ -x "$WINE" ]] || { echo "PixelPort's wine not found: $WINE (set PIXELPORT_DATA / PP_RUNTIME)" >&2; exit 1; }
[[ -d "$WINEPREFIX/drive_c" ]] || { echo "prefix not found: $WINEPREFIX (set PP_PREFIX)" >&2; exit 1; }

# The game folder on the Mac side (drive_c only), to check the executable before starting anything
game_unix=""
if [[ "$DD_WIN_GAME" =~ ^[Cc]:\\(.*)$ ]]; then
  game_unix="$WINEPREFIX/drive_c/$(printf '%s' "${BASH_REMATCH[1]}" | tr '\\' '/')"
fi
exe="$game_unix/_windows/win64/Darkest.exe"
if [[ -n "$game_unix" ]]; then
  [[ -f "$exe" ]] || { echo "Darkest.exe not found: $exe (set DD_WIN_GAME)" >&2; exit 1; }
  # The PE header's TimeDateStamp against the build syms_win.c knows (else every hook stays off)
  pe=$(od -An -tu4 -j 0x3c -N 4 "$exe" | tr -d ' ')
  stamp=$(printf '0x%08x' "$(od -An -tu4 -j $((pe + 8)) -N 4 "$exe" | tr -d ' ')")
  known=$(sed -n 's/^const uint32_t g_win_timestamp = \(0x[0-9a-fA-F]*\);.*/\1/p' "$HERE/src/syms_win.c")
  if [[ -n "$known" && "$stamp" != "$(printf '0x%08x' "$known")" ]]; then
    echo "warning: Darkest.exe build $stamp is not the one ddx knows ($known): the hooks will stay off" >&2
  fi
fi

[[ -f "$HERE/build/win/ddx.dll" && -f "$HERE/build/win/ddxlaunch.exe" ]] || "$HERE/build_windows.sh"

# The runtime's libraries, DXMT / MoltenVK and GStreamer, as PixelPort sets them for its launches
export WINEDLLPATH="$RUNTIME/lib/wine"
export DYLD_FALLBACK_LIBRARY_PATH="$RUNTIME/lib/wine/x86_64-unix:$RUNTIME/lib:/usr/lib"
export VK_DRIVER_FILES="$RUNTIME/share/vulkan/icd.d/MoltenVK_icd.json"
export GST_PLUGIN_PATH="$RUNTIME/lib/gstreamer-1.0" GST_PLUGIN_PATH_1_0="$RUNTIME/lib/gstreamer-1.0"
export GST_PLUGIN_SYSTEM_PATH="" GST_PLUGIN_SYSTEM_PATH_1_0="" GST_REGISTRY_FORK=no
[[ -f "$PIXELPORT_DATA/dxmt-managed.conf" ]] && export DXMT_CONFIG_FILE="$PIXELPORT_DATA/dxmt-managed.conf"
export WINEMSYNC="${WINEMSYNC:-0}" WINEESYNC="${WINEESYNC:-0}" ROSETTA_ADVERTISE_AVX=1
export SteamAppId=262060 SteamGameId=262060

if [[ "${DD_DRY_RUN:-0}" == 1 ]]; then
  echo "game build ${stamp:-unknown}, prefix $WINEPREFIX, runtime $RUNTIME"
  echo "would run: $WINE $HERE/build/win/ddxlaunch.exe --game \"$DD_WIN_GAME\" $*"
  exit 0
fi

log="${DD_LOG:-$PIXELPORT_DATA/logs/ddx-darkest-dungeon.log}"
run() {
  if [[ "$log" == "-" ]]; then "$@"; else "$@" >>"$log" 2>&1; fi
}
[[ "$log" == "-" ]] || { mkdir -p "$(dirname "$log")"; : >"$log"; }

# Windows Steam inside the prefix (the game's SteamAPI talks to it); started once, left running
if [[ "${DD_NO_STEAM:-0}" != 1 ]] && ! pgrep -f 'Steam\\steam\.exe' >/dev/null; then
  echo "Starting Steam in the $PP_PREFIX prefix..."
  run "$WINE" "$STEAM_WIN" -silent &
  for _ in $(seq 1 60); do
    pgrep -f 'steamwebhelper\.exe' >/dev/null && break
    sleep 1
  done
  sleep 5
fi

args=(--game "$DD_WIN_GAME")
[[ "${DD_INTRO:-0}" == 1 ]] || args+=(-skipfeflowintro -disablevideo)

echo "Launching Darkest Dungeon (${stamp:-unknown build}) in $WINEPREFIX with ddx.dll injected..."
echo "  $WINE $HERE/build/win/ddxlaunch.exe ${args[*]} $*"
[[ "$log" == "-" ]] || echo "  wine output: $log (ddx.log is written next to the game's app.log)"
[[ -n "$game_unix" ]] && cd "$game_unix"
run "$WINE" "$HERE/build/win/ddxlaunch.exe" "${args[@]}" "$@"
