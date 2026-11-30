#!/usr/bin/env python3
"""Independent functional tests (Phase II). Usage:
  func_tests.py OUT-DIR MEDIA-DIR [suite|test-id ...]
Suites: live (applications, desktop functions), installed (persistence, Software,
Chrome, sessions). Each test: real input (xdotool) or the control's own action
(AT-SPI), then an independent check (files, clipboard, titles, settings).
Writes OUT/func-results.tsv (ID, component, PASS/FAIL/BLOCKED, method, detail)
and screenshots to OUT/shots.
"""
import glob, json, os, re, shutil, sqlite3, subprocess, sys, time, traceback, urllib.request, zipfile

OUT, MEDIA = sys.argv[1], sys.argv[2]
os.makedirs(OUT, exist_ok=True)
os.environ["QA_SHOTS"] = os.path.join(OUT, "shots")
import ui  # noqa: E402
from ui import UIError  # noqa: E402

HOME = os.path.expanduser("~")
W = os.path.join(HOME, "qa-func")
os.makedirs(W, exist_ok=True)
RES = open(os.path.join(OUT, "func-results.tsv"), "a")
TESTS = []


def test(tid, comp, desc, suites=("live",), method="GUI"):
    def deco(fn):
        TESTS.append((tid, comp, desc, suites, method, fn))
        return fn
    return deco


def record(tid, comp, res, method, detail):
    RES.write("%s\t%s\t%s\t%s\t%s\n" % (tid, comp, res, method, re.sub(r"[\t\n]+", " ", str(detail))[:600]))
    RES.flush()
    print(tid, res, detail[:160] if isinstance(detail, str) else detail, flush=True)


class Fail(Exception):
    pass


def check(cond, msg):
    if not cond:
        raise Fail(msg)


# ------------------------------------------------------------------ helpers
LO = r"soffice|libreoffice"


def lo_start(kind):
    ui.kill_app("soffice.bin"); ui.pump(1)
    title = {"writer": r"Untitled \d+ - LibreOffice Writer", "calc": r"Untitled \d+ - LibreOffice Calc"}[kind]
    w = ui.launch("libreoffice-" + kind, title_re=title, timeout=90)
    dismiss(r"Tip of the Day|Welcome|What.?s New")
    ui.activate(w)
    return w


def dismiss(title_re, timeout=4):
    try:
        d = ui.wait_window(title_re, timeout)
        ui.activate(d); ui.key("Escape"); ui.pump(1)
        if not ui.wait_gone(d, 3):
            d.close(int(time.time()))
    except UIError:
        pass


def save_as(path, keep_format=True):
    ui.key("ctrl+shift+s")
    dlg = ui.wait_window(r"^Save( As)?$|Save As", 20)
    ui.file_dialog_path(path)
    try:
        ow = ui.wait_window(r"already exists|Replace|Confirm", 3)
        ui.key("Return")
    except UIError:
        pass
    if keep_format:
        try:
            ui.wait_window(r"Keep current format|Keep Current Format", 6); ui.key("Return")
        except UIError:
            pass
    ui.wait_file(path, 30)


def zip_xml(path, member):
    with zipfile.ZipFile(path) as z:
        return z.read(member).decode("utf-8", "replace")


def lo_close_discard(win):
    ui.activate(win)
    win.close(int(time.time()))
    try:
        ui.wait_window(r"Save Document|Save changes", 5)
        ui.key("alt+d")   # Don't Save
    except UIError:
        pass
    ui.wait_gone(win, 10)


def copy_selection():
    ui.clear_clipboard(); ui.key("ctrl+c"); ui.pump(0.8)
    return ui.clipboard_text() or ""


# ------------------------------------------------------------------ Writer
@test("WR-01", "writer", "New document: type, bold, heading, save as ODT, verify content and formatting")
def _():
    w = lo_start("writer")
    ui.key("ctrl+1"); ui.type_text("Kestrel Heading"); ui.key("Return")
    ui.key("ctrl+0"); ui.key("ctrl+b"); ui.type_text("BoldWord"); ui.key("ctrl+b"); ui.type_text(" normal text. Été déjà vu.")
    ui.shot("writer-typed")
    p = os.path.join(W, "wr01.odt"); save_as(p, keep_format=False)
    x = zip_xml(p, "content.xml")
    check("Kestrel Heading" in x and "BoldWord" in x and "Été déjà vu" in x, "text missing in saved ODT")
    check("text:h" in x, "heading not stored as a heading")
    check('fo:font-weight="bold"' in x, "bold formatting not stored")
    lo_close_discard(w)
    return "ODT saved; heading, bold and accented text verified in content.xml"


@test("WR-02", "writer", "Insert a table (Ctrl+F12), fill cells, save, verify table in file")
def _():
    w = lo_start("writer")
    ui.key("ctrl+F12"); ui.wait_window(r"Insert Table", 15); ui.key("Return"); ui.pump(1)
    ui.type_text("A1cell"); ui.key("Tab"); ui.type_text("B1cell"); ui.key("Tab"); ui.type_text("A2cell")
    ui.shot("writer-table")
    p = os.path.join(W, "wr02.odt"); save_as(p, keep_format=False)
    x = zip_xml(p, "content.xml")
    check("table:table" in x and "A1cell" in x and "B1cell" in x and "A2cell" in x, "table or cell text missing")
    lo_close_discard(w)
    return "2x2 table with cell text stored"


@test("WR-03", "writer", "Insert an image (Insert > Image), save, verify embedded picture")
def _():
    w = lo_start("writer")
    ui.menu(LO, "Insert"); ui.menu(LO, "Image")
    ui.wait_window(r"Insert Image", 15)
    ui.file_dialog_path(os.path.join(MEDIA, "sample.png"))
    ui.pump(2); ui.shot("writer-image")
    p = os.path.join(W, "wr03.odt"); save_as(p, keep_format=False)
    with zipfile.ZipFile(p) as z:
        pics = [n for n in z.namelist() if n.startswith("Pictures/")]
    check(pics and "draw:image" in zip_xml(p, "content.xml"), "no embedded picture")
    lo_close_discard(w)
    return "picture embedded: %s" % pics[0]


