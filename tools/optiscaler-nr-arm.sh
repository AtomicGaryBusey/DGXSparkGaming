#!/usr/bin/env bash
# optiscaler-nr-arm.sh — put the OptiScaler + DLSS 5 NR test rig into a game, and take ALL of it out.
#
# WHY THIS EXISTS
#   The rig is eleven files plus registry overrides, placed by hand on 2026-09-07 from a table in
#   docs/dgx/DLSS5.md. Three things went wrong with doing it by hand:
#     * a leftover injected DLL silently rides along in every later run of that title (the
#       "Clean up after every experiment" table exists because that happened);
#     * the dll-mode build needs Microsoft's genuine CRT beside the exe, and Wine falls back to
#       its builtin without saying so when one file is missing (three wrong diagnoses);
#     * nobody could say afterwards exactly which build and which model a run had used.
#   So: one command arms, one disarms, and both are driven by a manifest of what was placed.
#   `status` prints hashes, so a result can name the build it ran.
#
# Usage:
#   tools/optiscaler-nr-arm.sh status <appid> <exe-dir>
#   tools/optiscaler-nr-arm.sh arm    <appid> <exe-dir>     # exe-dir = the folder holding the game exe
#   tools/optiscaler-nr-arm.sh disarm <appid> <exe-dir>
#   DRY_RUN=1 ... arm|disarm                                  # print, change nothing
#
#   e.g.  tools/optiscaler-nr-arm.sh arm 1091500 "$STEAM/steamapps/common/Cyberpunk 2077/bin/x64"
#
# WHAT IT REFUSES TO DO
#   * arm while the game or its prefix's wineserver is running;
#   * overwrite any file it did not place (a game that ships its own winmm.dll, an existing
#     OptiScaler.ini, somebody else's nvngx_dlssnr.dll);
#   * arm without the NR model. The model (nvngx_dlssnr.dll) is NVIDIA's, ships only inside games
#     you own, and is never copied by this script: it is SYMLINKED from NR_MODEL. This repository
#     does not contain it and must not.
#
# It does not launch anything. Launch with tools/game-run.sh, as always.
set -uo pipefail
ACT="${1:-}"; APPID="${2:-}"; DIR="${3:-}"
[ -n "$ACT" ] && [ -n "$APPID" ] && [ -n "$DIR" ] || { sed -n '/^# Usage:/,/^$/p' "$0" | sed 's/^# \{0,1\}//'; exit 2; }
STEAM="${STEAM:-$HOME/.local/share/Steam}"
PKG="${PKG:-$HOME/dgx-gaming-work/optiscaler-build/package}"
NR_MODEL="${NR_MODEL:-$HOME/dgx-gaming-work/dlss5-reference/nba2k27-streamline/nvngx_dlssnr.dll}"
CRT_DIR="${CRT_DIR:-$(find "$HOME/dgx-gaming-work/vcredist/crt" -type d -path '*x64/Microsoft.VC143.CRT' 2>/dev/null | head -1)}"
PROXY="${PROXY:-winmm}"                       # the name OptiScaler takes; see docs/dgx/DLSS5.md
PFX="$STEAM/steamapps/compatdata/$APPID/pfx"
WINE="${WINE:-$STEAM/steamapps/common/Proton - Experimental/files/bin/wine}"
MAN="$DIR/.optiscaler-nr-manifest"
CRT_NAMES=(msvcp140 msvcp140_1 msvcp140_2 msvcp140_atomic_wait msvcp140_codecvt_ids vcruntime140 vcruntime140_1 concrt140)
DRY="${DRY_RUN:-0}"
say() { echo "  $*"; }
run() { if [ "$DRY" = 1 ]; then echo "  [dry] $*"; else "$@"; fi; }
sha() { sha256sum "$1" 2>/dev/null | cut -c1-16; }
[ -d "$DIR" ] || { echo "!! no such directory: $DIR"; exit 1; }

busy() {
  # Any process whose working directory is the game directory (Wine starts the game there).
  # No `pgrep -f`: it matches this script's own command line.
  local p
  for p in /proc/[0-9]*; do
    [ "$(readlink "$p/cwd" 2>/dev/null)" = "$DIR" ] && [ "$p" != "/proc/$$" ] \
      && [ "$(tr -d '\0' < "$p/comm" 2>/dev/null)" != "bash" ] && { echo "${p#/proc/}"; return 0; }
  done
  return 1
}

status() {
  echo "rig files in: $DIR"
  local f
  for f in "$PROXY.dll" nvngx.dll_dlssnr.dll nvngx_dlssnr.dll OptiScaler.ini OptiScaler.log; do
    if [ -L "$DIR/$f" ]; then say "$f -> $(readlink "$DIR/$f")  sha256 $(sha "$DIR/$f")…"
    elif [ -e "$DIR/$f" ]; then say "$f  $(stat -c%s "$DIR/$f") bytes  sha256 $(sha "$DIR/$f")…"
    else say "$f  (absent)"; fi
  done
  local n=0; for f in "${CRT_NAMES[@]}"; do [ -e "$DIR/$f.dll" ] && n=$((n+1)); done
  say "Microsoft CRT DLLs present: $n of ${#CRT_NAMES[@]}"
  say "manifest: $([ -f "$MAN" ] && echo "$(wc -l < "$MAN") entries" || echo none — nothing here was placed by this tool)"
  echo "build on offer: $PKG"
  say "OptiScaler.dll  $([ -f "$PKG/OptiScaler.dll" ] && echo "sha256 $(sha "$PKG/OptiScaler.dll")…" || echo MISSING — run tools/build-optiscaler-nr.sh)"
  say "NR model        $([ -f "$NR_MODEL" ] && echo "sha256 $(sha "$NR_MODEL")…" || echo "MISSING at $NR_MODEL")"
  if [ -f "$PFX/user.reg" ]; then
    say "prefix overrides naming $PROXY: $(grep -c "^\"$PROXY\"=" "$PFX/user.reg") line(s) in user.reg"
  else say "prefix: none at $PFX (launch the game once first)"; fi
}

