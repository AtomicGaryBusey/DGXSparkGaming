#!/usr/bin/env bash
# run-both.sh — run one x86 command under FEX **and** under Box64, and compare.
#
# WHY THIS EXISTS
#   Two rules this project keeps relearning the hard way, made mechanical:
#
#   1. "When two independent implementations fail identically, suspect the TEST."
#      A hook test once failed the same way under FEX and Box64 — because a
#      12-byte patch clobbered its own jump target, not because translation was
#      broken. The same signature later saved a false ReShade verdict.
#
#   2. "You cannot reason about a runtime you have not confirmed you are running."
#      FEX is not registered in binfmt_misc, so only FEXBash / FEX (or a child of a
#      process already inside FEX) is FEX. What runs a binary BY PATH depends on
#      which handlers are registered, and is MEASURED by --which: it was Box64 until
#      2026-09-27, when qemu-user-binfmt took x86 over. On
#      2026-09-07 a 32-bit PE result was about to be written up as FEX when a
#      stray `[BOX32]` banner on stderr gave it away. That is far too thin a
#      thread to hang attribution on.
#
#   Running both is also how the x87 investigation stayed honest: FEX and Box32
#   gave DIFFERENT wrong answers to the same Wine operation, which is what
#   licensed the conclusion that the translator was implicated at all.
#
# Usage:
#   tools/run-both.sh /tmp/probe                    # an x86-64 or x86-32 ELF
#   tools/run-both.sh --wine game.exe               # a Windows PE, via Proton
#   tools/run-both.sh --which /tmp/probe            # just say who would run it
#
# Exit: 0 = the two runtimes AGREE
#       1 = they DISAGREE (interesting — the JIT is implicated)
#       2 = could not run under one or both
set -uo pipefail
REPO="$(cd "$(dirname "$0")/.." && pwd)"
STEAM="${STEAM_ROOT:-$HOME/.local/share/Steam}"
MODE=run; WINE=0
while [ $# -gt 0 ]; do
  case "$1" in
    --which) MODE=which; shift;;
    --wine)  WINE=1; shift;;
    --) shift; break;;
    *) break;;
  esac
