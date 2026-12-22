#!/usr/bin/env bash
# Capture the LiberEther X11 window into build/play.png.
# Uses build/play.pid when that file exists, so a second game window is left alone.
set -eu
here="$(cd "$(dirname "$0")" && pwd)"
repo="$(cd "$here/../../../.." && pwd)"
mkdir -p "$repo/build"
pid=""
if [ -f "$repo/build/play.pid" ]; then
  pid="$(tr -d '[:space:]' < "$repo/build/play.pid")"
fi
GDK_BACKEND=x11 python3 - "$repo/build/play.png" "$pid" <<'PY'
import re
import subprocess
import sys

import gi

gi.require_version("Gdk", "3.0")
from gi.repository import Gdk

out, pid = sys.argv[1], sys.argv[2]
tree = subprocess.check_output(["xwininfo", "-root", "-tree"], text=True, errors="replace")
pat = re.compile(
    r'(0x[0-9a-fA-F]+)\s+"([^"]*)":\s+\("([^"]*)"\s+"([^"]*)"\)\s+(\d+)x(\d+)'
)
found = []
for line in tree.splitlines():
    match = pat.search(line)
    if match is None:
        continue
    title, klass, inst = match.group(2), match.group(3), match.group(4)
    names = ("LiberEther MMO", "Dungeons and Wars")
    if not any(name in title or name in inst for name in names):
        continue
    if klass == "mutter-x11-frames":
        continue
    width, height = int(match.group(5)), int(match.group(6))
    if width < 200 or height < 200:
        continue
    xid = match.group(1)
    owner = 0
    try:
        prop = subprocess.check_output(
            ["xprop", "-id", xid, "_NET_WM_PID"], text=True, errors="replace"
        )
        pid_match = re.search(r"=\s*(\d+)", prop)
        if pid_match:
            owner = int(pid_match.group(1))
    except subprocess.CalledProcessError:
        owner = 0
    found.append((xid, width, height, title, owner))

if pid:
    wanted = int(pid)
    found = [row for row in found if row[4] == wanted]
if not found:
    sys.exit("shot: no LiberEther window")
if len(found) > 1:
    found.sort(key=lambda row: abs(row[1] - 1600) + abs(row[2] - 900))

xid, width, height, title, owner = found[0]
GdkX11 = gi.repository.GdkX11
display = Gdk.Display.get_default()
foreign = GdkX11.X11Window.foreign_new_for_display(display, int(xid, 16))
pixbuf = Gdk.pixbuf_get_from_window(foreign, 0, 0, width, height)
if pixbuf is None:
    sys.exit("shot: empty frame")
pixbuf.savev(out, "png", [], [])
print("shot: %s %dx%d %s pid=%s" % (out, width, height, title, owner))
PY
