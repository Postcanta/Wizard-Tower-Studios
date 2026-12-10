"""Builds the card icon sheet (P8g) from the user's icon art, card-icons-source.png.

The source shows 10 framed icons in two rows of five (with labels under them). Each frame is found by its bright rim,
cut out along the rim (the glow and background outside it become transparent), scaled to 176 px and centered in a
200 px cell like the status sheet (StatusIcons.png). The bottom row's frames are about 10% wider than tall in the
source and are stretched to square.

Writes CardIcons.png: 5 x 2 cells of 200 px (1000 x 400), slots in ORDER (StatusIcons.CardSlots).

Needs numpy; Blender's own Python has it:
  "C:/Program Files/Blender Foundation/Blender 5.3/blender.exe" --background --factory-startup \
      --python art/vfx/status-icons/build_card_icons.py -- [output.png]
"""

import os
import sys

import bpy
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
ORDER = ["Dispel", "Revive", "Cleanse", "Energy", "TargetSelf",
         "TargetEnemy", "TargetAllEnemies", "TargetAlly", "TargetAllAllies", "TargetAny"]
CELL, TILE, COLUMNS = 200, 176, 5
RIM = 0.55  # brightness that marks a rim (the background is about 0.1)
ROWS = [(40, 370), (450, 735)]  # source bands holding each row of frames, above its labels


def load(path):
    img = bpy.data.images.load(path)
    w, h = img.size
    return np.array(img.pixels[:], dtype=np.float64).reshape(h, w, 4)[::-1].copy()


def frames(src):
    lum = src[..., :3].max(axis=2)
    out = []
    for y0, y1 in ROWS:
        cols = np.where((lum[y0:y1] > RIM).sum(axis=0) > 3)[0]
        for run in np.split(cols, np.where(np.diff(cols) > 15)[0] + 1):
            x0, x1 = run[0], run[-1]
            rows = np.where((lum[y0:y1, x0:x1 + 1] > RIM).sum(axis=1) > 3)[0]
            out.append((x0, y0 + rows[0], x1, y0 + rows[-1]))
    assert len(out) == len(ORDER), f"found {len(out)} frames"
    return out


def cut(src, box):
    x0, y0, x1, y1 = box
    tile = src[y0:y1 + 1, x0:x1 + 1].copy()
    lum = tile[..., :3].max(axis=2)
    alpha = np.zeros(lum.shape)
    for r in range(lum.shape[0]):  # inside = between the rim's outer edges on each row
        hit = np.where(lum[r] > RIM)[0]
        if len(hit):
            alpha[r, hit[0]:hit[-1] + 1] = 1
    tile[..., 3] = alpha
    return tile


def box_weights(n_out, n_in):
    wts = np.zeros((n_out, n_in))
    scale = n_in / n_out
    for i in range(n_out):
        a, b = i * scale, (i + 1) * scale
        for j in range(int(a), min(int(np.ceil(b)), n_in)):
            wts[i, j] = min(b, j + 1) - max(a, j)
        wts[i] /= wts[i].sum()
    return wts


def resize(tile, size):
    wy, wx = box_weights(size, tile.shape[0]), box_weights(size, tile.shape[1])
    pre = tile.copy()
    pre[..., :3] *= pre[..., 3:4]
    out = np.stack([wy @ pre[..., c] @ wx.T for c in range(4)], axis=2)
    a = out[..., 3:4]
    out[..., :3] = np.where(a > 1e-6, out[..., :3] / np.maximum(a, 1e-6), 0)
    return out


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    target = argv[0] if argv else os.path.join(HERE, "CardIcons.png")
    src = load(os.path.join(HERE, "card-icons-source.png"))
    rows = (len(ORDER) + COLUMNS - 1) // COLUMNS
    sheet = np.zeros((rows * CELL, COLUMNS * CELL, 4))
    pad = (CELL - TILE) // 2
    for slot, box in enumerate(frames(src)):
        x, y = (slot % COLUMNS) * CELL + pad, (slot // COLUMNS) * CELL + pad
        sheet[y:y + TILE, x:x + TILE] = resize(cut(src, box), TILE)
        print("slot", slot, ORDER[slot], "from", box)
    img = bpy.data.images.new("CardIcons", COLUMNS * CELL, rows * CELL, alpha=True)
    img.pixels[:] = np.clip(sheet[::-1], 0, 1).ravel().tolist()
    img.filepath_raw = target
    img.file_format = "PNG"
    img.save()
    print("wrote", target)


main()
