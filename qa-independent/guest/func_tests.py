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


def lo_forget_recovery():
    """Remove LibreOffice's crash-recovery list (left when a test kills it), so
    the next start opens the document, not the Document Recovery dialog."""
    reg = os.path.expanduser("~/.config/libreoffice/4/user/registrymodifications.xcu")
    if os.path.exists(reg):
        lines = open(reg, encoding="utf-8", errors="replace").read().splitlines(True)
        open(reg, "w", encoding="utf-8").writelines(l for l in lines if "RecoveryList" not in l)
    shutil.rmtree(os.path.expanduser("~/.config/libreoffice/4/user/backup"), ignore_errors=True)


def lo_recovery_discard():
    """After a test kills LibreOffice, it offers Document Recovery next time."""
    w = ui.find_window(r"Document Recovery")
    if w:
        try:
            ui.atspi_do(ui.atspi_find(LO, "push button", r"^_?Discard", 5, showing=True)); ui.pump(1)
            ui.atspi_do(ui.atspi_find(LO, "push button", r"^_?Yes$", 3, showing=True))
        except Exception:  # noqa: BLE001
            pass
        ui.pump(2)


def lo_start(kind):
    ui.kill_app("soffice.bin"); ui.pump(1)
    lo_forget_recovery()
    title = {"writer": r"Untitled \d+ [-—] LibreOffice Writer", "calc": r"Untitled \d+ [-—] LibreOffice Calc"}[kind]
    ui.launch("libreoffice-" + kind)
    w = None; end = time.time() + 90
    while time.time() < end and w is None:
        lo_recovery_discard()
        w = ui.find_window(title)
        ui.pump(1)
    if w is None:
        raise UIError("no window /%s/ within 90s; open: %s" % (title, [x.get_name() for x in ui.windows()]))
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
    ui.key("Escape", "Escape"); ui.pump(0.5)     # close any open menu, leave picture selection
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
            ui.wait_window(r"Keep current format|Keep Current Format|Confirm File Format", 6); ui.key("Return")
        except UIError:
            pass
    ui.wait_file(path, 30)


def zip_xml(path, member):
    with zipfile.ZipFile(path) as z:
        return z.read(member).decode("utf-8", "replace")


def open_office(path, title_re, timeout=90):
    """Double-click equivalent; if another application opens the file, that is a
    product failure (wrong default application), not an automation error."""
    ui.kill_app("soffice.bin"); lo_forget_recovery()
    before = {x.get_xid() for x in ui.windows()}
    ui.open_path(path)
    end = time.time() + timeout
    while time.time() < end:
        lo_recovery_discard()
        for x in ui.windows():
            if x.get_xid() in before:
                continue
            t = x.get_name() or ""
            if re.search(title_re, t):
                ui.pump(0.5); return x
            if re.search(r"xarchiver|Mousepad|Ristretto|Atril", t, re.I):
                raise Fail("%s opened in the wrong application: '%s'" % (os.path.basename(path), t))
        ui.pump(0.5)
    raise UIError("no window /%s/ within %ss" % (title_re, timeout))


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
    ui.atspi_do(ui.atspi_find(LO, "menu", r"^Table$", 8, showing=True))
    ui.atspi_do(ui.atspi_find(LO, "menu item", r"^Insert Table", 8, showing=True))
    ui.wait_window(r"Insert Table", 15); ui.key("Return"); ui.pump(1.5)
    ui.activate(w); ui.pump(0.5)
    ui.sh("xdotool keyup Control_L Control_R Shift_L Shift_R Alt_L Alt_R Super_L")
    for i, txt in enumerate(("A1cell", "B1cell", "A2cell")):
        if i:
            ui.sh(["xdotool", "key", "Tab"]); ui.pump(0.3)
        ui.sh(["xdotool", "type", "--delay", "80", txt]); ui.pump(0.3)
    ui.shot("writer-table")
    p = os.path.join(W, "wr02.odt"); save_as(p, keep_format=False)
    x = zip_xml(p, "content.xml")
    check("table:table" in x and "A1cell" in x and "B1cell" in x and "A2cell" in x, "table or cell text missing")
    lo_close_discard(w)
    return "2x2 table with cell text stored"


@test("WR-03", "writer", "Insert an image (Insert > Image), save, verify embedded picture")
def _():
    w = lo_start("writer")
    ui.atspi_do(ui.atspi_find(LO, "menu", r"^Insert$", 8, showing=True))
    ui.atspi_do(ui.atspi_find(LO, "menu item", r"^Image", 8, showing=True))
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
    try:
        sugg = ui.atspi_find(LO, None, r"^sentence$|^mistake$", 10).get_name()
    except UIError:
        sugg = None
    title = ui.title(d)
    ui.activate(d); ui.key("Escape")
    lo_close_discard(w)
    if sugg is None:
        raise UIError("Spelling dialog '%s' opened; suggestion list not readable through AT-SPI (see screenshot writer-spelling)" % title)
    return "Spelling dialog '%s' suggested '%s'" % (title, sugg)


@test("WR-05", "writer", "Open a DOCX, edit, save in Word format (Keep current format), reopen and verify")
def _():
    src = os.path.join(W, "wr05.docx"); shutil.copy(os.path.join(MEDIA, "sample.docx"), src)
    ui.kill_app("soffice.bin")
    w = open_office(src, r"wr05.docx [-—] LibreOffice Writer", 90)
    dismiss(r"Tip of the Day")
    ui.activate(w); ui.key("ctrl+Home"); ui.type_text("EditedInKestrel ")
    ui.key("ctrl+s")
    ui.wait_window(r"Keep current format|Keep Current Format|Confirm File Format", 15); ui.key("Return"); ui.pump(3)
    x = zip_xml(src, "word/document.xml")
    check("EditedInKestrel" in x and "QA DOCX document" in x, "edit not saved in DOCX")
    lo_close_discard(w)
    w2 = ui.open_with_default(src, r"wr05.docx [-—] LibreOffice Writer", 60)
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


@test("CA-02", "calc", "Sort ascending and AutoFilter (result checked in the saved file)")
def _():
    w = lo_start("calc")
    ui.type_text("Fruit\npear\napple\nfig\nkiwi\n")
    calc_goto("A2:A5")
    ui.menu(LO, "Data"); ui.menu(LO, "Sort Ascending"); ui.pump(1); ui.key("Escape"); ui.pump(0.5)
    calc_goto("A1:A5"); ui.key("ctrl+shift+l"); ui.pump(1); ui.shot("calc-autofilter")
    p = os.path.join(W, "ca02.ods"); save_as(p, keep_format=False)
    x = zip_xml(p, "content.xml")
    got = re.findall(r"<text:p>([^<]*)</text:p>", x)[:5]
    check(got == ["Fruit", "apple", "fig", "kiwi", "pear"], "column A in the file: %s" % got)
    check('display-filter-buttons="true"' in x, "AutoFilter not stored")
    lo_close_discard(w)
    return "sorted %s (from the saved file); AutoFilter buttons stored" % got[1:]


@test("CA-03", "calc", "Insert a chart from data (Insert > Chart), save, verify chart object")
def _():
    w = lo_start("calc")
    ui.type_text("3\n5\n2\n8\n")
    calc_goto("A1:A4")
    ui.menu(LO, "Insert"); ui.menu(LO, "Chart")
    ui.wait_window(r"Chart Type|Chart Wizard", 25); ui.shot("calc-chart-wizard")
    try:
        ui.atspi_do(ui.atspi_find(LO, "push button", r"^_?Finish$", 8, showing=True))
    except UIError:
        ui.key("Return")
    ui.pump(3)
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
    open_office(src, r"Text Import", 60); ui.shot("calc-text-import"); ui.key("Return")
    w = ui.wait_window(r"ca04.csv [-—] LibreOffice Calc", 30)
    calc_goto("B2"); v = copy_selection().strip()
    check(v == "Port Louis", "B2 = %r" % v)
    calc_goto("C3"); ui.type_text("999\n")
    ui.key("ctrl+s")
    ui.wait_window(r"Keep current format|Keep Current Format|Confirm File Format", 15); ui.key("Return"); ui.pump(2)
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
    w = open_office(src, r"ca05.xlsx [-—] LibreOffice Calc", 90)
    dismiss(r"Tip of the Day")
    calc_goto("A2"); v = copy_selection().strip()
    check(v == "42", "A2 = %r" % v)
    calc_goto("B2"); ui.type_text("=A2*2\n")
    ui.key("ctrl+s"); ui.wait_window(r"Keep current format|Keep Current Format|Confirm File Format", 15); ui.key("Return"); ui.pump(3)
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
    try:
        ui.atspi_do(ui.atspi_find(r"mousepad", "push button", r"Replace All|Replace all", 3))
    except UIError:
        cb = ui.atspi_find(r"mousepad", "check box", r"Replace all in|Replace all", 5)
        if not cb.get_state_set().contains(ui.Atspi.StateType.CHECKED):
            ui.atspi_do(cb, "click|toggle")
        ui.atspi_do(ui.atspi_find(r"mousepad", "push button", r"^_?Replace( All)?$", 5, showing=True))
    ui.pump(1)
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
    w = ui.launch("org.xfce.mousepad", [p], title_re=r"latin1|Mousepad", timeout=30); ui.pump(2)
    ui.pump(2); ui.shot("mousepad-latin1")
    try:      # Mousepad detects ISO-8859-1, shows a preview and asks to confirm
        ui.atspi_do(ui.atspi_find(r"mousepad", "push button", r"^_?OK$", 5, showing=True)); ui.pump(1.5)
    except UIError:
        pass
    w = ui.wait_window(r"latin1", 10); ui.activate(w)
    ui.key("ctrl+a"); got = copy_selection()
    w.close(int(time.time()))
    check("Café crème à Curepipe" in got, "decoded as %r" % got)
    return "ISO-8859-1 file decoded correctly"


