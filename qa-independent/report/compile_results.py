#!/usr/bin/env python3
"""Compile audit evidence into machine-readable results.

  compile_results.py EVIDENCE-RUNS-DIR OUT-DIR [run-id ...]

Reads every results.tsv under the given runs (automatic checks from the static
analysis and the in-guest probe) plus report/manual-results.tsv (results
decided by the auditor from screenshots, logs and documents, each with its
evidence path). Writes results.json, results.csv, junit.xml and coverage.md.
Classes: PASS FAIL BLOCKED NOT_RUN NOT_APPLICABLE HW_REQUIRED (INFO = measurement).
"""
import collections, csv, glob, json, os, sys
from xml.sax.saxutils import escape

runs_dir, out = sys.argv[1], sys.argv[2]
want = set(sys.argv[3:])
os.makedirs(out, exist_ok=True)
rows = []
for f in sorted(glob.glob(os.path.join(runs_dir, "*", "**", "results.tsv"), recursive=True)):
    rel = os.path.relpath(f, runs_dir)
    run = rel.split(os.sep)[0]
    if want and run not in want:
        continue
    parts = rel.split(os.sep)
    config = parts[1]
    mode = parts[-2] if parts[-2] != config else "static"
    for line in open(f, encoding="utf-8", errors="replace"):
        p = line.rstrip("\n").split("\t")
        if len(p) < 3:
            continue
        rows.append({"id": p[0], "component": p[1], "result": p[2], "detail": p[3] if len(p) > 3 else "",
                     "config": config, "mode": mode, "run": run, "source": "automatic",
                     "evidence": os.path.dirname(rel)})
man = os.path.join(os.path.dirname(os.path.abspath(__file__)), "manual-results.tsv")
if os.path.exists(man):
    for r in csv.DictReader(open(man, encoding="utf-8"), delimiter="\t"):
        r["source"] = "auditor"
        rows.append(r)

json.dump(rows, open(os.path.join(out, "results.json"), "w"), indent=1, ensure_ascii=False)
keys = ["id", "component", "result", "config", "mode", "run", "source", "evidence", "detail"]
with open(os.path.join(out, "results.csv"), "w", newline="", encoding="utf-8") as fh:
    w = csv.DictWriter(fh, fieldnames=keys, extrasaction="ignore"); w.writeheader(); w.writerows(rows)

# JUnit: one testsuite per component; INFO rows are properties, not tests.
by = collections.defaultdict(list)
for r in rows:
    by[r["component"]].append(r)
x = ['<?xml version="1.0" encoding="UTF-8"?>', "<testsuites>"]
for comp, rs in sorted(by.items()):
    tests = [r for r in rs if r["result"] != "INFO"]
    x.append('<testsuite name="%s" tests="%d" failures="%d" skipped="%d">' % (
        escape(comp), len(tests), sum(r["result"] == "FAIL" for r in tests),
        sum(r["result"] not in ("PASS", "FAIL") for r in tests)))
    for r in tests:
        name = escape("%s [%s/%s]" % (r["id"], r.get("config", ""), r.get("mode", "")), {'"': "&quot;"})
        x.append('  <testcase classname="%s" name="%s">' % (escape(comp), name))
        if r["result"] == "FAIL":
            x.append('    <failure message="%s"/>' % escape(r.get("detail", ""), {'"': "&quot;"}))
        elif r["result"] != "PASS":
            x.append('    <skipped message="%s: %s"/>' % (r["result"], escape(r.get("detail", ""), {'"': "&quot;"})))
        x.append("  </testcase>")
    x.append("</testsuite>")
x.append("</testsuites>")
open(os.path.join(out, "junit.xml"), "w", encoding="utf-8").write("\n".join(x))

# Coverage vs pass rate, by component (distinct test IDs; worst result wins).
order = {"FAIL": 0, "BLOCKED": 1, "HW_REQUIRED": 2, "NOT_RUN": 3, "NOT_APPLICABLE": 4, "PASS": 5}
worst = {}
for r in rows:
    if r["result"] == "INFO":
        continue
    k = (r["component"], r["id"])
    if k not in worst or order.get(r["result"], 3) < order.get(worst[k], 3):
        worst[k] = r["result"]
comp = collections.defaultdict(collections.Counter)
for (c, _), res in worst.items():
    comp[c][res] += 1
lines = ["| Component | Tests | Executed | Pass | Fail | Blocked | Not run | N/A | Hardware | Coverage | Pass rate (of executed) |",
         "|---|---|---|---|---|---|---|---|---|---|---|"]
tot = collections.Counter()
for c in sorted(comp):
    k = comp[c]; tot.update(k)
    n = sum(k.values()); ex = k["PASS"] + k["FAIL"]
    lines.append("| %s | %d | %d | %d | %d | %d | %d | %d | %d | %s | %s |" % (
        c, n, ex, k["PASS"], k["FAIL"], k["BLOCKED"], k["NOT_RUN"], k["NOT_APPLICABLE"], k["HW_REQUIRED"],
        "%d%%" % (100 * ex / n) if n else "-", "%d%%" % (100 * k["PASS"] / ex) if ex else "-"))
n = sum(tot.values()); ex = tot["PASS"] + tot["FAIL"]
lines.append("| **Total** | %d | %d | %d | %d | %d | %d | %d | %d | %s | %s |" % (
    n, ex, tot["PASS"], tot["FAIL"], tot["BLOCKED"], tot["NOT_RUN"], tot["NOT_APPLICABLE"], tot["HW_REQUIRED"],
    "%d%%" % (100 * ex / n) if n else "-", "%d%%" % (100 * tot["PASS"] / ex) if ex else "-"))
open(os.path.join(out, "coverage.md"), "w").write(
    "# Test coverage and results\n\nDistinct test IDs; where a test ran in several configurations the worst "
    "result counts. Coverage = executed / identified. Pass rate is over executed tests only; blocked, "
    "not-run and hardware-dependent tests are never counted as passes.\n\n" + "\n".join(lines) + "\n")
print(json.dumps(dict(tot)), "rows:", len(rows))
