# Daya: build brief for the next session

You are continuing **Daya**, a macOS desktop pet (a glass raccoon named Rakun) that walks your screen,
shows your Mac's health through its moods and looks after you (water, stretch, eyes, focus, rest).
It is a portfolio project: the goal is a public GitHub repo and landing page that make a macOS/iOS
recruiter stop and look. Quality of motion and restraint in design matter more than feature count.

Read this file once per session, then work from `PROGRESS.md`.

## 1. Where things are

| What | Path |
|---|---|
| Project (git, nothing committed yet) | `~/Daya` |
| Swift sources | `Sources/Daya/` (`DayaApp`, `Pet`, `Frames`, `Mood`, `SystemMonitor`, `SelfTest`) |
| Build | `./build.sh` (swiftc only, no Xcode; runs `--selftest` first, then `build/Daya.app`) |
| Headless checks | `./build/dev/Daya --selftest`, `./build/dev/Daya --render out.png` |
| App frames | `Assets/frames/*.webp` (96, max 384 px) + `frames.json` (size in pt per frame) |
| Frame packer | `tools/pack_frames.py <masters>` (pupil-based scale calibration; `--sizes-only`, `-v`) |
| Master frames (1024 px, alpha) | `~/Downloads/Rakun Asset Packs/processed/frames/` + `manifest.json` |
| Rig + expression sheets (4x) | `~/Downloads/Rakun Asset Packs/processed/4x/` (side rig, front rig, Expression Kit 1/2) |
| Art pipeline | `tools/slice.py` (XY-cut slicer), `tools/cutout.swift` (Vision background removal) |
| Art prompts | `tools/ART_PROMPTS.md` (STYLE LOCK + every sheet), hero: `~/Ullabyte/mascot/rakun_hero_2048.png` |
| Upscaler | Real-ESRGAN ncnn binary lives in an old session scratchpad; re-download `realesrgan-ncnn-vulkan-20220424-macos.zip` from the xinntao/Real-ESRGAN v0.2.5.0 release into `~/Daya/.tools/` (gitignored) if needed |
| Checklist | `PROGRESS.md` |

## 2. Machine and user constraints

- MacBook Pro 13" M1 (MacBookPro17,1), 8 GB RAM, **no notch**, macOS 26, Command Line Tools only.
- Disk is nearly full (~5 GB free). Keep every intermediate in the session scratchpad and delete it.
  Ship frames as small WebP. Never keep 4x upscales of sliced sheets. Check `df -h /` before big jobs.
- **Never take the cursor or screen.** Test headlessly: `--selftest`, `--render`, `--render-gif`,
  CGWindowList probes, `ps` sampling. Screen capture is not permitted for this process.
- **Git:** commit or push only when the user says so in that message. Before every commit and push, ask
  which account with AskUserQuestion: Startup `git commit-startup` (Monarqilabs) or Personal
  `git commit-personal`. Add the aliases with `git config --local` if missing. No Claude attribution lines.
- Voice: terse. Ask real choices with AskUserQuestion (2–4 options, pros/cons, recommendation first).
- The user judges visuals harshly. Avoid saturated cyan, candy/gummy, kawaii blush, outlines, generic AI look.
  Daya is premium, calm, glassy.
- Keep the Rakun design clear of Marvel's Rocket Raccoon (no suits, weapons, bipedal soldier pose).
  No Apple logos in art.

## 3. What "done tonight" means (gate at ~23:00 WIB)

Must ship tonight, in this order:
1. **Smooth animation** (Phase 1)
2. **Window roaming** (Phase 2)
3. **Wellness + focus**: water + tracker, stretch, 20-20-20 eyes, posture/stand, breathing, pomodoro,
   bedtime wind-down, prayer times (optional, off by default), calendar courier, notification cards, quiet mode
4. **Play + progression**: cursor chase, treats from good habits, XP/streaks/skins → gold Digdaya, daily recap
5. **Raccoon Mac actions**, **settings + onboarding**, open at login, EN/ID
6. **Ship**: public GitHub repo, README (EN + ID), GPL-3.0 with an attribution requirement, a simple,
   exclusive-feeling premium landing page, DMG in Releases

