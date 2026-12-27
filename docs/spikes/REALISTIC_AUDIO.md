# Realistic, Directional Audio Spike: WW1 Battle and Trench Soundscape

**Status:** Time-boxed spike (design + measured diagnosis + feasibility probe). No
production assets downloaded or integrated, no production code changed.
**Branch:** `spike/audio-design` (based on `main` `9d120a9`, 2026-12-27)
**Scope:** why the current pass reads as "arcadey", a realistic/directional WW1
soundscape design, Godot 4.8 spatial/mixing architecture, CC0/PD sourcing and
catalog, mix/QA/effort/risk plan.

Manual listening was not possible in this environment: the machine has no
ffmpeg/sox/Audacity/ffprobe on PATH and Godot ran headless with the Dummy audio
driver. All diagnosis below is from waveform/spectrum analysis plus code
inspection; the feasibility probe used Godot 4.8's real `ClassDB`/`AudioServer`
APIs on the Dummy driver. The manual listening gap is explicit in section 5.

## 0. Verdict Up Front

The current audio is not a realistic mix that needs better tuning. It is a
synthetic placeholder set: 52 peak-normalised mono 22,050 Hz clips synthesised
from oscillators, noise bursts and one-pole filters, played through a volume-only
mixer with one sample per weapon, pure-tone UI beeps, 8-second synthetic music
loops, non-spatial 5-8 second ambient beds and no occlusion, reverb, limiter,
compressor, concurrency priority or distance LOD. It sounds arcadey because it
*is* arcade-style synthesis, not because the volume balance is slightly off.

Recommendation: **scrap the 52 generated WAVs as production audio** (keep the
generator only as a legacy test fixture if temporarily needed), **replace them
with a recorded CC0/public-domain sample library plus layered runtime mixing**,
add a real bus graph (sub-buses, compressor/EQ, limiter, reverb returns) and a
directional emitter/occlusion/distance-LOD layer, and **pivot the sound set to
WW1** (Lee-Enfield/Gewehr 98/Lewis/MG 08/Chauchat, grenades, bayonet, trench
artillery, gas alarms, mud/duckboard/water foley, field telephones/whistles
instead of tonal chimes). Reuse the `AudioManager` autoload contract, settings
persistence/UI hooks, headless test hooks and mission event call sites; rebuild
the inside.

---

## 1. Blunt Diagnosis: Why It Sounds Arcadey (With Measurements)

Evidence sources:

- Code: `tools/build_audio_assets.py`, `game/src/app/audio_manager.gd`,
  `game/src/rules/audio_rules.gd`, `game/src/ui/mission.gd` (audio hooks),
  `game/src/ui/settings.gd`, `game/src/ui/ui_theme.gd`.
- Measurement: `tools/audio_spike_analysis.py` (stdlib-only, committed with
  this spike) over all 52 WAVs in `game/assets/audio/`. It computes peak/RMS/
  crest, approximate K-weighted gated LUFS (BS.1770-style, labelled
  approximate), tonal peak prominence (strongest spectral bin vs median bin),
  band energy, transient decay, tail energy, flatness, flux and loop seam.

Total set: 52 files, 3,856,396 bytes (~3.68 MiB), 87.39 s total, all mono
16-bit PCM at 22,050 Hz (Nyquist 11,025 Hz).

| Category | Count | Mean dur | Mean approx LUFS | Tonal peak vs median | Energy >6 kHz | Energy after 250 ms | Headline problem |
|---|---:|---:|---:|---:|---:|---:|---|
| Weapon fire (`weapon_*`, `enemy_*`) | 7 | 0.357 s | -14.3 | 29.7 dB | 14.3% | 0.3% mean (0-1.3%) | One synthetic burst per weapon; all peak -0.54 dBFS; 67-98% of energy in first 50 ms; no reflection/room tail; pitched boom peak |
| Weapon handling (`reload_*`, `bolt_*`, `empty_*`, `ads_*`) | 7 | 0.436 s | -16.1 | 26.6 dB | 7.5% | baked sequence | Single pre-baked click/clack/scrape sequence per class; same clip every time; not aligned to action phases |
| Impact / whiz | 6 | 0.260 s | -17.6 | 38.3 dB | 3.0% | 0.21% | Synth noise/sine thuds 0.2-0.34 s; whiz is a sine+noise sweep; no debris, ricochet, crack or tail |
| Movement | 7 | 0.191 s | -20.6 | 24.2 dB | 9.2% | 0.0% | Footsteps are dirt-only noise/thud; zero energy after 250 ms; no surface variants |
| UI / cues (`ui_*`, `radio_*`, cues) | 10 | 0.445 s | -16.9 (range -22.9 to -10.7) | 68.8 dB | 0.09% | n/a | Literal sine-tone melodies/beeps; 50-105 dB tonal prominence; no high-frequency content; quieter than/louder-than weapon mismatches |
| Ambient (`amb_*_loop`, `event_*`) | 10 | 4.49 s (loops 5-8 s) | -22.2 | 25.0 dB | 8.1% | n/a | Short mono global loops, static noise beds with periodic LFOs; distant event audio can fall outside its own max distance |
| Music | 5 | 5.92 s (loops 8 s, stings 2.6-3 s) | -17.7 | 78.6 dB | 0.04% | n/a | 8 s loops of pure sine/saw/noise partials; stings are -10.7/-11.3 LUFS, louder than gunfire |

Concrete measured examples (full table reproducible with
`python tools/audio_spike_analysis.py`):

- `weapon_rifle_m24`: 0.42 s, peak -0.54 dBFS, 85% of energy in first 50 ms,
  0.21% after 250 ms, -20 dB decay in 125 ms, strongest bin 215 Hz at 33 dB
  above median, 7.3% energy above 6 kHz.
- `weapon_mg_browning`: 0.20 s, 97.6% of energy in first 50 ms, 0.0% after
  250 ms, -20 dB decay in 60 ms, strongest bin 237 Hz at 25.6 dB above median.
- `weapon_pistol_1911`: 0.26 s, 96.6% in first 50 ms, 0% after 250 ms.
- `bullet_whiz_1/2`: 0.26/0.30 s, strongest bins 1,497/1,077 Hz at 39.7/42.5 dB
  above median (a pitched whistle sweep); played at `target` near the player in
  `game/src/ui/mission.gd:11512`, not along the bullet's flyby path, so it is
  effectively centred and non-directional instead of zipping past.
- `ui_hover` is a 0.06 s 1,044 Hz sine (50 dB tonal peak); `ui_confirm` 657 Hz
  (101 dB); `ui_back` 764 Hz (105 dB); `ui_error` 183 Hz (74 dB); `radio_beep`
  1,184 Hz (51.5 dB). `wave_warning` is -10.7 LUFS, `music_extract_sting`
  -10.7 LUFS, `music_debrief_sting` -11.3 LUFS: all louder than the mean weapon
  shot (-14.3 LUFS). UI/cue energy above 6 kHz is 0.09%.
- `music_drone_loop`, `music_percussion_loop`, `music_tension_loop` are all
  8.0 s loops; `music_extract_sting` has a 110 dB tonal peak at 150.7 Hz;
  `music_debrief_sting` 116 dB at 75.4 Hz; music has 0.04% energy above 6 kHz.

Why each property reads as "arcadey" rather than grounded:

1. **Synthetic transients instead of recorded ones.** `_gunshot()` in
   `tools/build_audio_assets.py` is high-passed white noise + a pitch-swept sine
   "boom" + low-passed noise body, soft-clipped with `tanh` and peak-normalised.
   Real gunfire is a pressure transient recorded at 48 kHz with a sharp
   broadband crack, mechanical action, dense early reflections and a 1-4 s
   environment tail. The generator's one-pole filters, 22,050 Hz Nyquist and
   hard edge fades remove exactly the top-end crack and low-mid complexity that
   make a gunshot read as real.
2. **One clip per weapon, re-pitched.** `AudioRules.weapon_sound()` maps each
   weapon to one WAV; `_pitch_with_jitter()` adds ±3.5-5% (up to ±9%) pitch
   randomisation in `audio_manager.gd:242-254`. A single shot repitched each
   trigger is a classic arcade trick; it shifts the whole recording (including
   tail and formants) instead of providing genuine recording variation.
