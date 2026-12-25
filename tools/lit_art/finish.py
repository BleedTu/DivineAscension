"""Makes the pictures the game uses from the large raw ones (render.gd): three times smaller, a little sharper, and a contact sheet of all
pictures in the out folder.   finish.py <raw folder> <out folder> <sheet.png>"""
import glob
import os
import sys

import numpy as np

import png

LARGE, SMALLER = 1056, 3
SIZE = LARGE // SMALLER
raw, out, sheet = sys.argv[1:4]
os.makedirs(out, exist_ok=True)
for path in sorted(glob.glob(raw + '/*.raw')):
    big = np.frombuffer(open(path, 'rb').read(), np.uint8).reshape(LARGE, LARGE, 4).astype(np.float32) / 255
    # Shrunk with its colours weighted by how solid they are, so nothing dark bleeds in from the empty parts.
    weighed = np.concatenate([big[..., :3] * big[..., 3:], big[..., 3:]], 2)
    small = weighed.reshape(SIZE, SMALLER, SIZE, SMALLER, 4).mean((1, 3))
    solid = small[..., 3:]
    colour = np.where(solid > 1e-3, small[..., :3] / np.maximum(solid, 1e-3), 0)
    around = [(1, 0), (-1, 0), (1, 1), (-1, 1)]
    blurred = sum(np.roll(colour, step, axis) for step, axis in around) / 4
    inside = np.logical_and.reduce([solid > .98] + [np.roll(solid, step, axis) > .98 for step, axis in around])
    colour = np.where(inside, np.clip(colour + (colour - blurred) * .55, 0, 1), colour)
    png.save(f'{out}/{os.path.basename(path)[:-4]}.png', np.concatenate([colour, solid], 2))
pictures = [png.load(path) for path in sorted(glob.glob(out + '/*.png'))]
if pictures:
    rows = -(-len(pictures) // 5)
    page = np.ones((rows * 360, 5 * 360, 3), np.float32) * np.array([.24, .36, .36], np.float32)
    for index, picture in enumerate(pictures):
        if picture.shape != (SIZE, SIZE, 4):
            continue
        y, x = index // 5 * 360 + 4, index % 5 * 360 + 4
        part = page[y:y + SIZE, x:x + SIZE]
        page[y:y + SIZE, x:x + SIZE] = part * (1 - picture[..., 3:]) + picture[..., :3] * picture[..., 3:]
    png.save(sheet, page)
print(f'{len(pictures)} pictures in {out}, contact sheet {sheet}')
