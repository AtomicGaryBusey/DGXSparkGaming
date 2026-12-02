# find-python.sh -- sourced by the guard hooks and test-guards.sh. Sets PY to an array
# holding the first Python that can actually `import json`, or leaves it EMPTY.
#
# WHY THIS EXISTS
#   The hooks called `python3` by name. On Windows that name is a trap twice over
#   (both measured on the RTX Spark, 2026-12-01):
#     * with no Python installed, `python3` is the Microsoft Store placeholder: it
#       prints "Python was not found" and exits 49. The hooks swallowed that, read
#       empty input as "allow", and waved through every call they exist to stop;
#     * with python.org 3.12 installed, `python` and `py` work, but the installer
#       creates no python3.exe, so `python3` is STILL the placeholder.
#   So try each name and keep the first that really runs. Callers must fail CLOSED
#   when PY is empty: a guard that cannot read its input has no verdict to give.
PY=()
for _cand in "python3" "python" "py -3"; do
  # shellcheck disable=SC2086
  if $_cand -c 'import json' >/dev/null 2>&1; then
    read -r -a PY <<<"$_cand"; break
  fi
done
unset _cand

# pyrun: run the chosen Python with its stdout stripped of \r. Native Windows Python
# writes text-mode stdout as CRLF, and every consumer here reads that output with
# `read`, `$(...)` or `sed`, all of which keep the \r. Measured on the RTX Spark,
# 2026-12-01: `[ -f "/c/.../OptiScaler.ini\r" ]` was false, so an unread foreign file
# was writable. Stripping once, here, covers every caller, including ones nobody has
# audited. Under `set -o pipefail` Python's own exit status still comes through.
pyrun() { "${PY[@]}" "$@" | tr -d '\r'; }