Everything above ships in one run (section 8). Phase 1 quality is never traded for speed: if a clip looks choppy in its GIF, fix it before moving on.

## 4. Budgets (measure, don't guess)

| Metric | Budget | How to measure |
|---|---|---|
| CPU idle / sleeping | < 0.3% | `ps -o %cpu= -p $(pgrep -x Daya)` over 60 s |
| CPU walking | < 1.5% | same, while a walk clip runs (force one with a debug flag) |
| Dropped frames | 0 per 60 s at 60 Hz | display-link timestamp log in DEBUG builds |
| RAM | < 60 MB RSS | `ps -o rss=` |
| App size | < 10 MB | `du -sh build/Daya.app` |
| Launch to pet visible | < 0.5 s | log timestamps |

Record every measurement in the `PROGRESS.md` log. If a change breaks a budget, fix or revert it before moving on.

## 5. How to make the animation actually smooth

The v0.1 pet swaps whole frames at 10 fps on a 30 Hz `Timer` and resizes the panel every tick. It reads
as choppy and costs ~5% CPU. Fix it like a game, not like a slideshow:

1. **One fixed-size transparent panel** (about 2x the largest frame). Move the sprite layer inside it,
   and move the panel only when the pet crosses its edge or changes surface. Mouse hit-testing
   uses the sprite's alpha (override `hitTest`) so clicks pass through transparent areas.
2. **Display-synced clock:** `NSView.displayLink(target:selector:)` (macOS 14+), paused whenever nothing moves.
   Position, springs and crossfades update every display frame. Frame *images* still change at the clip's fps.
