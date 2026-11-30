#!/usr/bin/python3
# =============================================================================
# Kestrel launch feedback (D-26): a small animated "Opening <app>" pill above
# the dock while an app starts, plus the standard busy pointer.
#
#   launch-feedback.py DESKTOP-FILE               (started by kestrel-launch)
#   launch-feedback.py --title NAME [--icon-name ICON]
# (Not --name: GTK claims --name/--class for itself and removes them.)
#
# Light by design: started only after the app has been launched (it never
# delays the app), shown only if no window has appeared after SHOW_DELAY_MS
# (fast apps never flash it), event-driven (Wnck "window-opened", no polling),
# and it exits as soon as the window appears, or after TIMEOUT_MS at most.
# =============================================================================
import os
import sys

# Read our arguments before GTK loads: importing Gtk runs gtk_init(), which
# removes options it owns (such as --name) from sys.argv.
ARGV = list(sys.argv)

import gi  # noqa: E402
gi.require_version("Gtk", "3.0")
gi.require_version("Gdk", "3.0")
gi.require_version("Wnck", "3.0")
from gi.repository import Gdk, Gio, GLib, Gtk, Wnck  # noqa: E402

SHOW_DELAY_MS = 600     # don't show for apps that open faster than this
TIMEOUT_MS = 30000      # give up quietly after 30 s
FADE_MS = 140           # fade in/out duration
DOCK_CLEARANCE = 48 + 18  # dock height (panel-2 size) + gap

CSS = b"""
window.kestrel-pill-window { background-color: transparent; }
.kestrel-pill {
    background-color: rgba(42, 30, 24, 0.92);
    color: #FFF7EE;
    border-radius: 22px;
    padding: 9px 18px 9px 12px;
}
.kestrel-pill label { font-weight: 500; }
.kestrel-pill spinner { color: #F2A27A; }
"""


def parse_args(argv):
    name, icon, info = None, None, None
    if len(argv) >= 2 and argv[1].endswith(".desktop") and os.path.isfile(argv[1]):
        try:
            info = Gio.DesktopAppInfo.new_from_filename(argv[1])
        except TypeError:
            info = None
        if info is not None:
            name, icon = info.get_name(), info.get_icon()
    else:
        args = argv[1:]
        while args:
            a = args.pop(0)
            if a == "--title" and args:
                name = args.pop(0)
            elif a == "--icon-name" and args:
                icon = Gio.ThemedIcon.new(args.pop(0))
    return name or "app", icon, info


