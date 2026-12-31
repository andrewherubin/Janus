# WW1 Audio Runtime Module

**Status:** Runtime module implemented and tested; wired into the solo WW1
trench mission via `lookdev/feel_lab/feel_audio.gd` (which instantiates it,
attaches the FP-camera listener and now applies saved player volume/mute
settings after `initialize()`) — it is **not** a full era-switch autoload or a
replacement for the legacy `AudioManager` used by menus/LAN. Committed WW1
audio catalog: 65 manifest events, 213 CC0 assets (205 48 kHz mono WAV
one-shots + 8 stereo OGG beds, 25.38 MB). **Manual listening QA has not been
performed**; all assets remain `qa_status: pending-listening`. See
[`AUDIO_SOURCING_VERDICT.md`](../lookdev/AUDIO_SOURCING_VERDICT.md) for the
overhaul's open-source sourcing verdict and the synthesized fallback sounds.

See also: [Audio foundation](../lookdev/AUDIO_FOUNDATION.md),
[Realistic audio spike](../spikes/REALISTIC_AUDIO.md),
[WW1 quality standards](WW1_QUALITY_STANDARDS.md) and
[`ww1_standards.json`](ww1_standards.json).

## Files

| Path | Role |
|---|---|
| `game/src/rules/ww1_audio_rules.gd` (`WW1AudioRules`) | Pure constants/helpers: manifest paths, perceptual percent-to-dB taper, distance tiers, concurrency caps, cooldowns, surface fallback, closest-approach/boom-delay math, occlusion budget check, weighted variant pick, logical layered-event aliases, deterministic co-op payload helper. No engine audio nodes. |
| `game/src/app/ww1_audio_runtime.gd` (`WW1AudioRuntime`) | Reusable `Node` module: loads manifest, builds bus graph, owns 24 2D + 64 3D pooled players + 5 ambient bed players, dispatches manifest/logical events, footsteps, trajectory whiz/crack + delayed boom, occlusion budget, reverb zone helpers, listener smoothing, mixing/settings/ducking, limiter/peak QA hooks. |
| `game/assets/ww1/audio/ww1_audio_manifest.json` | Canonical runtime-facing manifest (`janus-ww1-audio-manifest-v1`) with `buses`, `zones`, `class_targets`, `events`, `assets` and provenance. Single copy; `tools/ww1_audio/audio_manifest.json` is gone. |
| `tools/ww1_audio/validate_audio_manifest.py` | Stdlib manifest/asset validator (now validates `zones` and non-empty event `category`/`layer`/`status`; ignores the manifest file itself in the unmanifested-file scan). |
| `tests/unit/ww1_audio_runtime_test.gd` | 16 headless-safe GDScript tests (run via `python tools/dev.py godot-test`). |
| `game/tests/unit/tools/test_ww1_audio_manifest.py` | 9 pytest tests for validator positive/negative fixtures, canonical manifest path, zones/event schema, sources lock and CLI. |
| `docs/lookdev/AUDIO_FOUNDATION.md` | Phase 1 asset foundation/sourcing/probe report. |

`lookdev/audio_probe/` remains the isolated spike/reference probe and reads the
same canonical `game/assets/ww1/audio/ww1_audio_manifest.json` path.

## Manifest Contract

Top-level: `schema` (`janus-ww1-audio-manifest-v1`), `era` (`ww1`),
`generated_utc`, `tooling`, `format`, `budgets`, `buses` (17 buses with
parent/volume/effect params), `zones` (`open`, `trench`, `dugout`, `ruins` ->
reverb send bus, amount, dry audio bus), `class_targets`, `events` (65) and
`assets` (213 keyed by repo-relative path under `game/assets/ww1/audio/`).

- Event fields consumed by the runtime: `event_id`, `category`, `priority`,
  `status`, `bus`, `layer`, `kind` (`one_shot`/`bed`), `variants`, `loop`,
  `bus_volume_db`, `priority_score`, `max_distance_m`, `unit_size_m`,
  `occlusion_policy` (`none`/`raycast`), `concurrency_cap`,
  `random_pitch_pct`, `random_volume_db`; optional runtime overrides:
  `cooldown_ms`, `variant_weights` (equal weights when absent).