3. **No tail, room or reflection layer.** All weapon shots are 0.20-0.62 s,
   with 0-1.3% energy after 250 ms. `AudioRules` cannot express near/mid/far
   variants, mechanical layers, tails or interior/exterior sets. Weapon sound
   is played at the same moment as the shot with no muzzle/action split and no
   environment response.
4. **Flat, peak-normalised loudness.** Every weapon WAV peaks at -0.54 dBFS;
   every category is gain-trimmed with small static dB values. UI tones,
   stings and warning cues are as loud or louder than gunfire. There is no
   compressor, limiter, EQ, reverb, ducking beyond pause/focus, or loudness
   normalisation; the Master bus has zero effects. Stacking an MG burst across
   the 20 shared 3D voices can clip.
5. **Mono/global ambience and non-spatial loops.** All 6 ambient beds and 3
   music loops play on global 2D `AudioStreamPlayer` nodes
   (`audio_manager.gd:322-338`); every WAV is mono (so even if beds were stereo
   they are collapsed to 2D mono centres). Beds are 5-8 s loops with periodic
   LFOs (e.g., three thuds in every 8 s of `amb_artillery_loop`), so repetition
   is audible and nothing in the bed has a direction or distance.
6. **Triggering and distance bugs.** `mission.gd:15589-15610` places ambient
   battle events at `wall_dist + 36..150 m` (map half extent 1024 m -> about
   1,060-1,174 m from the origin) while `event_artillery_*` /
   `event_remote_gunfire_*` have `max_distance = 700/500 m`
   (`audio_rules.gd:139-142`), so many visual flashes/tracers play no audio at
   all depending on player location. Footsteps always pick `footstep_dirt_*`
   (`mission.gd:15851-15857`), even in buildings/wet trench/duckboards.
   Round-robin stealing in `_acquire_2d_voice`/`_acquire_3d_voice` ignores the
   `priority` field defined in `AudioRules.sound_spec()` (never read) and can
   steal a weapon shot/reload for a footstep or UI blip.
7. **Arcade UI and music grammar.** Pure sine hover/click/confirm/error tones
   and rising chime arpeggios are the single most recognisably "arcade"
   element; 8-second drone/percussion loops with 1.5 Hz pulses read as a game
   jam loop, not a WW1 field soundscape. A WW1 game is carried by environment,
   not a beat: the current approach spends loudness on procedural music and
   chimes that should instead be wind, mud, distant drumfire, shell whistle
   and boots on duckboards.
8. **Mixer/settings depth is shallow.** `AudioRules.bus_volume_db()` maps
   linear slider percent directly to `linear_to_db(percent/100)` (85% = -1.41
   dB, 80% = -1.94 dB, 50% = -6 dB): most of the slider travel barely changes
   perceived loudness. Only 5 buses exist, with no sub-buses or effects, and
   `sound_path()` hard-codes `.wav` (no OGG support for long beds).

What is worth keeping: the `AudioManager` autoload name and public methods
(`play`, `play_3d`, `play_ui`, `set_music_state`, `update_ambient`,
`set_paused`, `set_window_focused`, `apply_settings`), the pure `AudioRules`
helper pattern, headless-safe test hooks (`play_counts`, `last_played_sound`),
settings persistence/sliders/mute/subtitles, the `ui_theme.gd` button hooks and
the mission event call sites (as event names, not as sound IDs).

---

## 2. Recommended WW1 Soundscape Design

**Pitch:** a British/Commonwealth trench sector on the Western Front, 1916-1918,
with German opposition. The sonic identity is cold, wet, heavy, sparse and
sudden, not a continuous arcade battle loop. Silence and quiet detail (drip,
rats, distant rumble) make violence land.

**Data-driven slots, not hard-coded weapon IDs:** the audio catalog should key
sound sets by generic weapon class + era/faction profile so the WW1 pivot does
not fight the audio layer. Suggested WW1 mapping for the existing 5 slots (the
gameplay/weapons spike owns the actual data rename; this is the audio target):

| Existing slot | WW1 audio set | Character |
|---|---|---|
| `rifle_m24` (semi rifle) | Lee-Enfield SMLE No.1 Mk III (.303, 10 rd) | Sharp high crack, fast slick bolt, charger clip; 0.5-0.7 s bolt cycle |
| `rifle_30cal` (scoped/burst rifle) | Gewehr 98 (7.92x57, 5 rd) / scoped sniper variant | Deeper, heavier boom than SMLE; louder, stiffer bolt; 5-rd stripper clip |
| `mg_browning` (automatic) | Lewis Gun (47-rd pan) or Chauchat (CSRG, 20-rd mag) | Lewis: mid-depth thump around 500 rpm with pan rattle; Chauchat: slow 240 rpm chug with distinct magazine clatter |
| Enemy MG | MG 08 (belt-fed, water-cooled) | Deepest automatic report, mechanical belt clatter, tripod resonance; distinct from Allied LMG |
| `pistol_1911` | Webley Mk VI / Luger P08 / M1911 | Short sharp pistol crack with heavy metal action; Webley deeper than 1911 |
| `shotgun_12ga` | Winchester M1897 trench gun (if retained) | Heavy close boom + pump rack; optional alternative: replace slot with grenade/bayonet kit |
| New equipment | Mills No.5 / Stielhandgranate 24; bayonet/trench club; gas alarms; 18-pdr / 7.7 cm field gun | Pin/lever/spoon foley, dirt-case frag vs low HE thump, steel/leather melee, wooden gas rattle/Strombos gong, incoming shell whistle |

### 2.1 Weapon fire and handling: layered, not one file

Every weapon fire event is a **layer stack**, each layer a separate asset and
mix control:

1. **Core dry report** (mono, close-mic, 48 kHz, 6-8 round-robin variants per
   weapon): the transient, body and muzzle blast. No baked room tail.
2. **Mechanical layer** (separate clips, triggered on animation/action phase,
   not glued to the shot): bolt/action cycling, casing ejection, pan rotation,
   belt feed, magazine seating, charger clip insertion, dry-fire click. Each
   is 2-4 round-robin variants; foley + real mechanism sounds, never one baked
   "reload_rifle" sequence.
3. **Tail / environment layer** (2.5-4 s mono or stereo, 3-4 variants): early
   reflections and rolling report for open field; shorter/slappier in trench;
   deader in dugout; triggered as a second voice/distance LOD layer. For close
   player fire, a light shared outdoor tail is played 2D; for remote shooters
   the tail is spatialized at the shooter but with a wider/less directional
   pan so it fills the valley/trench line.
4. **Distance/far layer** (low-passed 2-4 s boom, 150-800 m): used when the
   shooter is beyond ~120-150 m or as a delayed secondary report. Use
   `AudioStreamPlayer3D` distance low-pass (`attenuation_filter_cutoff_hz`,
   `attenuation_filter_db`) plus distance-LOD layer selection.
5. **Supersonic crack vs muzzle boom** (remote fire): for a bullet passing the
   listener, schedule a short crack/zip at the projectile's true closest
   approach point (client-side from the replicated projectile trajectory), and
   a separate delayed muzzle boom from the shooter's position
   (`delay = distance / 343 m/s`). An SMLE round (~744 m/s) at 300 m gives the
   crack about 0.5 s before the boom; this directional double-event is one of
   the strongest realism cues available and costs almost nothing.
6. **Per-weapon sound design notes:**
   - **Lee-Enfield**: bright 2-5 kHz crack; light, fast bolt; charger clips
     have a high metallic "ping-slide-click", magazine not removed during
     charger loading.
   - **Gewehr 98**: darker, 80-250 Hz chest weight; stiffer bolt with a
     distinctive cock-on-open clack; 5-round stripper clip.
   - **Lewis Gun**: thick rounded thump, slower cyclic (~500-550 rpm), pan
     magazine ratchet rattle; pan change foley and gunner breathing/curse
     (optional P2).
   - **MG 08**: heavier still, belt clatter and water-jacket resonance; bursts
     are longer (7-15 rounds), far carry is a low "thud-thud-thud" not a
     "pop-pop-pop".
   - **Chauchat**: slow cyclic (~240 rpm) "chug-chug", magazine wobble/clatter
     and occasional mechanical hitch; clearly recognisable from Lewis/MG 08.
   - **Grenades**: Mills No.5 = pin pull + spoon ping + sharp metal-case crack
     + fragment whirr + dirt debris; Stielhandgranate 24 = wood handle thump,
     lower/rounder HE boom with more earth/debris, less metal. Explosion stack:
     crack -> sub thump -> mud/debris spray -> 2-4 s rolling tail; 6-8 near
     variants + 6 far variants.
   - **Bayonet/melee**: cloth/leather swish, scabbard rattle, steel-on-steel
     parry, short wet cloth/gear impact; no cartoon "shing" or squelch.
   - **Artillery**: crew command/muzzle blast near (6 variants); outgoing boom;
     incoming shell descending hiss/whistle with pitch drop/rise (4-6
     variants, 0.8-2.5 s, play on a 3D emitter following the shell's
     closest-approach path); explosion stack (crack, 40-80 Hz boom, debris
     rain, long rolling 3-6 s tail) near/far sets; distant barrage is a
     randomized event layer, not a repeating 8 s loop.

