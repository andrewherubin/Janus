# Graphics Target - Grounded WWII Realism

> **Next-era note:** This document describes the current WW2 playtest build.
> Binding WW1 next-era approach/quality/LOD standards live in
> [`WW1_QUALITY_STANDARDS.md`](WW1_QUALITY_STANDARDS.md) and
> [`NEXT_ERA_CARRYOVER.md`](NEXT_ERA_CARRYOVER.md).


**Status:** Active direction for V1 (realism art-direction lock, V1-020).
**Date:** 2026-12-26
**Related:** `docs/design/ADRs/ADR-0003.md`, `docs/design/ADRs/ADR-0005-forward-plus-renderer.md`,
`docs/V1_BACKLOG.md` (V1-020..V1-029, V1-026, V1-028), `game/src/ui/mission.gd`

## Intent

The target is **grounded, believable WWII realism** for a playable 1942 France
slice: muted overcast light, wet earth, weathered masonry, timber and canvas,
slow practical lantern pools, drifting smoke and distant artillery. It should
feel like a real place, not a diorama, blockout arena, or arcade shooting
gallery.

This is explicitly **not** PUBG/AAA parity. We do not promise photorealistic
skin, scanned assets, ray-traced reflections, skeletal mocap, full building
interiors, or a destructible world. The bar is "the lane reads as a coherent
WWII battlefield with grounded materials, lighting, motion and atmosphere,
while staying readable and performant on the reference GPU budget."

## Look and Feel Acceptance Criteria

### Palette, lighting, and atmosphere

- Muted, desaturated WWII palette: olive/khaki/slate/grey-brown with warm
  lantern accents; no neon rings, saturated arcade markers, or plastic
  highlights on hero surfaces.
- Primary mood is overcast dawn; two additional deterministic weather presets
  are selectable per mission (`mud_rain` for the strongpoint, `dusk_ember` for
  the supply raid, `overcast_dawn` for patrol; explicit mission `weather` /
  `atmosphere` overrides the mapping).
- Low late-afternoon/filtered sun (x rotation between -38 and -20 degrees) with
  soft shadow penumbra, cool sky fill, filmic tonemapping, desaturated colour
  grading, height fog + aerial perspective, and restrained vignette/film grain.
- Rain and dusk moods darken and gloss wet ground/masonry/cloth/metal, drop
  sun energy, add cooler or warmer fog tinting, and stay within the same muted
  envelope.

### Renderer and post-processing (see ADR-0005)

- Desktop renderer is **Forward+** (`Vulkan`) with the mobile renderer profile
  kept selectable (`rendering_method.mobile = "mobile"`). Headless CI uses
  Godot's dummy rendering driver, so GDScript tests and ENet smokes remain
  CI-safe.
- Enabled by default in the mission Environment: low-intensity soft-light glow
  (bounded levels), low-density volumetric fog (64^3 project volume, density
  ~0.008-0.013), height fog, and up to six soft ground-mist `FogVolume`
  ellipsoids. SSAO parameters remain configured but `ssao_enabled` is off by
  default in the mission Environment (project SSAO quality 1) after local
  GTX 1070 Ti Forward+ probes measured ~12-20 ms for SSAO at 1080p-1440p;
  PBR/AO material maps and terrain AO carry contact shading.
- Post-process canvas shader (`game/shaders/post_process.gdshader`): subtle
  vignette, low-amplitude animated film grain, slight desaturation/contrast and
  cool-shadow/warm-highlight split. No heavy colour-LUT dependency.
- SSR, SSIL and SDFGI remain **off** on the reference budget. They are valid
  Forward+ follow-ups behind a quality setting, not current dependencies.

### Materials and surfaces

- Every imported world/character material used by models resolves to a
  deterministic recipe (albedo detail + tangent-space normal map where
  available, roughness/metallic variation, muted emission only for lamps).
- Hero surfaces (ground, fields, roads, mud, puddles, plaster, brick, concrete,
  wood, roof, metal, foliage, stone, fabric, uniforms, helmets, leather/gear,
  skin) must not read as flat placeholder colours.
- Weather wetness darkens exposed surfaces and lowers roughness / raises
  specular response; puddles and wheel ruts are glossy and sky-reflecting
  rather than painted blue.
- Prepared model meshes share cached textured world materials; source assets
  and embedded MTL material names are preserved so generator improvements flow
  through without editing `game/assets/**` here.

### Composition and scale

- One shared **2 km x 2 km historically inspired playable battlefield**
  (`2048 m x 2048 m`, `half_extent 1024 m`, full-map boundary at +-1024 m)
  sits inside a lower-detail **3072 m x 3072 m outer visual heightfield**
  (`outer extent 1536 m`, `step 32 m`) whose edge samples the playable height
  and blends continuously into rolling outer ridges/rims (with a small skirt
  under the playable mesh to avoid z-fighting), plus horizon landmark
  silhouettes, forest, smoke and haze. See `ADR-0006-shared-open-world-map.md`
  and its 2026-12-27 2 km amendment.
- The playable interior is a deterministic authored + procedural **elevation
  heightfield** (16 m cell playable mesh/cached 32,768-tri trimesh collision,
  128 x 128 cells): rolling relief with 20 hills, 6 depressions and 83 graded
  pads, battery ridge, town terrace, flat rail-yard, woodland/causeway
  terrace and carved marsh pond/creek basin; heights span about -5.25 m to
  +29.43 m (POI centers: town +12.01 m, ridge +25.39 m, rail yard +11.39 m,
  farmstead +5.19 m; pond basin -5.25 m / water -1.54 m). Roads, field/mud
  patches, craters, puddles, banks, creek/pond water, tracks and scatter
  conform to the height; 83 pads keep staging, insertion, objectives,
  extraction and enemy/reinforcement spawns level and safe
  (`max_grade_degrees 34`, local 1 m-sampled slopes peak ~31.3 deg, inside the
  46 deg movement floor limit).
- Four large historically inspired POIs (390-400 m radii: Sainte-Mère-Église
  town square, Pointe du Hoc battery ridge, Vire rail marshalling yard, La
  Fière causeway/farmstead) are spread across the 2 km map, linked by 67 roads,
  a central market crossroads hamlet, six outlying farms, 47 field patches,
  23 mud patches, 52 craters, 35 puddles, an 18-point creek + marsh pond,
  field crops/hedgerows, and distant vista. The active POI is fully dressed
  with authored landmarks/cover grounded on the terrain; remote POIs start as
  sparse grounded landmarks and stream in full deterministic dressing when the
  player comes within 560 m.
- Objective and extraction sites are authored set pieces with quiet muted
  markers and practical lights, all seated on sampled terrain height; ground
  cover/spawn/pad/route tests cover all four active sites and must stay green.
- Ambient battle backdrop: deterministic seeded schedule of distant shell
  bursts, tracer streaks and gun flashes beyond the +-1024 m boundary, capped
  at 8 active effects; never neon and never damaging the player.

### Character, weapon, and combat presentation

- Enemy/ally/officer modular rigs hold a readable rifle stance, walk with a
  grounded stride/arm swing and body bob, settle to a subtle breathing idle,
  flinch backward on hits, kick on firing, and leave a fallen body with a
  dropped rifle. Downed/dead players collapse in place.
- First-person weapon presentation: lower-right hip pose plus per-weapon ADS
  poses derived from each view model's actual sight anchors (rear/front iron
  sight line or scope ocular axis aligned to camera center), per-weapon ADS FOV
  (marksman scope 24 deg magnified view), ADS-damped mouse sway / walk bob /
  idle sway, reload dip/roll/yaw, recoil spring/recovery, muzzle flash + light
  + smoke puff, and ejected casings that settle on the ground. No static gun
  glued to the camera and no permanent HUD aiming dot/crosshair at hip or ADS
  (RMB shows the real iron-sight picture; only a brief confirmed-hit marker is
  drawn by the HUD). Sight clearance uses a raised pistol ADS near plane (clips
  the hammer behind the rear sight), MG ADS hides the obstructing carry-handle
  wood surface only while aimed, and the scoped rifle hides its opaque view
  model behind the full-ADS optical overlay.