- Asset paths are repo-relative (`game/assets/ww1/audio/...`); the runtime maps
  them to `res://` and uses `load()` on imported resources, with a headless-safe
  `AudioStreamWAV.load_from_file` / `AudioStreamOggVorbis.load_from_file`
  fallback when import artifacts are absent (e.g. fresh checkout unit tests).
- Logical aliases in `WW1AudioRules.LOGICAL_EVENTS` expand high-level ids
  (`weapon.smle.fire`, `weapon.gew98.fire`, `weapon.pistol.fire`,
  `weapon.mg.fire`, `explosion.grenade`, `artillery.fire`) to manifest layers
  per distance tier (`near`/`mid`/`far`); near layers include core + tail, and
  an optional `mechanical: true` adds the bolt/feed foley layer. Direct
  manifest event ids always work without an alias.

## Bus Graph & Effects

Created idempotently in `AudioServer` from the manifest `buses` list (no
`project.godot` layout change, so existing WW2 tests/buses are unaffected):

- `Master`: `AudioEffectHardLimiter` `ceiling_db=-1.0`, `pre_gain_db=0.0`,
  `release=0.1`.
- `Music`, `UI`, `Ambient`, `SFX` and `SFX.Weapons`/`SFX.Explosions`/
  `SFX.Foley`/`SFX.Impacts`: gentle compressors with manifest parameters.
- `SFX.DistantBattle`: LPF 1800 Hz + HPF 30 Hz.
- `Occluded`: LPF 1100 Hz, -8 dB bus trim; used for raycast-occluded 3D voices.
- `Ambient.Beds`, `Ambient.Emitters`, `World`.
- `Reverb_Trench`, `Reverb_Dugout`, `Reverb_Ruins`: HPF/LPF shaping +
  wet-only `AudioEffectReverb` (`dry=0`, `wet=1`) returns.

`ensure_bus_graph()` is safe to call repeatedly; `describe_buses()` and
`bus_errors()` expose QA readback. `WW1AudioRuntime.initialize()` applies the
default settings through the perceptual taper, so top-level user buses start at
their settings-derived dB (80/55/85/65/70 -> -2.4/-12.15/-1.35/-7.35/-5.4 dB).

## Voice Pools, Caps & Distance Tiers

- Pre-created at initialize (no nodes/materials created per one-shot): 24
  `AudioStreamPlayer` (`Voice2D_00..23`), 64 `AudioStreamPlayer3D`
  (`Voice3D_00..63`) and 5 `AudioStreamPlayer` beds (`Bed_00..04`).
- 3D players: inverse-distance attenuation, `max_db=0`, `panning_strength=1`,
  Doppler disabled, `area_mask=2`, distance low-pass 4800 Hz / -20 dB,
  per-event `unit_size_m` and `max_distance_m`.
- Caps: per-event `concurrency_cap`, category caps in
  `WW1AudioRules.CATEGORY_CONCURRENCY_CAPS`, and global `<=80` concurrent
  pool streams. Priority score = base * (1 - distance/max_distance); a
  full pool steals the lowest-priority non-protected voice (2D protected at
  `>=100`, 3D protected at `>=90`) and drops when the incoming score is not
  higher; expired voices are released by logical stream time.
- Distance tiers: `near <35 m`, `mid <150 m`, `far <800 m`, `>=800 m` = `bed`
  merge (rejected with `distance_bed_merge`); 3D events beyond
  `max_distance_m` are rejected; `stop_far_emitters(listener)` stops active
  emitters outside range (also invoked by `update_listener`).

## Event Dispatch & Spatial Helpers

- `play_event(event_id, opts)` -> local/2D dispatch (logical aliases or direct
  manifest event). `play_at(event_id, world_pos, opts)` -> 3D/layer dispatch
  with distance tier selection. Both return a result dictionary
  (`played`, `reason`, `variant`, `bus`, `pitch_scale`, `volume_db`, `mode`,
  `layers`, ...). `opts`: `seed` (deterministic variant/pitch/volume), `now_ms`
  (deterministic clock override), `gain_db`, `mechanical`, `skip_occlusion`,
  `occluded`, `max_distance_m`.
