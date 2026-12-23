"""Terminal-only preset picker. Stdout carries a single choice back to zsh."""
# SPDX-License-Identifier: GPL-3.0-or-later
import os
import select
import sys
import termios
import textwrap
import tty

INK, CARD, WHITE, SOFT, MUTED = 233, 235, 231, 253, 248
# Silver, with one ember accent.
AQUA, PEACH, PINK, VIOLET = 209, 216, 255, 252
# Public shortcuts 1–5. The app preserves old IDs internally.
PRESETS = (
    ("Native 40",   "768×432",  40, "Ultra Low", "Temporal", "OFF", 250),
    ("Smooth",      "960×544",  50, "Low",       "Temporal", "ON",  AQUA),
    ("Quality",     "1152×656", 60, "High",      "Temporal", "ON",  VIOLET),
    ("Low Memory",  "768×432",  60, "Ultra Low", "Temporal", "OFF", 180),
    ("Detail",      "1264×720", 66, "High",      "Temporal", "ON",  PINK),
)
TITLE = (
    "▄████  ██  ██     ██  ██  █████  ██  ██",
    "██▄▄   ██  ██     ██  ██  ██▄▄    ▀██▀ ",
    "  ▀██  ██  ██     ▀█▄▄█▀  ██▀▀    ▄██▄ ",
    "████▀  ██  █████    ██    █████  ██  ██",
)
# Sheet metal under a low light.
SUNSET = (
    ("        ▁▁▁▂▂▂▂▂▂", "▃▃▃▃▃▃▃▂▂▂", "▂▁▁▁ "),
    ("     ▁▁▂▂▂▃▃▃▃▃▃▃", "▃▃▃▂▂▂▂▁▁▁", "     "),
    ("  ▁▁▂▂▃▃▃▃▃▂▂▂▂▁▁", "▁▁▁▁▁▁▂▂▂▂", "▂▃▃▃▃"),
    ("▁▂▂▂▂▂▂▁▁▁▁      ", "   ▁▁▁▂▂▂▂", "▃▃▃▃▃"),
)
TIPS = (
    "No generated frames, lighter traffic",
    "60 Hz frame generation, for 16 GB Macs",
    "Full shadows, 60 Hz frame generation",
    "720p picture and fewer textures, if a Mac swaps",
    "For Max and Ultra chips with 32 GB",
)
SHORT_TIPS = (
    "No generated frames",
    "60 Hz frame generation",
    "Full shadows, FG on",
    "720p, fewer textures",
    "For Max and Ultra chips",
)
HELP = (
    ("DRIVING", "F   Enter / exit     G   Switch mode"),
    ("W / S", "Accelerate / brake or reverse"),
    ("A / D", "Steer left / right"),
    ("E / C", "Horn"),
    ("ON FOOT", "WASD move   Shift sprint   Space jump"),
    ("CAMERA", "Trackpad or I J K L"),
    ("TRIGGERS", "U = LT     O = RT"),
    ("XBOX", "Return = A    B / X / Y match"),
    ("SETTINGS", "Fn + F10    Pointer release  Fn + F8"),
    ("DRIVE", "H drive   G toggle   F11 fullscreen"),
    ("METALFX", "Keep upscaler and FG at Default."),
)


def span(text, fg=WHITE, bg=INK, bold=False):
    return (text, fg, bg, bold)


def spread(width, left, right):
    space = width - len(left[0]) - len(right[0])
    return [left, span(" " * space), right] if space >= 1 else [left]


def table_line(width, number=None, active=False):
    # Fixed columns keep labels and values aligned even on narrow windows.
    if number is None:
        name, size, scale, quality, fx, fg, accent = "PRESET", "RENDER", "SCALE", "QUALITY", "METALFX", "FG", MUTED
    else:
        name, size, scale, quality, fx, fg, accent = PRESETS[number - 1]
        scale = f"{scale}%"
    bg = accent if active else (CARD if number else INK)
    main = INK if active else (WHITE if number else MUTED)
    sub = INK if active else (SOFT if number else MUTED)
    badge = f" {number} " if number else "   "
    out = [span("›" if active else " ", main, bg, True),
           span(badge, INK, accent if number else INK, True),
           span("  " + name.ljust(11), main, bg, True)]
    fields = [(size, 9)]
    fields.append((scale, 5))
    if width >= 63:
        fields.append((quality, 9))
    if width >= 54:
        fields.append((fx, 8))
    fields.append((fg, 3))
    room = width - 18 - sum(n for _, n in fields)
    for i, (value, cells) in enumerate(fields):
        gap = room * (i + 1) // len(fields) - room * i // len(fields)
        text = value.rjust(cells) if i < 2 else value.ljust(cells)
        color = sub
        if value == "ON" and not active:
            color = AQUA
        out.append(span(" " * max(0, gap) + text, color, bg, active or value == "ON"))
    return out + [span(" ", main, bg)]


