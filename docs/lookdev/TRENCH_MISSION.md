# WW1 Trench Mission Runtime — Juniper Trench Vertical Slice

**Status:** Implemented on branch `ww1/trench-runtime` (2026-12-28, base
`afe530c`, including the 2026-12-28 review polish pass `52116ef`) and **now
wired into the normal local solo game flow on `ww1/mission-flow`** via the
generic data-driven `mission_flow.tscn/.gd` host; the 2026-12-28 playtest
control-fix pass (mouse-look X right-turn, grounded Space jump, 180 stamina/
HUD scale, 0.55 m step-up + kit colliders/support, smooth ladder traversal
with procedural FP rail-hand/weapon-lowered pose), the 2026-12-28 playtest
guidance/wayfinding + FP reload-presentation pass (objective card/checklist,
briefings, compass, subtle 3D beacons, objective-space zones/glow, screen
pointer, improved SMLE/G98 procedural reload; HUD WINDED now only at <=25 %
stamina or exhaustion/cooldown), and the **2026-12-28 Playtest-2 feel/audio
pass** (subtle/muted soft audio mix with no constant ambient beds/detail
emitters, intermittent deterministic distant artillery + sporadic distant
battle texture, sparse soft barrage audio, calibrated real-sight ADS lock and
forward-pointing hip/sprint viewmodel pose), and the **2026-12-28 Playtest-2
round-2 movement/zone/enemy/ambient pass** (0.30 m capsule + asymmetric wall
collision + angular wall glide, smooth ladder descent + camera facing fix,
walkable upper level with ledge step-off/fall damage, expanded 10-15 m hold/
objective zones, exposed-top enemy return fire + covered/staggered advance, and
a cosmetic ambient friendly/enemy battle layer + distant battlefield spectacle
reusing the existing distant-artillery/weapon audio event ids) are merged here. A lean
solo-playable trench
mission scene (`game/src/ui/trench_mission.tscn` / `.gd`) runs both
side-parameterized WW1 missions on the compiled 256 m Juniper Trench pocket:
`ww1_over_the_top` (assault) and `ww1_stand_to` (defense), from either
British/Commonwealth or German Empire contracts. Orders/contract lock ->
`GameState.start_mission(contract)` -> Loading (era-profile plan) ->
`mission_flow` -> configured trench runtime -> Results uses the active
contract mission id/side with a deterministic contract/era/mission/side seed;
victory completes required order objectives and extracts with rewards, failure
applies deployed-active-merc permadeath/no rewards, journal/save/XP persist.
The legacy WW2 `mission.gd` scene/world is no longer the default solo mission;
it remains intact only as the data-mapped ENet LAN co-op runtime (until WW1
co-op replication exists), net-smoke driver target and legacy tests/probes.
`trench_mission.gd` gameplay/polish is merged with minimal `flow_mode`/
`override_seed`/`configure_runtime(options)` flow hooks (flow mode suppresses
probe/result-panel/quit path; host pause guard handles Esc). Manually reviewed
Forward+ screenshots and local probes pass below, but this is not a Gate 1-5
sign-off and manual interactive playtesting, listening QA, external review and
WW1 co-op replication remain pending.

## Play it (normal flow or isolated scene)

Normal local flow: Boot -> Deploy -> Orders (lock order) -> Kit -> Lock In &
Deploy -> Loading -> trench mission (briefing plays in-mission) -> Results.
In flow mode `Esc` opens the host pause overlay (Resume / Abort Mission; abort
returns to Results with no XP/rewards and surviving operatives returned to
roster, fallen stay lost); the mission's own result panel/quit-on-Esc/click
path is disabled so the host owns Results handoff. Direct isolated CLI launch
still works for probes/screenshots:

```powershell
$godot = "C:\Users\Andrew\Documents\Godot_v4.8-stable_win64_console.exe"
# Over the Top, British side
& $godot --path . res://game/src/ui/trench_mission.tscn -- `
  --mission=ww1_over_the_top --side=british_commonwealth --width=1280 --height=720
# Stand-to, German side
& $godot --path . res://game/src/ui/trench_mission.tscn -- `
  --mission=ww1_stand_to --side=german_empire --width=1280 --height=720
