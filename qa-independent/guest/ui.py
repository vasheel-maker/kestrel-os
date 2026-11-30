#!/usr/bin/env python3
"""GUI automation helpers for the independent functional tests (X11, Xfce).

Input goes through the X server like a person's (xdotool: real key and pointer
events to the focused window). Controls can also be activated through AT-SPI
(the accessibility interface assistive tools use), which runs the same handler
as a click. Results are verified independently: files written, clipboard
contents, window titles, process state and xfconf/system settings.
"""
import json, os, re, subprocess, time

import gi
gi.require_version("Gtk", "3.0"); gi.require_version("Gdk", "3.0"); gi.require_version("Wnck", "3.0")
from gi.repository import Gdk, Gio, Gtk, Wnck  # noqa: E402

try:
    gi.require_version("Atspi", "2.0")
    from gi.repository import Atspi  # noqa: E402
except (ValueError, ImportError):
    Atspi = None

SCREEN = Wnck.Screen.get_default()
SHOTS = os.environ.get("QA_SHOTS", "/tmp/qa-shots")
os.makedirs(SHOTS, exist_ok=True)
DESKTOP_DIRS = ("/usr/local/share/applications", "/usr/share/applications",
                os.path.expanduser("~/.local/share/applications"), "/var/lib/flatpak/exports/share/applications")


class UIError(Exception):
    pass


def pump(secs=0.0):
    end = time.time() + secs
    while True:
        while Gtk.events_pending():
            Gtk.main_iteration_do(False)
        if time.time() >= end:
            break
        time.sleep(0.05)


def sh(cmd, timeout=60, check=False, inp=None):
    r = subprocess.run(cmd, shell=isinstance(cmd, str), capture_output=True, text=True, timeout=timeout, input=inp)
    if check and r.returncode:
        raise UIError("command failed (%s): %s %s" % (r.returncode, cmd, r.stderr.strip()[:300]))
    return r


# ---------------------------------------------------------------- windows
def windows():
    SCREEN.force_update(); pump(0.02)
    return [w for w in SCREEN.get_windows()
            if w.get_window_type() in (Wnck.WindowType.NORMAL, Wnck.WindowType.DIALOG)]


def find_window(title_re, exclude=()):
    rx = re.compile(title_re, re.I)
    for w in windows():
        if w.get_xid() not in exclude and rx.search(w.get_name() or ""):
            return w
    return None


def wait_window(title_re, timeout=45, exclude=()):
    end = time.time() + timeout
    while time.time() < end:
        w = find_window(title_re, exclude)
        if w:
            pump(0.4)
            return w
        pump(0.25)
    raise UIError("no window matching /%s/ within %ss; open: %s" % (
        title_re, timeout, [x.get_name() for x in windows()]))


def wait_gone(win, timeout=15):
    xid = win.get_xid()
    end = time.time() + timeout
    while time.time() < end:
        if xid not in [w.get_xid() for w in windows()]:
            return True
        pump(0.25)
    return False


def activate(win):
    sh(["xdotool", "windowactivate", "--sync", str(win.get_xid())], timeout=10)
    pump(0.3)


def title(win):
    SCREEN.force_update(); pump(0.05)
    return win.get_name() or ""


def geometry(win):
    return win.get_client_window_geometry()


def close(win, timeout=10):
    """Close politely (WM close); report whether a dialog appeared instead."""
    activate(win)
    key("ctrl+q") if False else None
    win.close(int(time.time()))
    return wait_gone(win, timeout)


def kill_app(pattern):
    sh(["pkill", "-f", pattern])
    pump(1)


# ---------------------------------------------------------------- input
def key(*combos, delay=0.25):
    for c in combos:
        sh(["xdotool", "key", "--clearmodifiers", c], timeout=10)
        pump(delay)


def type_text(text, delay_ms=25):
    sh(["xdotool", "type", "--clearmodifiers", "--delay", str(delay_ms), text], timeout=120)
    pump(0.3)


def click(x, y, button=1, win=None, double=False):
    """Click at screen coordinates, or window-relative ones if win is given."""
    if win is not None:
        gx, gy, _, _ = geometry(win)
        x, y = gx + x, gy + y
    sh(["xdotool", "mousemove", "--sync", str(int(x)), str(int(y))])
    sh(["xdotool", "click"] + (["--repeat", "2", "--delay", "120"] if double else []) + [str(button)])
    pump(0.4)


# ---------------------------------------------------------------- evidence
_shot_n = [0]


def shot(name):
    _shot_n[0] += 1
    path = os.path.join(SHOTS, "%03d-%s.png" % (_shot_n[0], re.sub(r"[^\w.-]+", "_", name)))
    root = Gdk.get_default_root_window()
    pb = Gdk.pixbuf_get_from_window(root, 0, 0, root.get_width(), root.get_height())
    pb.savev(path, "png", [], [])
    return path