3. **Data-driven clips** in `Assets/clips.json`: frames, fps, loop/once, `stride` (pt the body travels per
   cycle, measured from the frames' paw positions), `events` (e.g. footstep, land), and `next`.
   Walking speed = stride × fps / frames, so feet never slide.
4. **Crossfade** 60–80 ms between consecutive frames and between clips (two stacked `CALayer`s,
   opacity ramp). This hides small drawing differences between AI frames.
5. **Springs** (critically damped, `CASpringAnimation` or a tiny Swift spring): squash on land and
   take-off, a slight lean into acceleration, a settle when stopping.
6. **Turn clip** instead of an instant mirror: turn_side → turn_34 → turn_front → mirrored back.
7. **Idle life** with the cut-out rig: blink (eye kit swap), ear twitch, tail sway and breathing as
   separate layers over a base pose. Cut the parts from the rig sheets with `tools/cut_parts.py`
   (alpha components → named parts + pivot points in `rig.json`). Front rig for sitting/idle,
   side rig for standing.
8. **Anticipation and follow-through** (Disney's 12 principles): crouch before a hop, tail lags on stops.
9. **Reduce Motion:** no roaming, fades instead of hops, no squash.
10. **Review loop:** `--render-gif <clip>` writes a 60 fps GIF headlessly. Look at it frame by frame
    before calling a clip done. At the Phase 1 regression gate, send the GIFs (don't wait for a reply).

If a motion needs frames that don't exist (in-betweens, eating, drinking), write the prompt into
`art/REQUESTS.md` using the STYLE LOCK from `tools/ART_PROMPTS.md`, tell the user, and continue with
other tasks (mark the task `[~]`). When images appear in `art/inbox/`, process them: Real-ESRGAN 4x → `tools/slice.py` →
`tools/cutout.swift` → `tools/pack_frames.py`, then delete intermediates.

## 6. Feature notes (decisions already made)

- **Window roaming:** window bounds come from `CGWindowListCopyWindowInfo` with no permission needed;
  only titles need Screen Recording, and we don't need titles. Ignore windows of layer ≠ 0, tiny windows
  and our own panel. Surfaces = top edges of visible windows + the Dock top + screen bottom.
- **Quiet mode:** the frontmost window covers its screen → full screen → pet hides or sleeps in a corner;
  respect a user-set quiet-hours range. No reminders during quiet mode; they queue.
- **Reminders** never use modal alerts. The pet walks to the reminder corner with a card (hold_card /
  run_card); click to log or snooze. Optional `UNUserNotification` fallback when the pet is hidden.
- **Prayer times:** offline calculation (sun position), Kemenag method (Fajr 20°, Isha 18°, +2 min
  ihtiyat), city picked from a bundled list of Indonesian cities, or coordinates typed by hand. Off by default.
- **Calendar courier:** EventKit `requestFullAccessToEvents` only when the user turns it on.
- **XP:** water glass +5, stretch +10, focus session +20, healthy day +30. Levels unlock skins
  (Nebula, Bara, Giok, Mawar, Salju); max level → Digdaya (gold). Skins = recolor of the glass layer in
  code first; generated art only if the recolor looks cheap.
- **Raccoon Mac actions:** read-only. Show sizes, open folders in Finder. Never delete anything automatically.
- **Persistence:** one JSON file in `~/Library/Application Support/Daya/`. No network, no telemetry.
- **Settings:** SwiftUI `Settings` scene, plus a compact panel in the menu bar extra.

## 7. References to learn from (don't copy code or art)

- **Vorssaint** (github.com/vorssaint/vorssaint-utils, ~37k stars): a Swift + SwiftUI/AppKit menu bar
  toolkit built with `build.sh` and Command Line Tools. Lessons: a feature hub that installs/uninstalls
  whole features, permissions asked per feature with warnings for unused ones, Homebrew cask, notarized DMG,
  free + GPL + "no account, no telemetry", a README that leads with a GIF and one-line value.
- **Nusa** (rama2555.github.io/nusa): a Windows notch app that went viral in Indonesia. Lessons: water
  tracking against a daily goal, prayer times with the right local method, widgets at a glance,
  privacy-first copy, free core + one-time Pro, an Indonesian-first voice.
- **Desktop pets:** Shimeji (window climbing and edge physics), Desktop Goose (personality through
  mischief), RunCat (CPU shown through animation speed in the menu bar), eSheep, Neko.
- **Break apps:** Stretchly, Time Out, LookAway (20-20-20): skip/snooze ergonomics, never block work.
- **Apple HIG:** menu bar extras, motion, accessibility (Reduce Motion, VoiceOver).

## 8. Run mode: one run, everything done

The user wants a single run that finishes **every** task in `PROGRESS.md`. Do not stop after a task,
a phase, or a gate. Keep working inside the run until the Definition of Done (section 8.4) passes.
The `/loop` wakeup exists only to resume if the run is interrupted; it is not the pace.

Start it with:

```
/loop Run mode from NEXT-SESSION.md section 8: finish every unchecked task in PROGRESS.md, phase by phase, without stopping, until the Definition of Done passes. Re-read both files first.
```

### 8.1 Work order and parallelism

- **Lane A (main session):** Phase 1 → Phase 2 (animation, roaming: `Pet.swift`, `Frames.swift`, clips, rig).
- **Lane B (builder subagent, sonnet, `isolation: "worktree"`):** Phase 3 + Phase 4 engines in new files
  (`Reminders.swift`, `Wellness*.swift`, `Prayer.swift`, `Calendar.swift`, `Progress.swift` for XP)
  with `--selftest` cases. It must not edit `Pet.swift`; it exposes `PetDirector` calls
  (`pet.deliver(card:)`, `pet.play(clip:)`, `pet.quiet(_:)`) that Lane A wires up.
- **Lane C (builder subagent, sonnet, `isolation: "worktree"`):** Phase 5 settings/onboarding UI and
  Phase 6 files that don't need the finished app: `LICENSE`, `NOTICE`, `ASSETS-LICENSE.md`, README draft
  (EN + ID), `site/` landing page.
- Each subagent gets a self-contained brief: the exact tasks from `PROGRESS.md`, files it owns, the
  acceptance check, "run `./build.sh` and paste the last selftest lines". Merge its worktree branch
  locally (no push) after you verify the check yourself. Then tick its tasks.
- After the lanes merge: wire Lane B into the pet, render the GIFs for the README, finish Phase 6.

### 8.2 Each work unit (a task or a batch of small related tasks)

1. Goal in one line + the external check that proves it.
2. Smallest complete change. New logic gets a `--selftest` case.
3. `./build.sh` must PASS. Run the headless check (render, `--render-gif`, probe).
4. Tick the task(s), one log line with numbers. Delete scratch files.
5. Go straight to the next unit. No summary to the user between units.

### 8.3 Every phase end (regression gate, automatic)

- Full `./build.sh` + selftest, `--render` contact sheet, GIFs of every changed clip.
- Budgets from section 4 measured for 60 s (idle and walking). A breach → fix before the next phase.
- Independent reviewer subagent (sonnet) on the phase diff: correctness, budgets, privacy, accessibility.
  Fix real findings, log the rest.
- Send the GIFs with SendUserFile (status `proactive`) and a 3-line note. **Do not wait for a reply.**
  Feedback that arrives later becomes new tasks at the top of `PROGRESS.md`.

### 8.4 Definition of Done (the run ends only when all pass)

- Every box in `PROGRESS.md` ticked, or marked `[~] blocked: <reason>` (only art waiting in
  `art/REQUESTS.md`, or a user decision below).
- `./build.sh` PASS; selftest covers moods, clips, reminders schedule math, prayer-time math against
  3 known dates/cities, XP rules, quiet-mode logic, window-surface selection.
- All section 4 budgets met and logged.
- README, LICENSE/NOTICE, landing page, and `build/Daya.dmg` exist locally.
- A final report: what shipped, budgets table, what is blocked and why, the exact commands to publish.

### 8.5 The only reasons to pause and ask (use AskUserQuestion, then continue other work)

- Committing or pushing (ask the account first, every time), creating the public repo, publishing Pages
  or a Release: do everything up to that step, then ask once at the end with the full checklist.
- New art: write prompts to `art/REQUESTS.md`, tell the user once, mark the task `[~]`, keep going.
  When files land in `art/inbox/`, process them and untick the `[~]`.
- A permission prompt that needs the user's hands (Accessibility, Calendar).

### 8.6 Subagents

Haiku for search, log triage and running checks; sonnet for builder lanes and reviews; design and
animation feel stay in the main session. Every Agent call passes `model`. Keep each brief self-contained.

## 9. Ship checklist (Phase 6)

- **License:** GPL-3.0-or-later. Add a Section 7(b) additional term in `LICENSE` and a `NOTICE` file:
  modified versions and redistributions must keep "Daya by MonarqiLabs" with a link to the original repo
  in the About window and README. The Rakun artwork and the Daya name are not covered by the GPL:
  all rights reserved, so forks must replace the mascot (say so in `NOTICE` and `ASSETS-LICENSE.md`).
- **README** (EN, with an "Bahasa Indonesia" section): hero GIF, one-line value, feature list with
  small GIFs, privacy ("runs on your Mac, no account, no network"), install, build from source,
  architecture (rig, clips, monitor), budgets table with real numbers, credits.
- **Landing page** in `site/`: static HTML/CSS, no framework, EN/ID toggle, premium and calm (glass,
  white space, one accent). Hero = live looping Rakun (WebP/APNG), feature rows with GIFs, download button.
  Under 300 KB excluding media. Publish on GitHub Pages only after the user approves (section 8.5).
- **DMG:** `hdiutil create`, ad-hoc signed (no Developer ID yet), GitHub Release with notes explaining
  the first-open Gatekeeper step. Homebrew cask, notarization and Sparkle stay in the backlog.

## 10. Backlog (not tonight; offer when the core is done)

Indonesian seasonal outfits (Lebaran, 17 Agustus), Mac health actions beyond read-only, multi-monitor
roaming + global hotkeys, multiple pets playing together, Homebrew cask + Sparkle + notarization,
Shortcuts/App Intents ("log water"), WidgetKit widget with today's progress, weather reactions (needs
network: opt-in), music dancing via the Music app, notch mode for notched Macs.