- Variants are chosen with a seeded `RandomNumberGenerator` (weighted
  `variant_weights` when present, uniform otherwise); pitch jitter is
  `random_pitch_pct` percent; gain jitter is `random_volume_db` around
  `bus_volume_db`. Default cooldowns: detail emitters 1500 ms, footsteps 30 ms,
  UI 20 ms, others 0 (manifest `cooldown_ms` can override).
- `play_footstep(surface_id, world_pos, opts)` maps material/surface strings
  (`mud`, `duckboard`, `gravel`, `rubble`, `water`; fallback handles
  wood/plank/stone/soil/wet/dirt etc.) to `footstep.<surface>.walk`.
- `play_whiz_crack(origin, velocity, listener_pos, opts)` computes closest
  approach (`WW1AudioRules.closest_approach_time/distance`), plays
  `impact.whiz.crack` at the closest-approach point when within
  `max_closest_approach_m` (default 3.5 m), and schedules a delayed boom
  (`weapon.smle.fire.far` by default) at `distance/343 m/s` via
  `schedule_delayed_event`/`process_delayed_events` (also ticked by `_process`).
  This is a local cosmetic event; no authority is derived from it.
- Occlusion: `request_occlusion_ray(from, to, world, now_ms)` throttles to 40
  rays/second (1 s sliding window), uses an optional test-injectable
  `occlusion_raycaster` callable or physics raycast on layer 1, and routes
  occluded raycast-policy voices to the `Occluded` bus. `occlusion_policy:
  none` events skip raycasts.
- Reverb zones: `zone_spec(zone)`, `configure_reverb_zone(area, zone)` and
  `create_reverb_zone(zone, size, position)` set `collision_layer=2`,
  `reverb_bus_enabled/name/amount/uniformity`, `audio_bus_override=true` and
  `audio_bus_name=World`; `open` has no reverb bus, `trench`/`dugout`/`ruins`
  map to the manifest sends.
- Beds: `set_ambient_profile(profile, immediate)` accepts short names
  (`wind_open`, `rain`, ...) or full event ids; clamps to at most 5 active
  stereo OGG loops, crossfades gains (`bed_fade_s`, default 1.5 s) in
  `advance_fades(delta)`/`_process`, and reuses the 5 pre-created bed players.
- Detail emitters: `set_detail_emitters(defs, listener_pos)` keeps at most 8
  nearest valid `detail_emitter` definitions (drip/wood creak/rat/field
  telephone), crossfades per-emitter gain (`detail_fade_s`, default 0.5 s) and
  triggers periodic one-shots in `update_detail_emitters(listener_pos, delta,
  now_ms)`; `stop_detail_emitters()` clears them.
- Listener: `attach_listener(listener, make_current)`,
  `update_listener(position, delta, orientation)` with position smoothing
  (`listener_smoothing_speed_m_s`, default 4 m/s; `delta<=0` snaps), optional
  `AudioListener3D` transform sync and far-emitter culling.
- Co-op payloads: `WW1AudioRules.coop_event_payload(event_id, origin, time_s,
  seed)` returns exactly those four cosmetic fields;
  `normalize_coop_event_payload` strips any extra/authority fields;
  `play_event_from_payload(payload, opts)` plays locally at the origin with the
  payload seed. No audio is replicated and payloads never carry authority.

## Mixing, Settings & QA Hooks

- Perceptual taper: `perceptual_volume_db(percent) = -60 * ((100-p)/100)^2`
  (100 -> 0 dB, 50 -> -15 dB, 0 -> -60 dB).
- `apply_settings(raw)` / `set_category_volume(category, percent)` /
  `set_category_muted(category, muted)` / `set_muted(muted)` use the existing
  setting keys (`master_volume`, `music_volume`, `sfx_volume`,
  `ambient_volume`, `ui_volume`, `muted`, legacy `sound_enabled`). Zero percent
  mutes the category bus; global mute mutes Master.
- Pause/focus ducking (`set_paused`, `set_window_focused`) mirrors the existing
  ratios (pause 0.35 non-UI, focus 0.5 non-UI / 0.75 UI) but uses the
  perceptual base gains.
