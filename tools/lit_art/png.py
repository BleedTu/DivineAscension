"""Reading and writing PNG pictures with numpy only."""
import struct
import zlib

import numpy as np


def _chunk(kind, data):
    return struct.pack('>I', len(data)) + kind + data + struct.pack('>I', zlib.crc32(kind + data))


def save(path, pixels):
    """Writes height x width x 3 or 4 values: 0..1, or bytes."""
    if pixels.dtype != np.uint8:
        pixels = (np.clip(pixels, 0, 1) * 255 + .5).astype(np.uint8)
    height, width, channels = pixels.shape
    rows = b''.join(b'\0' + pixels[y].tobytes() for y in range(height))
    head = struct.pack('>IIBBBBB', width, height, 8, {3: 2, 4: 6}[channels], 0, 0, 0)
    with open(path, 'wb') as file:
        file.write(b'\x89PNG\r\n\x1a\n' + _chunk(b'IHDR', head) + _chunk(b'IDAT', zlib.compress(rows, 9)) + _chunk(b'IEND', b''))


def load(path):
    """Reads an ordinary 8-bit PNG as height x width x channels values from 0 to 1."""
    raw = open(path, 'rb').read()
    at, packed = 8, b''
    while at < len(raw):
        size, = struct.unpack('>I', raw[at:at + 4])
        kind = raw[at + 4:at + 8]
        if kind == b'IHDR':
            width, height, _depth, colour = struct.unpack('>IIBB', raw[at + 8:at + 18])
        if kind == b'IDAT':
            packed += raw[at + 8:at + 8 + size]
        at += 12 + size
    step = {0: 1, 2: 3, 6: 4}[colour]
    data, stride, at = zlib.decompress(packed), width * step, 0
    out, above = np.zeros((height, stride), np.uint8), [0] * stride
    for y in range(height):
        how, row = data[at], list(data[at + 1:at + 1 + stride])
        at += 1 + stride
        for x in range(stride):
            left = row[x - step] if x >= step else 0
            up = above[x]
            corner = above[x - step] if x >= step else 0
            if how == 1:
                add = left
            elif how == 2:
                add = up
            elif how == 3:
                add = (left + up) // 2
            elif how == 4:
                guess = left + up - corner
                near = (abs(guess - left), abs(guess - up), abs(guess - corner))
                add = left if near[0] <= near[1] and near[0] <= near[2] else up if near[1] <= near[2] else corner
            else:
                add = 0
            row[x] = (row[x] + add) & 255
        above = row
        out[y] = row
    return out.reshape(height, width, step).astype(np.float32) / 255
