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
    r = subprocess.run(cmd, shell=isinstance(cmd, str), capture_output=True, text=True, timeout=timeout, input=inp,
                       stdin=None if inp is not None else subprocess.DEVNULL)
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


def visible_geometry(win):
    """Geometry a person sees: client-side-decorated (GTK4/libadwaita) windows
    carry invisible shadow margins, published in _GTK_FRAME_EXTENTS
    (left, right, top, bottom). Phase I measured the X window including them."""
    x, y, w, h = geometry(win)
    out = sh(["xprop", "-id", str(win.get_xid()), "_GTK_FRAME_EXTENTS"]).stdout
    m = re.search(r"=\s*(\d+),\s*(\d+),\s*(\d+),\s*(\d+)", out)
    if m:
        l, r, t, b = map(int, m.groups())
        return x + l, y + t, w - l - r, h - t - b
    return x, y, w, h


def workarea():
    m = re.search(r"=\s*(\d+),\s*(\d+),\s*(\d+),\s*(\d+)", sh(["xprop", "-root", "_NET_WORKAREA"]).stdout)
    return tuple(map(int, m.groups())) if m else (0, 0, 1366, 768)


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
    """Type text; a newline is pressed as the Return key (xdotool types it as a
    line-feed character, which spreadsheets and dialogs ignore)."""
    parts = text.split("\n")
    for i, part in enumerate(parts):
        if part:
            sh(["xdotool", "type", "--clearmodifiers", "--delay", str(delay_ms), part], timeout=120)
        if i < len(parts) - 1:
            key("Return", delay=0.15)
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


def open_path(path):
    """Open a file in its default app, as a double-click in Thunar does (in-process
    GIO launch: no child holding our pipes, which made 'gio open' time out)."""
    ctx = Gdk.Display.get_default().get_app_launch_context()
    Gio.AppInfo.launch_default_for_uri(Gio.File.new_for_path(path).get_uri(), ctx)


def spawn(cmd):
    return subprocess.Popen(cmd, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL,
                            stderr=subprocess.DEVNULL, start_new_session=True)


def open_with_default(path, title_re, timeout=60):
    before = {w.get_xid() for w in windows()}
    open_path(path)
    return wait_window(title_re, timeout, exclude=before)


def click_node(node, win=None):
    """A real pointer click in the middle of an accessible element. GTK 4 apps
    report positions relative to their window: pass that window to correct."""
    e = Atspi.Component.get_extents(node, Atspi.CoordType.SCREEN)
    x, y = e.x + max(e.width // 2, 1), e.y + max(e.height // 2, 1)
    if win is not None:
        gx, gy, gw, gh = geometry(win)
        if not (gx <= x <= gx + gw and gy <= y <= gy + gh):
            x, y = gx + x, gy + y
    click(x, y); pump(0.8)


def select_tab(app_re, name_re, timeout=8):
    """Switch a notebook to the tab named name_re (the tab list's own selection)."""
    tab = atspi_find(app_re, "page tab", name_re, timeout)
    parent = tab.get_parent()
    try:
        Atspi.Selection.select_child(parent, tab.get_index_in_parent()); pump(0.8)
    except Exception:  # noqa: BLE001
        click_node(tab)
    return tab


def count(app_re, role, name_re=None, timeout=5):
    """Number of accessibles with this role (and name) in the app."""
    rxa = re.compile(app_re, re.I); rxn = re.compile(name_re, re.I) if name_re else None
    n = 0
    for app in _apps():
        try:
            if not rxa.search(app.get_name() or ""):
                continue
        except Exception:  # noqa: BLE001
            continue
        stack = [app]
        while stack:
            node = stack.pop()
            try:
                if role_ok(role, node.get_role_name()) and (rxn is None or rxn.search(node.get_name() or "")):
                    n += 1
                stack.extend(node.get_child_at_index(i) for i in range(min(node.get_child_count(), 500)))
            except Exception:  # noqa: BLE001
                pass
    return n


# ---------------------------------------------------------------- AT-SPI
def _apps():
    if Atspi is None:
        raise UIError("AT-SPI introspection not available")
    d = Atspi.get_desktop(0)
    return [d.get_child_at_index(i) for i in range(d.get_child_count())]


# GTK 4 apps (zenity 4, GNOME Software 48) use different role names from GTK 3.
ROLE_ALIASES = {"push button": {"push button", "button"}, "table cell": {"table cell", "cell", "grid cell", "list item"},
                "check box": {"check box", "checkbox"}, "text": {"text", "entry", "password text"},
                "radio button": {"radio button", "radio"}}


def role_ok(want, got):
    return want is None or got == want or got in ROLE_ALIASES.get(want, ())


def atspi_all(app_re, role=None, name_re=None, showing=True):
    """All matching accessibles (for choosing by position)."""
    rxa = re.compile(app_re, re.I); rxn = re.compile(name_re, re.I) if name_re else None
    out = []
    for app in _apps():
        try:
            if not app or not rxa.search(app.get_name() or ""):
                continue
        except Exception:  # noqa: BLE001
            continue
        stack = [app]
        while stack:
            node = stack.pop()
            try:
                if role_ok(role, node.get_role_name()) and (rxn is None or rxn.search(node.get_name() or "")):
                    if not showing or node.get_state_set().contains(Atspi.StateType.SHOWING):
                        out.append(node)
                stack.extend(node.get_child_at_index(i) for i in range(min(node.get_child_count(), 500)))
            except Exception:  # noqa: BLE001
                pass
    return out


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
                    if role_ok(role, r) and (rxn is None or rxn.search(nm)):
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
    try:                     # no action exposed: click it like a person
        click_node(node); return True
    except Exception:  # noqa: BLE001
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
