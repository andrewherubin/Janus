# WW1 Trench Mission Runtime — Juniper Trench Vertical Slice

**Status:** Implemented on branch `ww1/trench-runtime` (2026-12-28, base
`afe530c`, including the 2026-12-28 review polish pass `52116ef`) and **now
wired into the normal local solo game flow on `ww1/mission-flow`** via the
generic data-driven `mission_flow.tscn/.gd` host; the 2026-12-28 playtest
control-fix pass (mouse-look X right-turn, grounded Space jump, 180 stamina/
HUD scale, 0.55 m step-up + kit colliders/support, smooth ladder traversal
with procedural FP rail-hand/weapon-lowered pose) is also included. A lean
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
| `C` / `Ctrl` | Toggle stand/crouch (eye 1.60 m -> 1.15 m over 0.18 s, 1.4 m/s crouch walk) |
| Right mouse (hold) | ADS 0.36 s raise / 0.29 s lower, FOV 74 -> 48, sight-aligned SMLE/Gewehr 98 |
| Left mouse | Fire single shot (0.04 s trigger offset, pooled flash/smoke/casing, ballistic spread/recoil); automatic 0.72 s bolt cycle blocks the next shot |
| `R` | Reload: SMLE 2.45 s magazine, Gewehr 98 2.62 s stripper clip; reserve consumed on completion, partial reloads respected |
| `G` | Grenade (Mills No.5 / Stielhandgranate M1917 visual throw, 3.6 s fuse, 3 carried, arc/bounce/explosion) |
| `V` / `F` | Bayonet/melee lunge (0.45 s, hit window at 0.15-0.22 s, ~2.2 m cone) |
| `E` (tap) | Climb/descend a ladder or vault (smooth mount/climb/dismount path, aligned camera, procedural FP rail-hand/weapon-lowered pose; `WW1MovementRules` timing/stamina; fire/movement locked during traversal) |
| `E` (hold) | Clear/capture an objective node, plant a dugout charge (3 s plant + 3 s fuse), or cut intact wire (9 s) |
| `Esc` | Isolated scene: release/recapture mouse during play; leave scene on result screen. Normal flow: host pause/resume overlay (mouse released, recaptured on resume) / abort |

