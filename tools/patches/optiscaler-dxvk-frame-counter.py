#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
#
# optiscaler-dxvk-frame-counter.py — make the NR fork's frame counter advance under Wine/Proton.
#
# LICENSE NOTE: GPL-3.0, like optiscaler-clang-portability.py and for the same reason: it quotes
#   and modifies OptiScaler source. The rest of this repository is MIT.
#
# WHY THIS EXISTS
#   Unlike the clang patches, this one changes BEHAVIOUR. It fixes the reason DLSS 5 Neural
#   Rendering never changed a pixel on the DGX Spark (2026-09-07).
#
#   At fork commit 6cdb5f7, wrapped_swapchain.cpp's LocalPresent returns early when the GPU
#   "usesDxvk" (always true under Wine/Proton), BEFORE `_frameCounter++`. So
#   State::frameCount stays 0 for the whole session. DlssNr_Dx12.cpp creates its feature, records
#   `featureCreateEpoch = frame.SubmissionEpoch` (= State::frameCount = 0), and then refuses to
#   evaluate until the epoch changes. It never changes, the return is silent, and NR is never
#   evaluated. On Windows the early return is not taken, so the fork's author never saw it.
#
#   Measured in the 24-minute DGX session log (OptiScaler-5120x1440-142657.log): 35,902 Present
#   calls, every one logging frame counter 0; 12 feature creations, every one "build epoch 0";
#   zero "primary feature ready" lines. Evidence:
#   evidence/2026-12-02-dgx-nr-frame-counter/.
#
#   The fork fixed this itself later: at a8a7a950 (2026-11-28) the DXVK branch increments the
#   counter. This patch is that fix for the pinned 6cdb5f7 tree, which is the tree our clang
#   portability patches are known to build.
#
# IDEMPOTENT. On a tree that already counts in the DXVK branch it changes nothing and says so.
# CONTRACT: run with the OptiScaler source tree as the current directory.

import sys

P = "OptiScaler/wrapped/wrapped_swapchain.cpp"
MARK = "PATCHED (DGXSparkGaming): count presented frames on the DXVK path"
ANCHOR = "    if (IdentifyGpu::getPrimaryGpu().usesDxvk)\n    {\n"
NEW = (ANCHOR +
       "        // " + MARK + ".\n"
       "        // Without this State::frameCount stays 0 under Wine/Proton, and DLSS-NR waits forever\n"
       "        // for the submission epoch to move past the one its feature was created in.\n"
       "        if (willPresent)\n"
       "        {\n"
       "            _frameCounter++;\n"
       "            State::Instance().frameCount = _frameCounter;\n"
       "        }\n\n")

try:
    t = open(P, encoding="utf-8", errors="replace").read()
except FileNotFoundError:
    print(f"  !! missing {P}"); sys.exit(1)

if MARK in t:
    print("  = DXVK frame counter (already applied)"); sys.exit(0)

i = t.find(ANCHOR)
if i < 0:
    print("  !! DXVK frame counter: ANCHOR NOT FOUND — upstream changed?"); sys.exit(1)

# Upstream's own fix: the counter is already incremented inside the DXVK branch.
j = t.find("\n    }\n", i)
if j > 0 and "_frameCounter++" in t[i:j]:
    print("  = DXVK frame counter (upstream already counts here)"); sys.exit(0)

open(P, "w", encoding="utf-8").write(t.replace(ANCHOR, NEW, 1))
print("  + DXVK frame counter")