### 2.2 Footsteps and movement by surface

Footsteps are one of the cheapest ways to make a WW1 trench feel real. Move
from `footstep_dirt_*` to **surface + stance** events:

- Surfaces: `mud_wet` (squelch + suction + boot pull), `duckboard` (hollow
  timber thump + slight creak + mud between boards), `gravel_rubble` (gritty
  crunch/scatter), `puddle_water` (shallow splash), `trench_soil` (damp compact
  dirt), `stone_cobble` (ruined village), `interior_wood`, `interior_stone`.
- Per surface 5-6 round-robin walk variants (0.25-0.45 s), plus landing (2-3)
  and jump/gear (3). Reuse walk clips for crouch (quieter, slight low-pass) and
  sprint (faster, slightly brighter, more gear rattle) rather than duplicate
  every clip; use small gain/pitch variation (±3%, ±1.5 dB), not the current
  ±6-9%.
- Gear layer: webbing/canvas/canteen/rifle-sling rattle triggered on sprint,
  jump, crouch, sharp turns and landing; body fall on mud/water; no constant
  breathing loop (only short sprint-recovery breathing if desired at P2).
- Surface detection: a downward physics raycast at the footstep event with a
  surface-id map/material metadata on terrain, duckboards, mud patches, water
  volumes and interiors; fall back to `mud_wet` in trench sectors. Budget one
  ray per footstep (~2-4/s local, co-op remote footsteps driven by replicated
  surface id rather than each client raycasting).

### 2.3 Layered trench ambience and dynamic world

No single "war loop". Build an **ambience director** with continuous beds, 3D
point emitters and scheduled events:

- **Stereo beds (2D, 60-120 s seamless OGG, crossfaded by weather/zone):**
  `wind_open_field`, `wind_trench`, `rain_light`, `rain_heavy`, `distant_rumble`
  (20-80 Hz sub layer, no periodic events), `distant_battle_crackle` (very low
  mix, 200-800 m feel), `flies_rat_detail` (lull layer), `fire_crackle`,
  `dugout_roomtone`. Only 3-5 active at once to bound memory/CPU.
- **Scheduled one-shots (seeded per mission, non-periodic, positioned in 3D
  around the listener):**
  - Distant drumfire/barrage booms at 300-1500 m around the compass, 2-5 s
    apart during quiet phases, dense rolling clusters during assault/defense;
    each boom has near/mid/far tail and randomized delay; the 3D emitter must
    sit within max distance or fade into the bed (fix the current 1060 m vs
    700 m bug).
  - Distant MG/rifle crackle bursts at 300-900 m, left/right/front/back of the
    trench line; occasional flare hiss, gas-shell thump, night birds/dawn larks
    in lulls.
  - Trench detail emitters: water drip under a traverse, dripping dugout roof,
    wood creak/groan, sandbag settle, rat skitter, puddle trickle, distant
    NCO shout/whistle, German lines bark fragments far away, trench telephone
    in the dugout. Place real 3D loop/one-shot emitters (3-8 active,
    distance-gated) so turning the head changes the scene.
  - Gas alarm: wooden **gas rattle** ratchet and/or **Strombos gong/whistle**
    from the trench line (distinct from a musical cue), plus canvas/mask
    foley when the player masks up; while masked, low-pass the `World`/`SFX`
    and `Ambient` paths (e.g., 1.8-2.5 kHz) and add close, muffled breathing.
    Unmasking restores the bus filter over 0.3 s. This is both realistic and a
    strong gameplay-audio moment.
- **Zone mixes (crossfaded 1-2 s, driven by Area3D/zone id):**
  - Open no-man's-land/field: wide wind, full sky/artillery, long tails, crisp
    distance separation.
  - Trench floor: narrower world, wind/trench-wall reflections, more water/
    wood/rats, near footsteps dominate, surface echo slap.
  - Dugout/command post: deadened high end, low rumble only, drip/room tone,
    lantern hiss, field telephone, breathing; surface battle heavily low-passed
    and reverberant.
- **Voices:** do not start with full recorded voice-over. Use CC0 distant
  human shouts/whistles/barks at low level and heavy distance processing for
  atmosphere; in-world voice lines are a later P2 with subtitles/accessibility
  (`subtitles` setting already exists). Radio/command messages become field
  telephone/runner cues with telegraph clicks/static and subtitle text.

### 2.4 Impacts, bullet whiz and suppression

- Bullet impacts by material: mud (wet slap + debris), dirt (dull thud +
  spray), wood (splinter crack + splinters), sandbag (soft thump), stone/plaster
  (chip + dust), corrugated iron/metal (ring/thunk), water (splash), flesh/gear
  (tasteful dull cloth/gear thud). 4-6 round-robin variants each, 0.25-0.6 s.
- Near-miss bullet: supersonic crack (very short 20-40 ms transient, broadband)
  plus optional zip/whine and dirt spray at impact; no tonal sine sweep. Spawn
  at the bullet's actual closest-approach vector 1-3 m from the listener and
  pan it left/right/front/back so the player can tell which side the round
  passed. Add 3-4 variants and distance/height variation.
- Ricochet/whine at low probability; impact dust/debris and sound are synced
  to actual impact points (already replicated as projectile impacts).
- No exaggerated "pew"/"whiz" every missed shot: only 1 in 2-3 close misses
  gets a whiz, the rest crack/snap.

### 2.5 UI, cues and music: non-diegetic restraint

- **UI**: remove all sine/chime tones. Menu navigation is quiet tactile foley:
  paper/map rustle, leather pouch, cloth, wooden/brass click, typewriter or
  field-telephone key click. Confirm/back/error differ by material and pitch
  character, not by melodies. Hover is extremely quiet cloth/paper tick or
  omitted. UI stays on the `UI` bus at a low fixed target (never louder than
  weapons); UI sounds should not steal SFX voices.
- **In-mission cues** are diegetic where possible: objective update = field
  telephone buzzer/telegraph or dispatch paper; wave warning = gas rattle /
  trench whistle / field telephone; brief/dismiss = map/clipboard and whistle;
  extraction = whistle + telephone + lifting barrage; hold progress = quiet
  watch/handset ticks, not a musical chime. Keep `RADIO:`-style subtitles as a
  separate accessibility channel; rename to command/runner text as the WW1
  narrative pivot requires.
- **Music**: default to **near-silence during gameplay**, letting the
  ambience carry. Reserve music for menu/briefing/results and rare emotional
  swells: low strings, muted brass, harmonium/field organ, distant bells or
  cello, recorded/CC0 long stems (60-120 s, stereo OGG), crossfaded via
  `AudioStreamInteractive`/`AudioStreamPlaylist` or state gains. If tension
  beds are needed, keep them 60-120 s long at -24 to -28 LUFS under SFX with
  no audible 8 s pulse; duck them -6 dB under gunfire/explosions and almost
  out during the assault. Stings only at debrief/extract/menu, not on every
  objective.

---

## 3. Directional / Spatial Architecture in Godot 4.8

### 3.1 What Godot 4.8 provides (verified locally)

Probed with `Godot_v4.8-stable_win64_console.exe --headless` and `ClassDB`:

