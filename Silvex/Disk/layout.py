#!/usr/bin/python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Write the .DS_Store that arranges the Silvex disk window: layout.py <output file>"""
import base64, plistlib, struct, sys

WINDOW = (300, 200, 660, 448)  # x, y, width, height including the title bar
ICONS = {"Applications": (490, 195), "Silvex.app": (170, 195)}
# Finder's own reference to Silvex:.background:background.tiff
BACKGROUND = base64.b64decode("""
AAAAAALoAAIAAAZTaWx2ZXgAAAAAAAAAAAAAAAAAAAAAAAAAAADnUZVWSCsABQAAACsPYmFja2dyb3VuZC50aWZmAAAAAAAAAAAA
AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAALOdRlVUAAAAAAAAAAP////8AAA0CAAAAAAAAAAAAAAAA
AAAACy5iYWNrZ3JvdW5kAAAQAAgAAOdRR/4AAAARAAgAAOdRR/0AAAABAAQAAAArAAIAI1NpbHZleDouYmFja2dyb3VuZDoAYmFj
a2dyb3VuZC50aWZmAAAOACAADwBiAGEAYwBrAGcAcgBvAHUAbgBkAC4AdABpAGYAZgAPAA4ABgBTAGkAbAB2AGUAeAASABwvLmJh
Y2tncm91bmQvYmFja2dyb3VuZC50aWZmABMADy9Wb2x1bWVzL1NpbHZleAAAFAGIAAAAAAGIAAIAAAxNYWNpbnRvc2ggSEQAAAAA
AAAAAAAAAAAAAADnE2HbQkQAAf////8GcncuZG1nAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA
AAAAAAAAAAAAAAAA/////+dRlVZkZXZyZGRza/////8AAAogY3UAAAAAAAAAAAAAAAAADnRtcC5IcEExV0EwUXR1AAIATy86cHJp
dmF0ZTp2YXI6Zm9sZGVyczp5ejo3bmZrNXMzbjFsemZ6M3NwMWw0MnFoYzAwMDAwZ246VDp0bXAuSHBBMVdBMFF0dTpydy5kbWcA
AA4ADgAGAHIAdwAuAGQAbQBnAA8AGgAMAE0AYQBjAGkAbgB0AG8AcwBoACAASABEABIATXByaXZhdGUvdmFyL2ZvbGRlcnMveXov
N25mazVzM24xbHpmejNzcDFsNDJxaGMwMDAwMGduL1QvdG1wLkhwQTFXQTBRdHUvcncuZG1nAAATAAEvAP//AAD//wAA
""")

def record(name, code, kind, data):
    return struct.pack(">I", len(name)) + name.encode("utf-16-be") + code + kind + data

def blob(name, code, data):
    return record(name, code, b"blob", struct.pack(">I", len(data)) + data)

x, y, width, height = WINDOW
window = {"WindowBounds": "{{%d, %d}, {%d, %d}}" % (x, y, width, height),
          "ShowSidebar": False, "ContainerShowSidebar": False, "ShowToolbar": False,
          "ShowStatusBar": False, "ShowTabView": False, "ShowPathbar": False}
icons = {"viewOptionsVersion": 1, "backgroundType": 2, "backgroundImageAlias": BACKGROUND,
         "backgroundColorRed": 1.0, "backgroundColorGreen": 1.0, "backgroundColorBlue": 1.0,
         "arrangeBy": "none", "iconSize": 128.0, "textSize": 14.0, "labelOnBottom": True,
         "showIconPreview": True, "showItemInfo": False, "gridSpacing": 100.0,
         "gridOffsetX": 0.0, "gridOffsetY": 0.0, "scrollPositionX": 0.0, "scrollPositionY": 0.0}
binary = lambda value: plistlib.dumps(value, fmt=plistlib.FMT_BINARY)
records = [blob(".", b"bwsp", binary(window)), blob(".", b"icvp", binary(icons)),
           record(".", b"vSrn", b"long", struct.pack(">I", 1))]
for name in sorted(ICONS):
    records.append(blob(name, b"Iloc", struct.pack(">IIII", *ICONS[name], 0xFFFFFFFF, 0xFFFF0000)))

# A buddy-allocated file with one leaf. An address is the offset with log2(size) in its low bits.
leaf = struct.pack(">II", 0, len(records)) + b"".join(records)
assert len(leaf) <= 4096
tree = struct.pack(">IIIII", 2, 0, len(records), 1, 4096)
blocks = [0x800 | 11, 0x20 | 5, 0x1000 | 12]
root = struct.pack(">II", len(blocks), 0) + struct.pack(">256I", *blocks, *[0] * (256 - len(blocks)))
root += struct.pack(">I", 1) + b"\x04DSDB" + struct.pack(">I", 1)
for power in range(32):
    free = [1 << power] if 6 <= power <= 10 or 13 <= power <= 30 else []
    root += struct.pack(">I", len(free)) + b"".join(struct.pack(">I", f) for f in free)
body = bytearray(0x2000)
body[0:32] = b"Bud1" + struct.pack(">III", 0x800, 0x800, 0x800) + struct.pack(">IIII", 0x100C, 0x87, 0x200B, 0)
body[0x20:0x20 + len(tree)] = tree
body[0x800:0x800 + len(root)] = root
body[0x1000:0x1000 + len(leaf)] = leaf
with open(sys.argv[1], "wb") as out:
    out.write(struct.pack(">I", 1) + body)