- Grounded first-person movement presentation: weighted ground acceleration and
  crisp deceleration/no ice-sliding, single grounded Space jump (~5.5 m/s launch /
  ~0.69 m apex, no double jump or hold-repeat, coyote/buffer windows, crouch
  requires headroom), forward-only sprint, hold-to-crouch with a smooth
  collision/eye-height drop (feet planted), and an embodied view-motion layer kept
  separate from aim pitch/FOV/recoil: distance-driven stride cycle (no time/rail
  bob or wall bobbing), subtle idle breathing, damped accel/decel lean, small
  strafe roll/shift, slight turn roll that never alters yaw/aim, crouch transition
  weight, speed/crouch/ADS attenuation (ADS nearly still), bounded landing dip,
  and coherent phase-fed weapon bob; plus a tiny `CROUCH`/`SPRINT` HUD stance
  label shown only while active.
- Combat FX: short unshaded tracer streaks, impact dust puffs, small sparks and
  capped dark scorch decals on world hits, dust puffs for enemy/remote muzzle
  fire, blood-free hit feedback.

### Readability and UI

- Objective/extraction markers stay muted and restrained; enemy HP feedback is
  desaturated olive/rust rather than bright arcade green/red.
- HUD/briefing remain readable at 1280x720 and above; post-process sits below
  the HUD CanvasLayer so text is never varnished.
- Relay/transition affordances stay diegetic-leaning and consistent with the
  shared command-post UI theme.

### Mission HUD principle and acceptance criteria

- **Clear view first:** the gameplay HUD is minimal, edge-anchored and
  low-opacity so the center view stays unobstructed. No solid/dim full-screen
  backdrop panel, no persistent multi-line stats/debug wall, no always-on
  controls help line, and no mission/contract/setting/enemy-composition block
  during normal play. Text uses muted bone/olive/amber/rust with a subtle dark
  outline only for contrast; layout tokens target a 1080p reference and fit
  1280x720 with ~16-24 px edge margins.
- **Information architecture (all essential info retained, contextual):**
  - Center: no permanent hip-fire/ADS reticle dot or crosshair; RMB uses the
    weapon's real iron/scope sight picture. Only a brief transient `X` hit
    marker appears on confirmed hits (~0.22 s rust body / ~0.25 s amber
    `COLOR_HEADSHOT` headshot), hidden while downed/dead. Scoped rifle full ADS
    adds a circular optical scope mask with thin muted duplex reticle lines
    (open center gap, no dot) over the magnified 24 deg view.
  - Top-left: single active-objective tracker — `OBJ n/total`, current
    objective description, compact eliminate remaining count and
    completed/extraction-ready summary; other/completed objectives hidden.
  - Top-center: compact waypoint line (`OBJ n · 42m ahead` / `EXTRACT` /
    `EXTRACT LOCKED`) with distance and direction.
  - Bottom-left: vitals cluster (HP number + slim health bar, low-health /
    downed / KIA status) and tiny teammate rows only when co-op has peers.
  - Bottom-right: weapon name + `mag / size` ammo and low-ammo / empty /
    reloading state.
  - Center-lower: single contextual prompt with keycap glyph `E` + action only
    when relevant (revive, secure/confirm, extract, locked/unavailable,
    downed/KIA) and a 140-180 x 4-6 px progress bar only while holding or
    reloading.
  - Transient feedback: max 3 event-feed lines (~3 s lifetime, deduped,
    fading) near the screen edge; subtle 15-18 px top banner that fades;
    restrained peripheral damage flash, low-health edge vignette pulse and
    directional hit indicator.
  - Markers: 12 px edge-clamped markers for the active objective and extraction
    only; no `NEXT OBJ` clutter, completed objectives hidden, extraction muted
    when locked.
  - Briefing/pause: HUD hidden while modal briefing/pause is open; `H` toggles
    full HUD visibility for inspection; all HUD controls ignore mouse input so
    gameplay capture is unchanged.

## Command-Post UI Design System (Menu Screens, V1-072 / V1-073)

- **Palette and mood:** grounded bone/olive/field-green panels with brass/amber
  accents and restrained rust warnings; no neon, no arcade gradients and no
  low-contrast grey-on-grey micro text. Text stays readable at 1280x720 and
  1920x1080 with 13-15 px body copy and 11 px micro labels reserved for
  metadata/chips.
- **Backdrop and motif:** each screen stacks a deep vertical gradient, a
  procedural `CommandBackdrop` operations table (faint Cotentin map with
  fields/contours/river/roads/towns/landing arrows, drafting grid, warm lamp
  pools, deterministic paper grain/scratches, registration/ruler ticks,
  compass and emblem watermarks, vignette; low-rate lamp/dust flicker skipped
  in headless/reduced motion) and brass top rails. `CommandEmblem` insignia and
  procedural `CommandGlyph` iconography appear on branding/navigation/summary
  surfaces. Art stays low-alpha under content and ignores mouse input.
- **Surface hierarchy:** shadowed panel kinds (base, inset, hero with top
  accent rail, status strip, card, banner, brass callout, rail callout, modal)
  plus framed header logo plate/rule. Buttons show unmistakable tab/
  primary/secondary/ghost/danger hierarchy with hover, pressed, disabled and
  expanded focus-ring states; cards/class cards use accent left rails and
  active dots; uniform palettes use color swatch buttons with check state,
  headgear/class kits use glyph buttons, stats use meter rows and gear/roster
  counts use pips. Minimal labels, tooltips for secondary detail and compact
  detail drawers replace dense text/chip walls.
- **Screen flow:** Boot pairs brand identity + glyph badges with a large active
  showroom, compact icon menu and a quiet bottom-left updater; Command Post
  leads with compact header/icon tabs/visual flow stepper, large platform bays
  (Deploy/Mercenaries/Recruit/Armory), dominant layered contracts map with
  selected mission drawer and compact pin tabs, minimal-until-connected LAN
  lobby and glyph-led onboarding; Loading centers emblem/mission/progress;
  Results leads with outcome banner + squad manifest cards and concise cause/
  rewards/progression rows; Settings groups Audio/Aim/Display & Accessibility
  preferences with keycap controls/keybind grid; Profile uses compact record
  rows and action buttons. Visible text-density budgets guard main screens.
- **Motion and focus:** short (<=0.2 s) headless-safe screen entrance fades
  only (no blocking transitions), low-rate 2D backdrop flicker disabled under
  reduced motion, static `UPDATE_ONCE` platform previews disabled on hidden
  tabs, initial keyboard focus on the primary action, short tooltips/icons on
  key controls, and implicit Godot focus traversal between controls. Headless
  tests never depend on animation timing.
- **Readability/layout QA:** automated stress checks assert menu roots fit
  within 1280x720 content bounds with a full roster and hard contract; manual
  visual QA at 1280x720 and 1920x1080 on real scenes is still required before
  closing V1-072/V1-073/V1-078.

## Performance Budget and Settings

Reference target from ADR-0003: 60 fps average at 1920x1080 on the reference
spec (4-core ~3.0 GHz, 8 GB RAM, Vulkan-capable GTX 1050 2 GB / Iris Xe class),
never sustained below 30 fps during peak ambient battle/VFX moments; mission
entry under 30 seconds on SSD.

Project defaults (`project.godot`):

- `rendering_method = forward_plus`, `rendering_method.mobile = mobile`
- FXAA (`screen_space_aa = 1`), anisotropic filtering level 3 (8x)
- Directional shadow atlas 4096, soft shadow filter quality 3
- SSAO quality 1 (disabled in the mission Environment by default; PBR/AO maps
  carry contact shading), glow upscale mode 1, volumetric fog 64x64x64

Scene budgets currently enforced by code/tests:

