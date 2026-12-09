"""Builds the Arcane Academy status icons (A batch 6) from icon_spec.py.

Writes, next to this file:
  svg/<Status>.svg      editable vector source of each icon (tile, rim, ring, glyph, gradients, glow)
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

TILE = (12.0, 12.0, 176.0, 176.0, 34.0)  # x, y, w, h, corner radius
INSET = (36.0, 36.0, 128.0, 128.0, 20.0)
INK = "#0B0E18"  # outlines that keep glyphs crisp over their glow
GLYPH_SCALE = 1.16  # glyphs are drawn this much bigger about the centre (they must read at 17 px)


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
        "light": mix(main, WHITE, 0.45),
        "deep": main * 0.6,
        "white": mix(main, WHITE, 0.85),
    }


def color_of(name, pal):
    return pal[name] if name in pal else rgb(name)


# Paths -------------------------------------------------------------------------------------------------------------

TOKEN = re.compile(r"[MmLlHhVvCcQqZz]|[-+]?(?:\d+\.?\d*|\.\d+)(?:[eE][-+]?\d+)?")


def parse(d, k=1.0):
    """SVG path data (M L H V C Q Z, absolute or relative) to subpaths: [(points, closed)] in units, scaled by k
    about the cell's centre."""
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
    if k != 1.0:
        subpaths = [([(100 + (px - 100) * k, 100 + (py - 100) * k) for px, py in pts], closed)
                    for pts, closed in subpaths]
    return subpaths


def rrect(x, y, w, h, r):
    k = 0.5523 * r
    return (
        f"M{x + r} {y} H{x + w - r} C{x + w - r + k} {y} {x + w} {y + r - k} {x + w} {y + r} "
        f"V{y + h - r} C{x + w} {y + h - r + k} {x + w - r + k} {y + h} {x + w - r} {y + h} "
        f"H{x + r} C{x + r - k} {y + h} {x} {y + h - r + k} {x} {y + h - r} "
        f"V{y + r} C{x} {y + r - k} {x + r - k} {y} {x + r} {y} Z"
    )


# Raster ------------------------------------------------------------------------------------------------------------

class Canvas:
    def __init__(self, scale):
        self.s = scale  # px per unit
        self.n = int(round(CELL * scale))
        self.rgba = np.zeros((self.n, self.n, 4), dtype=np.float32)  # premultiplied
        self.centers = np.arange(self.n, dtype=np.float32) + 0.5

    def fill(self, d, rule="nonzero", k=1.0):
        n, s = self.n, self.s
        delta = np.zeros((n, n + 1), dtype=np.int32)
        for pts, _ in parse(d, k):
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
        cov = (wind != 0) if rule == "nonzero" else (wind & 1).astype(bool)
        return cov.astype(np.float32)

    def stroke(self, d, width, k=1.0):
        n, s = self.n, self.s
        hw = width * k * s / 2
        dist = np.full((n, n), np.inf, dtype=np.float32)
        for pts, closed in parse(d, k):
            p = np.array(pts, dtype=np.float64) * s
            if closed:
                p = np.vstack([p, p[:1]])
            if len(p) == 1:
                p = np.vstack([p, p])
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
                if ll < 1e-9:
                    t = 0.0
                else:
                    t = np.clip(((px - ax) * vx + (py - ay) * vy) / ll, 0, 1)
                dx = px - (ax + t * vx)
                dy = py - (ay + t * vy)
                seg = np.sqrt(dx * dx + dy * dy)
                np.minimum(dist[y0:y1, x0:x1], seg, out=dist[y0:y1, x0:x1])
        return np.clip(hw - dist + 0.5, 0, 1).astype(np.float32)

    def paint(self, paint):
        """('solid', rgb) or ('lin', y0, y1, rgb0, rgb1): a color for every pixel (broadcastable)."""
        if paint[0] == "solid":
            return paint[1][None, None, :]
        _, y0, y1, c0, c1 = paint
        t = np.clip((self.centers / self.s - y0) / (y1 - y0), 0, 1)[:, None, None]
        return c0[None, None, :] + (c1 - c0)[None, None, :] * t

    def over(self, cov, paint, alpha=1.0):
        a = (cov * alpha)[:, :, None]
        color = self.paint(paint)
        self.rgba[:, :, :3] = self.rgba[:, :, :3] * (1 - a) + color * a
        self.rgba[:, :, 3:] = self.rgba[:, :, 3:] * (1 - a) + a

    def blur(self, cov, sigma_units):
        r = max(1, int(round(sigma_units * self.s * 0.9)))
        out = cov.astype(np.float32)
        for axis in (0, 1):
            for _ in range(3):
                pad = [(0, 0), (0, 0)]
                pad[axis] = (r + 1, r)
                c = np.cumsum(np.pad(out, pad), axis=axis)
                if axis == 0:
                    out = (c[2 * r + 1:, :] - c[:-2 * r - 1, :]) / (2 * r + 1)
                else:
                    out = (c[:, 2 * r + 1:] - c[:, :-2 * r - 1]) / (2 * r + 1)
        return out


