"""Builds the Arcane Academy status icons (A batch 6) from icon_spec.py.

Writes, next to this file:
  svg/<Status>.svg      editable vector source of each icon (tile, rim, inset, circle, glyph)
  png/<Status>.png      each icon alone, 256 x 256, transparent background
  StatusIcons.png       the combined sheet the game uses: 5 x 5 cells of 200 px (1000 x 1000), slots in ORDER

Needs Python 3 with numpy. Blender's own Python has it:
  "C:/Program Files/Blender Foundation/Blender 5.3/blender.exe" --background --factory-startup \
      --python art/vfx/status-icons/build_icons.py
Optional argument after "--": a folder for small-size previews (the sheet at HUD sizes, for checking).
"""

import importlib.util
import math
import os
import re
import struct
import sys
import zlib

import numpy as np

sys.dont_write_bytecode = True
HERE = os.path.dirname(os.path.abspath(__file__))
_spec_loader = importlib.util.spec_from_file_location("icon_spec", os.path.join(HERE, "icon_spec.py"))
spec = importlib.util.module_from_spec(_spec_loader)
_spec_loader.loader.exec_module(spec)

CELL = 200  # units per icon cell (and px per cell on the sheet)
COLUMNS = 5
ROWS = 5
SS = 4  # supersampling per axis

# The tile, after the user's reference: a thin rim in the status color, a dark navy body, a lighter inset, a faint
# circle. Everything sits inside the cell with 12 units of clear padding.
TILE = (12.0, 12.0, 176.0, 176.0, 34.0)  # x, y, w, h, corner radius
RIM = 4.0  # rim width, inside the tile's edge
INSET = (40.0, 40.0, 120.0, 120.0, 16.0)
RING = 52.0  # faint circle radius
GLYPH_TOP, GLYPH_BOTTOM = 50.0, 150.0  # the glyph's subtle gradient runs over this


# Colors ------------------------------------------------------------------------------------------------------------

def rgb(h):
    h = h.lstrip("#")
    return np.array([int(h[i:i + 2], 16) / 255.0 for i in (0, 2, 4)], dtype=np.float32)


def mix(a, b, t):
    return a + (b - a) * t


WHITE = np.ones(3, dtype=np.float32)


def palette(main_hex):
    main = rgb(main_hex)
    return {
        "main": main,
        "light": mix(main, WHITE, 0.35),
        "deep": main * 0.7,
        "white": mix(main, WHITE, 0.8),
    }


def color_of(name, pal):
    return pal[name] if name in pal else rgb(name)


def body_colors(main):
    return mix(rgb("#182035"), main, 0.05), mix(rgb("#0F1320"), main, 0.04)


def inset_colors(main):
    return mix(rgb("#212942"), main, 0.10), mix(rgb("#1A2033"), main, 0.08)


def rim_colors(main):
    return mix(main, WHITE, 0.18), main * 0.9


def ink_colors(c):
    # outlines and fills: a hint lighter at the top
    return mix(c, WHITE, 0.16), c


# Paths -------------------------------------------------------------------------------------------------------------

TOKEN = re.compile(r"[MmLlHhVvCcQqZz]|[-+]?(?:\d+\.?\d*|\.\d+)(?:[eE][-+]?\d+)?")


def parse(d):
    """SVG path data (M L H V C Q Z, absolute or relative) to subpaths: [(points, closed)] in units."""
    tokens = TOKEN.findall(d)
    i = 0
    subpaths = []
    pts = []
    x = y = 0.0
    sx = sy = 0.0
    cmd = None

    def num():
        nonlocal i
        v = float(tokens[i])
        i += 1
        return v

    def flush(closed):
        nonlocal pts
        if len(pts) > 1:
            subpaths.append((pts, closed))
        pts = []

    while i < len(tokens):
        t = tokens[i]
        if re.match(r"[A-Za-z]", t):
            cmd = t
            i += 1
            if cmd in "Zz":
                flush(True)
                x, y = sx, sy
                continue
        rel = cmd.islower()
        c = cmd.upper()
        if c == "M":
            flush(False)
            nx, ny = num(), num()
            x, y = (x + nx, y + ny) if rel else (nx, ny)
            sx, sy = x, y
            pts = [(x, y)]
            cmd = "l" if rel else "L"
        elif c == "L":
            nx, ny = num(), num()
            x, y = (x + nx, y + ny) if rel else (nx, ny)
            pts.append((x, y))
        elif c == "H":
            nx = num()
            x = x + nx if rel else nx
            pts.append((x, y))
        elif c == "V":
            ny = num()
            y = y + ny if rel else ny
            pts.append((x, y))
        elif c == "C":
            c1 = (num(), num())
            c2 = (num(), num())
            e = (num(), num())
            if rel:
                c1 = (x + c1[0], y + c1[1])
                c2 = (x + c2[0], y + c2[1])
                e = (x + e[0], y + e[1])
            p0 = (x, y)
            n = 20
            for step in range(1, n + 1):
                s = step / n
                a, b_, c_, d_ = (1 - s) ** 3, 3 * (1 - s) ** 2 * s, 3 * (1 - s) * s * s, s ** 3
                pts.append((a * p0[0] + b_ * c1[0] + c_ * c2[0] + d_ * e[0],
                            a * p0[1] + b_ * c1[1] + c_ * c2[1] + d_ * e[1]))
            x, y = e
        elif c == "Q":
            c1 = (num(), num())
            e = (num(), num())
            if rel:
                c1 = (x + c1[0], y + c1[1])
                e = (x + e[0], y + e[1])
            p0 = (x, y)
            n = 14
            for step in range(1, n + 1):
                s = step / n
                pts.append(((1 - s) ** 2 * p0[0] + 2 * (1 - s) * s * c1[0] + s * s * e[0],
                            (1 - s) ** 2 * p0[1] + 2 * (1 - s) * s * c1[1] + s * s * e[1]))
            x, y = e
        else:
            raise ValueError(f"unsupported path command {cmd}")
    flush(False)
    return subpaths


