#!/usr/bin/env bash
# test-guards.sh — the guard hooks' own regression suite.
#
# WHY THIS EXISTS
#   These hooks were tested by hand when written, and the cases were not kept.
#   On 2026-09-07 rule 3 of guard-bash-match.py — the only rule without a
#   command-position requirement — blocked a plain `echo` that merely CONTAINED
#   the words it guards against. That is the "hook cries wolf, gets switched off"
#   failure the matcher's own header warns about, and it shipped because nothing
#   re-ran the cases after an edit.
#
#   Every case below is either a real command this project runs or a real
#   false positive that actually happened. Run after ANY hook edit:
#       .claude/hooks/test-guards.sh
set -uo pipefail
# Absolute path to this script, taken BEFORE the cd: a relative $0 (the documented
# `bash .claude/hooks/test-guards.sh` from the repo root) is invalid after it, and the
# CRLF re-run below exited 127 that way (found by the RTX Spark session, 2026-12-01).
SELF="$(cd "$(dirname "$0")" && pwd)/$(basename "$0")"
cd "$(dirname "$0")"
pass=0; fail=0

# No working python3 means no verdict at all, not a pass. On 2026-12-01 the RTX Spark
# laptop's python3 was the Microsoft Store stub: every check() got empty output, so the
# 11 must-ALLOW cases "passed" by accident and only the must-BLOCK ones showed the fault.
. ./find-python.sh
if [ "${#PY[@]}" -eq 0 ]; then
  echo "NO VERDICT: no working Python (tried python3, python, py -3). Install a real Python 3." >&2
  exit 2
fi

# want = the rule id expected on stdout, or "" for "must be allowed"
check() {
  local want="$1" desc="$2" cmd="$3" got
  got=$(printf '%s' "$cmd" | pyrun guard-bash-match.py 2>/dev/null)
  if [ "$got" = "$want" ]; then
    pass=$((pass+1))
  else
    fail=$((fail+1))
    printf '  FAIL  %s\n        want=%-14s got=%-14s\n        cmd: %s\n' \
      "$desc" "${want:-<allow>}" "${got:-<allow>}" "$cmd"
  fi
}

echo "== must BLOCK =="
check procmatch      "pgrep -f"                      'pgrep -f Cyberpunk2077.exe'
check procmatch      "pkill -f"                      'pkill -f wineserver'
check procmatch      "pkill -9 -f"                   'pkill -9 -f foo'
check procmatch      "pgrep after &&"                'true && pgrep -f foo'
check timeout-launch "timeout + game-run.sh"         'timeout 300 tools/game-run.sh 2210'
check timeout-launch "timeout + steam.sh"            'timeout 60 ./steam.sh'
check applaunch      "bare steam -applaunch"         'steam -applaunch 2210'
check applaunch      "full path steam -applaunch"    '"$STEAM/ubuntu12_32/steam" -applaunch 2210'
check applaunch      "steam -applaunch after &&"     'cd /tmp && steam -applaunch 220'

echo "== must ALLOW =="
check "" "echo mentioning -applaunch (the 2026-09-07 false positive)" \
      'echo "=== control run (steam -applaunch, warm prefix) ==="'
check "" "documenting pgrep -f in a heredoc" \
      "cat > README.md <<'X'
never use pgrep -f here
X"
check "" "writing about pkill -f in an echo" \
      'echo "rule 2: never pkill -f a pattern in your own cmdline"'
check "" "game-run.sh itself (contains -applaunch internally)" \
      'bash tools/game-run.sh 2210'
check "" "LAUNCH_VIA=steam through game-run.sh" \
      'SECONDS_MAX=200 LAUNCH_VIA=steam tools/game-run.sh 2210'
check "" "timeout around a non-game command" \
      'timeout 40 gdb -p 1234 -batch -ex bt'
check "" "timeout around curl" \
      'timeout 30 curl -sSL https://example.com'
check "" "safe-proc.sh, the sanctioned replacement" \
      'MIN_THREADS=20 tools/safe-proc.sh list Quake4.exe'
check "" "grep -f is not pgrep -f" \
      'grep -f patterns.txt input.txt'
check "" "explicit override" \
      'pkill -f something  # HOOK_OVERRIDE: tearing down a wedged test harness'
check "" "a variable named applaunch in prose" \
      'echo "steam://launch is not the same as applaunch"'

