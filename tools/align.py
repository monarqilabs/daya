"""Per-frame [dx, dy] offsets (pt) that steady the head across a cycle: full x correction,
half y correction plus a 2 pt step bob, so the AI frames' head jumps don't ghost in the crossfade.
python3 tools/align.py walk   -> writes "offsets" into Assets/clips.json
"""
import json, sys, math, numpy as np, cv2
from PIL import Image
clips = json.load(open('Assets/clips.json')); sizes = json.load(open('Assets/frames/frames.json'))
for name in sys.argv[1:]:
    eyes = []
    for n in clips[name]['frames']:
        im = Image.open(f'Assets/frames/{n}.webp').convert('RGBA'); a = np.asarray(im); W, H = im.size; k = sizes[n][0] / W
        dark = cv2.morphologyEx(((a[..., :3].max(2) < 60) & (a[..., 3] > 200)).astype(np.uint8), cv2.MORPH_CLOSE, np.ones((7, 7), np.uint8))
        m, _, st, c = cv2.connectedComponentsWithStats(dark)
        e = max((c[i] for i in range(1, m) if st[i][2] > W * 0.07 and 0.6 < st[i][2] / st[i][3] < 1.6), key=lambda p: p[0])
        eyes.append(((e[0] - W / 2) * k, (H - e[1]) * k))
    mx = sum(e[0] for e in eyes) / len(eyes); my = sum(e[1] for e in eyes) / len(eyes); N = len(eyes)
    off = []
    for i, (x, y) in enumerate(eyes):
        bob = -2 * math.cos(math.pi * (i - 1) / 2) if i % 2 else 0   # low on footstep frames
        off.append([round(mx - x, 1), round(0.5 * (my + bob - y), 1)])
    clips[name]['offsets'] = off
    print(name, off)
s = json.dumps(clips, indent=None, separators=(', ', ': '))
open('Assets/clips.json', 'w').write('{\n' + ',\n'.join(f'  "{k}": ' + json.dumps(v, separators=(', ', ': ')) for k, v in clips.items()) + '\n}\n')
