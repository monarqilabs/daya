# Daya / Rakun: animation prompt pack

Reference to attach every time: `rakun_hero_2048.png` (the 2048 px copy; ChatGPT shrinks bigger uploads anyway).
Master art: `rakun_hero_4x.png` (5016 px). Upscale every sheet you keep with Real-ESRGAN 4x.

## How smoothness works (read once)

AI frames never match each other perfectly. When an animation is only AI frames, it jitters. So motion comes from three layers:

1. **Rig (sheets 01–02): smooth 60/120 fps in code.** Breathing, blinking, ear twitches, tail sway, head turns toward the cursor, squash and stretch, bobbing. Cut-out parts move with springs in SwiftUI/Core Animation. Most of the time on screen, this layer does the work.
2. **Key-pose frames (sheets 03–11): body-shape changes.** Walk, run, jump, climb, fall. Played at 12 fps, with code adding easing, squash/stretch and position movement between frames, so it reads as smooth.
3. **Code overlays: never baked into art.** Energy core glow, tail charge-fill, mood tints (amber when hot, dim on low battery), shadows, sparkles, sweat drops.

Rules for every frame sheet:
- Side view faces RIGHT only. Code mirrors it for left.
- Same scale, same ground line, same cell size in every frame.
- One sheet per prompt. If one frame is bad, reply: "Redo frame N only, keep the others identical."
- Remove backgrounds with Vision on-device (`VNGenerateForegroundInstanceMaskRequest`) if the transparent background fails.

Free ChatGPT gives only a few images a day. Order of priority: 00 → 01 → 02 → 03 → 05 → 09 → 10, then the rest.

---

## STYLE LOCK (paste at the top of every prompt)

```
Use the attached raccoon as the EXACT character reference: "Rakun". Same design, proportions, silver-pearl frosted glass material, charcoal-navy eye mask, exactly 4 navy tail rings, navy leg bands, glossy black eyes with white highlights, tiny black nose, small smile, soft studio light from the upper left. Do not redesign, restyle, recolor, or add accessories. No outlines, no blush, no text, no labels, no numbers, no grid lines.
Background: transparent (if not possible, pure white #FFFFFF). Every cell: same character scale, same ground line, evenly spaced, nothing cropped.
```

---

## 00 · Turnaround (model sheet)
```
[STYLE LOCK]
Create a 4-column × 1-row model sheet of Rakun standing on all fours, neutral pose, eyes open:
1. Front view  2. 3/4 front view  3. Side view facing right  4. Back view (tail rings visible)
```

## 01 · Rig parts, side view (main roaming rig)
```
[STYLE LOCK]
Create a cut-out puppet PARTS SHEET of Rakun in SIDE VIEW facing right, every part separated with clear empty space between parts, laid out flat like an exploded diagram, all parts at the same scale as if assembled:
- Head with mask and nose, WITHOUT eyes and WITHOUT mouth (smooth face where they go)
- Near ear, far ear (separate)
- Torso only, no legs, no tail, no head
- Tail as ONE piece, and the same tail split into 3 segments (base, middle, tip) with rounded joints
- Near front leg, far front leg, near back leg, far back leg (each one piece, rounded at the top joint)
Parts must overlap-ready: rounded ends at every joint so they can rotate without gaps.
```

## 01b · Rig parts, front view (panel / idle rig)
```
[STYLE LOCK]
Same as a cut-out puppet PARTS SHEET but FRONT VIEW, sitting pose, parts separated with clear space:
- Head with mask and nose, WITHOUT eyes and mouth
- Left ear, right ear
- Torso (sitting), no legs
- Left front paw, right front paw, left back foot, right back foot
- Tail (one piece) and tail in 3 segments
Rounded joints, same scale as assembled.
```