- `AudioStreamPlayer3D`: properties `stream`, `attenuation_model` (INVERSE_DISTANCE=0,
  INVERSE_SQUARE_DISTANCE=1, LOGARITHMIC=2, DISABLED=3), `unit_size` (default
  10.0), `max_db` (default 3.0), `max_distance` (default 0/unlimited),
  `volume_db`, `pitch_scale`, `panning_strength`, `emission_angle_enabled`/
  `emission_angle_degrees`/`emission_angle_filter_attenuation_db`,
  `attenuation_filter_cutoff_hz` (default 5000 Hz), `attenuation_filter_db`
  (default -24 dB), `doppler_tracking`, `area_mask`, `max_polyphony` (default
  1), `bus`, `playback_type`. Default listener is the active `Camera3D`;
  `AudioListener3D` can call `make_current()` to override it.
- Built-in panning is amplitude panning only: the docs state two-speaker
  stereo uses the WebAudio `StereoPannerNode` cosine-azimuth law, with 5.1/7.1
  SPCAP for surround. There is **no built-in HRTF/ITD/elevation binaural
  renderer** and no convolution reverb effect class in 4.8.
- `AudioEffect` classes present: `AudioEffectHardLimiter` (`pre_gain_db`,
  `ceiling_db` default -0.3, `release` default 0.1), legacy
  `AudioEffectLimiter` (`threshold_db`, `ceiling_db`, `soft_clip_db`,
  `soft_clip_ratio`), `AudioEffectCompressor` (`threshold`, `ratio`, `gain`,
  `attack_us`, `release_ms`, `mix`, `sidechain`), `AudioEffectEQ6/10/21`,
  `AudioEffectLowPassFilter`/`HighPassFilter`/`BandPassFilter`/`NotchFilter`/
  `LowShelfFilter`/`HighShelfFilter`, `AudioEffectReverb` (`predelay_msec`,
  `predelay_feedback`, `room_size`, `damping`, `spread`, `hipass`, `dry`,
  `wet`), `AudioEffectPanner`, `AudioEffectStereoEnhance`, `AudioEffectDelay`,
  `AudioEffectDistortion`, `AudioEffectChorus`, `AudioEffectPhaser`,
  `AudioEffectPitchShift`, `AudioEffectSpectrumAnalyzer`, `AudioEffectCapture`,
  `AudioEffectRecord`, `AudioEffectAmplify`.
- Stream helpers present: `AudioStreamRandomizer` (round-robin/random
  variants with probability weights, random pitch in semitones and volume
  offset dB), `AudioStreamPlaylist`, `AudioStreamInteractive`,
  `AudioStreamSynchronized`, `AudioStreamPolyphonic`, `AudioStreamOggVorbis`,
  `AudioStreamWAV`, `AudioStreamMP3`.
- `Area3D` has `reverb_bus_enabled`, `reverb_bus_name`, `reverb_bus_amount`,
  `reverb_bus_uniformity`, `audio_bus_override`, `audio_bus_name`.
- `AudioServer.get_driver_name()` is "Dummy" in headless; default mix rate
  44100, project setting `audio/driver/output_latency` 15 ms,
  `audio/buses/default_bus_layout` defaults to `res://default_bus_layout.tres`.
- Feasibility prototype (run in a temp project outside this repo): created
  buses at runtime, attached `AudioEffectCompressor`, `AudioEffectEQ10`, a
  `TrenchReverb` send bus with `AudioEffectReverb` (`wet=0.35`, `dry=0.0`),
  `AudioServer.set_bus_send()`, Master `AudioEffectHardLimiter`; configured
  an `Area3D` with `reverb_bus_enabled=true`, `reverb_bus_name="TrenchReverb"`,
  `reverb_bus_amount=0.8`. All succeeded headless. This validates the API path
  without touching production files.

### 3.2 Spatialization choices (opinionated)

- **Listener:** add an `AudioListener3D` at the player's head/eye height under
  `_camera_pivot` (not under `_recoil_pivot`) so weapon recoil/bob/shake and
  ADS FOV do not rotate/translate the audio scene. Keep yaw/pitch orientation
  from the camera so turning the head pans the world correctly; smooth
  position slightly (2-4 m/s) if crouch/bob causes artifacts. Alternatively
  leave Camera3D as listener for the first pass; do not add HRTF complexity to
  the listener.
- **All world one-shots and 3D loops:** mono sources on pooled
  `AudioStreamPlayer3D` with `attenuation_model = INVERSE_DISTANCE`,
  `panning_strength = 1.0`, `max_db = 0.0` (do not let near sources boost
  above authored level by the +3 dB default), `max_distance` per class, and
  distance low-pass enabled (`attenuation_filter_cutoff_hz` 4,000-6,000 Hz,
  `attenuation_filter_db` -18 to -24 dB) for air absorption. Calibrate
  `unit_size` as the reference distance: starting values below are design
  targets to verify against in-engine distance checks, not measured Godot
  output:

| Source class | Model | unit_size | max_distance | attenuation filter | Notes |
|---|---|---:|---:|---|---|
| Own weapon/footstep/gear | 2D/3D layered local | n/a/1.5 | n/a/25 | n/a/4 kHz | Local player sounds are 2D or head-locked; no distance panning on the player's own gun |
| Remote weapon close (near layer) | inverse | 6-10 | 500-900 | 4.5 kHz, -20 dB | Use near core <=120-150 m; beyond that switch to far tail layer |
| Remote weapon tail/far boom | inverse | 12-20 | 1200-1800 | 2.5 kHz, -24 dB | Add delayed boom `d/c`; may fade into distant bed at 1200+ m |
| Explosions (grenade/artillery) | inverse | 20-40 | 2500 | 3.5 kHz, -18 dB | Low-frequency boom carries; widen panning slightly (0.85) and disable emission angle |
| Footsteps/gear (other players) | inverse | 1.5-2.5 | 30-45 | 3.5 kHz, -18 dB | Surface-specific; crouch quieter/softer |
| Impacts/ricochets | inverse | 2-4 | 60-120 | 5 kHz, -18 dB | Short, dry, chest-height position |
| Whiz/crack flyby | inverse | 2-3 | 30-40 | 6 kHz, -12 dB | Emitter placed at closest-approach point, 1-3 m from ear line |
| 3D detail ambience loops | inverse | 4-8 | 45-90 | 3 kHz, -20 dB | 3-8 active; distance-gated + hysteresis |
| Distant barrage event | inverse/far | 25-40 | 1800-2500 | 2 kHz, -24 dB | Or 2D scheduled bed event if outside world sphere |

- **Emission angle:** enable for directional sources (gun muzzles, whistles,
  voices) with ~60-90° cone and -8 to -12 dB outside so shots fired away from
  the player are duller/quieter; leave disabled for explosions, impacts and
  ambience loops.
- **Doppler:** disable on all normal emitters. For shells/bullets, geometry
  plus moving a short-lived whiz emitter along the projectile's closest
  approach, with a baked pitch bend in the asset, is cheaper and more
  controllable than engine Doppler on a 700 m/s projectile (which would
  produce extreme pitch artifacts).
- **HRTF / Steam Audio:** Steam Audio SDK is Apache-2.0 and provides HRTF
  binaural, occlusion, reflections and reverb, but it is not part of Godot
  4.8; it requires a native GDExtension bridge (e.g., community plugins such
  as `godot-steam-audio` or Nexus Resonance, which bundles Steam Audio) and
  adds build/export/CI/platform/CPU/QA cost plus a new runtime dependency
  requiring an ADR. Recommendation: **do not adopt in the first realistic
  audio pass**. Godot's amplitude panning + strong occlusion/reverb/tail/delay
  design is enough for left/right/front/back readability on speakers and
  decent headphone play; revisit Steam Audio only if headphone playtests show
  front/back confusion remains after occlusion/reflection work. In the
  meantime keep all emitters mono and route through wet/dry buses so an HRTF
  backend is a drop-in later. A cheaper "stereo-enhance" trick
  (`AudioEffectStereoEnhance` / early reflections) can widen tails but is not a
  substitute for true HRTF.

### 3.3 Occlusion, zones and reverb

- **Occlusion:** each active 3D emitter runs a throttled physics raycast
  (2-4 Hz, staggered across frames; max ~24 rays/frame or ~40/s total) from
  listener head to emitter against world geometry (terrain trimesh, buildings,
  trench walls, sandbag/static colliders; exclude actors/props). One ray for
  binary occlusion; optionally 2-3 jittered rays for partial cover. Fully
  occluded: crossfade that voice into an `Occluded` bus (low-pass ~800-1200 Hz,
  -6 to -10 dB, keep some low end so far guns still rumble) and drop direct
  high-frequency crack; do not simply mute. Cache occlusion per emitter/loop
  and recompute on zone/major move; pooled one-shots compute once at spawn.
  For loops/emitters keep a small `Occluded` variant bus send rather than
  per-voice filters (Godot players cannot attach per-player filters; route to
  bus).
