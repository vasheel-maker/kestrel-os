#!/usr/bin/env python3
"""Render defects.json as defect-register.md and defect-register.csv."""
import csv, json, os
here = os.path.dirname(os.path.abspath(__file__))
d = json.load(open(os.path.join(here, "defects.json")))
order = {"P0": 0, "P1": 1, "P2": 2, "P3": 3, "P4": 4}
d.sort(key=lambda x: (order[x["severity"]], x["id"]))
iso = "kestrel-os-0.1.9-202611291341-9d693565c5f5-amd64.iso (v0.1.9-pre-9d69356)"
cols = ["id", "title", "severity", "scope", "component", "environment", "preconditions", "steps", "expected", "actual",
        "reproducibility", "evidence", "suspected_cause", "confirmed_cause", "impact", "fix", "dependencies",
        "regression_test", "complexity"]
with open(os.path.join(here, "defect-register.csv"), "w", newline="", encoding="utf-8") as f:
    w = csv.DictWriter(f, fieldnames=["iso"] + cols); w.writeheader()
    for x in d: w.writerow(dict(iso=iso, **{c: x.get(c, "") for c in cols}))
L = ["# Defect register", "", "ISO under test: `%s`. Evidence paths are relative to `runs/` on the `qa-evidence` branch." % iso,
     "Severity: P0 critical, P1 major, P2 moderate, P3 minor, P4 enhancement (audit brief §26). "
     "*Suspected* causes are not established; *confirmed* causes are.", "",
     "| ID | Sev. | Component | Summary |", "|---|---|---|---|"]
for x in d:
    L.append("| [%s](#%s) | %s | %s | %s |" % (x["id"], x["id"].lower(), x["severity"], x["component"], x["title"].replace("|", "/")))
for x in d:
    L += ["", "## %s" % x["id"], "", "**%s**" % x["title"], "", "| Field | |", "|---|---|"]
    lab = {"id": "ID", "title": "Title", "severity": "Severity", "scope": "Scope", "component": "Component", "environment": "Test environment",
           "preconditions": "Preconditions", "steps": "Steps to reproduce", "expected": "Expected", "actual": "Actual",
           "reproducibility": "Reproducibility", "evidence": "Evidence", "suspected_cause": "Suspected cause",
           "confirmed_cause": "Confirmed cause", "impact": "User impact", "fix": "Recommended correction",
           "dependencies": "Dependencies", "regression_test": "Regression test", "complexity": "Complexity"}
    L.append("| Affected ISO | %s |" % iso)
    for c in cols[1:]:
        L.append("| %s | %s |" % (lab[c], (x.get(c) or "—").replace("|", "/")))
open(os.path.join(here, "defect-register.md"), "w", encoding="utf-8").write("\n".join(L) + "\n")
import collections
print(dict(collections.Counter(x["severity"] for x in d)))
