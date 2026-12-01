#!/usr/bin/env python3
"""perf130 driver: runs bench_<family>_<ver> over tasks x configs x reps.

Every measurement is a fresh process. Within a repetition the runs of all
configs and both versions for one task are shuffled, so 1.2.3 and 1.3.0
alternate and share the same background noise. One discarded warm-up run per
task and version fills the page cache first.
"""
import argparse
import csv
import os
import platform
import random
import shutil
import subprocess
import sys
import time

HEADER = ("ver,task,delegate,threads,xnn,cache,label,ok,load_ms,first_ms,"
          "median_ms,p90_ms,min_ms,mean_ms,iters,dlopen_ms,check,error").split(",")

ITERS = {"interactive_segmenter": 8, "decision_maker": 10,
         "interactive_segmenter_legacy": 15}

# (label, versions, delegate, threads, xnn)
CPU_CONFIGS = [
    ("cpu", ("123", "130"), "cpu", -1, -1),          # what the Dart packages send
    ("default", ("123", "130"), "default", -1, -1),  # MP_DELEGATE_DEFAULT
    ("t1", ("130",), "cpu", 1, -1),
    ("t2", ("130",), "cpu", 2, -1),
    ("t4", ("130",), "cpu", 4, -1),
    ("t8", ("130",), "cpu", 8, -1),
    ("x1", ("130",), "cpu", -1, 1),
    ("t1x1", ("130",), "cpu", 1, 1),
    ("t8x1", ("130",), "cpu", 8, 1),
]
GPU_CONFIGS = [
    ("gpu", ("123", "130"), "gpu", -1, -1),
]


def lib_name(fam):
    s = platform.system()
    if s == "Darwin":
        return f"libmediapipe_tasks_{fam}.dylib"
    if s == "Windows":
        return f"mediapipe_tasks_{fam}.dll"
    return f"libmediapipe_tasks_{fam}.so"


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--bindir", required=True)
    ap.add_argument("--lib123", required=True)
    ap.add_argument("--lib130", required=True)
    ap.add_argument("--models", required=True)
    ap.add_argument("--data", required=True)
    ap.add_argument("--tasks", default=os.path.join(os.path.dirname(__file__), "tasks.txt"))
    ap.add_argument("--only", default="", help="comma-separated task names")
    ap.add_argument("--skip", default="", help="comma-separated task names")
    ap.add_argument("--out", required=True)
    ap.add_argument("--reps", type=int, default=5)
    ap.add_argument("--iters", type=int, default=30)
    ap.add_argument("--gpu", action="store_true")
    ap.add_argument("--no-cpu-matrix", action="store_true")
    ap.add_argument("--cache-root", default="")
    ap.add_argument("--platform", default=platform.system().lower() + "-" + platform.machine().lower())
    ap.add_argument("--timeout", type=int, default=300)
    ap.add_argument("--seed", type=int, default=130)
    a = ap.parse_args()
    for k in ("bindir", "lib123", "lib130", "models", "data"):
        setattr(a, k, os.path.abspath(getattr(a, k)))

    exe = ".exe" if platform.system() == "Windows" else ""
    only = set(filter(None, a.only.split(",")))
    skip = set(filter(None, a.skip.split(",")))
    tasks = []
    for line in open(a.tasks):
        line = line.strip()
        if not line or line.startswith("#"):
            continue
        t, fam, model, inp, gpu_ok = line.split()
        if (only and t not in only) or t in skip:
            continue
        tasks.append((t, fam, model, inp, gpu_ok == "1"))

    rnd = random.Random(a.seed)
    cache_root = a.cache_root or os.path.join(os.path.dirname(os.path.abspath(a.out)), "gpucache")
    f = open(a.out, "a", newline="")
    w = csv.writer(f)
    if f.tell() == 0:
        w.writerow(["platform", "rep"] + HEADER)

    def run(t, fam, model, inp, ver, deleg, th, xnn, iters, cache="-", label=""):
        cmd = [os.path.join(a.bindir, f"bench_{fam}_{ver}{exe}"), t,
               os.path.join(a.lib123 if ver == "123" else a.lib130, lib_name(fam)),
               os.path.join(a.models, model),
               os.path.join(a.data, inp) if inp != "-" else "-",
               deleg, str(th), str(xnn), str(iters), cache, label]
        try:
            p = subprocess.run(cmd, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL,
                               timeout=a.timeout, text=True)
            line = [l for l in p.stdout.splitlines() if l.count(",") >= 16]
            if line:
                return next(csv.reader([line[-1]]))
            row = ["1.2.3" if ver == "123" else "1.3.0", t, deleg, str(th), str(xnn),
                   "none" if cache == "-" else "dir", label, "0"] + ["nan"] * 7 + \
                  ["0", "nan", "", f"crash exit {p.returncode}"]
            return row
        except subprocess.TimeoutExpired:
            return ["1.2.3" if ver == "123" else "1.3.0", t, deleg, str(th), str(xnn),
                    "none" if cache == "-" else "dir", label, "0"] + ["nan"] * 7 + \
                   ["0", "nan", "", "timeout"]

    t_start = time.time()
    # Warm-up: page cache, first-ever GPU shader compile etc. Recorded as rep -1.
    for (t, fam, model, inp, gpu_ok) in tasks:
        for ver in ("123", "130"):
            w.writerow([a.platform, -1] + run(t, fam, model, inp, ver, "cpu", -1, -1, 2, "-", "warmup"))
            if a.gpu and gpu_ok:
                w.writerow([a.platform, -1] + run(t, fam, model, inp, ver, "gpu", -1, -1, 2, "-", "warmup-gpu"))
        f.flush()
    print(f"warm-up done in {time.time() - t_start:.0f}s", flush=True)

    for rep in range(a.reps):
        for (t, fam, model, inp, gpu_ok) in tasks:
            iters = ITERS.get(t, a.iters)
            jobs = []
            if not a.no_cpu_matrix:
                for (label, vers, deleg, th, xnn) in CPU_CONFIGS:
                    for ver in vers:
                        jobs.append((ver, deleg, th, xnn, "-", label))
            if a.gpu and gpu_ok:
                for (label, vers, deleg, th, xnn) in GPU_CONFIGS:
                    for ver in vers:
                        jobs.append((ver, deleg, th, xnn, "-", label))
            rnd.shuffle(jobs)
            if a.gpu and gpu_ok:
                # GPU cache pair for 1.3.0: cold (fresh empty dir) then warm
                # (same dir), kept adjacent on purpose.
                d = os.path.join(cache_root, f"{t}-rep{rep}")
                shutil.rmtree(d, ignore_errors=True)
                os.makedirs(d, exist_ok=True)
                jobs.insert(rnd.randrange(len(jobs) + 1), ("130", "gpu", -1, -1, d, "gpu-cache-cold|gpu-cache-warm"))
            for (ver, deleg, th, xnn, cache, label) in jobs:
                if "|" in label:
                    cold, warm = label.split("|")
                    w.writerow([a.platform, rep] + run(t, fam, model, inp, ver, deleg, th, xnn, iters, cache, cold))
                    w.writerow([a.platform, rep] + run(t, fam, model, inp, ver, deleg, th, xnn, iters, cache, warm))
                else:
                    w.writerow([a.platform, rep] + run(t, fam, model, inp, ver, deleg, th, xnn, iters, cache, label))
            f.flush()
        print(f"rep {rep} done at {time.time() - t_start:.0f}s", flush=True)
    f.close()


if __name__ == "__main__":
    main()
