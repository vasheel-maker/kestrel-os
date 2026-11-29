# Independent QA of Kestrel OS (audit framework)

Tests a **published** Kestrel ISO in disposable virtual machines, independently of
the project's own build and test workflows. Lives on the `qa-independent` branch;
evidence is committed by the workflow to the `qa-evidence` branch (`runs/<run id>/`).

| Path | Purpose |
|---|---|
| `run.json` | ISO tag under test and the VM configurations to run |
| `lib/vm.py` | QEMU/QMP driver (keyboard, mouse, screenshots, power, QA-disk markers) |
| `steps/*.txt` | What each VM does, as a person would (keys, typing, clicks) |
| `guest/probe.sh` | Runs inside Kestrel from the QA disk; collects evidence, records checks |
| `guest/apptest.py` | Launches every visible app/settings dialog via GIO, times windows, screenshots |
| `host/prep.sh` | QA evidence disk, USB stick image, generated test media, target disks |
| `host/iso_static.sh` | ISO integrity, boot layout, squashfs, manifest, hygiene, secrets, SBOM, CVEs |
| `report/` | Audit report, registers and machine-readable results |

Result classes: PASS, FAIL, BLOCKED, NOT RUN, NOT APPLICABLE, HARDWARE VALIDATION REQUIRED.
Automatic checks write PASS/FAIL/INFO; the report classifies everything else.

Harness changes made inside test VMs are listed by the probe in `harness-changes.txt`
(e.g. a NOPASSWD sudo rule added *after* the security baseline was captured).