| Budget | Cap | Notes |
|--------|-----|-------|
| Same-frame ambient battle events | 8 active | deterministic 24-event cycle, ~5 s spacing, beyond the 1024 m boundary |
| Transient combat FX nodes | 48 | dust/spark/tracer, short lifetimes |
| Impact decals | 24 | oldest replaced |
| Fog bank volumes | 6 | density <= 0.09, soft ellipsoid falloff, sized for sectors |
| Particle total (CPUParticles3D `amount`) | <= 1200 | typical ~200-700 (world + weather + leaves), lower in dry presets |
| MultiMesh scatter instances (all scatter/forest/reeds/crops/rural layers) | <= 9000 | 2 km map: crops 2,050, field boundaries 497, distant forest 360, reeds 160, grass/rock/bush 1,960, treeline 520, env scatter ~2,700, rural layers 390 (bocage 150/tree lines 70/orchards 27/walls 50/fences 45/poles 48), depot rail sleepers 384; measured 8,562-8,946 after map-liveliness footprint avoidance |
| Collidable env solids / world graph | 667 EnvSolid props (plus rural colliding clusters); graph score <= 3000 | 2 km map (trees/rocks/boulders/deadwood/crates/barrels/ammo/ladders), measured graph max ~2,703; playable trimesh body, outer terrain frame body and 32 boundary wall segments; remote POIs sparse until 560 m stream |
| Map-liveliness authored clusters | 56 merged clusters / <=12 surfaces each; <=1,600 tris each (~32,084 total); 322 primitive colliders | `MapLiveliness` root child; one ArrayMesh + one StaticBody3D per cluster + conforming ground patch; placement clears roads/water/slopes/zones |
| Liveliness ambient visual actors/props | 12 sentries, 4 patrol routes (8 soldiers), 17 flags (cap 18), 16 smoke emitters (cap 16), 18 fire glows (cap 18), 8 shadowless practical lights (cap 8), 2 bird flocks (5 birds each) | Purely visual (no physics bodies on figures/network state); visibility range 420/245/190 m; patrols pause/hide outside 245 m; practical lights distance-culled |
| Scene graph nodes (world build) | < 3000 enforced by test | 2 km terrain/overlays + active POI dressing; no million-node ready build |
| Volumetric fog density | 0.0011-0.0018 | weather-dependent, `volumetric_fog_length = 1600 m` for the 2 km vista |
| Directional shadows | 2 splits, 130 m max | 4096 atlas, soft filter (local realism budget) |
| Camera far | 3800 m | 2 km map + 3072 m outer vista/ridges + fog falloff |
| SSR / SSIL / SDFGI | off | documented follow-ups behind quality settings |

## World Realism Pass (2026-12-26)

This pass adds a dedicated world/terrain/sky/atmosphere layer on top of the
Forward+ baseline, using only the existing generated textures/models and
falling back cleanly when a shader or texture is absent.

### Sky and atmosphere

- `game/shaders/overcast_sky.gdshader` (`shader_type sky`): layered drifting
  cloud deck (two scale layers + slow macro layer, time drift), low horizon
  light break biased toward the sun azimuth, soft sun glow through haze, muted
  distant fire glow near the horizon, ground hemisphere colors. No clipping to
  white in warm dusk; weather presets drive coverage/speed/haze/glow parameters
  (`overcast_dawn`, `mud_rain`, `dusk_ember`). Missing shader falls back to the
  panorama texture, then the procedural palette sky.
- Distant atmosphere: 7 soft horizon haze-bank billboards, 5 horizon smoke
  columns on outer terrain, 3 distant fire glows + flickering volumetric
  lights, 3 sweeping searchlight beams, 9-bird silhouette flock.

### Terrain and world composition

- `OuterTerrain`: 1536 m x 1536 m heightfield mesh (96 x 96 cells at 16 m
  spacing, deterministic outer ridges/rims up to ~30 m relief beyond the
  boundary) whose boundary vertices sample the playable terrain height for a
  continuous seam and whose interior sits on a slight skirt under the
  playable mesh, with trimesh collision body (`OuterTerrainBody`). Outer mesh
  geometry is cached by dimensions + terrain signature across mission
  instances for headless test speed.
- `PlayableTerrain`: deterministic 2048 m x 2048 m heightfield mesh (128 x 128
  cells at 16 m spacing, 32,768 triangles, `terrain_ground.gdshader`, cached by
  terrain signature) with cached trimesh collision (`PlayableTerrainBody`)
  covering the full +-1024 m playable square. Authored/procedural elevation in
  `maps.json`: rolling relief with 20 hills, 6 depressions, water carve (marsh
  pond basin/creek channel) and 83 graded/flat pads derived from explicit pads
  + POI/spawn anchors; the 3072 m outer visual heightfield uses 32 m cells.
  Roads (with ruts/shoulders/puddles), field/mud patches, crater rims/pits/
  pools, field puddles, pond banks/creek banks/water ribbons, rail siding
  ballast/rails/sleepers, sunken-lane banks, embankment mounds, grass/rock/
  bush/crop/hedgerow scatter and boundary wall segments conform to sampled
  heights. Playable surface range is ~ -3.7 m to +29.4 m; pond basin/water
  levels and creek channel are carved into the lowland; legacy fallback maps
  without `elevation` stay flat.
- Outer terrain is rendered with `terrain_ground.gdshader`; 6 horizon ridge
  hill silhouettes, 9 horizon land/Bocage landmarks, 5 smoke columns and 3
  distant fire glows sit on the heightfield at deterministic positions; 20
  horizon smoke/fire/searchlight/pixel-budget elements remain capped; crop
  rows (<=1280), hedgerow field boundaries (<=128), pond reeds (<=96),
  perimeter treeline (<=260) and distant ridge forest (<=240) use capped
  deterministic MultiMesh scatter.
- Sunken lane cut with raised banks and puddles near the hill sector, spoil
  banks, 20 authored shell craters plus 28 seeded extra craters in the
  surrounding fields, grounded on terrain.
- Water feature: scaled pond with two lobes sitting on the carved basin water
  level, muddy conforming bank, reeds, and a winding creek ribbon across the
  east/south fields with conforming bank ribbon (purely visual, no blocking
  collision; water avoid zones keep scatter/crops/site points clear).

### Ground and water shading

- `game/shaders/terrain_ground.gdshader`: world-space detail blending of
  existing ground grass/mud/dirt albedo + normal PNGs, low-frequency macro
  variation to break tiling, slope/dirt/rock blending, weather wetness
  darkening + gloss, flat-hollow puddle sheen, and distance tint. Stable
  palette/fallback path if textures are absent.
- `game/shaders/water_surface.gdshader`: dark depth-blended water with two
  scrolling normal layers, vertex ripples, fresnel sky sheen, rain-ring
  normals, wetness/weather uniforms and muteable fallback. Used for pond,
  creek, field/road puddles and crater pools.

### Living battlefield and lighting integration

- Ambient battle schedule stays deterministic and capped (24 events, max 8
  active flashes/tracers/shells); shell events now leave a rising smoke plume.
- Each mission sector carries its own local burning ruin/wreck fire(s) with
  flickering volumetric lights and embers plus staging/sector lanterns;
  wind-blown leaves/ash/dust particles follow the player; five distant allied
  patrol silhouettes stand on the far north outer ridge; three searchlights,
  three distant fires, horizon smoke columns and haze banks ring the map.
- Outdoor lighting coherence: sun shadow range extended to 130 m (local
  detail), volumetric fog length 900 m, camera far plane 2200 m, terrain/water
  wetness tied to the active weather preset. Forward+ settings and
  SSR/SSIL/SDFGI policy unchanged.

## Character Realism Pass (2026-12-26)

The procedural character set was rebuilt in two passes: first from primitive
mannequins to modular anatomical soldiers, then a PUBG-level grounded realism
escalation focused on what reads at showroom and in-mission distance rather than
microscopic sculpt density or AAA/offline-render parity.

- **Coverage:** 9 modular parts (`ally_torso`, `ally_leg`, `ally_arm_l/r`,
  `enemy_torso`, `enemy_leg`, `enemy_arm_l/r`, `officer_torso`), 3 composed
  full soldiers (`soldier_ally/enemy/officer`), and 5 first-person view
  arms/weapons (`view_*`), plus the 5 world weapon models.
