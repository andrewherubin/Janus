# Unified Art Style - Grounded Realistic Janus

> **Next-era note:** This document describes the current WW2 playtest build.
> Binding WW1 next-era approach/quality/LOD standards live in
> [`WW1_QUALITY_STANDARDS.md`](WW1_QUALITY_STANDARDS.md) and
> [`NEXT_ERA_CARRYOVER.md`](NEXT_ERA_CARRYOVER.md).


**Status:** Active direction (landscape/environment and character alignment)
**Date:** 2026-12-26
**Related:** `docs/design/GRAPHICS_TARGET.md`, `docs/design/ENVIRONMENT_ASSETS.md`,
`docs/design/ADRs/ADR-0003.md`, `docs/design/ADRs/ADR-0005-forward-plus-renderer.md`,
`docs/design/ADRs/ADR-0006-shared-open-world-map.md`

## Intent

Janus uses one grounded, semi-photoreal PBR art style across characters,
weapons, terrain, vegetation, buildings and props. The reference bar is
PUBG-scale believable game realism: real-world proportions, muted natural
materials, overcast daylight and restrained atmosphere. The game is not a
cartoon, toy-diorama or neon sci-fi shooter. The mercenaries are time travelers,
so characters and environments must stay era-agnostic: no baked-in futuristic
props in the shared landscape, and no WWII-only styling on the reusable
character base.

The shared 2 km historically inspired battlefield reads as a believable semi-rural/industrial
European theater that can carry WWII missions now and be re-dressed for other
eras through layered, swap-friendly dressing instead of changing the base
terrain or character silhouettes.

## Palette

All gameplay-facing surfaces sit in a muted earthy envelope. The committed
environment palette in `game/assets/environment/manifests/environment_assets.json`
is sampled from the CC0 source textures:

| Role | Approximate swatch | Use |
|------|--------------------|-----|
| field grass / olive | `#5a5a45` | fields, meadow ground, hedgerow verges |
| forest floor | `#4a4233` | woodland litter, damp undergrowth |
| mud / damp soil | `#3f362c` | tracks, puddles, crater rims, yards |
| packed dirt | `#6a5c48` | country roads, staging pads |
| rock / cliff | `#5d574d` | steep slopes, boulders, ruins |
| gravel / cobble | `#6b6558` / `#6a685f` | depot yards, village paving |
| weathered plaster | `#8c877b` | rural houses, chapel outbuildings |
| old brick | `#6e5a4c` | warehouses, gatehouses, chimneys |
| slate / clay roof | `#575b5c` | village and farm roofs |
| weathered wood | `#5c4e3d` | barns, sheds, crates, fences, furniture |
| corrugated / dark metal | `#555a58` / `#3f4445` | depot roofs, stoves, rails, hardware |
| worn concrete | `#77756c` | bunkers, fortifications, foundations |
| hessian / sandbag | `#7c6b4f` | sandbags, sacking, hay/straw toning |
| foliage | `#454f38` | firs, shrubs, ferns, nettles, hedges |

Rules:
- No saturated cartoon greens, bright primary reds/blues/yellows or plastic
  highlights on hero surfaces. Accent colors are limited to muted rust, amber
  lamp glow and desaturated brass.
- Character uniforms, leather, canvas, steel, skin and helmet paint use the
  same muted olive/khaki/leather/steel envelope (see Character direction).
- Era-specific or faction-specific color/props belong to swapped dressing or
  decals, not to the terrain material base.

## Lighting and Atmosphere

- Primary mood: overcast soft daylight (diffuse key, cool sky fill, low
  contrast penumbra, filmic tonemapping, restrained desaturation), with
  deterministic weather presets (`overcast_dawn`, `mud_rain`, `dusk_ember`,
  `misty_dawn`) sharing the same muted envelope.
- Fog and haze are restrained: thin horizontal haze for depth at distance,
  subtle ground mist banks (density capped low), aerial perspective on far
  hills; visibility of nearby buildings, foliage and terrain detail must stay
  readable. Weather fog density stays clamped to 0.0003-0.002 for the 2 km map
  (do not let a preset force heavy washout).
- World text is contextual, not permanent: enemy name/HP labels appear only
  when aimed at/recently damaged/near, objective/extraction 3D labels wait
  until the player is close, and HUD markers stay in a safe band clear of the
  bottom-left vitals and bottom-right weapon clusters.
- Interior spaces use practical warm lantern/fire light plus real window/door
  openings; no flat fullbright lighting and no neon sci-fi glow.
- Wetness darkens exposed ground/masonry/cloth and lowers roughness for
  puddles/ruts; rain and dusk presets keep the same muted palette.