def clipboard_text(timeout=5):
    """Text currently on the CLIPBOARD selection (what Ctrl+V would paste)."""
    cb = Gtk.Clipboard.get(Gdk.SELECTION_CLIPBOARD)
    end = time.time() + timeout
    while time.time() < end:
        t = cb.wait_for_text()
        if t is not None:
            return t
        pump(0.2)
    return None


def set_clipboard(text):
    cb = Gtk.Clipboard.get(Gdk.SELECTION_CLIPBOARD)
    cb.set_text(text, -1); cb.store(); pump(0.3)


def clear_clipboard():
    set_clipboard("")


# ---------------------------------------------------------------- launching
def desktop_file(name):
    for d in DESKTOP_DIRS:
        p = os.path.join(d, name if name.endswith(".desktop") else name + ".desktop")
        if os.path.exists(p):
            return p
    raise UIError("no launcher %s" % name)


def launch(name, uris=(), title_re=None, timeout=60):
    """Start a launcher the way the menu does (GIO), optionally wait for its window."""
    before = {w.get_xid() for w in windows()}
    info = Gio.DesktopAppInfo.new_from_filename(desktop_file(name))
    files = [Gio.File.new_for_path(u) if not re.match(r"^\w+:", u) else Gio.File.new_for_uri(u) for u in uris]
    ctx = Gdk.Display.get_default().get_app_launch_context()
    if files:
        info.launch(files, ctx)
    else:
        info.launch([], ctx)
    if title_re:
        return wait_window(title_re, timeout, exclude=before)
    return None


def open_with_default(path, title_re, timeout=60):
    before = {w.get_xid() for w in windows()}
    sh(["gio", "open", path])
    return wait_window(title_re, timeout, exclude=before)


# ---------------------------------------------------------------- AT-SPI
def _apps():
    if Atspi is None:
        raise UIError("AT-SPI introspection not available")
    d = Atspi.get_desktop(0)
    return [d.get_child_at_index(i) for i in range(d.get_child_count())]


def atspi_find(app_re, role=None, name_re=None, timeout=10, showing=False):
    """First accessible whose app name matches app_re, with role and name."""
    rxa = re.compile(app_re, re.I)
    rxn = re.compile(name_re, re.I) if name_re else None
    end = time.time() + timeout
    while time.time() < end:
        for app in _apps():
            try:
                if not app or not rxa.search(app.get_name() or ""):
                    continue
            except Exception:  # noqa: BLE001
                continue
            stack = [app]
            n = 0
            while stack and n < 20000:
                node = stack.pop(); n += 1
                try:
                    r = node.get_role_name(); nm = node.get_name() or ""
                    if (role is None or r == role) and (rxn is None or rxn.search(nm)):
                        if not showing or node.get_state_set().contains(Atspi.StateType.SHOWING):
                            return node
                    c = node.get_child_count()
                    for i in range(min(c, 500)):
                        stack.append(node.get_child_at_index(i))
                except Exception:  # noqa: BLE001
                    pass
        pump(0.5)
    raise UIError("no accessible %s /%s/ in /%s/" % (role, name_re, app_re))


def atspi_do(node, action_re="click|press|activate|toggle"):
    """Run the control's own action (what a click on it triggers)."""
    try:
        act = node.get_action_iface() if hasattr(node, "get_action_iface") else node
        n = Atspi.Action.get_n_actions(node)
        for i in range(n):
            if re.search(action_re, Atspi.Action.get_action_name(node, i) or "", re.I):
                Atspi.Action.do_action(node, i)
                pump(0.6)
                return True
        if n:
            Atspi.Action.do_action(node, 0); pump(0.6); return True
    except Exception as e:  # noqa: BLE001
        raise UIError("action failed on %s: %s" % (node.get_name(), e))
    raise UIError("control %s has no action" % node.get_name())


def menu(app_re, *path, timeout=10):
    """Activate a menu item by its visible labels, e.g. menu('soffice', 'Format', 'Bold')."""
    item = None
    for label in path:
        item = atspi_find(app_re, None, r"^%s(\.\.\.|…)?$" % re.escape(label), timeout)
        atspi_do(item)
    return item


def text_of(node):
    try:
        t = node.get_text_iface() if hasattr(node, "get_text_iface") else node
        return Atspi.Text.get_text(node, 0, Atspi.Text.get_character_count(node))
    except Exception:  # noqa: BLE001
        return node.get_name() or ""


# ---------------------------------------------------------------- files
def file_dialog_path(path, confirm=True):
    """In a GTK/LibreOffice file chooser: type a full path into the name field."""
    pump(1.0)
    key("ctrl+a")
    type_text(path)
    if confirm:
        key("Return")
    pump(1.5)


def xfconf(channel, prop):
    r = sh(["xfconf-query", "-c", channel, "-p", prop])
    return r.stdout.strip() if r.returncode == 0 else None


def wait_file(path, timeout=30, min_size=1):
    end = time.time() + timeout
    while time.time() < end:
        if os.path.exists(path) and os.path.getsize(path) >= min_size:
            pump(0.5)
            return True
        pump(0.5)
    return False