echo "== hooks fail CLOSED when python3 is broken (the 2026-12-01 RTX Spark fail-open) =="
STUB="$(mktemp -d)"
# Every name find-python.sh tries is stubbed, or a real `python` on PATH (the RTX
# laptop has one) would rescue the hook and the test would prove nothing.
for n in python3 python py; do
  printf '#!/bin/sh\necho "Python was not found" >&2\nexit 49\n' > "$STUB/$n"; chmod +x "$STUB/$n"
done
# FALLBACK: python3 is the dead stub and `python` is real, the python.org-on-Windows
# layout. The guard must find `python` and still enforce, not block everything.
FB="$(mktemp -d)"
cp "$STUB/python3" "$FB/python3"
# Absolute path: a bare `python3` here would resolve to the dead stub beside it. That
# mistake made the block case pass with NO Python at all, for the wrong reason.
REALPY=("$(command -v "${PY[0]}")" "${PY[@]:1}")
printf '#!/bin/sh\nexec %s "$@"\n' "$(printf '%q ' "${REALPY[@]}")" > "$FB/python"; chmod +x "$FB/python"
e2e() {
  local want="$1" desc="$2" hook="$3" json="$4" stub="$5" rc
  if [ "$stub" = stub ]; then printf '%s' "$json" | PATH="$STUB:$PATH" bash "$hook" >/dev/null 2>&1
  elif [ "$stub" = fallback ]; then printf '%s' "$json" | PATH="$FB:$PATH" bash "$hook" >/dev/null 2>&1
  else printf '%s' "$json" | bash "$hook" >/dev/null 2>&1; fi
  rc=$?
  if [ "$rc" = "$want" ]; then pass=$((pass+1))
  else fail=$((fail+1)); printf '  FAIL  %s\n        want exit %s, got %s\n' "$desc" "$want" "$rc"; fi
}
PK='{"tool_name":"Bash","tool_input":{"command":"pkill -f foo"}}'
LS='{"tool_name":"Bash","tool_input":{"command":"ls"}}'
OS='{"hook_event_name":"PreToolUse","tool_name":"Write","tool_input":{"file_path":"/x/OptiScaler.ini","content":"a"}}'
e2e 2 "guard-bash blocks pkill -f (control, real python)"      guard-bash.sh          "$PK" real
e2e 0 "guard-bash allows ls (control, real python)"            guard-bash.sh          "$LS" real
e2e 2 "guard-bash blocks pkill -f with python3 stubbed"        guard-bash.sh          "$PK" stub
e2e 2 "guard-bash blocks even ls with python3 stubbed"         guard-bash.sh          "$LS" stub
e2e 2 "guard-foreign-files blocks with python3 stubbed"        guard-foreign-files.sh "$OS" stub
e2e 2 "fallback: python3 dead, python real -> pkill -f still blocked" guard-bash.sh "$PK" fallback
# Captured, not piped to grep: under pipefail the guard's own exit 2 fails the pipeline.
msg="$(printf '%s' "$PK" | PATH="$FB:$PATH" bash guard-bash.sh 2>&1 >/dev/null)"
if [[ "$msg" == *safe-proc.sh* ]]; then pass=$((pass+1))
else fail=$((fail+1)); echo "  FAIL  fallback block came from the no-Python guard, not the procmatch rule"; fi
e2e 0 "fallback: python3 dead, python real -> ls allowed"             guard-bash.sh "$LS" fallback

echo "== guard-foreign-files keys the FILE, not its spelling (RTX Spark, 2026-12-01) =="
FT="$(mktemp -d)"; trap 'rm -rf "$STUB" "$FB" "$FT"' EXIT
mkdir -p "$FT/game" "$FT/cache"; : > "$FT/game/OptiScaler.ini"
ffg() { printf '%s' "$1" | XDG_CACHE_HOME="$FT/cache" bash guard-foreign-files.sh >/dev/null 2>&1; }
rd()  { ffg "{\"hook_event_name\":\"PostToolUse\",\"tool_name\":\"Read\",\"tool_input\":{\"file_path\":\"$1\"}}"; }
wr()  { ffg "{\"hook_event_name\":\"PreToolUse\",\"tool_name\":\"Write\",\"tool_input\":{\"file_path\":\"$1\",\"content\":\"a\"}}"; }
ck()  { local want="$1" desc="$2" rc="$3"
  if [ "$rc" = "$want" ]; then pass=$((pass+1))
  else fail=$((fail+1)); printf '  FAIL  %s\n        want exit %s, got %s\n' "$desc" "$want" "$rc"; fi; }