def rrect(x, y, w, h, r):
    k = 0.5523 * r
    return (
        f"M{x + r} {y} H{x + w - r} C{x + w - r + k} {y} {x + w} {y + r - k} {x + w} {y + r} "
        f"V{y + h - r} C{x + w} {y + h - r + k} {x + w - r + k} {y + h} {x + w - r} {y + h} "
        f"H{x + r} C{x + r - k} {y + h} {x} {y + h - r + k} {x} {y + h - r} "
        f"V{y + r} C{x} {y + r - k} {x + r - k} {y} {x + r} {y} Z"
    )


def rim_path():
    x, y, w, h, r = TILE
    half = RIM / 2
    return rrect(x + half, y + half, w - RIM, h - RIM, r - half)


# Raster ------------------------------------------------------------------------------------------------------------

class Canvas:
    def __init__(self, scale):
        self.s = scale  # px per unit
        self.n = int(round(CELL * scale))
        self.rgba = np.zeros((self.n, self.n, 4), dtype=np.float32)  # premultiplied
        self.centers = np.arange(self.n, dtype=np.float32) + 0.5

    def fill(self, d):
        n, s = self.n, self.s
        delta = np.zeros((n, n + 1), dtype=np.int32)
        for pts, _ in parse(d):
            p = np.array(pts, dtype=np.float64) * s
            q = np.roll(p, -1, axis=0)
            for (x0, y0), (x1, y1) in zip(p, q):
                if y0 == y1:
                    continue
                direction = 1 if y1 > y0 else -1
                lo, hi = min(y0, y1), max(y0, y1)
                r0 = max(int(math.ceil(lo - 0.5)), 0)
                r1 = min(int(math.ceil(hi - 0.5)), n)
                if r1 <= r0:
                    continue
                rows = np.arange(r0, r1)
                yc = rows + 0.5
                xi = x0 + (yc - y0) * (x1 - x0) / (y1 - y0)
                k = np.clip(np.ceil(xi - 0.5), 0, n).astype(np.int64)
                delta[rows, 0] += direction
                np.add.at(delta, (rows, k), -direction)
        wind = np.cumsum(delta[:, :n], axis=1)
        return (wind != 0).astype(np.float32)  # nonzero rule

    def stroke(self, d, width):
        n, s = self.n, self.s
        hw = width * s / 2
        dist = np.full((n, n), np.inf, dtype=np.float32)
        for pts, closed in parse(d):
            p = np.array(pts, dtype=np.float64) * s
            if closed:
                p = np.vstack([p, p[:1]])
            for (ax, ay), (bx, by) in zip(p[:-1], p[1:]):
                x0 = max(int(min(ax, bx) - hw - 2), 0)
                x1 = min(int(max(ax, bx) + hw + 3), n)
                y0 = max(int(min(ay, by) - hw - 2), 0)
                y1 = min(int(max(ay, by) + hw + 3), n)
                if x1 <= x0 or y1 <= y0:
                    continue
                px = self.centers[x0:x1][None, :]
                py = self.centers[y0:y1][:, None]
                vx, vy = bx - ax, by - ay
                ll = vx * vx + vy * vy
                t = 0.0 if ll < 1e-9 else np.clip(((px - ax) * vx + (py - ay) * vy) / ll, 0, 1)
                dx = px - (ax + t * vx)
                dy = py - (ay + t * vy)
                np.minimum(dist[y0:y1, x0:x1], np.sqrt(dx * dx + dy * dy), out=dist[y0:y1, x0:x1])
        return np.clip(hw - dist + 0.5, 0, 1).astype(np.float32)  # round caps and joins

    def gradient(self, top, bottom, y0, y1):
        t = np.clip((self.centers / self.s - y0) / (y1 - y0), 0, 1)[:, None, None]
        return top[None, None, :] + (bottom - top)[None, None, :] * t

    def over(self, cov, color, alpha=1.0):
        a = (cov * alpha)[:, :, None]
        self.rgba[:, :, :3] = self.rgba[:, :, :3] * (1 - a) + color * a
        self.rgba[:, :, 3:] = self.rgba[:, :, 3:] * (1 - a) + a