No permanent reticle dot; a brief hit marker and damage vignette report hits.
The HUD shows only sparse atmospheric text: mission/phase clock, five-line
objective tracker, compass strip with objective bearing/range, health/stamina
bars (stamina full scale 180), ammo/reserve/grenade/state readout,
interaction prompt and a briefing/result overlay.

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
  `ground_height`, 0.46 m max floor angle (`46 deg`), 0.4 m capsule ring,
  0.35 m floor snap/terrain ring baseline with a 0.55 m step-up/step-down
  budget (`WW1MovementRules.STEP_HEIGHT_M`), substep axis-separated slide, and
  arena clamps. No physics bodies/HeightMapShape are needed for the player
  controller.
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
- AI: holds trench posts facing the threat; detection by close proximity,
  vision cone/range + stepped terrain line-of-sight, or hearing player
  gunfire; telegraphs aim (`aim_t`) before deterministic seeded shots; fires
  with distance/role/stance/movement/aim-age accuracy from
  `WW1TrenchMissionRules.enemy_hit_chance` (crouch/moving/sprinting reduce hit
  chance; snipers better far), draws a miss offset, tracer, muzzle flash/smoke,
  player whiz/crack audio near misses, and applies `player_damage_for_hit`
  (enemy `damage * 1.25`, pistol scaled 0.72). Bombers throw a pooled arc
  grenade at 7-23 m; pistol signallers use shorter range/faster cadence;
  attackers advance with separation, stop to fight when they have LOS inside
  preferred range, and probe/wave units contest hold nodes. Dead/hit enemies
  alert neighbours; mission RNG streams (`rng_ai`, `rng_combat`, `rng_vfx`,
  player `rng`) are seeded and snapshotted.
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
- **Audio:** `WW1AudioRuntime` is instantiated by the Feel Lab audio bridge on
  the FP camera listener. Player timeline events (fire near+tail+mechanical,
  bolt, casing, mag/clip/reload, dry click, footsteps mud/duckboard/rubble,
  landing, bayonet/grenade) dispatch through `feel_audio.gd`; the mission
  plays enemy fire (`weapon.smle.fire`/`weapon.gew98.fire`/`weapon.pistol.fire`
  as 3D `play_at`), artillery/grenade explosions, impacts, whiz/crack near
  misses, UI/order cues (`ui.field_telephone`, `ui.metal.click`,
  `ui.paper.rustle`, `gear.rattle.sprint`), 4 ambient beds
  (wind open/trench, distant battle, distant rumble) and 4 detail emitters
  (drip, wood creak, rat, field telephone) at landmarks. Smoke probe verified
  213-asset preload, 17-bus graph, Master HardLimiter ceiling -1 dBTP
  `hard_cap_ok`, 0 missing assets, real CC0 playback ledger (39 played layers
  in the sample sequence). No audio assets were added/synthesized.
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
- **HUD (`trench_mission_hud.gd` + `trench_compass.gd`):** khaki/brass
  palette, larger fonts (14-44 px: phase 18, objective 17, clock 16, wave 15,
  banner 32/17, ammo 38, reserve 16, prompt 18, briefing 40/20, result 44/18),
  briefing overlay with concise copy, top-left phase + objective list,
  top-centre compass strip with objective diamond/range (drawn `_draw`), phase
  clock + wave/barrage/probe readout, bottom-left health/stamina/status,
  bottom-right ammo/reserve/state, centre hit marker, interaction prompt,
  damage/low-health vignette shader and result debrief card. Mission-specific
  phase banners (`OVER THE TOP`, `STAND TO`, `COUNTERATTACK`, `RELIEF`, etc.)
  replace the old generic copy; the gameplay HUD is hidden while briefing or
  result overlays are up; the debrief adds a kicker/subtitle and reports the
  real simulation stats (time/objectives/kills/shots-hits/wounds/waves) with
  shade alpha 0.62. No permanent reticle dot; captured/verified at
  1280x720, 1600x900 and 1920x1080.

## Architecture