- **Anatomy/silhouette:** smooth `loft`/`sweep` surfaces for shoulder/clavicle/
  chest/waist/hip taper, deltoid/bicep/tricep/forearm shaping, sculpted thigh/
  knee/calf trousers and boots; simplified but readable heads with cranium, jaw,
  chin, cheekbones, brow ridge, recessed eye sockets, sclera/iris/pupil eyes,
  upper/lower eyelids, brows, nose bridge/tip/wings/nostrils, philtrum, lips,
  jawline and textured hair/sideburns; ears with helix/antihelix/concha/tragus/
  lobe; neck with sternocleidomastoid and throat; style-varied ally/enemy/
  officer faces.
- **Hands/arms:** layered gauntlet cuffs with rolled edges/straps/buckles/
  rivets; palm/thenar/hypothenar/knuckle pads and back-of-hand leather guards;
  four three-segment fingers with knuckle joints, rounded tips and leather tip
  guards plus an articulated opposing thumb gripping the weapon; sleeve folds,
  elbow reinforcement patches, cuffs, watches and sleeve/rank patches.
- **Uniform/gear:** tunic collars/rolled edges/lapels/collar tabs/placket/
  buttons/chest-and-hip pockets with pleats/flaps/stitching, belt/keepers/
  frame-buckle/prong, 4-6 ammunition pouches, Y-straps/adjusters/D-ring cross
  strap, enlisted packs/bedroll/straps/mess tin/gas-mask bag/canteen/entrenching
  tool/bayonet/grenades/bandolier with cartridge loops, officer map case/rolled
  documents/binoculars/holster/Sam-Browne cross strap/marker flags; Brodie
  helmet with wide brim/rolled rim/rivets/cloth band/netted scrim/chinstrap,
  Stahlhelm with flared skirt/visor lip/lugs/rivets/net/foliage strips, officer
  peaked cap with band/flared crown/red piping/leather visor/cord/buttons/
  wreath-and-cockade badge; allied puttees with wrapped cords/binding straps vs
  enemy tall leather jackboots with shaft creases/straps/buckles; welted boots
  with layered soles/heel blocks/tread lugs/welt stitch/toe caps/laces/eyelets.
- **Materials/textures:** dedicated controllable character PBR sets
  (`char_skin`, `char_wool`, `char_leather`, `char_canvas`,
  `char_helmet_paint`, `char_weapon_wood`, `char_weapon_steel`) at 512px
  (skin/wool/leather/helmet) and 256px (canvas/weapon wood/steel) with tileable
  albedo, tangent-space normal `_n`, grayscale roughness `_r`, ambient occlusion
  `_ao`, and metallic `_m` for painted steel/armor + weapon steel (30 PNGs,
  ~5.2 MB). `CharacterMaterialLibrary` binds albedo/normal/roughness/AO/metallic
  maps, UV scale, wetness darkening/gloss and palette tint overrides, falling
  back to source colors/roughness if textures are missing.
- **Presentation/wiring:** `MercenaryModelPreview` applies the character
  material library to every modular/weapon surface, preserves identity palette/
  skin/helmet color overrides, and uses a neutral showroom back wall/floor,
  layered key/fill/face-fill/warm-and-cool rim lights, subtle glow/SSAO/
  filmic tonemap, contact shadows, refined pedestal and tighter full-body
  camera framing. Mission `_prepared_model_mesh` routes character/weapon models
  through `CharacterMaterialLibrary` (world props stay on world recipes), and
  mercenary appearance overrides retain PBR textures while keeping exact
  identity color tints.
- **Compatibility:** model names/registry order, native ~1.70 m scale,
  feet-on-ground origin, humanoid +Z facing, torso/leg/arm attachment origins,
  all existing embedded material names, primitive preview/mission fallbacks and
  deterministic stdlib-only output / `--check` are preserved.
- **Budgets:** 54-model set 288,562 triangles / 21,865,466 bytes (~20.85 MB)
  against 340k-triangle / 24 MB caps and a 1.5 MB per-OBJ cap; character assets
  (17 modular/full/view models) 158,088 triangles / ~11.76 MB; full soldiers use
  a same-silhouette LOD path (~15.0k-15.7k triangles, ~1.12-1.22 MB per OBJ)
  and modular parts stay practical (~4.2k-16.5k triangles per part).
- **Verification:** `test_build_3d_assets.py` (17 tests), `test_build_textures.py`
  (14 tests), `character_materials_test.gd` (3 tests), updated
  `mercenary_model_preview_test.gd`/`model_assets_test.gd`/
  `mission_realism_test.gd`/`mission_graphics_test.gd`, clean
  `godot --headless --path . --import --quit` importing all 54 OBJs + all
  textures/character sets, and local Forward+ GPU render probes of the showroom
  preview.
- **Remaining limits:** procedural mid-poly geometry without skeletal rigs,
  weight painting, cloth/hair/skin shaders beyond generated PBR maps, scanned
  likenesses or facial blendshapes; faces/hands are believable game-scale
  sculpts rather than AAA hero close-ups; test-only local Forward+ showroom
  probes are not a substitute for manual GPU visual QA on reference hardware at
  gameplay resolutions.

## Grounded Texture and PBR Realism Pass (2026-12-26)

The procedural texture generator (`tools/build_textures.py`) was rebuilt away
from simple bright procedural patterns toward muted, weathered WWII surfaces,
and the companion PBR maps are now wired into the renderer instead of only
being generated.

### Texture set (55 PNGs, ~10.6 MB, ~55 s deterministic generation)

- **Palette/guards:** all 13 material albedos use desaturated dirty-earth,
  olive, slate, rust-brown and bone-grey palettes (mean sampled saturation
  <= 0.40; vivid pixel fraction <= 6% only for tiny rust/lichen accents; no
  clipped highlights) with multi-scale grain, wear, stains and irregular
  structure rather than flat colours or cartoon blobs.
- **Ground sets (512px):** `ground_grass` is patchy damp/dry grass with bare
  churned earth, stubble and muted olive/straw variation; `ground_mud` has dark
  wet/dry churned mud, ruts, pebbles, sparse dry cracks and low-roughness
  puddles; `ground_dirt` is compacted dusty earth with pebbles, twigs, dry
  patches and subtle wheel tracks. `ground_dirt_ao.png` was added (AO now 12
  materials).
- **Masonry/wood/roof/metal/rock (512px):** `plaster` is aged stained off-white
  stucco with damp patches, sparse cracks and spalled brick/mortar patches;
  `brick` has irregular eroded mortar, chipped corners, varied muted red/grey/
  dark bricks with soot/damp/moss; `concrete` has board-form seams, aggregate/
  pits, stains, sparse cracks and damp/moss; `wood` is aged grey-brown planks
  with grain, knots, splits, weathered silvering, damp and rust-stained nails;
  `roof` has muted clay/slate tiles with chipped edges, moss/lichen and damp/
  soot; `metal` is dark painted steel with chipped bare-steel edges/scratches,
  muted rust blooms, patina/oil streaks, seams and rust-haloed rivets; `rock`
  is layered/fractured grey-brown strata with mineral grain, cracks, lichen and
  damp crevices.
- **Foliage/fabric/water (256px):** `foliage` is dark muted mixed olive/forest
  green with organic leaf-cluster noise, dry yellow-brown variation and deep
  gaps; `fabric` is irregular muted khaki/grey wool-canvas weave with slubs,
  folds, stains and wear; `water` is dark murky green-brown/grey with subtle
  ripples, sediment, scum and faint foam.
- **Normals/AO/roughness/metallic:** tangent-space normal maps now carry
  visibly stronger, physically plausible multi-scale relief (std > 2% of range);
  roughness encodes wetness/material roles (mud puddles low, grass/cloth/earth
  matte, metal paint/rust split, water glossy); AO covers 12 materials with
  broad cavity occlusion; metallic stays mostly non-metallic painted steel/
  weathered roof with bare-steel chips reaching high values.
- **Sky/smoke:** `sky_overcast.png` (1024x512 2:1) is a muted layered overcast
  panorama with softer cloud contrast, pale horizon break, restrained glow and
  non-clipped highlights; `smoke_puff.png` (128x128 RGBA) is softer, neutral
  grey and more irregular, with a transparent border.