place() { # place <src> <name> <cp|ln>
  local src="$1" dst="$DIR/$2"
  if [ -e "$dst" ] || [ -L "$dst" ]; then
    grep -qxF "$2" "$MAN" 2>/dev/null || { echo "!! $2 already exists and this tool did not place it. Refusing."; return 1; }
  fi
  if [ "$3" = ln ]; then run ln -sfn "$src" "$dst"; else run cp -f "$src" "$dst"; fi || return 1
  [ "$DRY" = 1 ] || { grep -qxF "$2" "$MAN" 2>/dev/null || echo "$2" >> "$MAN"; }
  say "+ $2"
}

reg() { # reg add|delete <name>
  local key='HKCU\Software\Wine\DllOverrides'
  if [ "$1" = add ]; then run env WINEPREFIX="$PFX" WINEDEBUG=-all "$WINE" reg add "$key" /v "$2" /t REG_SZ /d native,builtin /f >/dev/null 2>&1
  else run env WINEPREFIX="$PFX" WINEDEBUG=-all "$WINE" reg delete "$key" /v "$2" /f >/dev/null 2>&1; fi
}

case "$ACT" in
  status) status ;;
  arm)
    pid=$(busy) && { echo "!! process $pid is running from the game directory. Close the game first."; exit 1; }
    for need in "$PKG/OptiScaler.dll" "$PKG/nvngx.dll_dlssnr.dll" "$PKG/OptiScaler.ini" "$NR_MODEL"; do
      [ -f "$need" ] || { echo "!! missing $need"; exit 1; }
    done
    [ -n "$CRT_DIR" ] && [ -f "$CRT_DIR/msvcp140.dll" ] || { echo "!! Microsoft CRT not found (CRT_DIR=). See docs/dgx/DLSS5.md."; exit 1; }
    [ -f "$PFX/user.reg" ] || { echo "!! no prefix at $PFX — launch the game once un-armed first"; exit 1; }
    [ -x "$WINE" ] || { echo "!! no wine at $WINE (set WINE=)"; exit 1; }
    place "$PKG/OptiScaler.dll" "$PROXY.dll" cp || exit 1
    place "$PKG/nvngx.dll_dlssnr.dll" nvngx.dll_dlssnr.dll cp || exit 1
    place "$NR_MODEL" nvngx_dlssnr.dll ln || exit 1
    for c in "${CRT_NAMES[@]}"; do [ -f "$CRT_DIR/$c.dll" ] && { place "$CRT_DIR/$c.dll" "$c.dll" cp || exit 1; }; done
    if [ ! -e "$DIR/OptiScaler.ini" ] || grep -qxF OptiScaler.ini "$MAN" 2>/dev/null; then
      place "$PKG/OptiScaler.ini" OptiScaler.ini cp || exit 1
      # Only the keys this test needs, on a file this tool just created. OptiScaler rewrites its
      # ini on exit: re-read it before any later edit (the guard hook enforces that).
      [ "$DRY" = 1 ] || python3 - "$DIR/OptiScaler.ini" <<'PY'
import re, sys
p = sys.argv[1]; t = open(p, encoding="utf-8", errors="replace").read()
def setkey(t, sec, key, val):
    m = re.search(r'(?ms)^\[' + re.escape(sec) + r'\]\s*$(.*?)(?=^\[|\Z)', t)
    if not m: return t + f"\n[{sec}]\n{key}={val}\n"
    body, n = re.subn(r'(?m)^' + re.escape(key) + r'\s*=.*$', f"{key}={val}", m.group(1), count=1)
    if not n: body = f"\n{key}={val}" + body
    return t[:m.start(1)] + body + t[m.end(1):]
for sec, key, val in (("DlssNr", "Enabled", "true"), ("Log", "LogToFile", "true"), ("Log", "LogLevel", "1")):
    t = setkey(t, sec, key, val)
open(p, "w", encoding="utf-8").write(t)
PY
      say "  [DlssNr] Enabled=true, [Log] LogToFile=true LogLevel=1 (debug)"
    else echo "!! OptiScaler.ini exists and is not ours. Refusing to touch it."; exit 1; fi
    for n in "$PROXY" "${CRT_NAMES[@]}"; do reg add "$n"; done
    say "registry: $PROXY + CRT = native,builtin in the prefix"
    echo "armed. Record this with the result:"; status ;;
  disarm)
    pid=$(busy) && { echo "!! process $pid is running from the game directory. Close the game first."; exit 1; }
    [ -f "$MAN" ] || { echo "nothing to disarm: no manifest in $DIR"; exit 0; }
    while read -r f; do [ -n "$f" ] && { run rm -f "$DIR/$f"; say "- $f"; }; done < "$MAN"
    [ -f "$DIR/OptiScaler.log" ] && say "kept OptiScaler.log (evidence; archive it, then delete it)"
    [ -f "$PFX/user.reg" ] && [ -x "$WINE" ] && { for n in "$PROXY" "${CRT_NAMES[@]}"; do reg delete "$n"; done; say "registry overrides removed"; }
    run rm -f "$MAN"; echo "disarmed." ;;
  *) echo "!! action must be status|arm|disarm"; exit 2 ;;
esac
