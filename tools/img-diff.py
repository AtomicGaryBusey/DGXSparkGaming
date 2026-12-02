#!/usr/bin/env python3
"""img-diff.py — did a feature change the pixels? Numbers and a picture, never an impression.

WHY THIS EXISTS
  On 2026-09-07 this log published "DLSS 5 NR running every frame" from a counter, while the
  image was identical with the feature on and off. The rule since then: when a feature is
  supposed to change pixels, look at the pixels. "Looks the same to me" and "looks sharper" are
  both adjectives. This turns a screenshot pair into numbers a reader can check.

USAGE
  tools/img-diff.py ON.png OFF.png [--out diff.png] [--amp 4] [--crop X,Y,W,H]

  Prints the mean absolute difference per channel, and the share of pixels whose largest channel
  difference exceeds 0, 4, 16 and 48 (of 255). --out writes the difference amplified by --amp.
  --crop restricts everything to one rectangle: use it to keep HUD text, a clock or moving
  foliage out of the numbers.

READ THE RESULT HONESTLY
  * Two shots of an UNCHANGED scene are never bit-identical in a game (TAA jitter, film grain,
    animation). Take an OFF/OFF pair first: that is the noise floor, and ON/OFF only means
    something measured against it.
  * Lossy screenshots (Steam's default JPEG) add their own differences. Use PNG where you can.
  * Exit status is 0 whatever the numbers say. This tool measures; it does not give a verdict.

Needs Pillow (python3-pil).
"""
import argparse
import sys

try:
    from PIL import Image, ImageChops, ImageStat
except ImportError:
    sys.exit("img-diff.py: needs Pillow (python3-pil)")

ap = argparse.ArgumentParser(description="Per-pixel difference of two screenshots.")
ap.add_argument("a")
ap.add_argument("b")
ap.add_argument("--out", help="write the amplified difference image here")
ap.add_argument("--amp", type=float, default=4.0, help="amplification for --out (default 4)")
ap.add_argument("--crop", help="X,Y,W,H rectangle to compare")
args = ap.parse_args()

a = Image.open(args.a).convert("RGB")
b = Image.open(args.b).convert("RGB")
if a.size != b.size:
    sys.exit(f"img-diff.py: sizes differ ({a.size[0]}x{a.size[1]} vs {b.size[0]}x{b.size[1]}); "
             "these are not the same view")
if args.crop:
    try:
        x, y, w, h = (int(v) for v in args.crop.split(","))
    except ValueError:
        sys.exit("img-diff.py: --crop wants X,Y,W,H")
    box = (x, y, x + w, y + h)
    a, b = a.crop(box), b.crop(box)

d = ImageChops.difference(a, b)
mean = ImageStat.Stat(d).mean
r, g, bl = d.split()
worst = ImageChops.lighter(ImageChops.lighter(r, g), bl)   # largest channel difference per pixel
hist = worst.histogram()
n = a.size[0] * a.size[1]

print(f"compared   {a.size[0]}x{a.size[1]} ({n} pixels)" + (f", crop {args.crop}" if args.crop else ""))
print(f"mean |diff|  R {mean[0]:.2f}  G {mean[1]:.2f}  B {mean[2]:.2f}   (of 255)")
for t in (0, 4, 16, 48):
    print(f"pixels differing by more than {t:>2}: {100.0 * sum(hist[t + 1:]) / n:6.2f}%")
print("identical: " + ("YES, bit for bit" if sum(hist[1:]) == 0 else "no"))

if args.out:
    d.point(lambda v: min(255, int(v * args.amp))).save(args.out)
    print(f"wrote      {args.out} (difference x{args.amp:g})")