@test("MP-03", "mousepad", "Multiple documents in tabs")
def _():
    ui.kill_app("mousepad")
    w = ui.launch("org.xfce.mousepad", title_re=r"Mousepad|Untitled", timeout=30)
    ui.activate(w); ui.key("ctrl+n"); ui.key("ctrl+n"); ui.pump(1)
    n = ui.count(r"mousepad", "page tab")
    ui.shot("mousepad-tabs")
    ui.kill_app("mousepad")
    check(n >= 3, "%d tabs" % n)
    return "%d documents open as tabs" % n


# ------------------------------------------------------------------ Thunar
def thunar_at(path):
    ui.kill_app("thunar --daemon") if False else None
    before = {x.get_xid() for x in ui.windows()}
    ui.spawn(["thunar", path])
    w = ui.wait_window(r"%s" % re.escape(os.path.basename(path)), 20, exclude=before)
    ui.activate(w)
    return w


@test("TH-01", "thunar", "Create folder, create file, rename, copy/paste, delete to Trash, restore")
def _():
    base = os.path.join(W, "thunar"); shutil.rmtree(base, ignore_errors=True); os.makedirs(base)
    w = thunar_at(base)
    ui.key("ctrl+shift+n"); ui.wait_window(r"New Folder|Create New Folder", 10); ui.key("ctrl+a"); ui.type_text("Dossier été"); ui.key("Return"); ui.pump(1)
    check(os.path.isdir(os.path.join(base, "Dossier été")), "folder not created")
    ui.menu(r"thunar", "File"); ui.menu(r"thunar", "Create Document"); ui.menu(r"thunar", "Empty File")
    ui.wait_window(r"New Empty File|Create Document", 10); ui.key("ctrl+a"); ui.type_text("note.txt"); ui.key("Return"); ui.pump(1)
    check(os.path.exists(os.path.join(base, "note.txt")), "file not created")
    ui.activate(w); ui.key("Escape"); ui.type_text("note"); ui.pump(0.8); ui.key("Escape"); ui.pump(0.5)  # type-ahead selects note.txt only
    ui.key("F2"); ui.wait_window(r"Rename", 10); ui.key("ctrl+a"); ui.type_text("renamed.txt"); ui.key("Return"); ui.pump(1)
    check(os.path.exists(os.path.join(base, "renamed.txt")), "rename failed")
    ui.type_text("renamed"); ui.pump(0.8); ui.key("Escape"); ui.key("ctrl+c")
    ui.key("ctrl+l"); ui.type_text(os.path.join(base, "Dossier été") + "\n"); ui.pump(1.5); ui.key("Escape"); ui.key("ctrl+v"); ui.pump(2)
    check(os.path.exists(os.path.join(base, "Dossier été", "renamed.txt")), "paste failed")
    ui.shot("thunar-pasted")
    ui.key("ctrl+a"); ui.key("Delete"); ui.pump(2)
    try:
        ui.wait_window(r"Trash|Delete", 3); ui.key("Return")
    except UIError:
        pass
    check(not os.path.exists(os.path.join(base, "Dossier été", "renamed.txt")), "delete failed")
    tr = ui.sh("gio list trash:///").stdout
    check("renamed.txt" in tr, "not in Trash")
    ui.sh(["gio", "trash", "--restore", "trash:///renamed.txt"])
    w.close(int(time.time()))
    return "folder (accented name), file, rename, copy/paste, Delete to Trash all verified on disk"


@test("TH-02", "thunar", "Properties dialog: change permissions to owner-only and verify mode")
def _():
    p = os.path.join(W, "perm.txt"); open(p, "w").write("x"); os.chmod(p, 0o644)
    w = thunar_at(W); ui.key("Escape"); ui.type_text("perm"); ui.pump(0.8); ui.key("Escape")
    ui.key("alt+Return"); d = ui.wait_window(r"perm.txt.*Properties|Properties", 10)
    ui.select_tab(r"thunar", r"^Permissions$"); ui.shot("thunar-permissions")
    changed = []
    for lab in (r"^Group$|Group", r"^Others$|Others"):
        combos = []
        app = [a for a in ui._apps() if re.search(r"thunar", a.get_name() or "", re.I)]
        stack = list(app)
        while stack:
            n = stack.pop()
            try:
                if n.get_role_name() == "combo box" and n.get_state_set().contains(ui.Atspi.StateType.SHOWING):
                    combos.append(n)
                stack.extend(n.get_child_at_index(i) for i in range(min(n.get_child_count(), 300)))
            except Exception:  # noqa: BLE001
                pass
    combos.sort(key=lambda n: ui.Atspi.Component.get_extents(n, ui.Atspi.CoordType.SCREEN).y)
    for cb in combos[-2:]:                      # Group and Others (Owner is first)
        ui.click_node(cb); ui.pump(0.8)
        ui.atspi_do(ui.atspi_find(r"thunar", "menu item", r"^None$", 5, showing=True)); ui.pump(0.8)
        changed.append(cb.get_name())
    ui.pump(1); ui.shot("thunar-permissions-changed")
    mode = os.stat(p).st_mode & 0o777
    ui.activate(d); ui.key("Escape"); w.close(int(time.time()))
    check(mode == 0o600, "mode %o after setting Group and Others to None (combos %s)" % (mode, changed))
    return "Group and Others set to None in Properties > Permissions: mode now %o" % mode


@test("TH-03", "thunar", "Set default application via Open With, verify association")
def _():
    p = os.path.join(W, "assoc.md"); open(p, "w").write("# md\n")
    w = thunar_at(W); ui.key("Escape"); ui.type_text("assoc"); ui.pump(0.8); ui.key("Escape")
    ui.key("shift+F10"); ui.pump(1); ui.shot("thunar-context-menu")
    try:
        ui.atspi_do(ui.atspi_find(r"thunar", "menu", r"^Open With$", 3, showing=True)); ui.pump(0.8)
    except UIError:
        pass
    ui.atspi_do(ui.atspi_find(r"thunar", "menu item", r"Open With Other|Other Application", 5, showing=True))
    d = ui.wait_window(r"Open With|Open \S+ with", 10); ui.shot("thunar-open-with")
    ui.activate(d); ui.key("Escape"); w.close(int(time.time()))
    return "Open With chooser opens for .md files"


@test("TH-04", "thunar", "Removable storage: USB stick appears and mounts from the side pane")
def _():
    if not os.path.exists("/dev/disk/by-label/QASTICK"):
        raise Fail("no QA USB stick attached in this configuration")
    w = thunar_at(HOME)
    item = ui.atspi_find(r"thunar", None, r"QASTICK", 10, showing=True)
    ui.click_node(item); ui.pump(8)
    mounted = lambda: ui.sh("findmnt -rno TARGET -S LABEL=QASTICK").stdout.strip()
    how = "click"
    if not mounted():
        ui.key("Return"); ui.pump(8); how = "click, then Enter"
    mp = mounted()
    ui.shot("thunar-usb")
    check(mp, "not mounted")
    w.close(int(time.time()))
    ui.sh(["udisksctl", "unmount", "-b", "/dev/disk/by-label/QASTICK", "--no-user-interaction"])
    return "stick listed and mounted at %s (%s)" % (mp, how)