```

Arguments: `--mission=ww1_over_the_top|ww1_stand_to`,
`--side=british|german` (or full side ids), `--seed=<int>` (default 1916),
`--width/--height`, `--no-briefing=1`, `--probe=1` (disables mouse capture and
briefing wait for automated probes). At the result screen `Esc` or click exits
the isolated scene; `mission_ended(result)` and `get_snapshot()/apply_snapshot()`
are the hooks for later UI/co-op wiring.

### Controls

| Input | Action |
|---|---|
| `W A S D` + mouse | Move / look (mouse right turns view right; classic non-inverted Y; first click captures the mouse; `Esc` releases/re-captures) |
| `Shift` (hold) | Double-time sprint 4.2 m/s; 180 stamina (9/s drain = 20 s full sprint, 18/s recovery, 1.0 s exhaustion cooldown, 5 restart threshold); blocked while aiming/crouched/exhausted/cooldown |
| `Space` | Grounded jump (~0.98 m apex, 0.10 s coyote/buffer, edge-triggered so holding does not repeat; blocked while aiming/crouched/traversing; clears low sandbag/fire-step/debris steps, not ~2.3 m trench walls) |
| `C` / `Ctrl` (hold) | Hold to crouch / release to stand if headroom clears (eye 1.60 m -> 1.15 m over 0.18 s, 1.4 m/s crouch walk; blocks jump/sprint) |
| `Q` / `E` (hold) | Lean left / right around cover (rebindable in Settings; defaults `Q`=left, `E`=right): shifts eye + weapon horizontally up to ~0.33 m with a small roll and a cover-clearance clamp so you cannot lean through solid cover; marks you leaning/exposed to AI. The old vertical hold-`Q` peek over the parapet was removed; the fire-bay parapet lip is lowered instead so a standing shot over the parapet works from the bay |
| Right mouse (hold) | ADS 0.36 s raise / 0.29 s lower, FOV 74 -> 48, sight-aligned SMLE/Gewehr 98 |
| Left mouse | Fire single shot (0.04 s trigger offset, pooled flash/smoke/casing, ballistic spread/recoil); automatic 0.72 s bolt cycle blocks the next shot |
| `R` | Reload: SMLE 2.45 s magazine, Gewehr 98 2.62 s stripper clip; reserve consumed on completion, partial reloads respected |
| `G` | Grenade (Mills No.5 / Stielhandgranate M1917 visual throw, 3.6 s fuse, 3 carried, arc/bounce/explosion) |
| `V` | Bayonet/melee lunge (0.45 s, hit window at 0.15-0.22 s, ~2.2 m cone) |
| `F` (tap) | Climb/descend a ladder or vault (smooth mount/climb/dismount path, aligned camera, procedural FP rail-hand/weapon-lowered pose; `WW1MovementRules` timing/stamina; fire/movement locked during traversal) |
| `F` (hold) | Clear/capture an objective node, plant a dugout charge (3 s plant + 3 s fuse), or cut intact wire (9 s); Interact moved from E to F in the overhaul (rebindable) |
| `Esc` | Isolated scene: release/recapture mouse during play; leave scene on result screen. Normal flow: host pause/resume overlay (mouse released, recaptured on resume) / abort |

No permanent reticle dot; a brief hit marker and damage vignette report hits.
The HUD shows an objective card (current objective headline + distance/phase
line + action hint + numbered checklist/optional wire row), compass strip with
cardinals/objective index-range markers/contact ticks, phase clock + wave
readout, health/stamina bars (stamina full scale 180; WINDED shows only when
stamina is below 25 % max or exhausted/cooldown), ammo/reserve/grenade/state
readout, interaction prompt pill, objective-space `IN OBJECTIVE AREA` badge +
soft edge glow, subtle 3D beacons/ground perimeter rings, screen-space pointer,
and structured briefing/result overlays.

## What is implemented

### 1. World integration and side mirroring

- Loads the committed `WW1PocketWorld` asynchronously (terrain 20 chunks,
  corridor strip, shadow proxy, apron, water, 1,237-instance / 40-module kit,
  overcast HDRI sky, sun/fill, ACES, depth + volumetric fog, no SSAO/SSR/SSIL/
  SDFGI). Mission applies the mission weather preset (`mist` raises
  fog/volumetric density; `overcast`/`mud_rain` variants); the review polish
  pass restored the pocket look-dev lighting/material cohesion (HDRI
  sky/radiance, ambient 0.48, exposure 0.88, ACES, contrast 1.12, saturation
  0.86, glow 0.18/0.85/0.03/1.30, sun -22/-78 energy 1.38 warm color, fill
  -58/52 energy 0.14, per-preset fog densities) and clamps duplicated
  Standard/ORM template materials (metallic <=0.32, specular <=0.22, roughness
  >=0.86, rim off, darkened metal albedo) so GLB steel/arms read as matte
  overcast steel/cloth instead of bright chrome/gold.
- A dark loading overlay is drawn immediately before async loading so the
  inherited pocket kit-palette material step (~0.6 s) is not a visible blank
  freeze. Measured warm mission-ready: **2.27-2.87 s** across all four
  mission/side probes (target <=4 s warm / <=6 s cold); world ~1.6-1.8 s,
  player rig/audio ~0.65-0.75 s, enemy LOD2 + weapon template ~0.07 s. Enemy
  LOD1/LOD0 templates load in the background after ready (and are preloaded by
  probes before screenshots/bench).
- Side mirroring: `WW1SectorRules` runs in a canonical player frame (own line
  at +Z, enemy at -Z). `WW1TrenchMissionRules.player_to_world/world_to_player`
  rotate player-frame positions 180 degrees for German contracts so the same
  pocket, anchors, spawns, objectives, lanes and enemy faction swap cleanly.
- Spawning uses the side's snapped hero fire-bay anchor `front_bay_2`
  (`british_front_bay_2` at (-18.0583, 3.0967, 89.18) facing -X, German side
  mirrored to (18.0583, 3.0967, -89.18) facing +X) so the player starts in the
  dressed fire bay with revetments/sandbags/fire-step/duckboards/ladder
  prompt, with a capsule-standable `spawn_role` fallback search.
  Objective interaction points and the 17 initial assault defenders use the
  snapped anchors (`german_front_bay_1`, etc.) on walkable trench floors.
- Player grounding/collision uses `WW1TerrainField`: bilinear/strip/mesh
  `ground_height`, 0.46 m max floor angle (`46 deg`), **0.30 m capsule
  radius (0.60 m diameter)**, 0.35 m floor snap/terrain ring baseline with a
  0.55 m step-up/step-down budget (`WW1MovementRules.STEP_HEIGHT_M`), asymmetric
  wall-only capsule ring (overhanging ledges allowed, rising walls/parapets
  block), progressive angular wall glide around terrain doglegs/corners (tall
  kit props stay solid blockers), 1.8 m safe fall height / 14 damage per metre
  (capped 60, minimum 1 health), substep axis-separated slide, and arena
  clamps. No physics bodies/HeightMapShape are needed for the player
  controller. See section 8 for round-2 movement details.
- `WW1KitColliders` (`game/src/rules/ww1_kit_colliders.gd`) builds deterministic
  support/blocking proxies from the committed `trench_kit/manifest.json`
  colliders + `pocket_kit.json` instance transforms: low walkable props
  (duckboards, fire-step boards, low sandbag clusters, low crates, rubble) act
  as exact-height step-up support surfaces; tall props (crates/barrels beyond
  step height, sandbag parapets/piles as stepped cover, ruin walls, trees,
  dugout flanks/lintel) block the capsule. Wire belts stay owned by the mission
  wire-gap proxy, ladders by traversal anchors, and revetment panels by the
  steep terrain wall (their thick leaning collider boxes are skipped so fire
  steps/duckboards stay usable). Vertical support/overlap uses exact OBB
  intersection + spatial hashing (~400 primitive proxies).
- Wire belts are minimal collision proxies: crossing is blocked outside the
  built wire gap; tracked defender-side belts stay blocked while `pending` or
  `intact` (including the future shell-cut gap) and become passable when the
  barrage lifts/cuts or the player cuts them. Own-side belts only pass at their
  built gap. Cutting an intact belt opens the whole belt (simplification).
- Traversal anchors from `pocket.meta.json`: ladders (12) work both ways from
  any side near the ladder base or its computed outside landing point (so the
  player can climb out of their own trench and descend into the opposing
  trench); vault anchors (6) are usable near their base. Timings/stamina come
  from `WW1MovementRules.request_traversal`; mission passes ladder base/top
  hints into the player path. Ladder motion is a smooth three-phase path
  (mount to a body offset behind the ladder plane, eased climb along the leaned
  ladder line, eased dismount to the landing/step-off), with yaw/pitch aligned
  toward/up the ladder, fire/reload/ADS/crouch locked during traversal, weapon
  lowered/slung away during the climb and both FP arms posed alternating on
  ladder rails/rungs (procedural, no authored clip).
- Fire steps and duckboards now support stepping up/walking across them
  (0.52 m observed fire-step rise, 0.32 m crate rise) without jumping; a
  grounded jump (~0.98 m apex) clears low sandbag steps/debris/low walls but
  cannot clear the ~2.3 m trench walls (jump attempts stay inside the trench).
  Large crates/barrels block the capsule (0.76 m barrel center distance at
  contact) instead of clipping through.

### 2. Player controller and heavy-simulation feel

- `game/src/ui/trench_player.gd` composes the first-person camera stack
  (`CameraPivot -> RecoilPivot -> FeelPivot -> FPCamera -> Viewmodel`), the
  committed Feel Lab rig (`feel_rig.gd`: SMLE/G98 LOD0 + PBR textures, British/
  German FP arms, grip poses, two-bone IK, bolt/magazine/clip manipulation) and
  the Feel Lab audio bridge (`feel_audio.gd` -> production
  `WW1AudioRuntime`). The review polish pass replaces the oversized ADS muzzle
  blob with a compact 64x64 procedural star texture on three crossed
  additive/MIX quads parented to the weapon muzzle, suppresses the legacy
  FeelRig flash/smoke/light, lowers the remaining muzzle light to energy 0.20 /
  range 1.35 at the barrel, and tones duplicated viewmodel materials
  (metallic <=0.30, specular <=0.20, roughness >=0.86, metal albedo darkened
  0.14) so sights stay readable while firing and steel is not chrome/gold.
- **Playtest-2 viewmodel pose (ADS/hip):** the shared `feel_rig.gd` now
  calibrates ADS from the real GLB `RearSight`/`FrontSight` centre-plane mesh
  anchors (not the nominal top sockets; SMLE rear notch lip `(0, 0.040,
  -0.337)` -> front post tip `(0, 0.046, -0.880)`, G98 rear sight/notch top
  `(0, 0.0373, -0.219)` -> front post tip `(0, 0.040, -0.896)`), maps the
  sight line to camera forward (-Z) at 0.20 m eye relief, and locks the
  weapon to that line at `aim_blend=1` (crouch/reload offsets and bob/breath/
  sway/landing/visual-kick fade out; camera recoil on `RecoilPivot` moves
  camera+viewmodel together). Current-facing hip pose points nearly straight
  ahead (rotation `(-1, 1.5, -4)` deg, anchor `(0.146, -0.128, -0.240)`:
  muzzle yaw -1.5 deg / pitch -1.0 deg / cant -4 deg; was 8.5 deg inward);
  sprint carry yaw 10 deg / roll 9 deg, ladder yaw 16 deg. `trench_player.gd`
  exposes `measure_sight_alignment()` / `measure_hip_alignment()` for
  mission probes. Visual/rendered pitch/roll look remains manual-review
  pending; reload/ladder/bayonet/grenade poses still resolve and return to
  `hip_xf` (verified by Feel Lab runtime/reload probes).
- Movement/stamina/crouch/sprint/jump gates run through `WW1MovementRules`;
  camera/weapon motion through `ViewMotionRules` + `CombatBallistics` recoil
  (crouch transition, landing dip, sprint FOV +4, ADS FOV 48, zero-drift aim;
  feel springs only move pivots/viewmodel, aim direction comes from yaw/pitch).
  Runtime vertical physics integrates `JUMP_VELOCITY_MPS=5.7` against
  `JUMP_GRAVITY_MPS2=16.5` (~0.98 m apex), with 0.10 s coyote/buffer timers,
  edge/hold prevention, ADS/crouch/traversal gating, landing dip/audio on
  impacts >2.2 m/s, and 180 stamina (9/s drain = 20 s full sprint, 18/s
  recovery, 1.0 s cooldown, 5 restart minimum). Mouse look uses
  `mouse_look_delta` (right drag -> positive look.x -> yaw decreases/right;
  down drag -> negative look.y -> pitch decreases/down, non-inverted Y);
  virtual input follows the same convention. Snapshot/restore persists
  vertical velocity, grounded and jump timer state in addition to movement.
- Weapon handling is the pure `WW1ActionTimeline` (ADS raise 0.36/lower 0.29,
  fire 0.10 s with 0.04 s shot event, bolt cycle 0.72 s, SMLE 2.45 s/G98
  2.62 s reload, sprint-out-to-fire, 0.18 s input buffer, bayonet/grenade
  windows). Automatic bolt cycling re-requests the pure bolt action while
  ready; sprint is denied while aiming/crouched/reloading-committed and is
  cancelled by ADS/crouch. ADS is not re-requested every frame (so holding RMB
  while pressing R correctly lowers, loads, and re-raises).
- Reserve ammunition is tracked outside the timeline with
  `WW1TrenchMissionRules.reload_reserve_plan` (SMLE 10/40, G98 5/30; partial
  reserve loads clamp rounds/reserve on `reload_ready`).
- Aim spread uses `CombatBallistics.spread_degrees/apply_spread_direction`
  (hip/ADS/move/crouch/bloom) and `locate_hit` hitboxes (head/torso/arms/legs)
  with `WW1TrenchMissionRules.player_hit_damage` (SMLE 46-62, G98 50-66 base,
  range falloff, zone multipliers). Hitscan shots also scan terrain height
  every 1.6 m for parapet/ground blocks and spawn pooled tracers/impacts.
- Player vitals use `WW1TrenchMissionRules.PlayerVitals`: 100 health, no
  passive regeneration, friendly fire rejected, downed at 0 with a 12 s
  bleed-out timer; solo bleed-out fails the mission (`bled_out`). Grounded
  Space jump is implemented (playtest revision); optional
  `try_revive_support(health)` is the co-op host hook.
- Shots/melee/grenades resolve only against the opposing side; self-grenade
  and dugout blast hazards are bounded by distance.

### 3. Enemies, waves and combat readability

- Uses the committed 8 enemy archetype records (`british_*`/`german_*`:
  rifleman, bomber, sniper, signaller acting as leader) from
  `game/data/enemies.json`: health, speed, vision/hearing range, FOV,
  preferred range, accuracy/perception, weapon and damage scale.
- Initial assault defenders: 17 soldiers distributed on enemy nodes from
  sector `defenders` counts (Fire Bay I/II 3 each, Traverse 2, Dugout position
  1, Strongpoint 6, Listening Post 2) using role patterns (rifleman, bomber,
  sniper, signaller) and snapped walkable trench anchors.
- Defense: deterministic `WW1TrenchMissionRules.DEFENSE_PROBE_SCHEDULE` spawns
  three probes at 18 s / 68 s / 118 s into the assault phase (3+3+4 = 10) from
  enemy `sap_head` / communication trench lanes toward front bay I, traverse
  and strongpoint. They advance across NML, contest hold nodes for 3 s
  uncontested and call `WW1SectorRules.breach_node`; losing all three nodes
  fails the mission with `line_breached`.
- Counterattack waves come from `ww1_sector_rules.gd` `wave_spawned` events
  (assault 4/6/4, defense 6/8/12) using seeded lane picks; spawn points are
  clamped to ~94 m approach from their target so waves engage inside the
  counterattack window; repelled waves despawn on `wave_repelled` and never
  exceed the 24 active cap (probe/soak measured maxima 12-17).
- Enemy visuals (`game/src/ui/trench_enemy_actor.gd`): cached GLB templates
  (`GLTFDocument` parsed once per faction/LOD; instantiated via
  `duplicate(Node.DUPLICATE_USE_INSTANTIATION)`), distance LOD swap (LOD0 <=15 m,
  LOD1 <=35 m, LOD2 beyond; LOD0/1 cast shadows, LOD2 off), shared
  `ww1_animation_library.res` driven by an `AnimationTree` BlendSpace1D
  locomotion/crouch blend + world GLB rifle in the animated skeleton, and the
  `SoldierPoser` two-handed `weapon_fit` arm IK overlay for the nearest up to
  8 actors within 24 m (farther actors skip GDScript IK). Dead actors play the
  shared `death_front` clip for up to 2.6 s and are cleaned up after 26 s.
  The polish pass adds weapon recoil kick on enemy fire, per-actor initial
  advance desync, and varied defender crouch/home-yaw offsets so staged and
  live defenders read as individuals rather than clones.
- AI (playtest-3 fairness rewrite): holds trench posts facing the threat;
  detection by close proximity, vision cone/range + stepped terrain
  line-of-sight, or hearing player gunfire; **discovery is no longer instant**
  — each enemy accumulates `awareness_t` at a stance/noise-dependent rate
  (`enemy_awareness_rate`) toward a distance/role-dependent discovery delay of
  **0.60-1.50 s** (`enemy_discovery_delay`), then aims for a role/distance
  settle ramp (`enemy_aim_settle_time` **0.65-1.60 s**) before any shot; the
  first shot at a target is heavily penalised (`ENEMY_FIRST_SHOT_MISS_MULT`
  0.30) and near misses precede hits. Hit chance
  (`WW1TrenchMissionRules.enemy_hit_chance`) is a smooth function of distance
  (role-preferred/far falloff), aim ramp (`enemy_aim_accuracy`, 0.10 floor),
  total exposed/linger time after discovery, target stance/movement/sprint,
  skyline exposure (+12%), and suppression (up to x0.55 accuracy); caps are
  0.65 exposed / 0.60 covered. Suppression pauses fire, ducks/slows the enemy
  and resets aim. Ducking/hiding resets aim after 0.35 s and first-shot state
  after 1.2 s, so ducking/moving/cover solves exposure. Enemy shots route
  through one `resolve_incoming_shot(payload)` boundary that resolves
  tracer/muzzle flash/smoke, seedable miss offset, whiz/crack near-miss audio
  (with delayed far report beyond 35 m), near-miss suppression vignette and
  `player_damage_for_hit` (`damage * 1.25`, pistol x0.72); ballistic stream can
  swap projectile flight inside that helper. Same-timestamp enemy gunfire is
  capped to leave at least 1 HP (no same-frame lethal volley); player vitals
  still down at 0 HP and solo bleed-out fails the mission. Bombers throw a
  pooled arc grenade at 7-23 m; pistol signallers use shorter range/faster
  cadence; attackers advance with separation, stop to fight when they have LOS
  inside preferred range, and probe/wave units contest hold nodes. Dead/hit
  enemies alert neighbours and are suppressed; mission RNG streams (`rng_ai`,
  `rng_combat`, `rng_vfx`, player `rng`) are seeded and snapshotted with
  awareness/aim/shots/suppression/lost-LOS timers.
- Friendly fire is disabled for both sides (enemy shots/grenades only hurt the
  player; player shots/grenades only hurt enemies).

### 4. Sector mission loop

- `game/src/rules/ww1_trench_mission_rules.gd` (pure rules) + the mission
  controller drive `WW1SectorRules` state from `sector_ancre_juniper.json` and
  `missions_ww1.json`:
  - **Over the Top (assault):** 50 s prep -> 135 s creeping barrage
    (`barrage_line_m` drives pooled shell impacts/smoke/flash along the line
    every 0.12 s with throttled artillery audio; shell-cut wire opens from a
    `wire_gap_open` event; zero-hour/barrage-lift banners/order cues) -> up to
    420 s assault: clear Fire Bay I, bomb the dugout (charge plant/fuse +
    explosion damaging nearby defenders/player), clear Traverse, clear Fire Bay
    II, clear+capture the Strongpoint (50 s action) -> 20 s consolidate ->
    24 s counterattack warning (red flare smoke FX + order cue) -> three timed
    wave windows (44/52/38 s repel, delays 30/26 s) -> 20 s relief -> victory
    `relief_handover`.
  - **Stand-to (defense):** 60 s prep -> 180 s probe phase (three deterministic
    NML probes) -> 90 s consolidate -> 15 s counterattack warning -> 70/80/95 s
    repel windows (delays 25/20 s) -> 60 s relief -> victory `relief_handover`.
    Losing all hold nodes fails `line_breached`; ignoring probes entirely is a
    legitimate loss path.
  - Timeouts: 900 s/840 s mission clock (`timeout`) and 420 s assault
    objectives clock (`phase_timeout`); phase events update banners, HUD,
    wire state, wave/relief markers and result summary; result overlay shows
    time, objectives, enemy kills, shots/hits/accuracy, wounds/health and waves.
- Objective interactions require standing within the snapped objective radius
  (plus grace), no living defenders within radius+1.5 m for node objectives,
  and holding E in an allowed phase; leaving/releasing cancels node/wire/dugout
  actions. `_interact_hold_consumed` requires releasing E after an action
  completes so finishing an objective next to a ladder does not auto-climb.
  Wire cutting uses
  `begin_wire_cut` (9 s); the strongpoint clear/capture emits `node_cleared` at
  38 s and `node_captured` at 50 s.
- **Snapshot / host-authority hooks:** `get_snapshot()` / `get_mission_state()`
  return schema `janus-ww1-trench-mission-snapshot-v1` containing the sector
  snapshot, player snapshot (vitals, transform, weapon/timeline stance,
  reserve/grenades, inputs/accumulators, RNG state, movement snapshot),
  snapshotted enemy specs (role, pos, yaw, health, group/state/target, alert/
  aim/cooldown/capture timers, last seen), RNG streams and mission stats.
  `restore_snapshot()` / `apply_snapshot()` rebuild state deterministically
  (in-flight weapon actions settle to hip/ADS ready stance). Verified replay
  equality after 3 s of movement+ADS+2 shots from a restored snapshot
  (excluding cosmetic audio seed counter). `validate_remote_action(peer_id,
  action)` is the host validation hook for future ENet actions.
  `try_revive_support()` is the co-op revive hook; solo uses the bleed timer.
- **Audio (Playtest-2 soft mix + minimal ambient):** `WW1AudioRuntime` is
  instantiated by the Feel Lab audio bridge on the FP camera listener. Player
  timeline events (fire close+tail — removed the duplicate bolt mechanical
  shot layer; bolt/casing/reload/dry click/footsteps/landing/melee/grenade)
  dispatch through `feel_audio.gd` with lowered gains and runtime
  cooldown/concurrency thinning for repeated bolt/reload/gear/UI foley; the
  mission adds `AudioRules.MISSION_EVENT_TRIM_DB` (-3 dB) to its 2D/3D event
  calls (enemy fire, impacts, explosions, phone/click/paper cues). **No
  constant ambient/wind beds and no detail emitters are active in the trench
  runtime** (`set_ambient_profile({})`, `set_detail_emitters([])`; manifest
  bed assets remain for future packs at `-6 dB` event trim / `-12 dB` bus
  trim). Atmosphere is **intermittent, deterministic, soft distant
  artillery** (`artillery.distant.boom`, first delay 2.5-4.5 s then 8-16 s
  randomized via `AudioRules.atmospheric_interval`, 3D across the front) plus
  **sporadic distant battle texture** (far SMLE/G98/MG shots or far grenade
  every 22-44 s, first 7-12 s, `-2/-4 dB` extra gain), and the creeping
  barrage emits sparse `artillery.distant.boom` at >=2.4 s intervals instead
  of 0.34 s near-gun spam. `ww1_audio_manifest.json` + `bus_layout.py`
  implement the soft mix: top-level trims (Master -2, Music -8, SFX -4,
  Ambient -12, UI -8 dB in `AudioRules.BUS_MIX_TRIM_DB`), sub-bus trims
  (Weapons -2.5, Explosions -3.5, Foley -4.0, Impacts -4.5, DistantBattle
  -3.0, Occluded -12), low-pass filters (DistantBattle 1.1 kHz, Weapons 6 kHz,
  Explosions 3.8 kHz, Foley 4.2 kHz, Impacts 4.8 kHz, SFX 8.5 kHz, UI 5.2 kHz,
  Ambient 2.6 kHz, Music 4.5 kHz, Occluded 800 Hz), slower-attack / longer-
  release compressors, damped random volume/pitch, lower event concurrency
  caps and unit-millisecond cooldowns, and reduced reverb zone wet amounts
  (trench 0.22 / dugout 0.32 / ruins 0.28, reverb buses -6 dB). Smoke probe
  verified 213-asset preload, 17-bus graph, Master HardLimiter ceiling -1 dBTP
  `hard_cap_ok`, 0 missing assets, 0 active beds/detail emitters, soft bus
  trims/low-pass, and 2 periodic artillery + 1 distant battle event per
  4-combo case. No audio assets were added/replaced/synthesized (asset
  hashes/provenance unchanged); **manual listening QA remains pending**.
- **FX (`trench_fx.gd`):** pooled 24 tracers (thinner 0.006/0.009 radius),
  128 soft camera-facing billboard smoke/dust puffs (pooled QuadMesh with a
  runtime-generated 64x64 soft radial cloud texture, per-slot material, no
  per-frame allocation), 8 muzzle flash meshes + shadowless omni lights;
  separate pooled gun-smoke puffs are spawned from the player muzzle and enemy
  fire alongside short tracer segments; artillery impacts/explosions spawn
  clusters of smoke puffs + flash; grenades use 8 pooled sphere meshes. The
  major visual revision replaced the opaque faceted sphere puffs with soft
  billboards and raised the puff pool to keep zero-hour creeping-barrage smoke
  dense instead of recycling early.
- **HUD (`trench_mission_hud.gd` + `trench_compass.gd` + guidance overlay/marker):**
  khaki/brass palette; top-left objective card with phase/mission/side kicker,
  live objective headline/distance/action hint, numbered checklist and optional
  row; 420x66 compass strip with cardinals/intercardinals, active/secondary
  objective diamonds with index/range and edge stagger, and rust contact ticks;
  phase clock + wave/barrage/probe/counterattack readout; bottom-left
  health/stamina/status (WINDED only <=25 % max or exhaustion/cooldown),
  bottom-right ammo/reserve/state, centre hit marker, prompt pill, zone badge,
  subtle 3D beacons/perimeter rings, screen-space pointer, damage/low-health/
  zone edge-glow vignette shader, structured briefing and debrief cards.
  Mission-specific phase banners and next-objective subtitles replace the old
  generic copy; the gameplay HUD is hidden while briefing/result overlays are
  up; debrief reports real simulation stats with shade alpha 0.62. No permanent
  reticle dot; captured/verified at 1280x720, 1600x900 and 1920x1080.

### 5. Mission guidance, waypoint markers and objective spaces (2026-12-28 playtest fix)

- **Objective card (top-left):** phase/mission/side kicker, a large current
  objective headline (`2/5 BOMB THE DUGOUT`, `DEFEND FIRE BAY I`,
  `REPEL WAVE 1/3`, `RELIEF HANDOVER`), a live distance/phase line
  (`FOLLOW THE BRASS BEACON · 23 m`, `WAIT FOR ZERO HOUR 00:42 · 179 m`), a
  1-2 line action hint per objective (clear defenders -> HOLD E / plant charge
  -> stand clear / capture then hold), and a numbered checklist: assault rows
  show `✓` done, `▸` active, `·` pending; defense rows show `✓ HELD`,
  `! UNDER ATTACK`, `× LOST`; a distinct dim `OPTIONAL · Cut the south wire`
  row appears while the assault south belt is intact. The card grows with the
  checklist and never overlaps the compass, banner or bottom prompt pill.
- **Objective sequencing:** pure `ww1_guidance_rules.gd` selects the assault
  active objective as the first incomplete step in route order (Fire Bay I ->
  Bomb the Dugout -> Traverse -> Fire Bay II -> Strongpoint -> hold/repel
  counterattack waves -> relief). Defense prioritizes a threatened/under-attack
  hold point (skipping lost points), then an approaching/next-wave target, then
  the first held point; all three hold points appear on compass/checklist.
  Completing a clear/capture/dugout objective shows `Next: <objective>` in the
  banner, and the phase banners were rewritten with explicit mission/side copy.
- **Briefing:** concise mission/side summary, numbered 6-step assault or
  4-step defense route, and a compact controls block (`WASD / Mouse / Shift /
  C / LMB / RMB / R / G / V / E hold / Esc`, first click captures mouse);
  briefing duration 10.5 s. `show_briefing` keeps its 4-argument probe form
  with an optional 5th steps argument.
- **3D markers (`trench_waypoint_marker.gd`, 4 pooled slots):** subtle thin
  brass/rust beacon shaft (depth-test disabled so it reads over trench walls),
  a small distance-scaled octahedron glyph, a compact billboard `Label3D`
  with objective + distance, and a small pulsing ground ring. Primary markers
  are gold, danger markers rust, secondary defense hold markers/lane gap dimmer
  and smaller; the assault also shows a dim `WIRE GAP · LANE TO FIRE BAY I`
  marker while still on the near side of the enemy wire. Marker geometry is
  deliberately small/thin and sits above the objective so it does not hide
  enemies or trench detail.
- **Objective spaces/zones (new feedback):** every active objective defines a
  circular space from its node/dugout radius (+0.8 m; relief 6 m; defense hold
  radii; assault clear/bomb/capture radii) plus an NML corridor between the
  front lines (8 m from own line to 22 m before enemy line). Playtest-2 round 2
  expanded the node radii (sector JSON + `mission_zones` standards): Fire Bays
  I/II **12 m** (guidance zone 12.8 m), Traverse **10 m** (10.8 m), Strongpoint
  **15 m** (15.8 m), dugout position 8 m, front line 7 m, support 6 m, rear 5 m,
  listening post 7 m; defender/breach/contest checks and guidance rings use the
  same expanded radii. A subtle 3D ground
  perimeter ring (`ObjectiveSpacePerimeter`, thin depth-tested torus at zone
  radius) is shown when near/inside the active space. Entering the objective
  space hides the active beacon shaft/glyph/label/pointer (so the fight is
  unobstructed), strengthens/pulses the perimeter ring, fades in a small
  bottom `IN OBJECTIVE AREA · <name>` badge, and applies a soft brass (or rust
  when contested) edge-frame glow in the vignette shader. NML shows a lower-key
  `CROSSING NO MAN'S LAND · FOLLOW THE BARRAGE` (assault) / `IN NO MAN'S LAND
  · WATCH FOR PROBES` (defense) badge/edge glow without a perimeter ring.
  Headless smoke telemetry asserts outside -> inside -> outside zone membership
  and marker/pointer transitions for all 4 mission/side cases; the guidance
  probe records `zone_inside`/`zone_kind`/`zone_label` per shot and checks
  outside/inside expectations.
- **Screen-space pointer (`trench_guidance_overlay.gd`):** projects the active
  objective above the target (3.2 m anchor when outside, hidden when inside).
  On-screen shows only a small single chevron + small outlined distance text
  (no pill); off-screen/behind clamps a smaller arrow to a HUD-safe rectangle
  with an inward-tucked compact label pill; behind targets point left/right to
  the nearer shoulder; safe margins keep it clear of the top-left card and
  bottom HUD. No permanent centre reticle.
- **Compass (`trench_compass.gd`, 420x66):** backed field strip, N/E/S/W
  cardinals + intercardinal labels, 5/15-degree ticks, active objective filled
  diamond with index · range and secondary hollow markers, edge-clamped marker
  staggering + off-strip chevrons (active drawn last), and rust contact
  triangles for up to 2 distinct nearby hostile bearings.
- **Prompts/wire/defense guidance:** prompts appear from just outside the
  action ring (`MOVE INTO THE RING — HOLD E TO CLEAR`, `MOVE TO THE DUGOUT —
  HOLD E TO PLANT CHARGE`), show `CLEAR THE DEFENDERS FIRST — <objective> (n)`,
  wait timers (`WAIT FOR ZERO HOUR 00:42`, `WAIT FOR BARRAGE TO LIFT`), live
  charge/fuse countdowns (`PLANTING CHARGE...`, `CHARGE PLANTED — STAND CLEAR`),
  pending/intact wire belt messages, and defense pressure prompts (`ENEMY
  TAKING FIRE BAY I — STOP THEM NOW`, `<POINT> UNDER ATTACK — CLEAR THE
  ATTACKERS`, `DEFEND <POINT> — KEEP THE ENEMY OUT OF THE RING`).

### 6. First-person reload presentation pass (2026-12-28 playtest fix)

- **Pose and motion:** G98 reload now rolls clockwise (`-33 deg`) to expose the
  receiver/clip guide to the right hand instead of crossing the rifle across
  the screen; SMLE uses a moderate `-48 deg` cant with lower anchor. Both
  reloads blend through a quintic eased `reload_pose` envelope (0.34 s lower /
  0.40 s raise instead of the old 0.16/0.22 s snap) plus phase-targeted
  additive dip/roll/yaw/forward offsets (SMLE 8 phases, G98 7 phases) so the
  weapon moves naturally instead of holding one static pose.
- **SMLE detachable magazine:** the right hand releases the grip with a
  half-open finger blend (no splayed reset), opens the bolt, moves to the
  magazine, pulls the old magazine down (visual 1.5x drop with tumble while
  the hand releases), travels to a visible right-belt pouch, fetches a fresh
  magazine at 42% of `mag_fetch`, carries it up a curved arc to the pre-insert
  pose, seats it in `mag_insert`/`mag_seat`, moves to the bolt handle, closes
  the bolt and returns to the trigger grip. IK/contact anchors match at each
  hand-off (no frame jump at pouch/pre-insert/seat).
- **G98 stripper clip:** the clip prop starts at a right-belt position while
  the right hand reaches it (first 25% of `clip_guide`), then rides with the
  hand up to the receiver guide with a smooth arc/tilt; `clip_insert` pushes it
  down; `round_push` advances rounds and hand pressure monotonically (removed
  the old per-round sawtooth hand snap); `clip_eject` holds briefly then flicks
  the empty clip up/out while the hand moves to the bolt handle for
  `bolt_close` and the return to grip.
- **Rules/ammo unchanged:** exact timings remain SMLE 2.45 s / G98 2.62 s with
  all existing reload events/audio hooks/order, reserve plan applied only on
  `reload_ready`, early cancel window + committed denial unchanged. Telemetry
  sensors/telemetry fixtures were regenerated (`109 checks/weapon`, 0 failed).
- **Verification:** `tests/unit/ww1_reload_presentation_test.gd` (3 tests:
  phase/event order, timings, eased pose envelope no-snap, ammo/clip state,
  cancel/commit) and the extended `ww1_feel_manip_runtime_test.gd` (phase order,
  observed duration, weapon translation <=0.03 m/frame, rotation <=9 deg/frame,
  wrist <=0.06 m/frame, contact/IK bounds, ammo refill, exact hip-pose return).
  New `lookdev/trench_runtime/mission_reload_probe.gd` drives one real shot +
  real R reload on the actual mission for British SMLE and German G98 at
  1920x1080, records HUD-visible phase/ammo/reserve per frame and builds 12-frame
  contact sheets + JSON per weapon and combined.

### 7. Playtest-2 round-2 movement, zones, enemy top behavior and ambient battle (2026-12-28)

- **Trench movement smoothing/collision:** player capsule reduced from 0.4 m
  to **0.30 m radius / 0.60 m diameter** (`WW1MovementRules`,
  `WW1TerrainField`, Python `ww1_movement.py`, `ww1_standards.json`,
  machinery fixture/builder); terrain validation uses an asymmetric wall-only
  capsule ring (`capsule_clear_of_rise`) instead of a symmetric ring height
  diff, so center floor positions are not rejected merely because a wall/parapet
  is within 0.30 m. Grounded horizontal movement allows stepping off ledges and
  falling, walks at full speed through 1.18 m trench floors and fire bays, and
  uses progressive angular wall glide (18-90 deg candidates) around terrain
  doglegs/traverse corners while tall kit props (barrels/crates/parapets)
  remain solid blockers (`_can_occupy(..., ignore_kit)` distinguishes terrain
  vs kit blocking). Landing on a steep terrain wall (>46 deg) does not stick:
  airborne wall contact drifts downhill while continuing to fall, and grounded
  steep slopes slide downhill. Kit collider support/blocking remains exact and
  big props block on center (barrel 0.76 m contact distance).
- **Ladder descent + upper level:** ladder traversal camera facing is reversed
  for descent (faces into the trench/ladder and looks down at the rungs) while
  the mount/climb/dismount body offset stays on the trench side; landing targets
  resolve onto standable support (ladder base firestep/floor), traversal state
  cleans up, and movement works immediately after dismount. Upper-level/top
  movement is smooth along parapets/open ground; stepping or jumping off the
  upper level into a trench works without the ladder (including where a ladder
  exists).
- **Fall damage:** pure rules `WW1MovementRules.fall_damage` / Python
  `fall_damage` and `ww1_standards.json` `movement` fields: safe fall height
  **1.8 m**, then **14 damage per metre**, capped at **60**, clamped to leave
  at least **1 health** (falls injure/never directly down or kill; friendly
  fire stays disabled). `trench_player.gd` tracks peak airborne height, lands
  with existing dip/audio, and applies fall damage via `take_damage(...,
  "environment_fall")`; snapshot persists `fall_peak_y`. Trench drops (~2.1-2.6 m)
  deal light ~4-11 damage; jumping off the parapet (~3.3-3.4 m drop with apex)
  deals ~21-23 damage; landing settles/grounds normally.
- **Expanded hold/objective zones:** see section 5; defense hold/breach/
  guidance zones are now fire bays 12 m / traverse 10 m / strongpoint 15 m
  (zones +0.8 m), enemy breach remains 3 s inside the larger ring, and assault
  clear/capture follows the same node radii. `sector_ancre_juniper.json` both
  sides mirrored, `mission_zones` standards validated against data
  (`tools/validate_standards.py`), guidance ring/badge alignment verified in
  `mission_movement_probe.gd` (11/12.7 m inside, 13.6 m outside at bay I;
  defense bay I 12/12.7 inside, 13.6 outside).
- **Enemy upper-level/return fire/cover:** `_terrain_cover_at` classifies
  trench/cover vs open top using 4 cardinal 2.6 m ground-rise samples (cached per
  enemy until moved >0.3 m). Defenders spawn biased into cover (min defender
  cover >0.45) and never leave their trench posts (home drift 0). Wave/probe
  advances use deterministic waypoint routes through own communication/support
  trenches, crater lanes and the hold point, spawn nudged to nearby cover, and
  are limited to **4 exposed wave/probe runners at once** (others hold crouched
  in cover). Exposed runners move slower/crouched, pause periodically to aim/
  fire, take **+25% player-shot damage** (no cover), and are visibly exposed;
  the cap is enforced in `mission_gameplay_probe` (`max_exposed_runners <= 4`
  in assault and German defense-loss runs). When the player is exposed on the
  top/parapet/open ground (`_is_exposed_pos` true; false in trench floor),
  alerted enemies spot the skyline silhouette from wider arcs/range (<=62 m,
  LOS-checked), stagger a reaction volley, fire more often (cooldown x0.78,
  settle x0.90, range +16 m) and use exposed-target hit chance (+12% factor,
  cap 0.92) with mixed suppression bursts (30% aimed, 70% at 35% hit chance) so
  standing in the open near defenders is dangerous but not instantaneous:
  probe at ~8-14 m from the strongpoint's six defenders takes first damage
  ~1.0 s and is downed within ~6 s if standing in the open. Defenders remain in
  cover (drift 0, min cover 0.47). Friendly fire stays disabled.
- **Ambient/background battle layer (`game/src/ui/ambient_battle.gd`):**
  deterministic seeded layer (separate RNG, no mission snapshot/gameplay RNG
  impact): **16 ambient soldiers** — 6 friendly player-side cosmetic actors plus
  an **opposing 10-man garrison** (6 in opposing trench bays/traverse/
  strongpoint/parapet + 4 forward ridge outpost pickets placed on the NML
  crest visible from own fire bays because the high central NML ridge hides the
  main opposing trench from own parapet; ordered by LOD1 friendly/LOD2 enemy,
  shadows off, ~20 Hz visual advance throttle). Lightweight engage/duck/move/
  down-respawn state machine with shouldered aiming, bursts (muzzle flash +
  short tracer + recoil kick), cover repositioning, relocation and occasional
  down/respawn (16-28 s interval, 8-14 s respawn). **Playtest-3:** the opposing
  garrison is a real threat: on exposure (peeking on own parapet, standing on
  top, or NML) it accumulates awareness toward the 0.60-1.50 s discovery delay,
  peeks/aims through an 0.85 s settle ramp, fires single shots through the
  mission `resolve_incoming_shot` boundary (muzzle flash/tracer/whiz/crack near
  player, capped 0.22 long-range hit chance, first-shot penalty), ducks
  0.9-1.8 s after each shot, relocates when not engaged, can be suppressed
  (duck/aim reset + suppression factor) by player shots near its position, and
  is killable by player hitscan (48 HP, separate `garrison_kills`,
  10-16 s replacement respawn; not counted in mission `kills`). Friendly
  ambient actors remain cosmetic and never damage the player. Neither side
  enters the mission `enemies` roster, counts as mission enemies, clears/
  breaches/contests objectives or changes wave/probe counts; garrison damage
  goes only through `resolve_incoming_shot` (ambient never calls
  `take_damage`). Distant battlefield spectacle pools 16 tracer streaks + 16
  flash spheres (`ambient_battle.gd` own pools, no new nodes per shot) and
  reuses `trench_fx` distant puffs/flashes for periodic shell bursts
  (2.5-5.2 s), smoke columns, tracer arcs/crossings and flares (14-24 s); music
  beds unchanged. Audio hooks reuse existing event ids: ambient near shots use
  `weapon.smle.fire`/`weapon.gew98.fire` (throttled, low gain), garrison
  player-directed shots use mission FX/audio + whiz/far report, distant shell
  bursts use `artillery.distant.boom` (soft, gated), layered over the #188
  intermittent `_update_atmosphere` schedule without re-adding ambient beds or
  detail emitters. Ambient actor visuals are separate from ADS/hip/weapon pose
  code. Headless determinism case proves two same-seed runs match exactly;
  Forward+ 1080p NML bench after playtest-3: 16 actors, **avg 13.7 ms / p95
  14.78 / p99 16.27** (baseline no-ambient 14.97 ms), draws max 360, primitives
  max 1.84M; headless ambient probe avg 6.79 ms (p95 8.97 ms) update, active
  nodes ~1,017 in split/2,161 soak (<=2,800), code paths keep soak cap/FX/node
  checks green.
- **Tests/probes/evidence:** new `tests/unit/ww1_playtest2_movement_test.gd`
  (4 headless tests: capsule/fall curve, sector zone radii, movement standards
  + ambient script contract, exposed hit-chance bonus), updated movement
  pure/parity tests + fixtures, `mission_controls_probe.gd` (0.30 m wall bound,
  barrel still solid block), `mission_gameplay_probe.gd` (max 4 exposed
  runners + defender drift/cover telemetry; full 6 case suite), new
  `lookdev/trench_runtime/mission_movement_probe.gd` (headless + Forward+
  1920x1080 shots: trench walk zero-stall telemetry across five bay/traverse
  segments, top-edge walk, ladder up+down telemetry, step-off/fall damage,
  jump-off edges x3, hold-zone guidance, exposed return fire; ladder descent
  rendered), new `lookdev/trench_runtime/mission_ambient_probe.gd` (headless
  split/near-enemy safety/objective-isolation/determinism + Forward+ 1080p
  shots + perf bench). Evidence outside repo under
  `...\lookdev-shots\playtest2\movement\` (`movement_probe.json`,
  `movement_visual.json`, `shots\`, `ladder\`, `ladder_up.json`,
  `controls.json`, `gameplay.json`, `smoke.json`, `flow.json`, `soak.json`,
  `guidance\`, `ambient\ambient_probe.json`,
  `ambient\ambient_visual.json`, `ambient\shots\`, `ambient\bench_1080.json`).
  **Manual interactive playtest QA, external review, and Gates 1-5 remain
  pending.**

### 7b. Playtest-2 feel/audio pass (2026-12-28)

- **Audio soft mix:** bus/event mix trims, low-pass smoothing, longer-attack
  compressors, reduced reverb wet, damped random variation, lower concurrency
  caps and cooldown/debounce thinning are implemented in
  `tools/ww1_audio/audio_spec.py` (`soft_mix_event`), `tools/ww1_audio/
  bus_layout.py`, the committed `ww1_audio_manifest.json` and runtime
  `ww1_audio_rules.gd`/`ww1_audio_runtime.gd`; `feel_audio.gd` maps shot fire
  to close+tail only (no duplicate bolt layer) and lowers footstep/landing/
  foley gains. Mission `_play_2d/_play_3d`, barrage audio and whiz calls apply
  the mission trim; `_setup_ambient` now sets an empty ambient profile and no
  detail emitters; `_update_atmosphere` schedules deterministic intermittent
  distant artillery (2.5-4.5 s first delay, 8-16 s intervals) and sporadic
  distant far battle texture (7-12 s first delay, 22-44 s intervals) with
  deterministic per-event offsets; the creeping barrage plays low-passed
  `artillery.distant.boom` at >=2.4 s intervals (was 0.34 s near gun layers).
  Snapshot extras/restore persist atmospheric timers/counters so snapshot
  replay equality stays exact.
- **ADS/hip pose:** shared `feel_rig.gd` calibrated sight anchors (see section
  2) and `trench_player.gd` measurement helpers; `mission_smoke_probe.gd`
  asserts ADS screen alignment/eye relief/hip yaw+pitch on the real mission,
  and `mission_ads_hip_probe.gd` renders/asserts both sides at
  1920x1080/1600x900/1280x720.
- **Tests/evidence:** `ww1_audio_runtime_test.gd` adds soft-mix manifest/
  standards/bus-filter/cooldown/cadence assertions and updated pool/reverb
  tests; `ww1_feel_lab_fixture_test.gd`/`ww1_feel_audio_integration_test.gd`/
  Feel Lab telemetry cover the trimmed fire/bolt/reload/shot audio and
  calibrated ADS/hip poses (124 checks/weapon, fixtures regenerated);
  Python `test_ww1_audio_manifest.py` asserts the committed manifest/buses/
  events match the soft-mix policy and `ww1_standards.json` mix profile;
  `tools/validate_standards.py` validates `audio.mix_profile` and
  `weapon_feel`. **Manual listening QA and manual visual sign-off remain
  pending.**

### 7c. Playtest-3 trench combat/peek/AI fairness/opposing garrison pass (2026-12-28)

- **Peek over parapet & shoot across NML (`trench_player.gd`, `trench_mission.gd`):**
  the sandbag parapet at the Juniper fire bays tops out ~5.8 m while the trench
  floor is ~3.1 m, so normal stand eye 4.7 m / crouch 4.35 m cannot see over it
  and muzzle 4.65 m is blocked. New hold-`Q` peek raises the camera eye to
  **3.10 m above feet** with +0.22 m forward / +0.10 m right shoulder lean over
  0.16 s (`PEEK_EYE_HEIGHT`, `PEEK_FORWARD_LEAN_M`, `PEEK_LATERAL_LEAN_M`,
  `PEEK_TRANSITION_S`), placing the bay-2 eye at 6.30 m and muzzle at 6.15 m
  (0.49 / 0.34 m over the 5.815 m parapet; positive eye/muzzle clearance across
  all twelve side fire bays/traverse/strongpoint/listening posts (6 per side)
  after mirrored German tests). Overhead clearance (`_peek_clearance_available`) prevents
  peeking through dugout lintels; crouch hold wins over peek and release/duck
  lowers profile. `is_peeking()` (blend >0.35) marks the player exposed to
  mission AI and the opposing garrison even while feet are in the trench.
  Peeking blocks sprint/jump, keeps ADS/fire/reload/melee, and camera/eye/muzzle
  use `_eye_local_offset()`. Hitscan shots now originate at `muzzle_world`
  (matching tracer origin) instead of eye, so no own-parapet self-block.
- **Hold-to-crouch:** `C`/`Ctrl` are hold-to-crouch (`crouch_held`; player
  snapshots/hardware key down/up tracking; virtual input no longer cleared as a
  one-frame edge); releasing stands only when `_stand_clearance_available`
  clears overhead kit colliders, otherwise stays crouched. Jump/crouch/sprint
  constraints and ladder/vault behavior unchanged; HUD shows `CROUCH`/`PEEK`/
  `STAND`. Briefing/controls copy (`ww1_guidance_rules.gd`, `story_copy.gd`),
  Field Manual reference, onboarding objectives step, README and docs updated.
- **Opposing trench/ridge garrison (`ambient_battle.gd`):** 16 actors = 6
  friendly cosmetic + 10 enemy-side garrison: **6 in the opposing trench
  line** (bays/traverse/strongpoint/parapet picks) and **4 forward ridge
  outpost riflemen** on the NML crest that are actually visible/shootable from
  own fire bays because the central NML ridge blocks sight of the opposing
  trench until cresting. Garrison accumulates awareness/discovers in 0.60-1.50 s,
  peeks/aims 0.85 s settle, fires via mission `resolve_incoming_shot` (single
  boundary for ballistics stream) with visible mission muzzle flash/tracer/
  smoke, whiz/crack and near-miss vignette, ducks 0.9-1.8 s after each shot,
  relocates when not engaged, and can be suppressed (`suppress_near`,
  `suppressed_t`/duck, `resolve_incoming_shot` suppression factor) or killed
  (48 HP, `apply_garrison_hit`; `garrison_kills` separate; 10-16 s replacement
  respawn). They fire when player is exposed/peeking (probe: 20 shots / 4 hits /
  16 near misses in 12 s stationary peek, first damage 6.15 s, no down within
  12 s; crouched hidden behind parapet: 0 shots at player/0 damage over 8 s;
  NML exposed spot: both trench garrison and ridge pickets fire; German side
  mirrored 10 British garrison/6 friendly; 4 visible opposing from peek).
  Garrison never enters mission `enemies`/kills/objectives/waves/probes
  (probe: mission enemies 17 before/after, objectives 0 before/after, mission
  kills 0 after garrison kill, actor count stays 16).
- **AI fairness runtime probes (`mission_playtest3_combat_probe.gd`):** pure
  rules (`enemy_discovery_delay/aim_settle_time/aim_accuracy/awareness_rate/
  discovered/hit_chance` with awareness/first_shot/suppression args;
  `combat_fairness` standards validated) + runtime: close strongpoint
  defenders (exposed spot) fire 9 shots / 7 near misses / 2 hits in 6 s
  (5 near misses before first hit); first damage **2.13 s**, 2 s HP 100, hit ratio 0.22, downed 4.57 s
  (including bomber grenade) instead of old ~1.0 s/instashot; peeking bay-2
  garrison first damage 6.15 s, 9 near misses before first hit; hidden player
  safe. Unknown/snapshot replay (`mission_gameplay_probe`) remains exact.
  Evidence outside repo: temp `lookdev-shots/playtest3/combat/` (`peek_probe.json`,
  `peek/peek_probe.json`, `peek/shots/peek_01..06_1920x1080.png`,
  `ambient_bench_1080.json`, controls/gameplay/movement/ladder/smoke/soak/
  ambient/flow JSONs). Forward+ 1080p ambient bench: 16 actors, avg 13.70 ms /
  p95 14.78 / p99 16.27 ms, draws 360, prims 1.84M (all pass); headless soak
  update avg 18.9 ms assault / 8.7 ms defense, max nodes 2,161; ambient probe
  update avg 6.79 ms (p95 8.97), max nodes 1,017. Manual interactive/visual/
  listening QA and Gates remain pending.

## Architecture

| File | Role |
|---|---|
| `game/src/ui/mission_flow.tscn/.gd` | Generic era-agnostic mission host: data-resolves runtime scene/options, instantiates/configures runtime via `configure_runtime(options)` (contract/era/mission/side/seed/flow mode/briefing), connects `mission_ready`/`mission_ended`, owns pause/resume/abort UI (era copy/theme tokens), maps normalized result through `MissionFlowRules.apply_result` to GameState progression/permadeath/journal/save, hands off to `results.tscn`. |
| `game/src/rules/era_registry.gd`, `era_context.gd`, `mission_runtime_registry.gd`, `mission_flow_rules.gd` | Data-driven era profile registry (`game/data/era_profiles.json`, `EraProfile`/`EraThemeTokens`), cached flow context + test registry override, mission runtime/flow scene resolution through profile runtime maps, normalized `janus-mission-result-v1` result/apply-to-state mapping + deterministic seed/runtime options. |
| `game/src/ui/trench_mission.tscn/.gd` | Mission scene/controller: async pocket world + player + FX + HUD load sequence, `WW1KitColliders` setup, sector rules loop/events, enemy AI/spawning, projectile/hitscan/melee/grenade resolution, interactions/traversal/wires (incl. ladder base/top hints), barrage/probe/wave scheduling, guidance/zone/waypoint updates, `ambient_battle.gd` setup/advance (`get_ambient_state`), snapshot/restore/host hooks, isolated probe-friendly args; minimal flow hooks (`configure_runtime(options)` maps mission_id/side/seed/flow_mode/briefing; `flow_mode` keeps briefing, skips window reconfigure, suppresses own result panel and Escape/click quit, still emits `mission_ended(result)`). Playtest-2 round 2 adds 0.30 m capsule/ledge/fall movement, expanded hold/objective radii, cover classification + waypoint routes + exposed-runner cap + exposed-player return fire, and the cosmetic ambient battle layer. |
| `game/src/ui/trench_player.gd` | First-person controller: camera stack, FeelRig/FeelAudio reuse, `mouse_look_delta`/`apply_look_input` right-turn fix, 180-stamina sprint, grounded Space jump/coyote/buffer/gating, 0.55 m step-up + `WW1KitColliders` support/blocking, 0.30 m asymmetric wall-only ring/ledge step-off/fall damage (`fall_damage`, `fall_peak_y`), terrain angular wall glide + downhill slide, smooth bidirectional ladder traversal (descent facing/camera fix) + rail-hand pose ctx, timeline input requests, reserve/grenade/bayonet handling, recoil/spread/crouch/landing, ADS/hip measurement helpers, vitals/death hook, player snapshot. |
| `game/src/ui/ambient_battle.gd` | Playtest-3 deterministic ambient/garrison layer: 16 seeded actors = 6 friendly cosmetic + 10 opposing garrison (6 trench line + 4 visible ridge outposts), LOD1/LOD2 shadows off ~20 Hz visual updates, engage/duck/move/down-respawn, garrison awareness/aim/fire/duck/relocation/suppression/kill/respawn through mission `resolve_incoming_shot`/`apply_garrison_hit`, own 16-tracer + 16-flash pools, distant shell smoke/flare spectacle, existing audio ids, no direct `take_damage`, never in mission enemy/objective/wave/probe counts. |
| `game/src/ui/trench_enemy_actor.gd` | Enemy presentation: cached GLB template duplicates, LOD0/1/2 swap, shared AnimationTree locomotion/crouch, weapon in hands, near-only SoldierPoser arm IK overlay, death clip. |
| `game/src/ui/trench_fx.gd` | Pooled tracer/flash/smoke/dust/explosion FX. |
| `game/src/ui/trench_mission_hud.gd`, `trench_compass.gd`, `trench_guidance_overlay.gd`, `trench_waypoint_marker.gd` | Objective-card HUD, briefing/result overlays, expanded compass, 3D beacons/objective-space perimeter rings, screen-space pointer, zone badge + soft edge-glow vignette. |
| `game/src/rules/ww1_guidance_rules.gd` | Pure guidance rules: assault/defense active objective sequencing, briefing route/summary/controls copy, distance formatting, pointer safe-rect layout, zone/corridor membership helpers. |
| `game/src/rules/ww1_trench_mission_rules.gd` | Pure rules: side mirroring, arena clamp, weapon profiles, reserve/reload plan, `PlayerVitals`, archetype rosters, wave roles, defense probe schedule, enemy hit chance/damage, player hit damage, mission snapshot build/validate. |
| `tests/unit/ww1_trench_mission_test.gd` | 10 headless deterministic tests (rules, vitals/no-FF/bleed/revive, enemy math, sector assault/defense both sides, movement/stamina/traversal/jump gating, mouse-look right-turn/non-inverted-Y semantics, weapon ADS/fire/bolt/reload/reserve/events, snapshot, file/scene contract incl. kit colliders + guidance/reload files). |
| `tests/unit/ww1_guidance_test.gd` | 6 headless tests: assault route sequencing, defense threat/lost priority, route/briefing copy per mission, distance formatting, zone + NML corridor membership, pointer on-screen/edge/behind/safe-rect layout at 1920/1600/1280. |
| `tests/unit/ww1_reload_presentation_test.gd` | 3 headless tests: SMLE/G98 reload phase/event order, exact timings, eased reload-pose no-snap envelope, clip/mag state, ammo refill on reload_ready, early-cancel/committed consistency. |
| `tests/unit/ww1_kit_colliders_test.gd` | 3 tests for committed kit collider loading/skipped wire+ladders, duckboard/firestep/crate step support + tall blocking, synthetic rotated/scaled OBB/cylinder/wire-skip support/overlap behavior. |
| `tests/unit/ww1_playtest2_movement_test.gd` | 4 headless tests: 0.30 m capsule + fall damage curve/validation, expanded sector hold/assault zone radii + standards sync, movement standards + ambient battle script contract (friendly cosmetic, enemy garrison threat/killable/shared boundary), exposed-target hit-chance bonus. |
| `tests/unit/ww1_playtest3_combat_test.gd` | 3 headless tests: hold-crouch/peek controls+briefing/Field Manual copy+player source contract, discovery delay/awareness/aim ramp/first-shot/suppression/distance/stance/movement fairness math, opposing garrison/standards/shared-shot-boundary contract. |
| `game/src/rules/ww1_kit_colliders.gd` | Deterministic kit collider/support proxy (manifest boxes/cylinders + instance transforms, exact vertical top, spatial hash; skips wire/ladder/revetment modules owned by wire/traversal/terrain). |
| `lookdev/trench_runtime/mission_controls_probe.gd` | Headless runtime probe: hardware+virtual look right/down signs, hold-to-crouch hardware C/peek Q key down/up + hold/release/stand/sprint-block and jump gating, 180 stamina/HUD/20 s exhaustion/36-point 2 s recovery, 0.94 m jump apex + hold/ADS/crouch/trench-wall gating (0.30 m capsule wall bound), fire-step 0.52 m/crate 0.32 m step-up, barrel volumetric block, no clipping; HUD status clean at 173/180, WINDED at 30/180 and exhausted/cooldown. |
| `lookdev/trench_runtime/mission_playtest3_combat_probe.gd` | Headless + Forward+ 1080p playtest-3 combat probe: peek eye/muzzle/parapet clearance + ADS shot kill of visible opposing garrison, crouched-hidden safe, stationary-peek fairness (garrison shots count/first hit 6.15 s/near misses/no down), close defender fairness (2.13 s first hit, 2 s HP 100, hit ratio 0.22), garrison kill/suppression/isolation, NML trench+ridge garrison fire, German mirrored garrison; writes JSON + 6 peek sequence screenshots outside repo. |
| `lookdev/trench_runtime/mission_movement_probe.gd` | Playtest-2 round-2 movement probe (headless + Forward+ 1920x1080 shots): five trench bay/traverse straight-walk zero-stall telemetry, upper-level top-edge walking, ladder up/down complete/smooth/movement-after telemetry, walk-off and jump-off fall heights/damage/landing, fall damage curve, assault+defense zone radii/guidance membership, defender cover/hold drift, player exposure vs cover, exposed-target return fire first-damage/damage; optional evidence shots (`trench_spawn`, `upper_level`, `ladder_top`, `ladder_down_mid`, `ladder_down_end`, `fall_midair`, `fall_landed`, `exposed_return_fire`, `defense_hold_zone_inside`). |
| `lookdev/trench_runtime/mission_ambient_probe.gd` | Playtest-2 round-2 ambient battle probe (headless + Forward+ shots/bench): 12-actor split/state/fire/shell/flare/down counts over 32 s, near-enemy no-damage/no-objective safety, assault objective/enemy isolation, determinism across same-seed runs, headless update/node bounds, 1080p NML perf bench (avg/p95/p99/draws/prims/baseline) + four Forward+ visual evidence shots. |
| `lookdev/trench_runtime/mission_ladder_probe.gd` | Headless ladder telemetry + optional Forward+ frame shots (start/mount/climb/mid/top step-off/exited): smooth per-frame step/yaw, aligned pitch/yaw, ladder blend/weapon hide, completion/no stuck. |
| `tests/unit/mission_flow_test.gd` (+ shared `game/tests/fixtures/multi_era/synthetic_era_profiles.json`) | 5 tests: era-registry-driven runtime/loading plan/config; victory/failure/death confirmation/bonus/side/mission `janus-mission-result-v1` mapping with persistence; synthetic `test_1918_front` routing/loading/result/theme/copy/selections without code changes; generic host runtime configuration/pause UI. |
| `lookdev/trench_runtime/mission_flow_probe.gd` | Headless end-to-end probe: native contract -> `mission_flow` -> real trench runtime configured from contract/seed -> real `_finish_mission` -> GameState/Results handoff for German assault victory and British defense line-breach failure. |
| `lookdev/trench_runtime/mission_smoke_probe.gd` | Headless 4-combo load/guidance/zone outside-inside-outside/movement/stamina/ADS/fire/bolt/reload-reserve-with-mid-reload-check/crouch/grenade/audio/snapshot probe with clean teardown. |
| `lookdev/trench_runtime/mission_gameplay_probe.gd` | Headless full-loop probe: assault both sides, defense victory, defense breach loss, friendly fire/bleed-out death, snapshot replay equality, wire collision/cut, ladder up+enemy ladder descent, real player-shot kill, defenders walkable, max exposed runners <=4 + defender home drift telemetry. |
| `lookdev/trench_runtime/mission_soak_probe.gd` | 60 s assault combat + 60 s defense wave soak; CPU update timing, cap/FX/node/grounding (terrain or kit support)/NaN bounds. |
| `lookdev/trench_runtime/mission_visual_probe.gd` | Forward+ 16-shot staged evidence capture at 1920x1080 / 1600x900 / 1280x720 (+ 2 contact sheets per resolution) and 6-station vsync-off perf bench. Staged shots use probe teleports/group placement plus probe-forced clearing of probe defenders for pacing, while enemies fire/aim through real mission AI and the result shot completes the real mission objective/wave loop. |
| `lookdev/trench_runtime/mission_guidance_probe.gd` | Forward+ guidance evidence: 18 staged shots at 1920x1080 / 1600x900 / 1280x720 (both missions and both sides: briefings, spawn, barrage NML, NML zone, dugout outside/blockers/plant, strongpoint outside/inside, counterattack, defense spawn/threat/inside-zone/counterattack) + 2 contact sheets/resolution + JSON of headline/sub/hint/rows/pointer/zone state, with outside->inside zone assertions. |
| `lookdev/trench_runtime/mission_reload_probe.gd` | Forward+ real-mission reload evidence: fires one round + real R reload for British SMLE and German G98 at 1920x1080, captures 12 frames/weapon with live HUD ammo/reserve, asserts phase order/timing/mid-reload ammo+reserve unchanged/refill at ready/no-snap bounds/return-to-hip, writes JSON + per-weapon/combined contact sheets. |
| `lookdev/trench_runtime/mission_ads_hip_probe.gd` | Forward+ real-mission ADS/hip evidence: for British SMLE + German G98 at 1920x1080/1600x900/1280x720 captures hip idle/walk/sprint and ADS idle/crouched-moving/fire frames, asserts calibrated sight line/aim point at screen centre (live error <=0.001 m, <=1% viewport), eye relief 0.20 m, hip yaw <=3 deg / pitch <=6 deg, sprint yaw <=15 deg/lowered, writes JSON. |

Dependencies reused: `WW1PocketWorld`, `WW1TerrainField`, `WW1SectorRules`,
`WW1MovementRules`, `WW1ActionTimeline`, `CombatBallistics`, `ViewMotionRules`,
`MovementRules`, `WW1AudioRuntime`, `feel_rig.gd`, `feel_audio.gd`,
`soldier_poser.gd`, `ww1_animation_library.res`, character/weapon/kit GLBs.
Normal-flow wiring on `ww1/mission-flow` consumes the shared multi-era
registry/profile (`game/data/era_profiles.json`, `EraProfile`/`EraRegistry`/
`EraThemeTokens`/`EraContext`), adds `MissionRuntimeRegistry`/
`MissionFlowRules`/`mission_flow.tscn/.gd`, updates loading/resources and
GameState journal/cause mapping; no new runtime dependencies, paid/cloud
services or legacy scene gameplay edits were made.

## Verification and evidence

Temp evidence root (outside repo):
`C:\Users\Andrew\AppData\Local\Temp\opencode\lookdev-shots\trench_runtime\` (original slice and controls/ladder
under `...\playtest_fixes\controls\`) and `...\lookdev-shots\playtest_fixes\guidance\`
(guidance `mission\{1920x1080,1600x900,1280x720}` + `mission\sheets_*`, reload
`british_smle\`, `german_g98\`, `reload\sheets`).

### Commands

```powershell
$godot = "C:\Users\Andrew\Documents\Godot_v4.8-stable_win64_console.exe"
& $godot --headless --path . --import
# Unit/GDScript suite + repo gates (see below for latest results)
python tools/dev.py verify
python tools/dev.py test
python tools/dev.py coverage
python tools/dev.py godot-test --godot $godot
python game/tests/harness/test_multiplayer.py
# Trench probes
& $godot --headless --path . --script res://lookdev/trench_runtime/mission_flow_probe.gd
& $godot --headless --path . --quit-after 50000 --script res://lookdev/trench_runtime/mission_smoke_probe.gd -- --out=<temp>\smoke.json
& $godot --headless --path . --quit-after 800000 --script res://lookdev/trench_runtime/mission_gameplay_probe.gd -- --out=<temp>\gameplay.json
& $godot --headless --path . --script res://lookdev/trench_runtime/mission_controls_probe.gd -- --out=<temp>\controls.json
& $godot --headless --path . --script res://lookdev/trench_runtime/mission_ladder_probe.gd -- --out=<temp>\ladder.json
& $godot --path . --script res://lookdev/trench_runtime/mission_ladder_probe.gd -- --out=<temp>\ladder\ladder.json --shots=<temp>\ladder --width=1280 --height=720
& $godot --headless --path . --quit-after 500000 --script res://lookdev/trench_runtime/mission_soak_probe.gd -- --out=<temp>\soak.json --seconds=60
& $godot --path . --script res://lookdev/trench_runtime/mission_visual_probe.gd -- --mode=shots --shots=<temp>\shots_1080 --width=1920 --height=1080 --bench=<temp>\shots_1080\shots_1920x1080.json
& $godot --path . --script res://lookdev/trench_runtime/mission_visual_probe.gd -- --mode=shots --shots=<temp>\shots_900 --width=1600 --height=900 --bench=<temp>\shots_900\shots_1600x900.json
& $godot --path . --script res://lookdev/trench_runtime/mission_visual_probe.gd -- --mode=bench --bench=<temp>\bench_1080.json --width=1920 --height=1080 --frames=150
# Guidance + reload playtest-fix evidence (outside repo)
& $godot --path . --script res://lookdev/trench_runtime/mission_guidance_probe.gd -- --out=<shots>\playtest_fixes\guidance\mission\1920x1080 --width=1920 --height=1080
& $godot --path . --script res://lookdev/trench_runtime/mission_guidance_probe.gd -- --out=<shots>\playtest_fixes\guidance\mission\1600x900 --width=1600 --height=900
& $godot --path . --script res://lookdev/trench_runtime/mission_guidance_probe.gd -- --out=<shots>\playtest_fixes\guidance\mission\1280x720 --width=1280 --height=720
& $godot --path . --script res://lookdev/trench_runtime/mission_reload_probe.gd -- --out=<shots>\playtest_fixes\guidance\reload --width=1920 --height=1080
# Playtest-2 round-2 movement/ambient evidence (outside repo)
& $godot --headless --path . --script res://lookdev/trench_runtime/mission_movement_probe.gd -- --out=<shots>\playtest2\movement\movement_probe.json
& $godot --path . --script res://lookdev/trench_runtime/mission_movement_probe.gd -- --out=<shots>\playtest2\movement\movement_visual.json --shots=<shots>\playtest2\movement\shots --width=1920 --height=1080
& $godot --headless --path . --script res://lookdev/trench_runtime/mission_ambient_probe.gd -- --out=<shots>\playtest2\movement\ambient\ambient_probe.json
& $godot --path . --script res://lookdev/trench_runtime/mission_ambient_probe.gd -- --out=<shots>\playtest2\movement\ambient\ambient_visual.json --shots=<shots>\playtest2\movement\ambient\shots --bench=<shots>\playtest2\movement\ambient\bench_1080.json --width=1920 --height=1080
# Playtest-2 audio/ADS/hip evidence (outside repo)
& $godot --path . --script res://lookdev/trench_runtime/mission_ads_hip_probe.gd -- --out=<shots>\playtest2\feel_audio --width=1920 --height=1080
& $godot --path . --script res://lookdev/trench_runtime/mission_ads_hip_probe.gd -- --out=<shots>\playtest2\feel_audio --width=1600 --height=900
& $godot --path . --script res://lookdev/trench_runtime/mission_ads_hip_probe.gd -- --out=<shots>\playtest2\feel_audio --width=1280 --height=720
```

### Playtest-2 round-2 movement/ambient verification (2026-12-28, merged with main `c7c6c4b`)

Evidence root (outside repo):
`C:\Users\Andrew\AppData\Local\Temp\opencode\lookdev-shots\playtest2\movement\`
(`movement_probe.json`, `movement_visual.json`, `shots\`, `ladder\`,
`ladder_up.json`, `controls.json`, `smoke.json`, `gameplay.json`, `flow.json`,
`soak.json`, `guidance\`, `ads_hip\`, `ambient\ambient_probe.json`,
`ambient\ambient_visual.json`, `ambient\shots\`, `ambient\bench_1080.json`).

- **Gates:** `python tools/dev.py verify` PASS; `python tools/dev.py coverage`
  PASS **97.46% branch** (`ww1_movement.py` 99.59%); `python tools/dev.py
  godot-test --parallel 4` **585 passed / 0 failed / 81 files** in 160.0 s;
  multiplayer harness **5/5 PASS**.
- **Headless probes:** `mission_controls_probe` PASS (barrel still blocks at
  0.76 m, wall jump attempts stay inside trench); `mission_ladder_probe` PASS
  (max_step 0.047 m, completed_frame 180); `mission_smoke_probe` PASS 4/4
  (incl. #188 ADS/hip and atmospheric assertions); `mission_gameplay_probe`
  PASS 6/6 (assault max_exposed_runners **4**, defender home drift **0.0**,
  defense loss line_breached at **216.6 s**, max_exposed_runners **4**,
  snapshot replay equal 10,868 bytes); `mission_flow_probe` PASS 2/2;
  `mission_movement_probe` PASS all checks (trench walk zero stalls across 5
  segments at full 2.4 m/s; upper top-edge walk 6 m zero stall; ladder up
  +2.45 m / down -1.94 m with descend prompt, smooth 0.101 m max step, post-
  dismount walk 1.52 m with no stall; walk-off fall height 2.09 m -> 4.1
  damage, health 95.9, then walk works; three jump-off edges fall 3.32-3.42 m
  -> 21.3-22.7 damage, grounded; assault radii bay1 12 / traverse 10 /
  strongpoint 15 with zones 12.8/10.8/15.8 and inside at 12.0-12.7 m/outside
  13.6 m; defenders min cover 0.60, drift 0.0; exposed player first damage
  1.03 s, 100 damage/downed within 6 s in the open); `mission_ambient_probe`
  PASS (12 actors 6+6, 32 s shots friend 84 / enemy 106 / distant 89, shells
  9, flares 2, down events 1; determinism exact; near-enemy 7 s player health
  100 no damage with enemy+17 shots; assault isolation 17/17 undamaged, 0
  objectives, 0 kills; headless defense-prep update 5.2 ms, max nodes 901);
  `mission_soak_probe` 60 s x2 PASS (assault update avg 16.4 ms / p95 19.6,
  max 17 enemies / 1703 nodes / 127 FX / 0.0 ground error; defense avg 8.1 /
  p95 12.8, max 6 / 1989 / 20 / 0.0).
- **Forward+ probes (GTX 1070 Ti local machine):**
  `mission_movement_probe` 9 evidence shots at 1920x1080 (`trench_spawn`,
  `upper_level`, `ladder_top` showing ladder + DESCEND prompt, `ladder_down_mid`,
  `ladder_down_end` bottom + CLIMB prompt, `fall_midair`, `fall_landed` reduced
  health, `exposed_return_fire` damage vignette/prompt, `defense_hold_zone_inside`
  showing expanded Fire Bay I hold zone badge alongside ambient friendly NPCs);
  `mission_ambient_probe` 4 shots at 1920x1080 (friendly line soldiers in
  trench/parapet, top/NML view with distant tracer flash, NML enemy line with
  tracer arc/smoke, enemy trench ambient soldiers) + 1080p NML bench: avg
  **13.8 ms**, p95 15.2, p99 15.7, max 16.33, draws max 345, primitives max
  1,816,787, 12 visible ambient actors (baseline without ambient render 13.3 ms);
  `mission_guidance_probe` PASS 18 shots + 2 sheets at 1920x1080 (strongpoint
  outside staging moved to +17.2 m outside expanded 15.8 m ring);
  `mission_ads_hip_probe` PASS both sides at 1920x1080 (ADS align error 0.0 m /
  0.0% viewport, hip yaw -1.50 / pitch -1.00).

### Repository gate results

Current `fix/playtest-guidance` branch (2026-12-28, merged with `origin/main`
`e19ae87`: PR #184 playtest controls, #185 Phase 1A rules/data, #183 test-loop
speedup, #180 rifle combat animations, #182 redesign docs): headless
`--import` PASS; `python tools/dev.py verify` PASS (guardrails, content,
multi-era profile validation `profiles=1, default=ww1`, WW1 content, company
catalog validation, standards, performance budgets); `python tools/dev.py
coverage` (full Python suite under the gate) PASS, branch coverage **97.55%**
(`ww1_movement.py` 99.58%, `content/era_profiles.py` 100%); `python
tools/dev.py godot-test --godot $godot` (parallel default) **576 passed / 0
failed / 78 files** in 140.7 s (4 workers) incl. controls/kit-collider/
guidance/reload suites; multiplayer harness **5/5 PASS**; `mission_flow_probe`
PASS 2/2; `mission_smoke_probe` PASS 4/4 (guidance/zone/mid-reload/kits);
`mission_gameplay_probe` PASS 6/6 (smooth ladder telemetry); `mission_controls_probe`
PASS (incl. HUD winded assertions); `mission_ladder_probe` PASS headless +
Forward+ 1280x720 frames; `mission_guidance_probe` PASS (18 shots x
1920x1080/1600x900/1280x720, zone assertions, sheets); `mission_reload_probe`
PASS (SMLE + G98 12 frames each, telemetry bounds); Feel Lab headless telemetry
**109 checks/weapon, 0 failed** after regenerating fixtures. ENet smokes were
not re-run (no network code changed in this pass). Pre-existing exit-time
object/RID warnings still appear in the full headless suite; the isolated
trench test file and trench probes run clean.

Historical `ww1/mission-flow` snapshot (2026-12-28, before this pass):
GDScript 544 passed / 71 files; Python 1336 passed / 1 skipped; coverage
97.38%; harness 5/5 PASS. Historical `ww1/trench-runtime` snapshot
(2026-12-28): 1207 passed / 1 skipped; coverage 97.09%; GDScript 526 passed /
67 files; harness 5/5 PASS.

### Headless probe results (2026-12-28, local GTX 1070 Ti machine)

- `mission_flow_probe.gd` (normal-flow wiring): **PASS** 2/2 cases on
  `ww1/mission-flow` - German `ww1_over_the_top` assault victory through the
  generic host/real runtime produced `completed`/`relief_handover`, reward
  XP/roster retained, runtime probe/briefing flags in flow configuration,
  contract-derived seed, and Results scene handoff; British `ww1_stand_to`
  defense `line_breached` loss produced `all_dead`/permanent roster removal,
  0 XP and Results handoff. Runtime suppressed its own result panel in flow
  mode; repeated probe run also clean (`ok=true cases=2 errors=0`).
- `mission_smoke_probe.gd`: **PASS** all 4 mission/side cases (merged run ready
  2,641-2,812 ms warm); movement 1.20 m in 0.5 s walk; sprint/ADS/crouch-eye/
  grenade/audio limiter/beds/snapshot checks unchanged and clean; R reload
  mid-reload check at 0.5 s confirms rounds/reserve unchanged while
  `reload_in_progress` (SMLE 9/40 mid -> 10/39 at 2.467 s; G98 4/30 mid ->
  5/29 at 2.633 s); guidance telemetry: assault headline `1/5 CLEAR FIRE BAY
  I` (2 markers, 5 rows), defense `HOLD FIRE BAY I` (3 markers, 3 rows);
  zone transition outside spawn -> inside active objective center (`IN
  OBJECTIVE AREA`, radius 5.8 m, active marker `_inside_zone=true`, pointer
  inactive) -> outside restored false for all four mission/side cases; clean
  teardown.
- `mission_gameplay_probe.gd`: **PASS** 6/6 cases:
  - assault British: full assault victory through the real loop, wire
    north pending->open, own gap passable / own+enemy outside-wire blocked /
    pending gap blocked / opened gap passable, runtime wire cut 9.1 s, own
    ladder +2.28 m, enemy ladder descent -2.28 m to (57.63,-88.15), all 17
    defenders on walkable anchors, real player shot kill, 5/5 objectives,
    counterattack waves [4,6,4], max active 8, victory `relief_handover`.
  - defense British victory: probes 3 groups / 10 killed, waves [6,8,12],
    all hold nodes held, 3/3 repelled, victory `relief_handover`, max active 12.
  - defense German loss (idle player): three probes contest and breach bay I,
    traverse, strongpoint; loss `line_breached` at 212.6 s, max active 10.
  - player death/friendly fire (German assault): friendly fire blocked 30 dmg
    (health 100), 150 enemy damage -> downed + disabled, bleed-out failure
    `bled_out`.
  - snapshot replay: 10.1 KB snapshot restored, 3 s deterministic
    movement/ADS/two-shot replay equal across all gameplay section hashes
    (cosmetic audio seed counter excluded).
  - German assault mapping: hero spawn (18.06,-89.18), first objective snapped
    (27.94,89.18), Gewehr 98, 17 British defenders, no errors/leaks.
- `mission_soak_probe.gd` (60 s each): **PASS**; assault combat 3,600 frames,
  46 shots (auto reload/reserve reset), 0 kills (aimed at trench parapet from
  approach), 17 active max, 41 active FX max, 1,142 active nodes max, 0 ground
  error, 0 cap violations, 0 out-of-bounds/NaN; defense wave 6 active max, 15
  FX max, 973 nodes max. Headless advance update timing on this run: assault
  avg 10.0 ms / p95 12.9 / p99 13.6 / max 28.7; defense avg 9.8 / p95 14.0 /
  p99 14.7 / max 23.4. No leak errors at exit.
- Unit tests: `tests/unit/ww1_trench_mission_test.gd` **10/10 PASS** (merged controls + guidance/reload contract assertions).

### Playtest control-fix verification (2026-12-28)

Evidence outside repo: `...\lookdev-shots\playtest_fixes\controls\`
(`controls.json`, `ladder\ladder.json`, `ladder\01_ladder_start_1280x720.png`,
`03_ladder_climb`, `04_ladder_mid`, `05_ladder_mantle`, `06_ladder_top_step`,
`07_ladder_exited`, `smoke.json`, `gameplay.json`, `soak.json`, `visual\`).

- `mission_controls_probe.gd`: **PASS**. Hardware mouse right (look.x +0.352)
  decreases yaw (-20.17 deg) and aim.x +0.3448 (turns right); mouse down gives
  look.y -0.352, pitch -20.17 deg, aim.y -0.3448 (non-inverted); virtual look
  right yaw -14.32 deg. Stamina max/HUD scale 180; 10 s sprint leaves 90.0 and
  still sprinting; exhaustion at 20.0 s with 1.0 s cooldown; 2 s recovery
  +36.0. Single jump apex 0.937 m (sampled), one launch, lands grounded,
  holding jump for 2 s gives one launch, release+press launches again, ADS and
  crouch block jump, forward+jump attempts stay inside the trench
  (wall max y 4.66 vs start 3.20, z min 88.21). Fire-step walk-up rises 0.52 m
  over 0.76 m with no jump; low crate walk-over rises 0.32 m and crosses;
  barrel blocks at 0.76 m center distance (no clip-through); HUD winded
  assertions: 173/180 shows `STAND` (no WINDED), 30/180 shows `STAND · WINDED
  30`, exhausted/cooldown shows WINDED; `ok=true`.
- `mission_ladder_probe.gd`: **PASS**. Headless telemetry max frame step
  0.047 m, max yaw step <1 deg, 180-frame completion, ladder blend peak 1.0,
  weapon hidden mid-climb and restored on exit, prompt `E — CLIMB LADDER`,
  y span ~2.44 m, final at outside landing no longer traversing. Forward+
  1280x720 frames inspected: start shows ladder/prompt; climb/mid show aligned
  camera up the ladder with alternating FP hand(s) on ladder rails/rungs and
  weapon stowed; mantle/top shows weapon returned and leveled view stepping
  off; exited shows outside landing with descend prompt.
- `mission_gameplay_probe.gd`: **PASS 6/6**; assault ladder telemetry
  max step 0.141 m, blend peak 1.0, y span 2.07 m, complete/no stuck; enemy
  ladder descent still lands at (57.63,-88.15) with dy -1.93 m; snapshot
  replay equal; all mission/defense/death/FF cases unchanged.
- `mission_smoke_probe.gd`: **PASS 4/4** mission/side cases (including new kit
  collider build in player load, snapshot restore, movement/ADS/reload/crouch/
  grenade/audio). `mission_flow_probe.gd`: **PASS 2/2**.
- `mission_soak_probe.gd` 60 s x2: **PASS**; max ground error 0.0, 0
  bounds/NaN/cap violations, 17/6 max active enemies (parallel headless run
  update avg 15.2/13.3 ms, p95 19.5/18.5 ms due concurrent probes; serial
  baseline remains ~10 ms).
- `mission_visual_probe.gd` 1920x1080: **PASS** 16 shots + 2 contact sheets
  (`save_err=0`, non-blank; draw calls 205-360, primitives 1.44-2.12M).
- Unit suites (merged run): full Godot suite **576 passed / 0 failed / 78
  files** in 140.7 s (4 workers); `tests/unit/ww1_guidance_test.gd` 6/6,
  `ww1_reload_presentation_test.gd` 3/3, `ww1_trench_mission_test.gd` 10/10,
  `ww1_kit_colliders_test.gd` 3/3; Python coverage gate **97.55%** branch
  coverage (`ww1_movement.py` 99.58%); `python tools/dev.py verify` PASS;
  parity fixture check PASS; multiplayer harness 5/5 PASS. Historical
  controls-pass snapshot: Godot 548 passed / 72 files, Python 1336 passed /
  1 skipped, coverage 97.37%.

### Playtest guidance/reload probe results (merged run, 2026-12-28)

- `mission_guidance_probe.gd`: **PASS** 18 shots x 3 resolutions (1920x1080,
  1600x900, 1280x720; `ok=true errors=0`, exact dimensions, save_err=0) + 2
  contact sheets per resolution; outside->inside zone assertions passed for
  dugout/strongpoint/defense hold and NML corridor (`zone_kind=nml` with
  `CROSSING NO MAN'S LAND · FOLLOW THE BARRAGE`). Shot list: assault
  briefing/spawn British, barrage NML, NML zone, dugout outside/defenders/plant,
  strongpoint outside/inside, counterattack; assault briefing/spawn German;
  defense briefing/spawn/threat/inside-zone/counterattack British; defense
  spawn German.
