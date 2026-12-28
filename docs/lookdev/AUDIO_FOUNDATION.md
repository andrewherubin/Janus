# WW1 Realistic Audio Foundation (Phase 1)

**Status:** Phase 1 foundation implemented on `audio/ww1-foundation` (merged
into `audio/runtime-integration`, based on `main` `6a1ec96`); the standalone
production runtime module is documented in
[`WW1_AUDIO_RUNTIME.md`](../design/WW1_AUDIO_RUNTIME.md). Committed: 213
converted CC0 audio assets (205 mono WAV one-shots + 8 stereo OGG beds,
25.38 MB), manifest/validator/sourcing/build tooling, an isolated Godot 4.8
audio probe, and the additive `WW1AudioRuntime` / `WW1AudioRules` modules. The
canonical manifest now lives inside the game assets at
`game/assets/ww1/audio/ww1_audio_manifest.json` (single copy; `tools/` keeps
the validator/build/analyzer tooling). **Manual listening QA has not been
performed** (all assets are `qa_status: pending-listening`); no gameplay,
mission, menu or era-switch `AudioManager` integration has been done yet.
Existing WW2 audio assets, `AudioManager` and tests are untouched.

Gate 0 context honoured: grounded realistic WW1 Western Front, British/German
both supported by the shared layer catalog, combat-only first slice (gas/mask
sounds deferred), `$0` free local tools only, no new runtime dependencies.
No synthetic tones/placeholders were generated.

## Tooling & Environment

