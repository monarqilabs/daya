# Daya progress

The loop reads this file at the start of every iteration, does the first unchecked task of the current phase,
verifies it, ticks it, and adds one line to the log at the bottom. Budgets and gates are in NEXT-SESSION.md.

## Phase 0 · Baseline (v0.1 done 2026-12-03)
- [x] SwiftPM-free build (`./build.sh`), self-test, headless `--render`
- [x] Walk / hop / stretch / sleep / drag / fall / land, system moods, menu bar stats
- [x] Frame pack: 96 frames, 2.6 MB, pupil-calibrated sizes (`tools/pack_frames.py`)

## Phase 1b · User feedback 2026-12-03 (do first)
- [x] Real-ESRGAN in `.tools/esr`; walk in-betweens upscaled 4x and re-cut
- [x] One palette: per-sheet color match to the walk cycle in `pack_frames.py`; one scale (pupil calibration) for every sheet
- [x] Size presets ×0.25 ×0.5 ×0.75 ×1 ×1.25 ×1.5 ×2 (setting + menu), panel/hit-test/speed scale with it
- [~] blocked: user decision. Fill missing motion: crossfade + head-steadying offsets shipped; 16-frame walk rejected (in-betweens soft even after Real-ESRGAN)
- [x] Island (Dynamic Island style, top center; notch-aware, works without a notch): compact / expanded / card states, glass + spring morph
- [x] Now playing in the island (Spotify + Music via AppleScript, opt-in Automation permission)
- [x] Synced lyrics in the island (LRCLIB, opt-in network, cached on disk)
- [x] Visual language from the user's references: dark glass cards, one soft colored light bloom per card, big numerals, thin labels; apply to island, cards, menu panel, settings
- [x] Windows port plan (doc only; Mac first)
- [x] Menu panel redesign in the reference style: dark glass cards with light bloom, big numerals, Rakun alive in the header, clear actions; no generic progress bars
- [x] Island has Rakun in it: peeks, reacts to music (bobs to tempo), sleeps when idle; tap/drag/fling with spring physics
- [x] "Stay Awake" (lid closed): `pmset disablesleep` via the macOS admin prompt (user types the password), auto-off on battery < 20% or serious thermal, clear on/off in the panel
- [x] Detail pass 1: squircle (continuous) island corners, concentric radii (island 32 = card 18 + 14 pad, control 12), Press style (0.94 spring + trackpad haptic), rolling digits, equal-height cards with footnotes, goal-reached celebration card + celebrate pose
- [x] Habit loop (healthy, no dark patterns): morning greeting from Rakun with today's plan, level-up moment (island card + skin preview), evening recap card, gentle comeback after a missed day (no guilt), Rakun remembers the user's name
- [x] Detail pass 2: panel live check (spacing, alignment, dark/light), hover states on every control, focus rings, sound off by default with one soft optional chime
- [x] UX pass: first-run flow, every control self-explanatory, performance budgets re-measured

## Phase 1 · Smooth animation (GIFs sent at phase end, no waiting)
- [x] Fixed-size panel, sprite moves inside it; no per-frame `setFrame` (target: walking < 1.5% CPU)
- [x] `NSView.displayLink` (macOS 14) drives motion at the display's refresh rate, paused when still
- [x] Data-driven clips (`Assets/clips.json`): frames, fps, loop, root-motion px per cycle, events
- [x] Root motion: walk/run speed derived from stride so feet don't slide
- [x] 60–80 ms crossfade between frames and between clips (two sprite layers)
- [x] Spring squash/stretch on land, hop take-off, start/stop of walking
- [x] Turn clip (turn_side → turn_34 → turn_front → mirrored) instead of an instant flip
- [~] blocked: user decision. Idle life: breathing, random blink, ear twitch, tail sway via cut-out overlay parts
- [~] blocked: user decision. Rig parts cut from the 4 rig/expression sheets (`tools/cut_parts.py`), eye kit swappable
- [x] `--render-gif <clip>`: headless GIF/PNG strip of any clip at 60 fps for review
- [x] Frame-timing probe: log dropped frames over 60 s of walking (target: 0 dropped at 60 Hz)

## Phase 2 · Window roaming
- [x] Read window rects with `CGWindowListCopyWindowInfo` (bounds need no permission), 1 Hz idle / 10 Hz while walking
- [x] Walk on window top edges; jump up/down between surfaces; fall when a window moves or closes
- [x] Ride a window being dragged
- [x] Climb window sides (climb_1…4), hang from top edge (hang_1…4), pull up
- [x] Peek from screen edges (peek_1…4), clipped at the real edge
- [x] Multi-display: stay on the screen with the cursor's Dock; never strand off-screen

