#!/usr/bin/env bash
# guard-foreign-files.sh — PreToolUse/PostToolUse hook. Stops edits to config files
# that OTHER PROGRAMS own and rewrite behind your back.
#
# WHY THIS EXISTS
#   On 2026-09-07 two DLSS experiments were silently contaminated. OptiScaler
#   rewrites OptiScaler.ini on exit -- it had persisted the user's overlay changes
#   (Style=1, WhitePointSource=2, an empty ScanAnchors) into the file. The agent
#   then edited that file from a stale mental model, ran two experiments on top of
#   settings it did not know were there, and reported results it could not attribute.
#   The same class of thing bit us three more times:
#     * Cyberpunk rewrote UserSettings.json and Frame Generation turned itself back
#       on between runs -- discovered by accident.
#     * Wine rewrites the prefix user.reg on exit.
#     * A stale OptiScaler.log was read as if it described the running session, and
#       produced a confidently wrong "OptiScaler was unloaded" conclusion.
#
#   The rule "re-read before editing" is exactly the kind of rule this project has
#   already proven it will not follow. So: enforce it.
#
# HOW
#   PostToolUse(Read)  -> record the file's mtime as "last seen".
#   PreToolUse(Edit|Write|Bash) -> if the operation writes a foreign-owned file and
#   the on-disk mtime differs from what was last seen, BLOCK. Re-Read it first.
#
# exit 0 allow, exit 2 block (stderr shown to the model).
# Escape hatch: # HOOK_OVERRIDE: <reason>  in the command.
set -uo pipefail

# FAIL CLOSED WHEN PYTHON IS BROKEN (2026-12-01)
#   This hook parses its JSON with Python (chosen by find-python.sh). On the RTX Spark laptop `python3` was the
#   Microsoft Store placeholder: it prints "Python was not found" and exits 49. Every
#   parse went to /dev/null, came back empty, and empty meant "allow". So the guard
#   allowed EVERYTHING, silently: 9 of 20 test cases, every must-block one. A guard
#   that cannot read its input must block and say why, not wave the call through.
. "$(dirname "$0")/find-python.sh"
if [ "${#PY[@]}" -eq 0 ]; then
  printf 'BLOCKED by %s: no working Python (tried python3, python, py -3), so this guard cannot read the tool call.\n' "$0" >&2
  printf 'Install a real Python 3 (on Windows: python.org, not the Microsoft Store stub) and retry.\n' >&2
  exit 2
fi

STATE="${XDG_CACHE_HOME:-$HOME/.cache}/dgx-guard"; mkdir -p "$STATE" 2>/dev/null

# Files owned by another program. Substring match against absolute paths.
FOREIGN=(
  "OptiScaler.ini"
  "UserSettings.json"
  "/pfx/user.reg"
  "/pfx/system.reg"
  "localconfig.vdf"
  "ReShade.ini"
)

INPUT="$(cat)"
read -r EVENT TOOL <<<"$(printf '%s' "$INPUT" | "${PY[@]}" -c 'import json,sys
try:
    d=json.load(sys.stdin)
    print(d.get("hook_event_name","") or "-", d.get("tool_name","") or "-")
except Exception: print("- -")' 2>/dev/null)"

payload() { printf '%s' "$INPUT" | "${PY[@]}" -c "
import json,sys
try: d=json.load(sys.stdin)
except Exception: sys.exit()
ti=d.get('tool_input',{}) or {}
print(ti.get('file_path','') or '')
print((ti.get('command','') or '').replace(chr(10),' '))
"; }
FP="$(payload | sed -n 1p)"; CMD="$(payload | sed -n 2p)"

# The key must name the FILE, not the spelling. It used to hash the raw string, so on
# Windows (found by the RTX Spark session, 2026-12-01) `C:\x\a.ini`, `C:/x/a.ini` and
# `/c/x/a.ini` were three different keys. A Read recorded one, a Bash-side write named
# another, and the guard said "you have not Read it" right after a Read. That is a
# false block, and a guard that cries wolf gets switched off. Linux had the milder form
# (`dir//a.ini`, `./a.ini`, a relative path). Windows filesystems are case-insensitive,
# so fold case there and only there. The lowercase step is load-bearing: `realpath -m`
# keeps case, so `c:\USERS\...\readme.md` stayed distinct until it (measured on the RTX
# Spark: uname -s = MINGW64_NT-10.0-28000-ARM64, while uname -m says x86_64 because the
# bash itself runs under Prism. Branch on uname -s only).
canon() {
  local p="$1"
  case "$(uname -s 2>/dev/null)" in
    MINGW*|MSYS*|CYGWIN*)
      p="$(cygpath -u "$p" 2>/dev/null || printf '%s' "$p")"
      p="$(realpath -m -- "$p" 2>/dev/null || printf '%s' "$p")"
      printf '%s' "$p" | tr '[:upper:]' '[:lower:]' ;;
    *) realpath -m -- "$p" 2>/dev/null || printf '%s' "$p" ;;
  esac
}
key() { canon "$1" | sha256sum | cut -c1-40; }
mt()  { stat -c%Y "$1" 2>/dev/null || echo 0; }