- Combat ducking: `trigger_combat_duck(amount, hold_s)` attacks in 20 ms, holds,
  then releases over 1.5 s; applies -6 dB to `Music` and -3 dB to `Ambient`,
  leaving `SFX`/`UI` untouched. Music transitions use
  `set_music_state(state, immediate)` (dB targets, stems deferred) or
  `set_music_gain_db(db, fade_s, immediate)`, advanced by `advance_fades`.
- QA hooks: `limiter_config()`, `peak_meter_snapshot()` (Master L/R peak dB,
  ceiling, `within_ceiling`, Dummy-driver silence flag, driver/mix rate) and
  `run_limiter_stress_check(iterations)` fill the pools with weapon/explosion
  events and report peaks. Headless tests verify structural config/params;
  manual listening/real-driver QA is still pending.

## Headless Tests

```bash
python -m pytest game/tests/unit/tools/test_ww1_audio_manifest.py -q
& 'C:\Users\Andrew\Documents\Godot_v4.8-stable_win64_console.exe' --headless --path . --import --quit
python tools/dev.py godot-test --godot 'C:\Users\Andrew\Documents\Godot_v4.8-stable_win64_console.exe'
python tools/dev.py verify
```

`tests/unit/ww1_audio_runtime_test.gd` (16 tests) covers manifest/all-asset
loading (including all 213 assets and 8 stereo OGG beds), bus/effects/limiter
config + idempotency, pool sizes/priority stealing/per-event/category/global
caps, distance tiers/max-distance/far stop/listener smoothing, logical layers +
seeded variant determinism + cooldown + UI foley, five-surface footsteps +
fallback map, whiz/crack closest-approach + delayed boom timing, occlusion
budget/lpf routing, 5-bed profile cap/crossfade, 8-detail-emitter cap/crossfade,
manifest reverb zones + Area3D config, perceptual taper/settings/mute/ducking/
combat duck/music transition, deterministic cosmetic coop payload, limiter
stress/peak hooks, missing-manifest safety and node/child leak/idempotency
checks. Tests run with the Dummy audio driver (no audio hardware required) and
never assert audible output or subjective realism.

## Limitations / Not Yet Done

- **Not wired into gameplay yet:** no autoload registration in `project.godot`,
  no `AudioManager` replacement/era switch, no mission/menu/settings UI hooks,
  no loading-plan integration, no WW1 gameplay content.
- **Manual listening/spatial/mix QA pending** for all 213 assets and runtime
  spatial behavior; headless tests cannot prove realism or directionality.
- **Gas/mask sounds and mask filter automation are deferred** with Gate 0 gas
  deferral; no gas/mask events exist in the manifest. Music stems are deferred
  (building blocks: `Music` bus, state dB transitions, combat ducking).
- Source fidelity remains Freesound CC0 public HQ preview MP3s (lossy) as
  recorded in [AUDIO_FOUNDATION.md](../lookdev/AUDIO_FOUNDATION.md); no
  period-specific SMLE/Gewehr/Lewis/MG08/Chauchat recordings, grenade
  pin/fuse foley, or incoming-shell whistle one-shots yet.
- `WW1AudioRuntime` currently loads manifest streams lazily (except
  `preload_assets()` QA/loader helper and beds on first play); future era
  loading integration should call `preload_assets()` or preload a selected
  subset asynchronously during the loading transition.

## Future Era-Switch Integration

1. When the WW1 era switch lands, instantiate one `WW1AudioRuntime` as the WW1
   runtime audio service (or attach to the mission/command shell) instead of
   the WW2 `AudioManager` autoload; keep the existing UX setting keys and route
   `apply_settings`, pause/focus, and mission events to this module.
2. Map mission/gameplay method tracks to `play_event`/`play_at` logical ids
   (`weapon.smle.fire`, `weapon.gew98.fire`, `explosion.grenade`, ...), surface
   footsteps to `play_footstep`, and projectile fly-bys to `play_whiz_crack`
   with host-derived cosmetic payloads (`coop_event_payload`).
3. Add Area3D zone volumes (`create_reverb_zone`) and an `AudioListener3D` at
   the player's head (`attach_listener` + `update_listener`), and keep the
   WW2 `AudioManager`/assets untouched until the WW1 replacement passes manual
   listening QA and the WW1 vertical-slice gates.