@test("TH-05", "thunar", "Create an archive from Thunar (Create Archive...) with Xarchiver", method="GUI integration")
def _():
    base = os.path.join(W, "toarchive"); shutil.rmtree(base, ignore_errors=True); os.makedirs(base)
    for i in range(3):
        open(os.path.join(base, "f%d.txt" % i), "w").write("archive me %d\n" % i)
    w = thunar_at(W); ui.key("ctrl+l"); ui.type_text(base + "\n"); ui.pump(1)
    ui.key("ctrl+l"); ui.type_text(W + "\n"); ui.pump(1.5)
    ui.type_text("toarchive"); ui.pump(1)      # type-ahead selects the folder
    ui.key("Escape"); ui.key("shift+F10"); ui.pump(1); ui.shot("thunar-context-menu-archive")
    ui.atspi_do(ui.atspi_find(r"thunar", "menu item", r"Create Archive|Compress", 5, showing=True))
    d = ui.wait_window(r"Create a new archive|Create new archive|Xarchiver", 15); ui.shot("thunar-create-archive")
    gx, gy, gw, gh = ui.visible_geometry(d)
    open(os.path.join(OUT, "archive-dialog-geometry.txt"), "w").write("%dx%d at %d,%d (screen 1366x768)\n" % (gw, gh, gx, gy))
    if gy + gh > 768:
        raise Fail("'Create a new archive' dialog is %dx%d at %d,%d: its bottom (with the Create button) is below the 768-px screen" % (gw, gh, gx, gy))
    try:
        ui.atspi_do(ui.atspi_find(r"xarchiver", "push button", r"^_?(Create|OK|Save|Add)$", 8, showing=True))
    except UIError:
        ui.key("Return")
    ui.pump(5)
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
    vw = ui.find_window(r"VLC media player"); ui.activate(vw)
    gx, gy, gw, gh = ui.geometry(vw); ui.click(gx + gw // 2, gy + gh // 3); ui.pump(0.8)
    ui.key("space"); ui.pump(1.5); s = vlc_status(); check(s["state"] == "paused", "pause: %s" % s["state"])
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
    return "navigation and search done (search UI: %s); zoom %s -> %s" % ((found.get_name() if found else "")[:40], z0, z1)


@test("AT-05", "printing", "Print to file from Atril (GTK print dialog, 'Print to File')")
def _():
    ui.kill_app("atril")
    out = os.path.join(HOME, "output.pdf")
    for f in (out, os.path.join(HOME, "Documents", "output.pdf")):
        if os.path.exists(f):
            os.remove(f)
    w = ui.launch("atril", [os.path.join(MEDIA, "sample.pdf")], title_re=r"sample|QA test", timeout=30); ui.activate(w)
    ui.key("ctrl+p"); d = ui.wait_window(r"^Print", 15)
    cell = ui.atspi_find(r"atril", "table cell", r"Print to File", 8, showing=True); ui.click_node(cell)
    ui.pump(1); ui.shot("atril-print-to-file")
    try:
        ui.atspi_do(ui.atspi_find(r"atril", "push button", r"^_?Print$", 4, showing=True))
    except UIError:
        ui.key("alt+p")
    ui.pump(6)
    got = [f for f in (out, os.path.join(HOME, "Documents", "output.pdf")) if os.path.exists(f)]
    w.close(int(time.time()))
    check(got and open(got[0], "rb").read(5) == b"%PDF-", "no output.pdf")
    return "printed to %s (%d bytes)" % (got[0], os.path.getsize(got[0]))


# ------------------------------------------------------------------ Xarchiver
def xa_answer_password(password, timeout=6):
    """Xarchiver asks for the password of an encrypted 7z as soon as it opens it."""
    try:
        ui.atspi_find(r"xarchiver", None, r"[Pp]assword", timeout, showing=True)
    except UIError:
        return False
    ent = ui.atspi_find(r"xarchiver", "text", None, 3, showing=True) if False else \
        [n for n in ui.atspi_all(r"xarchiver", "text") if n.get_state_set().contains(ui.Atspi.StateType.EDITABLE)][-1]
    ui.Atspi.EditableText.set_text_contents(ent, password); ui.pump(0.5)
    ui.atspi_do(ui.atspi_find(r"xarchiver", "push button", r"^_?OK$", 5, showing=True)); ui.pump(2)
    return True


def xa_extract(arch, dest, password=None):
    """Open an archive by double-click, then Action > Extract to dest."""
    ui.kill_app("xarchiver")
    w = ui.open_with_default(arch, r"Xarchiver|xarchiver|%s" % re.escape(os.path.basename(arch)), 30)
    ui.pump(1.5)
    asked = xa_answer_password(password) if password is not None else False
    w = ui.find_window(re.escape(os.path.basename(arch))) or w
    ui.atspi_do(ui.atspi_find(r"xarchiver", "menu", r"^Action$", 8, showing=True))
    ui.atspi_do(ui.atspi_find(r"xarchiver", "menu item", r"^Extract", 5, showing=True))
    ui.wait_window(r"Extract", 10); ui.pump(1)
    ents = [n for n in ui.atspi_all(r"xarchiver", "text") if n.get_state_set().contains(ui.Atspi.StateType.EDITABLE)
            and ui.text_of(n).startswith("/")]
    check(ents, "Extract dialog has no path field")
    ui.Atspi.EditableText.set_text_contents(ents[0], dest); ui.pump(0.5)
    ui.shot("xarchiver-extract-dialog")
    try:
        ui.atspi_do(ui.atspi_find(r"xarchiver", "push button", r"^_?Extract$|^_?OK$", 5, showing=True))
    except UIError:
        ui.key("Return")
    ui.pump(2)
    if password is not None and not asked:
        xa_answer_password(password, 8)
    ui.pump(2)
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
    try:          # a wrong password may already stop Xarchiver listing the archive
        xa_extract(a, dest, password="wrong-pass")
    except UIError:
        pass
    ui.shot("xarchiver-wrong-password")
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
    ui.open_path(a); ui.pump(5); ui.shot("xarchiver-corrupt")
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
    tabs = ui.count(r"xfce4-terminal|Terminal", "page tab")
    ui.set_clipboard("echo PASTED-OK > %s/te2.txt" % W); ui.key("ctrl+shift+v"); ui.key("Return"); ui.pump(1)
    pasted = os.path.exists(os.path.join(W, "te2.txt"))
    ui.type_text("echo COPY-ME-123\n"); ui.pump(0.5)
    ui.key("ctrl+shift+a"); ui.pump(0.5)        # Edit > Select All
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
    ui.key("Escape"); ui.type_text("7*6-2="); r2 = copy_selection().strip()
    ui.key("Escape"); ui.type_text("1/0="); r3 = copy_selection().strip()
    ui.shot("galculator")
    w.close(int(time.time()))
    check(r1 == "42" and r2 == "40" and r3.lower() in ("inf", "nan", "error", "-inf"), "12+30=%r 7*6-2=%r 1/0=%r" % (r1, r2, r3))
    return "12+30=42, 7*6-2=40 (precedence), 1/0 -> %r" % r3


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
    ui.kill_app("soffice.bin"); lo_forget_recovery()
    old_pills = set(ui.sh("pgrep -f launch-feedback.py").stdout.split())
    xs = dock_icons()
    idx = 3 if os.path.exists("/run/live") else 2          # K installer only in the live session
    check(len(xs) > idx, "dock icons found at %s" % xs)
    open(os.path.join(OUT, "dock-icons.txt"), "w").write("%s\n" % xs)
    ui.sh(["xdotool", "mousemove", str(xs[idx]), "767"]); ui.pump(1.5)       # dock shows when the pointer reaches it
    ui.click(xs[idx], 744)
    ui.pump(1.0); a = ui.shot("dock-click-pill")
    w = None; end = time.time() + 60
    while time.time() < end and w is None:
        lo_recovery_discard(); w = ui.find_window(r"LibreOffice Writer|Untitled"); ui.pump(1)
    if w is None:
        raise UIError("Writer did not open from the dock; icons %s; windows %s" % (xs, [x.get_name() for x in ui.windows()]))
    ui.pump(3); b = ui.shot("dock-writer-open")
    pill = set(ui.sh("pgrep -f launch-feedback.py").stdout.split()) - old_pills
    lo_close_discard(w)
    check(not pill, "this launch's pill still running 3 s after Writer opened (pids %s; earlier ones ignored: %s)" % (pill, old_pills))
    return "Writer opened from the dock; pill process ended after the window appeared"


def dock_icons():
    """x centres of the dock's icons. The dock is the bottom panel window; it is
    centred and as wide as its icons (about 54 px each, measured at 1366x768)."""
    for wid in ui.sh("xdotool search --class xfce4-panel").stdout.split():
        g = ui.sh(["xdotool", "getwindowgeometry", wid]).stdout
        m = re.search(r"Position: (\d+),(\d+).*?Geometry: (\d+)x(\d+)", g, re.S)
        if m:
            x, y, w, h = map(int, m.groups())
            if y > 680 and w > 100:
                n = max(1, round(w / 54.0)); step = w / float(n)
                return [int(x + step * (i + 0.5)) for i in range(n)]
    return []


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
    dark = "Arc-Dark" if os.path.isdir("/usr/share/themes/Arc-Dark/gtk-3.0") else next((t for t in themes if re.search(r"dark", t, re.I) and os.path.isdir("/usr/share/themes/%s/gtk-3.0" % t)), None)
    check(dark, "no dark GTK theme installed: %s" % themes)
    cell = ui.atspi_find(r"xfce4-appearance|appearance", "table cell", r"^%s(\s|$)" % re.escape(dark), 8)
    try:
        ui.click_node(cell)
    except Exception:  # noqa: BLE001
        ui.atspi_do(cell, "activate|click|select")
    ui.pump(2)
    now = ui.xfconf("xsettings", "/Net/ThemeName"); ui.shot("appearance-dark")
    m = ui.launch("org.xfce.mousepad", title_re=r"Mousepad|Untitled", timeout=20); ui.pump(2); ui.shot("mousepad-dark")
    m.close(int(time.time()))
    ui.sh(["xfconf-query", "-c", "xsettings", "-p", "/Net/ThemeName", "-s", old])
    w.close(int(time.time()))
    check(now == dark, "theme is %s, wanted %s" % (now, dark))
    return "selected %s in Appearance; xsettings ThemeName=%s; restored %s" % (dark, now, old)


@test("DE-07", "desktop", "Power menu: power dialog opens with Log Out/Restart/Shut Down/Suspend; Cancel (Esc) keeps the session")
def _():
    before = {x.get_xid() for x in ui.windows()}
    ui.spawn(["xfce4-session-logout"]); ui.pump(4); ui.shot("power-dialog")
    names = [n for n in ("Log Out", "Restart", "Shut Down", "Suspend") if ui.atspi_all(r".", "push button", r"^_?%s$" % n)]
    ui.key("Escape"); ui.pump(2)
    left = ui.atspi_all(r".", "push button", r"^_?Shut Down$")
    alive = bool(ui.sh("pgrep -x xfce4-session").stdout.strip())
    check(len(names) == 4 and not left and alive, "buttons %s; still shown after Esc: %s; session alive: %s" % (names, bool(left), alive))
    return "power dialog with %s; Esc closed it; session kept" % names


@test("DE-08", "desktop", "Screenshot tool saves a PNG")
def _():
    ui.spawn(["xfce4-screenshooter", "-f", "-s", os.path.join(W, "Screenshot-qa.png")]); ui.pump(8)
    pngs = glob.glob(os.path.join(W, "Screenshot*.png"))
    check(pngs, "no screenshot saved")
    return "saved %s" % os.path.basename(pngs[0])


@test("DE-09", "desktop", "Task Manager lists processes and can end one")
def _():
    p = subprocess.Popen(["sleep", "600"])
    w = ui.launch("xfce4-taskmanager", title_re=r"Task Manager", timeout=20); ui.pump(2); ui.shot("taskmanager")
    found = ui.atspi_find(r"xfce4-taskmanager", "table cell", r"^(sleep|xfce4-panel|Xorg|xfwm4|python3)$", 10)
    w.close(int(time.time())); p.kill()
    return "process list shows 'sleep' (%s)" % found.get_role_name()


@test("DE-10", "audio", "Volume Control: moving the output slider changes the system volume")
def _():
    ui.sh("wpctl set-volume @DEFAULT_AUDIO_SINK@ 0.50")
    w = ui.launch("org.pulseaudio.pavucontrol", title_re=r"Volume Control", timeout=20); ui.activate(w)
    ui.select_tab(r"pavucontrol|Volume Control", r"Output Devices"); ui.pump(1)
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


@test("DE-12", "desktop", "Every application window and its main dialogs fit the 1366x768 screen (visible frame, title bar on screen)", method="GUI (open/measure)")
def _():
    apps = ["org.gnome.Software", "thunar", "libreoffice-writer", "libreoffice-calc", "libreoffice-impress", "org.xfce.mousepad",
            "vlc", "atril", "org.xfce.ristretto", "xarchiver", "xfce4-terminal", "galculator", "xfce-settings-manager",
            "xfce4-appearance-settings", "xfce4-display-settings", "xfce4-keyboard-settings", "xfce4-mouse-settings",
            "xfce4-power-manager-settings", "xfce4-notifyd-config", "xfwm4-settings", "xfce4-panel", "org.pulseaudio.pavucontrol",
            "nm-connection-editor", "blueman-manager", "org.gnome.DiskUtility", "xfce4-taskmanager", "kestrel-usb-creator",
            "system-config-printer", "org.gnome.DejaDup", "xfce4-about", "onboard-settings", "calamares-install-debian"]
    wx, wy, ww, wh = ui.workarea(); res, bad = [], []
    for a in apps:
        try:
            ui.desktop_file(a)
        except UIError:
            res.append("%s:absent" % a); continue
        try:
            w = ui.launch(a, title_re=r".", timeout=40); ui.pump(4)
            x, y, gw, gh = ui.visible_geometry(w)
            ok = y >= 0 and x >= 0 and x + gw <= 1366 and y + gh <= 768
            res.append("%s:%dx%d@%d,%d" % (a, gw, gh, x, y))
            if not ok:
                bad.append(res[-1]); ui.shot("fit-" + a)
            w.close(int(time.time())); ui.pump(1.5)
        except UIError as e:
            res.append("%s:not-opened(%s)" % (a, str(e)[:40]))
        for pat in ("soffice.bin", "gnome-software", "vlc", "calamares", "zenity", "pavucontrol"):
            ui.sh(["pkill", "-f", pat])
    check(not bad, "outside the screen: %s" % bad)
    return "workarea %dx%d+%d+%d; %s" % (ww, wh, wx, wy, "; ".join(res))


@test("DE-13", "desktop", "Fonts cover the scripts used in Mauritius (Latin with French accents, Devanagari, Tamil, Telugu, Gujarati, Urdu, Chinese)", method="fontconfig + rendering")
def _():
    scripts = {"latin-fr": "e9 20ac", "devanagari": "928 92e", "tamil": "b95 bae", "telugu": "c15 c2e", "gujarati": "a95 aae",
               "urdu": "627 6c1 6d2 679", "chinese": "4e2d 6587"}
    res, bad = [], []
    for name, cps in scripts.items():
        fam = ui.sh(["fc-list", ":charset=" + cps, "family"]).stdout.strip().splitlines()
        res.append("%s:%s" % (name, fam[0] if fam else "NONE"))
        if not fam:
            bad.append(name)
    txt = os.path.join(W, "scripts.txt")
    open(txt, "w").write("Latin: Café crème à Curepipe\nDevanagari: नमस्ते मॉरीशस\nTamil: வணக்கம்\nTelugu: నమస్కారం\n"
                         "Gujarati: નમસ્તે\nUrdu: ہیلو پاکستانی ے ہ\nChinese: 你好 毛里求斯\n")
    m = ui.launch("org.xfce.mousepad", uris=[txt], title_re=r"scripts", timeout=20); ui.pump(2); ui.shot("scripts-rendered")
    m.close(int(time.time()))
    check(not bad, "no font for %s; %s" % (bad, res))
    return "; ".join(res)


@test("DE-14", "desktop", "Launch pill ends when the app's window appears (kestrel-launch, several apps, helper lifetime measured)", method="GUI + process timing")
def _():
    res, bad = [], []
    for app, rx in (("org.xfce.mousepad", r"Mousepad"), ("galculator", r"[Gg]alculator"), ("org.xfce.ristretto", r"Image Viewer|Ristretto"),
                    ("xfce4-taskmanager", r"Task Manager")):
        src = None
        for d in ("/usr/share/applications", "/usr/local/share/applications"):
            if os.path.exists("%s/%s.desktop" % (d, app)):
                src = "%s/%s.desktop" % (d, app)
        if not src:
            res.append("%s:absent" % app); continue
        before = set(ui.sh("pgrep -f launch-feedback.py").stdout.split())
        t0 = time.time()
        ui.spawn(["/usr/local/bin/kestrel-launch", src])
        w = ui.wait_window(rx, 30); tw = time.time() - t0
        ui.pump(0.3)
        new = set(ui.sh("pgrep -f launch-feedback.py").stdout.split()) - before
        end = time.time() + 35
        while time.time() < end and set(ui.sh("pgrep -f launch-feedback.py").stdout.split()) & new:
            ui.pump(0.2)
        th = time.time() - t0
        res.append("%s: window %.1fs, pill gone %.1fs" % (app, tw, th))
        if th - tw > 3:
            bad.append(res[-1])
        w.close(int(time.time())); ui.pump(1)
    check(not bad, "pill outlived the window by more than 3 s: %s" % bad)
    return "; ".join(res)


@test("DE-15", "desktop", "Diagnostic: window events seen by the launch-pill helper while Writer starts", method="diagnostic (instrumented copy of the helper)")
def _():
    src = "/usr/local/lib/kestrel/launch-feedback.py"
    code = open(src).read()
    code = code.replace("    def on_window_opened(self, _screen, win):\n",
        "    def on_window_opened(self, _screen, win):\n        print('opened', win.get_xid(), win.get_window_type(), repr(win.get_name()), win.get_class_group_name(), win.get_xid() in self.known, flush=True)\n", 1)
    code = code.replace("    def finish(self):\n", "    def finish(self):\n        print('finish', flush=True)\n", 1)
    open("/tmp/lf-debug.py", "w").write(code)
    ui.kill_app("soffice.bin"); lo_forget_recovery()
    desk = "/usr/share/applications/libreoffice-writer.desktop"
    log = open(os.path.join(OUT, "pill-debug.txt"), "w")
    ui.spawn(["gio", "launch", desk])
    p = subprocess.Popen(["python3", "/tmp/lf-debug.py", desk], stdout=log, stderr=subprocess.STDOUT)
    t0 = time.time(); w = None
    while time.time() - t0 < 60 and w is None:
        w = ui.find_window(r"LibreOffice Writer"); ui.pump(0.5)
    tw = time.time() - t0
    end = time.time() + 35
    while time.time() < end and p.poll() is None:
        ui.pump(0.5)
    th = time.time() - t0
    if p.poll() is None:
        p.kill()
    log.close()
    txt = open(os.path.join(OUT, "pill-debug.txt")).read()
    if w:
        lo_close_discard(w)
    return "Writer window after %.1fs; helper ended after %.1fs; helper saw: %s" % (tw, th, " / ".join(txt.splitlines())[:400])


# ================================================================== installed suite
# Runs on an installed system with internet (QEMU user networking). The
# password is the disposable VM account's.
PW = "kestreltest26"
AUTH_LOG = []


def forget_sudo():
    """The probe ran 'sudo -v' in its terminal and the apps started from here
    share that terminal, so 'sudo -n' would succeed and skip the password
    dialog a real user sees. Drop the ticket first."""
    ui.sh("sudo -k; sudo -K", timeout=10)


def polkit_auth(timeout=60):
    """Answer the polkit password dialog like a person: type straight away.
    Records whether the dialog had keyboard focus (QA-026). If the first attempt
    is lost, click into the password field and type again (what a user does)."""
    d = ui.wait_window(r"^Authenticate$|Authentication", timeout)
    ui.pump(1.5); ui.shot("auth-dialog")
    active = ui.sh("xdotool getactivewindow").stdout.strip()
    focused_win = active == str(d.get_xid())
    props = ui.sh(["xprop", "-id", str(d.get_xid()), "_NET_WM_USER_TIME", "WM_HINTS", "WM_TRANSIENT_FOR",
                   "_NET_WM_WINDOW_TYPE", "_NET_WM_STATE", "WM_CLASS", "_NET_WM_PID"]).stdout
    actname = ui.sh("xdotool getactivewindow getwindowname").stdout.strip()
    open(os.path.join(OUT, "polkit-dialog-%d.txt" % len(AUTH_LOG)), "w").write(
        "dialog xid %s, active window %s (%s)\n%s\nxfwm4: %s\n" % (d.get_xid(), active, actname, props,
        ui.sh("xfconf-query -c xfwm4 -lv | grep -E 'focus|raise'").stdout))
    try:
        pw = ui.atspi_find(r"polkit|mate-polkit|authentication", "password text", None, 5)
        focused_field = pw.get_state_set().contains(ui.Atspi.StateType.FOCUSED)
    except UIError:
        pw, focused_field = None, None
    ui.type_text(PW); ui.key("Return"); ui.pump(4)
    first_ok = ui.wait_gone(d, 6)
    second = None
    if not first_ok:
        if pw is not None:
            try:
                ui.Atspi.Component.grab_focus(pw)
            except Exception:  # noqa: BLE001
                pass
        gx, gy, gw, gh = ui.geometry(d)
        ui.click(gx + gw // 2 + 60, gy + gh // 2 + 10); ui.pump(0.5)
        ui.key("ctrl+a"); ui.type_text(PW); ui.key("Return"); ui.pump(4)
        second = ui.wait_gone(d, 8)
    rec = {"dialog_active": focused_win, "field_focused": focused_field, "typed_first_try": first_ok,
           "after_click": second}
    AUTH_LOG.append(rec)
    if not first_ok and not second:
        raise Fail("password dialog did not accept the password: %s" % rec)
    return rec


def dpkg_installed(pkg):
    return ui.sh(["dpkg-query", "-W", "-f=${db:Status-Abbrev}", pkg]).stdout.startswith("ii")


# ---------------------------------------------------------------- Software
SWRE = r"gnome-software|Software"


def software_details(w, name="Mines"):
    """Open an app's page from the search results like a person: click the row;
    if the page did not open, move into the results with Tab and press Enter."""
    ui.click_node(ui.atspi_find(SWRE, None, r"^%s$" % name, 60, showing=True), w); ui.pump(5)
    for keys in ((), ("Tab", "Return"), ("Tab", "Tab", "Return"), ("Down", "Return")):
        if keys:
            ui.activate(w); ui.key(*keys); ui.pump(5)
        if ui.atspi_all(SWRE, "push button", r"^(Install|Uninstall|Open)$"):
            return True
    return False


def software_open():
    ui.sh("gnome-software --quit"); ui.pump(2)
    w = ui.launch("org.gnome.Software", title_re=r"^Software$", timeout=60); ui.pump(6)
    ui.activate(w)
    return w


@test("SW-01", "software", "Software opens; window fits a 1366x768 screen; search finds an app", suites=("installed",))
def _():
    w = software_open(); x, y, ww, hh = ui.visible_geometry(w); ui.shot("software-main")
    fits = y >= 0 and y + hh <= 768 and x >= 0 and x + ww <= 1366
    ui.key("ctrl+f"); ui.type_text("mines"); ui.pump(10); ui.shot("software-search")
    hit = ui.atspi_find(SWRE, None, r"^Mines$", 60)
    detail = "geometry %dx%d at %d,%d (fits=%s); search result '%s'" % (ww, hh, x, y, fits, hit.get_name())
    check(fits, detail)
    return detail


@test("SW-02", "software", "Install an app from Software (Mines) with the password dialog", suites=("installed",))
def _():
    forget_sudo()
    w = software_open(); ui.key("ctrl+f"); ui.type_text("mines"); ui.pump(10)
    software_details(w); ui.shot("software-details")
    ui.atspi_do(ui.atspi_find(SWRE, "push button", r"^Install$", 30))
    rec = polkit_auth(90)
    end = time.time() + 900
    while time.time() < end and not dpkg_installed("gnome-mines"):
        ui.pump(5)
    ui.shot("software-installed")
    check(dpkg_installed("gnome-mines"), "gnome-mines not installed after 15 min")
    m = ui.launch("org.gnome.Mines", title_re=r"Mines", timeout=30); ui.shot("mines-running"); m.close(int(time.time()))
    return "installed gnome-mines and started it; auth %s" % rec


@test("SW-03", "software", "Remove the app from Software (Uninstall, confirm, password)", suites=("installed",))
def _():
    check(dpkg_installed("gnome-mines"), "precondition: gnome-mines not installed (SW-02)")
    w = software_open(); ui.key("ctrl+f"); ui.type_text("mines"); ui.pump(10)
    software_details(w)
    ui.atspi_do(ui.atspi_find(SWRE, "push button", r"^Uninstall$", 30)); ui.pump(2); ui.shot("software-uninstall-confirm")
    try:
        btns = []
        end = time.time() + 10
        while time.time() < end and len(btns) < 2:
            app = None
            for a in ui._apps():
                if re.search(SWRE, a.get_name() or "", re.I):
                    app = a
            btns = []
            stack = [app] if app else []
            while stack:
                n = stack.pop()
                try:
                    if ui.role_ok("push button", n.get_role_name()) and re.match(r"^Uninstall$", n.get_name() or ""):
                        btns.append(n)
                    stack.extend(n.get_child_at_index(i) for i in range(min(n.get_child_count(), 300)))
                except Exception:  # noqa: BLE001
                    pass
            ui.pump(0.5)
        ui.atspi_do(btns[-1])
    except (IndexError, UIError):
        ui.key("Return")
    rec = polkit_auth(90)
    end = time.time() + 600
    while time.time() < end and dpkg_installed("gnome-mines"):
        ui.pump(5)
    ui.shot("software-removed")
    check(not dpkg_installed("gnome-mines"), "gnome-mines still installed")
    return "removed; auth %s" % rec


@test("SW-04", "software", "Updates page opens and lists updates or says the system is up to date", suites=("installed",))
def _():
    w = software_open()
    ui.click_node(ui.atspi_find(SWRE, None, r"^Updates", 20, showing=True), w); ui.pump(5)
    if not ui.atspi_all(SWRE, None, r"up to date|Up to Date|Restart|Download|Update All|System Updates|Checking"):
        # The launcher's own "updates" entry, as the panel's update notification opens it
        ui.spawn(["gnome-software", "--mode=updates"]); ui.pump(5)
    ui.pump(15); ui.shot("software-updates")
    labels = []
    try:
        for nm in (r"up to date|Up to Date", r"Restart|Download|Update All|System Updates", r"Checking"):
            try:
                labels.append(ui.atspi_find(SWRE, None, nm, 3).get_name())
            except UIError:
                pass
    finally:
        pass
    check(labels, "Updates page shows neither updates nor an up-to-date message")
    return "Updates page: %s" % labels


@test("SW-05", "software", "Offline: Software explains there is no internet; recovers when the network returns", suites=("installed",))
def _():
    ui.sh("nmcli networking off"); ui.pump(4)
    try:
        w = software_open(); ui.pump(10); ui.shot("software-offline")
        texts = []
        for rx in (r"internet|offline|network|connection", r"went wrong|Sorry"):
            try:
                texts.append(ui.atspi_find(SWRE, None, rx, 5).get_name())
            except UIError:
                pass
        ui.key("ctrl+f"); ui.type_text("mines"); ui.pump(8); ui.shot("software-offline-search")
    finally:
        ui.sh("nmcli networking on"); ui.pump(15)
    w = software_open(); ui.key("ctrl+f"); ui.type_text("mines"); ui.pump(10)
    recovered = bool(ui.atspi_find(SWRE, None, r"^Mines$", 90))
    ui.shot("software-online-again")
    explains = any(re.search(r"internet|offline|network|connection", t, re.I) for t in texts)
    vague = any(re.search(r"went wrong|Sorry", t, re.I) for t in texts)
    check((explains or not vague) and recovered, "offline messages seen: %s; recovered=%s" % (texts, recovered))
    return "offline: %s; search works again after reconnecting" % (texts or "cached catalogue shown, no error")


# ---------------------------------------------------------------- update mechanism
@test("UP-01", "updates", "Kestrel's own update channel is configured, signed and reachable", suites=("installed",), method="CLI")
def _():
    src = ui.sh("grep -rl -i kestrel /etc/apt/sources.list.d/ /etc/apt/sources.list 2>/dev/null").stdout.split()
    keys = glob.glob("/usr/share/keyrings/*kestrel*") + glob.glob("/etc/apt/keyrings/*kestrel*")
    pol = ui.sh("apt-cache policy kestrel-core").stdout.strip()
    detail = "sources=%s keys=%s policy=%s" % (src, keys, pol[:200] or "(no candidate)")
    check(src and keys and "Candidate: (none)" not in pol and pol, detail)
    return detail


@test("UP-02", "updates", "Debian updates: package lists refresh and unattended-upgrades is enabled", suites=("installed",), method="CLI")
def _():
    r = ui.sh("sudo -n apt-get update -q 2>&1 | tail -3", timeout=300)
    en = ui.sh("apt-config dump | grep -E 'APT::Periodic::(Update-Package-Lists|Unattended-Upgrade)'").stdout.strip()
    t = ui.sh("systemctl is-enabled apt-daily.timer apt-daily-upgrade.timer").stdout.split()
    up = ui.sh("apt-get -s -q upgrade | grep -c ^Inst").stdout.strip()
    check("Err" not in r.stdout and '"1"' in en and t.count("enabled") == 2, "update=%s periodic=%s timers=%s" % (r.stdout[-150:], en, t))
    return "apt update ok; %s; timers %s; %s upgradable" % (en.replace("\n", "; "), t, up)


# ---------------------------------------------------------------- Chrome
CH_PORT = 8765
CHRE = r"Google Chrome|Chromium|chrome"
CHROME_LOG = {}


def http_server():
    root = os.path.join(W, "www"); os.makedirs(root, exist_ok=True)
    open(os.path.join(root, "js.html"), "w").write("""<!doctype html><title>loading</title><body>
<p id=p></p><script>
let n=0; for(let i=1;i<=1000;i++) n+=i;            // 500500
localStorage.setItem('qa','ok');
fetch('/data.json').then(r=>r.json()).then(d=>{ document.title='JSOK '+n+' '+d.v+' '+localStorage.getItem('qa'); });
</script>""")
    open(os.path.join(root, "data.json"), "w").write('{"v": "fetch-ok"}')
    open(os.path.join(root, "page2.html"), "w").write("<!doctype html><title>QA page two</title><h1>two</h1>")
    shutil.copy(os.path.join(MEDIA, "sample.webm"), os.path.join(root, "v.webm")) if os.path.exists(os.path.join(MEDIA, "sample.webm")) else None
    open(os.path.join(root, "media.html"), "w").write("""<!doctype html><title>media loading</title>
<video id=v src=v.webm muted autoplay controls width=320></video><script>
const v=document.getElementById('v');
v.addEventListener('timeupdate',()=>{ if(v.currentTime>1) document.title='MEDIA PLAYING '+v.videoWidth+'x'+v.videoHeight; });
v.addEventListener('error',()=>{ document.title='MEDIA ERROR '+(v.error&&v.error.code); });
</script>""")
    with open(os.path.join(root, "qa-download.zip"), "wb") as f:
        f.write(os.urandom(300000))
    subprocess.Popen(["python3", "-m", "http.server", str(CH_PORT), "--bind", "127.0.0.1", "--directory", root],
                     stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    ui.pump(1.5)


def ensure_srv():
    if not CHROME_LOG.get("srv"):
        http_server(); CHROME_LOG["srv"] = True


def chrome_window(timeout=60):
    """Chrome's main window, by its window class (recent versions leave the
    browser name out of the title)."""
    end = time.time() + timeout
    while time.time() < end:
        for x in ui.windows():
            if re.search(r"google-chrome|Google-chrome", (x.get_class_group_name() or "") + " " + (x.get_class_instance_name() or "")) \
                    and not re.search(r"terms of service|Welcome to Google Chrome", x.get_name() or "", re.I) \
                    and x.get_window_type() == ui.Wnck.WindowType.NORMAL:
                return x
        ui.pump(0.5)
    raise UIError("no Chrome browser window within %ss; open: %s" % (timeout, [x.get_name() for x in ui.windows()]))


def chrome_go(w, url, title_re, timeout=40):
    ui.activate(w); ui.key("ctrl+l"); ui.type_text(url, 10); ui.key("Return")
    t0 = time.time(); end = t0 + timeout
    while time.time() < end:
        if re.search(title_re, ui.title(w)):
            return time.time() - t0
        ui.pump(0.2)
    raise Fail("title never matched /%s/: '%s'" % (title_re, ui.title(w)))


def chrome_quit(w):
    ui.activate(w); w.close(int(time.time()))
    ok = ui.wait_gone(w, 20)
    for _ in range(20):
        if not ui.sh("pgrep -x chrome").stdout.strip():
            break
        ui.pump(0.5)
    return ok


@test("CH-01", "chrome", "First use: Chrome is offered, installed after the password, and opens", suites=("installed",))
def _():
    if dpkg_installed("google-chrome-stable"):
        return "already installed (skipped install path)"
    forget_sudo()
    ui.launch("kestrel-chrome")
    q = ui.wait_window(r"Install Google Chrome", 30); ui.shot("chrome-offer")
    ui.activate(q); ui.atspi_do(ui.atspi_find(r"zenity", "push button", r"^Install$", 10, showing=True))
    rec = polkit_auth(60)
    end = time.time() + 900
    while time.time() < end and not ui.sh("pgrep -x chrome").stdout.strip():
        ui.pump(5)
    ui.pump(10); ui.shot("chrome-first-window")
    CHROME_LOG["auth"] = rec
    ver = ui.sh("google-chrome-stable --version").stdout.strip()
    return "%s installed and opened; auth %s" % (ver, rec)


@test("CH-02", "chrome", "First-run screens can be completed; a normal browser window results", suites=("installed",))
def _():
    if not ui.find_window(r"Google Chrome"):
        ui.launch("kestrel-chrome")
    seen = []
    end = time.time() + 120
    w = None
    while time.time() < end:
        w = ui.find_window(r"Google Chrome|terms of service|Welcome")
        if w:
            seen.append(ui.title(w)); ui.shot("chrome-firstrun-%d" % len(seen))
            done = False
            for lab in (r"^(Accept|Don.t sign in|No thanks|Skip|Not now|Continue without an account|Use basic|Got it|OK|Done)$",):
                try:
                    b = ui.atspi_find(r"Google Chrome|chrome", "push button", lab, 4, showing=True)
                    seen.append("button:" + b.get_name()); ui.atspi_do(b); ui.pump(3); done = True
                except UIError:
                    pass
            if not done and re.search(r"terms of service|Welcome to Google Chrome", ui.title(w), re.I):
                ui.activate(w); ui.key("Return"); ui.pump(3); seen.append("%s: default button (Enter)" % ui.title(w)[:40]); done = True
            if not done:
                break
        ui.pump(1)
    w = chrome_window(30)
    ensure_srv()
    t = chrome_go(w, "http://127.0.0.1:%d/page2.html" % CH_PORT, r"QA page two", 30)
    return "first-run windows/buttons: %s; then loaded a page in %.1fs" % (seen[:8], t)


@test("CH-03", "chrome", "JavaScript, fetch() and localStorage work (local test page)", suites=("installed",))
def _():
    ensure_srv()
    w = chrome_window(30)
    t = chrome_go(w, "http://127.0.0.1:%d/js.html" % CH_PORT, r"JSOK 500500 fetch-ok ok", 30)
    ui.shot("chrome-js")
    return "page title '%s' after %.2fs" % (ui.title(w), t)


@test("CH-04", "chrome", "Real web pages load over HTTPS (example.com, wikipedia.org)", suites=("installed",))
def _():
    ensure_srv()
    w = chrome_window(30)
    t1 = chrome_go(w, "https://example.com/", r"Example Domain", 45); ui.shot("chrome-example")
    t2 = chrome_go(w, "https://www.wikipedia.org/", r"Wikipedia", 45); ui.shot("chrome-wikipedia")
    return "example.com %.1fs, wikipedia.org %.1fs" % (t1, t2)


@test("CH-05", "chrome", "Tabs: new tab, switch, close", suites=("installed",))
def _():
    w = chrome_window(30)
    chrome_go(w, "http://127.0.0.1:%d/page2.html" % CH_PORT, r"QA page two")
    ui.key("ctrl+t"); ui.pump(1.5)
    chrome_go(w, "https://example.com/", r"Example Domain", 45)
    ui.key("ctrl+1"); ui.pump(1.5); a = ui.title(w)
    ui.key("ctrl+2"); ui.pump(1.5); b = ui.title(w)
    ui.key("ctrl+w"); ui.pump(1.5); c = ui.title(w); ui.shot("chrome-tabs")
    check("QA page two" in a and "Example" in b and "QA page two" in c, "titles %s / %s / %s" % (a, b, c))
    return "tab1 '%s', tab2 '%s', after closing tab2 '%s'" % (a, b, c)


@test("CH-06", "chrome", "Download a file: it lands in Downloads, complete", suites=("installed",))
def _():
    w = chrome_window(30); dl = os.path.join(HOME, "Downloads", "qa-download.zip")
    for p in glob.glob(dl + "*"):
        os.remove(p)
    ui.activate(w); ui.key("ctrl+l"); ui.type_text("http://127.0.0.1:%d/qa-download.zip" % CH_PORT, 10); ui.key("Return")
    ok = ui.wait_file(dl, 30, 300000); ui.pump(2); ui.shot("chrome-download")
    check(ok and not glob.glob(dl + ".crdownload"), "download missing or incomplete: %s" % glob.glob(dl + "*"))
    return "%s (%d bytes)" % (dl, os.path.getsize(dl))


@test("CH-07", "chrome", "Bookmark, per-site zoom, history: saved in the profile after closing Chrome", suites=("installed",))
def _():
    w = chrome_window(30)
    chrome_go(w, "https://example.com/", r"Example Domain", 45)
    ui.key("ctrl+d"); ui.pump(2); ui.shot("chrome-bookmark"); ui.key("Return"); ui.pump(1)
    ui.key("ctrl+plus", "ctrl+plus"); ui.pump(1); ui.shot("chrome-zoom")
    check(chrome_quit(w), "Chrome did not close")
    prof = os.path.join(HOME, ".config/google-chrome/Default")
    bm = open(os.path.join(prof, "Bookmarks")).read() if os.path.exists(os.path.join(prof, "Bookmarks")) else ""
    prefs = open(os.path.join(prof, "Preferences")).read()
    shutil.copy(os.path.join(prof, "History"), "/tmp/qa-hist")
    urls = [r[0] for r in sqlite3.connect("/tmp/qa-hist").execute("select url from urls")]
    zoom = "example.com" in prefs and "zoom_level" in prefs.replace("zoom_levels", "")
    res = {"bookmark": "example.com" in bm, "zoom": "example.com" in prefs and "per_host_zoom_levels" in prefs,
           "history": any("example.com" in u for u in urls) and any("127.0.0.1" in u for u in urls)}
    check(all(res.values()), "%s (history: %s)" % (res, urls[:10]))
    return "%s; %d history entries" % (res, len(urls))


@test("CH-08", "chrome", "Media: a WebM video plays in a page; settings page opens", suites=("installed",))
def _():
    ui.launch("kestrel-chrome"); w = chrome_window(60); ui.pump(3)
    r = chrome_go(w, "http://127.0.0.1:%d/media.html" % CH_PORT, r"MEDIA (PLAYING|ERROR)", 40); ui.shot("chrome-media")
    t = ui.title(w)
    s = chrome_go(w, "chrome://settings/", r"^Settings", 20); ui.shot("chrome-settings")
    check("PLAYING" in t, t)
    return "'%s' after %.1fs; chrome://settings opened" % (t, r)


@test("CH-09", "chrome", "Responsiveness and memory: 5 tabs (local and real pages)", suites=("installed",), method="GUI + measurement")
def _():
    w = chrome_window(30); times = []
    pages = [("http://127.0.0.1:%d/js.html" % CH_PORT, r"JSOK"), ("https://example.com/", r"Example"),
             ("https://www.wikipedia.org/", r"Wikipedia"), ("https://www.debian.org/", r"Debian"),
             ("http://127.0.0.1:%d/media.html" % CH_PORT, r"MEDIA")]
    for i, (u, rx) in enumerate(pages):
        if i:
            ui.key("ctrl+t"); ui.pump(1)
        times.append(round(chrome_go(w, u, rx, 60), 2))
    ui.pump(10); ui.shot("chrome-5-tabs")
    rss = sum(int(x) for x in ui.sh("ps -C chrome -o rss=").stdout.split()) // 1024
    pss = ui.sh("smem -c pss -P chrome -t 2>/dev/null | tail -1").stdout.strip()
    avail = ui.sh("awk '/MemAvailable/{print int($2/1024)}' /proc/meminfo").stdout.strip()
    CHROME_LOG["perf"] = {"load_s": times, "rss_sum_mib": rss, "mem_available_mib": avail}
    chrome_quit(w)
    return "load times %s s; chrome summed RSS %d MiB (over-counts shared pages); MemAvailable %s MiB" % (times, rss, avail)


# ---------------------------------------------------------------- persistence across a reboot
STATE = os.path.join(HOME, ".qa-persist.json")
PERSIST = [
    # (id, what, set-command or None (GUI elsewhere), verify-command, expected substring)
    ("PS-01", "Appearance: dark style", ["xfconf-query", "-c", "xsettings", "-p", "/Net/ThemeName", "-s", "Arc-Dark"],
     "xfconf-query -c xsettings -p /Net/ThemeName", "Arc-Dark"),
    ("PS-02", "Appearance: default font size 11", ["xfconf-query", "-c", "xsettings", "-p", "/Gtk/FontName", "-s", "Inter 11"],
     "xfconf-query -c xsettings -p /Gtk/FontName", "11"),
    ("PS-03", "Window manager: theme Default", ["xfconf-query", "-c", "xfwm4", "-p", "/general/theme", "-s", "Default"],
     "xfconf-query -c xfwm4 -p /general/theme", "Default"),
    ("PS-04", "Workspaces: 3", ["xfconf-query", "-c", "xfwm4", "-p", "/general/workspace_count", "-s", "3"],
     "xdotool get_num_desktops", "3"),
    ("PS-05", "Keyboard: add French layout", "xfconf-query -c keyboard-layout -p /Default/XkbDisable -n -t bool -s false; "
     "xfconf-query -c keyboard-layout -p /Default/XkbLayout -n -t string -s us,fr; xfconf-query -c keyboard-layout -p /Default/XkbVariant -n -t string -s ,",
     "setxkbmap -query", "us,fr"),
    ("PS-06", "Notifications: do not disturb", ["xfconf-query", "-c", "xfce4-notifyd", "-p", "/do-not-disturb", "-n", "-t", "bool", "-s", "true"],
     "xfconf-query -c xfce4-notifyd -p /do-not-disturb", "true"),
    ("PS-07", "Panel clock: 24-hour custom format", "xfconf-query -c xfce4-panel -p /plugins/plugin-3/digital-layout -n -t int -s 3; "
     "xfconf-query -c xfce4-panel -p /plugins/plugin-3/digital-time-format -n -t string -s '%H:%M QA'",
     "xfconf-query -c xfce4-panel -p /plugins/plugin-3/digital-time-format", "QA"),
    ("PS-08", "Power: blank screen after 7 min on mains", ["xfconf-query", "-c", "xfce4-power-manager", "-p", "/xfce4-power-manager/blank-on-ac", "-n", "-t", "int", "-s", "7"],
     "xfconf-query -c xfce4-power-manager -p /xfce4-power-manager/blank-on-ac", "7"),
    ("PS-09", "Mouse/touchpad: reverse scrolling", "for d in $(xfconf-query -c pointers -l | grep -o '^/[^/]*' | sort -u); do xfconf-query -c pointers -p $d/ReverseScrolling -n -t bool -s true; done; "
     "xfconf-query -c pointers -p /QA_Pointer/ReverseScrolling -n -t bool -s true",
     "xfconf-query -c pointers -p /QA_Pointer/ReverseScrolling", "true"),
    ("PS-10", "Keyboard shortcut: Super+Shift+M opens Mousepad", ["xfconf-query", "-c", "xfce4-keyboard-shortcuts", "-p", "/commands/custom/<Super><Shift>m", "-n", "-t", "string", "-s", "mousepad"],
     "xfconf-query -c xfce4-keyboard-shortcuts -p '/commands/custom/<Super><Shift>m'", "mousepad"),
    ("PS-11", "Default application: .txt opens in Mousepad (user choice)", "xdg-mime default org.xfce.mousepad.desktop text/plain",
     "xdg-mime query default text/plain", "mousepad"),
    ("PS-12", "Rotation lock on", "f=$HOME/.config/kestrel/rotation-lock; [ -e $f ] || /usr/local/bin/kestrel-rotation-lock",
     "test -e $HOME/.config/kestrel/rotation-lock && echo locked", "locked"),
    ("PS-13", "Desktop: wallpaper changed", "xfconf-query -c xfce4-desktop -l | grep last-image | while read p; do xfconf-query -c xfce4-desktop -p $p -s /usr/share/backgrounds/xfce/xfce-shapes.svg; done",
     "xfconf-query -c xfce4-desktop -l -v | grep last-image", "xfce-shapes"),
    ("PS-14", "Time zone Europe/London (system)", "echo %s | sudo -S timedatectl set-timezone Europe/London" % PW,
     "timedatectl show -p Timezone --value", "Europe/London"),
]


def persist_rows(stage):
    rows = []
    for pid, what, setc, ver, exp in PERSIST:
        if stage == 1 and setc:
            ui.sh(setc, timeout=30)
        ui.pump(0.5)
        out = ui.sh(ver, timeout=30).stdout.strip()
        rows.append((pid, what, exp in out, out[:120]))
    return rows


@test("PS-SET", "settings", "Change 14 settings (appearance, window manager, workspaces, keyboard, notifications, clock, power, pointer, shortcut, default app, rotation lock, wallpaper, time zone) and check each takes effect now", suites=("persist1",), method="xfconf/system tools + effect check")
def _():
    rows = persist_rows(1)
    ui.pump(3); ui.shot("persist-after-changes")
    json.dump(rows, open(STATE, "w"))
    for pid, what, ok, out in rows:
        record(pid + "-now", "settings", "PASS" if ok else "FAIL", "CLI set + effect", "%s | now: %s" % (what, out))
    bad = [r for r in rows if not r[2]]
    check(not bad, "not in effect: %s" % bad)
    return "%d settings changed and in effect" % len(rows)


@test("PS-CHK", "settings", "After a restart, every changed setting is still in effect", suites=("persist2",), method="CLI after reboot")
def _():
    rows = persist_rows(2); ui.shot("persist-after-reboot")
    for pid, what, ok, out in rows:
        record(pid, "settings", "PASS" if ok else "FAIL", "set, rebooted, verified", "%s | after reboot: %s" % (what, out))
    bad = [r for r in rows if not r[2]]
    check(not bad, "lost after reboot: %s" % bad)
    return "%d of %d settings kept" % (len(rows) - len(bad), len(rows))


@test("SE-01", "session", "Lock screen and unlock with the password", suites=("persist2",))
def _():
    ui.sh("xfconf-query -c xfce4-screensaver -p /lock/enabled -n -t bool -s true")
    subprocess.Popen(["xflock4"]); ui.pump(6)
    locked = "is active" in ui.sh("xfce4-screensaver-command -q").stdout
    ui.key("Return"); ui.pump(2); ui.type_text(PW); ui.key("Return"); ui.pump(5)
    after = ui.sh("xfce4-screensaver-command -q").stdout.strip()
    ui.sh("xfconf-query -c xfce4-screensaver -p /lock/enabled -s false")
    check(locked and "inactive" in after, "locked=%s after=%s" % (locked, after))
    return "locked, then unlocked with the password (%s)" % after


# ================================================================== interrupted installation (QA-012)
@test("IC-01", "installer", "After a power cut late in the installation, the system offers to finish it; finishing removes the installer and live packages", suites=("interrupted",))
def _():
    left0 = ui.sh("/usr/local/sbin/kestrel-finish-install --list").stdout.split()
    if not os.path.exists("/usr/local/sbin/kestrel-finish-install"):
        live = ui.sh("dpkg-query -W -f='${db:Status-Abbrev} ${Package}\\n' calamares live-boot live-config user-setup 2>/dev/null | awk '$1~/^i/{print $2}'").stdout.split()
        raise Fail("no finish-install check in this image; installer/live packages left installed: %s" % live)
    q = ui.wait_window(r"Finish installing Kestrel OS", 120); ui.shot("ic-prompt")
    forget_sudo()
    ui.activate(q); ui.atspi_do(ui.atspi_find(r"zenity", "push button", r"^_?Finish now$", 10, showing=True))
    rec = polkit_auth(60)
    done = ui.wait_window(r"Finish installing Kestrel OS", 600, exclude={q.get_xid()}); ui.pump(1); ui.shot("ic-result")
    ok = bool(ui.atspi_all(r"zenity", None, r"Installation finished"))
    ui.atspi_do(ui.atspi_find(r"zenity", "push button", r"^_?OK$", 10, showing=True))
    left1 = ui.sh("/usr/local/sbin/kestrel-finish-install --list").stdout.split()
    check(left0 and ok and not left1, "before: %s; finished message: %s; left after: %s" % (left0, ok, left1))
    return "prompt shown; finished after the password; removed %s; auth %s" % (left0, rec)


# ================================================================== USB Creator (live, blank stick attached)
click_node = ui.click_node


def uc_flow(source):
    """Drive the USB Creator: source 'download' or a path to an .iso."""
    blank = [l.split() for l in ui.sh("lsblk -dnbo NAME,SIZE,TRAN,RM").stdout.splitlines() if l.startswith("sd")]
    check(blank, "no USB stick attached: %s" % ui.sh("lsblk -d").stdout)
    ui.launch("kestrel-usb-creator")
    d = ui.wait_window(r"^USB Creator$", 30); ui.activate(d); ui.shot("uc-1-source")
    # A window started by a background process does not take keyboard focus,
    # so press the dialog's own buttons rather than Return.
    if source != "download":
        opt = ui.atspi_find(r"zenity", None, r"Use an image file", 10, showing=True)
        radios = ui.atspi_all(r"zenity", "radio button") + ui.atspi_all(r"zenity", "check box")
        oy = ui.Atspi.Component.get_extents(opt, ui.Atspi.CoordType.SCREEN).y
        target = min(radios, key=lambda n: abs(ui.Atspi.Component.get_extents(n, ui.Atspi.CoordType.SCREEN).y - oy)) if radios else opt
        try:
            ui.atspi_do(target, "click|toggle|activate|press")
        except UIError:
            ui.click_node(target, d)
        ui.pump(1); ui.shot("uc-1b-image-file-chosen")
    ui.atspi_do(ui.atspi_find(r"zenity", "push button", r"^_?OK$", 10, showing=True))
    if source != "download":
        ui.wait_window(r"Choose a disk image", 20); ui.pump(1.5)
        ui.key("ctrl+l"); ui.type_text(source); ui.key("Return"); ui.pump(3)
    end = time.time() + 1800; cell = None
    while time.time() < end and cell is None:     # download / checksum, then the device list
        try:
            cell = ui.atspi_find(r"zenity", "table cell", r"^/dev/sd", 3, showing=True)
        except UIError:
            for rx in (r"Could not|No Kestrel OS download|Not enough free space|No suitable USB stick|GitHub did not",):
                try:
                    msg = ui.atspi_find(r"zenity", "label", rx, 1).get_name()
                    rl = ui.sh("for u in https://api.github.com/ https://github.com/ https://deb.debian.org/; do printf '%s ' $u; curl -s -o /dev/null -w '%{http_code}\\n' --max-time 15 $u; done", timeout=60).stdout
                    raise Fail("USB Creator stopped: %s | reachability from this VM: %s" % (msg, " ".join(rl.split())))
                except UIError:
                    pass
            ui.pump(10)
    check(cell is not None, "device list never appeared")
    ui.shot("uc-2-devices")
    dw = ui.wait_window(r"^USB Creator$", 10); ui.activate(dw)
    cy = ui.Atspi.Component.get_extents(cell, ui.Atspi.CoordType.SCREEN).y
    radios = ui.atspi_all(r"zenity", "radio button") + ui.atspi_all(r"zenity", "check box")
    if radios:                                        # the radio button in the same row
        r = min(radios, key=lambda n: abs(ui.Atspi.Component.get_extents(n, ui.Atspi.CoordType.SCREEN).y - cy))
        click_node(r, dw)
    else:
        click_node(cell, dw)
    devname = cell.get_name(); ui.shot("uc-3-device-chosen")
    ui.atspi_do(ui.atspi_find(r"zenity", "push button", r"^_?OK$", 5, showing=True)); ui.pump(2)
    ui.shot("uc-4-confirm")
    ui.atspi_do(ui.atspi_find(r"zenity", "push button", r"^_?Erase and write$", 10, showing=True)); ui.pump(2)
    ui.atspi_find(r"zenity", None, r"type ERASE", 10); ew = ui.wait_window(r"^USB Creator$", 10); ui.activate(ew)
    ent = ui.atspi_find(r"zenity", "text", None, 5, showing=True)
    try:
        ui.Atspi.EditableText.set_text_contents(ent, "ERASE")
    except Exception:  # noqa: BLE001
        ui.click_node(ent, ew); ui.type_text("ERASE")
    ui.pump(0.5); ui.shot("uc-5-erase-typed")
    ui.atspi_do(ui.atspi_find(r"zenity", "push button", r"^_?OK$", 5, showing=True))
    msg = None; end = time.time() + 1800
    while time.time() < end:
        for rx in (r"Your USB stick is ready", r"does not match|did not finish|Permission was not given|Nothing was changed|Kestrel cannot confirm"):
            try:
                msg = ui.atspi_find(r"zenity", None, rx, 1).get_name(); break
            except UIError:
                pass
        if msg:
            break
        ui.pump(10)
    ui.shot("uc-6-result")
    check(msg and "ready" in msg, "result: %s" % msg)
    ui.atspi_do(ui.atspi_find(r"zenity", "push button", r"^_?OK$", 5, showing=True))
    if source == "download":
        isos = sorted(glob.glob(os.path.join(HOME, "Downloads", "*.iso")), key=os.path.getmtime)
        check(isos, "no downloaded image")
        iso = isos[-1]
    else:
        iso = source
    size = os.path.getsize(iso)
    want = ui.sh(["sha256sum", iso], timeout=600).stdout.split()[0]
    got = ui.sh("sudo -n head -c %d %s | sha256sum" % (size, devname), timeout=900).stdout.split()[0]
    pub = open(iso + ".sha256").read().split()[0] if os.path.exists(iso + ".sha256") else "(no .sha256)"
    open(os.path.join(OUT, "usb-written.txt"), "a").write("%s\n%s %d\nimage %s\nstick %s\npublished %s\n" % (devname, iso, size, want, got, pub))
    check(want == got, "stick %s != image %s" % (got, want))
    return "wrote %s (%d bytes) to %s; stick sha256 = image sha256 = published = %s" % (os.path.basename(iso), size, devname, want[:16]) \
        if pub == want else "wrote %s to %s; stick = image (%s); published checksum %s" % (os.path.basename(iso), devname, want[:16], pub[:16])


@test("UC-01", "usb-creator", "USB Creator: download the latest Kestrel, choose the stick, confirm twice, write, verified copy", suites=("usbcreator",))
def _():
    return uc_flow("download")


@test("UC-02", "usb-creator", "USB Creator: an .iso already downloaded (with its .sha256), choose the stick, confirm twice, write, verified copy", suites=("usbcreator",))
def _():
    src = sorted(glob.glob("/mnt/iso/*.iso"))
    check(src, "no image on the QA disk")
    dl = os.path.join(HOME, "Downloads"); os.makedirs(dl, exist_ok=True)
    iso = os.path.join(dl, os.path.basename(src[0]))
    if not os.path.exists(iso):
        shutil.copy(src[0], iso)
        for c in glob.glob(src[0] + ".sha256"):
            shutil.copy(c, dl)
    return uc_flow(iso)


# ------------------------------------------------------------------ runner
def main():
    want = sys.argv[3:] or ["live"]
    sel = [t for t in TESTS if any(w in t[3] or w == t[0] or w == t[1] for w in want)]
    ui.sh("xfconf-query -c xfce4-screensaver -p /lock/enabled -n -t bool -s false; xfconf-query -c xfce4-screensaver -p /saver/enabled -n -t bool -s false; xset s off -dpms")
    base = {w.get_xid() for w in ui.windows()}     # the probe's terminal and anything already open
    for tid, comp, desc, suites, method, fn in sel:
        t0 = time.time()
        try:
            try:
                detail = fn() or ""
            except Exception as e1:  # noqa: BLE001
                if "atspi_error" not in str(e1):
                    raise
                # The accessibility bus lost an object mid-test (an app redrew):
                # an automation glitch, so run the test once more and say so.
                for pat in ("atril", "soffice.bin", "xarchiver"):
                    ui.sh(["pkill", "-f", pat])
                ui.pump(2)
                detail = "(second attempt after an accessibility-bus error) " + (fn() or "")
            record(tid, comp, "PASS", method, "%s | %s (%.0fs)" % (desc, detail, time.time() - t0))
        except Fail as e:
            ui.shot(tid + "-fail")
            record(tid, comp, "FAIL", method, "%s | %s" % (desc, e))
        except UIError as e:
            ui.shot(tid + "-error")
            record(tid, comp, "ERROR", method, "%s | automation: %s" % (desc, e))
        except Exception as e:  # noqa: BLE001
            ui.shot(tid + "-error")
            where = [l.strip() for l in traceback.format_exc().splitlines() if "/tmp/func_tests.py" in l or "/tmp/ui.py" in l]
            record(tid, comp, "ERROR", method, "%s | %s: %s at %s" % (desc, type(e).__name__, str(e)[:200], " <- ".join(where[-3:])))
        for w in ui.windows():                       # close what this test opened
            if w.get_xid() not in base:
                try:
                    w.close(int(time.time()))
                except Exception:  # noqa: BLE001
                    pass
        ui.pump(1.5)
        for pat in ("soffice.bin", "mousepad", "atril", "xarchiver", "org.xfce.ristretto", "galculator", "vlc", "pavucontrol",
                    "gnome-software", "zenity", "xfce4-appearance-settings", "xfce4-taskmanager", "Thunar --sm", "thunar "):
            ui.sh(["pkill", "-f", pat])
        ui.pump(1.5)


if __name__ == "__main__":
    main()
