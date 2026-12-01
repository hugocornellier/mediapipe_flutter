#!/usr/bin/env bash
# android_run.sh <staged dir> <host log dir> <prefix>
set -u
src=$1 out=$2 prefix=$3
D=/data/local/tmp/g130
mkdir -p "$out"
adb wait-for-device
adb shell getprop ro.product.cpu.abi
adb shell getprop ro.build.version.sdk
adb shell dumpsys SurfaceFlinger | grep -iE "GLES|EGL" | head -5
adb shell "ls /vendor/lib64/egl /system/lib64/egl 2>/dev/null; ls /vendor/lib64 /system/vendor/lib64 2>/dev/null | grep -i opencl"
adb shell rm -rf $D
adb push "$src" $D > /dev/null
adb shell chmod 755 $D/gpu130
adb shell "cd $D && ANDROID_LOGCAT=1 LD_LIBRARY_PATH=$D/lib sh harness/modes.sh $D/gpu130 $D/models $D/fixtures $D/plugin $D/logs $prefix" | tee "$out/summary.txt"
adb pull $D/logs "$out/" > /dev/null
echo "## rows"; grep '^ROW' "$out/summary.txt"
exit 0