| File | Role |
|---|---|
| `game/src/ui/mission_flow.tscn/.gd` | Generic era-agnostic mission host: data-resolves runtime scene/options, instantiates/configures runtime via `configure_runtime(options)` (contract/era/mission/side/seed/flow mode/briefing), connects `mission_ready`/`mission_ended`, owns pause/resume/abort UI (era copy/theme tokens), maps normalized result through `MissionFlowRules.apply_result` to GameState progression/permadeath/journal/save, hands off to `results.tscn`. |
| `game/src/rules/era_registry.gd`, `era_context.gd`, `mission_runtime_registry.gd`, `mission_flow_rules.gd` | Data-driven era profile registry (`game/data/era_profiles.json`, `EraProfile`/`EraThemeTokens`), cached flow context + test registry override, mission runtime/flow scene resolution through profile runtime maps, normalized `janus-mission-result-v1` result/apply-to-state mapping + deterministic seed/runtime options. |
| `game/src/ui/trench_mission.tscn/.gd` | Mission scene/controller: async pocket world + player + FX + HUD load sequence, sector rules loop/events, enemy AI/spawning, projectile/hitscan/melee/grenade resolution, interactions/traversal/wires, barrage/probe/wave scheduling, snapshot/restore/host hooks, isolated probe-friendly args; minimal flow hooks (`configure_runtime(options)` maps mission_id/side/seed/flow_mode/briefing; `flow_mode` keeps briefing, skips window reconfigure, suppresses own result panel and Escape/click quit, still emits `mission_ended(result)`). |
| `game/src/ui/trench_player.gd` | First-person controller: camera stack, FeelRig/FeelAudio reuse, movement/stamina/traversal grounding/collision, timeline input requests, reserve/grenade/byonet handling, recoil/spread/crouch/landing, vitals/death hook, player snapshot. |
| `game/src/ui/trench_enemy_actor.gd` | Enemy presentation: cached GLB template duplicates, LOD0/1/2 swap, shared AnimationTree locomotion/crouch, weapon in hands, near-only SoldierPoser arm IK overlay, death clip. |
| `game/src/ui/trench_fx.gd` | Pooled tracer/flash/smoke/dust/explosion FX. |
| `game/src/ui/trench_mission_hud.gd`, `trench_compass.gd` | Minimal atmospheric HUD, briefing/result overlays, compass strip, vignette. |
| `game/src/rules/ww1_trench_mission_rules.gd` | Pure rules: side mirroring, arena clamp, weapon profiles, reserve/reload plan, `PlayerVitals`, archetype rosters, wave roles, defense probe schedule, enemy hit chance/damage, player hit damage, mission snapshot build/validate. |
| `tests/unit/ww1_trench_mission_test.gd` | 10 headless deterministic tests (rules, vitals/no-FF/bleed/revive, enemy math, sector assault/defense both sides, movement/stamina/traversal/jump gating, mouse-look right-turn/non-inverted-Y semantics, weapon ADS/fire/bolt/reload/reserve/events, snapshot, file/scene contract). |
| `tests/unit/ww1_kit_colliders_test.gd` | 3 tests for committed kit collider loading/skipped wire+ladders, duckboard/firestep/crate step support + tall blocking, synthetic rotated/scaled OBB/cylinder/wire-skip support/overlap behavior. |
| `game/src/rules/ww1_kit_colliders.gd` | Deterministic kit collider/support proxy (manifest boxes/cylinders + instance transforms, exact vertical top, spatial hash; skips wire/ladder/revetment modules owned by wire/traversal/terrain). |
| `lookdev/trench_runtime/mission_controls_probe.gd` | Headless runtime probe: hardware+virtual look right/down signs, 180 stamina/HUD/20 s exhaustion/36-point 2 s recovery, 0.94 m jump apex + hold/ADS/crouch/trench-wall gating, fire-step 0.52 m/crate 0.32 m step-up, barrel volumetric block, no clipping. |
| `lookdev/trench_runtime/mission_ladder_probe.gd` | Headless ladder telemetry + optional Forward+ frame shots (start/mount/climb/mid/top step-off/exited): smooth per-frame step/yaw, aligned pitch/yaw, ladder blend/weapon hide, completion/no stuck. |
| `tests/unit/mission_flow_test.gd` (+ shared `game/tests/fixtures/multi_era/synthetic_era_profiles.json`) | 5 tests: era-registry-driven runtime/loading plan/config; victory/failure/death confirmation/bonus/side/mission `janus-mission-result-v1` mapping with persistence; synthetic `test_1918_front` routing/loading/result/theme/copy/selections without code changes; generic host runtime configuration/pause UI. |
| `lookdev/trench_runtime/mission_flow_probe.gd` | Headless end-to-end probe: native contract -> `mission_flow` -> real trench runtime configured from contract/seed -> real `_finish_mission` -> GameState/Results handoff for German assault victory and British defense line-breach failure. |
| `lookdev/trench_runtime/mission_smoke_probe.gd` | Headless 4-combo load/movement/stamina/ADS/fire/bolt/reload/reserve/crouch/grenade/audio/snapshot probe with clean teardown. |
| `lookdev/trench_runtime/mission_gameplay_probe.gd` | Headless full-loop probe: assault both sides, defense victory, defense breach loss, friendly fire/bleed-out death, snapshot replay equality, wire collision/cut, ladder up+enemy ladder descent, real player-shot kill, defenders walkable. |
| `lookdev/trench_runtime/mission_soak_probe.gd` | 60 s assault combat + 60 s defense wave soak; CPU update timing, cap/FX/node/grounding/NaN bounds. |
| `lookdev/trench_runtime/mission_visual_probe.gd` | Forward+ 16-shot staged evidence capture at 1920x1080 / 1600x900 / 1280x720 (+ 2 contact sheets per resolution) and 6-station vsync-off perf bench. Staged shots use probe teleports/group placement plus probe-forced clearing of probe defenders for pacing, while enemies fire/aim through real mission AI and the result shot completes the real mission objective/wave loop. |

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
`C:\Users\Andrew\AppData\Local\Temp\opencode\lookdev-shots\trench_runtime\`.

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
```

