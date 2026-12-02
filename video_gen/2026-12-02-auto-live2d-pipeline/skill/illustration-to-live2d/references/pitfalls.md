# Field-Tested Pitfalls & Fixes (Single Illustration -> 2.5D Live2D)

Every pitfall below was encountered while building and verifying the pipeline on two contrasting character styles (a tall-proportioned anime heroine and a thick-outline chibi mascot).

## 1. General AI Layer Decomposition Behaves Differently on Chibi vs. Tall Anime

- **Symptom**: On a tall character with a plain background, general `layer_decompose` splits 12 anatomical parts (back hair, torso, arms, skirt, legs, neck, face, eyes, brows, mouth, front hair). On a thick-outline chibi illustration, the same model keeps the entire character fused as 1 transparent cutout and only pops off small surface accessories (bows, badges, gems)—even on a second pass with the background already removed.
- **Root cause**: General image decomposers segment visually separable objects/overlays rather than anime rigging anatomy; continuous black ink outlines glue chibi head, hair, and torso together.
- **Fix**: Inspect the returned contact sheet first. When the body stays fused, use a **hybrid split**: keep the AI-separated background + floating accessories (the second pass cleanly inpaints underneath the accessories!), then perform clean contour segmentation on the cutout for `head`, `body`, `back_hair`, and `tail`.

## 2. Decomposed Layers Arrive at Arbitrary Scales (0.25x – 1.0x)

- **Symptom**: Translation-only template matching places eyes, arms, and accessories in completely wrong positions.
- **Root cause**: Each returned PNG is cropped and independently rescaled rather than exported on the source canvas.
- **Fix**: Use scale-invariant SIFT + RANSAC similarity (`estimateAffinePartial2D`) for textured layers and bounded multi-scale masked SSD (`TM_CCORR`) for small parts with few keypoints.

## 3. Smooth Face-Skin Layer Scaling Bug ("Swollen Cheek Bulge")

- **Symptom**: After assembly, the lower-right cheek bulges far past the jawline and covers the ear and neck.
- **Root cause**: Matching a nearly uniform skin-colored face layer by interior pixel color alone allows a scaled-up copy (e.g. `0.39x` instead of `0.285x`, +37% oversized) to swallow the interior skin template with low color error while ignoring silhouette boundaries.
- **Fix**: Never align smooth face-skin layers by interior color alone. Match the **lower jawline alpha border against the original image's Sobel luminance edges** (ignoring the forehead hidden under bangs), or preserve the 1:1 head silhouette from the cutout.

## 4. Neck Flat-Cut Edge & Gap When Head Tilts or Nods

- **Symptom**: On head tilt or close-up nod, a sharp horizontal flat cut or dark gap appears between the chin and the top of the neck.
- **Root cause**: The split neck layer terminates right at the static chin shadow line with zero upward margin behind the jaw.
- **Fix**: Extend/inpaint the upper neck or collar backing 30–40 px upward behind the chin before compositing (`extend_layer_inward`), and bind the head rotation pivot to the moving top of the torso transform rather than a fixed canvas coordinate.

## 5. Shoulder & Left-Arm Cut Seam Over Torso Straps

- **Symptom**: A polygonal pale-skin facet or dark gap shows along the shoulder where an independently split arm overlaps a dark outfit strap.
- **Root cause**: Placing a split arm above the torso keeps the forearm/hand in front of the skirt/hip, but exposes its polygonal top cut over the shoulder strap; placing it behind fixes the shoulder but clips the hand behind the hip.
- **Fix**: When arms do not require wide independent animation (e.g. hands clasped or resting), keep torso + arms as one continuous mesh layer so shoulder seams cannot exist. If arms must swing independently, split at the elbow (upper arm behind strap, forearm in front of hip) and apply soft alpha feathering at the joint.

## 6. Thin Occluded Parts (Brows Under Bangs) Snap to Lashes or Collars

- **Symptom**: Multi-scale masked SSD matches thin dark brow strokes onto thick upper eyelashes or dark clothing collars.
- **Root cause**: Hair bangs occlude 50–80% of the brow strokes in the original illustration, leaving too little unoccluded signal for raw RGB matching.
- **Fix**: Restrict the search window strictly above the detected eye bounding box, or omit/bake heavily occluded brows into the head layer.

## 7. Dedicated Background-Removal Endpoint Timeouts

- **Symptom**: Standalone matting/remove-background calls fail with upstream download or TLS timeouts.
- **Fix**: Skip the separate matting call and send the opaque original directly to `layer_decompose`, which outputs the background as layer 1 and transparent RGBA character layers on top.

## 8. Expression Patch Bleed & Uncovered Iris Slivers

- **Symptom**: A single rectangular eye ROI dips down into the mouth, making the mouth disappear during a blink; or too high a diff threshold leaves a thin crescent of blue iris peeking beneath the closed eyelid.
- **Fix**: Extract left and right eyes from **two independent eye ROIs** with a lower diff threshold (`10–12`) and generous elliptical dilation (`16–20 px`) before Gaussian feathering, keeping the mouth ROI strictly separate.

## 9. Blinks Landing on Wide-Open Mouth ("Yawning Look")

- **Symptom**: Periodic blinks collide with loud vowels mid-sentence, making the character look like they are yawning or wincing.
- **Fix**: Run `ffmpeg silencedetect` on the voice WAV and place every blink timestamp inside an inter-clause silence pause (mouth closed).

## 10. Formant Lip-Sync & Single-Mouth-Patch Limits

- **Symptom**: LPC F1/F2 formant extraction is lightweight and real-time, but vowel counts can bias toward open vowels (`A`/`U`) depending on voice timbre, and a single open-mouth image cannot truly change tongue/teeth geometry across `A/I/U/E/O`.
- **Fix**: Modulate horizontal/vertical mouth scale around the mouth centroid per vowel weight (`A` taller, `O/U` narrower/rounder, `E/I` wider), or generate 2–3 distinct mouth patches (`closed`, `A`, `O`) if close-up dialogue is the primary shot.
