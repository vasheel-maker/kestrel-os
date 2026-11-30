#!/usr/bin/env python3
"""Independent QA VM driver for Kestrel OS (QEMU + QMP).

Written for the independent audit; it shares no code with the project's own
tests. One VM per invocation, driven by a step file:

  wait N                 sleep N seconds
  key COMBO              qcodes joined by '-', e.g. ret, alt-n, ctrl-alt-t
  type TEXT              type TEXT on a US keyboard (any printable ASCII)
  click X Y [right]      click at screen pixel X,Y (screen = --res)
  dclick X Y             double-click
  move X Y               move the pointer
  shot NAME              QEMU screenshot NAME.png (pre-session screens)
  gshot NAME             exact in-guest screenshot (after qa-setup.sh in the session)
  boot-disk              power off (hard) and start from the target disk,
                         without the ISO attached; QA disk and USB stick attached
  poweroff               ACPI power button, wait for the VM to exit, record time
  kill                   hard power-off (no shutdown)
  start-disk             start from the target disk (VM must be stopped)
  boot-cdrom             power off (hard) and start from the ISO again
  waitqa PATH SECS       wait until PATH exists on the QA disk (guest wrote it)
  expect-alive           fail if the VM is not running
  note TEXT              write TEXT to the step log
  host CMD               run CMD on the host

Every step is logged with a timestamp to OUT/steps.log; failures are recorded
and the run continues where that is safe (screenshots still taken).
"""
import argparse, json, os, shutil, socket, subprocess, sys, time

KEYS = {}
for c in "abcdefghijklmnopqrstuvwxyz0123456789":
    KEYS[c] = [c]
    if c.isalpha():
        KEYS[c.upper()] = ["shift", c]
PLAIN = {" ": "spc", "-": "minus", "=": "equal", "[": "bracket_left", "]": "bracket_right",
         "\\": "backslash", ";": "semicolon", "'": "apostrophe", "`": "grave_accent",
         ",": "comma", ".": "dot", "/": "slash", "\t": "tab", "\n": "ret"}
SHIFTED = {"!": "1", "@": "2", "#": "3", "$": "4", "%": "5", "^": "6", "&": "7", "*": "8",
           "(": "9", ")": "0", "_": "minus", "+": "equal", "{": "bracket_left",
           "}": "bracket_right", "|": "backslash", ":": "semicolon", '"': "apostrophe",
           "~": "grave_accent", "<": "comma", ">": "dot", "?": "slash"}
for k, v in PLAIN.items():
    KEYS[k] = [v]
for k, v in SHIFTED.items():
    KEYS[k] = ["shift", v]


def restride(rgb, w, h):
    """Undo the shear: guest rows are w*3 bytes padded to a multiple of 4,
    QEMU read them w*3 apart and swapped BGR to RGB per pixel."""
    row = w * 3
    pad = (-row) % 4
    if not pad:
        return rgb

    def flip(b):
        a = bytearray(b); a[0::3], a[2::3] = b[2::3], b[0::3]; return bytes(a)
    lin, out = flip(rgb), bytearray()
    for j in range(h):
        seg = lin[j * (row + pad): j * (row + pad) + row]
        out += seg + b"\0" * (row - len(seg))
    return flip(bytes(out))