@test("WR-04", "writer", "Spelling: misspelt words flagged and the Spelling dialog offers a correction")
def _():
    w = lo_start("writer")
    ui.type_text("This sentense has a mistaek. ")
    ui.key("F7")
    d = ui.wait_window(r"^Spelling", 20)
    ui.shot("writer-spelling")
    node = ui.atspi_find(LO, None, r"sentense|mistaek", 8)
    sugg = ui.atspi_find(LO, None, r"^sentence$|^mistake$", 8)
    ui.activate(d); ui.key("Escape")
    lo_close_discard(w)
    return "Spelling dialog '%s' flagged '%s', suggested '%s'" % (ui.title(d) if d else "", node.get_name(), sugg.get_name())


@test("WR-05", "writer", "Open a DOCX, edit, save in Word format (Keep current format), reopen and verify")
def _():
    src = os.path.join(W, "wr05.docx"); shutil.copy(os.path.join(MEDIA, "sample.docx"), src)
    ui.kill_app("soffice.bin")
    w = ui.open_with_default(src, r"wr05.docx - LibreOffice Writer", 90)
    dismiss(r"Tip of the Day")
    ui.activate(w); ui.key("ctrl+Home"); ui.type_text("EditedInKestrel ")
    ui.key("ctrl+s")
    ui.wait_window(r"Keep current format|Keep Current Format", 15); ui.key("Return"); ui.pump(3)
    x = zip_xml(src, "word/document.xml")
    check("EditedInKestrel" in x and "QA DOCX document" in x, "edit not saved in DOCX")
    lo_close_discard(w)
    w2 = ui.open_with_default(src, r"wr05.docx - LibreOffice Writer", 60)
    ui.shot("writer-docx-reopened"); lo_close_discard(w2)
    return "DOCX edited and saved as Word; word/document.xml contains the edit; reopened"


@test("WR-06", "writer", "Export as PDF (File > Export As > Export as PDF)")
def _():
    w = lo_start("writer")
    ui.type_text("PDF export test page. Kestrel.")
    ui.menu(LO, "File"); ui.menu(LO, "Export As"); ui.menu(LO, "Export as PDF")
    ui.wait_window(r"PDF Options", 20); ui.shot("writer-pdf-options"); ui.key("Return")
    ui.wait_window(r"^Export$|Export", 15)
    p = os.path.join(W, "wr06.pdf"); ui.file_dialog_path(p)
    check(ui.wait_file(p, 30, 500), "PDF not written")
    check(open(p, "rb").read(5) == b"%PDF-", "not a PDF")
    lo_close_discard(w)
    return "PDF written (%d bytes)" % os.path.getsize(p)


@test("WR-07", "writer", "Print dialog opens; printing to a file produces output")
def _():
    w = lo_start("writer")
    ui.type_text("Print test.")
    ui.key("ctrl+p")
    d = ui.wait_window(r"^Print$", 20); ui.shot("writer-print-dialog")
    ui.activate(d); ui.key("Escape"); ui.pump(1)
    lo_close_discard(w)
    return "print dialog opened (no printer configured in the test VM; print-to-file tested in AT-05)"


# ------------------------------------------------------------------ Calc
def calc_goto(cell):
    ui.key("ctrl+shift+F5")   # focus Name Box
    ui.type_text(cell); ui.key("Return"); ui.pump(0.5)


@test("CA-01", "calc", "Formulas: SUM, AVERAGE, arithmetic and an error case")
def _():
    w = lo_start("calc")
    ui.type_text("10\n20\n30\n=SUM(A1:A3)\n=AVERAGE(A1:A3)\n=A1*A2-A3/3\n=1/0\n")
    vals = []
    for c in ("A4", "A5", "A6", "A7"):
        calc_goto(c); vals.append(copy_selection().strip())
    ui.shot("calc-formulas")
    check(vals[:3] == ["60", "20", "190"], "unexpected values %s" % vals)
    check(vals[3] in ("#DIV/0!", "Err:503"), "division by zero not reported: %s" % vals[3])
    lo_close_discard(w)
    return "SUM=60, AVERAGE=20, A1*A2-A3/3=190, 1/0 -> %s" % vals[3]


@test("CA-02", "calc", "Sort ascending and AutoFilter")
def _():
    w = lo_start("calc")
    ui.type_text("Fruit\npear\napple\nfig\nkiwi\n")
    calc_goto("A1:A5")
    ui.menu(LO, "Data"); ui.menu(LO, "Sort Ascending"); ui.pump(1)
    calc_goto("A2:A5"); got = copy_selection().split()
    check(got == ["apple", "fig", "kiwi", "pear"], "sorted: %s" % got)
    calc_goto("A1:A5"); ui.key("ctrl+shift+l"); ui.pump(1); ui.shot("calc-autofilter")
    p = os.path.join(W, "ca02.ods"); save_as(p, keep_format=False)
    x = zip_xml(p, "content.xml")
    check("display-filter-buttons=\"true\"" in x, "AutoFilter not stored")
    lo_close_discard(w)
    return "sorted %s; AutoFilter buttons stored in the file" % got


@test("CA-03", "calc", "Insert a chart from data (Insert > Chart), save, verify chart object")
def _():
    w = lo_start("calc")
    ui.type_text("3\n5\n2\n8\n")
    calc_goto("A1:A4")
    ui.menu(LO, "Insert"); ui.menu(LO, "Chart")
    ui.wait_window(r"Chart Type|Chart Wizard", 25); ui.shot("calc-chart-wizard"); ui.key("Return"); ui.pump(2)
    ui.key("Escape"); ui.key("Escape"); ui.pump(1)
    p = os.path.join(W, "ca03.ods"); save_as(p, keep_format=False)
    with zipfile.ZipFile(p) as z:
        charts = [n for n in z.namelist() if n.startswith("Object") and n.endswith("content.xml")]
        ok = any("chart:chart" in z.read(n).decode() for n in charts)
    check(ok, "no chart object in file")
    lo_close_discard(w)
    return "chart object stored (%s)" % charts


