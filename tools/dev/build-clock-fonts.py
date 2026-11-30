#!/usr/bin/env python3
"""Builds the clock font release asset: static Regular (400) and Bold (700) instances of Adwaita Sans at opsz 14.

The Windows clock draws with GDI+, which cannot pick a weight from a variable font, so the variable font is
instanced with fontTools (varLib.instancer). Adwaita Sans is under the SIL OFL 1.1 with no Reserved Font Name,
so the modified fonts keep their name; OFL.txt and a note on the source and the change are included.
Usage: python3 tools/dev/build-clock-fonts.py <output dir>   (needs: pip install fonttools)
"""
import hashlib
import io
import sys
import urllib.request
import zipfile
from pathlib import Path

from fontTools.ttLib import TTFont
from fontTools.varLib import instancer

TAG = "51.0"
BASE = f"https://gitlab.gnome.org/GNOME/adwaita-fonts/-/raw/{TAG}/"


def fetch(path):
    with urllib.request.urlopen(BASE + path, timeout=60) as r:
        return r.read()


def main():
    out = Path(sys.argv[1] if len(sys.argv) > 1 else "dist")
    out.mkdir(parents=True, exist_ok=True)
    src = fetch("sans/AdwaitaSans-Regular.ttf")
    lic = fetch("LICENSE")
    version = TTFont(io.BytesIO(src))["name"].getDebugName(5)
    files = {}
    for name, wght in (("AdwaitaSans-Regular-static.ttf", 400), ("AdwaitaSans-Bold-static.ttf", 700)):
        font = TTFont(io.BytesIO(src))
        static = instancer.instantiateVariableFont(font, {"wght": wght, "opsz": 14}, updateFontNames=True)
        buf = io.BytesIO()
        static.save(buf)
        files[name] = buf.getvalue()
    note = f"""Adwaita Sans, static instances for the arch-like-windows clock

Source: https://gitlab.gnome.org/GNOME/adwaita-fonts (tag {TAG}), sans/AdwaitaSans-Regular.ttf ({version})
SHA-256 of the source: {hashlib.sha256(src).hexdigest()}
Modification: static instances made with fontTools varLib.instancer (wght 400 and 700, opsz 14, font names updated).
License: SIL Open Font License 1.1 (OFL.txt). The license reserves no font name.
Copyright: The Inter Project Authors; Renzhi Li (Belleve Invis); Jamie Gravendeel; Florian Muellner (see OFL.txt).
"""
    zpath = out / "adwaita-sans-static.zip"
    with zipfile.ZipFile(zpath, "w", zipfile.ZIP_DEFLATED) as z:
        for name, data in files.items():
            z.writestr(name, data)
        z.writestr("OFL.txt", lic)
        z.writestr("README.txt", note)
    print(zpath, hashlib.sha256(zpath.read_bytes()).hexdigest())
    for name, data in files.items():
        print(name, hashlib.sha256(data).hexdigest())


if __name__ == "__main__":
    main()