class VM:
    def __init__(self, a):
        self.a = a
        self.out = a.out
        os.makedirs(self.out, exist_ok=True)
        self.work = os.path.join(self.out, ".work")
        os.makedirs(self.work, exist_ok=True)
        self.sock = os.path.join(self.work, "qmp.sock")
        self.proc = None
        self.n = 0
        self.w, self.h = (int(x) for x in a.res.split("x"))
        self.log = open(os.path.join(self.out, "steps.log"), "a")
        self.failures = []
        self.metrics = {}
        if a.firmware == "uefi":
            self.code = "/usr/share/OVMF/OVMF_CODE_4M.fd"
            self.vars_tpl = "/usr/share/OVMF/OVMF_VARS_4M.fd"
            self.vars = a.vars or os.path.join(self.work, "vars.fd")
            if not os.path.exists(self.vars):
                shutil.copy(self.vars_tpl, self.vars)

    def say(self, msg):
        line = "%s %s" % (time.strftime("%H:%M:%S"), msg)
        print(line, flush=True)
        self.log.write(line + "\n"); self.log.flush()

    def fail(self, msg):
        self.failures.append(msg)
        self.say("FAIL: " + msg)

    # ---------------------------------------------------------------- qemu
    def start(self, media):
        a = self.a
        cmd = ["qemu-system-x86_64", "-accel", "kvm" if os.access("/dev/kvm", os.W_OK) else "tcg",
               "-m", str(a.mem), "-smp", "2", "-cpu", a.cpu,
               # virtio-vga: arbitrary EDID modes incl. 1366 wide (std VGA needs width % 8 == 0)
               "-device", ("virtio-vga,edid=on,xres=%d,yres=%d" if a.vga == "virtio" else "VGA,edid=on,xres=%d,yres=%d") % (self.w, self.h),
               "-display", "none", "-qmp", "unix:%s,server,nowait" % self.sock,
               "-device", "qemu-xhci,id=xhci", "-device", "usb-tablet",
               "-audiodev", "none,id=snd0", "-device", "intel-hda", "-device", "hda-duplex,audiodev=snd0",
               "-rtc", "base=localtime", "-no-reboot"]
        if a.firmware == "uefi":
            cmd += ["-drive", "if=pflash,format=raw,readonly=on,file=" + self.code,
                    "-drive", "if=pflash,format=raw,file=" + self.vars]
        if a.net == "on":
            cmd += ["-netdev", "user,id=n0", "-device", "virtio-net-pci,netdev=n0"]
            if a.pcap:
                cmd += ["-object", "filter-dump,id=f0,netdev=n0,file=" + os.path.join(self.out, a.pcap)]
        else:
            cmd += ["-nic", "none"]
        if a.disk:
            cmd += ["-drive", "file=%s,if=virtio,format=qcow2" % a.disk]
        if media == "cdrom":
            cmd += ["-drive", "file=%s,media=cdrom,readonly=on" % a.iso, "-boot", "d"]
            if a.qa_disk and a.qa_live:
                cmd += ["-drive", "file=%s,if=virtio,format=raw,cache=directsync" % a.qa_disk]
            if a.usb and a.qa_live:
                cmd += ["-drive", "if=none,id=stick,format=raw,file=" + a.usb,
                        "-device", "usb-storage,bus=xhci.0,drive=stick"]
            if a.usb2:
                cmd += ["-drive", "if=none,id=stick2,format=raw,file=" + a.usb2,
                        "-device", "usb-storage,bus=xhci.0,drive=stick2,removable=on"]
        elif media == "usb":
            # Boot from a USB stick image (e.g. one written by Kestrel's USB Creator).
            cmd += ["-drive", "if=none,id=bootstick,format=raw,file=" + (a.boot_usb or a.usb2),
                    "-device", "usb-storage,bus=xhci.0,drive=bootstick,bootindex=0"]
            if a.qa_disk and a.qa_live:
                cmd += ["-drive", "file=%s,if=virtio,format=raw,cache=directsync" % a.qa_disk]
        else:   # "disk" and "resume"
            if a.qa_disk:
                cmd += ["-drive", "file=%s,if=virtio,format=raw,cache=directsync" % a.qa_disk]
            if a.usb:
                cmd += ["-drive", "if=none,id=stick,format=raw,file=" + a.usb,
                        "-device", "usb-storage,bus=xhci.0,drive=stick"]
        if media == "resume":
            # Restore a VM suspended by the "suspend" step (segmented endurance):
            # same disks, firmware variables and machine; RAM and devices from the file.
            cmd += ["-incoming", "exec:gzip -dc %s" % self.a.incoming]
        if os.path.exists(self.sock):
            os.remove(self.sock)
        self.say("start (%s): %s" % (media, " ".join(cmd)))
        self.proc = subprocess.Popen(cmd, stdout=open(os.path.join(self.out, "qemu.log"), "a"),
                                     stderr=subprocess.STDOUT)
        for _ in range(50):
            if os.path.exists(self.sock):
                break
            time.sleep(0.2)
        time.sleep(1)

    def alive(self):
        return self.proc is not None and self.proc.poll() is None

    def qmp(self, cmd, args=None, timeout=10):
        if not self.alive():
            return None
        try:
            s = socket.socket(socket.AF_UNIX); s.settimeout(timeout); s.connect(self.sock)
            f = s.makefile("rw")
            f.readline()
            f.write(json.dumps({"execute": "qmp_capabilities"}) + "\n"); f.flush(); f.readline()
            msg = {"execute": cmd}
            if args:
                msg["arguments"] = args
            f.write(json.dumps(msg) + "\n"); f.flush()
            while True:
                r = json.loads(f.readline())
                if "return" in r or "error" in r:
                    s.close()
                    return r
        except Exception as e:  # noqa: BLE001
            self.say("qmp %s error: %s" % (cmd, e))
            return None

    def stop(self, hard=True):
        if not self.alive():
            self.proc = None
            return
        if hard:
            self.qmp("quit")
        for _ in range(20):
            if not self.alive():
                break
            time.sleep(0.5)
        if self.alive():
            self.proc.kill()
        self.proc.wait()
        self.proc = None

    # ---------------------------------------------------------------- input
    def key(self, combo):
        keys = [{"type": "qcode", "data": k} for k in combo.split("-") if k]
        self.qmp("send-key", {"keys": keys})
        time.sleep(0.12)

    def type(self, text):
        for ch in text:
            if ch not in KEYS:
                self.say("WARN cannot type %r" % ch)
                continue
            keys = [{"type": "qcode", "data": k} for k in KEYS[ch]]
            self.qmp("send-key", {"keys": keys})
            time.sleep(0.06)

    def _abs(self, x, y):
        return [{"type": "abs", "data": {"axis": "x", "value": int(x * 32767 / (self.w - 1))}},
                {"type": "abs", "data": {"axis": "y", "value": int(y * 32767 / (self.h - 1))}}]

    def move(self, x, y):
        self.qmp("input-send-event", {"events": self._abs(x, y)})

    def click(self, x, y, button="left", count=1):
        self.move(x, y); time.sleep(0.25)
        for _ in range(count):
            self.qmp("input-send-event", {"events": [{"type": "btn", "data": {"down": True, "button": button}}]})
            time.sleep(0.08)
            self.qmp("input-send-event", {"events": [{"type": "btn", "data": {"down": False, "button": button}}]})
            time.sleep(0.12)

    def shot(self, name):
        self.n += 1
        ppm = os.path.join(self.work, "s.ppm")
        r = self.qmp("screendump", {"filename": ppm})
        if not r or "error" in r or not os.path.exists(ppm):
            self.say("WARN screenshot %s failed" % name)
            return
        png = os.path.join(self.out, "%03d-%s.png" % (self.n, name))
        try:
            from PIL import Image
            im = Image.open(ppm).convert("RGB")
            if (im.width * 3) % 4:
                # Packed 24-bpp guest framebuffer with 4-byte row padding (1366 wide):
                # QEMU's screendump ignores the padding. Keep the raw image as
                # evidence and save a re-aligned copy (see restride()).
                im.save(png[:-4] + "-raw.png")
                im = Image.frombytes("RGB", im.size, restride(im.tobytes(), im.width, im.height))
            im.save(png)
        except Exception:  # noqa: BLE001
            shutil.copy(ppm, png[:-4] + ".ppm")
        os.remove(ppm)

    # ---------------------------------------------------------------- qa disk
    def qa_exists(self, path):
        r = subprocess.run(["mdir", "-b", "-i", self.a.qa_disk, "::" + path],
                           stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        return r.returncode == 0

    # ---------------------------------------------------------------- steps
    def suspend(self, path):
        """Pause the VM and save RAM and device state to path (gzip); the disks
        stay as they are. Resumed later with --boot resume --incoming path."""
        self.qmp("stop")
        r = self.qmp("migrate", {"uri": "exec:gzip -1 > %s" % path})
        t0 = time.time()
        while time.time() - t0 < 1800:
            st = (self.qmp("query-migrate") or {}).get("return", {})
            if st.get("status") in ("completed", "failed", "cancelled"):
                break
            time.sleep(2)
        self.say("suspend: migrate %s, status %s, %.0fs, %d MB" % (r, st.get("status"), time.time() - t0,
                 os.path.getsize(path) // 1048576 if os.path.exists(path) else -1))
        if st.get("status") != "completed":
            self.fail("suspend failed: %s" % st)
        self.qmp("quit"); time.sleep(2)
        if self.alive():
            self.proc.kill()
        self.proc = None

    def run(self, steps):
        self.start(self.a.boot)
        if self.a.boot == "resume":
            time.sleep(3)
            r = self.qmp("cont"); self.say("resume: cont -> %s" % r)
        for raw in open(steps):
            line = raw.split("#", 1)[0].rstrip() if not raw.lstrip().startswith("type ") else raw.rstrip("\n")
            if not line.strip():
                continue
            cmd, _, arg = line.strip().partition(" ")
            if cmd == "type":
                arg = raw.rstrip("\n").split("type ", 1)[1]
            arg = arg.replace("{{CFG}}", os.environ.get("QA_CFG", "unknown")).replace("{{SEG_SECS}}", os.environ.get("QA_SEG_SECS", "3600"))
            self.say("step: %s %s" % (cmd, arg if cmd != "type" else repr(arg)))
            try:
                if cmd == "wait":
                    time.sleep(float(arg))
                elif cmd == "key":
                    self.key(arg)
                elif cmd == "type":
                    self.type(arg)
                elif cmd in ("click", "dclick", "move"):
                    p = arg.split()
                    x, y = int(p[0]), int(p[1])
                    if cmd == "move":
                        self.move(x, y)
                    else:
                        self.click(x, y, p[2] if len(p) > 2 else "left", 2 if cmd == "dclick" else 1)
                elif cmd == "shot":
                    self.shot(arg)
                elif cmd == "gshot":
                    # Exact in-guest screenshot via the hotkey bound by qa-setup.sh.
                    self.key("ctrl-alt-shift-f12"); time.sleep(1.5)
                    self.say("gshot %s at %.3f" % (arg, time.time()))
                elif cmd == "boot-disk":
                    self.stop(); self.start("disk")
                elif cmd == "start-disk":
                    self.start("disk")
                elif cmd == "boot-usb":       # start from the stick (e.g. the one the USB Creator wrote)
                    self.stop(); self.start("usb")
                elif cmd == "boot-cdrom":
                    self.stop(); self.start("cdrom")
                elif cmd == "poweroff":
                    t0 = time.time()
                    self.qmp("system_powerdown")
                    for _ in range(int(float(arg or 180) * 2)):
                        if not self.alive():
                            break
                        time.sleep(0.5)
                    dt = time.time() - t0
                    if self.alive():
                        self.fail("no power-off within %ss of the power button" % arg)
                        self.shot("poweroff-timeout")
                        self.stop()
                    self.metrics.setdefault("shutdown_seconds", []).append(round(dt, 1))
                    self.say("powered off after %.1fs" % dt)
                elif cmd == "poweroff-ask":
                    x, y = (int(v) for v in arg.split())
                    self.qmp("system_powerdown"); time.sleep(4)
                    self.shot("power-button-dialog")
                    t0 = time.time(); self.click(x, y)
                    for _ in range(240):
                        if not self.alive():
                            break
                        time.sleep(0.5)
                    if self.alive():
                        self.fail("no power-off within 120 s of choosing Shut Down")
                        self.shot("shutdown-timeout"); self.stop()
                    else:
                        self.metrics.setdefault("shutdown_seconds", []).append(round(time.time() - t0, 1))
                        self.say("powered off %.1fs after Shut Down" % (time.time() - t0))
                elif cmd == "kill":
                    self.stop()
                elif cmd == "waitqa":
                    path, secs = arg.split()
                    t0 = time.time(); last = t0
                    while time.time() - t0 < float(secs):
                        if self.qa_exists(path):
                            break
                        if not self.alive():
                            break
                        if time.time() - last > 600:
                            self.shot("waiting-%dmin" % ((time.time() - t0) // 60)); last = time.time()
                        time.sleep(2 if "at-packages" in path else 10)
                    if self.qa_exists(path):
                        self.say("qa marker %s after %.0fs" % (path, time.time() - t0))
                    else:
                        self.fail("QA marker %s not written within %ss" % (path, secs))
                        self.shot("waitqa-timeout")
                        if path.endswith("progress.txt"):
                            self.say("probe did not start: stopping this VM early")
                            break
                elif cmd == "expect-alive":
                    if not self.alive():
                        self.fail("VM not running (%s)" % arg)
                        break
                elif cmd == "suspend":
                    self.suspend(arg)
                elif cmd == "segment":
                    # One segment of a segmented endurance run: wait for the guest's
                    # DONE marker up to SECS; if the run is not finished, suspend
                    # the VM to STATE for the next GitHub job. Not a failure.
                    path, secs, state = arg.split()
                    t0 = time.time(); last = t0
                    while time.time() - t0 < float(secs) and self.alive() and not self.qa_exists(path):
                        if time.time() - last > 1800:
                            self.shot("segment-%dmin" % ((time.time() - t0) // 60)); last = time.time()
                        time.sleep(15)
                    if self.qa_exists(path):
                        self.say("segment: endurance finished (%s) after %.0fs" % (path, time.time() - t0))
                        open(os.path.join(self.out, "segment-status.txt"), "w").write("done\n")
                    elif not self.alive():
                        self.fail("segment: VM stopped unexpectedly")
                        open(os.path.join(self.out, "segment-status.txt"), "w").write("vm-died\n")
                    else:
                        self.shot("segment-end")
                        self.suspend(state)
                        open(os.path.join(self.out, "segment-status.txt"), "w").write("suspended\n")
                elif cmd == "note":
                    pass
                elif cmd == "host":
                    r = subprocess.run(arg, shell=True)
                    if r.returncode:
                        self.fail("host step failed: " + arg)
                else:
                    self.fail("unknown step " + cmd)
            except Exception as e:  # noqa: BLE001
                self.fail("step %s raised %s" % (line, e))
        if self.alive():
            self.shot("final")
            self.stop()
        json.dump({"failures": self.failures, "metrics": self.metrics},
                  open(os.path.join(self.out, "driver-result.json"), "w"), indent=1)
        shutil.rmtree(self.work, ignore_errors=True)
        return 1 if self.failures else 0


def main():
    p = argparse.ArgumentParser()
    p.add_argument("--iso"); p.add_argument("--disk"); p.add_argument("--qa-disk")
    p.add_argument("--qa-live", action="store_true", help="attach the QA disk in the live session too")
    p.add_argument("--usb"); p.add_argument("--pcap")
    p.add_argument("--boot", default="cdrom", choices=["cdrom", "disk", "usb", "resume"])
    p.add_argument("--incoming", help="state file written by the suspend step (with --boot resume)")
    p.add_argument("--vars", help="persistent UEFI variables file (kept across suspend/resume)")
    p.add_argument("--vga", default="virtio", choices=["virtio", "std"],
                   help="std: standard VGA, whose state survives suspend/resume (virtio-gpu's did not: blank display, X stalled)")
    p.add_argument("--boot-usb", help="stick image to boot from with --boot usb")
    p.add_argument("--usb2", help="second (blank) USB stick image, e.g. for the USB Creator")
    p.add_argument("--mem", type=int, default=4096)
    p.add_argument("--cpu", default="Westmere", help="N3060-like: x86-64-v2, no AVX")
    p.add_argument("--firmware", default="uefi", choices=["uefi", "bios"])
    p.add_argument("--res", default="1366x768")
    p.add_argument("--net", default="on", choices=["on", "off"])
    p.add_argument("--steps", required=True); p.add_argument("--out", required=True)
    a = p.parse_args()
    sys.exit(VM(a).run(a.steps))


if __name__ == "__main__":
    main()