- **Zone/reverb via Area3D:** create `Area3D` audio zones on layer 2 with
  `reverb_bus_enabled = true`, `reverb_bus_name` set to `Reverb_Trench`,
  `Reverb_Dugout`, `Reverb_Ruins`; set
  `AudioStreamPlayer3D.area_mask` to layer 2 so emitters entering the area
  send reverb into that bus. Suggested starting points:
  - `Reverb_Open`: no dedicated reverb (or tiny 0.15 s slap at -20 dB) so
    open-field shots rely on the recorded/baked tail layer.
  - `Reverb_Trench`: `AudioEffectReverb` room_size 0.30-0.40, damping 0.75,
    spread 0.9, predelay_msec 15-25, hipass 0.25, dry 0.0, wet 1.0 on the send
    bus; short hollow slap 0.3-0.6 s, low wet level.
  - `Reverb_Dugout`: room_size 0.45-0.60, damping 0.8, predelay 20-35 ms,
    low-pass return at ~4 kHz, 0.6-0.9 s decay; plus zone low-pass on dry
    world bus? Usually area reverb + player/zone bus swap is enough.
  - `Reverb_Ruins`: 0.7-1.2 s stone courtyard slap, high-pass 200 Hz.
  Use `audio_bus_override`/`audio_bus_name` on the same areas to route dry
  sources to zone-specific submixes (e.g., `World_Trench`, `World_Dugout`) and
  apply per-zone EQ/compression/ducking when the listener is inside; when
  inside dugout, also crossfade the 2D ambience beds and low-pass the open
  battle bed.
- **Baked tail layers vs engine reverb:** use recorded/baked tails for the
  big gunshot/explosion distance character (cheap, deterministic, rich) and
  engine reverb buses for local space interaction (trench/dugout reflections).
  Do not rely on `AudioEffectReverb` alone for realism; it is a Schroeder-style
  algorithmic reverb, best used as a subtle zone send.
- **Distance LOD and layer crossfade:** compute an `audio_distance_tier` at
  trigger/loop update: `near < 25-40 m` (full layers: core + mechanical +
  local tail), `mid 40-150 m` (core mid + tail, no mechanical detail),
  `far 150-800 m` (far boom layer only, delayed, low-passed), `bed > 800 m`
  (merge into scheduled ambience bed; no per-shot voice). Crossfade tail layers
  over ~0.4 s when player moves between tiers. Hysteresis on loop tier/zone
  changes to avoid flapping.

### 3.4 Mixer bus graph and loudness processing

Replace the 5 bare buses with a real graph (created in code by `AudioManager`
or a committed `default_bus_layout.tres`; keep existing user-facing sliders
Master/Music/SFX/Ambient/UI and existing settings keys for save compatibility):

```
Master (AudioEffectHardLimiter ceiling -1.0 dBTP, release 0.10 s, pre_gain 0)
├── Music            [Compressor threshold -20 dB, ratio 2:1, attack 20 ms, release 400 ms]
├── UI               [light limiter/compressor optional; no reverb]
├── Ambient          [Compressor threshold -18 dB, ratio 2:1, slow attack/release]
│   ├── AmbienceBeds (2D stereo crossfaded beds)
│   └── AmbienceEmitters -> SFX/Reverb sends
└── SFX (existing slider) [Compressor threshold -12 dB, ratio 2.5:1, attack 10-20 ms, release 200-250 ms]
    ├── Weapons      [Compressor threshold -10 dB, ratio 3:1, attack 5 ms, release 120 ms; gentle]
    ├── Explosions   [Compressor threshold -10 dB, ratio 2.5:1, attack 15-25 ms, release 400 ms]
    ├── Foley        [Footsteps/gear/handling; light compressor]
    ├── Impacts      [short events; no heavy compression]
    ├── DistantBattle[HPF 30 Hz, LPF ~1.2-2 kHz baked/send; low-level]
    ├── Voice        [Compressor threshold -16 dB, ratio 3:1, HPF 100 Hz]
    └── Reverb_Trench / Reverb_Dugout / Reverb_Ruins returns
        [HPF ~180-220 Hz, LPF ~5-7 kHz, AudioEffectReverb dry 0.0 wet 1.0; send to SFX/Master]
```

(Effect values are starting points; `AudioEffectCompressor.attack_us` is in
microseconds, e.g., 5 ms = 5000 us. Godot's `AudioEffectHardLimiter` is in
4.8 and recommended over legacy `AudioEffectLimiter`.)

- **Ducking/sidechain:** scripted ducking in `AudioManager` (fast attack 10-20
  ms, hold 120-250 ms, release 1-2 s): on own weapon fire/explosion/artillery
  near-event, duck `Music` by -4 to -6 dB and `Ambient` beds by -2 to -3 dB;
  pause/focus ducking stays as-is (existing tests). `AudioEffectCompressor`
  sidechain exists in 4.8 but scripted bus gain is simpler and more testable
  in headless mode.
- **Numeric safety:** set `max_db = 0.0` on 3D players; put `AudioEffectHardLimiter`
  on Master with ceiling -1.0 dB so stacked MG/grenade events cannot clip;
  sanitise `volume_db` clamp to a sane range; add a test that feeds worst-case
  simultaneous voice specs into AudioRules bus gain math and verifies headroom
  / limiter presence.

### 3.5 Pooling, voice caps, priorities, events and co-op localization

- **Pools:** replace fixed 12 2D + 20 3D round-robin with class-aware pools:
  e.g. 24 2D voices (UI 4, own weapon layers 4, ambience beds 5, music 4,
  stings/cues 4, spare) and 64 3D voices (weapons 16, explosions 8, foley 10,
  impacts 12, distant battle 8, loops/emitters 8, spare), hard caps with
  graceful reuse. Keep nodes pre-created and reparented/reused (no runtime
  node creation for one-shots; loop emitters created once per zone/POI).
- **Stealing rule:** compute `priority = class_base * distance_weight *
  audibility` (class bases: own weapon 100, voice/gas/command 95, explosion
  90, enemy gunfire 80, impacts 50, footsteps 40, loops 55, tails 30) and
  steal the lowest-priority oldest voice; never steal own weapon/UI/active
  cue; cap concurrent plays per sound/class (e.g., max 6 footsteps, max 4
  simultaneous identical weapon-core clips) and de-duplicate identical
  event IDs. `AudioRules` already exposes a `priority` field that
  `AudioManager` currently ignores; use it.
- **Variation:** use `AudioStreamRandomizer` with 6-8 recorded variants per
  class (probability weights, ±0.5-1 dB random volume, ±1-2% pitch) instead
  of repitching one clip by ±3.5-9%. Keep a deterministic seed for tests and
  headless reproducibility.
- **Event catalog/rules:** move from string IDs scattered in `mission.gd` to
  an `AudioEventSpec` table in `AudioRules`/a new pure `audio_catalog.gd`:
  event id -> layers [(asset, bus, gain_db, delay_ms, positional, tier,
  max_distance, unit_size, loop)], priority, concurrency cap, randomizer
  config, occlusion policy. `mission.gd` continues to call high-level
  functions (`_play_audio("...")`/`play_3d`) through a thin `AudioDirector`
  helper or keeps the existing calls with mapped event names, reducing churn.
- **Loops/emitters:** 3D loop nodes placed at POI build time (drip, fire,
  telephone, distant nest) with distance gating + visibility-like culling;
  zone ambience crossfaded on `AudioManager`; stop/fade on mission leave
  (`_stop_mission_audio` already exists).
- **Co-op event localization:** host stays authoritative for event truth
  (shot origin, weapon, surface, explosion position, projectile spawn). Do
  not replicate audio. Replicate/derive compact event parameters
  (`event_id`, `weapon_id`, `origin`, `direction`, `surface_id`, `variant_seed`,
  mission time) with existing RPC/snapshot patterns; each client triggers the
  event locally and spatializes it against its own listener. For projectiles,
  derive closest-approach crack/whiz on each client from the replicated
  projectile trajectory (`_net_projectile_spawn` exists); never broadcast
  whiz sounds. Distant battle plan is deterministic-seeded per mission
  (`_ambient_battle_seed` already exists) so all clients hear the same
  world events at the same positions/times, but ambient detail one-shots can
  be owner-local. Tests should assert event payload fields and deterministic
  scheduling, not audio bytes.