- **Budgets:** 55 files total ~10.6 MB (15 MB test-enforced ceiling); generator
  runs in ~55 s stdlib-only; filenames and existing base/normal stems preserved
  (`--out/--check/--list` unchanged; character-specific additions remain owned
  by the character realism slice).

### PBR wiring and shaders

- `mission.gd` binds companion maps via `_bind_pbr_companion_maps`:
  `StandardMaterial3D.roughness_texture` (RED channel), `ao_enabled` +
  `ao_texture` (RED, `ao_light_affect ~0.32`) and `metallic_texture` (RED) on
  world materials (`_world_material`), textured/ground/water fallback materials
  (`_textured_material`) and the extraction pad material; missing files degrade
  cleanly without errors. Roughness/AO/metallic base values and weather wetness
  still modulate the maps.
- `terrain_ground.gdshader` now samples ground grass/mud/dirt roughness and AO
  maps (with `has_roughness`/`has_ao` fallbacks), drives blended roughness/wet
  sheen and AO from them, keeps puddle gloss/darkening, and blends rock normal/
  roughness variation.
- `water_surface.gdshader` samples `water_r`, derives fresnel/murk-modulated
  roughness, and uses a darker, more restrained fresnel sky reflection; ripple/
  rain-ring normal detail retained.
- `overcast_sky.gdshader` uses domain-warped layered fbm clouds, softer cloud/
  rim contrast, muted sun/haze/fire glow and lower clipping ceiling.
- WWII environment palette and weather sky params are slightly darker/more
  desaturated (slate-grey sky, muted olive/earth fields, cooler fog) while
  keeping all weather preset relations and Forward+ environment settings.
- Automated guards: `test_build_textures.py` (15 tests incl. muted/anti-cartoon/
  no-clipping, PBR-map consistency, sky/smoke softness, 15 MB budget, committed
  sync), `mission_realism_test.gd` (PBR companion map import/binding),
  `mission_world_realism_test.gd` (terrain/water roughness/AO shader params),
  `model_assets_test.gd` (12 AO maps incl. `ground_dirt`) — 259 GDScript tests/
  28 files. Clean `--import` + shader compile probe passed.
- **Still pending:** manual visual QA of the new textures/PBR/shader/palette
  pass on reference hardware (V1-027), and folding companion maps into the
  per-merc appearance-override material helper (character slice).

- **Performance/LOD budgets:** a 2026-12-27 visibility/LOD pass
  (`mission_performance_test.gd`, `battlefield_test.gd`) adds lightweight
  scatter proxies (<=220 tris/model; hedgerow proxy), structure 420 m / prop
  230 m visibility ranges, shadow culls for far/soft scatter and small props,
  distance-gated practical/interior/fire lights, 630 m/560 m site visibility
  hysteresis with collider toggle, optimized terrain overlay/sky shaders,
  in-mission SSAO off by default (project SSAO quality 1; local probe showed
  SSAO costing ~12-20 ms), 20 Hz HUD/enemy-rig updates, cached enemy LOS/cover
  probing, far-enemy throttle, lightweight ambient actors, and view/proximity-
  gated `BattlefieldRules.step_subset` simulation. Local GTX 1070 Ti Forward+
  probes (2560x1440 fullscreen and 1920x1080 windowed) cut MultiMesh primitives
  ~52M -> ~0.9M/frame and staging gameplay from ~85 ms to ~10-12 ms (~87 fps);
  live 1080p station averages measured ~9-17 ms (close-combat POI center
  ~17 ms / ~59 fps, 40 m overview ~20 ms / ~50 fps). Manual
  reference-hardware 1080p soak/visual QA remains pending (V1-027).

## Verification

Automated structural/behavioural checks:

- `tests/unit/ads_sight_picture_test.gd`: per-weapon ADS sight anchors align
  rear/front iron sights or scope ocular axis to camera center, hip pose stays
  lower-right, runtime ADS convergence/FOV/near-plane behavior, no permanent
  hip/ADS/reload reticle dot, transient hit marker fade/headshot accent,
  scoped rifle optical overlay/hide/restore and MG carry-handle ADS clearance.
- `tests/unit/mission_graphics_test.gd`: Forward+ project settings,
  Environment post-processing flags/bounds, weather preset determinism/muting,
  weather particles/fog banks/vista nodes/budget, post-process layer + HUD
  ordering, weapon ADS/sway/reload/muzzle smoke, rig walk/idle/flinch/recoil
  pose + corpse/dropped rifle, deterministic/capped ambient battle schedule,
  impact decals/transient caps, material coverage + wetness.
- `tests/unit/mission_realism_test.gd`: textures import, muted palettes,
  custom sky shader/fog/filmic environment baseline, material recipes/prepared
  meshes, PBR companion-map import/binding (roughness/AO/metallic), scatter
  determinism, restrained markers.
- `tests/unit/mission_world_realism_test.gd`: world shader presence/features,
  sky shader material + weather sky parameters + environment wiring, outer
  heightfield relief/bounds/seam/determinism + trimesh collision, terrain/water
  material wetness/rain/puddle uniforms + texture binding, water feature
  geometry/pond/creek/reeds/avoid zones, crop/field-boundary/distant-forest
  caps + road/pond avoidance + determinism, living battlefield node counts +
  particle budget across all three presets, shell smoke/fire glow animation,
  gameplay clearance and playable terrain mesh/trimesh preservation.
- `tests/unit/map_elevation_test.gd`: mesh-sampled runtime height grounding,
  distinct sector heights/relief/pond/creek lowland, elevation parameters/pads/
  grade validation (anchors, roads, dense playable grid), Python/GDScript parity
  fixture, playable heightfield mesh/trimesh coverage and material, seamless
  outer edge, grounded site props/players/objectives/extraction/enemies across
  all four missions, sparse + streamed remote site grounding, mesh caching and
  headless build/node budget; `tests/unit/map_grounding_geometry_density_test.gd`
  adds rendered-mesh triangle equality, pond water-carve protection and shoreline
  alpha, merged conforming road/junction geometry, feathered overlay conformance,
  rural layer grounding/clearance/determinism and total MultiMesh/graph budgets
  including the active rail depot.
- `tests/unit/map_liveliness_test.gd`: authored 56-landmark coverage across
  routes/hamlets/POIs/kinds, pure patrol/pose determinism and bounds, bounded
  merged geometry/surfaces/colliders per builder kind, grounded/road-water-slope-
  zone-clear deterministic placement across all four missions, MultiMesh/graph/
  particle/light budgets, and view-gated animated purely-visual patrols/
  sentries/flags/birds/smoke/lights.
- `game/tests/integration/content/test_maps_missions_validation.py`: landmark
  schema/root/id/kind/bounds/yaw validation failures + committed 56-landmark
  diversity/water-clearance checks.
- `tests/unit/model_assets_test.gd`: imported model/material coverage, map
  bounds/spread, world build and spawn/objective/extraction/enemy clearance,
  plus character anatomy/uniform/headgear/boot/glove and silhouette/proportion
  regression guards and full-figure anti-blockout checks.
- `game/tests/unit/tools/test_build_3d_assets.py`: deterministic generator
  registry/material/palette/UV/orientation checks, loft/sweep/lathe/ring/rock
  topology, character anatomy/uniform/silhouette guards, 340k-triangle / 24 MB
  total + 1.5 MB per-OBJ budgets and committed-asset `--check` sync.
- `game/tests/unit/tools/test_build_textures.py`: 85 PNGs including 7 character
  PBR sets (30 maps) with albedo/normal/roughness/AO/metallic variation, sizes,
  seamless tiling, determinism and committed `--check` sync.
- `tests/unit/character_materials_test.gd`: character material recipe coverage,
  `char_*` texture import/companion map binding, PBR map wiring in preview and
  mission prepared meshes, character-vs-world weapon texture routing, and exact
  identity tint preservation.
- `tests/unit/map_site_layout_test.gd`: shared 2 km map/4-large-POI loading,
  per-mission distinct site/insertion/objective/extraction/weather/enemy
  layout, runtime spawn/objective/extraction/enemy placement, partial/legacy
  fallback, sparse remote landmarks + dense active sector + streaming upgrade
  on approach, all-site clearance/world build, scatter cap/scene bound.