- Backdrop/screens that show the landscape or command-post UI follow the same
  bone/olive/brass/rust palette and grime level.

## PBR Material Rules

- Realistic surfaces use physically plausible albedo/normal/roughness/AO (plus
  metallic where relevant). The committed environment set provides 1K CC0 PBR
  maps (albedo, OpenGL normal, roughness, AO, and Poly Haven ARM/metallic)
  locally under `game/assets/environment/textures/`.
- Terrain blends `grass`, `forest_floor`, `mud`, `dirt` and `rock` in
  world-space from elevation/slope/macro masks; rock uses triplanar sampling on
  steep faces. Road/pad overlays use the same PBR materials, dark-tinted so
  they blend with the base terrain instead of reading as flat colored decals.
- Modular building shells and interior furniture use triplanar PBR materials
  so walls, floors, roofs and timber keep consistent texel density and no
  visible UV stretching.
- Procedural generated textures remain the offline/fallback layer (UI, smoke,
  water ripples, foliage) and for models whose silhouette/materials did not
  need replacement; missing environment maps/glTF models must always degrade
  gracefully to those generated textures/primitive models with no boot errors.
- Texture resolution for the committed environment set stays at 1K (<= 2K
  ceiling). No 4K/8K maps, no runtime downloads, no external vendor calls.
- Vegetation uses realistic CC0 scanned/authoring models (firs, ferns, nettles,
  grass clumps, moss, deadwood) tinted subtly toward the muted palette rather
  than flat green cones/planes where visible up close.

## Scale, Density and Interaction

- One world scale: 1 unit = 1 metre. Human capsule ~1.8 m tall (0.4 m radius);
  doorways are 1.35-2.2 m wide and >= 2.2 m high; walls ~2.6-4.0 m; firs
  4-6 m; barrels ~1 m; crates 0.3-1.8 m; boulders 1-2 m.
- The battlefield is dense and physical: trees have solid trunks, boulders,
  rocks, crates, barrels, ammo boxes, ladders and built structures have real
  collision; only micro foliage (ferns, nettles, grass clumps, moss, small
  shrubs, loose branches, hanging lanterns) is non-colliding decorative
  scatter. Every obvious solid object blocks movement and projectile/LOS
  raycasts on the shared world layer (layer 1).
- Enterable buildings are real walkable spaces: walls/floor/ceiling/ramp
  collision, passable door openings, window openings, interior lighting and
  furniture/cover. Buildings are placed clear of insertion/objective/
  extraction/enemy/reinforcement/staging points and roads/water.
- Scatter spacing/avoidance keeps spawns, pads, routes and doorways clear and
  deterministic (seeded RNG).

## Character Direction

Implemented via the locally committed CC0 rigged era-character pool (see
`docs/design/CHARACTER_ASSETS.md` for hashes, licenses and provenance):

- Janus mercenaries are elite heroes pulled out of their own eras into an
  interdimensional mercenary company. Each recruit has a deterministic
  `origin_era` and portrait/model selection from that era's local pool; only
  the `wwii`/1940s era is enabled right now and adding future eras is a
  data/catalog extension, not a rewrite.
- The enabled WWII pool uses five human period characters (`female_pilot`,
  `mechanic`, `jungle_explorer`, `female_mechanic`, `fisherman`) on a shared
  24-bone skeleton with 4K PBR maps. The human combat rigs `modern_soldier`
  and `female_soldier` remain for enemy/officer and allied mission slots.
  No cyborgs, sci-fi armor, or bare mannequin bases are part of the roster.
- Showroom/character portraits are **static and unarmed**: the active
  operative and roster cards stand still (held idle frame 0, no auto-spin by
  default) and render no weapon; drag-to-rotate remains optional. Mission
  actors animate with walk/run and hold their class weapons at the animated
  right hand. First-person hands/arms use an arm-only skinned extraction of the
  same selected mercenary GLB (shared skeleton/skin/PBR maps) IK-posed onto
  per-weapon grips, with a palette/skin/glove shader; the view guns are
  detailed gun-only PBR meshes in the same grounded muted material envelope.
- Materials use authored PBR maps with subtle identity palette washes,
  weather wetness gloss and restrained enemy/officer tints; legacy
  modular/primitive fallbacks remain for missing assets.
- Showroom lighting matches the overcast world target: soft neutral-warm key,
  cool fill, warm and cool rims, filmic tonemap, SSAO, muted olive/slate
  backdrop and pedestal with a subdued brass rim.
- Actual Forward+ renders read as grounded, semi-realistic game-scale
  characters (not PUBG/AAA photoreal yet). Only `walk`/`run` clips exist;
  aim/shoot/death clips, full bone-oriented weapon sockets, full era outfit
  swaps and corpse upgrades remain future work.
