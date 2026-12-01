#!/bin/sh
# run_all.sh <harness binary> <models dir> <fixtures dir> <label> [iters]
# Runs the four tasks once each; prints "ROW <label> <task> <RESULT line>".
bin=$1 m=$2 f=$3 label=$4 iters=${5:-5}
run() {
  local task=$1; shift
  local out
  out=$("$bin" "$task" "$@" "$DELEGATE" "$iters" 2>"$LOGDIR/$label-$task.err")
  local rc=$?
  local line
  line=$(printf '%s\n' "$out" | grep '^RESULT' | tail -1)
  [ -z "$line" ] && line="RESULT status=CRASH rc=$rc last_err=\"$(grep -v '^$' "$LOGDIR/$label-$task.err" | tail -1 | tr -d '"' | cut -c1-300)\""
  echo "ROW $label $task $line"
}
: "${LOGDIR:=.}" "${DELEGATE:=gpu}"
run hand "$m/hand_landmarker.task" "$f/thumb_up.rgb" 382 406
run gesture "$m/gesture_recognizer.task" "$f/thumb_up.rgb" 382 406
run pose "$m/pose_landmarker_lite.task" "$f/pose.rgb" 1000 667
run face "$m/blaze_face_short_range.tflite" "$f/portrait-301x209.rgb" 301 209
