# Daya on Windows: port plan

Mac ships first. This is the plan for Windows 11 (22H2+), written so the Mac code stays the source of truth.

## What carries over unchanged

| Piece | Why it ports |
|---|---|
| Art: `Assets/frames/*.webp`, `frames.json`, `clips.json` | Plain data. Same clips, strides, offsets, events. |
| Engines: reminders, water, pomodoro, breathing, prayer (Kemenag), calendar card rule, XP/levels/skins | Pure logic with self-tests. Port line by line, keep the same test cases as golden data. |
| Strings: 189 EN/ID keys | Export `Strings.swift` table to JSON; both apps read the same file. |
| Motion system | Springs are math. Keep the same response/damping values (`Theme.Motion`). |
| Light: `LightField` | CPU-generated image per card size. Same algorithm, same palettes; output cached PNGs. |

## Stack

**WinUI 3 (Windows App SDK) + C#**, one process, no Electron. Reasons: real acrylic/mica materials, per-pixel transparent windows, composition animations with springs (`SpringVector3NaturalMotionAnimation`), small footprint. Tauri is the fallback if a web UI is preferred, at the cost of memory.

## Platform mapping

| Mac | Windows |
|---|---|
| Island at the notch (`NSPanel`, level statusBar) | Borderless, topmost, layered window at top-center; click-through outside the shape via `WM_NCHITTEST` returning `HTTRANSPARENT`. No notch: always the floating pill (Nusa proves the pattern). |
| Menu bar extra + panel | Tray icon (`Shell_NotifyIcon`) opening a flyout with the same cards. |
| `CADisplayLink` pet loop | `CompositionTarget.Rendering`, paused when still. |
| `CGWindowListCopyWindowInfo` surfaces | `EnumWindows` + `DwmGetWindowAttribute(DWMWA_EXTENDED_FRAME_BOUNDS)`; skip cloaked windows (`DWMWA_CLOAKED`) and tool windows. |
| Now playing (AppleScript Spotify/Music) | `GlobalSystemMediaTransportControlsSessionManager` (SMTC): title, artist, timeline, controls for every player. Better than the Mac path. |
| Lyrics (LRCLIB, opt-in) | Same request, same cache format. |
| Stay Awake (`pmset disablesleep`) | `powercfg /setacvalueindex SCHEME_CURRENT SUB_BUTTONS LIDACTION 0` (+ DC) via an elevated helper (UAC prompt), restore on quit; `SetThreadExecutionState(ES_SYSTEM_REQUIRED)` while on. |
| EventKit calendar | Windows Calendar via `AppointmentStore` (opt-in). |
| Open at login (`SMAppService`) | `StartupTask` (MSIX) or the Run registry key. |
| Full-screen quiet mode | `SHQueryUserNotificationState` (QUNS_BUSY / RUNNING_D3D_FULL_SCREEN / PRESENTATION_MODE) — also covers presentations and Focus Assist. |
| DMG | MSIX + winget manifest; unsigned zip for early testers. |

## Order of work

1. Shared data (art, clips, strings JSON) + engines with the Swift self-test cases as unit tests.
2. Island window + hub pages with springs and LightField.
3. Tray flyout.
4. Desktop pet roaming (optional, off by default like on Mac).
5. SMTC music + lyrics, Stay Awake helper, calendar.
6. Packaging (MSIX, winget).

## Budgets (same as Mac)

Idle CPU < 0.3%, walking < 1.5%, memory < 60 MB working set, launch to island < 0.5 s.