def draw_frame(cv, pal):
    main = pal["main"]
    cv.over(cv.fill(rrect(*TILE)), cv.gradient(*body_colors(main), 12, 188))
    cv.over(cv.fill(rrect(*INSET)), cv.gradient(*inset_colors(main), 40, 160))
    cv.over(cv.stroke(spec.circle(100, 100, RING), 1.4), main[None, None, :], 0.24)
    cv.over(cv.stroke(rim_path(), RIM), cv.gradient(*rim_colors(main), 12, 188))


def draw_layer(cv, layer, pal):
    kind = layer["kind"]
    main = pal["main"]
    if kind == "shape":
        cv.over(cv.fill(layer["d"]), cv.gradient(*ink_colors(main), GLYPH_TOP, GLYPH_BOTTOM), layer["fill"])
        cv.over(cv.stroke(layer["d"], layer["w"]), cv.gradient(*ink_colors(main), GLYPH_TOP, GLYPH_BOTTOM))
    elif kind == "line":
        c = color_of(layer["color"], pal)
        cv.over(cv.stroke(layer["d"], layer["w"]), cv.gradient(*ink_colors(c), GLYPH_TOP, GLYPH_BOTTOM),
                layer["alpha"])
    elif kind == "solid":
        c = color_of(layer["color"], pal)
        cv.over(cv.fill(layer["d"]), cv.gradient(*ink_colors(c), GLYPH_TOP, GLYPH_BOTTOM), layer["alpha"])
    elif kind == "cut":
        cv.over(cv.stroke(layer["d"], layer["w"]), cv.gradient(*inset_colors(main), 40, 160))
    else:
        raise ValueError(kind)


def render(name, scale):
    cv = Canvas(scale)
    pal = palette(spec.COLORS[name])
    draw_frame(cv, pal)
    for layer in spec.GLYPHS[name]():
        draw_layer(cv, layer, pal)
    return cv.rgba


def downsample(rgba, f):
    n = rgba.shape[0] // f
    return rgba[: n * f, : n * f].reshape(n, f, n, f, 4).mean(axis=(1, 3))


# Files -------------------------------------------------------------------------------------------------------------

def write_png(path, rgba_premul):
    a = np.clip(rgba_premul[:, :, 3:4], 0, 1)
    rgb_ = np.where(a > 1e-6, rgba_premul[:, :, :3] / np.maximum(a, 1e-6), 0)
    data = np.concatenate([np.clip(rgb_, 0, 1), a], axis=2)
    img = (data * 255 + 0.5).astype(np.uint8)
    h, w = img.shape[:2]
    raw = b"".join(b"\x00" + img[y].tobytes() for y in range(h))

    def chunk(tag, body):
        return struct.pack(">I", len(body)) + tag + body + struct.pack(">I", zlib.crc32(tag + body) & 0xFFFFFFFF)

    png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 6, 0, 0, 0))
    png += chunk(b"IDAT", zlib.compress(raw, 9)) + chunk(b"IEND", b"")
    with open(path, "wb") as fh:
        fh.write(png)


def hexof(c):
    c = np.clip(c, 0, 1)
    return "#%02X%02X%02X" % tuple(int(v * 255 + 0.5) for v in c)


