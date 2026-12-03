"""Ingest a ChatGPT sheet that tools/cutout.swift already cut out: split frames on empty alpha
columns, color-match to the shipped frames, write masters + manifest entries for pack_frames.py.
python3 tools/ingest.py <cut.png> "<sheet name>" name1,name2,... [--match]
"""
import sys, os, json, numpy as np
from PIL import Image
P = os.path.join(os.path.dirname(__file__), "..", "Assets", "Rakun Asset Packs", "processed", "frames")
path, sheet, names = sys.argv[1], sys.argv[2], sys.argv[3].split(",")
a = np.array(Image.open(path).convert("RGBA")).astype(float)
if "--match" in sys.argv:  # per-channel mean/std match of body pixels to the reference sit frame
    ref = np.array(Image.open(os.path.join(os.path.dirname(__file__), "..", "Assets", "frames", "sit.webp")).convert("RGBA")).astype(float)
    rm, m = ref[..., 3] > 200, a[..., 3] > 200
    for c in range(3):
        r, s = ref[..., c][rm], a[..., c][m]
        a[..., c] = np.clip((a[..., c] - s.mean()) / s.std() * r.std() + r.mean(), 0, 255)
from PIL import ImageFilter   # defringe: pull the alpha edge in 1 px so the white matte halo goes
a[..., 3] = np.array(Image.fromarray(a[..., 3].astype(np.uint8)).filter(ImageFilter.MinFilter(3))).astype(float)
on = (a[..., 3] > 40).any(0)
runs, x = [], 0
while x < len(on):
    if on[x]:
        e = x
        while e < len(on) and on[e:e + 6].any(): e += 1
        if e - x > 20: runs.append((x, e))
        x = e
    x += 1
assert len(runs) == len(names), f"found {len(runs)} frames, expected {len(names)}: {runs}"
os.makedirs(os.path.join(P, sheet), exist_ok=True)
man = json.load(open(os.path.join(P, "manifest.json")))
entries = []
for i, ((x0, x1), n) in enumerate(zip(runs, names), 1):
    col = a[:, x0:x1]; ys = np.where((col[..., 3] > 40).any(1))[0]; y0, y1 = ys[0], ys[-1] + 1
    im = Image.fromarray(col[y0:y1].astype(np.uint8)); w, h = im.size
    im.thumbnail((1024, 1024), Image.LANCZOS)
    f = f"{i:02d}_{n}.webp"; im.save(os.path.join(P, sheet, f), quality=92)
    entries.append(dict(file=f, x=int(x0), y=int(y0), w=w, h=h))
man["sheets"][sheet] = entries
json.dump(man, open(os.path.join(P, "manifest.json"), "w"), indent=1)
print(sheet, [(e["file"], e["w"], e["h"]) for e in entries])
