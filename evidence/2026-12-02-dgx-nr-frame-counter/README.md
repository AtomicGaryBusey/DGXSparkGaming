# Why DLSS 5 NR never changed a pixel on the DGX Spark: the frame counter stood at 0 (2026-12-02)

**What this shows:** in the 2026-09-07 Cyberpunk 2077 session, the OptiScaler NR fork created the
NR feature and then never evaluated it. This is not a GPU, driver or translator limit. It is a
defect in the fork at commit `6cdb5f7` that only appears under Wine/Proton.

No game was run for this. It is a re-reading of the September session log against the fork's
source, prompted by the RTX Spark's War Thunder log
([`../2026-12-01-warthunder-dlssnr-ngx-log/`](../2026-12-01-warthunder-dlssnr-ngx-log/)), which
showed an official integration evaluating NR once per frame on the same GPU family.

## The mechanism (fork source, [`source-excerpts.txt`](source-excerpts.txt))

1. `wrapped_swapchain.cpp`, `LocalPresent`: when the GPU "uses DXVK" (always, under Wine/Proton),
   the function presents and returns **before** `_frameCounter++`. So `State::frameCount` is never
   advanced.
2. `DlssNr_Dx12.cpp`: on the native DX12 path, `frame.SubmissionEpoch = State::frameCount`. When
   the feature is created, `featureCreateEpoch` is set to it.
3. The next frames return early, with no log line, while `SubmissionEpoch == featureCreateEpoch`.
   The guard exists to keep a create and an evaluate out of the same command list.
4. With the counter stuck at 0, the two are equal forever. NR is created and never evaluated. The
   debug view and the capture folder sit after that return, so they never ran either.

## The measurement ([`counts.txt`](counts.txt), from the 24-minute session log)

| | count |
|---|---|
| Present calls through the wrapper | 35,902 |
| ...that logged frame counter `0` | 35,902 (every one, first to last) |
| NR feature creations | 10 |
| ...created at `build epoch 0` | 10 |
| `primary feature ready` (the line that precedes the first evaluate) | **0** |
| NR evaluate or create errors | 0 |

[`nr-lines.txt`](nr-lines.txt) has the ten creation lines, and
[`present-lines.txt`](present-lines.txt) the first and last Present lines. The source log is
`~/dgx-gaming-work/evidence/OptiScaler-5120x1440-142657.log` (21 MB, not in git; SHA-256 in
`counts.txt`).

## Independent confirmation

The fork's author fixed the same thing later. At `a8a7a950` (2026-11-28) the DXVK branch counts
the frame, under the comment *"DXVK returns below before the native path advances the NR epoch."*
That excerpt is in `source-excerpts.txt`.

## The fix here

[`fix.diff`](fix.diff): count presented frames on the DXVK path. Applied by
`tools/patches/optiscaler-dxvk-frame-counter.py` from `tools/build-optiscaler-nr.sh`, on the
pinned `6cdb5f7` tree.

## What this does NOT show

- **That NR works on the DGX Spark.** The patched build has not been run in a game. With the
  counter fixed, the first NR evaluate will happen for the first time on this machine: a 165 MB
  CUDA-bearing snippet driven through FEX, vkd3d-proton and the NVX extensions. That step is still
  untested.
- That the image will be right when it runs. The fork passes render-size motion vectors; the
  official integration passes output-size ones.
- Anything about the pre-SR (`RunBeforeSR=true`) hang. That is a different path and is untouched.

## Correction this forces

`docs/dgx/DLSS5.md` said the post-SR pass was "inert" because the exposure scan rejected every
candidate and NR "cannot find anything to work on". That was an inference, and it was wrong. The
exposure scan was never the blocker (it only feeds a white-point estimate). The pass was never
evaluated at all.
