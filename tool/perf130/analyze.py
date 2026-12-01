#!/usr/bin/env python3
"""Summarizes perf130 CSVs. Usage: analyze.py out_prefix file.csv [...]

Per (platform, task, ver, label): the median over processes of each metric,
plus the spread of the per-process values: the interquartile range when there
are 5+ processes, else min..max. A difference is called real only when the two
spreads do not overlap and |delta| >= 5% (10% for load).
Writes <prefix>-summary.csv and prints markdown tables.
"""
import csv
import statistics as st
import sys
from collections import defaultdict

prefix, files = sys.argv[1], sys.argv[2:]
rows = []
for f in files:
    rows += list(csv.DictReader(open(f)))

g = defaultdict(list)
fails = defaultdict(int)
for r in rows:
    if r["rep"] == "-1":
        continue
    key = (r["platform"], r["task"], r["ver"], r["label"])
    if r["ok"] != "1":
        fails[key] += 1
        continue
    g[key].append(r)


def med(key, col):
    v = [float(r[col]) for r in g.get(key, []) if r[col] not in ("nan", "")]
    return st.median(v) if v else float("nan")


def rng(key, col="median_ms"):
    v = [float(r[col]) for r in g.get(key, []) if r[col] not in ("nan", "")]
    if not v:
        return (float("nan"), float("nan"))
    if len(v) >= 5:
        q = st.quantiles(v, n=4, method="inclusive")
        return (q[0], q[2])
    return (min(v), max(v))


def verdict(ka, kb, col="median_ms", thr=0.05):
    a, b = med(ka, col), med(kb, col)
    if a != a or b != b or a == 0:
        return float("nan"), "n/a"
    d = (b - a) / a
    (alo, ahi), (blo, bhi) = rng(ka, col), rng(kb, col)
    sep = bhi < alo or blo > ahi
    if sep and abs(d) >= thr:
        tag = "FASTER" if d < 0 else "SLOWER"
        if d >= 0.15:
            tag = "REGRESSION>15%"
        if d <= -0.25:
            tag = "BIG WIN"
        return d, tag
    return d, "noise"


plats = sorted({k[0] for k in g} | {k[0] for k in fails})
tasks = []
for r in rows:
    if r["task"] not in tasks:
        tasks.append(r["task"])

out = csv.writer(open(prefix + "-summary.csv", "w", newline=""))
out.writerow(["platform", "task", "ver", "label", "n", "fails", "load_ms", "first_ms",
              "steady_median_ms", "steady_p90_ms", "steady_min_of_medians", "steady_max_of_medians"])
for k in sorted(set(g) | set(fails)):
    lo, hi = rng(k)
    out.writerow([*k, len(g.get(k, [])), fails.get(k, 0), f"{med(k, 'load_ms'):.2f}",
                  f"{med(k, 'first_ms'):.2f}", f"{med(k, 'median_ms'):.3f}",
                  f"{med(k, 'p90_ms'):.3f}", f"{lo:.3f}", f"{hi:.3f}"])


def f(x, p=1):
    return "nan" if x != x else f"{x:.{p}f}"


for p in plats:
    for lab in ("cpu", "gpu"):
        have = [t for t in tasks if (p, t, "1.2.3", lab) in g or (p, t, "1.3.0", lab) in g]
        if not have:
            continue
        print(f"\n### {p}, delegate {lab}: 1.2.3 vs 1.3.0 (median of per-process values; spread = IQR of per-process medians, min..max if n<5)\n")
        print("| task | n | load 1.2.3 / 1.3.0 ms | first 1.2.3 / 1.3.0 ms | steady 1.2.3 [spread] | steady 1.3.0 [spread] | steady delta | verdict | load delta |")
        print("|---|---|---|---|---|---|---|---|---|")
        for t in have:
            a, b = (p, t, "1.2.3", lab), (p, t, "1.3.0", lab)
            d, tag = verdict(a, b)
            dl, tagl = verdict(a, b, "load_ms", 0.10)
            alo, ahi = rng(a)
            blo, bhi = rng(b)
            n = f"{len(g.get(a, []))}/{len(g.get(b, []))}"
            fl = fails.get(a, 0) + fails.get(b, 0)
            if fl:
                n += f" ({fl} failed)"
            print(f"| {t} | {n} | {f(med(a, 'load_ms'))} / {f(med(b, 'load_ms'))} | "
                  f"{f(med(a, 'first_ms'))} / {f(med(b, 'first_ms'))} | "
                  f"{f(med(a, 'median_ms'), 2)} [{f(alo, 2)}..{f(ahi, 2)}] | "
                  f"{f(med(b, 'median_ms'), 2)} [{f(blo, 2)}..{f(bhi, 2)}] | "
                  f"{f(d * 100)}% | {tag} | {f(dl * 100)}% {tagl if tagl != 'noise' else ''} |")
    # Option effects on 1.3.0 (vs the 1.3.0 cpu run with fields left zero).
    labs = ["default", "t1", "t2", "t4", "t8", "x1", "t1x1", "t8x1"]
    have = [t for t in tasks if (p, t, "1.3.0", "cpu") in g]
    if have and any((p, t, "1.3.0", "t1") in g for t in have):
        print(f"\n### {p}, 1.3.0 option effects: steady median ms (delta vs 1.3.0 cpu with zeroed fields; * = outside noise)\n")
        print("| task | cpu (repo) | " + " | ".join(labs) + " |")
        print("|---|---|" + "---|" * len(labs))
        for t in have:
            base = (p, t, "1.3.0", "cpu")
            cells = []
            for l in labs:
                k = (p, t, "1.3.0", l)
                d, tag = verdict(base, k)
                cells.append(f"{f(med(k, 'median_ms'), 2)} ({'+' if d >= 0 else ''}{f(d * 100, 0)}%{'*' if tag != 'noise' and tag != 'n/a' else ''})")
            print(f"| {t} | {f(med(base, 'median_ms'), 2)} | " + " | ".join(cells) + " |")
    # GPU cache.
    have = [t for t in tasks if (p, t, "1.3.0", "gpu-cache-cold") in g]
    if have:
        print(f"\n### {p}, 1.3.0 Metal GPU cache: load / first ms (no cache vs empty dir vs populated dir)\n")
        print("| task | gpu no cache | cache cold | cache warm | warm vs no-cache load |")
        print("|---|---|---|---|---|")
        for t in have:
            a, c, w = (p, t, "1.3.0", "gpu"), (p, t, "1.3.0", "gpu-cache-cold"), (p, t, "1.3.0", "gpu-cache-warm")
            d, tag = verdict(a, w, "load_ms", 0.10)
            print(f"| {t} | {f(med(a, 'load_ms'))} / {f(med(a, 'first_ms'))} | {f(med(c, 'load_ms'))} / {f(med(c, 'first_ms'))} | "
                  f"{f(med(w, 'load_ms'))} / {f(med(w, 'first_ms'))} | {f(d * 100)}% {tag} |")