---

## 4. Source Assets, Licenses, Catalog and Pipeline

### 4.1 License policy (non-negotiable for this repo)

Only commit audio that can legally live in a **public GitHub repository** and
ship in a **commercial game build**, with modification and no hidden
restrictions. Preferred allowlist:

1. **CC0 1.0 / public domain** (verified per file) - primary source.
2. **Original recordings made by the project** (phone/recorder/foley session) -
   CC0-dedicated by the project.
3. **CC-BY 4.0/3.0** only with an explicit credits file and attribution
   shown; avoid if CC0 equivalent exists.

Per-asset provenance manifest (public, committed): `asset_id`, `output_path`,
`source_name`, `source_url`, `author`, `license` (`CC0-1.0`, `PD-US`,
`Original-CC0`, `CC-BY-4.0`), `license_url`, `retrieved_utc`, `original_sha256`,
`edit_chain` (trim/EQ/denoise/layer/normalize), `qa_status`. Add a stdlib
validator (`tools/validate_audio_assets.py`) that checks every WAV/OGG in
`game/assets/audio` has a manifest row, license/URL present, hash recorded,
format/sample-rate/channel/duration/loudness within spec, and fails on
unmanifested files or prohibited licenses. This replaces the current
`build_audio_assets.py --check` drift gate.

License findings verified 2026-12-27:

- **Freesound CC0:** primary source. Web search filter is
  `license:"Creative Commons 0"` (URL-encoded in search links; API filter
  `filter=license:"Creative Commons 0"`). CC0 requires no attribution legally,
  but provenance tracking is still required by our manifest. Beware mixed-
  license packs: filter/verify per sound, not per pack. API requires a token
  (free) only for automated search/download; manual download is fine.
- **Wikimedia Commons:** only files whose description page is CC0/public
  domain (or acceptable CC-BY with attribution); check both composition and
  recording rights (Commons:Licensing notes pre-1931 US sound recordings are a
  special case). Useful for `Category:Audio files about World War I` (mostly
  speeches) and archival music/ambience; not a rich source of clean weapon
  foley. Avoid CC-BY-SA for game asset integration unless the project accepts
  share-alike obligations (it should not).
- **Internet Archive:** a host, not a license. Many "sound effects library"
  items are uploaded without verified rights (e.g. Universal Studios SFX
  library) and must not be assumed PD. Use only items with explicit CC0/PD
  rights from the uploader/collection; avoid otherwise. Its value is
  historical reference/VO/music, not reliable modern foley.
- **BBC Sound Effects (RemArc):** excluded. BBC RemArc license permits
  personal, educational/research non-commercial use only; commercial use
  requires permission/paid commercial license via Pro Sound Effects. Not
  compatible with a distributed game or public repo.
- **Sonniss #GameAudioGDC Bundle:** free, royalty-free, commercial use,
  modification allowed, no attribution required, lifetime unlimited projects
  (License v2.0 effective 2026-08-27), BUT it prohibits reselling/redistributing
  the sound effects as sound effects or as part of an asset pack/sample
  pack/SDK/template, and prohibits AI training. Hosting raw files in a public
  GitHub repo is a redistribution risk; bundles are also multi-GB. Do not
  commit Sonniss assets to this public repo. If ever used, it would need a
  licensing decision to keep them in a private local cache and bake them into
  release builds only (breaks contributor build reproducibility) - not
  recommended for the vertical slice.
- **OpenGameArt / Kenney / Free Music Archive / Musopen:** use only items
  explicitly CC0/PD on the item page. Kenney audio packs are CC0 (interface/
  impact/foley useful as layers, though stylised; replace or layer with
  recorded foley for realism). FMA has CC0 tracks (e.g. curated CC0 albums)
  and Musopen has PD/CC0 classical recordings, but check recording + composer
  rights. Good for menu/string score stems later.
- **Other common libraries:** Pixabay Content License is not CC0 and has its
  own restrictions; Zapsplat requires account/attribution or paid tier;
  SoundBible/Mixkit have mixed/own licenses; avoid unless terms are reviewed
  and accepted into the allowlist. **No paid cloud/telemetry/new runtime
  deps.** One-time costs to flag separately if the team wants premium content:
  BBC/Pro Sound Effects commercial licences, commercial library subscriptions,
  or a one-day foley recording session/rental (all optional; the $0 CC0 +
  original recordings path works).

### 4.2 What to source, target counts, formats and storage

Conversion rules:

- **One-shots / mechanical foley:** 48 kHz, 16-bit PCM WAV, **mono** for all
  3D sources, loudness-normalised per class (section 5), trimmed with 2-5 ms
  fades, high-pass 25-35 Hz to remove rumble/DC unless sub-bass is intentional
  (explosions/booms keep 30-40 Hz), no peak-normalisation of every clip.
- **Tails / distant booms / ambience beds / music:** 48 kHz stereo OGG Vorbis
  (q5-6 for beds/music, q4-5 for tails; mono OGG for 3D tails if low bitrate
  is fine, or WAV for short tails), 60-120 s seamless loops with verified
  loop seams (crossfade or exact wrap edit), no baked first/last silence.
- **Runtime import:** Godot imports WAV/OGG automatically; commit `.wav`/
  `.ogg` plus `.import` ignored as before. Update `LoadingScreen` resource
  plan list.
- **Dev tooling:** ffmpeg/sox are not installed on this machine (verified);
  conversion/download scripts are dev-only and may require local ffmpeg
  (`ffmpeg -i in -ar 48000 -ac 1 -c:a pcm_s16le out.wav`,
  `ffmpeg -i in -af loudnorm=... -ar 48000 -ac 2 -c:a libvorbis -q:a 5 out.ogg`).
  CI does not run conversion; it validates committed assets with stdlib
  Python (`validate_audio_assets.py`) and the existing analysis tool.
- **Storage budget:** raise the audio asset budget from 15 MB to **60 MB**
  (`game/assets/audio` only, excluding source masters kept outside the repo).
  P0 vertical slice target ~25-35 MB; full catalog ~50-60 MB.

Target catalog (P0 = vertical-slice first download; all counts are per-weapon
or per-surface unless noted; each clip 48 kHz mono WAV one-shot unless marked
OGG):

| Category | P0 assets / duration | Full target | Storage est. |
|---|---|---|---:|
| Bolt rifles (SMLE, Gewehr 98): shot close/mid/far, tail, bolt, clip, dry | 2 rifles × (6 near + 3 mid + 3 far/tail OGG + 8 mechanical) = ~40 clips; 0.2-3 s | 2-3 rifles + scoped variant ~90 clips | 6-9 MB |
| Automatic weapons (Lewis, MG 08, Chauchat): shot variants, far/tail, feed/reload | 3 guns × (8 near + 4 far/tail + 5 handling) = ~51 clips | + belt/pan reload, jam/fettle ~80 clips | 7-10 MB |
| Pistol/shotgun/trench gun | 1 pistol (6 near + 2 far + 5 handling) + 1 shotgun (5+2+5) = 25 | + second pistol/faction set ~40 | 2-3 MB |
| Grenades/booms (Mills/Stielhandgranate, impacts, debris) | Pin/throw 4 + near boom 6 + far boom 4 + debris 4 = 18 | 30-40 clips incl. earth/mud/debris/tails | 4-6 MB |
| Bayonet/melee/gear | Swish 4, stab 4, steel 4, scabbard 3, gear rattle 6 = 21 | ~35 clips | 1-2 MB |
| Artillery (field gun, incoming, explosion, distant) | Near fire 4, incoming whistle 4, near impact 6, distant boom 8, barrage bed 2×60 s OGG | ~35 one-shots + 3 beds | 5-8 MB |
| Footsteps/movement | 5 surfaces × 5 variants + land/jump/gear 10 = 35 | 7 surfaces × 6 + states ~70 clips | 3-4 MB |
| Impacts/whiz/ricochet | 4 materials × 4 + whiz/crack 8 + ricochet 4 = 28 | 8 materials × 5 + variants ~60 | 2-3 MB |
| Ambience beds (stereo OGG) | wind_open, wind_trench, rain, distant_rumble, distant_crackle, flies/rats, drip/water, fire = 8 × 60 s | 12-14 × 60-120 s + room tones | 10-16 MB |
| 3D detail emitters/foley | drip 3, wood creak 5, rat 4, fire pops 4, gas rattle/gong 5, whistle 4, field phone/telegraph 6, mask 5, distant shouts 6 = ~42 | ~70 clips | 4-6 MB |
| UI (foley, no tones) | paper 4, leather/cloth 4, wood/metal click 6, typewriter/phone 4 = 18 | ~30 clips | <1 MB |
| Music (stereo OGG) | Defer P0 (keep silence + ambience) | 4-6 stems 60-120 s + 4 stings | 8-14 MB |
| **P0 total** | ~300 one-shots + 8 beds | ~550-650 clips | **~25-35 MB P0; 50-60 MB full** |