def write_svg(path, name):
    pal = palette(spec.COLORS[name])
    main = pal["main"]
    defs = []
    body = []
    gid = [0]

    def grad(colors, y0, y1):
        top, bottom = colors
        gid[0] += 1
        g = f"g{gid[0]}"
        defs.append(f'<linearGradient id="{g}" gradientUnits="userSpaceOnUse" x1="0" y1="{y0}" x2="0" y2="{y1}">'
                    f'<stop offset="0" stop-color="{hexof(top)}"/><stop offset="1" stop-color="{hexof(bottom)}"/>'
                    f"</linearGradient>")
        return f"url(#{g})"

    def ink(c):
        return grad(ink_colors(c), GLYPH_TOP, GLYPH_BOTTOM)

    inset_fill = grad(inset_colors(main), 40, 160)
    body.append('<g id="tile">')
    body.append(f'<path d="{rrect(*TILE)}" fill="{grad(body_colors(main), 12, 188)}"/>')
    body.append(f'<path d="{rrect(*INSET)}" fill="{inset_fill}"/>')
    body.append(f'<path d="{spec.circle(100, 100, RING)}" fill="none" stroke="{hexof(main)}" '
                f'stroke-opacity="0.24" stroke-width="1.4"/>')
    body.append(f'<path d="{rim_path()}" fill="none" stroke="{grad(rim_colors(main), 12, 188)}" stroke-width="{RIM}"/>')
    body.append("</g>")
    body.append('<g id="glyph" stroke-linecap="round" stroke-linejoin="round">')
    for layer in spec.GLYPHS[name]():
        k = layer["kind"]
        d = layer["d"]
        if k == "shape":
            paint = ink(main)
            body.append(f'<path d="{d}" fill="{paint}" fill-opacity="{layer["fill"]}" stroke="{paint}" '
                        f'stroke-width="{layer["w"]}"/>')
        elif k == "line":
            body.append(f'<path d="{d}" fill="none" stroke="{ink(color_of(layer["color"], pal))}" '
                        f'stroke-opacity="{layer["alpha"]}" stroke-width="{layer["w"]}"/>')
        elif k == "solid":
            body.append(f'<path d="{d}" fill="{ink(color_of(layer["color"], pal))}" fill-opacity="{layer["alpha"]}"/>')
        elif k == "cut":
            body.append(f'<path d="{d}" fill="none" stroke="{inset_fill}" stroke-width="{layer["w"]}"/>')
    body.append("</g>")
    svg = (f'<svg xmlns="http://www.w3.org/2000/svg" width="{CELL}" height="{CELL}" viewBox="0 0 {CELL} {CELL}">\n'
           f'<title>{name}</title>\n<defs>{"".join(defs)}</defs>\n' + "\n".join(body) + "\n</svg>\n")
    with open(path, "w", encoding="utf-8", newline="\n") as fh:
        fh.write(svg)


def flatten(rgba, panel):
    a = rgba[:, :, 3:4]
    return np.concatenate([rgba[:, :, :3] + panel * (1 - a), np.ones(rgba.shape[:2] + (1,), np.float32)], axis=2)


def preview(sheet_px, folder):
    """The sheet at HUD sizes (20, 32 and 48 px a cell), each blown up 4x on a panel color, for checking by eye."""
    panel = rgb("#1A1E2E")
    for size in (20, 32, 48):
        cells = sheet_px.shape[0] // CELL
        out = np.zeros((cells * size, cells * size, 4), np.float32)
        idx = (np.arange(size + 1) * CELL / size).astype(int)
        counts = np.outer(np.diff(idx), np.diff(idx))[:, :, None]
        for r in range(cells):
            for c in range(cells):
                cell = sheet_px[r * CELL:(r + 1) * CELL, c * CELL:(c + 1) * CELL]
                small = np.add.reduceat(np.add.reduceat(cell, idx[:-1], axis=0), idx[:-1], axis=1)
                out[r * size:(r + 1) * size, c * size:(c + 1) * size] = small / counts
        big = np.repeat(np.repeat(out, 4, axis=0), 4, axis=1)
        write_png(os.path.join(folder, f"sheet_{size}px.png"), flatten(big, panel))
    write_png(os.path.join(folder, "sheet_full.png"), flatten(sheet_px, panel))


def main(preview_dir=None):
    os.makedirs(os.path.join(HERE, "svg"), exist_ok=True)
    os.makedirs(os.path.join(HERE, "png"), exist_ok=True)
    # P16: a second sheet (spec.ORDER2) once the first was full; only the second is built with "--second".
    sheets = [(spec.ORDER2, "StatusIcons2.png")] if SECOND else [(spec.ORDER, "StatusIcons.png"), (spec.ORDER2, "StatusIcons2.png")]
    for order, file in sheets:
        sheet = np.zeros((ROWS * CELL, COLUMNS * CELL, 4), np.float32)
        for slot, name in enumerate(order):
            write_png(os.path.join(HERE, "png", f"{name}.png"), downsample(render(name, 256 * SS / CELL), SS))
            r, c = divmod(slot, COLUMNS)
            sheet[r * CELL:(r + 1) * CELL, c * CELL:(c + 1) * CELL] = downsample(render(name, SS), SS)
            write_svg(os.path.join(HERE, "svg", f"{name}.svg"), name)
            print("built", name, flush=True)
        write_png(os.path.join(HERE, file), sheet)
        print("sheet", os.path.join(HERE, file))
        if preview_dir:
            folder = os.path.join(preview_dir, file[:-4])
            os.makedirs(folder, exist_ok=True)
            preview(sheet, folder)


SECOND = False

if __name__ == "__main__":
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    SECOND = "--second" in argv
    argv = [a for a in argv if a != "--second"]
    main(argv[0] if argv else None)