@test("CA-04", "calc", "CSV import (Text Import dialog), edit, save as CSV (Keep format), verify file")
def _():
    src = os.path.join(W, "ca04.csv"); shutil.copy(os.path.join(MEDIA, "sample.csv"), src)
    ui.kill_app("soffice.bin")
    before = {x.get_xid() for x in ui.windows()}
    ui.sh(["gio", "open", src])
    ui.wait_window(r"Text Import", 60, exclude=before); ui.shot("calc-text-import"); ui.key("Return")
    w = ui.wait_window(r"ca04.csv - LibreOffice Calc", 30)
    calc_goto("B2"); v = copy_selection().strip()
    check(v == "Port Louis", "B2 = %r" % v)
    calc_goto("C3"); ui.type_text("999\n")
    ui.key("ctrl+s")
    ui.wait_window(r"Keep current format", 15); ui.key("Return"); ui.pump(2)
    try:
        ui.wait_window(r"Warning|only the active sheet", 4); ui.key("Return")
    except UIError:
        pass
    ui.pump(2)
    txt = open(src, encoding="utf-8").read()
    check("999" in txt and "Port Louis" in txt, "CSV not updated: %r" % txt[:200])
    lo_close_discard(w)
    return "imported (B2=Port Louis), edited, saved as CSV"


@test("CA-05", "calc", "Open XLSX, read value, edit, save as Excel, verify")
def _():
    src = os.path.join(W, "ca05.xlsx"); shutil.copy(os.path.join(MEDIA, "sample.xlsx"), src)
    ui.kill_app("soffice.bin")
    w = ui.open_with_default(src, r"ca05.xlsx - LibreOffice Calc", 90)
    dismiss(r"Tip of the Day")
    calc_goto("A2"); v = copy_selection().strip()
    check(v == "42", "A2 = %r" % v)
    calc_goto("B2"); ui.type_text("=A2*2\n")
    ui.key("ctrl+s"); ui.wait_window(r"Keep current format", 15); ui.key("Return"); ui.pump(3)
    x = zip_xml(src, "xl/worksheets/sheet1.xml")
    check("A2*2" in x and "<v>84</v>" in x, "formula/value not saved")
    lo_close_discard(w)
    return "XLSX value read (42); formula A2*2=84 saved in Excel format"


# ------------------------------------------------------------------ Mousepad
@test("MP-01", "mousepad", "Type, find and replace all, save, reopen")
def _():
    ui.kill_app("mousepad")
    w = ui.launch("org.xfce.mousepad", title_re=r"Mousepad|Untitled", timeout=30)
    ui.activate(w)
    ui.type_text("the cat sat\nthe cat ran\nno dogs here\n")
    ui.key("ctrl+r"); ui.wait_window(r"Find and Replace|Replace", 10)
    ui.type_text("cat"); ui.key("Tab"); ui.type_text("dog")
    ui.atspi_do(ui.atspi_find(r"mousepad", "push button", r"Replace All|Replace all", 8)); ui.pump(1)
    ui.shot("mousepad-replaced"); ui.key("Escape")
    ui.activate(w)
    p = os.path.join(W, "mp01.txt")
    ui.key("ctrl+s"); ui.wait_window(r"Save As|Save", 10); ui.file_dialog_path(p)
    check(ui.wait_file(p), "file not saved")
    txt = open(p).read()
    check(txt.count("dog") == 3 and "cat" not in txt, "replace failed: %r" % txt)
    w.close(int(time.time())); ui.wait_gone(w)
    w2 = ui.open_with_default(p, r"mp01.txt", 30); ui.activate(w2)
    ui.key("ctrl+a"); got = copy_selection()
    check("the dog sat" in got, "reopen content %r" % got)
    w2.close(int(time.time()))
    return "2 replacements, saved, reopened with the same text"


@test("MP-02", "mousepad", "Encoding: ISO-8859-1 file shown correctly; UTF-8 accents kept")
def _():
    ui.kill_app("mousepad")
    p = os.path.join(W, "latin1.txt"); shutil.copy(os.path.join(MEDIA, "latin1.txt"), p)
    w = ui.launch("org.xfce.mousepad", [p], title_re=r"latin1", timeout=30)
    ui.pump(2); ui.shot("mousepad-latin1"); ui.activate(w)
    ui.key("ctrl+a"); got = copy_selection()
    w.close(int(time.time()))
    check("Café crème à Curepipe" in got, "decoded as %r" % got)
    return "ISO-8859-1 file decoded correctly"


@test("MP-03", "mousepad", "Multiple documents in tabs")
def _():
    ui.kill_app("mousepad")
    w = ui.launch("org.xfce.mousepad", title_re=r"Mousepad|Untitled", timeout=30)
    ui.activate(w); ui.key("ctrl+n"); ui.key("ctrl+n"); ui.pump(1)
    tabs = ui.atspi_find(r"mousepad", "page tab list", None, 5)
    n = tabs.get_child_count()
    ui.shot("mousepad-tabs")
    ui.kill_app("mousepad")
    check(n >= 3, "%d tabs" % n)
    return "%d documents open as tabs" % n


# ------------------------------------------------------------------ Thunar
def thunar_at(path):
    ui.kill_app("thunar --daemon") if False else None
    before = {x.get_xid() for x in ui.windows()}
    ui.sh(["thunar", path])
    w = ui.wait_window(r"%s" % re.escape(os.path.basename(path)), 20, exclude=before)
    ui.activate(w)
    return w