## 02 · Eyes and mouths (expression kit)
```
[STYLE LOCK]
Create a 4×4 grid of ONLY Rakun's eye-pair-and-mouth combinations, isolated, front view, same scale as the face of the reference (no head, no mask, just glossy eyes and mouth floating):
1. Eyes open, small smile
2. Eyes half closed, neutral
3. Eyes closed (soft curved lines), smile
4. Happy eyes (upward arcs), open smile
5. Wide surprised eyes, small "o" mouth
6. Sleepy droopy eyes, tiny yawn mouth
7. Sad eyes (lids tilted), small frown
8. Determined eyes (slightly narrowed), confident smirk
9. Looking left
10. Looking right
11. Looking up
12. Looking down
13. Dizzy swirl eyes, wobbly mouth
14. Sparkle star eyes, big smile
15. Wincing eyes (squeezed), teeth-clench mouth
16. Wink (left closed), smirk
```

## 03 · Walk cycle (8 frames)
```
[STYLE LOCK]
Create an 8-frame WALK CYCLE sprite sheet of Rakun on all fours, side view facing right, 8 columns × 1 row, identical scale and ground line:
1. contact (front-right paw forward)  2. down  3. passing  4. up  5. contact (front-left paw forward)  6. down  7. passing  8. up
Natural cute quadruped trot, body bobs slightly, tail sways gently opposite to the step, ears steady. Eyes open, content smile.
```

## 04 · Run cycle (8 frames)
```
[STYLE LOCK]
Create an 8-frame RUN (gallop) CYCLE of Rakun, side view facing right, 8 columns × 1 row, identical scale and ground line:
1. gather (all paws under body)  2. push-off with back legs  3. extension (body stretched long)  4. front paws land  5. gather  6. push-off  7. airborne stretch  8. landing
Ears tilted back, tail streaming behind, determined eyes.
```

## 05 · Jump and hop (12 frames)
```
[STYLE LOCK]
Create a 6×2 grid, side view facing right, identical scale, shared ground line per row:
Row 1 – BIG JUMP (6 frames): 1. anticipation crouch (squashed low)  2. takeoff (stretched up)  3. rising, legs tucked  4. apex, curled ball, happy eyes  5. falling, paws reaching down  6. landing squash
Row 2 – SMALL HOP (4 frames) + 2 extra: 1. small crouch  2. hop up  3. peak  4. land  5. recover (stand)  6. settled idle
```

## 06 · Turns and transitions (8 frames)
```
[STYLE LOCK]
Create a 4×2 grid:
Row 1 – TURN AROUND: 1. side view facing right  2. 3/4 front view  3. front view  4. 3/4 front view turning left
Row 2 – SIT DOWN / STAND UP: 1. standing on all fours  2. lowering hips  3. sitting upright  4. sitting with front paws lifted (begging/curious)
```

## 07 · Screen roaming: climbing, hanging, peeking (12 frames)
```
[STYLE LOCK]
Create a 4×3 grid. Draw a simple flat pale-grey horizontal bar or vertical edge ONLY where noted, to show what Rakun holds onto:
Row 1 – CLIMB UP A VERTICAL EDGE (side view, facing right, edge on the right side of the cell): 1. paws reaching up the edge  2. pulling up  3. back legs pushing  4. reaching again
Row 2 – HANG AND PULL UP ON A HORIZONTAL BAR (bar at top of cell): 1. hanging by front paws, legs dangling  2. swinging, tail curled  3. pulling chin over the bar  4. sitting on top of the bar, legs dangling over the edge
Row 3 – PEEK FROM THE SCREEN EDGE (vertical edge on the left side, Rakun hidden behind it): 1. only ears visible  2. eyes and mask peeking out  3. half body leaning out, curious  4. leaning out, waving one paw
```

## 08 · Physics: dragged, dropped, falling (8 frames)
```
[STYLE LOCK]
Create a 4×2 grid, front 3/4 view:
Row 1 – PICKED UP: 1. held by the scruff, body dangling limp, tail hanging  2. dangling, legs wiggling  3. dangling, annoyed squint  4. dangling, curious looking down
Row 2 – FALL AND LAND: 1. falling, all four legs spread like a parachute, wide eyes  2. falling, flailing paws  3. landing squash flat  4. sitting, dizzy swirl eyes
```

