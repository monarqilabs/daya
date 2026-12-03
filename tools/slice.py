"""Slice Rakun sheets into frames via recursive XY-cut on white gutters.
Detects boxes on the original sheet, crops from the 4x upscale.
Usage: python3 -I slice.py <assets_dir>  -> writes processed/frames/<sheet>/NN_name.png + processed/preview/*.png
"""
import sys, os, numpy as np
from PIL import Image, ImageDraw

ROOT = sys.argv[1]
OUT = os.path.join(ROOT, "processed")
MAX_SIDE = 1024

# sheet file stem -> (min gutter px on original, frame names in reading order)
SHEETS = {
    "4-view turnaround model sheet": (12, ["front", "three_quarter", "side_right", "back"]),
    "8-frame walk cycle": (8, [f"walk_{i}" for i in range(1, 9)]),
    "8-frame run : gallop cycle": (6, [f"run_{i}" for i in range(1, 9)]),
    "Jump and Hop (12-frame sprite sheet)": (8, [f"jump_{i}" for i in range(1, 7)] + [f"hop_{i}" for i in range(1, 7)]),
    "Turns & Posture Transitions (8 frames)": (12, ["turn_side", "turn_34", "turn_front", "turn_34_left",
                                                    "stand", "sit_lower", "sit", "sit_beg"]),
    "Screen Roaming (12-frame sprite sheet)": (10, [f"climb_{i}" for i in range(1, 5)] + [f"hang_{i}" for i in range(1, 5)]
                                               + [f"peek_{i}" for i in range(1, 5)]),
    "Drag, Drop & Falling Physics (8 frames)": (12, ["drag_limp", "drag_wiggle", "drag_annoyed", "drag_curious",
                                                     "fall_parachute", "fall_flail", "land_squash", "land_dizzy"]),
    "Rest, Stretch & Sleep (12-frame sprite sheet)": (12, ["stretch_stand", "stretch_bow", "stretch_back", "shake",
                                                           "sleepy", "yawn", "lie_down", "curl",
                                                           "sleep_in", "sleep_out", "ear_twitch", "wake"]),
    "System Moods (12-pose character sheet) 1": (12, ["calm", "busy", "stressed", "overheated", "chubby", "low_battery",
                                                      "charging", "wash_file", "trash", "proud", "worried", "celebrate"]),
    "System Moods (12-pose character sheet) 2": (12, ["calm", "busy", "stressed", "overheated", "chubby", "low_battery",
                                                      "charging", "wash_file", "trash", "proud", "worried", "celebrate"]),
    "Interactions & Notifications (12-pose character sheet)": (12, ["petted", "wave", "point", "hold_card", "run_card",
                                                                    "think", "nudge", "sad", "pounce_crouch", "pounce_leap",
                                                                    "coffee", "book_sleep"]),
}

def mask(im):
    a = np.asarray(im.convert("RGB")).astype(np.int16)
    return (255 - a.min(axis=2)) > 14  # faint shadows stay background

def runs(profile, gap):
    """Return [start,end) spans of content separated by >= gap empty px."""
    on = profile > 0
    spans, s, empty = [], None, 0
    for i, v in enumerate(on):
        if v:
            if s is None: s = i
            empty = 0; e = i + 1
        elif s is not None:
            empty += 1
            if empty >= gap: spans.append((s, e)); s = None
    if s is not None: spans.append((s, e))
    return spans

def xycut(m, x0, y0, gap, depth=0):
    rows = runs(m.sum(axis=1), gap)
    boxes = []
    for r0, r1 in rows:
        band = m[r0:r1]
        for c0, c1 in runs(band.sum(axis=0), gap):
            cell = band[:, c0:c1]
            sub = runs(cell.sum(axis=1), gap)
            if depth < 2 and len(sub) > 1:
                boxes += xycut(cell, x0 + c0, y0 + r0, gap, depth + 1)
            else:
                rr = sub[0] if sub else (0, r1 - r0)
                boxes.append((x0 + c0, y0 + r0 + rr[0], x0 + c1, y0 + r0 + rr[1]))
    return boxes

