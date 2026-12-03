"""Pack master frames (1024 px, from the Rakun Asset Packs slicer) into small app frames.

python3 tools/pack_frames.py "<Rakun Asset Packs>/processed/frames"
-> Assets/frames/<name>.webp (max 384 px, lossy q90 with alpha) + Assets/frames/frames.json

frames.json gives each frame its display size in points, so poses from different sheets
(drawn at different scales by the image model) come out the same character size.
"""
import sys, os, json, glob, statistics
from PIL import Image

SRC = sys.argv[1]
OUT = os.path.join(os.path.dirname(__file__), "..", "Assets", "frames")
MAX_PX = 512  # x2 preset at 1x displays; x1.25 at @2x

# Sheets that ship (System Moods 1 is superseded by 2). Scale comes from the eyes: each row is
# scaled so its pupils match the walk cycle's, since the image model drew every sheet and row at its own scale.
CAL = {"4-view turnaround model sheet", "8-frame walk cycle", "8-frame run gallop cycle",
       "Jump and Hop (12-frame sprite sheet)", "Turns & Posture Transitions (8 frames)",
       "Screen Roaming (12-frame sprite sheet)", "Drag, Drop & Falling Physics (8 frames)",
       "Rest, Stretch & Sleep (12-frame sprite sheet)", "System Moods (12-pose character sheet) 2",
       "Interactions & Notifications (12-pose character sheet)", "Walk in-betweens", "Eat", "Drink", "Eye break"}
REF_SHEET, REF_WIDTH = "8-frame walk cycle", 130  # walking body length in pt sets the pet's size
# rows whose eyes are drawn larger relative to the head than the walk cycle's (checked with --render)
ADJUST = {("Drag, Drop & Falling Physics (8 frames)", ""): 0.8,
          ("Walk in-betweens", ""): 1.065,   # body length matched to walk_1..8 (eyes drawn slightly larger)
          ("Eye break", ""): 1.3}           # only one open eye on the sheet; sitting height matched to sit

def pupil(im):
    """Size of the biggest near-black blob (a glossy eye) in px, or None when eyes are closed."""
    import numpy as np, cv2
    a = np.asarray(im)
    dark = ((a[..., :3].max(axis=2) < 60) & (a[..., 3] > 200)).astype(np.uint8)
    dark = cv2.morphologyEx(dark, cv2.MORPH_CLOSE, np.ones((7, 7), np.uint8))  # fill the white highlights
    n, _, stats, _ = cv2.connectedComponentsWithStats(dark, connectivity=8)
    best = None
    for x, y, w, h, area in stats[1:]:
        # an open eye is a round, solid blob; the nose is smaller, closed-eye lines are thin
        if 0.6 < w / h < 1.6 and area > 0.55 * w * h and w > im.width * 0.07:
            best = max(best or 0, area ** 0.5)
    return best

def rows(frs):
    """Split one sheet's frames into rows: the image model often draws each row at its own scale."""
    frs = sorted(frs, key=lambda f: f["y"] + f["h"] / 2)
    out, last = [], None
    for f in frs:
        c = f["y"] + f["h"] / 2
        if last is None or c - last > statistics.median(x["h"] for x in frs) * 0.6: out.append([])
        out[-1].append(f); last = c
    return out

def main():
    man = json.load(open(os.path.join(SRC, "manifest.json")))["sheets"]
    os.makedirs(OUT, exist_ok=True)
    sizes_only = "--sizes-only" in sys.argv  # retuning: skip the slow re-encode
    if not sizes_only:
        for f in glob.glob(os.path.join(OUT, "*.webp")): os.remove(f)
    # 1. measure every frame's pupil in manifest px (same units as the frame's w/h)
    frames = []
    for sheet, frs in man.items():
        if sheet not in CAL: continue  # e.g. System Moods 1 (superseded by 2)
        for fr in frs:
            im = Image.open(os.path.join(SRC, sheet, fr["file"])).convert("RGBA")
            p = pupil(im)
            frames.append(dict(fr, sheet=sheet, img=im, pupil=p * fr["w"] / im.width if p else None))
    # 1b. unify color: match each sheet's body-pixel mean/std per channel to the walk cycle's.
    #     Sheets came from separate image-model runs and drift (blue 203-226); moods tint in code, not art.
    import numpy as np
    def stats(frs):
        px = np.concatenate([np.asarray(f["img"]).reshape(-1, 4)[::5] for f in frs]).astype(float)
        px = px[px[:, 3] > 200][:, :3]; return px.mean(0), px.std(0)
    by = {}
    for f in frames: by.setdefault(f["sheet"], []).append(f)
    rm, rs = stats(by[REF_SHEET])
    for sheet, frs in by.items():
        if sheet == REF_SHEET or sizes_only: continue
        m, sd = stats(frs)
        for f in frs:
            a = np.asarray(f["img"]).astype(float)
            a[..., :3] = np.clip((a[..., :3] - m) / sd * rs + rm, 0, 255)
            f["img"] = Image.fromarray(a.astype(np.uint8), "RGBA")
    # 2. reference pupil in points: the walk cycle at its calibrated size
    walk = [f for f in frames if f["sheet"] == REF_SHEET]
    s_walk = REF_WIDTH / statistics.median(f["w"] for f in walk)
    ref = s_walk * statistics.median(f["pupil"] for f in walk if f["pupil"])
    # 3. scale each row (per sheet and source) so its median pupil matches; rows with closed eyes use their sheet's
    table, seen = {}, set()
    by_sheet = {}
    for f in frames: by_sheet.setdefault((f["sheet"], f.get("src", "")), []).append(f)
    for key, frs in by_sheet.items():
        sheet_p = [f["pupil"] for f in frs if f["pupil"]]
        for row in rows(frs):
            ps = [f["pupil"] for f in row if f["pupil"]]
            s = ref / statistics.median(ps if len(ps) >= 2 else sheet_p) * ADJUST.get(key, 1)
            if "-v" in sys.argv: print(f"{key[0][:28]:28} {key[1]:9} row {len(row)} eyes {len(ps)} scale {s:.3f}")
            for fr in row:
                name = fr["file"].split("_", 1)[1].rsplit(".", 1)[0]
                assert name not in seen, f"duplicate frame name {name}"
                seen.add(name)
                if not sizes_only:
                    im = fr["img"]; im.thumbnail((MAX_PX, MAX_PX), Image.LANCZOS)
                    im.save(os.path.join(OUT, name + ".webp"), quality=90, method=6)
                table[name] = [round(fr["w"] * s, 1), round(fr["h"] * s, 1)]
    json.dump(table, open(os.path.join(OUT, "frames.json"), "w"), indent=0, sort_keys=True)
    print(len(table), "frames, reference pupil", round(ref, 1), "pt")

if __name__ == "__main__":
    main()