- No era-specific symbols/text are baked into the shared landscape base;
  era/faction dressing stays a separate layer.

## Asset Governance

- External assets are committed locally under `game/assets/` with provenance
  records (source URL, license, authors, size, SHA-256) and a license file.
  Only CC0/public-domain or clearly permissive licenses are acceptable.
- `game/assets/environment/manifests/environment_assets.json` is the source of
  truth for environment files and is validated by
  `game/src/content/environment_assets.py` / `tools/validate_content.py`.
- Reject assets that look stylized/blocky/cartoonish when rendered in the
  actual Forward+ mission. Check visuals with a temporary render probe and
  delete probe files before commit.
- Budget: committed environment assets stay under 150 MiB
  (`budget.max_total_bytes = 157286400`), 1K textures, per-file cap 32 MiB,
  and MultiMesh scatter stays under the 9000-instance 2 km cap (pre-2 km baseline was 3300).


---

## Command-Post UI Atmosphere (2026-12-27)

- Menu/command/utility screens present the Janus Company as an atmospheric
  operations table rather than a form dashboard: warm-offset `CommandBackdrop`
  deep gradient with a faint Cotentin operations map (land/fields/contours/
  river/roads/towns/landing arrows), drafting grid, warm lamp pools, paper
  grain/scratches, compass and emblem watermarks, and a soft vignette.
- Visual-first iconography uses procedural `CommandGlyph` line/silhouette
  glyphs (tabs, classes, kits/headgear, objectives, status, rewards, map/radio,
  onboarding) and `CommandEmblem`/logo plates. Photographic/generated assets are
  not required; uniform palettes use color swatches, appearance options use
  glyph buttons with tooltips/current-look summary, and stats use compact
  meters/pips. Tactical map pins show labels only on selection/hover; the map
  is the dominant element on Contracts.
- Text hierarchy is deliberately sparse: one clear title per page/panel, short
  labels/values/cues, primary action wording and critical status/errors;
  selected-item details live in compact drawers (background/next-unlock in
  tooltips), not always-visible paragraphs. Avoid duplicate headers, repeated
  drag/helper text, decorative microcopy and dense chip/flow walls. Main-screen
  visible text-density budgets are guarded by `ui_polish_test.gd`.
- Motion/performance: SubViewport showroom previews stay static (`UPDATE_ONCE`
  on change, disabled on hidden tabs/no idle process); backdrop lamp/dust
  flicker is a low-rate 2D redraw skipped in headless and reduced-motion;
  entrance fades stay short/headless-safe. High-contrast palette helpers and
  keyboard focus rings remain applied across tab/utility/drawer controls.

## 2 km Historical POI Note (2026-12-27)

The shared 2048 m x 2048 m battlefield keeps the same muted, grounded semi-real
WWII palette and capped scatter budgets while adding historically inspired,
fictionally compressed POIs: a Sainte-Mère-Église/Carentan-style town square,
Pointe du Hoc/Hill 314-style battery ridge, Vire-style rail marshalling yard and
La Fière-style flooded causeway/farmstead, linked by a walled crossroads hamlet,
six small farms, hedgerow field boundaries, orchard rows, bocage rings and cached
conforming ground overlays. Forward+ probes at 1600x900 were captured for each
POI (overview, approach, landmark, interior), crossroads/rural samples and an
aerial overview; buildings, roads, rails, water, walls and scatter read grounded
and coherent. A 2026-12-27 polish pass made runtime heights mesh-consistent,
protected the pond/creek carve from overlapping pads, feathered ground/road
overlays with `ground_patch.gdshader`, merged roads with junction caps, reworked
pond water/shader tone, cast the church in weathered plaster and added rural
bocage/tree-line/orchard/wall/fence/pole density layers. Remaining limits:
overlays are feathered meshes rather than a runtime terrain splat at extreme
close-ups, bunker/rail geometry is simplified, and manual reference-GPU perf QA
is still pending. A 2026-12-27 map-liveliness pass adds 56 deterministic
authored merged low-poly story clusters (16 kinds: checkpoints, kitchens, aid
posts, supply dumps, gun/mortar/AA pits, bivouacs, farmsteads, ruins, crashed
glider, convoys, shrines, bocage gates, trenches, wrecks) plus purely visual
ambient life (road-verge patrol pairs, swaying sentries, animated flags, smoke
columns, fire glows, distance-gated practical lights, extra bird flocks) using
muted khaki/olive canvas and earth palettes; procedural low-poly silhouettes
still stand in for scanned hero assets.