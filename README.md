# Daya

A glass raccoon lives at the top of your screen and looks after you and your Mac.

![Rakun in the island](docs/island.png)

## What it does

- **Island.** Rakun lives in a Dynamic-Island-style island at the top of the screen. It opens into four pages.
  - Today: water, focus timer, one-minute breathing.
  - Music: Spotify and Apple Music, with optional synced lyrics.
  - Mac: CPU, memory, disk, battery.
  - Rakun: level and XP, skins, pet, wave, treat, stretch.
- **Menu bar panel** with glowing glass cards.
- **Stay Awake** with the lid closed. Asks for the macOS admin prompt. Turns off on low battery or heat.
- **Reminders** for water, stretch and posture, 20-20-20 eyes, and bedtime.
- **Prayer times**, optional. Kemenag method, Indonesian cities. Off by default.
- **Calendar courier**, optional.
- **Desktop roaming.** Rakun can walk your desktop. Off by default.

![Hub pages](docs/hub-pages.png)

## Privacy

Daya runs on your Mac. No account. No tracking. The only network call is the lyrics lookup on lrclib.net, and it is opt-in. Permissions are requested only when you turn on the feature that needs them.

![Menu bar panel](docs/panel.png)

## Install

Requires macOS 14 or later.

1. Download `Daya.dmg` from [Releases](https://github.com/monarqilabs/daya/releases/latest). Drag Daya to Applications.
2. The app is ad-hoc signed, not notarized. On first open, right-click Daya and choose Open. Or go to System Settings > Privacy & Security and choose Open Anyway.

## Build from source

Needs the Xcode Command Line Tools only.

```sh
./build.sh
```

This runs the self-test, then produces `build/Daya.app`. To make a disk image, run `tools/make_dmg.sh`.

## How it works

- **LightField.** The glass glow is procedural light. Cards pick up soft colored light from a shared field. No image assets.
- **Spring motion.** Every move in the island runs on one spring system, so shapes morph and settle the same way.
- **clips.json.** `Assets/clips.json` describes each Rakun animation: frames, fps, stride, next clip.
- **Display-link pet loop.** One display-link loop moves Rakun and picks frames. It idles when nothing moves.

## Performance

| Metric | Measured |
|---|---|
| Idle CPU | 0.17% |
| Rakun roaming the desktop | 1.4% CPU, 0–1 late frames per minute |
| Island open | 0.09% |
| Panel open | 4.2% |
| Memory footprint, idle | 34 MB |
| Memory footprint, hub and panel open | 56 MB |
| App size | 4.9 MB (DMG 4.5 MB) |
| Launch to island | 0.7 s |

## License

GPL-3.0-or-later with a Section 7(b) attribution term. See `LICENSE` and `NOTICE`. Rakun art and the Daya name are reserved. See `ASSETS-LICENSE.md`.

## Credits

Daya by [MonarqiLabs](https://github.com/monarqilabs/daya). Synced lyrics from [lrclib.net](https://lrclib.net), opt-in.

## Bahasa Indonesia

Rakun kaca tinggal di atas layarmu dan menjaga kamu dan Mac-mu.

**Fitur.**
- Pulau di atas layar dengan empat halaman: Hari ini (air, fokus, napas satu menit), Musik (Spotify dan Apple Music, lirik sinkron opsional), Mac (CPU, memori, disk, baterai), Rakun (level, skin, main bersama).
- Panel bilah menu dengan kartu kaca bercahaya.
- Stay Awake saat layar ditutup. Mati otomatis saat baterai rendah atau panas.
- Pengingat minum, peregangan dan postur, mata 20-20-20, dan waktu tidur.
- Waktu salat opsional (metode Kemenag, kota Indonesia). Mati secara bawaan.
- Kurir kalender opsional. Rakun berkeliling di desktop, mati secara bawaan.

**Privasi.** Berjalan di Mac-mu. Tanpa akun, tanpa pelacakan. Satu-satunya panggilan jaringan adalah pencarian lirik di lrclib.net, dan itu opsional.

**Pasang.** Butuh macOS 14 atau lebih baru. Unduh `Daya.dmg` dari [Releases](https://github.com/monarqilabs/daya/releases/latest), seret ke Applications. Saat pertama dibuka, klik kanan Daya lalu pilih Buka. Atau buka Pengaturan Sistem > Privasi & Keamanan > Tetap Buka.

**Bangun dari sumber.** Cukup Command Line Tools: `./build.sh`.

**Performa.** CPU diam 0,17%. Rakun berkeliaran 1,4%. Pulau terbuka 0,09%. Panel terbuka 4,2%. Memori 34 MB diam, 56 MB dengan hub dan panel terbuka. Ukuran app 4,9 MB.

**Lisensi.** GPL-3.0-or-later dengan syarat atribusi Bagian 7(b). Seni Rakun dan nama Daya dilindungi, lihat `ASSETS-LICENSE.md`.
