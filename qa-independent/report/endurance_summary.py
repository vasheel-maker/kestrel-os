#!/usr/bin/env python3
"""Summarise an endurance.tsv: duration, cycles, memory trend (least squares), errors."""
import csv, sys
rows = list(csv.DictReader(open(sys.argv[1]), delimiter="\t"))
f = lambda k: [float(r[k]) for r in rows if r.get(k) not in (None, "")]
t = [x / 3600 for x in f("t_s")]


def slope(y):
    n = len(y); mt = sum(t) / n; my = sum(y) / n
    den = sum((a - mt) ** 2 for a in t)
    return sum((a - mt) * (b - my) for a, b in zip(t, y)) / den if den else 0.0


used, avail, swap = f("mem_used_mb"), f("mem_avail_mb"), f("swap_mb")
print("samples %d, duration %.2f h, cycles %d" % (len(rows), t[-1], int(f("cycle")[-1])))
print("memory used: start %d MiB, end %d MiB, min %d, max %d, trend %+.1f MiB/h" % (used[0], used[-1], min(used), max(used), slope(used)))
print("memory available: min %d MiB; swap max %d MiB" % (min(avail), max(swap)))
print("Xorg RSS %d -> %d MiB (trend %+.1f/h); xfwm4 RSS %d -> %d MiB (trend %+.1f/h)" % (
    f("xorg_rss_mb")[0], f("xorg_rss_mb")[-1], slope(f("xorg_rss_mb")), f("xfwm4_rss_mb")[0], f("xfwm4_rss_mb")[-1], slope(f("xfwm4_rss_mb"))))
print("load1 max %.2f; processes %d -> %d" % (max(f("load1")), f("procs")[0], f("procs")[-1]))
print("failed units max %d; new journal errors (prio<=3) at end %d; core dumps %d" % (max(f("failed_units")), f("journal_err")[-1], max(f("coredumps"))))
print("journal %d -> %d MiB; root used %d -> %d MiB" % (f("journal_mb")[0], f("journal_mb")[-1], f("root_used_mb")[0], f("root_used_mb")[-1]))
