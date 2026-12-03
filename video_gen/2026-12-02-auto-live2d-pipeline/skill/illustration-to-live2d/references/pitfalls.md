# Field-tested pitfalls: single illustration → 2.5D Live2D

Every item below was hit while building the pipeline on three characters: a tall-proportioned
anime heroine, a thick-outline chibi mascot, and a tall whale-maid illustration (the demo). Items
marked **seen** were observed in a run; items marked **rule** are the step that prevents them.

## 1. The decomposer needs a part list

- **Seen**: the same layer-decomposition call returned **2 layers** (background + one whole
  character cutout) with no prompt and **16 layers** with a short part list.
- **Rule**: pass the anatomical part list as the prompt, back to front, in the words a Live2D
  rigger uses: `后发，尾巴，双腿，裙摆，围裙，身体，左手臂，右手臂，脖子，脸，眼睛，嘴巴，前发，头饰，耳朵`.
  Ask for "脸" and you get a complete featureless face oval — the base for expression patches.

## 2. HTTP 400 "image content could not be processed" is about the image, not the prompt

- **Seen**: a 1472×2616 image and a 1240×2204 image on a pure white background were both rejected;
  the same figure, downscaled and composited on a grey studio gradient, went through.
- **Rule**: `make_studio_bg.py` before the call — long side under ~2500 px, no pure white
  background, fixed 2:3 canvas with padding. Rejected calls were not billed; do not resend the
  same bytes.

## 3. Thick-outline chibi art does not split

- **Seen**: on a thick-ink chibi mascot the unprompted decomposer kept the whole character as one
  cutout and popped off only surface accessories (bows, badges), even on a second pass with the
  background already removed. Not retried with a part list.
- **Rule**: normal-proportion illustrations split cleanly. For a chibi, budget one cheap prompted
  call first; if it still comes back fused, fall back to local contour cuts for head / body /
  hair and keep the AI background and accessories.

## 4. Every layer comes cropped at its own scale

- **Seen**: part scales from **0.22× to 1.0×** (tail 0.645, neck 0.25, face oval 0.31, skirt 1.00).
- **Rule**: never place by translation only. Textured parts: SIFT similarity + RANSAC
  (`method: sift`, ratio 0.85, 3 px threshold, ≥ 8 inliers). Small parts: masked SSD in a tight
  window with a plausible scale range.

## 5. Featureless parts have no keypoints — and interior matching bulges

- **Seen**: SIFT found nothing on the neck and the face oval. On an earlier character the smooth
  face layer was matched by interior skin colour and landed at **0.39× instead of 0.285×**, so
  the lower-right cheek bulged past the jawline and covered the ear — the most visible defect of
  that run. On the face oval, connected components of "skin colour" failed too: eye and mouth
  strokes fragment the skin region into islands.
- **Rule**: neck and single ears → `edge` (alpha border vs. Sobel edges, `skip_top` for the edge
  hidden under the chin). Complete face oval → `cover`: skin must fall inside the oval, hair /
  background / collar outside, the lower border snapped to the jawline (`ymax`, `edge_w`).
  Smooth face skin with a jawline only → `jaw`. Always check `check_rebuild.png` at the cheek.

## 6. Fused layers and re-drawn parts

- **Seen**: both fin ears arrived as **one** layer with the left fin re-drawn larger; the mouth
  layer was re-rendered in other colours and did not match the source at all.
- **Rule**: `"split"` cuts a fused layer into connected components (left → right) and registers
  each piece on its own window with its own scale. A re-drawn part is dropped, and the missing
  piece is cut from the **source** by its difference against the featureless layer
  (`mouth_open` in `cut_patches.py`).

## 7. Neck gaps when the head moves

- **Seen**: on the first character the neck was cut tight under the chin and showed a flat cut
  edge as soon as the head tilted. Extending it by tiling the bottom (outline) row painted dark
  stripes.
- **Rule**: the neck is its own part, placed **behind the torso**, extended downward by repeating
  an interior row (`extend_bottom`, 30 px), and in the stage it blends from the head transform at
  the top to the body transform at the collar. Head rotation pivots at the neck base.

## 8. Shoulder and arm seams

- **Seen**: on the first character an arm layer placed above the torso showed its polygonal cut
  over the shoulder strap; behind the torso, the hand disappeared behind the hip.
- **Rule**: arms that do not need wide swings stay on one continuous mesh with the torso, or —
  as in the demo — separate arm parts rotate only ±0.02 rad about a shoulder pivot that sits
  inside the sleeve, so the cut stays hidden. For real swings split at the elbow (upper arm
  behind the strap, forearm in front of the hip) and feather the joint.

## 9. Expression edit registration

- **Seen**: the AI edit is "same framing" but not pixel-aligned (scale 0.4025 in the demo).
- **Rule**: generate the edit from a **square face crop**; register it with SIFT on the static
  region only (mask eyes and mouth) and require static mean abs diff under ~10 (demo 6.8 with
  482 / 1140 inliers). Then cut by per-pixel difference inside **two separate eye ROIs and one
  mouth ROI** — one box for both eyes dips into the mouth and the mouth vanishes on every blink.
  Dilate 14–18 px so no iris sliver survives under the closed lid, Gaussian-feather the alpha.

## 10. Blinks on an open mouth read as a yawn

- **Seen**: fixed-interval blinks landed on loud vowels. In the first render of the demo a blink
  in the last second landed on an open mouth because the voice line is voiced to its end.
- **Rule**: take blink times from `ffmpeg silencedetect` pauses **and** check `visemes.json`
  openness is 0 there. Nine blinks in the demo, all with the mouth closed.

## 11. The decomposer repaints the backdrop

- **Seen**: background layer vs. source backdrop, mean abs diff 1.77 on a character-free border
  frame — enough to see in a split screen.
- **Rule**: fit a per-channel linear map on the border frame (`register_layers.py` does it) so the
  puppet's backdrop matches the source.

## 12. Stage numbers

- **Seen**: exploded-view offsets written in screen px were added in bundle units and the parts
  barely moved (camera scale 0.245); the rig camera clipped the ahoge; captions ran under the
  branding watermark (bottom-right from x≈1480 at 1920 px).
- **Rule**: convert screen-px offsets with `/ camera scale`; fit the whole figure with a margin
  before adding a legend; keep caption pills left of x≈1450 and measure them in the browser.

## 13. One open-mouth patch is not five mouth shapes

- **Seen**: LPC formants give a usable A/I/U/E/O balance (demo line: 611 frames, 462 voiced) but
  all vowels come from one open-mouth patch warped around the mouth centre.
- **Rule**: fine for upper-body shots. A close-up dialogue needs two or three painted mouth
  shapes (closed, A, O) cross-faded by the same weights.

## 14. Small parts under bangs, and background removal

- **Seen**: thin brow strokes under bangs snapped onto eyelashes or dark collars; a standalone
  background-removal call timed out.
- **Rule**: brows get a tight window above the eyes or are dropped when mostly occluded. Skip the
  separate matting call — the decomposition separates the background itself.