# --- record what we have seen -------------------------------------------------
if [ "$EVENT" = "PostToolUse" ] && [ "$TOOL" = "Read" ] && [ -n "$FP" ]; then
  printf '%s' "$(mt "$FP")" > "$STATE/$(key "$FP")" 2>/dev/null
  exit 0
fi
[ "$EVENT" = "PreToolUse" ] || exit 0
case "$CMD" in *"HOOK_OVERRIDE:"*) exit 0;; esac

# --- find a foreign-owned target ----------------------------------------------
target=""
for f in "${FOREIGN[@]}"; do
  case "$FP" in *"$f"*) target="$FP"; break;; esac
done
if [ -z "$target" ] && [ -n "$CMD" ]; then
  # A Bash command counts only if it also looks like a write. Most config edits in
  # this project go through python heredocs, not the Edit tool, so Edit/Write
  # matchers alone would miss every real case.
  case "$CMD" in
    *">"*|*"sed -i"*|*"'w'"*|*'"w"'*|*"tee "*|*"cp "*|*"mv "*|*"truncate"*|*"rm "*)
      for f in "${FOREIGN[@]}"; do
        case "$CMD" in *"$f"*) target="$f"; break;; esac
      done ;;
  esac
fi
[ -z "$target" ] && exit 0

# Resolve a concrete path when we only matched a basename inside a command.
# Python SPLITS the command (shell regex-building around paths with spaces and quotes
# was silently producing nothing, so every Bash-side write sailed through), but it
# only LISTS candidates. Bash's own `[ -f ]` decides which one exists. On Windows a
# Bash command names files as /c/Users/..., which Git Bash understands and native
# Windows Python does not: os.path.isfile('/c/...') is False there, so the old
# isfile check found nothing and the write was ALLOWED unread (measured on the RTX
# Spark, 2026-12-01: /c/ form allowed, C:/ form blocked, same file).
path=""
if [ -f "$target" ]; then
  path="$target"
else
  while IFS= read -r cand; do
    [ -n "$cand" ] && [ -f "$cand" ] && { path="$cand"; break; }
  done < <(TARGET="$target" CMDLINE="$CMD" "${PY[@]}" -c '
import re,shlex,os
t=os.environ["TARGET"]; c=os.environ["CMDLINE"]
q="\"'"'"'"
words=[]
try: words=[w for w in shlex.split(c) if t in w]
except Exception: pass
words+= [m for m in re.findall(r"\S+", c) if t in m]
for w in words: print(w.strip(q))
# a path with spaces gets split: also offer every prefix ending at the name
i=c.find(t)
if i!=-1:
    for start in range(i,-1,-1):
        print(c[start:i+len(t)].strip().strip(q))
' 2>/dev/null)
fi
[ -n "$path" ] && [ -f "$path" ] || exit 0

seen_file="$STATE/$(key "$path")"
seen=$(cat "$seen_file" 2>/dev/null || echo "")
now=$(mt "$path")

if [ -z "$seen" ]; then
  reason="you have not Read it in this session"
elif [ "$seen" != "$now" ]; then
  reason="it changed on disk after you last Read it (owner program rewrote it)"
else
  exit 0
fi

{
  echo "BLOCKED by .claude/hooks/guard-foreign-files.sh"
  echo
  echo "About to write a config file owned by another program:"
  echo "  $path"
  echo "  reason: $reason"
  echo
  echo "OptiScaler rewrites OptiScaler.ini on exit; Cyberpunk rewrites UserSettings.json;"
  echo "Wine rewrites user.reg. Editing from a stale view silently contaminated two"
  echo "DLSS experiments on 2026-09-07 and produced results that could not be attributed."
  echo
  echo "Read the file first, then repeat this command."
  echo "If you are deliberately overwriting it wholesale, append:  # HOOK_OVERRIDE: <reason>"
} >&2
exit 2
