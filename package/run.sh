#!/bin/sh
# run.sh VERSION [VERSION ...]
#   Downloads Google's MediaPipe Tasks C vision prebuilt (library + headers) for
#   each VERSION (a release like 1.2.3 / 1.3.0, or a nightly date like 20261124)
#   from gs://mediapipe-assets/prebuilts/mediapipe_tasks_c/, builds iseg_repro.c
#   against it, and runs the four Interactive Segmenter cases on CPU.
#   Works on macOS arm64, Linux x86_64 and Linux arm64. Needs: cc, curl, python3.
#   Work files go to $WORK (default ./work). Masks land in $WORK/out/VERSION/.
set -eu
HERE=$(cd "$(dirname "$0")" && pwd)
WORK=${WORK:-$HERE/work}
BASE=https://storage.googleapis.com/mediapipe-assets/prebuilts/mediapipe_tasks_c
MODEL_URL=https://huggingface.co/litert-community/MediaPipe-InteractiveSegmenter-MagicTouch/resolve/61de3ef0dcf18e1ad21636bb206439dff5cf516d/interactive_segmentation.task
MODEL_SHA=38431bc66b883404e8397f74c3579404315b9b52b04a46c6346fe906a7309b03

case "$(uname -s)/$(uname -m)" in
  Darwin/arm64) PLAT=darwin_arm64; LIB=libmediapipe_tasks_vision.dylib ;;
  Linux/x86_64) PLAT=linux_x86_64; LIB=libmediapipe_tasks_vision.so ;;
  Linux/aarch64) PLAT=linux_arm64; LIB=libmediapipe_tasks_vision.so ;;
  *) echo "unsupported platform $(uname -s)/$(uname -m)"; exit 2 ;;
esac
sha() { if command -v sha256sum >/dev/null; then sha256sum "$1" | cut -d' ' -f1; else shasum -a 256 "$1" | cut -d' ' -f1; fi; }
fetch() { curl -sSfL --retry 5 --retry-all-errors --max-time 900 -o "$2.part" "$1" && mv "$2.part" "$2"; }

mkdir -p "$WORK/ref"
M=${MODEL:-$WORK/interactive_segmentation.task}
[ -f "$M" ] || fetch "$MODEL_URL" "$M"
[ "$(sha "$M")" = "$MODEL_SHA" ] || { echo "model sha mismatch"; exit 1; }
for f in "$HERE"/reference/*.f32.gz; do gunzip -c "$f" > "$WORK/ref/$(basename "$f" .gz)"; done

for V in "$@"; do
  D=$WORK/$V/$PLAT; O=$WORK/out/$V/$PLAT; mkdir -p "$D/lib" "$O"
  [ -f "$D/lib/$LIB" ] || fetch "$BASE/$V/vision/$PLAT/$LIB" "$D/lib/$LIB"
  for h in core/base_options.h core/common.h core/mp_status.h vision/core/image.h \
           vision/interactive_segmenter/interactive_segmenter.h; do
    mkdir -p "$D/include/$(dirname $h)"
    [ -f "$D/include/$h" ] || fetch "$BASE/$V/vision/include/$h" "$D/include/$h"
  done
  [ -f "$D/BUILD_INFO" ] || fetch "$BASE/$V/BUILD_INFO" "$D/BUILD_INFO" || true
  cc -O2 -std=c11 -Wall -Werror -I"$D/include" "$HERE/iseg_repro.c" -o "$D/iseg_repro" \
     -L"$D/lib" -lmediapipe_tasks_vision -lm -Wl,-rpath,"$D/lib"
  {
    echo "== $V $PLAT lib_sha256=$(sha "$D/lib/$LIB") $(grep -h piper_changelist "$D/BUILD_INFO" 2>/dev/null || true)"
    "$D/iseg_repro" "$M" "$HERE/inputs" "$WORK/ref" "$O" 2>"$O/stderr.log" | grep -v '^mask '
    for f in "$O"/*.f32; do echo "out_sha256 $(basename "$f") $(sha "$f")"; done
  } | tee "$O/result.txt"
done