### 4.3 Shortlist to download first (P0, ~1-2 days of sourcing)

Use Freesound CC0 filter first; record every sound ID/uploader/URL/license in
the manifest before conversion. Search terms:

1. **Distant artillery/battle:** `distant artillery`, `artillery barrage`,
   `distant explosions`, `distant cannon`, `distant machine gun`, `firefight
   distant`, `war ambience`, `artillery far`. CC0-filtered search snapshots
   (2026-12-27) include `distant explosions` (Kostrava, ID 320788, 80 s),
   `Firefight` (TheBuilder15, ID 404334, 61 s), `R12-31-Artillery Guns
   Firing.wav` (craigsmith, ID 486027), `R12-14-Artillery Explosions.wav`
   (craigsmith, ID 486022), `R12-38-Large Artillery Gun.wav` (craigsmith, ID
   486032), `Distant Blasts.wav` (DylanTheFish, ID 455513; note: fireworks
   slowed/pitched - a designed sound, use as texture not as the only boom).
   Verify each sound page + license on download; prefer raw field recordings
   of real guns/explosions over lip-synth/fireworks where available.
2. **Bolt-action rifles/mechanics:** `bolt action rifle`, `Lee Enfield`,
   `SMLE`, `Mauser 98`, `Gewehr 98`, `rifle bolt`, `stripper clip`, `bolt
   action cycling`, `rifle dry fire`, `shell casing`. Recorded period rifles
   are rare in CC0; take the closest clean .30-calibre bolt-action/gunshot
   recordings and layer real bolt/clip/metal foley (record if needed).
3. **Machine guns:** `machine gun`, `vintage machine gun`, `machine gun
   burst`, `machine gun belt`, `Lewis gun`, `MG08`, `Chauchat` (expect low
   hit rates for specific models; build Lewis/MG08/Chauchat identities from
   distinct recorded MG bases + mechanical foley layers + processing, verify
   license each).
4. **Explosions/grenades:** `explosion dirt`, `grenade explosion`, `cannon
   explosion`, `distant boom`, `debris falling`, `mud explosion`.
5. **Footsteps/foley:** `mud footsteps`, `wet mud walking`, `duckboard`,
   `wooden plank footsteps`, `gravel footsteps`, `rubble footsteps`, `puddle
   footsteps`, `boot mud`, `leather gear`, `canvas rattle`, `rifle sling`.
6. **Ambience/detail:** `trench ambience`, `battlefield ambience`, `rain
   ambience`, `wind field`, `dripping water`, `water drip cave`, `wood creak`,
   `old wood groan`, `rat squeak`, `flies buzz`, `fire crackle`, `gas alarm
   rattle`, `trench whistle`, `military whistle`, `field telephone ring`,
   `telegraph click`, `static radio` (low level), `distant crowd shout`,
   `distant men shouting`, `larks`, `shell whistle`, `incoming shell`.
7. **UI foley:** `paper rustle`, `map paper`, `leather pouch`, `wooden click`,
   `brass latch`, `typewriter key`, `telephone receiver`, `canvas cloth`.
   Layer with Kenney CC0 interface/impact packs as needed.
8. **Music:** defer; if starting now use FMA CC0/Musopen PD tracks (low
   strings/cello/brass/harmonium) or commission/record; no 8 s synth loops.

### 4.4 Scrap vs reuse checklist

| Item | Decision |
|---|---|
| `game/assets/audio/*.wav` (52 generated files) | **Scrap** as production audio; remove when replacement catalog lands (keep temporary placeholder only if needed to keep main green during migration). |
| `tools/build_audio_assets.py` | **Scrap** as production tool; keep only if needed as deterministic test fixture, otherwise delete/replace with manifest validator + optional `tools/import_audio_sources.py` (dev ffmpeg). |
| Synthetic UI tones, music loops/stings, 5-8 s ambient beds, one-file weapons, dirt-only footsteps, whizzes at player target | **Scrap**; replace per section 2. |
| `AudioManager` autoload name/public API, headless-safe stats hooks, bus creation, pause/focus ducking, settings apply, loop fade system | **Reuse and extend** (add buses/effects, 2D/3D pools with priorities, event/layer playback, randomizer, droplist, loop emitters, combat ducking). |
| `AudioRules` static helper pattern and settings schema/keys | **Reuse pattern/schema**; rewrite sound catalog to event/layer specs, add perceptual slider taper and OGG paths, keep save migration. |
| Settings UI sliders/mute/subtitles, `ui_theme.gd` button hooks | **Reuse**; rename/retune UI foley, update slider mapping/tests. |
| Mission hook sites (`_play_audio`, `_play_audio_at`, `_update_mission_audio`, ambient battle plan, `_spawn_impact_fx`, `_enemy_fire_shot`, `_play_footstep_audio`) | **Reuse call sites**; refactor to event names/director, add surface detection, trajectory whiz, delayed boom, seeded barrage at audible distances, gas/mask filter. |
| `LoadingScreen` audio preload list, audio tests | **Update** for new catalog/manifest/format (22.05k mono assumptions no longer valid). |

---

## 5. Mix/Loudness Spec, Budgets, QA, Effort and Risk

### 5.1 Loudness and dynamic-range targets

Use ITU-R BS.1770 / EBU R128 measurement on converted assets (ffmpeg
`loudnorm`/`ebur128` in dev; the stdlib analyzer gives approximate LUFS for
regression checks). Keep true peak below -1 dBTP after encoding; do not
peak-normalise clips to 0.9 full scale.

| Asset class | Integrated target (offline asset) | True peak | Notes |
|---|---:|---:|---|
| Weapon core close (1 m) | -14 LUFS (range -16..-12) | <= -1 dBTP | Preserve transient; do not over-limit; variants within ±1 dB |
| Weapon far/tail | -20 LUFS | <= -1 dBTP | Low end may exceed; keep sub controlled |
| Explosions near/far | -12 / -18 LUFS | <= -1 dBTP | Near short-term can be loud; Master limiter catches sum |
| Grenade/artillery tails | -20 LUFS | <= -1 dBTP | Stereo/mono tail only |
| Mechanical / reload / handling | -20 LUFS | <= -1 dBTP | Foley range -24..-18 |
| Footsteps / gear | -24 LUFS walk, -21 sprint, -28 crouch | <= -3 dBTP | Relative surface consistency ±2 dB |
| Impacts / whiz / crack | -22 / -18 LUFS | <= -1 dBTP | Crack is short; check no ice-pick fatigue |
| UI foley | -28 to -24 LUFS | <= -3 dBTP | Never louder than weapons; short |
| Ambience bed layer | -28 to -24 LUFS | <= -1 dBTP | Per-layer offline target; mixed down in bus |
| Music stems | -23 to -20 LUFS | <= -1 dBTP | Stings -18 LUFS; ducked further in mission |
| Gameplay mix (Master output) | about -16 LUFS integrated, short-term <= -10 LUFS | <= -1 dBTP | Menus about -18 LUFS; measured on loopback/capture in QA |

Per-bus trims/defaults: keep `Master 80 / Music 55 / SFX 85 / Ambient 65 / UI
70` but map slider percent with a perceptual taper, e.g.
`db = -60 * ((100 - percent)/100)^2` (0% stays silent; 100% = 0 dB; 50% = -15
dB instead of -6 dB; 80% = -2.4 dB). This makes the lower half of sliders
useful and keeps current defaults close to today's loudness. Re-verify with
`audio_rules_test.gd`/`audio_manager_test.gd` updated expectations.