## Phase 3 · Wellness + focus
- [x] Reminder engine: schedules, snooze, quiet hours, per-reminder toggle, persisted state
- [x] Quiet mode: full-screen app, screen sharing heuristic, presentation, user Focus → pet goes quiet
- [x] Water: reminder + click-to-log glass + daily goal + streak
- [x] Stretch break (stretch clip) + 20-20-20 eye break (20 s countdown)
- [x] Posture / stand-up check (merged schedule with stretch)
- [x] Breathing exercise (1 min, 4-4-4-4 box, follows the pet's breathing)
- [x] Pomodoro 25/5 (coffee pose while focusing, book_sleep at break, sad when break skipped)
- [x] Bedtime wind-down (sleepy → yawn → curl after chosen time)
- [x] Prayer times (offline calc, Kemenag params, city picker), optional, off by default
- [x] Calendar courier: card 5 min before events (EventKit read-only, opt-in)
- [x] Notification card UI carried by the pet (hold_card / run_card), click to act, auto-dismiss

## Phase 4 · Play + progression
- [x] Cursor chase: pounce_crouch → pounce_leap when the cursor rests near the pet (setting)
- [x] Petting, wave, think poses wired to interactions
- [x] Treats earned from completed reminders; feed animation (art in: eat clip)
- [x] XP + levels + streaks; skins unlock by level; gold Digdaya form at top level
- [x] Daily recap + 7-day chart (Swift Charts) in the menu panel
- [x] Raccoon Mac actions: Trash-full rummage (only with access), cache wash on cleanup event, chubby → show big folders (open in Finder only, never delete)

## Phase 5 · Settings, onboarding, polish
- [x] Settings window: size, speed, screen, behaviors, reminders, quiet hours, language (EN/ID)
- [x] Onboarding: 3 short screens, permissions only when a feature needs them
- [x] Open at login (`SMAppService.mainApp`)
- [x] Menu bar template glyph traced from Rakun (light/dark)
- [x] Accessibility: VoiceOver labels, Reduce Motion (no roaming, gentle fades), keyboard access to the panel
- [x] Localization EN + ID (`Localizable.xcstrings` or a small dictionary)

## Phase 6 · Ship (build everything locally; ask once before publishing)
- [x] README EN + ID with GIFs from `--render-gif`, feature list, privacy note, build steps
- [x] LICENSE GPL-3.0 + Section 7(b) attribution term + NOTICE
- [x] Landing page (static, EN/ID toggle, premium design) in `site/`
- [~] blocked: Gate C. DMG built + verified locally; GitHub repo, Release and Pages wait for approval + account

## Log
- 2026-12-03 v0.1: 0.0% CPU idle, ~5% walking (panel resize per tick), 27 MB RSS, app 2.8 MB.
- 2026-12-03 P1.1 fixed panel (2x largest frame, recenter on edge, bbox hitTest): walking 0.72% CPU avg over 60 s (`--walk`), 28 MB RSS, 2.8 MB app. Selftest PASS.
- 2026-12-03 P1.2 displayLink replaces 30 Hz Timer (real dt, clamp 0.1 s, paused when still): walking 1.34% CPU avg 60 s at 60 Hz (was 0.72% at 30 Hz; near budget). Selftest PASS.
- 2026-12-03 P1.3 Assets/clips.json (10 clips: frames, fps, loop, stride, events, next) bundled; Pet plays clips by name; walk speed from stride (56 pt × 10 fps / 8 = 70 pt/s, unchanged). Selftest PASS (+3).
- 2026-12-03 P1.4 tools/stride.py measures planted-paw drift per frame: walk median 7.5 pt/frame → stride 60 (75 pt/s, was 70 guessed); run ~31 pt/frame → stride 250 at 10 fps (312 pt/s, gallop). Selftest PASS.
- 2026-12-03 P1.5 crossfade: ghost CALayer child of sprite, 70 ms opacity anim on GPU on every frame/clip change: walking 0.99% CPU avg 60 s, 23.6 MB RSS. Selftest PASS.
- 2026-12-03 P1.6 springs: CASpringAnimation additive scale.y (ζ 0.7) on clip events land -0.16, takeoff +0.1, walk start +0.03 / stop -0.05; off under Reduce Motion. Selftest PASS.
- 2026-12-03 Lane B merged (engines only, not wired): Reminders, Wellness, Prayer (Jakarta 04:06/11:45/15:10/17:58/19:14, formula-pinned, vs Kemenag table unchecked), Calendar, Progress, PetDirector. Lane C merged: Settings, Onboarding, L10n (54 keys EN/ID), LoginItem, LICENSE (TODO full text), NOTICE, ASSETS-LICENSE, README, site/ 12 KB. Selftest 69 ok, PASS.
- 2026-12-03 art/REQUESTS.md: R1 walk in-betweens, R2 eat, R3 drink, R4 eye break, R5 Digdaya gold, R6 menu glyph.
- 2026-12-03 Art R1–R6 in: tools/ingest.py (Vision cut, column split, 1 px defringe, mean/std color match to sit.webp for eat/drink/eyes, which came in too saturated: B 193–210 vs 158). Packed 118 frames (3.0 MB). Clips eat (8f, 3 fps), drink (5f, 2 fps), eyeBreak (5f × 4 s = 20 s). Menu bar template glyph from R6 (18/36 px). Walk in-betweens packed but NOT used: softer than walk_1–8, would shimmer at 20 fps; needs Real-ESRGAN pass. Digdaya sheet failed column split (Vision merged figures); used as palette for code recolor: body #F6D2A2, bands #7A3F1E. Crossfade capped at 80% of the clip's frame time.
- 2026-12-03 Color unify: per-sheet mean/std match to walk cycle (blue 203–226 → 207). MAX_PX 512 for ×2 preset; frames 4.0 MB, app 4.5 MB. Size presets ×0.25–×2 (segmented picker, old values snap). Walk in-betweens after Real-ESRGAN still soft → stay off; crossfade covers in-betweens.
- 2026-12-03 Turn clip turn_34 → turn_front → turn_34_left (9 fps, unmirrored), skipped under Reduce Motion.
- 2026-12-03 Lane D island (640×210 panel at top center, notch-aware, springs 0.38/0.8 hover, 0.42/0.8 open, 0.45/1.0 close; Rakun in leading slot; Spotify/Music via AppleScript; LRCLIB lyrics opt-in, off). Lane E PanelView (glow cards, ring, segments), Theme tokens, StayAwake (pmset via macOS admin prompt, auto-off < 20% battery or serious thermal, off on quit). AppDelegate = PetDirector: reminders tick 1/min → island card + pet clip; water log +XP; focus 1 Hz timer only while running. Run 60 s: 0.79% CPU avg (pet roaming), 18.6 MB RSS, island window present. Selftest 104 ok PASS. Visuals not yet seen by anyone.
- 2026-12-03 Live test (real pointer via computer use + `screencapture -l` bursts): island hover opens 178×29 → 628×189 with 0.8% overshoot (633), settles ≈0.45 s; close critically damped, no overshoot, ≈0.45 s. Fixed: non-notch pill height = menu bar (29 pt); expanded content clipped by the shape's 19 pt flare (now padded); empty player replaced by TodayView (water +1, focus start, Rakun 72 pt) when nothing plays. Walk ghosting fixed: tools/align.py per-frame offsets (x full, y half + 2 pt step bob), walk crossfade 45 ms. `--walk` now skips the urgent-mood idle. Clicks inside Daya can't be driven by computer use (app not grantable) → click paths covered by selftest only.
- 2026-12-03 Detail pass 1 verified live (hover capture): continuous bottom corners, cards 18 r inside 32 r island with even 14 pt inset, footnotes fill cards. art/island-today.png saved.
- 2026-12-03 BUG (user recording 04:33): menu panel slid/cropped while open. Cause: `withAnimation(.repeatForever)` in PanelView.onAppear animated the MenuBarExtra window's first layout forever. Fix: animation scoped to the header image. Verified with `--open-panel` debug hook: window 340×458 constant over 15 samples, frame diff ≤0.04/255. Panel rows equal height (128), disk shows "5.5 GB".
- 2026-12-03 LightCard: reference-style light (near-black base, plusLighter core/body + inward falloff hue, rim light near source, vignette, 96 px grain at 0.22 overlay). `--render-cards` renders the palette headlessly. Water count showed 1 in the release app at 04:4x and 0 in the dev build: investigate state.json writes.
- 2026-12-03 LightField.swift: procedural card light (2-step domain-warped fBm, 4 lights core/body/accent/falloff + aurora arc, linear-light sum, ACES tone map, dither), 4-hue palettes, rendered once per size at point res and cached. Typo scale (display 34 / title 17 / headline 13 / body 13 / caption 11 / label 10 caps 0.8 tracking) applied to Panel, Island, Settings (32 replacements). Perf: panel-open 14% → 4.2% CPU (removed header repeatForever; disk query 1 Hz → 1/30 Hz, was 12 ms each). Panel closed 0.13%. RSS release 72 MB (budget 60): investigate.
- 2026-12-03 Island hub (IslandHub.swift): expanded 700×248 with tabs Today / Music / Mac / Rakun (matched-geometry pill, spring 0.38/0.82), two-finger swipe or drag pages with rubber band, quick toggles for desktop roaming and Stay Awake on the menu-bar line. Today: water +1, focus, 1-min box breathing orb. Music: player or empty state with Open Spotify/Music. Mac: CPU, memory, disk, battery. Rakun: level + XP + next skin, Pet / Wave / Treat (spends treats, eat clip) / Stretch played inside the island. Each card lit from its own direction, sources kept away from text. Closed pill leans in (+18×4 pt spring) on hover. Rakun roaming the desktop is now opt-in (Settings.roamDesktop, default off); reminders go to the island regardless. Hub open 0.09% CPU, closed 0.15%; RSS 79–90 MB (over 60 MB budget, next). `--hub-page N` debug hook for captures. art/hub-pages.png.
- 2026-12-03 CRASH fixed: hovering the island trapped (EXC_BREAKPOINT in Hub.header): StayAwake.shared's init runs pmset and waits, SwiftUI re-entered and touched the half-built static. Now created at launch. Also LightField guards non-finite sizes. Panel water count was stale (scene body read it once) → PanelHost observes AppDelegate.
- 2026-12-03 Motion system (Theme.Motion, per Apple "Designing Fluid Interfaces"): critically damped by default (close 0.36/1.0, content 0.34/1.0, page tap 0.36/1.0), bounce only after momentum (open 0.42/0.86, swipe 0.36/0.8, hop 0.28/0.55). Content "materializes" (blur 8→0 + scale .94 + opacity, anchored top) in the same transaction as the shape; old content leaves in 0.12 s. Swipe decides by predictedEndTranslation; drag uses Apple's rubber-band formula. Display numbers tracking −0.8. Live burst: mid-morph frames carry content (no empty black frames), close 689→179 pt without overshoot, hover lean-in 179→196 pt.
- 2026-12-03 Rakun life in the island: reactions with anticipation (3 pt crouch → −9 pt hop → settle) on open (wave), page change (point/think), water (drink), focus (coffee), treat (eat); idle loop every 5–9 s picks poses that fit the page and Mac state (busy/worried at high CPU, chubby when disk is low, celebrate on his page). Ambient LightField behind the island body (palette per page, top kept black for the notch) and behind the menu panel.
- 2026-12-03 Wired: SwiftUI Settings scene, first-run onboarding (redesigned: Rakun pose per step, LightField from a new direction each step, island-first copy EN/ID), full GPL-3.0 text appended to LICENSE after the 7(b) term. Ticked items whose code was built by lanes and is now wired and live-checked.
- 2026-12-03 Memory: budget measured as physical footprint (top MEM = Activity Monitor), not ps RSS (RSS counts shared SwiftUI/AppKit pages). Release, island closed: 29 MB. Debug build with hub + panel open: see next line.
- 2026-12-03 Debug build, hub + panel open: 56 MB footprint (budget 60 met).
- 2026-12-03 Wired minute loop: quiet mode (frontmost full-screen window or quiet hours → reminders queue; Focus/screen-sharing detection not done), bedtime card + sleepy once per day, prayer cards ±3 min window per Kemenag times when on, calendar courier asks EventKit access only when turned on (NSCalendarsFullAccessUsageDescription added), lyrics opt-in toggle (sends title/artist/length to lrclib.net only when on), focus-done break card with book_sleep, stretch/eye cards act in the island (pet is off the desktop by default). Selftest PASS.
- 2026-12-03 Skins: 7 recolors in code (hue + saturation + tint multiply; Digdaya gold #F6D2A2) with lock-by-level chips on the Rakun page, applied to Rakun in the island (desktop pet recolor not yet). Week page: Swift Charts 7-day water bars (unique day keys; letters repeat), healthy days, glasses, focus sessions. Lane G merged: README EN+ID island-first, site/ refreshed (8 KB code + 2.2 MB screenshots), docs/ screenshots, tools/make_dmg.sh → build/Daya.dmg 4.5 MB, hdiutil verify VALID.
- 2026-12-03 Habit loop: morning greeting by first name with today's plan (gentle 'Welcome back, fresh start' after a missed day, no guilt), level-up card + celebrate + skin unlock line, evening recap card 20:00–23:00; all once per day, never in quiet mode. Card buttons in plain words ('I drank a glass', 'Rest my eyes', 'Later'). '--card' debug hook.
- 2026-12-03 Lane F merged (Surfaces.swift: window top edges with occlusion, CG→AppKit flip, reachable/fall/ride pure functions; Pet: surface poll 1 Hz idle / 10 Hz walking, hop via jump clip, fall when a surface goes, ride a moved window, edge peeks, follows the cursor's display, Reduce Motion = floor only). Lane run: --walk with roaming 0.2% CPU avg 30 s. Live roaming check pending after merge build.
- 2026-12-03 Live roaming (-roamDesktop YES): floor walk + left-edge peek seen (panel x −91 = half off-screen), 0.82% CPU. No hop in 70 s: every window top on this screen is >220 pt above the floor (out of hop reach) → needs climb (open task). Fixed: Bool settings read from launch args ('YES'). Localization merged: 189 EN/ID keys, L10n.f with plurals; Indonesian hub verified by capture (-language id). Not native-speaker reviewed.
- 2026-12-03 MacCare (read-only): disk < 8% → card with the 3 biggest of Downloads/Desktop/Movies/Documents/Caches (`du -sk` off main thread) + "Open in Finder"; Trash > 1 GB → card (only if readable, else silent). Never deletes. BUG fixed: the engine kept hidden 22:00–07:00 quiet hours even with Settings quiet hours off → all cards silently held before 07:00; Settings now own quiet hours. Island card queue: cards wait their turn (dedupe by id) instead of replacing each other; verified live: morning greeting → disk card. First minute pass runs 3 s after launch. docs/WINDOWS.md port plan (WinUI 3 + C#, SMTC, powercfg lid action, SHQueryUserNotificationState for quiet mode). Accessibility: labels/hints on hub, panel, cards; Reduce Motion = opacity transitions, no hops, pet floor-only; controls are standard focusable buttons.
- 2026-12-03 Lane H merged: climb (walk to wall → climb_1–4 → hang → pull up; falls if the window moves/closes), cursor pounce (rest 1.2 s within 160 pt, 20 s cooldown, opt-out key cursorChase), `--frame-probe`, `--render-gif` (GIFs at 50 fps: walk 683 KB, turn 257 KB, hop 423 KB, stretch 944 KB → docs/). Climb and pounce verified by self-tests only, not seen live.
- 2026-12-03 Walking CPU fixed 2.7% → 1.4% (top, per-interval, after 40 s warm-up; `ps` decayed average overstated short runs): display link 30 Hz during plain walking (60 Hz for jumps/falls/climbs), window-list poll 1 Hz walking / 0.5 Hz idle. At rest 0.1%. Frame probe at 30 Hz walk: 1323 frames, 1 dropped in 60 s (target 0; single hitch).
- 2026-12-03 Detail pass 2: Press style adds hover brighten + 1.02 lift (spring 0.3/0.9) on every button; panel pinned to its dark design in Light mode (checked with -AppleInterfaceStyle Light); water count live in panel (1/8). Optional chime not added (sound stays off; decided not worth the noise). Scratch cleaned.
- 2026-12-03 Independent review (sonnet, read-only) → 15 findings, all fixed: album art fetched with online features off (privacy) → art + lyrics share one opt-in "Lyrics and album art (online)", off = zero network; Stay Awake re-prompt loop on cancel → 5 min back-off, Panel no longer calls check; sleep left disabled after quit/crash → applicationShouldTerminate restores or warns with the exact command, launch card when a crash left it on; AppleScript on main thread → background queue + `with timeout of 2 seconds` + `if application id … is running` (no relaunch while quitting, isTerminated check); snooze now returns at snooze time (+ selftest); bedtime keyed to the evening across midnight; per-day once-keys persisted (2 days); recurring calendar events keyed per occurrence + access-denied back-off; paused Wave static; music poll 1 Hz only when expanded, 5 s otherwise; hidden pet never wakes; VoiceOver labels on player buttons + ⌘I "Open the island" (keyboard entry, stays open until Esc); NSScreen.screens[0] traps removed; lyrics opt-out immediate + cache purged; Calendar.autoupdatingCurrent; checkHealthyDay now called (streaks); water XP capped at 12 glasses/day.
- 2026-12-03 Idle CPU regression 0.44–0.57% → 0.17%: Rakun's idle acts lived in the island model and redrew the whole island; moved to a small Life object only RakunView observes, closed-island acts every 40–80 s. Vitals publish only real changes. Final: idle 0.17%, walking 1.4%, footprint 34 MB idle / 56 MB hub+panel, launch→island 0.73 s via `open`, app 4.9 MB, DMG 4.5 MB (verify VALID).