## 09 · Rest: stretch, yawn, sleep (12 frames)
```
[STYLE LOCK]
Create a 4×3 grid, side view facing right unless noted:
Row 1 – STRETCH: 1. standing  2. front paws forward, back up (play-bow stretch)  3. back stretch, rear legs extended  4. shake-off, body twisting
Row 2 – YAWN AND CURL (3/4 front view): 1. sitting, sleepy eyes  2. big yawn, eyes squeezed  3. lying down  4. curling into a ball, tail wrapped over face
Row 3 – SLEEP (3/4 front view): 1. curled ball asleep, tail over body (breath in)  2. same (breath out, slightly smaller)  3. one ear twitching up  4. waking: one eye open
```

## 10 · System moods (12 poses, 3/4 front view, sitting)
```
[STYLE LOCK]
Create a 4×3 grid of Rakun sitting, 3/4 front view, same scale:
1. Calm idle, content
2. Busy: typing on a tiny glass laptop, focused eyes (high CPU)
3. Stressed: sweat drops, ears flat, juggling small glass cubes (memory full)
4. Overheated: fanning itself with its tail, tongue out, wavy heat lines
5. Puffed up round and chubby, struggling to sit (disk almost full)
6. Low battery: drooping, eyes half closed, lying on its belly
7. Charging: sitting happily, tiny sparkles around, eyes closed blissfully
8. Washing a tiny glass file cube in its paws like a raccoon washing food (cleaning cache)
9. Rummaging head-first in a small glass trash bin, tail sticking out (Trash is full)
10. Proud: chest puffed, paws on hips, confident smirk (all healthy)
11. Worried: hugging its tail, looking up (warning)
12. Celebrating: jumping with paws up, sparkles (task done)
```

## 11 · Interactions and notifications (12 poses)
```
[STYLE LOCK]
Create a 4×3 grid, 3/4 front view unless noted:
1. Being petted: eyes closed, leaning into it, happy
2. Waving one paw hello
3. Pointing up with one paw (look here)
4. Holding up a small blank glass card with both paws (notification)
5. Running with a small blank glass card in its mouth, side view facing right
6. Thinking: paw on chin, looking up
7. Tapping on the glass toward the viewer with one paw (nudge: take a break)
8. Sad: sitting with ears down, looking away (break was skipped)
9. Pounce crouch, butt wiggle, eyes locked forward (chasing the cursor)
10. Mid-pounce leap, paws forward
11. Holding a tiny glass coffee cup, relaxed (focus session)
12. Sleeping on a tiny glass book (focus done, resting)
```

## 12 · Menu bar glyphs
Do these in code as SF-Symbol-style template images, not AI art: AI fails at 16–22 px. Trace silhouettes from sheet 00 and sheet 10 (sitting, sleeping, running, sweating) as single-color vector shapes. macOS tints them automatically for light and dark menu bars.

## 13 · Skins and the Digdaya form
For each skin, rerun sheets 00, 01, 01b and 02 with this added to the STYLE LOCK:
```
Recolor ONLY: replace the silver-pearl glass with [PALETTE], and the navy mask/rings/leg bands with [ACCENT]. Keep every shape, pose and detail identical.
```
| Skin | PALETTE | ACCENT |
|---|---|---|
| Nebula | violet-to-indigo glass with tiny gold star flecks in the tail | deep indigo |
| Bara | smoky obsidian glass | glowing ember-orange |
| Giok | emerald jade glass | deep teal, gold ear tips |
| Mawar | rose-quartz glass | plum |
| Salju | icy aquamarine glass | white frost |
| **Digdaya** (evolved) | luminous champagne-gold glass with soft inner light | polished deep gold, plus a small gold crest between the ears |

Shortcut: skins reuse the walk/run/jump frames from Rakun with a code color remap (hue + tint on the glass layer). Generate full frame sheets per skin only if the remap looks wrong.
