#!/bin/sh
# option_matrix.sh VERSION... : for each MediaPipe Tasks C prebuilt VERSION, build
# iseg_opts.c and run the Interactive Segmenter cases on CPU with
# MpBaseOptions.cpu_use_xnnpack unset/false/true and cpu_num_threads 1/2/4/8
# (fields exist only in headers from ~20261118). Prints one line per config with
# the combined sha256 of the four masks, so configs can be compared exactly.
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
  *) echo "unsupported"; exit 2 ;;
esac
sha() { if command -v sha256sum >/dev/null; then sha256sum "$1" | cut -d' ' -f1; else shasum -a 256 "$1" | cut -d' ' -f1; fi; }
fetch() { curl -sSfL --retry 5 --retry-all-errors --max-time 900 -o "$2.part" "$1" && mv "$2.part" "$2"; }
mkdir -p "$WORK/ref"
M=$WORK/interactive_segmentation.task
[ -f "$M" ] || fetch "$MODEL_URL" "$M"
[ "$(sha "$M")" = "$MODEL_SHA" ] || { echo "model sha mismatch"; exit 1; }
for f in "$HERE"/reference/*.f32.gz; do gunzip -c "$f" > "$WORK/ref/$(basename "$f" .gz)"; done
TABLE=$WORK/out/table.txt; mkdir -p "$WORK/out"; : > "$TABLE"
for V in "$@"; do
  D=$WORK/$V/$PLAT; mkdir -p "$D/lib"
  [ -f "$D/lib/$LIB" ] || fetch "$BASE/$V/vision/$PLAT/$LIB" "$D/lib/$LIB"
  for h in core/base_options.h core/common.h core/mp_status.h vision/core/image.h \
           vision/interactive_segmenter/interactive_segmenter.h; do
    mkdir -p "$D/include/$(dirname $h)"
    [ -f "$D/include/$h" ] || fetch "$BASE/$V/vision/include/$h" "$D/include/$h"
  done
  [ -f "$D/BUILD_INFO" ] || fetch "$BASE/$V/BUILD_INFO" "$D/BUILD_INFO" || true
  DEF=""; grep -q cpu_use_xnnpack "$D/include/core/base_options.h" && DEF=-DHAVE_CPU_OPTS
  cc -O2 -std=c11 -Wall -Werror $DEF -I"$D/include" "$HERE/iseg_opts.c" -o "$D/iseg" \
     -L"$D/lib" -lmediapipe_tasks_vision -lm -Wl,-rpath,"$D/lib"
  CL=$(grep -h piper_changelist "$D/BUILD_INFO" 2>/dev/null | cut -d= -f2 || true)
  one() { L=$1; shift; O=$WORK/out/$V/$L; mkdir -p "$O"
    env "$@" "$D/iseg" "$M" "$HERE/inputs" "$WORK/ref" "$O" > "$O/result.txt" 2>"$O/stderr.log"
    S=$(cat "$O/blank.f32" "$O/raw-dog.f32" "$O/raw-lasso-unfinished.f32" "$O/file-cat.f32" | { if command -v sha256sum >/dev/null; then sha256sum; else shasum -a 256; fi; } | cut -c1-16)
    printf '%-9s cl=%-10s %-8s masks_sha=%s %s\n' "$V" "$CL" "$L" "$S" "$(grep -h '^cpu_use' "$O/result.txt" || echo 'no cpu fields')" | tee -a "$TABLE"; }
  one default
  if [ -n "$DEF" ]; then
    one xnn0 ISEG_XNN=0; one xnn1 ISEG_XNN=1
    for t in 1 2 4 8; do one xnn0_t$t ISEG_XNN=0 ISEG_THREADS=$t; one xnn1_t$t ISEG_XNN=1 ISEG_THREADS=$t; done
  fi
done
echo; echo "== distinct mask sets on $PLAT"; awk '{print $4}' "$TABLE" | sort | uniq -c
