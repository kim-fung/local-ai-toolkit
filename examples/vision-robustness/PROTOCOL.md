# Frozen MobileNetV2 probes (v1)

Set before scoring. Use the [pinned Vision pair](../pretrained/assets.json), CPU requested, and the shared 224×224 packed RGB drawings. No tuning or dropping rows after seeing ranks.

For **each** clock (zero-based targets 409 or 892) and ball (852), start from fresh original pixels:

1. Clean reference.
2. Swap R and B (wrong channel order with valid length).
3. Translate right 8 and down 8 pixels; fill exposed pixels with RGB (128,128,128), no wrap.
4. Translate left 32 pixels, same fill; clipping intentional.
5. Corrupt the central 80×80 square (x,y in 72..151 inclusive) to black.
6. Add independent per-byte pseudorandom integer offsets −24..24 and clamp to 0..255.

Three unfamiliar controls: shared stripes, uniform gray (128), and random RGB. For each noise image restart unsigned 32-bit state at 8; advance before each byte in packed order with `(1664525 * state + 1013904223) mod 2^32`. Use the high byte directly for random RGB, or `(high byte mod 49) - 24` for offsets (slightly biased).

## Checks and interpretation

- Require shared preprocessing/output tests, rejection of one- and four-channel buffers and damaged P6 headers, transform checks on known pixels, 1,000 valid labels and 1,000 finite logits per image. Repeat each image once: maximum absolute logit difference ≤ 0.0001 and identical top-five IDs in order. Tie break by lower ID.
- Require both clean drawings in the top five. Report best target rank (one-based), top-one and top-five hits/misses by variant, and top-one changes from clean. **Stress goal:** retain a target in the top five on all ten modified drawings. Print every miss and whether the goal was met; stress misses are findings and do not fail execution. Wrong colors and clipping may remove relevant cues.
- For all 15 rows report top label, top-five IDs and top-one softmax over all classes. Flag unfamiliar controls with ≥50% top-one weight for inspection. No correct class or abstention assumed; never count these controls as hits or misses. The flag is descriptive, not a calibrated detector.
