"""Print ground-contact x segments (pt from frame center) per clip frame; used to set clips.json stride."""
import json, sys, numpy as np
from PIL import Image
d = json.load(open('Assets/frames/frames.json')); clips = json.load(open('Assets/clips.json'))
for name in sys.argv[1:]:
    for f in clips[name]['frames']:
        a = np.array(Image.open(f'Assets/frames/{f}.webp'))[..., 3]
        h, w = a.shape; k = d[f][0] / w                      # px -> pt
        rows = np.where((a > 128).any(1))[0]; band = a[rows[-1] - max(2, h // 40):rows[-1] + 1]
        cols = np.where((band > 128).any(0))[0]
        segs = np.split(cols, np.where(np.diff(cols) > 2)[0] + 1)
        print(name, f, [(round((s[0] - w/2)*k, 1), round((s[-1] - w/2)*k, 1)) for s in segs if len(s)])