- `mission_reload_probe.gd`: **PASS** both weapons on real mission at
  1920x1080 (`ok=true errors=0`): SMLE 2.467 s (8 phases), rounds 9->10,
  reserve 40->39, mid-reload rounds max 9/reserve constant 40, weapon step
  0.0074 m / 6.73 deg per frame, right-wrist step 0.0503 m max, contact 0.0161
  m, left 0.0149 m, IK 0, hip return 0.0000 m/0.000 deg; G98 2.633 s (7
  phases), rounds 4->5, reserve 30->29, mid rounds 4/reserve 30, weapon step
  0.0028 m / 4.76 deg, wrist step 0.0357 m, contact 0.0156 m, left 0.0149 m,
  IK 0, return 0.0000 m/0.000 deg.
- `mission_controls_probe.gd` (merged) **PASS**; `mission_ladder_probe.gd`
  (headless + Forward+ 1280x720 frames regenerated under
  `...\playtest_fixes\controls\ladder\`) **PASS** max_step=0.047,
  completed_frame=180; `mission_smoke_probe.gd` **PASS 4/4**;
  `mission_gameplay_probe.gd` **PASS 6/6**; `mission_flow_probe.gd` **PASS
  2/2**.

### Playtest-2 feel/audio verification (2026-12-28, branch `fix/playtest2-feel-audio`)

Evidence outside repo:
`C:\Users\Andrew\AppData\Local\Temp\opencode\lookdev-shots\playtest2\feel_audio\`
(`ads\<1920x1080,1600x900,1280x720>\` mission ADS/hip frames + JSON +
`feel_lab_<res>\` 8-shot Feel Lab matrix per resolution, `hip\<res>\` mission
hip frames, `audio\` probes JSON; `ads\reload\` reload probe JSON/frames,
`ads\guidance\` guidance probe frames/JSON).

- `python tools/dev.py verify`: **PASS** (guardrails, content, multi-era,
  standards incl. new `audio.mix_profile`/`weapon_feel`, perf budgets).
- `python tools/dev.py coverage`: **PASS 97.46% branch** (`ww1_movement.py`
  99.58%); full Python suite including `test_ww1_audio_manifest.py` (11
  tests incl. soft-mix manifest/buses/events/standards policy) and
  `test_next_era_standards.py`.
- `python tools/dev.py godot-test --parallel 4`: **581 passed / 0 failed / 80
  files** in 138.2 s; `ww1_audio_runtime_test.gd` 17/17 (soft-mix manifest/
  standards/bus-filter/cooldown/cadence + pool/reverb updated),
  `ww1_feel_audio_integration_test.gd` 2/2, `ww1_feel_lab_fixture_test.gd` 4/4,
  `ww1_feel_manip_runtime_test.gd` 1/1, `ww1_reload_presentation_test.gd` 3/3,
  `ww1_trench_mission_test.gd` 10/10, `ww1_action_timeline_test.gd` 11/11.
- Python multiplayer harness: **5/5 PASS**.
- Headless Feel Lab telemetry: **124 checks/weapon, 0 failed** (`passed=true`,
  two runs byte-identical hashes); fixtures regenerated for calibrated ADS,
  hip/sprint pose, soft-mix and thinned foley.
- `mission_ads_hip_probe.gd` Forward+ at 1920x1080/1600x900/1280x720:
  **PASS** both British SMLE and German G98 (12 frames per resolution:
  hip idle/walk/sprint, ADS idle/crouched-moving/fire). All checks pass:
  ADS live alignment error **0.0 m**, max screen offset **0.0%** viewport across
  all resolutions (aspect sweep 16:9/16:10/4:3 in Feel Lab 0.0%), eye relief
  **0.200 m**, hip yaw **-1.50 deg** / pitch **-1.00 deg** / cant **-4.0 deg**,
  hip walk yaw -1.52 deg, sprint yaw -10.02 deg / pitch -16.0 deg.
- Feel Lab quick Forward+ matrix (`ads,hip_idle,hip_walk,sprint_lowered`, both
  weapons) at 3 resolutions: **8 shots/res, errors=[]**, all images inspected
  for ADS notch/post centering and forward hip/sprint carry.
- `mission_smoke_probe.gd`: **PASS 4/4** mission/side — 0 active beds, 0
  detail emitters, 2 periodic distant artillery events + 1 distant battle
  event in the sample run, soft bus trims/low-pass true, ADS alignment 0.0 m /
  0.0% / eye 0.200 m, hip yaw -1.5 deg / pitch -1.0 deg per side; snapshot
  10.4 KB.
- `mission_gameplay_probe.gd`: **PASS 6/6** (snapshot replay equal 10,430 bytes
  with atmospheric timer extras restored; ladder/wire/defense/FF cases same).
- `mission_controls_probe.gd`: **PASS** (ok=true errors=0);
  `mission_ladder_probe.gd` headless: **PASS** (max_step=0.047,
  completed_frame=180); `mission_flow_probe.gd`: **PASS 2/2**;
  `mission_guidance_probe.gd`: **PASS** 18 shots + 2 sheets per resolution
  (1920x1080/1600x900/1280x720, errors=0); `mission_reload_probe.gd`: **PASS**
  both weapons at 1920x1080 (ok=true errors=0, return-to-hip bounds pass).
- **Manual listening QA (headphones/speakers) and manual visual/sign-off QA
  remain pending**; no audio assets were added/replaced/synthesized (213
  CC0 assets unchanged, manifest asset hashes/provenance unchanged).

### Forward+ visual evidence

16 shots per resolution (outside repo):
`...\trench_runtime\final\1920x1080\*_1920x1080.png`,
`...\final\1600x900\*_1600x900.png`,
`...\final\1280x720\*_1280x720.png`, plus per-resolution `shots_*.json`;
contact sheets are in `...\final\sheets\` (`trench_runtime_all_<res>.png`
4x4 all shots, `trench_runtime_combat_<res>.png` 3x4 combat/contact shots).
Shot names: assault briefing, dressed hero-bay start, hip fire, ADS fire,
fire-step NML, creeping barrage NML, NML crossing contact, strongpoint combat,
strongpoint ADS fire, ruin farm contact, result debrief, defense stand-to
front, defense counterattack wave, defense wave ADS fire, German-side defense
front, German-side front contact.

**2026-12-28 playtest-fix guidance/reload evidence (outside repo):**
`...\playtest_fixes\guidance\mission\{1920x1080,1600x900,1280x720}\*.png`
(18 full PNGs per resolution; JSON `guidance_probe_<res>.json`; contact sheets
`sheets_<res>\guidance_all_<res>.png` 4 cols and `guidance_play_<res>.png` 13
key shots 4 cols) and `...\playtest_fixes\guidance\reload\` (`british_smle\`,
`german_g98\`, `sheets\`, `mission_reload_probe_1920x1080.json`). Inspected
key full-size frames across all three resolutions and both reload sheets: new
objective card/checklist/hints, compass, briefings (assault/defense, both
sides), small 3D beacons + pointer outside zones, hidden beacon/pointer +
`IN OBJECTIVE AREA` badge/edge glow/perimeter ring inside dugout/strongpoint/
Fire Bay I spaces, `CROSSING NO MAN'S LAND` corridor badge, defense threat
(`DEFEND FIRE BAY I`, `! Fire Bay I — UNDER ATTACK`, prompt), and SMLE/G98
reload sequences with live HUD `RELOADING <phase>` / ammo unchanged mid-reload
and 10/39, 5/29 at completion. Ladder/controls Forward+ evidence remains under
`...\playtest_fixes\controls\`.

Visual inspection of 1920x1080, 1600x900 and 1280x720 sheets plus key full-size
frames confirmed: start spawn is the dressed hero fire bay (revetments,
sandbags, duckboards, ladder prompt); compact star muzzle flash/soft gun smoke
with readable SMLE iron sights in hip and ADS at both resolutions; matte
steel/wood weapon and arms (no chrome/gold receiver); readable staged enemies
in real AI firing/combat at NML, strongpoint corridor (4 defenders), ruin farm
(3 defenders) and defense wave/front (visible tracers, varied poses, recoil);
soft creeping-barrage smoke along the horizon; no HUD overlap/clipping at
1920x1080, 1600x900 or 1280x720; briefing and debrief screens hide gameplay
HUD and show mission-side copy; debrief shows real completed-mission stats
(time 09:53, objectives 5/5, enemies 16, shots 3, hits 1 (33%), wounds 0,
health 100, waves 3/3, victory `relief_handover`). All 16 shots non-blank
(`save_err=0`, exact dimensions; mean luma 0.12-0.51 with result/briefing
intentionally dark), draw calls 205-360, primitives 1.45-2.12M (all within the
2.2M peak budget). Probe staging notes: staged defenders are spawned through
the real mission enemy-spawn path and use real AI fire/aim/recoil; probe
clearing of probe groups, teleporting the player, forcing interact-hold during
the objective timing loop, and clearing defenders near objectives are used
only to reach deterministic evidence states; the result card still comes from
the real objective/wave/relief completion path and actual mission counters.

### Performance (Forward+, 1920x1080, GTX 1070 Ti, vsync off, 24 warmup + 1.2 s
settle + 150 measured frames; final single-station sequential run, not
concurrent with screenshot rendering)

| Station | avg ms | p95 | p99 | max | 1% low fps | draws avg/max | prims avg | nodes | VRAM MB |
|---|---:|---:|---:|---:|---:|---|---:|---:|---:|
| assault_spawn_trench | 6.72 | 8.15 | 8.48 | 9.42 | 106.9 | 230 / 230 | 1,492,656 | 961 | 754.6 |
| assault_barrage_nml | 10.93 | 12.39 | 13.00 | 13.82 | 73.3 | 334 / 348 | 1,619,001 | 961 | 754.6 |
| assault_strongpoint_combat | 9.05 | 9.91 | 10.98 | 11.47 | 87.8 | 338 / 345 | 2,121,355 | 961 | 757.9 |
| assault_ruin_overview | 9.67 | 10.40 | 11.02 | 11.50 | 88.5 | 309 / 309 | 1,753,847 | 961 | 754.6 |
| defense_wave_front | 11.55 | 12.96 | 14.08 | 14.85 | 68.7 | 291 / 305 | 1,709,514 | 642 | 754.2 |
| defense_german_front | 11.81 | 15.10 | 16.50 | 18.20 | 57.5 | 318 / 340 | 1,824,911 | 642 | 754.6 |

All stations meet the targets **avg <=16.67 ms, p95 <=18.5 ms, p99 <=33 ms**
on the reference GTX 1070 Ti and the 13.5 ms typical-GPU bar; barrage keeps
~122 active soft smoke billboards within budget. Total draw calls are within
the 800 avg / 1,100 peak standard, primitives within 2.2M peak, active nodes
well under 2,500 (961/642), warm ready 2.64-2.82 s (<=4 s). The main-pass-only
200/250 draw-call budget was not measured separately (total-only probe) and
remains an honest review item. Bench JSON lives at
`...\trench_runtime\final\bench\bench_1080.json` (a second full run is
`final\bench\bench_1080.log`).

## Known gaps / not claimed

- **Solo flow wired; co-op replication still pending:** normal local
  Orders/Contracts -> Loading -> `mission_flow` -> trench runtime -> Results is
  wired with objectives/XP/rewards/permadeath/journal/save persistence and a
  host pause/abort guard. ENet LAN sessions still route (via mission data) to
  the legacy `mission.tscn` co-op runtime; WW1 `get_snapshot/apply_snapshot`
  and `validate_remote_action(peer_id, action)` remain host-authority hooks
  with no transport, client prediction, reconciliation or 1+6 lobby wiring.
  Support revive exists only as `try_revive_support()`. Settings/FOV/keybinding
  runtime integration inside the trench scene, manual interactive QA and
  external review remain pending. Current WW1 mission data defines no victory
  bonus field (flows map `bonus_xp_percent` 0); future data-defined bonus
  fields are supported only on victory with all spawned waves repelled.
- **Multi-era seams partially generalized:** mission runtime/loading routing,
  preload plan, contract/era/mission/side/seed config, normalized result/
  progression/permadeath/journal mapping, host pause copy/theme and era-aware
  side labels/shorts/colours are data-driven (proven by synthetic second-era
  fixture). Full UI palette/backdrop/Orders-map/StoryCopy/identity preview/
  save-era-pref multi-era tokenization and extra-era catalogs remain deferred
  to the parallel multi-era architecture stream.
- **Enemy content/anim limitations:** uses the existing 8 role archetypes only
  (no separate MG emplacement/mounted MG08 or officer/sergeant beyond the
  signaller leader behaviour); weapons are limited to SMLE/G98/pistol fire
  events and shared `smle/gewehr` visual meshes. The CC0 animation library has
  no two-handed rifle/aim/fire/bolt/reload/trench traversal clips, so enemies
  use weaponless locomotion/crouch clips with a procedural `SoldierPoser` IK
  weapon overlay for the 8 nearest actors within 24 m (far actors hold a
  static chest-attached rifle pose driven by the AnimationTree); GDScript IK
  remains CPU-heavy and no `SkeletonModifier3D` migration was done. No authored
  enemy melee, flinch, fallback/traverse or death variants (single `death_front`).
- **Collision/geometry:** player collision uses terrain/strip capsule
  occupancy (0.30 m asymmetric wall-only ring, ledge step-off/fall, terrain
  angular wall glide), `WW1KitColliders` manifest-collider support/blocking
  proxies, wire-belt proxies and traversal anchors; kit meshes are not physics
  bodies. Revetment panels are terrain-owned (their thicker leaning manifest
  boxes are skipped so fire steps remain usable), ladder meshes use traversal
  anchors, and low decorative debris/crater-rim pieces have no colliders. Fire
  steps/duckboards/low crates/sandbag courses are step-up support surfaces
  (0.55 m budget). Enemy movement now uses deterministic support/front trench/
  crater-lane waypoint routes and cover classification with a max-4 exposed
  runner cap, but still snaps to terrain height without capsule kit/wire
  collision or jump and can clip through wire/props; cutting a wire belt opens
  the whole belt. The strongpoint/german dugout visuals/positions use snapped
  anchors; part of the farm/mill ruins remain walk-through outside terrain
  cellars.
- **Ambient battle limits:** ambient actors are cosmetic/lightweight state
  machines (no real ballistics/health; no player or mission-enemy damage;
  ambient hits are rare down/respawn reactions on other ambient actors only),
  use LOD1/LOD2 templates with shadows off and 20 Hz visual advance, and are
  hidden for own-side actors beyond 95 m (enemy-side visible to 230 m). Distant
  tracers/shells/flares are pooled approximations, not a separate simulated
  battlefield; ambient shots use existing `artillery.distant.boom` and near
  weapon-fire ids at low/throttled gain (no new beds; manual listening QA
  pending). Ambient state is deliberately excluded from mission snapshots/replay
  and seeded independently.
- **Ladder animation:** traversal is smooth path motion with aligned camera
  and procedural FP rail-hand/weapon-lowered pose (no authored ladder climb
  clip/animation in the CC0 library); camera rises above the short fire-step
  ladder midway as expected and the hands transition back to the rifle during
  the top mantle.
- **Audio:** no dedicated whistle/sergeant voice/bugle samples exist in the
  65-event CC0 manifest (order/zero-hour cues map to `ui.field_telephone`,
  `ui.metal.click`, `artillery.fire`, etc.); no listening QA was performed
  (headless/Dummy assertions only). 3D occlusion raycasts are not requested by
  the mission (the runtime supports them) and no reverb `Area3D` zones were
  placed; ambient/detail emitters are fixed landmark positions and do not
  follow player location dynamically.
- **Guidance/reload limits:** objective spaces are circular radii (no polygon
  areas) and the NML zone is a corridor between the front lines, not a
  mission-specific polygon; the 3D marker shaft/glyph/label uses a fixed
  no-depth-test mesh/label (no per-obstacle occlusion fade) and the ground
  perimeter ring is a thin torus that can clip on steep trench walls. Reload
  presentation remains procedural (no authored clips/AnimationTree or per-digit
  finger IK; the open-cut FP sleeve and right forearm still read large in some
  angles, especially the G98 clip raise), and the mission reload probe uses
  spawned-probe staging only for the fire/reload sequence (`R` is driven through
  the real virtual-input path). Manual interactive playtest QA of the new
  guidance markers/zones/reload in the normal menu flow is still pending.
- **FX/UI:** smoke puffs are now soft billboard quads with a runtime-generated
  cloud texture and the player flash is a 3-quad star; tracers/impact flashes
  remain simple untextured generated meshes. No decals, particle shaders,
  shell-shock blur, bullet-ricochet visuals, or animated flag/sign. In flow
  mode the generic host provides a minimal pause/resume/abort overlay;
  mission-internal settings, key rebinding, subtitle system and F3 overlay
  hook remain absent, and the isolated scene shows only a static loading
  overlay (the normal flow has the era-profile Loading screen before the
  runtime's brief overlays). HUD layout is captured/verified at 1280x720,
  1600x900 and 1920x1080; interactive 1280x720 manual QA is still pending.
- **Perf scope:** bench covers 6 stations on one machine at 1080p in a
  non-interactive probe; interactive mouse/input/full-screen/1280x720/menus
  and sustained multi-minute play with all waves converge were not benchmarked
  on hardware. Total draw calls and primitives are reported; main-pass split,
  GPU timer breakdown and world bone/skinning cost remain unmeasured.
- **Gates:** this slice is not a Gate 1-5 sign-off; external blind visual
  review, manual interactive playtest/balance, manual listening/2-PC LAN QA and
  UI/co-op/save integration remain before claiming the WW1 vertical slice done.

## Iteration notes

1. First world probe exposed an objective anchor crash (`node_in_player_frame`
   requires id/yaw) and raw-sector spawn points that sat off the walkable strip
   centre; fixed by using snapped `pocket.meta.json` anchors for spawns,
   objectives and defenders (17/17 defenders now walkable).
2. Enemy movement was not committing the logical `pos` back to the actor node;
   fixed (defense probes now cross NML and breach in 212.6 s; wave screenshots
   show attackers advancing).
3. Holding RMB while reloading repeatedly called `request_ads(true)`, which
   re-raised the weapon and cancelled the queued reload; fixed with an
   aim-input edge tracker in the player (soak shots 10 -> 46/60 s).
4. HUD phase label overlapped the first objective line; moved objective list
   down. Defense probe schedule originally targeted non-objective `front_bay_2`,
   leaving strongpoint unattackable by breach logic; retargeted to the three
   hold nodes. Objective completion next to a ladder could auto-trigger a climb
   while E was still held; added hold-consumed-until-release gate. Enemy ladder
   reverse traversal added so the player can descend into the captured trench.
5. Review polish pass: (a) the oversized yellow ADS blob came from the legacy
   FeelRig flash + emission/glow + point-blank muzzle light; replaced with
   compact crossed star quads and suppressed legacy flash/smoke/light; (b) the
   bright "chrome/gold" rifle receiver was the own muzzle OmniLight (energy
   0.85 at the barrel) plus metallic GLB material response; lowered light to
   0.20/1.35 and clamped material metal/specular/roughness on all template and
   viewmodel duplicates; (c) spawn moved from the sparse rear staging anchor to
   the dressed hero fire bay (`front_bay_2`) with fallback; (d) mission-specific
   phase banners/copy, gameplay HUD hidden under briefing/result, result stats
   computed from the real simulation, debrief subtitle/kicker; (e) enemy recoil
   kick, initial advance desync, defender pose variation and real-AI staged
   combat probes; (f) HUD rewritten with khaki/brass palette and larger fonts;
   (g) temporary `Parameter "material" is null` errors on mission free were
   traced to `surface_override_material` on duplicated GLB meshes and fixed by
   assigning duplicated materials on mesh surfaces instead; (h) smoke puffs
   changed from faceted spheres to pooled soft billboard quads and puff pool
   raised to 128 so the creeping barrage reads on the horizon.
6. Playtest guidance/reload fix (2026-12-28, merged with playtest controls pass
   from main `e19ae87`): (a) replaced the tiny objective list with the
   objective card/checklist/hint + route order; (b) added 3D beacons/perimeter
   rings, small on-screen chevron/edge pointer, compass cardinals/objective
   index-range/edge staggering/contact ticks; (c) added objective-space/NML
   zones with in-zone badge + soft edge glow and hidden active beacon/pointer
   while inside; (d) structured mission/side briefing with numbered route,
   Space jump in controls, and concise instructions; (e) earlier/labelled
   interaction prompts, wire belt guidance and defense pressure prompts;
   (f) WINDED HUD state now only shows at <=25 % max stamina or exhausted/
   cooldown (not 173/180); (g) reload rig rework on top of main's ladder
   rail-hand pose: G98 clockwise cant, SMLE pouch visible, eased quintic
   envelope, phase motion, clip belt->guide->flick path, half-open finger
   blends and contact continuity; (h) new guidance/reload unit tests, smoke
   zone/reload/winded telemetry, guidance/reload Forward+ probes and regenerated
   Feel Lab telemetry fixtures.
