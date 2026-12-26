# Graphics Target - Grounded WWII Realism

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
- Enabled by default in the mission Environment: SSAO, low-intensity
  soft-light glow (bounded levels), low-density volumetric fog (64^3 project
  volume, density ~0.008-0.013), height fog, and up to six soft ground-mist
  `FogVolume` ellipsoids.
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

- The 120 m playable lane sits inside a larger battlefield: terrain berms,
  layered field patches, muddy roads with ruts and standing water, craters,
  village/chapel/barn cluster, strongpoint bunker/trench line, extraction
  farmstead, perimeter treelines, distant ridge silhouettes, fog-shrouded
  horizon landmarks (chapel/barn/houses) and horizon smoke columns.
- Objective and extraction sites are authored set pieces with quiet muted
  markers and practical lights; cover/clearance/spawn tests must stay green.
- Ambient battle backdrop: deterministic seeded schedule of distant shell
  bursts, tracer streaks and gun flashes beyond the wall, capped at 8 active
  effects; never neon and never damaging the player.

### Character, weapon, and combat presentation

- Enemy/ally/officer modular rigs hold a readable rifle stance, walk with a
  grounded stride/arm swing and body bob, settle to a subtle breathing idle,
  flinch backward on hits, kick on firing, and leave a fallen body with a
  dropped rifle. Downed/dead players collapse in place.
- First-person weapon presentation: hip pose plus per-weapon ADS pose/FOV,
  mouse sway, walk bob, subtle idle sway, reload dip/roll/yaw, recoil spring,
  muzzle flash + light + smoke puff, and ejected casings that settle on the
  ground. No static gun glued to the camera.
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

## Performance Budget and Settings

Reference target from ADR-0003: 60 fps average at 1920x1080 on the reference
spec (4-core ~3.0 GHz, 8 GB RAM, Vulkan-capable GTX 1050 2 GB / Iris Xe class),
never sustained below 30 fps during peak ambient battle/VFX moments; mission
entry under 30 seconds on SSD.

Project defaults (`project.godot`):

- `rendering_method = forward_plus`, `rendering_method.mobile = mobile`
- FXAA (`screen_space_aa = 1`), anisotropic filtering level 3 (8x)
- Directional shadow atlas 4096, soft shadow filter quality 3
- SSAO quality 2, glow upscale mode 1, volumetric fog 64x64x64

Scene budgets currently enforced by code/tests:

| Budget | Cap | Notes |
|--------|-----|-------|
| Same-frame ambient battle events | 8 active | deterministic 24-event cycle, ~5 s spacing, beyond wall |
| Transient combat FX nodes | 48 | dust/spark/tracer, short lifetimes |
| Impact decals | 24 | oldest replaced |
| Fog bank volumes | 6 | density <= 0.09, soft ellipsoid falloff |
| Particle total (CPUParticles3D `amount`) | <= 1200 | typical ~600 in rain, lower in dry presets |
| Volumetric fog density | 0.008-0.013 | weather-dependent, low resolution volume |
| Directional shadows | 2 splits, 125 m max | 4096 atlas, soft filter |
| SSR / SSIL / SDFGI | off | documented follow-ups behind quality settings |

## Verification

Automated structural/behavioural checks:

- `tests/unit/mission_graphics_test.gd`: Forward+ project settings,
  Environment post-processing flags/bounds, weather preset determinism/muting,
  weather particles/fog banks/vista nodes/budget, post-process layer + HUD
  ordering, weapon ADS/sway/reload/muzzle smoke, rig walk/idle/flinch/recoil
  pose + corpse/dropped rifle, deterministic/capped ambient battle schedule,
  impact decals/transient caps, material coverage + wetness.
- `tests/unit/mission_realism_test.gd`: textures import, muted palettes,
  filmic/panorama/fog environment baseline, material recipes/prepared meshes,
  scatter determinism, restrained markers.
- `tests/unit/model_assets_test.gd`: imported model/material coverage, map
  bounds/spread, world build and spawn/objective/extraction/enemy clearance.
- CI `godot-tests` (headless) and `net-smoke` lobby/mission flows.
- Local developer probe: full mission scene rendered under real Forward+
  (Vulkan) for 20 frames with no engine errors/warnings.

## Manual QA Still Required

Automated tests and a headless/Forward+ boot probe do **not** prove visual or
performance quality. Before V1-027/V1-020 exit, record manual QA on reference
hardware with:

1. Palette/contrast review of all three weather presets in each objective
   site; confirm no flat/plastic hero surfaces and no neon markers.
2. Wetness/puddle/reflection read, fog bank softness, no hard fog-volume edges
   or banding.
3. ADS/reload/recoil feel and crosshair readability; muzzle smoke/flash
   brightness; casing/impact/ambient battle pacing and readability.
4. Enemy/ally animation review for foot sliding, arm/gun separation, flinch
   readability, corpse/dropped rifle placement.
5. 1080p frame-time capture at staging, village, strongpoint and extraction
   under peak battle FX on the reference GPU; tune SSAO/volumetric fog/particle
   budgets and record measured results (V1-027).

## Planned Follow-ups

- Runtime graphics-quality presets/toggles (SSAO, volumetric fog, particle
  density, shadow quality) wired to Settings.
- Measured profiling on reference hardware and LOD/culling pass (V1-027).
- Optional high-end SSR/SSIL path behind quality settings.
- Skeletal/rigged character exports or improved procedural limb articulation.
- Enterable hero structures, destructible cover, audio/SFX synchronized to
  ambient battle events.
