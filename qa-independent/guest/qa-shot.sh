#!/bin/bash
# Exact in-guest screenshot (bound to Ctrl+Alt+Shift+F12 by qa-setup.sh).
d="/mnt/out/$(cat /mnt/config 2>/dev/null || echo unknown)/gshots"; mkdir -p "$d"
python3 -c "
import gi,sys,time; gi.require_version('Gdk','3.0'); from gi.repository import Gdk
r=Gdk.get_default_root_window(); p=Gdk.pixbuf_get_from_window(r,0,0,r.get_width(),r.get_height())
p.savev('$d/%.3f.png'%time.time(),'png',[],[])"
sync
