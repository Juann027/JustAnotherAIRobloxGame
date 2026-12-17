# Same processing as process_textures.py, without Blender (Python 3 + Pillow + numpy), for machines
# that have no Blender (the cloud session). Run it with -I so nothing next to the sources is imported:
#   python3 -I tools/textures/process_textures_pil.py <source dir> <output dir> <entry> [<entry> ...]
# Sources are searched recursively under <source dir> by file name.
# Entries (same as process_textures.py, plus a crop flag for decals):
#   mat:<name>:<normal strength>:<rough lo>:<rough hi>:<invert 0|1>
#       <name>.png -> <name>_color.png (1024, seams blended), _normal.png (1024), _rough.png (512)
#   decal:<name>:<max side>[:crop]   fitted, alpha kept; crop trims fully transparent borders first
#   screen:<name>:<w>x<h>            resized
# Batch 2 values: see assets/textures/batch2/README.md.
import os, sys, glob
import numpy as np
from PIL import Image


def find(src, name):
    hits = glob.glob(os.path.join(src, "**", name + ".png"), recursive=True)
    if len(hits) != 1:
        raise SystemExit(f"{name}.png: expected one file under {src}, found {len(hits)}")
    return hits[0]


def load(p, size=None):
    img = Image.open(p).convert("RGBA")
    if size and img.size != size:
        img = img.resize(size, Image.LANCZOS)
    return np.asarray(img, dtype=np.float32) / 255.0


def save(a, p):
    Image.fromarray((np.clip(a, 0, 1) * 255 + 0.5).astype(np.uint8), "RGBA").save(p, optimize=True)


def blur(x, r, axis):
    acc = np.zeros_like(x)
    for k in range(-r, r + 1):
        acc += np.roll(x, k, axis=axis)
    return acc / (2 * r + 1)


def smooth1d(v, r):
    for _ in range(3):
        v = blur(v, r, 0)
    return v


def fix_seams(a):
    # spread the mismatch between opposite edges as a ramp across the image, so it tiles
    h, w = a.shape[:2]
    rgb = a[..., :3].copy()
    d = smooth1d(rgb[:, 0] - rgb[:, -1], 12)
    rgb = rgb + d[:, None, :] * (np.arange(w, dtype=np.float32) / (w - 1) - 0.5)[None, :, None]
    d = smooth1d(rgb[0, :] - rgb[-1, :], 12)
    rgb = rgb + d[None, :, :] * (np.arange(h, dtype=np.float32) / (h - 1) - 0.5)[:, None, None]
    a = a.copy()
    a[..., :3] = rgb
    a[..., 3] = 1
    return a


def lum(a):
    return a[..., :3] @ np.array([0.2126, 0.7152, 0.0722], dtype=np.float32)


def normal_map(a, strength):
    # OpenGL convention (green = up), as Roblox expects; rows here run top-down
    hgt = lum(a)
    for _ in range(3):
        hgt = blur(blur(hgt, 1, 0), 1, 1)
    dx = (np.roll(hgt, -1, 1) - np.roll(hgt, 1, 1)) * 0.5
    dy = (np.roll(hgt, 1, 0) - np.roll(hgt, -1, 0)) * 0.5
    n = np.dstack([-dx * strength, -dy * strength, np.ones_like(hgt)])
    n /= np.linalg.norm(n, axis=2, keepdims=True)
    o = np.ones(a.shape, dtype=np.float32)
    o[..., :3] = n * 0.5 + 0.5
    return o


def rough_map(a, lo, hi, invert):
    l = lum(a)
    l = (l - l.min()) / max(l.max() - l.min(), 1e-6)
    v = lo + (hi - lo) * ((1 - l) if invert else l)
    o = np.ones(a.shape, dtype=np.float32)
    o[..., 0] = o[..., 1] = o[..., 2] = v
    return o


def fit(p, maxside, crop):
    img = Image.open(p).convert("RGBA")
    if crop:
        box = img.getchannel("A").point(lambda v: 255 if v > 8 else 0).getbbox()
        if box:
            pad = 8
            img = img.crop((max(0, box[0] - pad), max(0, box[1] - pad), min(img.width, box[2] + pad), min(img.height, box[3] + pad)))
    s = maxside / max(img.size)
    if s < 1:
        img = img.resize((max(1, round(img.width * s)), max(1, round(img.height * s))), Image.LANCZOS)
    return np.asarray(img, dtype=np.float32) / 255.0


args = sys.argv[1:]
src, out, entries = args[0], args[1], args[2:]
os.makedirs(out, exist_ok=True)
for e in entries:
    kind, name, *rest = e.split(":")
    p = find(src, name)
    if kind == "mat":
        strength, lo, hi, inv = float(rest[0]), float(rest[1]), float(rest[2]), rest[3] == "1"
        a = fix_seams(load(p, (1024, 1024)))
        save(a, os.path.join(out, name + "_color.png"))
        save(normal_map(a, strength), os.path.join(out, name + "_normal.png"))
        rr = Image.fromarray((np.clip(rough_map(a, lo, hi, inv), 0, 1) * 255 + 0.5).astype(np.uint8), "RGBA")
        rr.resize((512, 512), Image.LANCZOS).save(os.path.join(out, name + "_rough.png"), optimize=True)
    elif kind == "decal":
        a = fit(p, int(rest[0]), len(rest) > 1 and rest[1] == "crop")
        save(a, os.path.join(out, name + ".png"))
        print(f"  {name}: {a.shape[1]}x{a.shape[0]}")
    elif kind == "screen":
        w, h = (int(x) for x in rest[0].split("x"))
        save(load(p, (w, h)), os.path.join(out, name + ".png"))
    else:
        raise SystemExit("unknown entry kind: " + e)
    print("done", e)
print("PROCESSED OK")
