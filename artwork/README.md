# Kestrel OS artwork (CC0)

Original artwork, generated from code so it can be changed and re-rendered.

| File | Makes |
|---|---|
| `kestrel_flight.py` | The Mauritius kestrel in flight, shared by the wallpapers and the boot splash |
| `make_artwork.py` | `wallpaper-dark.svg` (dusk, default) and `wallpaper-light.svg` (morning), the sources |
| `export_wallpapers.py` | The 1366x768 JPEGs the desktop and login screen load |
| `make_splash.py` | Boot splash images in `usr/share/plymouth/themes/kestrel/` |

Re-render after a change (needs `rsvg-convert`, Pillow, numpy, the Inter font):

```
python3 artwork/make_artwork.py
cp artwork/wallpaper-*.svg config/includes.chroot/usr/share/kestrel/branding/
python3 artwork/export_wallpapers.py
python3 artwork/make_splash.py config/includes.chroot/usr/share/plymouth/themes/kestrel
```

Why it is built this way (light on a 2 GB Chromebook): docs/DECISION-LOG.md, D-28.