def split_wide(m, boxes, need):
    """Characters that touch merge into one wide box: cut at the emptiest columns."""
    med = float(np.median([b[2] - b[0] for b in boxes]))
    widest = max(boxes, key=lambda b: b[2] - b[0])
    out = []
    for box in boxes:
        x0, y0, x1, y1 = box
        n = round((x1 - x0) / med)
        if box == widest and len(boxes) + n - 1 < need:
            n = need - len(boxes) + 1  # median skewed by the merged box itself
        if n < 2:
            out.append((x0, y0, x1, y1)); continue
        col = m[y0:y1, x0:x1].sum(axis=0); w = x1 - x0; cuts = [0]
        for j in range(1, n):
            c, r = int(w * j / n), int(w / n * 0.35)
            cuts.append(c - r + int(np.argmin(col[c - r:c + r])))
        cuts.append(w)
        for a, b in zip(cuts, cuts[1:]):
            rows = np.nonzero(m[y0:y1, x0 + a:x0 + b].sum(axis=1))[0]
            out.append((x0 + a, y0 + rows[0], x0 + b, y0 + rows[-1] + 1))
    return out

def main():
    os.makedirs(os.path.join(OUT, "preview"), exist_ok=True)
    report, manifest = [], {}
    for stem, (gap, names) in SHEETS.items():
        src = os.path.join(ROOT, f"Rakun — {stem}.png")
        big = os.path.join(OUT, "4x", f"Rakun — {stem}.png")
        im = Image.open(src)
        m = mask(im)
        boxes = [b for b in xycut(m, 0, 0, gap) if (b[2] - b[0]) * (b[3] - b[1]) > 0.004 * m.size]
        if len(boxes) < len(names):
            boxes = split_wide(m, boxes, len(names))
        prev = im.convert("RGB"); d = ImageDraw.Draw(prev)
        for i, b in enumerate(boxes):
            d.rectangle(b, outline="red", width=3); d.text((b[0] + 4, b[1] + 4), str(i + 1), fill="red")
        prev.save(os.path.join(OUT, "preview", stem.replace("/", "-") + ".png"))
        ok = len(boxes) == len(names)
        report.append(f"{'OK ' if ok else 'BAD'} {len(boxes):2d}/{len(names):2d}  {stem}")
        if ok:  # frames are alpha-cropped later; keep sheet placement so the app can re-align ground lines
            fdir_name = stem.replace("/", "-").replace(" :", "")
            manifest[fdir_name] = [{"file": f"{i:02d}_{n}.webp", "x": int(b[0]), "y": int(b[1]), "w": int(b[2] - b[0]), "h": int(b[3] - b[1])}
                                   for i, (b, n) in enumerate(zip(boxes, names), 1)]
            if "--manifest" in sys.argv: continue
        if not ok or not os.path.exists(big):
            continue
        bim = Image.open(big); k = bim.width / im.width
        fdir = os.path.join(OUT, "frames", stem.replace("/", "-").replace(" :", ""))
        os.makedirs(fdir, exist_ok=True)
        pad = 10
        for i, (b, n) in enumerate(zip(boxes, names), 1):
            x0, y0, x1, y1 = [int(v * k) for v in b]
            p = int(pad * k)
            fr = bim.crop((max(0, x0 - p), max(0, y0 - p), min(bim.width, x1 + p), min(bim.height, y1 + p)))
            fr.thumbnail((MAX_SIDE, MAX_SIDE), Image.LANCZOS)  # pet renders <=256pt@2x; 1024 leaves headroom
            fr.save(os.path.join(fdir, f"{i:02d}_{n}.webp"), lossless=True, method=6)
    import json
    with open(os.path.join(OUT, "frames", "manifest.json"), "w") as f:
        json.dump({"units": "original sheet px", "sheets": manifest}, f, indent=1)
    print("\n".join(report))

if __name__ == "__main__":
    main()