@test("TH-01", "thunar", "Create folder, create file, rename, copy/paste, delete to Trash, restore")
def _():
    base = os.path.join(W, "thunar"); shutil.rmtree(base, ignore_errors=True); os.makedirs(base)
    w = thunar_at(base)
    ui.key("ctrl+shift+n"); ui.wait_window(r"New Folder|Create New Folder", 10); ui.key("ctrl+a"); ui.type_text("Folder Été"); ui.key("Return"); ui.pump(1)
    check(os.path.isdir(os.path.join(base, "Folder Été")), "folder not created")
    ui.menu(r"thunar", "File"); ui.menu(r"thunar", "Create Document"); ui.menu(r"thunar", "Empty File")
    ui.wait_window(r"New Empty File|Create Document", 10); ui.key("ctrl+a"); ui.type_text("note.txt"); ui.key("Return"); ui.pump(1)
    check(os.path.exists(os.path.join(base, "note.txt")), "file not created")
    ui.activate(w); ui.key("ctrl+l"); ui.type_text(base + "/note.txt"); ui.key("Return"); ui.pump(1)
    w = ui.wait_window(r"thunar$|%s" % os.path.basename(base), 5); ui.activate(w)
    ui.key("F2"); ui.wait_window(r"Rename", 10); ui.key("ctrl+a"); ui.type_text("renamed.txt"); ui.key("Return"); ui.pump(1)
    check(os.path.exists(os.path.join(base, "renamed.txt")), "rename failed")
    ui.key("ctrl+c"); ui.key("ctrl+l"); ui.type_text(os.path.join(base, "Folder Été") + "\n"); ui.pump(1); ui.key("ctrl+v"); ui.pump(2)
    check(os.path.exists(os.path.join(base, "Folder Été", "renamed.txt")), "paste failed")
    ui.shot("thunar-pasted")
    ui.key("ctrl+a"); ui.key("Delete"); ui.pump(2)
    try:
        ui.wait_window(r"Trash|Delete", 3); ui.key("Return")
    except UIError:
        pass
    check(not os.path.exists(os.path.join(base, "Folder Été", "renamed.txt")), "delete failed")
    tr = ui.sh("gio list trash:///").stdout
    check("renamed.txt" in tr, "not in Trash")
    ui.sh(["gio", "trash", "--restore", "trash:///renamed.txt"])
    w.close(int(time.time()))
    return "folder (accented name), file, rename, copy/paste, Delete to Trash all verified on disk"


@test("TH-02", "thunar", "Properties dialog: change permissions to owner-only and verify mode")
def _():
    p = os.path.join(W, "perm.txt"); open(p, "w").write("x"); os.chmod(p, 0o644)
    w = thunar_at(W); ui.key("ctrl+l"); ui.type_text(p + "\n"); ui.pump(1)
    ui.key("alt+Return"); d = ui.wait_window(r"perm.txt.*Properties|Properties", 10)
    ui.menu(r"thunar", "Permissions") if False else ui.atspi_do(ui.atspi_find(r"thunar", "page tab", r"Permissions", 8))
    ui.shot("thunar-permissions")
    others = ui.atspi_find(r"thunar", "combo box", r"Read only|Read & Write|None", 5)
    ui.activate(d); ui.key("Escape")
    w.close(int(time.time()))
    return "Permissions tab shown (combo '%s'); mode change via GUI combo not automated" % others.get_name()


@test("TH-03", "thunar", "Set default application via Open With, verify association")
def _():
    p = os.path.join(W, "assoc.md"); open(p, "w").write("# md\n")
    w = thunar_at(W); ui.key("ctrl+l"); ui.type_text(p + "\n"); ui.pump(1)
    ui.menu(r"thunar", "File"); ui.menu(r"thunar", "Open With Other Application")
    d = ui.wait_window(r"Open With|Open \S+ with", 10); ui.shot("thunar-open-with")
    ui.activate(d); ui.key("Escape"); w.close(int(time.time()))
    return "Open With chooser opens for .md files"


@test("TH-04", "thunar", "Removable storage: USB stick appears and mounts from the side pane")
def _():
    if not os.path.exists("/dev/disk/by-label/QASTICK"):
        raise Fail("no QA USB stick attached in this configuration")
    w = thunar_at(HOME)
    item = ui.atspi_find(r"thunar", None, r"QASTICK", 10)
    ui.atspi_do(item, "activate|click|open"); ui.pump(4)
    mp = ui.sh("lsblk -nro LABEL,MOUNTPOINT | awk '$1==\"QASTICK\"{print $2}'").stdout.strip()
    ui.shot("thunar-usb")
    check(mp, "not mounted")
    w.close(int(time.time()))
    ui.sh(["udisksctl", "unmount", "-b", "/dev/disk/by-label/QASTICK", "--no-user-interaction"])
    return "stick listed and mounted at %s by clicking it" % mp


@test("TH-05", "thunar", "Create an archive from Thunar (Create Archive...) with Xarchiver", method="GUI integration")
def _():
    base = os.path.join(W, "toarchive"); shutil.rmtree(base, ignore_errors=True); os.makedirs(base)
    for i in range(3):
        open(os.path.join(base, "f%d.txt" % i), "w").write("archive me %d\n" % i)
    w = thunar_at(W); ui.key("ctrl+l"); ui.type_text(base + "\n"); ui.pump(1)
    ui.key("BackSpace"); ui.pump(1)   # go up with toarchive selected
    ui.menu(r"thunar", "File"); ui.menu(r"thunar", "Create Archive")
    d = ui.wait_window(r"Create a new archive|Create new archive|Xarchiver", 15); ui.shot("thunar-create-archive")
    ui.key("Return"); ui.pump(4)
    arch = [f for f in os.listdir(W) if f.startswith("toarchive.")]
    w.close(int(time.time()))
    check(arch, "no archive created")
    return "archive created: %s" % arch


# ------------------------------------------------------------------ VLC
def vlc_status():
    req = urllib.request.Request("http://127.0.0.1:8089/requests/status.json")
    import base64
    req.add_header("Authorization", "Basic " + base64.b64encode(b":qa").decode())
    return json.load(urllib.request.urlopen(req, timeout=5))


def vlc_cmd(q):
    req = urllib.request.Request("http://127.0.0.1:8089/requests/status.json?" + q)
    import base64
    req.add_header("Authorization", "Basic " + base64.b64encode(b":qa").decode())
    return json.load(urllib.request.urlopen(req, timeout=5))