done
[ $# -ge 1 ] || { sed -n '/^# Usage:/,/^$/p' "$0" | sed 's/^# \{0,1\}//'; exit 3; }

note() { printf '  %s\n' "$*"; }
hr()   { printf '%s\n' "------------------------------------------------------------------"; }

# --- who does binfmt hand an x86 ELF to? ------------------------------------
# MEASURED, not inferred from the registry. Until 2026-12-01 this looked for a Box64 or a
# FEX entry and reported whichever it found. Then `apt install qemu-user` (2026-09-27)
# registered qemu-x86_64 / qemu-i386 too, the kernel tries the most recently registered
# handler first, and from then on every x86 ELF run by path went to QEMU -- while this
# still printed "Box64". The listing order of /proc/sys/fs/binfmt_misc is alphabetical and
# says nothing about which handler wins, so the only honest answer is to run something
# and look at /proc/<pid>/exe.
x86_handlers() {   # every enabled entry whose magic is an ELF with e_machine 3 or 0x3e
  for f in /proc/sys/fs/binfmt_misc/*; do
    [ -f "$f" ] || continue
    case "$(basename "$f")" in register|status) continue;; esac
    grep -q '^enabled' "$f" 2>/dev/null || continue
    m=$(awk '/^magic/{print $2}' "$f")
    case "$m" in 7f454c46*) ;; *) continue;; esac
    case "${m:36:4}" in 0300) bits=32;; 3e00) bits=64;; *) continue;; esac
    printf '%s\t%s\t%s\n' "$bits" "$(basename "$f")" "$(awk '/^interpreter/{print $2}' "$f")"
  done
}
measure_binfmt() { # $1 = 32|64 -> the binary that actually runs an x86 ELF executed by path
  local d; d=$(mktemp -d "${CLAUDE_JOB_DIR:-/tmp}/binfmt.XXXXXX")
  local as="as" ld="ld" sys=162 reg=rbx; [ "$1" = 32 ] && { as="as --32"; ld="ld -m elf_i386"; reg=ebx; }
  # A spin loop, then exit: no data at all (CLAUDE.md: FEX a3-store rule). Not nanosleep:
  # box32 returns from int 0x80 nanosleep at once (measured 2026-12-01, 0.01 s vs FEX's
  # 1.00 s), so the 32-bit sleeper exited before /proc/<pid>/exe could be read.
  if [ "$1" = 32 ]; then
    printf '.text\n.globl _start\n_start:\nmovl $0xc0000000, %%ecx\n1: decl %%ecx\njnz 1b\nmovl $1, %%eax\nxorl %%ebx, %%ebx\nint $0x80\n' > "$d/s.S"
  else
    printf '.text\n.globl _start\n_start:\nmovl $0xc0000000, %%ecx\n1: decl %%ecx\njnz 1b\nmovq $60, %%rax\nxorq %%rdi, %%rdi\nsyscall\n' > "$d/s.S"
  fi
  if ! FEXBash -c "$as -o '$d/s.o' '$d/s.S' && $ld -o '$d/s' '$d/s.o'" >/dev/null 2>&1; then
    echo "could not build the $1-bit sleeper (needs FEXBash + RootFS binutils)"; rm -rf "$d"; return; fi
  "$d/s" >/dev/null 2>&1 & local pid=$!
  sleep 0.3
  local exe; exe=$(readlink "/proc/$pid/exe" 2>/dev/null || echo "exited before it could be read")
  wait "$pid" 2>/dev/null; rm -rf "$d"; echo "$exe"
}
if [ "$MODE" = which ]; then
  H=$(x86_handlers)
  echo "binfmt_misc entries that match an x86 ELF:"
  if [ -z "$H" ]; then echo "  none"; else printf '%s\n' "$H" | awk -F'\t' '{printf "  %s-bit  %-16s %s\n",$1,$2,$3}'; fi
  for b in 32 64; do
    n=$(printf '%s\n' "$H" | awk -F'\t' -v b=$b '$1==b' | grep -c .)
    [ "$n" -gt 1 ] && echo "  !! $n handlers claim $b-bit x86: the most recently registered wins, and that is not visible here"
    echo "MEASURED: a $b-bit x86 ELF run by path is executed by: $(measure_binfmt $b)"
  done
  echo "  FEX is never reached through binfmt here: use FEXBash / FEX explicitly."
  echo "  Box64 is only certain when invoked explicitly: box64 <elf>."
  exit 0
fi

PROTON="$STEAM/steamapps/common/Proton - Experimental/files/bin/wine"
OUT="$(mktemp -d "${CLAUDE_JOB_DIR:-/tmp}/runboth.XXXXXX")"
trap 'rm -rf "$OUT"' EXIT

run_under() {   # $1 = fex|box64
  local who="$1"; shift
  if [ "$WINE" = 1 ]; then
    if [ "$who" = fex ]; then
      FEXBash -c "WINEDEBUG=${WINEDEBUG:--all} '$PROTON' $(printf "'%s' " "$@")" 2>&1
    else
      # Wine re-launches its own x86 helpers BY PATH, so the whole chain follows binfmt.
      # Unless binfmt actually hands x86-64 to Box64, this "Box64" side would be QEMU.
      case "$BINFMT64" in
        *box64*) WINEDEBUG="${WINEDEBUG:--all}" "$PROTON" "$@" 2>&1 ;;
        *) echo "REFUSED: binfmt hands x86-64 to '$BINFMT64', not Box64, so a Wine run here"
           echo "cannot be kept on Box64 (Wine's children go through binfmt). See --which."
           return 2 ;;
      esac
    fi
  else
    # fex-emu 2611 ships only `FEX`; older builds only `FEXInterpreter`.
    if [ "$who" = fex ]; then "$(command -v FEXInterpreter || command -v FEX)" "$@" 2>&1
    else                      box64 "$@" 2>&1; fi
  fi
}

BINFMT64=$(measure_binfmt 64)
note "binfmt, MEASURED: an x86-64 ELF run by path executes as $BINFMT64"
for who in fex box64; do
  run_under "$who" "$@" > "$OUT/$who.txt"; echo $? > "$OUT/$who.rc"
done
FRC=$(cat "$OUT/fex.rc"); BRC=$(cat "$OUT/box64.rc")

# Probes that emit raw bytes (an fnstenv image, say) are the norm here, not the
# exception -- a text diff on them is meaningless and `diff` just says "binary
# files differ", which tells the reader nothing.
show() {
  if LC_ALL=C grep -qP '[\x00-\x08\x0e-\x1f]' "$1" 2>/dev/null; then
    printf '  (binary, %s bytes)\n' "$(wc -c < "$1")"
    od -An -tx1 -v "$1" | sed 's/^/  /' | head -20
  else
    cat "$1"
  fi
}
hr; echo "FEX    (exit $FRC)"; hr; show "$OUT/fex.txt"
hr; echo "BOX64  (exit $BRC)"; hr; show "$OUT/box64.txt"
hr

# Box64 prints its own banners on stderr; they are not part of the result.
sed -E '/^\[?(BOX64|BOX32)\]?/d' "$OUT/box64.txt" > "$OUT/box64.clean"
sed -E '/^\[?(BOX64|BOX32)\]?/d' "$OUT/fex.txt"   > "$OUT/fex.clean"

if cmp -s "$OUT/fex.clean" "$OUT/box64.clean" && [ "$FRC" = "$BRC" ]; then
  echo "VERDICT: the two runtimes AGREE (exit $FRC)."
  echo "  If this output is CORRECT, both JITs are fine on this path."
  echo "  If it is WRONG, suspect the TEST before either translator — two"
  echo "  independent implementations rarely share a bug, and this project has"
  echo "  been burned by a self-clobbering test that failed identically on both."
  exit 0
fi
echo "VERDICT: the runtimes DISAGREE — the translator is implicated, not the test."
echo "  first difference:"
cmp "$OUT/fex.clean" "$OUT/box64.clean" 2>&1 | sed 's/^/    /'
if ! LC_ALL=C grep -qP '[\x00-\x08\x0e-\x1f]' "$OUT/fex.clean" 2>/dev/null; then
  diff "$OUT/fex.clean" "$OUT/box64.clean" | head -40 | sed 's/^/    /'
fi
exit 1
