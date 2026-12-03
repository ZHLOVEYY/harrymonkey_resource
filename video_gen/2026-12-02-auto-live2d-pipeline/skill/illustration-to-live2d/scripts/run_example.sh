#!/usr/bin/env bash
# Chains the local half of the pipeline: register parts -> cut patches -> static site -> frame-exact
# capture -> voice mix -> mp4. The paid model calls (decompose, expression edit, TTS) are not in
# here; their outputs are expected on disk (see SKILL.md steps 1 and 3).
#
# Needs python3 with numpy + opencv-python-headless, node with playwright-core (set NODE_PATH to a
# folder whose node_modules holds playwright-core when it is not resolvable from here), ffmpeg.
#
#   STAGE_PORT=<free port> run_example.sh site            register + patches + static site
#   STAGE_PORT=<free port> run_example.sh stage           refresh the static site only
#   STAGE_PORT=<free port> run_example.sh test [times]    capture check frames "t1,t2,..." into $OUT/test
#   STAGE_PORT=<free port> run_example.sh full            capture $DUR seconds, mix the voice, mux $OUT/demo.mp4
#
# Layout under ROOT (default: current folder):
#   inputs/<source>.png     studio canvas the parts were split from
#   build/parts/L01..png    decomposer output
#   build/expr/*.png        closed-eyes + closed-mouth edit
#   build/audio/line.wav    voice line
#   $OUT (default build/bundle)
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
SKILL=$(cd "$HERE/.." && pwd)
ROOT=${ROOT:-$PWD}
OUT=${OUT:-$ROOT/build/bundle}
CFG=${CFG:-$ROOT/examples}
PORT=${STAGE_PORT:?set STAGE_PORT to a free local port}
DUR=${DUR:-31.6}
PY=${PYTHON:-python3}

site() {
  "$PY" "$HERE/register_layers.py" "$CFG/assemble.json"
  "$PY" "$HERE/cut_patches.py" "$CFG/patches.json"
  stage
}
stage() {
  mkdir -p "$OUT/site/layers"
  rm -f "$OUT"/site/layers/*.png
  cp "$SKILL/templates/index.html" "$SKILL/templates/stage.js" "$OUT/rig.json" "$OUT/bg.png" "$OUT/site/"
  [ -f "$ROOT/build/audio/visemes.json" ] && cp "$ROOT/build/audio/visemes.json" "$OUT/site/"
  cp "$OUT"/layers/*.png "$OUT/site/layers/"
  cp "$SRC" "$OUT/site/orig.png"
}
serve() {
  "$PY" -m http.server "$PORT" --bind localhost --directory "$OUT/site" > "$OUT/server.log" 2>&1 &
  SRV=$!
  trap 'kill "$SRV" 2>/dev/null || true' EXIT
  sleep 1
}
capture() { node "$HERE/capture.mjs" "http://localhost:$PORT/index.html" "$@"; }
SRC=${SRC:?set SRC to the studio canvas, copied into the site as orig.png}

case "${1:-full}" in
  site) site ;;
  stage) stage ;;
  test)
    stage; serve
    rm -rf "$OUT/test"
    capture 0 "$OUT/test" 1920x1080 "${2:-0.6,7.0,12.6,24.2}"
    ;;
  full)
    stage; serve
    rm -rf "$OUT/capture"
    capture "$DUR" "$OUT/capture" 1920x1080
    # voice: first clause under the intro (0.15 s), full line under the last shot (21.0 s)
    A="$ROOT/build/audio/line.wav"
    ffmpeg -y -loglevel error -i "$A" -i "$A" -filter_complex \
      "[0:a]atrim=0:2.7,afade=t=out:st=2.55:d=0.15,adelay=150|150[a1];[1:a]adelay=21000|21000[a2];[a1][a2]amix=inputs=2:normalize=0,alimiter=limit=0.95[a]" \
      -map "[a]" -c:a aac -b:a 192k "$OUT/audio/mixed.m4a"
    ffmpeg -y -loglevel error -framerate 30 -i "$OUT/capture/frames/%05d.jpg" -i "$OUT/audio/mixed.m4a" \
      -c:v libx264 -pix_fmt yuv420p -crf 18 -preset medium -c:a copy -shortest "$OUT/demo.mp4"
    ffprobe -v error -show_entries format=duration,size -of default=nw=1 "$OUT/demo.mp4"
    ;;
  *) echo "usage: run_example.sh site|stage|test [times]|full"; exit 1 ;;
esac
