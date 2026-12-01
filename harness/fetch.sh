#!/usr/bin/env bash
# fetch.sh <out dir> <platform: linux_x86_64|linux_arm64|android_x86_64>
# Downloads the MediaPipe 1.3.0 vision library, the four models and the
# official LiteRT GPU accelerator for the platform, and prints sha256s.
set -euo pipefail
out=$1 plat=$2
mkdir -p "$out/lib" "$out/models" "$out/plugin"
get() { for i in 1 2 3 4; do curl -fsSL --retry 3 -o "$2" "$1" && return 0; sleep 10; done; return 1; }
get "https://storage.googleapis.com/mediapipe-assets/prebuilts/mediapipe_tasks_c/1.3.0/vision/$plat/libmediapipe_tasks_vision.so" "$out/lib/libmediapipe_tasks_vision.so"
HF=https://huggingface.co/litert-community
get $HF/MediaPipe-FaceDetector-BlazeFace-Short-Range/resolve/1ab2d0325e858c9aa0bbf89e85a759ec7e394f25/blaze_face_short_range.tflite "$out/models/blaze_face_short_range.tflite"
get $HF/MediaPipe-HandLandmarker-Full/resolve/74806d5014cdd5bd6ce94a80a0e4e93ae4cf2f9b/hand_landmarker.task "$out/models/hand_landmarker.task"
get $HF/MediaPipe-GestureRecognizer/resolve/cdc67a52ca3c423d75bb32c5e636a94a2163cf73/gesture_recognizer.task "$out/models/gesture_recognizer.task"
get $HF/MediaPipe-PoseLandmarker-Lite/resolve/105f65fd3484e46a25fe517a3722932d4392083c/pose_landmarker_lite.task "$out/models/pose_landmarker_lite.task"
cat > "$out/models.sha256" <<SHA
b4578f35940bf5a1a655214a1cce5cab13eba73c1297cd78e1a04c2380b0152f  $out/models/blaze_face_short_range.tflite
fbc2a30080c3c557093b5ddfc334698132eb341044ccee322ccf8bcf3607cde1  $out/models/hand_landmarker.task
97952348cf6a6a4915c2ea1496b4b37ebabc50cbbf80571435643c455f2b0482  $out/models/gesture_recognizer.task
59929e1d1ee95287735ddd833b19cf4ac46d29bc7afddbbf6753c459690d574a  $out/models/pose_landmarker_lite.task
SHA
sha256sum -c "$out/models.sha256"
case $plat in
  android_*)
    abi=${plat#android_}
    get https://dl.google.com/dl/android/maven2/com/google/ai/edge/litert/litert-gpu/2.4.1/litert-gpu-2.4.1.aar "$out/litert-gpu-2.4.1.aar"
    (cd "$out" && unzip -o -q litert-gpu-2.4.1.aar "jni/$abi/*" LICENSE THIRD_PARTY_NOTICE.txt -d aar || unzip -o -q litert-gpu-2.4.1.aar "jni/$abi/*" -d aar)
    cp "$out/aar/jni/$abi/"*.so "$out/plugin/"
    ;;
  linux_*)
    arch=${plat#linux_}; [ "$arch" = arm64 ] && arch=aarch64
    url=$(python3 -I -c "
import json,sys,urllib.request
d=json.load(urllib.request.urlopen('https://pypi.org/pypi/ai-edge-litert/2.4.1/json'))
print([u['url'] for u in d['urls'] if 'cp312' in u['filename'] and u['filename'].endswith('$arch.whl')][0])")
    echo "wheel: $url"
    get "$url" "$out/litert.whl"
    (cd "$out" && unzip -o -q litert.whl 'ai_edge_litert/libLiteRtWebGpuAccelerator.so' 'ai_edge_litert/libLiteRt.so' -d whl)
    cp "$out/whl/ai_edge_litert/libLiteRtWebGpuAccelerator.so" "$out/plugin/"
    ;;
esac
echo "== sha256"
sha256sum "$out"/lib/*.so "$out"/plugin/*.so "$out"/*.aar "$out"/*.whl 2>/dev/null || true
ls -l "$out/plugin"
