#!/bin/sh
# modes.sh <harness binary> <models> <fixtures> <plugin dir> <log dir> <prefix>
# Runs the four tasks in every mode. Linux and Android (adb shell) both use it.
bin=$1 m=$2 f=$3 plugin=$4 logs=$5 prefix=$6
here=$(cd "$(dirname "$0")" && pwd)
mkdir -p "$logs"
plugin_so=$(ls "$plugin"/*.so 2>/dev/null | head -1)
mode() {
  local label=$prefix-$1; shift
  echo "### mode $label: $*"
  [ -n "${ANDROID_LOGCAT:-}" ] && logcat -c
  env LOGDIR="$logs" "$@" sh "$here/run_all.sh" "$bin" "$m" "$f" "$label" 5
  [ -n "${ANDROID_LOGCAT:-}" ] && logcat -d | grep -aiE "litert|tflite|mediapipe|drift|egl|gles|accelerat|delegate|calculator|gpu" | cut -c19- > "$logs/$label.logcat.err"
  for e in "$logs/$label"-*.err "$logs/$label".logcat.err; do
    [ -f "$e" ] || continue
    echo "--- $(basename "$e") (key lines)"
    grep -aE "GL version|renderer|accelerator|Accelerator|registered|WebGPU|OpenCL|OpenGL|vkCreate|adapter|Failed|failed|rror|gpu130:|delegate|Delegate|GPU" "$e" | sort | uniq -c | sort -rn | head -14 | cut -c1-400
  done
}
R="force_gl_renderer=Mesa software rasterizer, renamed for a MediaPipe CI test"
mode cpu DELEGATE=cpu
mode gpu-asis DELEGATE=gpu "$R"
mode gpu-be1-opengl DELEGATE=gpu GPU130_BACKEND=1 "$R"
mode gpu-be2-opencl DELEGATE=gpu GPU130_BACKEND=2 "$R"
mode gpu-be3-webgpu DELEGATE=gpu GPU130_BACKEND=3 "$R"
mode gpu-norename DELEGATE=gpu
if [ -n "$plugin_so" ]; then
  mode gpu-libpath DELEGATE=gpu "LD_LIBRARY_PATH=$plugin:${LD_LIBRARY_PATH:-}" "$R"
  mode gpu-libpath-be3 DELEGATE=gpu GPU130_BACKEND=3 "LD_LIBRARY_PATH=$plugin:${LD_LIBRARY_PATH:-}" "$R"
  mode gpu-preload DELEGATE=gpu "GPU130_PRELOAD=$plugin_so" "$R"
  mode gpu-handle DELEGATE=gpu "GPU130_HANDLE_LIB=$plugin_so" "$R"
  mode gpu-handle-runtime DELEGATE=gpu "GPU130_HANDLE_LIB=$plugin_so" GPU130_RUNTIME_HANDLE=1 "$R"
fi