def layout(cols, rows, selected=0, help_page=False, preview=False, local=False, message=""):
    width = min(88, max(1, cols - (6 if cols >= 68 else 2)))
    narrow = width < 54
    brand = "MACBOOK AIR M5" if local else "APPLE SILICON"
    right = f"{brand}   /   16 GB   /   1080p OUT" if width >= 56 else "16 GB · 1080p"
    if local and 35 <= width < 56:
        right = "M5 · 16 GB · 1080p"
    lines = [spread(width, span("/// WINMAC  WASD", AQUA, INK, True), span(right, SOFT))]
    if help_page:
        lines += [[], [span("KEYBOARD CONTROLS", PINK, INK, True)], []]
        for name, keys in HELP:
            if width >= 50:
                lines.append([span(name.ljust(12), AQUA), span(keys, SOFT)])
            else:
                for i, text in enumerate(textwrap.wrap(" ".join(keys.split()), width=max(1, width-10))):
                    lines.append([span((name if not i else "").ljust(10), AQUA), span(text, SOFT)])
        lines += [[], [span("RETURN   Back to presets", PEACH, INK, True)]]
        return width, lines
    if rows >= 19 and width >= 39:
        if rows >= 22:
            lines.append([])
        for i, (title, sun) in enumerate(zip(TITLE, SUNSET)):
            color = (222, 210, 205, 177)[i]
            row = [span(title, color)]
            if width >= 72:
                a, b, c = sun
                row += [span(" " * (width - len(title) - 32)), span(a, (141, 183, 105, 80)[i]),
                        span(b, (222, 215, 210, 205)[i]), span(c, 80 if i == 3 else 105)]
            lines.append(row)
    else:
        lines.append([span("SILVEX", PINK, INK, True), span("  /  Presets", SOFT)])
    if rows >= 20:
        lines.append([])
    if width >= 38:
        lines.append(table_line(width))
    else:
        lines.append([span("GRAPHICS PRESETS", MUTED)])
    if rows >= 24 and (not narrow or rows >= 27):
        lines.append([])
    for i, (name, size, scale, quality, fx, fg, accent) in enumerate(PRESETS, 1):
        active = selected == i
        if width >= 38:
            lines.append(table_line(width, i, active))
        else:
            bg = accent if active else CARD
            lines.append([span(f" {i} ", INK, accent, True), span(f" {name:<11} {size:>8} ", INK if active else WHITE, bg, True)])
        if narrow and rows >= 25:
            desc = f"  {fx}  ·  {quality}" if width >= 38 else f"{scale}%  {fx}  FG {fg}"
            lines.append([span("    " + desc, SOFT)])
        if i < len(PRESETS) and rows >= (30 if narrow else 21):
            lines.append([])
    if rows >= 19:
        lines.append([])
    if message:
        lines.append([span(message, PEACH, INK, True)])
    elif selected:
        name, size, scale, quality, fx, fg, accent = PRESETS[selected - 1]
        text = f"{name.upper()}   /   {fx}   /   FG {fg}"
        if width >= 62:
            text = f"{name.upper()}   /   {TIPS[selected-1]}"
        if width < 41:
            text = SHORT_TIPS[selected-1]
        lines.append([span(text, accent, INK, True)])
    elif width >= 58:
        lines.append([span("2", AQUA, INK, True), span("  Smooth     ", SOFT), span("3", VIOLET, INK, True),
                      span("  More quality     ", SOFT), span("FG", MUTED), span("  Frame generation", MUTED)])
    else:
        lines.append([span("Choose a graphics preset", SOFT)])
    if rows >= 24:
        lines.append([])
    action = "Preview" if preview else "Launch"
    if width >= 59:
        lines.append([span("1–5 / ↑↓", AQUA, INK, True), span("  Select    "), span("RETURN", AQUA, INK, True),
                      span(f"  {action}    "), span("K", AQUA, INK, True), span("  Keys    "),
                      span("ESC", AQUA, INK, True), span("  Exit")])
    else:
        hint = f"1–5 Pick  ↵ {action}  K Keys"
        if width >= 37:
            hint += "  Esc Exit"
        lines.append([span(hint, AQUA, INK, True)])
    if rows >= 26:
        lines.append([])
    if preview:
        note = "PREVIEW ONLY  ·  No game will open" if width >= 35 else "PREVIEW  ·  No game launch"
    elif local:
        note = "Unverified game source  ·  Restricted file access  ·  Network blocked" if width >= 70 else "Unverified game  ·  Offline"
    else:
        note = "Use your own trusted game files. Wine can access your files." if width >= 60 else "Use only trusted files."
    lines.append([span(note, MUTED)])
    return width, lines