### Repository gate results

Current `ww1/mission-flow` branch (2026-12-28, includes `52116ef` polish merged
and main `dc996d9` multi-era foundations + mission-flow wiring): headless
`--import` PASS; `python tools/dev.py verify` PASS (guardrails, content,
multi-era profile validation `profiles=1, default=ww1`, WW1 content,
standards, performance budgets); `python tools/dev.py test`: **1336 passed / 1
skipped**; `python tools/dev.py coverage`: PASS, branch coverage **97.38%**
(`content/era_profiles.py` 100%); `python tools/dev.py godot-test`: **544
passed / 0 failed / 71 files**; multiplayer harness **5/5 PASS**; ENet headless
lobby + mission smokes PASS (legacy mission scene path); `mission_flow_probe`
PASS 2/2; pocket/terrain/audio/weapons/characters/kit/parity/standards
validators PASS. Pre-existing exit-time object/RID warnings still appear in
the full headless suite; the isolated trench test file and trench probes run
clean.

Historical `ww1/trench-runtime` snapshot (2026-12-28, before mission-flow
merge): 1207 passed / 1 skipped; coverage 97.09%; GDScript 526 passed / 67
files; harness 5/5 PASS.

### Headless probe results (2026-12-28, local GTX 1070 Ti machine)

- `mission_flow_probe.gd` (normal-flow wiring): **PASS** 2/2 cases on
  `ww1/mission-flow` - German `ww1_over_the_top` assault victory through the
  generic host/real runtime produced `completed`/`relief_handover`, reward
  XP/roster retained, runtime probe/briefing flags in flow configuration,
  contract-derived seed, and Results scene handoff; British `ww1_stand_to`
  defense `line_breached` loss produced `all_dead`/permanent roster removal,
  0 XP and Results handoff. Runtime suppressed its own result panel in flow
  mode; repeated probe run also clean (`ok=true cases=2 errors=0`).
- `mission_smoke_probe.gd`: **PASS** all 4 mission/side cases; ready 2,228-2,531
  ms warm (world/player stages unchanged); movement 1.20 m in 0.5 s walk;
  sprint drains stamina (76 after 1.5 s); ADS settles; 1 shot decrements rounds
  10->9; automatic bolt cycles; R reload 2.467 s SMLE (reserve 40->39, rounds
  9->10) and 2.633 s G98 (reserve 30->29, rounds 4->5); crouch eye 1.15 m,
  stand 1.60 m, sprint denied crouched; grenade count 3->2; audio initialized
  with limiter `hard_cap_ok=true`, 4 beds, 0 missing assets, SMLE 37 played
  records / 39 layers (G98 40 records / 42 layers, incl. 5
  `weapon.mg.handling.feed` round-push layers); snapshot restore true; clean
  teardown (no leak warnings).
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
- Unit tests: `tests/unit/ww1_trench_mission_test.gd` **9/9 PASS**.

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
  barrel blocks at 0.76 m center distance (no clip-through).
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
- Unit suites: full Godot suite **548 passed / 0 failed / 72 files**; Python
  suite **1336 passed / 1 skipped** with coverage gate **97.37%** branch
  coverage (`ww1_movement.py` 99.58%); `python tools/dev.py verify` PASS;
  parity fixture check PASS; multiplayer harness 5/5 PASS.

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
  occupancy, `WW1KitColliders` manifest-collider support/blocking proxies,
  wire-belt proxies and traversal anchors; kit meshes are not physics bodies.
  Revetment panels are terrain-owned (their thicker leaning manifest boxes are
  skipped so fire steps remain usable), ladder meshes use traversal anchors,
  and low decorative debris/crater-rim pieces have no colliders. Fire
  steps/duckboards/low crates/sandbag courses are step-up support surfaces
  (0.55 m budget); low parapets stay climbable via jump/step. Enemy movement
  snaps to terrain height without capsule kit/wire collision or jump and can
  clip through wire/props; cutting a wire belt opens the whole belt. The
  strongpoint/german dugout visuals/positions use snapped anchors; part of the
  farm/mill ruins remain walk-through outside terrain cellars.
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
