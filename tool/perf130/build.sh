#!/bin/sh
# Builds bench_<family>_<ver> for 1.2.3 and 1.3.0. Usage: build.sh <outdir> [cxx]
set -e
here=$(cd "$(dirname "$0")" && pwd)
out=$1; cxx=${2:-c++}
mkdir -p "$out"
ext=""; case "$(uname -s)" in MINGW*|MSYS*|CYGWIN*) ext=.exe;; esac
for fam in vision text audio decision; do
  F=$(echo $fam | tr a-z A-Z)
  $cxx -std=c++17 -O2 -DFAM_$F -I"$here/inc123" "$here/bench.cc" -o "$out/bench_${fam}_123$ext" ${LDLIBS}
  $cxx -std=c++17 -O2 -DFAM_$F -DMP130 -I"$here/inc130" "$here/bench.cc" -o "$out/bench_${fam}_130$ext" ${LDLIBS}
done
echo built
