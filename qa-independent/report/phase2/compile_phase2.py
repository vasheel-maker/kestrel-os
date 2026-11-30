#!/usr/bin/env python3
"""Compile Phase II tables from the evidence branch.

Usage: compile_phase2.py EVIDENCE_ROOT   (a checkout of branch qa-evidence)
Reads runs.json (which run produced which result set) and defects-phase2.json,
writes results-phase2.csv/.md, defect-register-phase2.md/.csv and
traceability.md next to this script. Every result row names its evidence file.
"""
import csv, glob, json, os, re, sys

HERE = os.path.dirname(os.path.abspath(__file__))
EV = sys.argv[1]
RUNS = json.load(open(os.path.join(HERE, "runs.json")))
DEF = json.load(open(os.path.join(HERE, "defects-phase2.json")))


def load(entry):
    """Rows (id, comp, result, method, detail, evidence) for one result set."""
    rows = []
    for rel in entry["files"]:
        for f in glob.glob(os.path.join(EV, rel)):
            ev = os.path.relpath(f, EV)
            for line in open(f, encoding="utf-8", errors="replace"):
                p = line.rstrip("\n").split("\t")
                if len(p) < 4:
                    continue
                if entry.get("kind") == "probe":         # ID comp RESULT detail
                    rows.append((p[0], p[1], p[2], "probe", p[3] if len(p) > 3 else "", ev))
                else:                                     # ID comp RESULT method detail
                    rows.append((p[0], p[1], p[2], p[3], p[4] if len(p) > 4 else "", ev))
    return rows


def short(d, n=170):
    d = re.sub(r"\s+", " ", d)
    return d if len(d) <= n else d[:n - 1] + "…"


sets = {k: load(v) for k, v in RUNS["sets"].items()}
# Comparison: same test in the baseline and the release candidate.
pairs = RUNS["compare"]
out_rows = []
for label, (bkey, rkey) in pairs.items():
    b = {r[0]: r for r in sets.get(bkey, [])}
    r = {x[0]: x for x in sets.get(rkey, [])}
    for tid in sorted(set(b) | set(r), key=lambda t: (t.split("-")[0], t)):
        br, rr = b.get(tid), r.get(tid)
        desc = (rr or br)[4].split(" | ")[0]
        out_rows.append({"suite": label, "id": tid, "component": (rr or br)[1], "test": short(desc, 120),
                         "baseline": br[2] if br else "NOT_RUN", "rc": rr[2] if rr else "NOT_RUN",
                         "rc_detail": short(rr[4].split(" | ", 1)[-1]) if rr else "",
                         "baseline_detail": short(br[4].split(" | ", 1)[-1]) if br else "",
                         "evidence_rc": rr[5] if rr else "", "evidence_baseline": br[5] if br else ""})

with open(os.path.join(HERE, "results-phase2.csv"), "w", newline="") as f:
    w = csv.DictWriter(f, fieldnames=list(out_rows[0].keys())); w.writeheader(); w.writerows(out_rows)


def tally(key):
    t = {}
    for x in out_rows:
        t[x[key]] = t.get(x[key], 0) + 1
    return t


with open(os.path.join(HERE, "results-phase2.md"), "w") as f:
    f.write("# Phase II test-by-test results\n\nBaseline: published ISO %s. Release candidate: %s.\n"
            "Result classes: PASS, FAIL (product), ERROR (test automation could not complete the step; not a product verdict), "
            "NOT_RUN. Evidence paths are on branch `qa-evidence`.\n\n" % (RUNS["baseline_iso"], RUNS["rc_iso"]))
    f.write("| | PASS | FAIL | ERROR | NOT_RUN |\n|---|---|---|---|---|\n")
    for k in ("baseline", "rc"):
        t = tally(k)
        f.write("| %s | %d | %d | %d | %d |\n" % ("Baseline" if k == "baseline" else "Release candidate",
                t.get("PASS", 0), t.get("FAIL", 0), t.get("ERROR", 0), t.get("NOT_RUN", 0)))
    cur = None
    for x in out_rows:
        if x["suite"] != cur:
            cur = x["suite"]
            f.write("\n## %s\n\n| ID | Test | Baseline | RC | RC detail |\n|---|---|---|---|---|\n" % cur)
        f.write("| %s | %s | %s | %s | %s |\n" % (x["id"], x["test"].replace("|", "/"), x["baseline"], x["rc"],
                                                   x["rc_detail"].replace("|", "/")))

# Defect register and traceability
fields = ["id", "title", "p1", "p2", "status", "verified_cause", "fix", "commits", "regression", "rc_result", "context"]
status_of = RUNS.get("defect_status", {})
with open(os.path.join(HERE, "defect-register-phase2.csv"), "w", newline="") as f:
    w = csv.writer(f); w.writerow(fields)
    for d in DEF:
        st = status_of.get(d["id"], {})
        w.writerow([d["id"], d["title"], d["p1"], d["p2"], st.get("status", ""), d["verified_cause"], d["fix"],
                    " ".join(d["commits"]), "; ".join(d["regression"]), st.get("evidence", ""), d.get("context", "")])
with open(os.path.join(HERE, "defect-register-phase2.md"), "w") as f:
    f.write("# Defect register (Phase II)\n\nSeverity: P0 blocker … P4 cosmetic. 'Phase I' is the severity given in the first audit; "
            "'Phase II' is the reassessment for the owner's Chromebook. Status is taken from the regression runs, not from the code change.\n\n")
    f.write("| ID | Defect | Phase I | Phase II | Status | Verified cause | Fix |\n|---|---|---|---|---|---|---|\n")
    for d in DEF:
        st = status_of.get(d["id"], {})
        f.write("| %s | %s | %s | %s | %s | %s | %s |\n" % (d["id"], d["title"], d["p1"], d["p2"], st.get("status", "open"),
                short(d["verified_cause"], 260).replace("|", "/"), short(d["fix"], 160).replace("|", "/")))
with open(os.path.join(HERE, "traceability.md"), "w") as f:
    f.write("# Traceability: defect → change → build → regression test → result\n\n"
            "Changes are commits on branch `phase2-fixes` (github.com/%s/commit/<id>). Builds are draft releases.\n\n"
            "| Defect | Commits | First build with the fix | Regression test(s) | Result on %s | Evidence |\n|---|---|---|---|---|---|\n"
            % (RUNS["repo"], RUNS["rc_iso"]))
    for d in DEF:
        st = status_of.get(d["id"], {})
        f.write("| %s | %s | %s | %s | %s | %s |\n" % (d["id"], " ".join(d["commits"]) or "—", st.get("first_build", "—"),
                "; ".join(d["regression"]) or "—", st.get("status", "open"), st.get("evidence", "")))
print("rows", len(out_rows), "baseline", tally("baseline"), "rc", tally("rc"))