- `docs/design/ADRs/ADR-0006-shared-open-world-map.md` + 2026-12-27 2 km
  amendment: shared 2 km historically inspired map, four large POIs,
  deterministic elevation model/POI heights, grade limits, outer seam,
  grounding and 560 m streaming; manual visual/perf QA pending.
- `tests/unit/mission_hud_test.gd`: compact HUD layout/size bounds, edge
  anchors/margins, pointer-transparent controls, muted palette, objective
  tracker and eliminate count, vitals/low-health/downed/KIA + vignette,
  co-op-only teammate rows, weapon/ammo/reload progress, contextual prompts +
  key glyph, no-dot reticle/transient hit marker/damage/banner fade, event-feed
  dedupe/cap/expiry, marker
  filtering/waypoint text, briefing/pause hiding + `H` toggle, and mission
  refresh integration.
- `tests/unit/ui_polish_test.gd`: layered backdrop/emblem and headless-safe
  entrance/focus helpers, procedural glyph/swatch/meter/pip helpers, visible
  text-density budgets per screen (Boot, all command tabs, armory-ready,
  Loading, Settings, Profile, Lobby, Results, onboarding), panel/button depth/
  focus states, keycap/stat-tile/divider/chip helpers, Boot identity/updater
  grouping/primary action, Shell tabs/flow/roster cards/empty state, Armory
  readiness/checklist/gating/swatches, Lobby minimal-offline state/chips/slots/
  copyable host address, Results outcome banner/meta chips/progression panels/
  primary-action swap, Settings grouping/keycaps, and 1280x720 full-roster/
  hard-contract fit checks.
- `tests/unit/movement_controller_test.gd`: movement speed/crouch/sprint
  scaling, strafe/backpedal/diagonal limits, ground accel/decel + low stop
  drift + reversal, reduced air control/gravity/floor stick, crouch blend
  timing, capsule/eye geometry with fixed feet, ceiling headroom probe block
  and clear behavior, landing-dip bounds/recovery, mission stance/camera safety
  (pitch/FOV untouched), and tiny stance HUD indicator.
- `tests/unit/player_jump_test.gd`: grounded jump speed/apex/airtime,
  pressed-edge/hold-lockout, jump buffer/coyote timing, no double jump,
  pause/briefing/dead/leaving suppression, briefing Space lockout, crouch
  headroom blocking/stand-launch, and airborne floor-snap disable/restore.
- `tests/unit/view_motion_test.gd`: deterministic spring/damp helpers,
  distance-driven stride phase and stop/blocked/airborne freezing, run/sprint/
  crouch stride differences, bounded position/roll/pitch across mixed states,
  smooth stop decay to idle breathing, pause/dead suppression, ADS attenuation,
  accel/decel lean spring, strafe roll/shift, turn-roll inertia without yaw lag,
  crouch weight settle/recovery, airborne decay/landing resume, and mission
  camera/weapon-bob-hook integration.

- CI `godot-tests` (headless) and `net-smoke` lobby/mission flows.
- Local developer probe: shaders compiled and the built world rendered under a
  real Forward+ (Vulkan) render probe; a temporary local Forward+ ADS/no-dot
  stage probe also captured hip, iron-sight ADS, hit-marker and scoped-overlay
  frames for all five view weapons. This is a structural/render smoke only, not
  full-mission visual or performance QA.

## Manual QA Still Required

Automated tests and a headless/Forward+ boot probe do **not** prove visual or
performance quality. Before V1-027/V1-020 exit, record manual QA on reference
hardware with:

1. Palette/contrast review of all four weather presets in each objective
   site; confirm no flat/plastic hero surfaces and no neon markers.
2. Wetness/puddle/reflection read, fog bank softness, no hard fog-volume edges
   or banding.
3. ADS sight-picture/reload/recoil feel: confirm each iron-sight weapon shows
   its real metallic rear/front sights centered (no HUD dot), the marksman
   scope shows the magnified circular overlay with open-center reticle lines,
   no viewmodel clipping artifacts, and brief hit-marker visibility; muzzle
   smoke/flash brightness; casing/impact/ambient battle pacing and readability.
4. Mission HUD readability/subtlety/contrast over bright and dark scenes at
   1280x720 and 1920x1080: no permanent center reticle dot (only transient hit
   marker/scope overlay), objective/waypoint line, vitals/teammates,
   weapon/ammo, contextual prompts/progress, transient feed/banner, damage
   vignette/direction and markers must stay legible without blocking the view.
   Automated tests (`tests/unit/mission_hud_test.gd`,
   `tests/unit/ads_sight_picture_test.gd`) do not replace this visual check.
5. Enemy/ally/officer character review: anatomy/uniform/headgear silhouettes,
   gloved hand/grip legibility, boot/puttee read, foot sliding, arm/gun
   separation, flinch readability, corpse/dropped rifle placement.
6. Menu UI visual QA (Boot, Command Post tabs, Loading, Results, Settings,
   Profile, Lobby/standalone, onboarding) at 1280x720 and 1920x1080:
   operations-table backdrop/grain/lamp subtlety, legibility/contrast of sparse
   text, glyph clarity, swatch/meter/pip states, hover/pressed/focus/disabled
   visibility, 3D preview framing, reveal modal, minimal-until-connected lobby
   and connected squad layout, results banner/manifest density, keyboard focus
   order, high-contrast and reduced-motion (no flicker/backdrop redraw) checks.
   Automated tests (`tests/unit/ui_polish_test.gd` text budgets/helpers and
   fit checks) do not replace this manual check.
7. 1080p frame-time capture at staging, Sainte-Mère-Église town square,
   Pointe du Hoc battery ridge, Vire rail marshalling yard, La Fière
   causeway/farmstead and extraction under peak battle FX on the reference
   GPU; tune SSAO/volumetric fog/particle/scatter budgets and record measured
   results (V1-027). Manual visual/performance QA of the 2 km map, 41
   enterable buildings/POIs and 560 m streaming upgrade is still pending.

## Planned Follow-ups

- Runtime graphics-quality presets/toggles (SSAO, volumetric fog, particle
  density, shadow quality) wired to Settings.
- Measured profiling on reference hardware, long-session soak and manual
  visual QA of the 2026-12-27 LOD/culling/visibility-gating pass (local
  profiling/LOD proxies/visibility ranges/view-gated simulation are
  implemented; see above; V1-027 remains open for manual/CI soak evidence).
- Optional high-end SSR/SSIL path behind quality settings.
- Skeletal/rigged character exports or improved procedural limb articulation
  (procedural modular character anatomy/gear was revamped 2026-12-26; CC0
  rigged base characters landed 2026-12-26, see the section below; aim/shoot/
  death clips, bone-socketed weapons and era outfit meshes remain future work).
- Enterable hero structures, destructible cover, further ambient audio layers
  beyond the synthesized pass (manual listening QA pending; see
  `docs/design/AUDIO.md`).

## External CC0 Environment PBR and Enterable World Pass (2026-12-26)

This pass replaces the flat procedural look of the shared 1 km battlefield at
that time (later expanded to 2 km) with locally committed Poly Haven CC0 PBR
model/texture assets while keeping forward-plus
(ADR-0005), procedural fallbacks and all map/gameplay geometry intact.

- **Assets:** 14 1K PBR material sets (grass, forest floor, mud, dirt, rock,
  gravel, cobble, plaster, brick, slate roof, weathered wood, corrugated metal,
  concrete, hessian; albedo/normal/roughness/AO/ARM metallic JPGs) and 18 glTF
  1K models (fir sapling, fern, nettle, grass clump, moss, shrubs, rocks,
  boulder, deadwood, crates, barrel, lantern, ammo box, ladder), ~107.6 MiB
  total (150 MiB budget). See `ENVIRONMENT_ASSETS.md` and
  `UNIFIED_ART_STYLE.md`; manifest validated by
  `game/src/content/environment_assets.py` and `tools/validate_content.py`.