Dynamic range processing: pre-bus asset variation ±1-2 dB, bus compressors
gentle (2-3:1, slow attacks except weapons ~5 ms), Master HardLimiter ceiling
-1.0 dBTP release 0.1 s; combat ducking of Music/Ambient beds as in 3.4. Avoid
gating/compressing ambience beds hard; their slow level movement is the
"reality" layer.

### 5.2 Performance and channel budgets

- Active voice budget: <= 24 2D + <= 64 3D pool slots (typical 8-24 active);
  loops: <= 5 stereo beds + <= 8 3D detail emitters active (distance-gated);
  per-category caps (section 3.5). No runtime node creation per one-shot; no
  leaks in tests.
- CPU/DSP: <= 80 concurrent streams at 48 kHz; bus chain is ~10 effects
  (limited, comps, EQ, 3 reverbs), well within budget on target hardware; keep
  occlusion raycasts <= ~40/s; LOD/distance calculations on event trigger and
  loop zone changes, not per-frame per-voice; yield far emitters beyond
  `max_distance` (Godot still mixes nodes inside `max_distance`; set
  `max_distance` tight per class and stop/detach far loops).
- Memory: import only converted assets (~25-35 MB P0, 50-60 MB full); keep at
  most 4-5 stereo OGG beds loaded/active; measure Godot decoded memory in a
  real windowed run (headless can't validate); avoid 24-bit WAV in repo
  (larger, Godot imports to float/16 anyway) - convert masters to 16-bit 48k.
- Latency/mix rate: set project mix rate to 48000 Hz (assets 48k avoids
  resample CPU/quality loss; verify `audio/driver/mix_rate=48000`); keep
  default 15 ms output latency; avoid per-event `AudioEffect` creation.
- Godot audio server in tests stays Dummy/headless; tests must never require
  audible output (existing headless-safe pattern).

### 5.3 Manual listening QA procedure (the gap this environment cannot close)

No audio hardware/manual listening was available in this spike; analysis shows
the current set is synthetic/arcadey, but every subjective/space judgement must
still be signed off on a real Windows machine with headphones (closed-back and
open-back) and stereo speakers. Procedure:

1. **Calibration:** play a -20 dBFS pink-noise/1 kHz reference, set OS/headset
   volume to a comfortable level; verify Master HardLimiter with a stress loop
   (8 concurrent MG bursts + grenades + ambience) using loopback capture or
   bus peak meters (`AudioServer.get_bus_peak_volume_left_db/right_db`),
   confirming no clipping and Master true peak <= -1 dBTP.
2. **Asset audit (per clip before commit):** listen for recording noise,
   clipping, click seams, tail truncation, tonal artifacts, mono compatibility,
   loudness target via analyzer/meter; record `qa_status` (pending/approved/
   rejected) and notes in manifest; check all loop beds for seams over 2-3
   cycles and no audible 5-8 s periodicity.
3. **Directional lab in mission:** place test emitters at 0°, ±45°, ±90°,
   ±135°, 180° at 5/30/100/300 m, ear height; verify left/right, front/back
   (using occlusion/reflections/tails), distance attenuation and low-pass;
   repeat with listener inside trench, inside dugout, behind sandbag/building
   cover (occlusion should dull not mute), and while masked (gas filter).
   Verify whiz/crack passes the correct side and supersonic crack precedes
   delayed muzzle boom by the expected `distance/343` seconds.
4. **Gameplay pass:** each WW1 weapon fire/handling, all surfaces
   walk/crouch/sprint/land, impacts/ricochets, grenades/artillery near/far,
   gas alarm + mask, UI foley, telephone/objective cues, music transitions
   (menu/briefing/combat/defense/extract/debrief) and ducking; verify no
   arcade chirps remain; verify enemy fire can be localized while moving and
   turning (no listener/recoil weirdness; listener smoothing feels stable).
5. **Settings/accessibility:** each slider/mute range feels useful and
   persists after restart; UI never dominates combat; pause/focus ducking
   behaves; subtitles/command text matches audio cues; high-contrast/reduced
   motion unaffected.
6. **2-PC LAN co-op:** both clients hear remote player shots/footsteps/
   explosions from the correct world direction; no double-triggered own shots;
   near-miss crack local only; distant barrage events synchronized in time and
   direction; no audio stalls when streaming POIs; log warnings checked.
7. **Sign-off record:** append date, build SHA, hardware/headphones/speakers,
   results and defects to `docs/PLAYTEST.md`/spike doc; until this is done the
   audio remains "manual listening QA pending".

### 5.4 Implementation effort, risks and next steps

| Phase | Scope | Estimate |
|---|---|---:|
| 0 (done here) | Measured diagnosis + analyzer tool + Godot 4.8 API/bus feasibility probe + this design | 0.5 day |
| 1 - Mix foundation + P0 foley | Bus graph with hard limiter/compressors/EQ/reverb sends, perceptual slider taper, manifest/validator, download/convert/QA ~80-120 P0 CC0 clips, replace UI tones + own weapon/impact/footstep samples with layered one-shots, update rules/tests | 3-5 days |
| 2 - Directional/world systems | `AudioListener3D`, 3D pools/priorities/layer LOD, occlusion raycasts + bus, Area3D reverb zones, surface footsteps, trajectory whiz/crack + delayed boom, zone ambience/crossfade, mask filter, co-op event integration, deterministic ambient director | 6-9 days |
| 3 - WW1 content completion + mix QA | Full catalog (~500 clips: Lewis/MG08/Chauchat, grenades, bayonet, shell whistles, 3D detail emitters, long stereo beds, muted period-adjacent music), manual listening passes, 2-PC LAN audio QA, docs/site status update | 6-10 days |
| **Total vertical slice** | One experienced audio/gameplay engineer | **~3-5 weeks** (content sourcing/licensing is the main uncertainty) |

Key risks and mitigations:

- **License/provenance:** avoid BBC (non-commercial only), Sonniss in public
  repo (redistribution restriction), and unverified Internet Archive uploads;
  enforce CC0/PD manifest gate and per-file license check; keep source
  downloads/master WAVs outside the repo. If a must-have WW1 weapon recording
  is unavailable under CC0, layer a licensed base + original mechanical foley
  or record a one-time foley/gun session (flag one-time cost) rather than
  shipping a questionable file.
- **Authentic WW1 source scarcity:** specific Chauchat/MG08/Lewis recordings
  are rare in CC0; design for layered identity (base report + distinctive
  mechanical/cyclic character) and be honest in provenance/docs about
  recreated vs recorded sources.
- **Godot 3D limitations:** no built-in HRTF/convolution; front/back and
  elevation on headphones will be weaker than Steam Audio. Mitigate with
  occlusion, zone reverb, baked tails, delayed crack/boom, directional
  emission and visual cues; decide on Steam Audio only after headphone QA
  (adds dependency/build cost/ADR).
- **Performance/memory:** many layers and 48 kHz stereo beds can grow CPU and
  decoded memory; enforce voice caps/LOD/`max_distance`/active-bed limit and
  measure in a real windowed run.
- **Scope/coordination:** WW1 data pivot changes weapon/era IDs and other
  spikes are touching gameplay/weapons; implement audio slots/event catalog
  with era profiles so audio can land behind stable event names; update
  loading/tests/docs in the same PR as each slice.
- **Manual listening gap:** this environment cannot listen; do not ship the
  new mix without the real-hardware QA pass; keep `docs/design/AUDIO.md`
  truthful until then.
- **Asset/tool environment:** ffmpeg/sox not installed here; conversion is
  dev-only (document install), CI validates committed assets stdlib-only.

Immediate next steps (after spike review): approve the CC0/PD-only public-repo
policy and 60 MB audio budget; have the WW1 gameplay/weapons owner confirm
weapon slot IDs and faction mapping; implement Phase 1 bus graph + manifest
validator + P0 clip download/convert in a dedicated PR; then build the Phase 2
3D/occlusion/reverb prototype scene for the first manual listening session.

---

### Artifacts added by this spike

- `tools/audio_spike_analysis.py` - stdlib-only acoustic analyzer for the
  committed WAV set (run `python tools/audio_spike_analysis.py`; optional
  `--json-out` for machine-readable metrics). No production runtime code,
  tests, or assets were changed by this spike doc.
- Temp probes (`Godot` ClassDB/bus prototype) and JSON reports were kept
  outside the repository (temp directory), not committed.
