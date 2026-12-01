#!/bin/sh
# tools/fingerprint.sh VERSION [VERSION ...]   (run ../run.sh with the same versions first)
#   Builds the probe bundle, runs it through each version's iseg_repro, and
#   matches the encoder values against public LiteRT's kernel families.
#   Needs python3 with numpy and ai-edge-litert (pip install ai-edge-litert numpy).
set -eu
HERE=$(cd "$(dirname "$0")" && pwd); WORK=${WORK:-$HERE/../work}
M=${MODEL:-$WORK/interactive_segmentation.task}
case "$(uname -s)/$(uname -m)" in
  Darwin/arm64) PLAT=darwin_arm64 ;; Linux/x86_64) PLAT=linux_x86_64 ;; Linux/aarch64) PLAT=linux_arm64 ;;
esac
PY=${PYTHON:-python3}
$PY -I "$HERE/fingerprint.py" make "$M" "$HERE/dec_feat0.tflite" "$WORK/probe.task"
for V in "$@"; do
  mkdir -p "$WORK/probe/$V"
  "$WORK/$V/$PLAT/iseg_repro" "$WORK/probe.task" "$HERE/../inputs" "$WORK/ref" "$WORK/probe/$V" > "$WORK/probe/$V/log.txt" 2>&1
done
$PY -I "$HERE/fingerprint.py" compare "$M" "$WORK/probe" "$@" | tee "$WORK/probe/fingerprint.txt"