ESC = "\x1b["
COMMANDS = {b"\x1b[A": -1, b"\x1b[B": 1, b"\x1bOA": -1, b"\x1bOB": 1}


def frame(cols, rows, choice, help_page, preview, local, message=""):
    width, lines = layout(cols, rows, choice, help_page, preview, local, message)
    if cols < 29 or rows < 14:
        width = cols
        lines = [[span("Enlarge Terminal", PEACH)], [span("Esc to cancel", SOFT)]]
    # Where space is tight remove optional blank gutters before dropping content.
    for i in reversed(range(len(lines))):
        if len(lines) <= rows:
            break
        if not lines[i]:
            del lines[i]
    if len(lines) > rows:
        if help_page:
            lines = lines[:rows-1] + [lines[-1]]
        else:
            lines = lines[:rows-3] + lines[-3:]
    offset = max(0, (rows - len(lines)) // 2)
    margin = max(0, (cols - width) // 2)
    background = f"{ESC}0;48;5;{INK}m"
    parts = [ESC + "H"]
    for y in range(rows):
        row = lines[y-offset] if offset <= y < offset + len(lines) else []
        # Paint the margins too, including on light Terminal profiles that
        # reset to the user's default background when erasing a line.
        parts.append(f"{ESC}{y+1};1H{background}" + " " * margin)
        remaining = width
        for text, fg, bg, bold in row:
            if remaining < 1:
                break
            parts.append(f"{ESC}0;{1 if bold else 22};38;5;{fg};48;5;{bg}m{text[:remaining]}")
            remaining -= min(len(text), remaining)
        parts.append(background + " " * (cols - margin - width + remaining))
    parts.append(ESC + "0m")
    return "".join(parts)


def output(s):
    sys.stderr.buffer.write(s.encode("utf-8"))
    sys.stderr.buffer.flush()


def read_key():
    data = os.read(0, 1)
    if data == b"\x1b":
        while len(data) < 3 and select.select([0], [], [], 0.055)[0]:
            part = os.read(0, 1)
            if not part:
                break
            data += part
    return data


def choose(preview, local):
    attrs = termios.tcgetattr(0)
    selected, help_page, message = 0, False, ""
    previous = None
    try:
        tty.setcbreak(0)
        output(ESC + "?1049h" + ESC + "?25l")
        while True:
            cols, rows = os.get_terminal_size(0)
            state = (cols, rows, selected, help_page, preview, local, message)
            if previous != state:
                output(frame(*state))
                previous = state
            if not select.select([0], [], [], 0.2)[0]:
                continue
            key = read_key()
            if key in (b"", b"\x04", b"q", b"Q"):
                return 0
            if help_page:
                if key in (b"k", b"K", b"\r", b"\n", b"\x1b"):
                    help_page = False
                continue
            message = ""
            if key == b"\x1b":
                return 0
            if cols < 29 or rows < 14:
                continue
            if key in COMMANDS:
                step = COMMANDS[key]
                selected = (selected - 1 + step) % len(PRESETS) + 1 if selected else (1 if step > 0 else len(PRESETS))
            elif key in (b"1", b"2", b"3", b"4", b"5"):
                selected = int(key)
            elif key in (b"K", b"k"):
                help_page = True
            elif key in (b"\r", b"\n"):
                if not selected:
                    return 0
                if preview:
                    message = f"Preview   /   {PRESETS[selected-1][0]}"
                else:
                    return selected
            else:
                selected = 0
                message = "Select a number from 1 to 5"
    finally:
        termios.tcsetattr(0, termios.TCSADRAIN, attrs)
        output(ESC + "0m" + ESC + "?25h" + ESC + "?1049l")


if __name__ == "__main__":
    if not (os.isatty(0) and os.isatty(2)):
        sys.exit(0)
    try:
        pick = choose("--preview" in sys.argv, "--local" in sys.argv)
    except (KeyboardInterrupt, EOFError):
        pick = 0
    if pick and "--preview" not in sys.argv:
        print(pick)
