#!/usr/bin/env python3
"""Independent QA: graphical application tests inside the Kestrel session (X11).

  apptest.py sweep OUT              every visible launcher + settings dialogs
  apptest.py launch OUT LABEL FILE  one .desktop file (env via QA_ENV="K=V K=V")
  apptest.py open OUT LABEL PATH    open a document with its default application
  apptest.py workload OUT SECS      several apps at once; memory sampled
  apptest.py atspi OUT              accessibility tree of open apps (menus)

Results: OUT/apps.jsonl (one JSON object per launch), screenshots OUT/shots/.
A launch PASSes the automatic part only if a window appears, is still there
after 8 s and fits the screen. Functional use is checked separately.
"""
import glob, json, os, subprocess, sys, time

import gi
gi.require_version("Gtk", "3.0"); gi.require_version("Gdk", "3.0"); gi.require_version("Wnck", "3.0")
from gi.repository import Gdk, Gio, GLib, Gtk, Wnck  # noqa: E402

SKIP_EXEC = ("xfce4-session-logout", "systemctl", "reboot", "poweroff", "shutdown",
             "calamares", "install-debian", "xflock4", "light-locker-command")
KEY_APPS = ("thunar", "Thunar", "libreoffice-writer", "libreoffice-calc", "xfce4-terminal",
            "vlc", "atril", "mousepad", "ristretto", "org.gnome.Software", "xfce-settings-manager",
            "kestrel-usb-creator", "xarchiver")
SCREEN = Wnck.Screen.get_default()
PROTECTED = {"xfwm4", "xfce4-panel", "xfdesktop", "xfce4-session", "xfsettingsd", "Xorg", "lightdm"}


def ancestors():
    pids, p = set(), os.getpid()
    while p > 1:
        pids.add(p)
        try:
            p = int(open("/proc/%d/stat" % p).read().rsplit(")", 1)[1].split()[1])
        except (OSError, ValueError, IndexError):
            break
    return pids


def comm(pid):
    try:
        return open("/proc/%d/comm" % pid).read().strip()
    except OSError:
        return ""
DISP = Gdk.Display.get_default()


def pump(secs):
    end = time.time() + secs
    while time.time() < end:
        while Gtk.events_pending():
            Gtk.main_iteration_do(False)
        time.sleep(0.05)


def windows():
    SCREEN.force_update(); pump(0.05)
    return {w.get_xid(): w for w in SCREEN.get_windows()
            if w.get_window_type() in (Wnck.WindowType.NORMAL, Wnck.WindowType.DIALOG)}


def shot(path):
    try:
        root = Gdk.get_default_root_window()
        pb = Gdk.pixbuf_get_from_window(root, 0, 0, root.get_width(), root.get_height())
        pb.savev(path, "png", [], [])
        return path
    except Exception as e:  # noqa: BLE001
        return "screenshot failed: %s" % e


def screen_size():
    root = Gdk.get_default_root_window()
    return root.get_width(), root.get_height()


def rss_mb(pid):
    try:
        for line in open("/proc/%d/status" % pid):
            if line.startswith("VmRSS:"):
                return int(line.split()[1]) // 1024
    except OSError:
        return None