- **World shading/materials:** `terrain_ground.gdshader` now blends real PBR
  maps for grass/forest floor/mud/dirt and triplanar rock on steep slopes with
  wetness/puddles/AO/distance tint; `mission.gd` binds CC0 PBR sets to world
  recipes, ground patches and triplanar modular buildings/furniture instead of
  procedural maps where available (procedural maps remain the fallback).
  Terrain/road/patch tints are lifted toward neutral so photo albedo reads
  correctly, field overlay tints blend toward surrounding terrain with matching
  shader parameters, site-pad contrast is reduced, oversized mud-patch puddle
  overlays were reduced to small realistic pools, and building shells retain
  their intended palette grade (farmhouse plaster tiling tightened from 0.46
  to 1.20 scale to stop oversized blotches).
- **Atmosphere:** restrained overcast lighting/palette kept; fog banks
  reduced to 0.008-0.035 density, height fog density 0.025 -> 0.006 and
  volumetric densities to 0.00055-0.0009 so site/buildings/foliage read
  clearly while distance haze remains. The 2026-12-26 gameplay quality pass
  fixed a weather fog clamp bug (`_apply_weather_to_palette` forced all
  presets to density 0.006; now clamps to 0.0003-0.002 so presets scale fog
  without washing out exteriors) and replaced planar-stretched sky clouds with
  direction-sphere 3D fbm sampled on the view direction (no radial streak
  banding or azimuth seam) while keeping muted overcast contrast.
- **Dense collidable dressing (pre-2 km baseline; expanded to 667 in the 2 km section above):** 235 solid `EnvSolid_*` StaticBody3D colliders
  on layer 1 (53 collidable firs, 54+44 rocks, 12 boulders, 10 logs, 40
  crates/boxes, 18 barrels, 4 ladders) distributed across all sectors and the
  wider map with deterministic seeds, spacing and key-point/road/water
  avoidance; non-colliding MultiMesh foliage layers for 95 ferns, 64-65
  nettles, 124 grass clumps, 70 moss, 64+64 shrubs, 24 branches, 4 lanterns.
  Existing procedural scatter reduced (Grass 720->320, Rock 140->70,
  Bush 120->60) to keep total MultiMesh instances 3166-3167 <= 3300 cap at the time (now <= 9000 on the 2 km map).
- **Enterable buildings/interiors:** every sector builds 3 enterable
  structures from modular PBR boxes/prism roofs (12 total): village
  farmhouse/barn shed/stone ruin; strongpoint bunker room/stone ruin/timber
  shed; depot warehouse/gatehouse/timber shed; farmstead farmhouse/barn
  shed/woodland shed. Each has one StaticBody3D per building (18-45 primitive
  collision shapes; 77-100 per active sector) covering walls/floor/ceiling/
  roof/furniture/ramp, open walkable doorways (1.35-2.2 m x 2.2-2.8 m), real
  window/slit openings with trim, floor slab + walkable ramp on uneven
  terrain, warm interior light + lamp visual, and 5-13 collidable interior
  furniture/props (tables, benches, shelves, stove+flue, bunks, hay bales,
  crates, barrels, rocks, ammo boxes); farmhouses add a partition wall and
  back room.
- **Tests:** `tests/unit/environment_assets_test.gd` (6 tests: manifest/
  palette/budget, PBR imports, glTF normalization/fallback, terrain/world PBR
  binding, building/enterability/density/clearance across all 4 missions,
  collider/doorway capsule-envelope ray checks) and
  `game/tests/unit/content/test_environment_assets.py` (29 tests: manifest
  validator branches + committed manifest). Combined main GDScript suite 448 tests / 55 files (includes battlefield, rigged-character, enemy-combat/fireteam quality pass and combined spawn-clearance coverage).
  Temporary engine probes verified a real CharacterBody3D capsule steps up the
  ramp through the doorway onto the floor, stops at side walls, and is blocked
  by solid props; Forward+ screenshots reviewed for exteriors/interiors/dense
  dressing.
- **Remaining limits:** procedural site landmark buildings stay solid (not
  enterable), no hinged doors/lootable containers/destructibles/upper floors,
  ground patch quads still show subtle edges at grazing angles, procedural sky
  remains, full reference-GPU performance profiling/manual QA pending.

## Core Gameplay, HUD and Scene Quality Pass (2026-12-26)

- **Enemy readability/fairness:** garrison 3D name/HP labels and bars start
  hidden and show only for recently damaged, aimed-at (10-degree cone/48 m) or
  very near living defenders with LOS, fading/shrinking with distance and
  hiding on death; enemy fire uses deterministic aim telegraphs (0.62-0.90 s,
  emissive muzzle bead, reduced strafing, raised weapon pose), accuracy rolls
  (0.10-0.70 hit chance with distance/movement/sprint/crouch modifiers and
  crouch-height LOS), distance damage scaling (1.0-0.65) and burst cadence
  (1/2/3 shots, 0.20 s spacing, 2.5-3.5 s recovery) with miss tracers.
- **HUD flow:** extraction marker/waypoint now use the real extraction pad
  world position and the extraction marker shows only during the active/ready
  extract stage without duplicating the objective marker; markers clamp inside
  a safe band clear of the top/bottom corner HUD clusters at 1280x720 through
  1920x1080; briefing and pause overlays are centered `CenterContainer` +
  `UITheme` panels/buttons; near-only 3D objective/extraction labels reduce
  world text clutter; completed objective spinners hide.
- **Weapon handling:** 0.18 s sprint-to-fire delay with queued shot, sprint
  suppressed while the trigger is held, semi-auto press-per-shot preserved,
  MG held auto fire preserved, reload cancels queued shots; tracer streaks are
  slightly thicker/brighter.
- **Local Forward+ probe verification:** all four sectors, farmhouse/bunker/
  warehouse interiors, combat/damaged-label state, briefing, pause and an
  off-screen clamped extraction marker were rendered at 1600x900 and 1920x1080;
  probe files were temporary and deleted before commit. Manual reference-GPU
  visual/perf QA remains pending.
## 2 km Historical Battlefield Update (2026-12-27)

- Playable terrain: 2048 m x 2048 m (`half_extent=1024`), 16 m cells
  (128 x 128 quads / 32,768 triangles; cached mesh + trimesh), outer visual
  heightfield 3072 m x 3072 m at 32 m step (playable interior cells skipped so
  the coarser outer mesh cannot poke through), 32 boundary wall segments, 3800 m
  camera far, 1600 m volumetric fog length, shadow distance stays 130 m. Runtime
  `TerrainHeight.height_at` samples the same triangulated grid as the rendered/
  collision mesh; pond/creek carve protection prevents site pads from raising the
  water basin; the 33-case parity fixture is mesh-sampled.
- POIs: four historically inspired large sectors (390-400 m radius) with 10-11
  enterable buildings each (41 across map), procedural church steeple, rail yard
  tracks/platform/water tower/locomotive/wagons, stone causeway bridges,
  observation tower, fountain/market stalls/hamlets; 667 solid env colliders and
  8,562-8,946 MultiMesh instances (cap 9000), world graph score <=3000 (measured
  max ~2,703), particle cap unchanged (<=1200), 5 hotspots/20 squads/60
  battlefield combatants with larger 52-110 m site radii.
- Ground overlay/water conformance: `ground_patch.gdshader` reuses terrain layer
  recipes with vertex-alpha edge feathering and optional single-surface
  gravel/cobble mode; fields, mud patches, craters, puddles, site pads and roads
  conform to the actual mesh triangles with soft superellipse/radial falloff and
  render priority below water. Large mud ellipses auto-subdivide (segments/rings)
  to avoid visible 20-gons. Roads are merged into 3 nodes (`RoadSurfaces`,
  `RoadRuts`, `RoadPuddles`) with resampled terrain conformance, trimmed/merged
  chains, feathered shoulders and junction caps over the central star junction.
  Pond water is a subdivided depth-alpha shoreline mesh; the water shader removes
  the checker-like ripple modulation and uses calmer wave normal detail; church
  walls use weathered plaster.