INI="$FT/game/OptiScaler.ini"
wr "$INI";                       ck 2 "Write with no prior Read is blocked (control)" $?
rd "$FT//game/./OptiScaler.ini"; wr "$INI"
                                 ck 0 "Read as dir//./a.ini, Write as dir/a.ini -> same file, allow" $?
sleep 1; : >> "$INI"; touch "$INI"
wr "$INI";                       ck 2 "rewritten on disk after the Read -> block (control)" $?
bw() { ffg "{\"hook_event_name\":\"PreToolUse\",\"tool_name\":\"Bash\",\"tool_input\":{\"command\":\"sed -i s/x/y/ $1\"}}"; }
rm -rf "$FT/cache"; mkdir -p "$FT/cache"
# Under Git Bash $INI is the /tmp or /c/ form, which native Windows Python cannot
# stat: this is the exact case that was ALLOWED unread on the RTX Spark, 2026-12-01.
bw "$INI";                       ck 2 "Bash sed -i on an UNREAD foreign file -> block" $?
rd "$INI"; bw "$INI";            ck 0 "Bash sed -i after a Read of the same file -> allow" $?
# Simulate native Windows Python on ANY platform: a sitecustomize that makes
# os.path.isfile always False. The guard must not depend on Python to stat the file.
mkdir -p "$FT/blindpy"; printf 'import os.path\nos.path.isfile=lambda p: False\n' > "$FT/blindpy/sitecustomize.py"
rm -rf "$FT/cache"; mkdir -p "$FT/cache"
printf '%s' "{\"hook_event_name\":\"PreToolUse\",\"tool_name\":\"Bash\",\"tool_input\":{\"command\":\"sed -i s/x/y/ $INI\"}}" \
  | PYTHONPATH="$FT/blindpy" XDG_CACHE_HOME="$FT/cache" bash guard-foreign-files.sh >/dev/null 2>&1
ck 2 "Python cannot stat the path (native Windows vs /c/) -> still block" $?
if command -v cygpath >/dev/null 2>&1; then
  rm -rf "$FT/cache"; mkdir -p "$FT/cache"
  bw "$(cygpath -m "$INI")";     ck 2 "Windows: Bash sed -i on unread C:/ form -> block" $?
  rm -rf "$FT/cache"; mkdir -p "$FT/cache"
  W="$(cygpath -w "$INI" | sed 's/\\/\\\\/g')"; M="$(cygpath -m "$INI")"
  rd "$W"; wr "$M";              ck 0 "Windows: Read C:\\..., Write C:/... -> allow" $?
  wr "$INI";                     ck 0 "Windows: Read C:\\..., Write MSYS-form path -> allow" $?
  wr "$(printf '%s' "$M" | tr '[:lower:]' '[:upper:]')"
                                 ck 0 "Windows: Write in upper case -> same file, allow" $?
else
  echo "  (Windows path-form cases skipped: no cygpath. They run under Git Bash.)"
fi

echo
echo "pass=$pass fail=$fail"
[ "$fail" -eq 0 ] || exit 1
echo "all guard cases pass"

# The WHOLE suite again, with Python's stdout forced to CRLF -- what native Windows
# Python does. On 2026-12-01 a trailing \r made `[ -f "<path>\r" ]` false, so the
# guard allowed a write to an unread foreign file; Linux could not see it. This
# makes every case here fail the way Windows would if any consumer keeps the \r.
if [ -z "${GUARD_CRLF:-}" ]; then
  echo
  echo "== whole suite again with CRLF Python stdout (native-Windows simulation) =="
  CR="$(mktemp -d)"
  printf 'import sys\nsys.stdout.reconfigure(newline="\\r\\n")\n' > "$CR/sitecustomize.py"
  # Run exactly as CLAUDE.md documents it -- from the repo root, by RELATIVE path --
  # so that invocation is exercised on every run, not just the one you happened to use.
  (cd "$(dirname "$SELF")/../.." && GUARD_CRLF=1 PYTHONPATH="$CR" bash .claude/hooks/test-guards.sh); rc=$?
  rm -rf "$CR"
  exit $rc
fi
