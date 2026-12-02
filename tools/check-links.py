#!/usr/bin/env python3
"""check-links.py — every relative link and #anchor in the repo's Markdown, checked.

WHY THIS EXISTS
  The README restructure (2026-12-01) moves ~2,600 lines of README.md into
  docs/dgx/ and docs/rtx/. README alone carried 35 links to its own sections, other
  docs point into it, and strangers link to its anchors from outside. A moved
  section breaks those links SILENTLY: GitHub renders a dead #anchor as the top of
  the page, with no error. So nothing moves until this says 0 broken, and it runs
  again after every move.

WHAT IT CHECKS
  [text](path), [text](path#anchor) and [text](#anchor) in every .md file git tracks or
  would track (untracked files are included, ignored ones are not),
  except inside fenced code blocks and inline code. The file must exist, and the
  anchor must be a heading slug in it, computed the way GitHub does (lowercase,
  punctuation dropped, spaces -> '-', repeats suffixed -1, -2 ...), or an explicit
  <a name/id="...">. External http(s)/mailto links are NOT fetched.

USAGE
  tools/check-links.py              # every tracked .md
  tools/check-links.py --anchors    # print each file's anchors (for a before/after diff)
  tools/check-links.py FILE...      # only links FROM these files

EXIT  0 = no broken links   1 = broken links listed   2 = not run in a git checkout
"""
import os, re, subprocess, sys, urllib.parse

def repo_root():
    try:
        return subprocess.run(["git", "rev-parse", "--show-toplevel"], capture_output=True,
                              text=True, check=True, cwd=os.path.dirname(os.path.abspath(__file__))).stdout.strip()
    except Exception:
        sys.exit(2)

FENCE = re.compile(r'^\s*(```|~~~)')
def strip_code(text):
    """Blank out fenced blocks and inline code spans, keeping line numbers."""
    out, fenced = [], False
    for line in text.split("\n"):
        if FENCE.match(line):
            fenced = not fenced; out.append(""); continue
        out.append("" if fenced else re.sub(r'`[^`]*`', '', line))
    return out

def slug(heading):
    h = re.sub(r'<[^>]+>', '', heading)               # inline HTML
    h = re.sub(r'\[([^\]]*)\]\([^)]*\)', r'\1', h)     # links -> their text
    h = h.strip().lower()
    h = re.sub(r'[^\w\- ]', '', h)                     # \w keeps unicode letters, digits, _
    return h.replace(' ', '-')

_anchor_cache = {}
def anchors(path):
    if path in _anchor_cache: return _anchor_cache[path]
    seen, out = {}, set()
    try:
        lines = strip_code(open(path, encoding="utf-8", errors="replace").read())
    except OSError:
        _anchor_cache[path] = None; return None
    for line in lines:
        m = re.match(r'^(#{1,6})\s+(.*?)\s*#*\s*$', line)
        if m:
            s = slug(m.group(2)); n = seen.get(s, 0); seen[s] = n + 1
            out.add(s if n == 0 else f"{s}-{n}")
        for a in re.finditer(r'<a\s+(?:name|id)="([^"]+)"', line):
            out.add(a.group(1))
    _anchor_cache[path] = out
    return out

LINK = re.compile(r'(?<!\!)\[[^\]]*\]\(\s*<?([^)\s>]+)>?(?:\s+"[^"]*")?\s*\)')

def main(argv):
    root = repo_root()
    # Tracked AND untracked-but-not-ignored: a new file must be checked BEFORE it is staged.
    # Tracked-only "passed" with whole new folders silently unscanned (RTX Spark, 2026-12-01).
    tracked = subprocess.run(["git", "ls-files", "--cached", "--others", "--exclude-standard", "*.md"],
                             capture_output=True, text=True, cwd=root).stdout.split()
    tracked = sorted(set(tracked))
    if "--anchors" in argv:
        for f in sorted(tracked):
            for a in sorted(anchors(os.path.join(root, f)) or ()):
                print(f"{f}#{a}")
        return 0
    sources = [os.path.relpath(os.path.abspath(a), root) for a in argv] or tracked
    broken = checked = 0
    for src in sorted(sources):
        full = os.path.join(root, src)
        try:
            lines = strip_code(open(full, encoding="utf-8", errors="replace").read())
        except OSError:
            continue
        for n, line in enumerate(lines, 1):
            for m in LINK.finditer(line):
                target = m.group(1)
                if re.match(r'^[a-z][a-z0-9+.-]*:', target, re.I):   # http:, mailto:, ...
                    continue
                checked += 1
                path, _, frag = target.partition('#')
                path = urllib.parse.unquote(path)
                dest = full if not path else os.path.normpath(os.path.join(os.path.dirname(full), path))
                if not os.path.exists(dest):
                    print(f"{src}:{n}: missing file  {target}"); broken += 1; continue
                if frag and os.path.isfile(dest) and dest.endswith(".md"):
                    a = anchors(dest)
                    if a is not None and urllib.parse.unquote(frag).lower() not in a:
                        print(f"{src}:{n}: missing anchor  {target}"); broken += 1
    print(f"checked {checked} relative link(s) in {len(sources)} file(s): {broken} broken")
    return 1 if broken else 0

if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