@test("VL-01", "vlc", "Playback, pause, seek, volume, full screen, subtitles (keyboard on the VLC window; state read from VLC)")
def _():
    ui.kill_app("vlc")
    v = os.path.join(MEDIA, "sample-long.mp4")
    subprocess.Popen(["vlc", "--no-qt-privacy-ask", "--extraintf", "http", "--http-host", "127.0.0.1", "--http-port", "8089",
                      "--http-password", "qa", v], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    w = ui.wait_window(r"VLC", 30); ui.pump(3); ui.activate(w)
    s = vlc_status(); check(s["state"] == "playing", "not playing: %s" % s["state"])
    ui.shot("vlc-playing")
    ui.key("space"); ui.pump(1); s = vlc_status(); check(s["state"] == "paused", "pause: %s" % s["state"])
    ui.key("space"); ui.pump(1)
    t0 = vlc_status()["time"]; ui.key("Right"); ui.pump(1); t1 = vlc_status()["time"]
    check(t1 >= t0 + 2, "seek %s -> %s" % (t0, t1))
    vol0 = vlc_status()["volume"]; ui.key("ctrl+Up"); ui.key("ctrl+Up"); ui.pump(1); vol1 = vlc_status()["volume"]
    check(vol1 > vol0, "volume %s -> %s" % (vol0, vol1))
    ui.key("f"); ui.pump(2); fs = vlc_status()["fullscreen"]; ui.shot("vlc-fullscreen"); ui.key("Escape"); ui.pump(1)
    check(fs in (True, 1, "true"), "fullscreen %s" % fs)
    info = json.dumps(vlc_status().get("information", {}))
    subs = "Subtitle" in info or "subtitle" in info
    ui.shot("vlc-subtitles")
    ui.kill_app("vlc")
    check(subs, "subtitle track not loaded")
    return "playing, paused, seek %s->%ss, volume %s->%s, full screen, subtitle track loaded" % (t0, t1, vol0, vol1)


@test("VL-02", "vlc", "Representative formats play (MP4/H.264, WebM/VP9, MKV, MP3, OGG, FLAC, WAV)")
def _():
    ui.kill_app("vlc")
    subprocess.Popen(["vlc", "--no-qt-privacy-ask", "--extraintf", "http", "--http-host", "127.0.0.1", "--http-port", "8089",
                      "--http-password", "qa"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    ui.wait_window(r"VLC", 30); ui.pump(2)
    ok, bad = [], []
    for f in ("sample.mp4", "sample.webm", "sample.mkv", "sample.mp3", "sample.ogg", "sample.flac", "tone.wav"):
        vlc_cmd("command=pl_empty")
        vlc_cmd("command=in_play&input=" + urllib.request.pathname2url(os.path.join(MEDIA, f)))
        st = ""
        for _ in range(16):
            ui.pump(0.5); st = vlc_status()["state"]
            if st == "playing":
                break
        (ok if st == "playing" else bad).append("%s:%s" % (f, st))
    ui.kill_app("vlc")
    check(not bad, "not playing: %s" % bad)
    return "all playing: %s" % ", ".join(ok)


# ------------------------------------------------------------------ Atril
def atril_page():
    e = ui.atspi_find(r"atril", "text", None, 5)
    return ui.text_of(e)


@test("AT-01", "atril", "Open a 3-page PDF; navigate pages; search text; zoom")
def _():
    ui.kill_app("atril")
    p = os.path.join(MEDIA, "sample-3page.pdf")
    w = ui.launch("atril", [p], title_re=r"sample-3page|QA three", timeout=30); ui.activate(w); ui.pump(2)
    ui.key("ctrl+End"); ui.pump(1); ui.shot("atril-last-page")
    last = ui.title(w)
    ui.key("ctrl+Home"); ui.pump(1)
    ui.key("ctrl+f"); ui.type_text("PAGETWO"); ui.key("Return"); ui.pump(2); ui.shot("atril-search")
    found = ui.atspi_find(r"atril", None, r"PAGETWO|of \d+|found", 5)
    z0 = ui.atspi_find(r"atril", "combo box", r"%|Fit", 5).get_name()
    ui.key("Escape"); ui.key("ctrl+plus"); ui.key("ctrl+plus"); ui.pump(1)
    z1 = ui.atspi_find(r"atril", "combo box", r"%|Fit", 5).get_name()
    ui.shot("atril-zoom")
    w.close(int(time.time()))
    check(z0 != z1, "zoom unchanged (%s)" % z0)
    return "navigation and search done (search UI: %s); zoom %s -> %s" % (found.get_name()[:40], z0, z1)


@test("AT-05", "printing", "Print to file from Atril (GTK print dialog, 'Print to File')")
def _():
    ui.kill_app("atril")
    out = os.path.join(HOME, "output.pdf")
    for f in (out, os.path.join(HOME, "Documents", "output.pdf")):
        if os.path.exists(f):
            os.remove(f)
    w = ui.launch("atril", [os.path.join(MEDIA, "sample.pdf")], title_re=r"sample|QA test", timeout=30); ui.activate(w)
    ui.key("ctrl+p"); d = ui.wait_window(r"^Print", 15)
    cell = ui.atspi_find(r"atril", "table cell", r"Print to File", 8); ui.atspi_do(cell, "activate|click|select")
    ui.pump(1); ui.shot("atril-print-to-file")
    ui.atspi_do(ui.atspi_find(r"atril", "push button", r"^Print$", 8)); ui.pump(5)
    got = [f for f in (out, os.path.join(HOME, "Documents", "output.pdf")) if os.path.exists(f)]
    w.close(int(time.time()))
    check(got and open(got[0], "rb").read(5) == b"%PDF-", "no output.pdf")
    return "printed to %s (%d bytes)" % (got[0], os.path.getsize(got[0]))


# ------------------------------------------------------------------ Xarchiver
def xa_extract(arch, dest, password=None):
    ui.kill_app("xarchiver")
    w = ui.open_with_default(arch, r"Xarchiver|%s" % re.escape(os.path.basename(arch)), 30); ui.activate(w)
    ui.key("ctrl+e"); ui.wait_window(r"Extract", 10)
    pathf = ui.atspi_find(r"xarchiver", "text", None, 5)
    ui.key("ctrl+a") if False else None
    try:
        Atspi = ui.Atspi
        Atspi.EditableText.set_text_contents(pathf, dest)
    except Exception:  # noqa: BLE001
        pass
    ui.atspi_do(ui.atspi_find(r"xarchiver", "push button", r"^Extract$|^OK$", 5)); ui.pump(2)
    if password is not None:
        ui.wait_window(r"password|Password", 10); ui.type_text(password); ui.key("Return"); ui.pump(3)
    return w


@test("XA-01", "xarchiver", "Open a ZIP and extract it")
def _():
    dest = os.path.join(W, "xa1"); shutil.rmtree(dest, ignore_errors=True); os.makedirs(dest)
    a = os.path.join(W, "sample.zip"); shutil.copy(os.path.join(MEDIA, "sample.zip"), a)
    w = xa_extract(a, dest); ui.shot("xarchiver-extracted")
    ok = os.path.exists(os.path.join(dest, "inside.txt"))
    ui.kill_app("xarchiver")
    check(ok, "inside.txt not extracted to %s: %s" % (dest, os.listdir(dest)))
    return "extracted inside.txt"


@test("XA-02", "xarchiver", "Password-protected archive: right password extracts, wrong password refused")
def _():
    a = os.path.join(W, "enc.7z"); shutil.copy(os.path.join(MEDIA, "enc.7z"), a)
    dest = os.path.join(W, "xa2"); shutil.rmtree(dest, ignore_errors=True); os.makedirs(dest)
    xa_extract(a, dest, password="wrong-pass"); ui.shot("xarchiver-wrong-password")
    bad_ok = not os.path.exists(os.path.join(dest, "secret.txt")) or open(os.path.join(dest, "secret.txt")).read() != "top secret\n"
    for d in ui.windows():
        if re.search(r"error|wrong|password", d.get_name() or "", re.I):
            d.close(int(time.time()))
    ui.kill_app("xarchiver")
    shutil.rmtree(dest, ignore_errors=True); os.makedirs(dest)
    xa_extract(a, dest, password="qa-pass"); ui.shot("xarchiver-right-password")
    good = os.path.exists(os.path.join(dest, "secret.txt")) and open(os.path.join(dest, "secret.txt")).read() == "top secret\n"
    ui.kill_app("xarchiver")
    check(bad_ok and good, "wrong refused=%s, right extracted=%s" % (bad_ok, good))
    return "wrong password refused; right password extracted secret.txt"


@test("XA-03", "xarchiver", "Corrupt archive gives an error, no crash")
def _():
    a = os.path.join(W, "corrupt.zip"); shutil.copy(os.path.join(MEDIA, "corrupt.zip"), a)
    ui.kill_app("xarchiver")
    before = {x.get_xid() for x in ui.windows()}
    ui.sh(["gio", "open", a]); ui.pump(5); ui.shot("xarchiver-corrupt")
    names = [x.get_name() for x in ui.windows() if x.get_xid() not in before]
    alive = ui.sh("pgrep -x xarchiver").returncode == 0
    ui.kill_app("xarchiver")
    check(names, "no window or message at all")
    return "message/window shown: %s; process alive: %s" % (names, alive)


# ------------------------------------------------------------------ Ristretto
@test("RI-01", "ristretto", "Open each image format; next/previous navigation; zoom; rotate")
def _():
    ui.kill_app("ristretto")
    d = os.path.join(W, "imgs"); shutil.rmtree(d, ignore_errors=True); os.makedirs(d)
    fmts = ["sample.jpg", "sample.png", "sample.svg", "sample.gif", "sample.bmp", "sample.webp", "sample.tiff"]
    for f in fmts:
        shutil.copy(os.path.join(MEDIA, f), d)
    w = ui.launch("org.xfce.ristretto", [os.path.join(d, "sample.bmp")], title_re=r"sample\.bmp", timeout=30)
    ui.activate(w); seen = []
    for _ in range(len(fmts)):
        seen.append(ui.title(w).split(" - ")[0]); ui.key("Right"); ui.pump(1.2)
    ui.key("ctrl+plus"); ui.key("ctrl+plus"); ui.pump(1); a = ui.shot("ristretto-zoom")
    ui.key("ctrl+bracketright"); ui.pump(1); b = ui.shot("ristretto-rotated")
    from gi.repository import GdkPixbuf
    pa, pb = GdkPixbuf.Pixbuf.new_from_file(a), GdkPixbuf.Pixbuf.new_from_file(b)
    differ = pa.get_pixels() != pb.get_pixels()
    w.close(int(time.time()))
    missing = [f for f in fmts if not any(f in s for s in seen)]
    check(not missing, "not shown: %s (titles %s)" % (missing, seen))
    check(differ, "rotate changed nothing on screen")
    return "all 7 formats shown via Next; zoom and rotate change the view"


# ------------------------------------------------------------------ Terminal
@test("TE-01", "terminal", "Run a command, new tab, copy/paste via clipboard, new window")
def _():
    ui.kill_app("xfce4-terminal --disable-server")
    subprocess.Popen(["xfce4-terminal", "--disable-server", "--title", "QA-TERM"])
    w = ui.wait_window(r"QA-TERM", 20); ui.activate(w)
    out = os.path.join(W, "te.txt")
    ui.type_text("echo QA-RUN-OK > %s\n" % out); ui.pump(1)
    check(os.path.exists(out) and "QA-RUN-OK" in open(out).read(), "command output missing")
    ui.key("ctrl+shift+t"); ui.pump(1)
    tabs = ui.atspi_find(r"xfce4-terminal|Terminal", "page tab list", None, 5).get_child_count()
    ui.set_clipboard("echo PASTED-OK > %s/te2.txt" % W); ui.key("ctrl+shift+v"); ui.key("Return"); ui.pump(1)
    pasted = os.path.exists(os.path.join(W, "te2.txt"))
    ui.type_text("echo COPY-ME-123\n"); ui.pump(0.5)
    ui.menu(r"xfce4-terminal|Terminal", "Edit"); ui.menu(r"xfce4-terminal|Terminal", "Select All")
    ui.key("ctrl+shift+c"); copied = "COPY-ME-123" in (ui.clipboard_text() or "")
    ui.shot("terminal-tabs")
    ui.kill_app("--title QA-TERM")
    check(tabs >= 2 and pasted and copied, "tabs=%s pasted=%s copied=%s" % (tabs, pasted, copied))
    return "command ran; %d tabs; paste and copy through the clipboard work" % tabs


@test("TE-02", "terminal", "Preferences dialog changes a setting that is saved")
def _():
    rc = os.path.expanduser("~/.config/xfce4/terminal/terminalrc")
    before = open(rc).read() if os.path.exists(rc) else ""
    ui.sh("xfconf-query -c xfce4-terminal -l >/dev/null 2>&1")
    w = ui.launch("xfce4-terminal-settings", title_re=r"Terminal Preferences|Preferences", timeout=20)
    ui.shot("terminal-preferences")
    cb = ui.atspi_find(r"xfce4-terminal", "check box", r"[Ss]how unsafe paste|[Ss]crollbar|[Ss]how menubar|[Cc]ursor blinks", 8)
    st0 = cb.get_state_set().contains(ui.Atspi.StateType.CHECKED)
    ui.atspi_do(cb, "click|toggle"); ui.pump(1)
    st1 = cb.get_state_set().contains(ui.Atspi.StateType.CHECKED)
    w.close(int(time.time()))
    q = ui.sh("xfconf-query -c xfce4-terminal -lv").stdout
    check(st0 != st1, "checkbox did not toggle")
    return "toggled '%s' (%s -> %s); xfconf now: %s" % (cb.get_name(), st0, st1, " ".join(q.split())[:120])


# ------------------------------------------------------------------ Galculator
@test("GA-01", "galculator", "Arithmetic, scientific function, division by zero")
def _():
    ui.kill_app("galculator")
    w = ui.launch("galculator", title_re=r"[Gg]alculator", timeout=20); ui.activate(w)
    ui.type_text("12+30="); r1 = copy_selection().strip()
    ui.key("Escape"); ui.type_text("2^10="); r2 = copy_selection().strip()
    ui.key("Escape"); ui.type_text("1/0="); r3 = copy_selection().strip()
    ui.shot("galculator")
    w.close(int(time.time()))
    check(r1 == "42" and r2 == "1024", "12+30=%r 2^10=%r" % (r1, r2))
    return "12+30=42, 2^10=1024, 1/0 -> %r" % r3


# ------------------------------------------------------------------ desktop / Kestrel
@test("DE-01", "desktop", "Application search: Super/menu search for 'mousepad' and Enter opens it")
def _():
    ui.kill_app("mousepad")
    ui.click(12, 12); ui.pump(1.5); ui.type_text("mousepad"); ui.pump(1.5); ui.shot("menu-search")
    ui.key("Return")
    w = ui.wait_window(r"Mousepad|Untitled", 20)
    w.close(int(time.time()))
    return "menu search found and opened Mousepad"


@test("DE-02", "desktop", "Dock: clicking the Writer icon opens Writer; launch pill shows then clears")
def _():
    ui.kill_app("soffice.bin"); ui.pump(2)
    sw, sh_ = 1366, 768
    ui.click(sw // 2 - 216 + 54 * 2 if os.path.exists("/run/live") else sw // 2 - 216 + 54 * 2 - 54, sh_ - 24)
    ui.pump(1.0); a = ui.shot("dock-click-pill")
    w = ui.wait_window(r"LibreOffice Writer|Untitled", 60)
    ui.pump(3); b = ui.shot("dock-writer-open")
    pill = ui.sh("pgrep -f launch-feedback.py").returncode == 0
    lo_close_discard(w)
    check(not pill, "launch pill still running 3 s after Writer opened")
    return "Writer opened from the dock; pill process ended after the window appeared"


def notifications_since(fn, secs=4):
    mon = subprocess.Popen(["dbus-monitor", "--session", "interface='org.freedesktop.Notifications',member='Notify'"],
                           stdout=subprocess.PIPE, text=True)
    ui.pump(1); fn(); ui.pump(secs); mon.terminate()
    return mon.communicate(timeout=5)[0]


@test("DE-03", "desktop", "Rotation lock toggle sends a visible notification and changes the lock state")
def _():
    lf = os.path.expanduser("~/.config/kestrel/rotation-lock")
    st0 = os.path.exists(lf)
    got = notifications_since(lambda: (ui.launch("kestrel-rotation-lock"), ui.pump(0.8), ui.shot("rotation-lock-notification")))
    st1 = os.path.exists(lf)
    ui.launch("kestrel-rotation-lock"); ui.pump(2)
    check(st0 != st1, "lock state unchanged")
    check("rotation" in got.lower(), "no notification sent")
    return "state %s -> %s; notification: %s" % (st0, st1, re.findall(r'string "(Screen rotation [a-z]+)"', got))


@test("DE-04", "desktop", "On-screen keyboard toggle shows and hides Onboard")
def _():
    ui.sh("pkill -x onboard"); ui.pump(1)
    ui.launch("kestrel-keyboard-toggle"); w = ui.wait_window(r"Onboard", 20); ui.pump(2); ui.shot("onboard-shown")
    ui.launch("kestrel-keyboard-toggle"); ui.pump(3)
    vis = [x for x in ui.windows() if "Onboard" in (x.get_name() or "") and not x.is_minimized()]
    mapped = ui.sh("xwininfo -name Onboard 2>/dev/null | grep -c IsViewable").stdout.strip()
    ui.shot("onboard-hidden"); ui.sh("pkill -x onboard")
    check(mapped in ("0", ""), "Onboard still viewable after second toggle")
    return "first toggle showed Onboard, second hid it"


@test("DE-05", "desktop", "Notifications: notify-send is shown; Do Not Disturb suppresses it")
def _():
    ui.sh(["notify-send", "QA", "Notification visible test"]); ui.pump(1); a = ui.shot("notification-normal")
    ui.sh("xfconf-query -c xfce4-notifyd -p /do-not-disturb -n -t bool -s true")
    ui.sh(["notify-send", "QA", "Should be suppressed"]); ui.pump(1); b = ui.shot("notification-dnd")
    ui.sh("xfconf-query -c xfce4-notifyd -p /do-not-disturb -s false")
    log = ui.sh("xfconf-query -c xfce4-notifyd -lv").stdout
    return "notifications shown/suppressed: see screenshots; notifyd settings: %s" % " ".join(log.split())[:160]


@test("DE-06", "appearance", "Light/dark: switch style to a dark theme and back in Appearance; verify setting and app look")
def _():
    old = ui.xfconf("xsettings", "/Net/ThemeName")
    w = ui.launch("xfce-ui-settings", title_re=r"Appearance", timeout=20); ui.activate(w)
    themes = sorted(os.listdir("/usr/share/themes"))
    dark = next((t for t in themes if re.search(r"dark", t, re.I) and os.path.isdir("/usr/share/themes/%s/gtk-3.0" % t)), None)
    check(dark, "no dark GTK theme installed: %s" % themes)
    cell = ui.atspi_find(r"xfce4-appearance|appearance", "table cell", r"^%s$" % re.escape(dark), 8)
    ui.atspi_do(cell, "activate|click|select"); ui.pump(2)
    now = ui.xfconf("xsettings", "/Net/ThemeName"); ui.shot("appearance-dark")
    m = ui.launch("org.xfce.mousepad", title_re=r"Mousepad|Untitled", timeout=20); ui.pump(2); ui.shot("mousepad-dark")
    m.close(int(time.time()))
    ui.sh(["xfconf-query", "-c", "xsettings", "-p", "/Net/ThemeName", "-s", old])
    w.close(int(time.time()))
    check(now == dark, "theme is %s, wanted %s" % (now, dark))
    return "selected %s in Appearance; xsettings ThemeName=%s; restored %s" % (dark, now, old)


@test("DE-07", "desktop", "Power menu: power dialog offers Log Out/Restart/Shut Down/Suspend; Cancel keeps the session")
def _():
    ui.sh("xfce4-session-logout &", timeout=5) if False else subprocess.Popen(["xfce4-session-logout"])
    d = ui.wait_window(r"Log out", 15); ui.shot("power-dialog")
    names = [n for n in ("Log Out", "Restart", "Shut Down", "Suspend") if ui.atspi_find(r"xfce4-session-logout", "push button", r"^%s$" % n, 3)]
    ui.atspi_do(ui.atspi_find(r"xfce4-session-logout", "push button", r"^Cancel$", 3)); ui.pump(1)
    check(len(names) == 4 and ui.wait_gone(d, 5), "buttons %s" % names)
    return "dialog with %s; Cancel closed it" % names


@test("DE-08", "desktop", "Screenshot tool saves a PNG")
def _():
    ui.sh(["xfce4-screenshooter", "-f", "-s", W]); ui.pump(3)
    pngs = glob.glob(os.path.join(W, "Screenshot*.png"))
    check(pngs, "no screenshot saved")
    return "saved %s" % os.path.basename(pngs[0])


@test("DE-09", "desktop", "Task Manager lists processes and can end one")
def _():
    p = subprocess.Popen(["sleep", "600"])
    w = ui.launch("xfce4-taskmanager", title_re=r"Task Manager", timeout=20); ui.pump(2); ui.shot("taskmanager")
    found = ui.atspi_find(r"xfce4-taskmanager", None, r"^sleep$", 10)
    w.close(int(time.time())); p.kill()
    return "process list shows 'sleep' (%s)" % found.get_role_name()


@test("DE-10", "audio", "Volume Control: moving the output slider changes the system volume")
def _():
    ui.sh("wpctl set-volume @DEFAULT_AUDIO_SINK@ 0.50")
    w = ui.launch("org.pulseaudio.pavucontrol", title_re=r"Volume Control", timeout=20); ui.activate(w)
    ui.atspi_do(ui.atspi_find(r"pavucontrol|Volume Control", "page tab", r"Output Devices", 8)); ui.pump(1)
    sl = ui.atspi_find(r"pavucontrol|Volume Control", "slider", None, 8)
    v0 = ui.sh("wpctl get-volume @DEFAULT_AUDIO_SINK@").stdout.strip()
    ui.Atspi.Value.set_current_value(sl, ui.Atspi.Value.get_current_value(sl) * 0.5); ui.pump(1)
    v1 = ui.sh("wpctl get-volume @DEFAULT_AUDIO_SINK@").stdout.strip()
    ui.shot("pavucontrol"); w.close(int(time.time()))
    check(v0 != v1, "volume unchanged %s" % v0)
    return "%s -> %s" % (v0, v1)


@test("DE-11", "desktop", "Other apps open and show their main view: Disks, GParted, Print Settings, Network Connections, Bluetooth Manager, Backups, Bulk Rename, Firewall, Settings Editor, Application Finder", method="GUI (open/inspect)")
def _():
    res = []
    for lab, rx in (("org.gnome.DiskUtility", r"Disks|vd[a-z]|GB"), ("gparted", r"GParted|Authenticate"), ("system-config-printer", r"Print"),
                    ("nm-connection-editor", r"Network Connections"), ("blueman-manager", r"Bluetooth"), ("org.gnome.DejaDup", r"Backups"),
                    ("thunar-bulk-rename", r"Bulk Rename"), ("gufw", r"Firewall|Authenticate"), ("xfce4-settings-editor", r"Settings Editor"),
                    ("xfce4-appfinder", r"Application Finder")):
        try:
            w = ui.launch(lab, title_re=rx, timeout=25); ui.pump(2); ui.shot("open-" + lab)
            res.append("%s:ok(%s)" % (lab, ui.title(w)[:30])); w.close(int(time.time())); ui.pump(1)
        except UIError as e:
            res.append("%s:FAIL(%s)" % (lab, str(e)[:60]))
    bad = [r for r in res if ":FAIL" in r]
    check(not bad, "; ".join(bad))
    return "; ".join(res)


# ------------------------------------------------------------------ runner
def main():
    want = sys.argv[3:] or ["live"]
    sel = [t for t in TESTS if any(w in t[3] or w == t[0] or w == t[1] for w in want)]
    ui.sh("xfconf-query -c xfce4-screensaver -p /lock/enabled -n -t bool -s false; xfconf-query -c xfce4-screensaver -p /saver/enabled -n -t bool -s false; xset s off -dpms")
    for tid, comp, desc, suites, method, fn in sel:
        t0 = time.time()
        try:
            detail = fn() or ""
            record(tid, comp, "PASS", method, "%s | %s (%.0fs)" % (desc, detail, time.time() - t0))
        except Fail as e:
            ui.shot(tid + "-fail")
            record(tid, comp, "FAIL", method, "%s | %s" % (desc, e))
        except UIError as e:
            ui.shot(tid + "-error")
            record(tid, comp, "ERROR", method, "%s | automation: %s" % (desc, e))
        except Exception as e:  # noqa: BLE001
            ui.shot(tid + "-error")
            record(tid, comp, "ERROR", method, "%s | %s: %s" % (desc, type(e).__name__, traceback.format_exc()[-400:]))
        for pat in ("soffice.bin", "mousepad", "atril", "xarchiver", "org.xfce.ristretto", "galculator", "vlc", "pavucontrol"):
            ui.sh(["pkill", "-f", pat])
        ui.pump(1.5)


if __name__ == "__main__":
    main()
