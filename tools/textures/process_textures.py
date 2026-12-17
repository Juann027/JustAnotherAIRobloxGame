# Prepares the owner's generated textures for import (0.7.4b). Runs inside Blender (numpy included):
#   "C:/Program Files/Blender Foundation/Blender 5.2/blender.exe" --background --factory-startup \
#     --python tools/textures/process_textures.py -- <source dir> <output dir> <entry> [<entry> ...]
# Give both directories as absolute paths (Blender resolves relative ones elsewhere).
# Entries:
#   mat:<name>:<normal strength>:<rough lo>:<rough hi>:<invert 0|1>
#       <name>.png -> <name>_color.png (1024, seams blended), _normal.png (1024), _rough.png (512)
#   decal:<name>:<max side>      fitted, alpha kept
#   screen:<name>:<w>x<h>        resized
# Pilot values (assets/textures/pilot): mat:mat_wallpaper_old:6:0.80:0.95:0
#   mat:mat_wood_floor_worn:10:0.55:0.85:0  mat:mat_wood_painted:8:0.55:0.80:1
#   decal:decal_notice_emergency:1024 decal:decal_tape_x:1024 decal:decal_water_stain:1024
#   screen:screen_broadcast:1024x768
# Blender pixel rows run bottom-up; the maths below already accounts for it.
import bpy, numpy as np, os, sys

args = sys.argv[sys.argv.index("--") + 1:]
src, out, entries = args[0], args[1], args[2:]
os.makedirs(out, exist_ok=True)


def load(p, size=None):
    img = bpy.data.images.load(p)
    if size:
        img.scale(*size)
    w, h = img.size
    a = np.array(img.pixels[:], dtype=np.float32).reshape(h, w, 4)
    bpy.data.images.remove(img)
    return a


def save(a, p):
    h, w = a.shape[:2]
    img = bpy.data.images.new("o", w, h, alpha=True)
    img.pixels[:] = np.clip(a, 0, 1).ravel()
    img.filepath_raw = p
    img.file_format = "PNG"
    img.save()
    bpy.data.images.remove(img)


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
    hgt = lum(a)
    for _ in range(3):
        hgt = blur(blur(hgt, 1, 0), 1, 1)
    dx = (np.roll(hgt, -1, 1) - np.roll(hgt, 1, 1)) * 0.5
    dy = (np.roll(hgt, -1, 0) - np.roll(hgt, 1, 0)) * 0.5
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


def fit(p, maxside):
    img = bpy.data.images.load(p)
    w, h = img.size
    s = maxside / max(w, h)
    img.scale(max(1, round(w * s)), max(1, round(h * s)))
    w, h = img.size
    a = np.array(img.pixels[:], dtype=np.float32).reshape(h, w, 4)
    bpy.data.images.remove(img)
    return a


for e in entries:
    kind, name, *rest = e.split(":")
    p = os.path.join(src, name + ".png")
    if kind == "mat":
        strength, lo, hi, inv = float(rest[0]), float(rest[1]), float(rest[2]), rest[3] == "1"
        a = fix_seams(load(p, (1024, 1024)))
        save(a, os.path.join(out, name + "_color.png"))
        save(normal_map(a, strength), os.path.join(out, name + "_normal.png"))
        rr = rough_map(a, lo, hi, inv)
        img = bpy.data.images.new("t", 1024, 1024)
        img.pixels[:] = rr.ravel()
        img.scale(512, 512)
        small = np.array(img.pixels[:], dtype=np.float32).reshape(512, 512, 4)
        bpy.data.images.remove(img)
        save(small, os.path.join(out, name + "_rough.png"))
    elif kind == "decal":
        save(fit(p, int(rest[0])), os.path.join(out, name + ".png"))
    elif kind == "screen":
        w, h = (int(x) for x in rest[0].split("x"))
        save(load(p, (w, h)), os.path.join(out, name + ".png"))
    else:
        raise SystemExit("unknown entry kind: " + e)
    print("done", e)
print("PROCESSED OK")
