#!/usr/bin/env python3
"""Fill REPORT.md's summary numbers from results/coverage.md and defects.json.
Usage: finalize.py  (after compile_results.py has written results/)"""
import collections, json, os, re
here = os.path.dirname(os.path.abspath(__file__))
cov = open(os.path.join(here, "results", "coverage.md")).read()
tot = re.search(r"\| \*\*Total\*\* \| (\d+) \| (\d+) \| (\d+) \| (\d+) \| (\d+) \| (\d+) \| (\d+) \| (\d+) \| ([\d%-]+) \| ([\d%-]+) \|", cov)
n, ex, p, f, b, nr, na, hw, c, pr = tot.groups()
d = json.load(open(os.path.join(here, "defects.json")))
sev = collections.Counter(x["severity"] for x in d)
rep = open(os.path.join(here, "REPORT.md")).read()
for k, v in {"TOTAL_IDENTIFIED": n, "TOTAL_EXECUTED": ex, "COVERAGE": c, "TOTAL_PASS": p, "TOTAL_FAIL": f,
             "PASSRATE": pr, "TOTAL_BLOCKED": b, "TOTAL_NOTRUN": nr, "TOTAL_NA": na, "TOTAL_HW": hw}.items():
    rep = rep.replace(k, v)
rep = re.sub(r"\| Defects \| .* \|\n", "| Defects | **P0: %d** · P1: %d · **P2: %d** · P3: %d · P4: %d (%d total) |\n" % (
    sev["P0"], sev["P1"], sev["P2"], sev["P3"], sev["P4"], len(d)), rep)
open(os.path.join(here, "REPORT.md"), "w").write(rep)
left = [k for k in ("TOTAL_", "GUI_INVENTORY_SUMMARY", "CHROME_RESULT", "ENDURANCE_RESULT") if k in rep]
print("filled; placeholders left:", left or "none", "| totals:", n, ex, p, f, b, nr, na, hw, c, pr, "| defects:", dict(sev))