def lin(top, bottom, y0=48.0, y1=152.0):
    return ("lin", y0, y1, top, bottom)


def solid_paint(c):
    return ("solid", c)


# The tile ----------------------------------------------------------------------------------------------------------

def draw_frame(cv, pal):
    main = pal["main"]
    tile = cv.fill(rrect(*TILE))
    # Soft drop shadow inside the cell's padding.
    shadow = cv.blur(np.roll(tile, int(3 * cv.s), axis=0), 3.0)
    cv.over(shadow, solid_paint(np.zeros(3, np.float32)), 0.55)
    # Body: deep navy, a breath of the icon's color.
    cv.over(tile, lin(mix(rgb("#1D2338"), main, 0.07), mix(rgb("#0D101B"), main, 0.05), 12, 188))
    # Rim light glowing in from the edge, then the rim itself (paler at the top).
    rim = cv.stroke(rrect(TILE[0] + 3, TILE[1] + 3, TILE[2] - 6, TILE[3] - 6, TILE[4] - 3), 5.5)
    cv.over(cv.blur(rim, 5.0) * tile, solid_paint(main), 0.35)
    cv.over(rim, lin(mix(main, WHITE, 0.4), main * 0.8, 12, 188))
    # Inset panel with a faint edge.
    inset = cv.fill(rrect(*INSET))
    cv.over(inset, lin(mix(rgb("#252C47"), main, 0.10), mix(rgb("#151A2B"), main, 0.08), 36, 164), 0.92)
    cv.over(cv.stroke(rrect(*INSET), 1.4), solid_paint(main), 0.18)
    # Rune ring with four studs.
    cv.over(cv.stroke(spec.circle(100, 100, 56), 1.6), solid_paint(main), 0.3)
    for a in range(4):
        ang = math.radians(-90 + 90 * a)
        cx, cy = 100 + 56 * math.cos(ang), 100 + 56 * math.sin(ang)
        cv.over(cv.fill(spec.poly([(cx, cy - 4.5), (cx + 3.2, cy), (cx, cy + 4.5), (cx - 3.2, cy)])),
                solid_paint(main), 0.5)
    # A gentle sheen across the top.
    sheen = tile * np.clip(1 - (cv.centers / cv.s - 12) / 70, 0, 1)[:, None]
    cv.over(sheen, solid_paint(WHITE), 0.07)
    return pal


def ink_color():
    return rgb(INK)


def inset_color(pal):
    return mix(rgb("#1E2540"), pal["main"], 0.09)