class Feedback:
    def __init__(self, name, icon, info):
        self.done_called = False
        self.window = None
        self.sn_id = None

        # Busy pointer through the standard startup-notification protocol;
        # cleared in finish(). Only for apps that declare StartupNotify.
        display = Gdk.Display.get_default()
        if info is not None and info.get_boolean("StartupNotify"):
            try:
                ctx = display.get_app_launch_context()
                self.sn_id = ctx.get_startup_notify_id(info, [])
            except GLib.Error:
                self.sn_id = None

        # Track windows that exist now; the first new normal window ends it.
        self.screen = Wnck.Screen.get_default()
        self.screen.force_update()
        self.known = {w.get_xid() for w in self.screen.get_windows()}
        self.screen.connect("window-opened", self.on_window_opened)
        # QA-005: an app that opens in a fraction of a second (or is already
        # open, e.g. Software running as a background service) can show its
        # window before this helper has started, so no "new" window ever
        # arrives and the pill stayed up to TIMEOUT_MS. If the app already has
        # a window, there is nothing to wait for.
        tokens = self.app_tokens(info)
        if tokens and any(self.window_matches(w, tokens) for w in self.screen.get_windows()):
            GLib.idle_add(self.finish)

        self.name, self.icon = name, icon
        GLib.timeout_add(SHOW_DELAY_MS, self.show)
        GLib.timeout_add(TIMEOUT_MS, self.finish)

    @staticmethod
    def app_tokens(info):
        """Lower-case names a window of this app is likely to carry in WM_CLASS."""
        if info is None:
            return set()
        t = set()
        for v in (info.get_id() or "", info.get_executable() or "", info.get_string("StartupWMClass") or ""):
            v = v.rsplit("/", 1)[-1].lower()
            for suffix in (".desktop",):
                v = v[: -len(suffix)] if v.endswith(suffix) else v
            if v and v not in ("kestrel-launch", "env", "sh", "bash", "python3", "flatpak"):
                t.add(v)
                t.add(v.rsplit(".", 1)[-1])     # org.gnome.Software -> software
        return {x for x in t if len(x) > 2}

    @staticmethod
    def window_matches(win, tokens):
        if win.get_window_type() not in (Wnck.WindowType.NORMAL, Wnck.WindowType.DIALOG):
            return False
        names = " ".join(filter(None, (win.get_class_group_name(), win.get_class_instance_name()))).lower()
        return any(tok in names for tok in tokens)

    def on_window_opened(self, _screen, win):
        if win.get_xid() in self.known:
            return
        if win.get_window_type() in (Wnck.WindowType.NORMAL, Wnck.WindowType.DIALOG):
            self.finish()

    def show(self):
        if self.done_called:
            return False
        provider = Gtk.CssProvider()
        provider.load_from_data(CSS)
        Gtk.StyleContext.add_provider_for_screen(
            Gdk.Screen.get_default(), provider, Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION)

        win = Gtk.Window(type=Gtk.WindowType.POPUP)   # not managed: no focus theft
        win.get_style_context().add_class("kestrel-pill-window")
        screen = win.get_screen()
        visual = screen.get_rgba_visual()
        composited = visual is not None and screen.is_composited()
        if composited:
            win.set_visual(visual)
            win.set_app_paintable(True)

        box = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=10)
        box.get_style_context().add_class("kestrel-pill")
        spinner = Gtk.Spinner()
        spinner.set_size_request(18, 18)
        spinner.start()
        box.pack_start(spinner, False, False, 0)
        # Only show the icon if the theme can draw it (never a broken image).
        if self.icon is not None and Gtk.IconTheme.get_default().lookup_by_gicon(
                self.icon, 24, Gtk.IconLookupFlags.FORCE_SIZE) is not None:
            box.pack_start(Gtk.Image.new_from_gicon(self.icon, Gtk.IconSize.LARGE_TOOLBAR),
                           False, False, 0)
        box.pack_start(Gtk.Label(label="Opening " + self.name), False, False, 0)
        win.add(box)
        box.show_all()

        # Bottom centre of the monitor under the pointer, just above the dock.
        display = Gdk.Display.get_default()
        seat = display.get_default_seat()
        _, px, py = seat.get_pointer().get_position()
        monitor = display.get_monitor_at_point(px, py) or display.get_primary_monitor()
        geo = monitor.get_geometry()
        w, h = box.get_preferred_size()[1].width, box.get_preferred_size()[1].height
        win.move(geo.x + (geo.width - w) // 2, geo.y + geo.height - DOCK_CLEARANCE - h)

        if composited:
            Gtk.Widget.set_opacity(win, 0.0)
        win.show()
        self.window = win
        if composited:
            self.fade(0.0, 1.0, None)
        return False

    def fade(self, start, end, then):
        steps = max(1, FADE_MS // 16)
        state = {"i": 0}

        def tick():
            state["i"] += 1
            t = state["i"] / steps
            if self.window is not None:
                Gtk.Widget.set_opacity(self.window, start + (end - start) * min(t, 1.0))
            if t >= 1.0:
                if then:
                    then()
                return False
            return True
        GLib.timeout_add(16, tick)

    def finish(self):
        if self.done_called:
            return False
        self.done_called = True
        if self.sn_id:
            Gdk.notify_startup_complete_with_id(self.sn_id)
        if self.window is not None and self.window.get_screen().is_composited():
            self.fade(Gtk.Widget.get_opacity(self.window), 0.0, Gtk.main_quit)
        else:
            Gtk.main_quit()
        return False


def main():
    name, icon, info = parse_args(ARGV)
    Feedback(name, icon, info)
    Gtk.main()


if __name__ == "__main__":
    main()