def drop_caches():
    subprocess.run(["sudo", "-n", "sh", "-c", "sync; echo 3 > /proc/sys/vm/drop_caches"],
                   stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


def close_new(new_ids, timeout=12):
    """Close windows politely; report dialogs that appear; kill what remains."""
    t = int(time.time())
    for xid in new_ids:
        w = windows().get(xid)
        if w:
            w.close(t)
    end = time.time() + timeout
    extra = []
    while time.time() < end:
        cur = windows()
        if not any(x in cur for x in new_ids):
            break
        pump(0.3)
    cur = windows()
    left = [x for x in new_ids if x in cur]
    if left:
        for x in left:
            w = cur[x]
            extra.append(w.get_name())
            pid = w.get_pid()
            if pid > 0 and pid not in ancestors() and comm(pid) not in PROTECTED:
                try:
                    os.kill(pid, 15)
                except OSError:
                    pass
        pump(2)
    return {"closed_cleanly": not left, "needed_kill": extra}


def launch_once(info, label, out, cold, env=None):
    before = windows()
    ctx = DISP.get_app_launch_context()
    for kv in (env or {}).items():
        ctx.setenv(*kv)
    pid_box = []
    if cold:
        drop_caches()
    t0 = time.time()
    try:
        info.launch_uris_as_manager([], ctx, GLib.SpawnFlags.SEARCH_PATH, None, None,
                                    lambda _i, pid, *a: pid_box.append(pid), None)
    except Exception as e:  # noqa: BLE001
        return {"label": label, "launched": False, "error": str(e)}
    new = []
    while time.time() - t0 < 45:
        cur = windows()
        new = [x for x in cur if x not in before]
        if new:
            break
        pump(0.1)
    rec = {"label": label, "cold": cold, "launched": True, "pid": pid_box[0] if pid_box else None}
    if not new:
        rec.update(window=False, seconds=None)
        alive = pid_box and os.path.exists("/proc/%d" % pid_box[0])
        rec["process_alive_after_45s"] = bool(alive)
        rec["shot"] = shot(os.path.join(out, "shots", "%s-%s-nowindow.png" % (label, "cold" if cold else "warm")))
        return rec
    dt = time.time() - t0
    pump(3)  # let it finish drawing
    cur = windows()
    w = cur.get(new[0])
    sw, sh = screen_size()
    geo = w.get_geometry() if w else (0, 0, 0, 0)
    rec.update(window=True, seconds=round(dt, 2), title=w.get_name() if w else None,
               wm_class=w.get_class_group_name() if w else None, geometry=list(geo),
               fits_screen=bool(w) and geo[2] <= sw and geo[3] <= sh,
               windows_opened=len(new))
    rec["shot"] = shot(os.path.join(out, "shots", "%s-%s.png" % (label, "cold" if cold else "warm")))
    pump(5)
    still = [x for x in new if x in windows()]
    rec["still_open_after_8s"] = bool(still)
    pid = w.get_pid() if w else 0
    rec["rss_mb"] = rss_mb(pid) if pid > 0 else None
    rec.update(close_new(new))
    rec["pass_auto"] = bool(rec["window"] and rec["still_open_after_8s"] and rec["fits_screen"])
    return rec


def entries():
    """Launchers the menu shows (desktop session XFCE), plus settings dialogs."""
    dirs = ["/usr/local/share/applications", "/usr/share/applications",
            os.path.expanduser("~/.local/share/applications"),
            "/var/lib/flatpak/exports/share/applications"]
    seen, out = set(), []
    for d in dirs:
        for f in sorted(glob.glob(os.path.join(d, "*.desktop"))):
            base = os.path.basename(f)
            if base in seen:  # earlier directories take precedence (XDG)
                continue
            seen.add(base)
            try:
                info = Gio.DesktopAppInfo.new_from_filename(f)
            except TypeError:
                info = None
            if info is None:
                out.append({"file": f, "visible": False, "invalid": True})
                continue
            cats = info.get_categories() or ""
            settings = "X-XFCE-SettingsDialog" in cats or "X-XFCE-SystemSettings" in cats
            out.append({"file": f, "name": info.get_name(), "exec": info.get_commandline(),
                        "categories": cats, "visible": info.should_show(), "settings": settings,
                        "nodisplay": info.get_nodisplay(), "info": info})
    return out


def sweep(out):
    os.makedirs(os.path.join(out, "shots"), exist_ok=True)
    inv, res = [], open(os.path.join(out, "apps.jsonl"), "a")
    for e in entries():
        info = e.pop("info", None)
        inv.append(e)
        if not info or not (e["visible"] or e["settings"]):
            continue
        label = os.path.basename(e["file"])[:-8]
        if any(s in (e["exec"] or "") for s in SKIP_EXEC):
            res.write(json.dumps({"label": label, "name": e["name"], "skipped": "destructive or session action",
                                  "exec": e["exec"]}) + "\n"); res.flush()
            continue
        runs = 3 if label in KEY_APPS else 1
        for i in range(runs):
            for cold in (True, False):
                r = launch_once(info, label, out, cold)
                r.update(name=e["name"], exec=e["exec"], file=e["file"], run=i + 1)
                res.write(json.dumps(r) + "\n"); res.flush()
                pump(1)
    json.dump(inv, open(os.path.join(out, "inventory.json"), "w"), indent=1)


def one(out, label, desktop):
    os.makedirs(os.path.join(out, "shots"), exist_ok=True)
    env = dict(kv.split("=", 1) for kv in os.environ.get("QA_ENV", "").split() if "=" in kv)
    info = Gio.DesktopAppInfo.new_from_filename(desktop)
    r = launch_once(info, label, out, False, env)
    open(os.path.join(out, "apps.jsonl"), "a").write(json.dumps(r) + "\n")
    print(json.dumps(r))


def open_doc(out, label, path):
    os.makedirs(os.path.join(out, "shots"), exist_ok=True)
    f = Gio.File.new_for_path(path)
    ctype = f.query_info("standard::content-type", 0, None).get_content_type()
    app = Gio.AppInfo.get_default_for_type(ctype, False)
    rec = {"label": label, "file": path, "content_type": ctype,
           "default_app": app.get_id() if app else None}
    if not app:
        rec["window"] = False
    else:
        before = windows(); t0 = time.time()
        app.launch([f], DISP.get_app_launch_context())
        new = []
        while time.time() - t0 < 45 and not new:
            new = [x for x in windows() if x not in before]; pump(0.1)
        rec["window"] = bool(new); rec["seconds"] = round(time.time() - t0, 2) if new else None
        pump(4)
        if new:
            w = windows().get(new[0])
            rec["title"] = w.get_name() if w else None
        rec["shot"] = shot(os.path.join(out, "shots", "open-%s.png" % label))
        if new:
            rec.update(close_new(new))
    open(os.path.join(out, "apps.jsonl"), "a").write(json.dumps(rec) + "\n")
    print(json.dumps(rec))


def mem():
    m = {}
    for line in open("/proc/meminfo"):
        k, v = line.split(":")
        m[k] = int(v.split()[0]) // 1024
    return {"available_mb": m["MemAvailable"], "used_mb": m["MemTotal"] - m["MemAvailable"],
            "swap_used_mb": m["SwapTotal"] - m["SwapFree"]}


def workload(out, secs):
    """Writer + Calc + Thunar + Terminal + Mousepad + Atril open together."""
    os.makedirs(os.path.join(out, "shots"), exist_ok=True)
    samples = [dict(t=0, phase="before", **mem())]
    opened = []
    for d in ("libreoffice-writer", "libreoffice-calc", "thunar", "xfce4-terminal", "org.xfce.mousepad",
              "atril", "vlc"):
        for base in ("/usr/local/share/applications", "/usr/share/applications"):
            p = os.path.join(base, d + ".desktop")
            if os.path.exists(p):
                before = windows()
                Gio.DesktopAppInfo.new_from_filename(p).launch([], DISP.get_app_launch_context())
                t0 = time.time()
                while time.time() - t0 < 45:
                    new = [x for x in windows() if x not in before]
                    if new:
                        opened += new; break
                    pump(0.2)
                break
    shot(os.path.join(out, "shots", "workload-all-open.png"))
    t0 = time.time()
    while time.time() - t0 < secs:
        samples.append(dict(t=round(time.time() - t0), phase="open", **mem())); pump(10)
    close_new(opened, 20)
    pump(15)
    samples.append(dict(t=round(time.time() - t0), phase="after-close", **mem()))
    json.dump(samples, open(os.path.join(out, "workload-memory.json"), "w"), indent=1)


def atspi(out):
    try:
        gi.require_version("Atspi", "2.0")
        from gi.repository import Atspi
    except (ValueError, ImportError) as e:
        json.dump({"error": "AT-SPI unavailable: %s" % e}, open(os.path.join(out, "atspi.json"), "w"))
        return
    desk = Atspi.get_desktop(0)
    res = {}

    def walk(node, depth, acc):
        if depth > 14 or len(acc) > 4000:
            return
        try:
            role = node.get_role_name(); name = node.get_name()
        except Exception:  # noqa: BLE001
            return
        if role in ("menu", "menu item", "push button", "toggle button", "check menu item",
                    "radio menu item", "page tab", "combo box", "check box", "radio button"):
            acc.append([role, name])
        try:
            n = node.get_child_count()
        except Exception:  # noqa: BLE001
            return
        for i in range(min(n, 400)):
            try:
                walk(node.get_child_at_index(i), depth + 1, acc)
            except Exception:  # noqa: BLE001
                pass

    for i in range(desk.get_child_count()):
        app = desk.get_child_at_index(i)
        if not app:
            continue
        acc = []
        walk(app, 0, acc)
        res[app.get_name() or "app%d" % i] = acc
    json.dump(res, open(os.path.join(out, "atspi.json"), "w"), indent=1)


GUI_APPS = ("libreoffice-writer", "libreoffice-calc", "thunar", "org.xfce.mousepad", "xfce-settings-manager",
            "org.gnome.Software", "vlc", "atril", "org.xfce.ristretto", "xfce4-terminal", "kestrel-usb-creator",
            "xarchiver", "org.pulseaudio.pavucontrol", "xfce4-taskmanager", "galculator")


def atspi_apps(out):
    """Launch the main apps one by one and record their accessible menus/controls."""
    gi.require_version("Atspi", "2.0")
    from gi.repository import Atspi
    res = {}
    for d in GUI_APPS:
        path = next((os.path.join(b, d + ".desktop") for b in ("/usr/local/share/applications", "/usr/share/applications")
                     if os.path.exists(os.path.join(b, d + ".desktop"))), None)
        if not path:
            res[d] = {"error": "no launcher"}; continue
        before = windows()
        Gio.DesktopAppInfo.new_from_filename(path).launch([], DISP.get_app_launch_context())
        t0, new = time.time(), []
        while time.time() - t0 < 45 and not new:
            new = [x for x in windows() if x not in before]; pump(0.2)
        pump(4)
        pid = windows()[new[0]].get_pid() if new and new[0] in windows() else 0
        items, focusable = [], 0
        desk = Atspi.get_desktop(0)
        for i in range(desk.get_child_count()):
            app = desk.get_child_at_index(i)
            try:
                if not app or (pid and app.get_process_id() != pid):
                    continue
            except Exception:  # noqa: BLE001
                continue
            stack = [(app, 0)]
            while stack and len(items) < 3000:
                node, depth = stack.pop()
                try:
                    role, name = node.get_role_name(), node.get_name()
                    st = node.get_state_set()
                    if st.contains(Atspi.StateType.FOCUSABLE):
                        focusable += 1
                    if role in ("menu", "menu item", "push button", "toggle button", "check menu item",
                                "radio menu item", "page tab", "combo box", "check box", "radio button",
                                "text", "spin button", "slider", "tool bar"):
                        items.append([role, name])
                    if depth < 18:
                        for k in range(min(node.get_child_count(), 300)):
                            stack.append((node.get_child_at_index(k), depth + 1))
                except Exception:  # noqa: BLE001
                    pass
        shot(os.path.join(out, "shots", "atspi-%s.png" % d))
        res[d] = {"window": bool(new), "pid": pid, "controls": len(items), "focusable": focusable,
                  "menus": sorted({n for r, n in items if r == "menu" and n}), "sample": items[:400]}
        if new:
            close_new(new)
        pump(1)
    json.dump(res, open(os.path.join(out, "atspi-apps.json"), "w"), indent=1)


if __name__ == "__main__":
    mode, out = sys.argv[1], sys.argv[2]
    os.makedirs(out, exist_ok=True)
    if mode == "sweep":
        sweep(out)
    elif mode == "launch":
        one(out, sys.argv[3], sys.argv[4])
    elif mode == "open":
        open_doc(out, sys.argv[3], sys.argv[4])
    elif mode == "workload":
        workload(out, int(sys.argv[3]))
    elif mode == "atspi":
        atspi(out)
    elif mode == "atspi-apps":
        os.makedirs(os.path.join(out, "shots"), exist_ok=True)
        atspi_apps(out)