def draw_layer(cv, layer, pal):
    kind = layer["kind"]
    main = pal["main"]
    k = GLYPH_SCALE
    y0, y1 = 100 - 52 * k, 100 + 52 * k  # glyph gradients run over its box
    if kind == "shape":
        body = cv.fill(layer["d"], k=k)
        edge = cv.stroke(layer["d"], layer["w"], k=k)
        if layer["glow"] > 0:
            cv.over(cv.blur(np.maximum(body, edge), 5.0), solid_paint(main), 0.55 * layer["glow"])
        cv.over(cv.stroke(layer["d"], layer["w"] + 5, k=k), solid_paint(ink_color()), 0.55)
        cv.over(body, lin(mix(main, WHITE, 0.15), main * 0.45, y0, y1), layer["fill"])
        cv.over(edge, lin(mix(main, WHITE, 0.5), main, y0, y1))
    elif kind == "line":
        edge = cv.stroke(layer["d"], layer["w"], k=k)
        c = color_of(layer["color"], pal)
        if layer["glow"] > 0:
            cv.over(cv.blur(edge, 4.5), solid_paint(main), 0.5 * layer["glow"] * layer["alpha"])
        cv.over(cv.stroke(layer["d"], layer["w"] + 5, k=k), solid_paint(ink_color()), 0.5 * layer["alpha"])
        cv.over(edge, lin(mix(c, WHITE, 0.3), c, y0, y1), layer["alpha"])
    elif kind == "solid":
        body = cv.fill(layer["d"], k=k)
        c = color_of(layer["color"], pal)
        if layer["glow"] > 0:
            cv.over(cv.blur(body, 4.0), solid_paint(main), 0.6 * layer["glow"] * layer["alpha"])
        cv.over(body, lin(mix(c, WHITE, 0.25), c, y0, y1), layer["alpha"])
    elif kind == "cut":
        cv.over(cv.stroke(layer["d"], layer["w"], k=k), solid_paint(inset_color(pal)))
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

    def grad(top, bottom, y0=48, y1=152):
        gid[0] += 1
        g = f"g{gid[0]}"
        defs.append(f'<linearGradient id="{g}" gradientUnits="userSpaceOnUse" x1="0" y1="{y0}" x2="0" y2="{y1}">'
                    f'<stop offset="0" stop-color="{hexof(top)}"/><stop offset="1" stop-color="{hexof(bottom)}"/>'
                    f"</linearGradient>")
        return f"url(#{g})"

    defs.append('<filter id="glow" x="-30%" y="-30%" width="160%" height="160%">'
                '<feGaussianBlur stdDeviation="5"/></filter>')
    defs.append('<filter id="shadow" x="-20%" y="-20%" width="140%" height="140%">'
                '<feGaussianBlur stdDeviation="3"/></filter>')
    tile = rrect(*TILE)
    body.append(f'<g id="tile"><path d="{tile}" transform="translate(0 3)" fill="#000" opacity="0.55" filter="url(#shadow)"/>')
    body.append(f'<path d="{tile}" fill="{grad(mix(rgb("#1D2338"), main, 0.07), mix(rgb("#0D101B"), main, 0.05), 12, 188)}"/>')
    rim = rrect(TILE[0] + 3, TILE[1] + 3, TILE[2] - 6, TILE[3] - 6, TILE[4] - 3)
    body.append(f'<path d="{rim}" fill="none" stroke="{grad(mix(main, WHITE, 0.4), main * 0.8, 12, 188)}" stroke-width="5.5"/>')
    body.append(f'<path d="{rrect(*INSET)}" fill="{grad(mix(rgb("#252C47"), main, 0.1), mix(rgb("#151A2B"), main, 0.08), 36, 164)}" '
                f'fill-opacity="0.92" stroke="{hexof(main)}" stroke-opacity="0.18" stroke-width="1.4"/>')
    body.append(f'<path d="{spec.circle(100, 100, 56)}" fill="none" stroke="{hexof(main)}" stroke-opacity="0.3" stroke-width="1.6"/>')
    body.append("</g>")
    body.append(f'<g id="glyph" stroke-linecap="round" stroke-linejoin="round" '
                f'transform="translate(100 100) scale({GLYPH_SCALE}) translate(-100 -100)">')
    ink = INK
    for layer in spec.GLYPHS[name]():
        k = layer["kind"]
        d = layer["d"]
        if k == "shape":
            w = layer["w"]
            if layer["glow"] > 0:
                body.append(f'<path d="{d}" fill="{hexof(main)}" stroke="{hexof(main)}" stroke-width="{w}" '
                            f'opacity="{0.55 * layer["glow"]:.2f}" filter="url(#glow)"/>')
            body.append(f'<path d="{d}" fill="none" stroke="{ink}" stroke-opacity="0.55" stroke-width="{w + 5}"/>')
            body.append(f'<path d="{d}" fill="{grad(mix(main, WHITE, 0.15), main * 0.45)}" fill-opacity="{layer["fill"]}" '
                        f'stroke="{grad(mix(main, WHITE, 0.5), main)}" stroke-width="{w}"/>')
        elif k == "line":
            c = color_of(layer["color"], pal)
            w = layer["w"]
            if layer["glow"] > 0:
                body.append(f'<path d="{d}" fill="none" stroke="{hexof(main)}" stroke-width="{w}" '
                            f'opacity="{0.5 * layer["glow"] * layer["alpha"]:.2f}" filter="url(#glow)"/>')
            body.append(f'<path d="{d}" fill="none" stroke="{ink}" stroke-opacity="{0.5 * layer["alpha"]:.2f}" stroke-width="{w + 5}"/>')
            body.append(f'<path d="{d}" fill="none" stroke="{grad(mix(c, WHITE, 0.3), c)}" stroke-opacity="{layer["alpha"]}" stroke-width="{w}"/>')
        elif k == "solid":
            c = color_of(layer["color"], pal)
            if layer["glow"] > 0:
                body.append(f'<path d="{d}" fill="{hexof(main)}" opacity="{0.6 * layer["glow"] * layer["alpha"]:.2f}" filter="url(#glow)"/>')
            body.append(f'<path d="{d}" fill="{grad(mix(c, WHITE, 0.25), c)}" fill-opacity="{layer["alpha"]}"/>')
        elif k == "cut":
            body.append(f'<path d="{d}" fill="none" stroke="{hexof(inset_color(pal))}" stroke-width="{layer["w"]}"/>')
    body.append("</g>")
    svg = (f'<svg xmlns="http://www.w3.org/2000/svg" width="{CELL}" height="{CELL}" viewBox="0 0 {CELL} {CELL}">\n'
           f'<title>{name}</title>\n<defs>{"".join(defs)}</defs>\n' + "\n".join(body) + "\n</svg>\n")
    with open(path, "w", encoding="utf-8") as fh:
        fh.write(svg)