| Tool | Version / path | Committed? |
|---|---|---|
| Godot | 4.8.stable (`C:\Users\Andrew\Documents\Godot_v4.8-stable_win64_console.exe`) | No |
| Python | 3.13.9 | No (stdlib only scripts) |
| ffmpeg / ffprobe | 9.1-essentials_build, gyan.dev `ffmpeg-release-essentials.zip` (`C:\Users\Andrew\.cache\janus-tools\ffmpeg\ffmpeg-9.1-essentials_build\bin\`) | No (dev-only, cached) |
| Freesound raw preview cache | `C:\Users\Andrew\.cache\janus-tools\freesound-raw\` | No |
| Temp work/renders/reports | `C:\Users\Andrew\AppData\Local\Temp\opencode\lookdev-shots\audio\` | No |

The ffmpeg build string is recorded in
`game/assets/ww1/audio/ww1_audio_manifest.json` (`tooling.ffmpeg`). Raw
Freesound preview MP3s, decoded intermediates, temp
probe reports and loop decodes stay outside the repository.

## Committed Artifacts & Scope

- `game/assets/ww1/audio/` - 205 WAV one-shots + 8 OGG beds (213 files,
  26,611,769 bytes = 25.38 MiB, 819.4 s total).
- `tools/ww1_audio/`:
  - `audio_spec.py` - shared format, bus, class-loudness and licensing spec.
  - `bus_layout.py` - canonical 17-bus graph/effects + Area3D zone mapping.
  - `source_requests.json` - 104 requested Freesound sounds with intended use.
  - `sources.json` - verified CC0 provenance lock (104 sources, page-verified
    timestamp, preview URL, SHA-256, license URL).
  - `source_freesound.py` - dev-only CC0 page verification + preview download
    helper (raw MP3s cached outside repo).
  - `recipe_ww1_p0.py` - event/variant/filter/loudness recipe for the P0 pack.
  - `build_audio.py` - dev-only ffmpeg conversion/normalisation/manifest writer.
  - `game/assets/ww1/audio/ww1_audio_manifest.json` - canonical runtime-facing
    event catalog + per-asset metadata, provenance, bus graph and reverb-zone
    mapping (491 KB). `tools/ww1_audio/audio_manifest.json` no longer exists.
  - `validate_audio_manifest.py` - stdlib validator for the canonical manifest
    (PASS/FAIL gate; validates zones/event fields and ignores the manifest
    file itself in the unmanifested-file scan).
  - `analyze_ww1_audio.py` - stdlib analyzer runner comparing WW1 vs legacy.
- `lookdev/audio_probe/` - isolated Godot 4.8 project (`project.godot`,
  `audio_probe.tscn`, `audio_probe.gd`, `audio_probe_math.gd`, `audio_pool.gd`).
- `game/tests/unit/tools/test_ww1_audio_manifest.py` - 9 unit tests (validator
  positive/negative fixtures, committed manifest/source checks, canonical
  manifest path/zones/event schema checks, CLI).
- `docs/lookdev/AUDIO_FOUNDATION.md` - this report.

No existing WW2 audio assets, `AudioManager`, audio rules, runtime scenes or
WW2 tests were modified.

## Sourcing, Licensing & Provenance

**Policy enforced:** only CC0-1.0 (or Public Domain/Original-CC0 allowlist in
`audio_spec.py`) is accepted; CC-BY/NC are rejected by the validator, and
banned markers (BBC/RemArc, Sonniss/GDC, archive.org, deleted-user pages) are
rejected. Every source page was fetched and required the Freesound
`creativecommons.org/publicdomain/zero/1.0/` license link and "Creative Commons
0" label before download. `sources.json` holds 104 verified CC0 sources
(page-verified 2026-12-27T20:53Z-21:12Z), all from Freesound; 98 are used by
the committed assets (all 213 provenance records are `CC0-1.0`,
`license_cc0_verified: true`). Six extra verified sources were downloaded but
remain unused in this pass (`fs_320788`, `fs_363092`, `fs_454373`, `fs_459981`,
`fs_486027`, `fs_488082`).

**Important sourcing limitation:** downloads are Freesound **public HQ preview
MP3s** (no account/API token used), i.e. lossy transcoded versions of the CC0
recordings, not original lossless uploads. This is recorded per source
(`preview_format: mp3_hq`) and per asset provenance; raw MP3 SHA-256 hashes
and preview URLs are recorded. Phase 2 should re-download originals with a
free Freesound account/API token where available and rebuild the same recipe.

Every asset record carries: `source_id`, `freesound_id`, `title`, `source_url`
(`https://freesound.org/people/<uploader>/sounds/<id>/`), `author` (uploader),
`license`, `license_url`, `license_cc0_verified`, `license_verified_utc`,
`original_sha256`, `original_filename`, `original_preview_url`,
`original_preview_format`, `origin`, and the full `edit_chain`. No external
file is committed without a provenance record; no attribution is legally
required for CC0 but provenance is mandatory by project policy.

## Sourced Catalog (P0 starter pack)

Catalog totals: **65 events, 213 assets, 819.4 s, 25.38 MiB** - inside the
25-35 MB P0 target and well under the 60 MB budget. One-shots: 48 kHz, 16-bit
PCM mono WAV, duration 0.08-3.93 s (mean 0.83 s). Beds: 48 kHz stereo OGG
Vorbis q5, 72-88 s. Loudness/true-peak measured with ffmpeg `ebur128`;
max true peak across all assets is **-1.0 dBTP** (class-specific caps -1 dBTP,
or -3 dBTP for footsteps/UI/detail).

| Category | Events | Assets | MiB | Duration s | LUFS range | Max TP |
|---|---:|---:|---:|---:|---|---:|
| `ambience_bed` | 8 | 8 | 9.85 | 650.0 | -26.6 .. -25.9 | -1.1 |
| `artillery` | 2 | 8 | 1.48 | 16.2 | -18.3 .. -12.3 | -1.1 |
| `detail_emitter` | 4 | 14 | 0.94 | 10.3 | -27.0 .. -23.9 | -3.2 |
| `explosion` | 4 | 17 | 3.47 | 37.9 | -23.7 .. -12.1 | -1.1 |
| `footstep` | 5 | 25 | 0.33 | 3.6 | -25.4 .. -23.9 | -3.1 |
| `gear` | 2 | 6 | 0.18 | 1.9 | -23.7 .. -20.0 | -1.0 |
| `impact` | 6 | 20 | 0.64 | 7.0 | -24.0 .. -18.2 | -1.0 |
| `mechanical_foley` | 11 | 32 | 0.71 | 7.8 | -24.0 .. -19.9 | -1.0 |
| `ui_foley` | 6 | 21 | 0.56 | 6.1 | -28.0 .. -25.9 | -3.0 |
| `weapon_melee` | 3 | 10 | 0.37 | 4.0 | -23.5 .. -20.0 | -1.0 |
| `weapon_mg` | 4 | 16 | 2.13 | 23.3 | -20.0 .. -13.2 | -1.1 |
| `weapon_pistol` | 2 | 8 | 0.31 | 3.4 | -20.2 .. -15.2 | -1.1 |
| `weapon_rifle` | 8 | 28 | 4.38 | 47.9 | -21.5 .. -14.0 | -1.0 |

### Events delivered

- **Bolt rifles (SMLE, Gewehr 98):** `fire.close` 6 variants (-14 LUFS),
  `fire.mid` 3, `fire.far` 3 (-20 LUFS, `SFX.DistantBattle`), `fire.tail` 2,
  `bolt.cycle` 4, `clip.insert` 3, `dry_fire` 2 each. Recorded CC0 bases
  include `gun lee enfield 303 rifle fire shot.wav` (kyles, ID 450854) plus
  CC0 centerfire rifle shots; Gewehr 98 identity is a deeper EQ/low-mid shape
  on recorded bases (see gaps).
- **Pistol (Webley/Luger shared base):** `fire.close` 6, `fire.far` 2,
  `handling.cock` 3, `handling.reload` 3, `dry_fire` 2 from recorded CC0
  pistol/revolver shots and manipulation foley (Nox_Sound revolver shots,
  LeMudCrab pistol shot, etc.).
- **Machine guns (Lewis/MG08 shared base):** `fire.burst` 6, `fire.shot` 5,
  `fire.far` 3, `tail` 2, `handling.feed` 3, `handling.bolt` 3 from recorded
  CC0 machine-gun bursts, blanks shoot, and gun-handling foley.
- **Grenades / explosions / artillery:** `explosion.grenade.near` 6 (-12
  LUFS), `explosion.grenade.far` 4 (-18), `explosion.grenade.tail` 3,
  `explosion.debris` 4, `artillery.gun.near` 4, `artillery.distant.boom` 4
  from recorded explosions, grenade/cannon shots, artillery fire and distant
  explosions/debris.
- **Footsteps (5 surfaces x 5 variants):** `footstep.mud.walk`,
  `footstep.duckboard.walk`, `footstep.gravel.walk`, `footstep.rubble.walk`,
  `footstep.water.walk` at -24 LUFS, plus `gear.rattle.sprint` 3 and
  `gear.leather.creak` 3.
- **Impacts/whiz:** `impact.whiz.crack` 4 (real bullet fly-by assets),
  `impact.ricochet` 4, `impact.mud` 4, `impact.wood` 1, `impact.metal` 3,
  `impact.water` 4.
- **Bayonet/melee:** `melee.bayonet.swish` 4, `melee.bayonet.stab` 4,
  `melee.scabbard.rattle` 2.
- **Ambience beds (stereo OGG, 2 s seam-matched crossfade loops):**

| Event | File | Duration | Size | LUFS | True peak | Source |
|---|---|---:|---:|---:|---:|---|
| `ambience.wind_open` | `ambience/wind_open_field.ogg` | 84.0 s | 998 KB | -26.2 | -7.2 | fs_553733 (stereo) |
| `ambience.wind_trench` | `ambience/wind_trench.ogg` | 72.0 s | 819 KB | -25.9 | -1.4 | fs_861757 (stereo) |
| `ambience.rain` | `ambience/rain.ogg` | 88.0 s | 1,515 KB | -26.1 | -2.7 | fs_856405 (stereo) |
| `ambience.distant_rumble` | `ambience/distant_rumble.ogg` | 88.0 s | 1,256 KB | -26.1 | -12.5 | fs_823852 (stereo) |
| `ambience.drip` | `ambience/drip.ogg` | 78.0 s | 1,519 KB | -26.2 | -8.7 | fs_459983 (stereo, 44.1k->48k) |
| `ambience.rats_flies` | `ambience/rats_flies.ogg` | 78.0 s | 1,384 KB | -26.2 | -1.1 | fs_567732 (stereo) |
| `ambience.fire_crackle` | `ambience/fire_crackle.ogg` | 82.0 s | 1,799 KB | -26.6 | -1.4 | fs_182368 (stereo) |
| `ambience.distant_battle` | `ambience/distant_battle.ogg` | 80.0 s | 799 KB | -26.1 | -8.3 | fs_675609 (mono source -> dual-mono stereo OGG) |

- **3D detail emitters:** `detail.drip` 4, `detail.wood_creak` 4,
  `detail.rat` 3, `detail.field_telephone` 3.
- **UI foley (no tones):** `ui.paper.rustle` 4, `ui.wood.click` 4,
  `ui.metal.click` 3, `ui.leather.pouch` 3, `ui.typewriter.key` 4,
  `ui.field_telephone` 3 at -26 LUFS (-28..-24 window, -3 dBTP cap).
- **Music:** deferred intentionally per `REALISTIC_AUDIO.md` (menu/briefing
  restrained music is a later pass).

## Conversion Pipeline

Dev-only; raw downloads stay in cache and intermediates in temp. Commands
(recorded in `tools/ww1_audio/build_audio.py`):

```powershell
# 1. Verify CC0 pages + download HQ preview MP3s to external cache (dev only)
python tools/ww1_audio/source_freesound.py `
  --requests tools/ww1_audio/source_requests.json `
  --out tools/ww1_audio/sources.json `
  --cache-dir C:\Users\Andrew\.cache\janus-tools\freesound-raw --delay 1.2

# 2. Convert/normalise committed assets + regenerate manifest
python tools/ww1_audio/build_audio.py `
  --ffmpeg C:\Users\Andrew\.cache\janus-tools\ffmpeg\ffmpeg-9.1-essentials_build\bin\ffmpeg.exe `
  --ffprobe C:\Users\Andrew\.cache\janus-tools\ffmpeg\ffmpeg-9.1-essentials_build\bin\ffprobe.exe `
  --cache-dir C:\Users\Andrew\.cache\janus-tools\freesound-raw `
  --work-dir C:\Users\Andrew\AppData\Local\Temp\opencode\lookdev-shots\audio\work `
  --clean-assets
```

Per-asset steps (`build_audio.py`):
1. Source preview MP3 -> 48 kHz mono PCM WAV decode (`ffmpeg -ar 48000 -ac 1
   -c:a pcm_s16le`).
2. Extraction: full/window slice with silence trim (-45/-50 dB) or automatic
   10 ms-RMS segment detection on multi-event recordings (shots, footsteps,
   mechanical phases) with pre-roll/tail padding.
3. Filters per recipe (high-pass 30-120 Hz, low-pass/EQ for mid/far layers,
   short diffusion delay for tail layers).
4. 3 ms fade-in / 18 ms fade-out.
5. Loudness: ffmpeg `ebur128=peak=true` measurement (0.5 s zero-pad so clips
   shorter than 400 ms have a valid integrated window); linear gain to class
   target; if predicted/actual true peak exceeds class cap, `alimiter`
   (attack 1 ms, release 10 ms, lookahead, margin below cap) is engaged and
   gain re-iterated until LUFS and true peak are both inside the class
   window; final metrics are re-measured and stored. Shots are not
   peak-normalised to full scale.
6. Encode WAV 48 kHz 16-bit mono (`-c:a pcm_s16le`).
7. Beds: stereo 48 kHz decode -> seam-matched loop build (main section +
   equal-power crossfade of tail into head over 2 s) -> filters -> ebur128
   gain/limiter normalise to -26 LUFS -> `libvorbis -q:a 5` stereo; measured
   after encoding and re-adjusted if needed.
8. Manifest writer computes SHA-256/bytes/duration/provenance/edit_chain per
   asset and writes `game/assets/ww1/audio/ww1_audio_manifest.json` (tool
   versions and source-format caveat included).

`EBU/ITU class targets` (canonical in `audio_spec.py` and in manifest
`class_targets`): weapon close -14 (-16..-12), far/tail -20, explosion
near/far/tail -12/-18/-20, mechanical foley -20 (-24..-18), footsteps walk
-24 (-26..-22), impacts -22, whiz/crack -18, UI foley -26 (-28..-24),
ambience bed -26 (-28..-24), detail emitter -24 (-27..-22).

## Manifest Schema & Validator

`ww1_audio_manifest.json` top-level: `schema`
(`janus-ww1-audio-manifest-v1`), `era`, `generated_utc`, `tooling`, `format`,
`budgets`, `buses` (17 buses with parent/volume/effects params), `zones`
(`open`/`trench`/`dugout`/`ruins` reverb sends and dry bus), `class_targets`,
`events` (65) and `assets` (213 keyed by relative path).

- Event fields: `event_id`, `category`, `priority` (P0), `status`, `bus`,
  `layer`, `kind` (`one_shot`/`bed`), `variants`, `bus_volume_db`,
  `lufs_target`, `priority_score`, `max_distance_m`, `unit_size_m`,
  `occlusion_policy` (`none`/`raycast`), `concurrency_cap`,
  `random_pitch_pct`, `random_volume_db`, `loop`, `notes`.
- Asset fields: `path`, `event_id`, `class`, `kind`, `duration_s`, `bytes`,
  `sha256`, `sample_rate_hz`, `channels`, `bit_depth`, `integrated_lufs`,
  `true_peak_dbtp`, `loudness_target_lufs`, `loudness_tolerance_lu`,
  `layer_role`, `qa_status`, `provenance`.

`python tools/ww1_audio/validate_audio_manifest.py` (stdlib only) validates:
schema/era/format/budget/class-target definitions; required bus graph; event
fields/uniqueness/bus references/variant references/orphan assets; WAV header
is 48 kHz 16-bit mono for one-shots, durations, bytes, SHA-256, non-silence,
and a zero-crossing/crest heuristic that rejects pure synthetic sine
placeholders; OGG Vorbis header + sample rate/channels + granule duration
60-120 s for beds; loudness windows and true-peak ceilings; allowed license +
provenance completeness + banned source markers; unmanifested files in
`game/assets/ww1/audio/`; total size <= 60 MB (warns when outside the 25-35 MB
P0 target). Current output:

```
PASS ww1 audio manifest: 65 events, 205 one-shots, 8 beds, 819.4s, 25.38 MB, sources=98, licenses={'CC0-1.0': 213}
```

Tests: `python -m pytest game/tests/unit/tools/test_ww1_audio_manifest.py -q`
-> 9 passed (positive fixture + wrong-format/missing/unmanifested, bad-license/
banned-source/synthetic-tone, loudness/true-peak/short-bed rejections,
committed manifest coverage, canonical single manifest path + zones/event
schema, sources lock CC0 verification, CLI).

## Godot 4.8 Audio Probe (`lookdev/audio_probe/`)

Isolated Godot project (own `project.godot`, mix rate 48000, no game
autoloads). The probe reads
`game/assets/ww1/audio/ww1_audio_manifest.json`, builds the
bus graph from manifest `buses`, loads every committed asset at runtime via
`AudioStreamWAV.load_from_file` / `AudioStreamOggVorbis.load_from_file`
(no `.import` artifacts), and runs bounded checks.

Architecture verified by the probe:

- **Bus graph (17 buses):** `Master` with `AudioEffectHardLimiter`
  (`ceiling_db=-1.0`, `release=0.1`); `Music`, `UI`, `Ambient`, `SFX` and
  sub-buses `SFX.Weapons`, `SFX.Explosions`, `SFX.Foley`, `SFX.Impacts` with
  `AudioEffectCompressor`; `SFX.DistantBattle` with LPF 1800 Hz + HPF 30 Hz;
  `Occluded` with `AudioEffectLowPassFilter` 1100 Hz and -8 dB bus trim;
  `Ambient.Beds`/`Ambient.Emitters`; `World`; three wet-only reverb returns
  `Reverb_Trench` (room 0.34, damping 0.75, predelay 20 ms, dry 0, wet 1),
  `Reverb_Dugout` (0.52/0.80/28 ms), `Reverb_Ruins` (0.82/0.70/18 ms) with
  HPF+LPF shaping. Every manifest bus/effect/param read back equal.
- **Pools:** pre-created 24 `AudioStreamPlayer` + 64 `AudioStreamPlayer3D`
  nodes; priority score = base * (1 - dist/max_distance); stealing evicts the
  lowest-priority non-critical voice; per-event concurrency cap enforced;
  total active streams capped at 80; far emitters beyond `max_distance` are
  rejected and `stop_far_emitters` stops active loops when the listener moves
  out of range; 3D players use inverse-distance attenuation, `max_db=0`,
  `panning_strength=1`, distance low-pass filter, `area_mask=2`.
- **Distance tiers:** near <35 m, mid <150 m, far <800 m, beyond -> bed merge
  / stop; far event test at 700 m max_distance rejects 900 m.
- **Area3D reverb zones:** `Zone_trench`, `Zone_dugout`, `Zone_ruins` on layer
  2 with `reverb_bus_enabled=true`, matching `Reverb_*` send, amount
  0.55/0.8/0.7, `audio_bus_override=true`, `audio_bus_name="World"`; physics
  overlap confirmed the listener body inside the trench zone.
- **Occlusion:** wall `StaticBody3D` blocks the listener->emitter raycast
  (`intersect_ray` hit) and an open ray misses; occluded emitter is routed to
  the `Occluded` low-pass bus; raycast rate limiter grants at most 40/s.
- **Trajectory whiz/crack vs delayed boom:** pure math verified 300 m boom
  delay 0.8746 s, closest-approach geometry at 600 m/s (t=0.2 s, 3 m pass);
  runtime 60 m scenario played real whiz/crack asset first, awaited 0.1749 s
  timer (engine elapsed 0.15-0.167 s, wall 0.187 s windowed), then played
  delayed boom before crack voice expired.
- **Surface footsteps:** all 5 surfaces resolve, 25 variants load, 3D playback
  works at 2.5 m; fallback map maps material ids to mud/duckboard/gravel/
  rubble/water.
- **Beds/detail:** 8 OGG beds load, 72-88 s, loop flag true, first 5 played on
  `Ambient.Beds`; 4 detail emitter events present.
- **Peak meters / limiter:** headless Dummy driver reports silence
  (-200 dB) as expected (no mixing), while the bounded windowed WASAPI run
  reported Master peak `-20.43 dB` L/R after a stress burst of 70 3D + 20 2D
  voices, within the -1 dBTP ceiling; Master hard limiter read back at
  `-1.0 dB`. No clipping/overrun errors in either run.

Probe result: **30/30 checks PASS** in both headless and windowed runs.
Reports/logs (temp, not committed):
`C:\Users\Andrew\AppData\Local\Temp\opencode\lookdev-shots\audio\probe_report.json`,
`probe_report_windowed.json`, `probe_run.log`, `probe_run_windowed.log`.

Run commands:

```powershell
# Headless structural probe (bounded safety quit)
& 'C:\Users\Andrew\Documents\Godot_v4.8-stable_win64_console.exe' --headless `
  --path 'D:\Users\Andrew\Documents\Janus\.worktrees\audio-foundation\lookdev\audio_probe' `
  --quit-after 2400 -- --report='C:/Users/Andrew/AppData/Local/Temp/opencode/lookdev-shots/audio/probe_report.json'

# Bounded real audio-driver run (WASAPI; opens/closes a small window)
& 'C:\Users\Andrew\Documents\Godot_v4.8-stable_win64_console.exe' `
  --path 'D:\Users\Andrew\Documents\Janus\.worktrees\audio-foundation\lookdev\audio_probe' `
  --quit-after 1200 -- --report='C:/Users/Andrew/AppData/Local/Temp/opencode/lookdev-shots/audio/probe_report_windowed.json'
```

This probe validates nodes/buses/params/API behavior and meters; it is **not**
manual listening QA and cannot prove subjective realism or directional
listening quality.

## Analysis: Legacy WW2 Synthetic vs WW1 Foundation

Command (stdlib analyzer `tools/audio_spike_analysis.py` via
`tools/ww1_audio/analyze_ww1_audio.py`; OGG beds decoded to temp WAV with
ffmpeg):

```powershell
python tools/ww1_audio/analyze_ww1_audio.py `
  --ffmpeg C:\Users\Andrew\.cache\janus-tools\ffmpeg\ffmpeg-9.1-essentials_build\bin\ffmpeg.exe `
  --work-dir C:\Users\Andrew\AppData\Local\Temp\opencode\lookdev-shots\audio\analysis_beds `
  --json-out C:\Users\Andrew\AppData\Local\Temp\opencode\lookdev-shots\audio\analysis_ww1.json
```

Baseline (`python tools/audio_spike_analysis.py` on `game/assets/audio`): 52
files, 3.68 MiB, 87.39 s, all mono 22,050 Hz; 7 one-file weapon shots mean
0.357 s with **0.3% of energy after 250 ms**; UI/cues mean tonal peak **68.8
dB** (max 105.2) with 0.09% energy >6 kHz; ambient 10 mono files mean 4.49 s.

New WW1 set (from `analysis_ww1.json`):

| Metric | Legacy WW2 | WW1 foundation |
|---|---:|---:|
| Sample rate | 22,050 Hz | 48,000 Hz (213/213) |
| Files / total audio | 52 / 87.39 s | 213 / 819.4 s |
| Size | 3.68 MiB | 25.38 MiB |
| Weapon fire tail energy after 250 ms (mean) | 0.3% | 33.69% (after 500 ms: 19.89%) |
| Weapon fire mean clip duration | 0.357 s | 1.43 s (52 fire assets) |
| UI/cue mean tonal peak vs median bin | 68.8 dB (max 105.2) | 33.1 dB (UI foley) |
| UI energy >6 kHz (air band) | 0.09% | 20.07% |
| Ambient beds | 10 mono, mean 4.49 s | 8 stereo OGG, 72-88 s |
| Bed loop seam delta (analyzer sample delta) | n/a (short mono loops) | mean 0.0081, max 0.0236 |
| Max true peak (ffmpeg) | -0.54 dBFS peak-normalised | -1.0 dBTP |

Other group metrics (mean analyzer values): weapon_fire tonal peak 48.3 dB
(broadband recorded spectra with low-mid peaks; not tonal placeholders),
explosion/artillery tail>250 ms 62.6%, impacts/whiz centroid 3.1 kHz,
mechanical/handling air>6k 35.9%. Full per-group output is in
`analysis_summary.txt` (temp); JSON kept temp only. The approx LUFS columns
are analyzer estimates, while committed asset loudness uses ffmpeg ebur128
per class.

## Honest Gaps / Not Done Yet

- **Manual listening QA pending** for every asset (all 213 `qa_status:
  pending-listening`). No headphones/speakers/2-PC LAN listening pass was
  possible; no claim of "sounds good" is made. Loop seams were checked by
  crossfade construction and analyzer seam delta, not by ear.
- **Source fidelity:** public Freesound HQ preview MP3s (lossy) were used;
  original lossless uploads were not fetched. Replace via free account/API
  token and rebuild is a Phase 2 improvement.
- **Weapon specificity:** no authentic SMLE/Gewehr 98 bolt-clip or Lewis/
  MG08/Chauchat model-specific CC0 recordings were found/used. SMLE has a
  genuine Lee-Enfield .303 shot base (450854); other close/core layers use
  close CC0 bolt-rifle/pistol/MG bases, EQ shaping and recorded handling
  foley. Bolt/clip events come from recorded Mosin bolt-action cycle and
  generic bolt-rifle reload foley, not period-specific clips. Far/tail layers
  are processed from recorded shots (low-pass + diffusion delay), not separate
  distance recordings (except `artillery.distant.boom` / distant beds).
- **Grenade specifics:** no pin-pull/spoon/fuse foley for Mills No.5 or
  Stielhandgranate M1917; `explosion.debris` uses recorded dirt/debris but is
  generic. No incoming shell whistle/Zeppelin/flare one-shot yet.
- **Wood impact** has only one recorded variant; more material variants
  planned.
- **Gas/mask sounds** deliberately absent (Gate 0 deferred gas from first
  slice). **Music stems** deliberately absent (deferred P0).
- **Mono-source bed:** `ambience.distant_battle` source was mono and is
  encoded as dual-mono stereo OGG; other 7 beds come from stereo sources.
- **Runtime integration:** the standalone production modules
  `game/src/app/ww1_audio_runtime.gd` (`WW1AudioRuntime`) and
  `game/src/rules/ww1_audio_rules.gd` (`WW1AudioRules`) exist with headless
  tests (`tests/unit/ww1_audio_runtime_test.gd`) and are documented in
  [`docs/design/WW1_AUDIO_RUNTIME.md`](../design/WW1_AUDIO_RUNTIME.md). They
  are **not** wired into gameplay, loading, menus, era switch or the WW2
  `AudioManager`; no gameplay event hooks or network audio replication exist.
  Existing WW2 audio/tests remain as-is; do not describe WW1 audio as wired
  into gameplay yet.
- **Loudness windows:** true-peak constraints cause some gunshot/mechanical
  assets to land near the quieter edge of their class window (e.g., weapon
  close -15 to -16 LUFS, mechanical -24..-20); validated within spec but
  worth listening/retuning in QA.

## Next Steps (Phase 2)

1. **Listening QA pass** (headphones + speakers + 2-PC LAN) on all 213 assets
   and the probe; mark `qa_status` approved/rejected with notes; fix any
   clicks/seams/clipping found.
2. Replace preview MP3 workflow with original Freesound CC0 downloads where
   available; source period-specific weapon/melee/grenade foley (or record
   original CC0 foley); add incoming-shell whistle, Mills/Stielhandgranate
   pin/spoon foley, more wood/stone impacts, Lewis/MG08/Chauchat mechanical
   identity layers, gas/mask sounds when gas enters scope.
3. Port/integrate the standalone `WW1AudioRuntime`/`WW1AudioRules` module
   (bus graph, pools/priorities/LOD, occlusion, reverb zones, deterministic
   event payloads, client-side trajectory crack/boom scheduling) into the
   future WW1 era switch and mission/menu hooks; keep the WW2 runtime
   untouched until that switch lands.
4. Wire the validator/manifest checks into the WW1 verify workflow when the
   WW1 runtime lands; add Godot-side loading/test coverage for the WW1
   catalog (and OGG trees in the loading plan).
5. Design and source restrained CC0/PD music stems (60-120 s stereo OGG) for
   menu/briefing/results only, ducked under combat.
