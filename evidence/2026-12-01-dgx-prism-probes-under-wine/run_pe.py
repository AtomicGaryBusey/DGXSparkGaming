#!/usr/bin/env python3
"""run_pe.py RUNTIME EXE OUTDIR -- run a kit PE under Proton-Experimental Wine via FEX or Box64,
record what binary actually executed the probe process (readlink /proc/<pid>/exe), stop wineserver."""
import os, sys, subprocess, time, json
rt, exe, outdir = sys.argv[1], sys.argv[2], sys.argv[3]
P = os.path.expanduser("~/.local/share/Steam/steamapps/common/Proton - Experimental")
K = os.path.expanduser("~/dgx-gaming-work/rtx-spark-kit")
pfx = os.path.expanduser(f"~/dgx-gaming-work/rtx-spark-kit-pfx/{rt}")
os.makedirs(pfx, exist_ok=True)
env = dict(os.environ, WINEPREFIX=pfx, WINEDEBUG="-all")
wine = f"{P}/files/bin/wine"
if rt == "fex":
    cmd = ["aa-exec", "-p", "steam", "--", "FEXBash", "-c", f"cd '{K}' && '{wine}' {exe}"]
else:   # box64: binfmt hands the x86-64 wine ELF to /usr/local/bin/box64
    cmd = ["aa-exec", "-p", "steam", "--", "/usr/local/bin/box64", wine, exe]
base = f"{rt}-{exe[:-4]}"
me = {os.getpid(), os.getppid()}
t0 = time.time()
with open(f"{outdir}/{base}.out", "wb") as o, open(f"{outdir}/{base}.err", "wb") as e:
    p = subprocess.Popen(cmd, cwd=K, env=env, stdout=o, stderr=e)
    seen = {}
    while p.poll() is None:
        for d in os.listdir("/proc"):
            if not d.isdigit() or int(d) in me or int(d) == p.pid: continue
            try:
                cl = open(f"/proc/{d}/cmdline", "rb").read().replace(b"\0", b" ").decode(errors="replace")
                if exe in cl and "run_pe.py" not in cl:
                    seen.setdefault(os.readlink(f"/proc/{d}/exe"), cl[:160])
            except OSError:
                pass
        time.sleep(0.05)
    rc = p.returncode
secs = round(time.time() - t0, 1)
subprocess.run(["aa-exec", "-p", "steam", "--"] + (["FEXBash", "-c", f"'{P}/files/bin/wineserver' -k"] if rt == "fex" else ["/usr/local/bin/box64", f"{P}/files/bin/wineserver", "-k"]),
               env=env, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
banner = sum(1 for l in open(f"{outdir}/{base}.err", errors="replace") if "BOX32" in l or "BOX64" in l)
rec = {"runtime_requested": rt, "exe": exe, "rc": rc, "seconds": secs,
       "runtime_actual": sorted(seen), "box_banner_lines": banner}
json.dump(rec, open(f"{outdir}/{base}.run.json", "w"), indent=1)
print(json.dumps(rec))