def preview(sheet_px, folder):
    """The sheet at HUD sizes (20, 32 and 48 px a cell), each blown up 4x on a panel color, for checking by eye."""
    panel = rgb("#1A1E2E")
    for size in (20, 32, 48):
        # area-average the 200 px cells down to `size`
        n = sheet_px.shape[0]
        cells = n // CELL
        out = np.zeros((cells * size, cells * size, 4), np.float32)
        for r in range(cells):
            for c in range(cells):
                cell = sheet_px[r * CELL:(r + 1) * CELL, c * CELL:(c + 1) * CELL]
                idx = (np.arange(size + 1) * CELL / size).astype(int)
                small = np.add.reduceat(np.add.reduceat(cell, idx[:-1], axis=0), idx[:-1], axis=1)
                counts = np.outer(np.diff(idx), np.diff(idx))[:, :, None]
                out[r * size:(r + 1) * size, c * size:(c + 1) * size] = small / counts
        a = out[:, :, 3:4]
        flat = out[:, :, :3] + panel * (1 - a)
        big = np.repeat(np.repeat(flat, 4, axis=0), 4, axis=1)
        full = np.concatenate([big, np.ones(big.shape[:2] + (1,), np.float32)], axis=2)
        write_png(os.path.join(folder, f"sheet_{size}px.png"), full)


def main(names=None, preview_dir=None):
    os.makedirs(os.path.join(HERE, "svg"), exist_ok=True)
    os.makedirs(os.path.join(HERE, "png"), exist_ok=True)
    names = names or spec.ORDER
    sheet = np.zeros((ROWS * CELL, COLUMNS * CELL, 4), np.float32)
    sheet_path = os.path.join(HERE, "StatusIcons.png")
    for name in names:
        big = downsample(render(name, 256 * SS / CELL), SS)
        write_png(os.path.join(HERE, "png", f"{name}.png"), big)
        cell = downsample(render(name, SS), SS)
        slot = spec.ORDER.index(name)
        r, c = divmod(slot, COLUMNS)
        sheet[r * CELL:(r + 1) * CELL, c * CELL:(c + 1) * CELL] = cell
        write_svg(os.path.join(HERE, "svg", f"{name}.svg"), name)
        print("built", name, flush=True)
    if names == spec.ORDER:
        write_png(sheet_path, sheet)
        print("sheet", sheet_path)
        if preview_dir:
            os.makedirs(preview_dir, exist_ok=True)
            preview(sheet, preview_dir)
            write_png(os.path.join(preview_dir, "sheet_full.png"),
                      np.concatenate([sheet[:, :, :3] + rgb("#1A1E2E") * (1 - sheet[:, :, 3:4]),
                                      np.ones(sheet.shape[:2] + (1,), np.float32)], axis=2))


if __name__ == "__main__":
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    main(preview_dir=argv[0] if argv else None)