- Rural density: 6 deterministic grounded MultiMesh layers (150 bocage hedges,
  70 tree-line pines, 27 orchard bushes, 50 stone-wall segments, 45 fence
  segments, 48 telegraph poles), lightweight colliding checkpoint/farm-cart/
  ruin/convoy story clusters and expanded env scatter (576 -> 667 solids; crops
  capped at 2,050) fill rural stretches while clearing spawns/objectives/
  extraction/roads/water/existing structures.
- Map liveliness and ambient visual life: 56 deterministic authored landmarks
  in `maps.json` across 16 story kinds are built as merged low-poly clusters
  (one `ArrayMesh` with 5-12 PBR surfaces/216-1,058 tris each; 32,084 tris and
  322 primitive colliders total; one feathered conforming dirt ground patch per
  cluster) nested under a single `MapLiveliness` root. Ambient purely visual
  life adds 4 two-soldier road-verge patrol pairs (245 m view gate), 12 sentries
  (190 m gate, bounded sway), 17 animated flags, 16 smoke emitters, 18 fire
  glows, 8 distance-gated shadowless practical lights and 2 extra bird flocks;
  figures have no physics bodies and no network/gameplay state. Footprint avoid
  zones trim crop/boundary/scatter/rural layers slightly (MultiMesh 8,562-8,946;
  graph max ~2,703); total all-node particles max 834 <=1,200. Local Forward+
  1600x900 before/after probes covered POIs, crossroads, hamlets, rural routes/
  gaps, fields, pond/bridge and all 56 cluster closeups; remaining limits are
  simplified procedural low-poly cluster silhouettes, non-skeletal sentry/
  patrol bob animation, no livestock/aircraft, and pending manual reference-GPU
  1080p visual/performance soak QA (V1-027).
- Ground overlay meshes (fields/mud/craters/roads/rails/creek) cache by terrain
  signature; static conform caches keep subsequent world builds ~1.8-2.2 s in
  suite (cold isolated first build ~15 s including first asset/texture load).
- Forward+ probes (1600x900, GTX 1070 Ti) of all POIs (overview/approach/
  landmark/interior), crossroads hamlet, fields/mud/close-ups, pond/creek/bridge,
  rural gaps and low-angle/aerial views were rendered and inspected: dense
  recognizable POIs, coherent road/junction integration, softer grounded overlays
  and a coherent muted look; remaining visual limits: overlays are feathered
  meshes rather than a runtime terrain splat (visible at extreme grazing
  close-ups), simple boxy bunker/rail forms, flat procedural water shading up
  close, and simplified terrain/field material variation. Reference-GPU perf
  profiling and manual gameplay pass remain pending.

## Authored Rigged Era Character Pools (2026-12-26)

The procedural primitive/modular character pipeline reached its visual
ceiling, and cyborg/sci-fi/mannequin-base stand-ins were rejected. Seven CC0
1.0 rigged, PBR-textured human GLBs from Grab3D are committed locally under
`game/assets/characters/` with `LICENSE.txt` and `manifest.json`
(`docs/design/CHARACTER_ASSETS.md` has hashes, sizes and provenance):

- **WWII/1940s mercenary era pool (5 human period characters):**
  `female_pilot` (1940s aviator), `mechanic` (veteran mechanic),
  `jungle_explorer` (expedition guide), `female_mechanic` (workshop
  mechanic), `fisherman` (coastal fisherman). 4K PBR maps, 300k triangles
  each.
- **Human combat rigs:** `modern_soldier` and `female_soldier` remain for
  enemy/officer and allied mission slots (2K PBR maps).
- Removed from catalog/repository: `cyberpunk_merc`, `sci_fi_soldier`,
  `man_base`, `woman_base` (no cyborgs, sci-fi armor, or bare mannequin
  portraits).
- Shared 24-bone Mixamo-style skeleton across all seven; `walk`/`run` clips
  only (no idle/aim/shoot/death clips; idle holds neutral walk frame 0).
  Local committed payload **100,989,520 bytes (~96.3 MiB)**, under the
  180 MiB hard budget and 100 MiB compact test cap. No runtime downloads or
  vendor dependencies; extracted maps are ignored generated artifacts.
- **Era architecture:** `IdentityRules.ORIGIN_ERAS` and
  `CharacterAssetLibrary.CHARACTER_ERA_IDS` currently expose only `wwii`;
  `MercenaryData.origin_era` is persisted/migrated from the UUID and every
  recruit's portrait is drawn deterministically from that era's local pool
  with gender matching (`ERA_CHARACTER_POOLS`). Adding future era pools gives
  each mercenary a random era/portrait without changing saves or roster code.
  Era identity is shown in recruit reveal, Hub identity panel and Armory.
- **Showroom portraits are static and unarmed:** `MercenaryModelPreview`
  renders the selected era character standing still (default `idle`, held
  walk frame 0, no auto-spin by default; drag rotate remains), with no weapon
  in rigged, legacy or fallback paths. Rebuilding clears old surface
  override materials before free so multiple portraits sharing one GLB
  release cleanly.
- **Mission actors:** rigged players/allies/enemies/officers use
  `CharacterActor` with walk/run/idle locomotion, and their guns are mounted
  at the animated `RightHand` bone position via `hand_anchor_in_space`
  (low-ready/aim/recoil/flinch orientation, body-relative) instead of a fixed
  hip offset. Legacy modular/primitive fallbacks remain.
- **Visual QA (local Forward+ probes):** human, grounded, semi-realistic
  game-scale characters with readable faces, period/varied outfits and PBR
  response; a major step beyond blocky primitives, not PUBG/AAA photoreal.
  Aim/shoot/death clips, full bone-oriented weapon sockets, dedicated WWII
  enemy uniform meshes and corpse upgrades remain open. Manual
  gameplay-resolution visual/performance QA remains pending.
- **Tests:** `character_asset_library_test.gd` (6),
  `mercenary_model_preview_test.gd` (8), `viewmodel_quality_test.gd` (6),
  updated character/material/mission/model/UI tests, Python identity/roster
  migration tests with `origin_era`; combined suite **463 GDScript tests / 56
  files**.

## First-Person Viewmodel Realism Pass (2026-12-27)

The player's first-person arms no longer use baked procedural cylinder/block
arms: `ViewmodelRig` extracts and caches arm-only skinned geometry from the
active mercenary's rigged GLB (same 24-bone skeleton, skin weights and 4K/2K
PBR maps as the rest of the character pipeline), places it below/behind the
camera and two-bone IK-poses both hands onto per-weapon grip anchors with
palm/finger orientation and ADS clearance offsets. `first_person_arms.gdshader`
grades textured sleeves/hands with the active mercenary uniform palette, skin
tone, glove/gear variant, helmet variant and class plus wetness.

All five deterministic weapon models were rebuilt with superellipse/squircle
sweeps, rounded receivers/stocks/forends/barrels, chamfered plates, sights,
bolts, trigger guards, slings, scopes/turrets and MG spade grips/ammo box;
`view_*` assets are now gun-only high-detail first-person meshes (world guns
also carry the improved forms) mapped onto calibrated `char_weapon_wood` /
`char_weapon_steel` PBR sets with normal/roughness/AO/metallic maps instead of
dark flat boxes. ADS anchors match the new sight geometry exactly (including
pistol hammer near-plane clip, MG carry-handle `wood_dark` hide + raised near
plane, shotgun/MG ADS clearance, scoped rifle full-ADS viewmodel hide); muzzle
FX, casing, sway/bob, reload dip/roll/yaw, recoil, FOV, HUD and audio hooks are
preserved. Generator output is 298,678 tris / 22.32 MB within the existing
340k/24 MB caps; new `viewmodel_quality_test.gd` (6 tests) covers the new
pipeline alongside updated asset/material tests; local Forward+ probes checked
all 5 weapons in hip/ADS/lowered/reload/firing states at 1600x900/1280x720 and
all 5 era mercenary arm assets. Remaining limits: the source GLBs have no
finger bones (grips use rigid skinned hands, not articulated finger wrapping),
full scoped ADS hides the viewmodel rather than seeing through the scope model,
and manual reference-hardware visual QA remains pending.