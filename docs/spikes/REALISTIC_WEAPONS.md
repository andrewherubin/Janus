# Realistic WW1 Weapon Assets and Visual Pipeline — Spike Findings

**Status:** Spike / recommendation (not implemented)
**Branch:** `spike/weapons-visual` (based on `main` @ `9d120a9`)
**Date:** 2026-12-27
**Scope:** Realistic WW1 weapon assets and visual pipeline for first-person and world models.
**Related:** `docs/design/GRAPHICS_TARGET.md`, `docs/design/UNIFIED_ART_STYLE.md`,
`docs/design/CHARACTER_ASSETS.md`, `docs/design/CORE_ROSTER.md`, `docs/design/CORE_COMBAT.md`

This is an opinionated technical-art recommendation, not a claim of implemented
work. The only executable evidence produced by the spike is a temporary Godot
4.8 Forward+ render probe (outside the repository) and one inspected CC0
candidate asset (also outside the repository). No production weapon assets,
scripts, content data, or tests were changed.

---

## 0. Bottom Line

The current weapon approach is **fundamentally the wrong tool for the job**.
The guns are generated in Python out of swept squircle profiles, boxes,
cylinders and rings, then covered with 256 px tiling wood/steel textures
shared across every weapon. That method produced a useful blockout and kept
the project playable with zero external dependencies, but it cannot reach
grounded realism no matter how many screws or bands are added: the silhouette
is wrong, the construction shows, the surfaces are flat, moving parts do not
exist, and the materials do not respond like blued steel and oiled walnut.

**Recommendation:** stop extending `build_3d_assets.py` for hero weapons.
Replace the five `view_*` / world gun meshes with DCC-authored (Blender)
glTF/GLB hero assets using a real high-poly -> game-mesh -> bake -> PBR
pipeline, or integrate vetted CC0 / approved paid assets that meet the same
spec. Reuse the existing weapon data/stat/fire-mode layer, the `ViewmodelRig`
concept, the sight-anchor ADS math, FX/audio hooks, and the mission reload /
recoil scaffolding. Pivot content and weapon identity to WW1 at the same time
rather than retexturing the WWII-placeholder names (`rifle_m24` "M1 Garand",
`rifle_30cal` "M1918 Enfield", `mg_browning` "M1919A4", `shotgun_12ga`).

For the first vertical slice, build a **British vs German Western Front core**
at hero quality first: Lee-Enfield SMLE No.1 MkIII and Gewehr 98, then Webley
Mk VI and Luger P08, Lewis Gun and MG08/15, Mills No.5 and Stielhandgranate
M1917, Pattern 1907 bayonet and a trench club. Push French/US weapons
(Berthier/Lebel, Springfield M1903, Chauchat, M1911, Ruby, Vickers) to a
second wave unless mission content requires them earlier.

---

## 1. Blunt Diagnosis: Why the Current Weapons Look Blocky, Flat and Toy-Like

### 1.1 What exists today (measured)

| Asset | Verts | Tris | Materials | Dimensions (x, y, z) |
|---|---:|---:|---:|---|
| `view_rifle_m24.obj` | 2,615 | 9,952 | 9 (`wood*`, `steel*`, `brass`, `leather`, `charred`) | 0.16 x 0.39 x 1.35 m |
| `view_pistol_1911.obj` | 2,093 | 7,792 | 5 | 0.06 x 0.26 x 0.32 m |
| `view_shotgun_12ga.obj` | 3,637 | 13,856 | 7 | 0.16 x 0.37 x 1.32 m |
| `view_rifle_30cal.obj` | 2,836 | 10,872 | 9 | 0.17 x 0.46 x 1.53 m |
| `view_mg_browning.obj` | 4,707 | 17,752 | 12 | 0.52 x 0.54 x 1.40 m |
| world `rifle_m24.obj` | 1,973 | 7,504 | 9 | same as view |

- Every gun is a **single rigid mesh object** (`objs=1`, no child objects,
  no named groups). Bolt, trigger, magazine, charging handle, sights and
  sling are fused and static. Nothing can animate separately.
- Shared weapon textures are **256 x 256**:
  `char_weapon_wood` and `char_weapon_steel` (albedo, normal, roughness, AO,
  metallic; 9 PNGs, ~0.49 MB total), tiled across primitive surfaces at UV
  scale 2.4-3.4. There is no unique UV unwrap, no baked normal/AO/curvature,
  no ID masks, no story of wear or handling.
- `CharacterMaterialLibrary` multiplies these tiled maps by calibrated tints
  and uses `StandardMaterial3D`, with `metallic = 1.0` for all steel recipes.
- `mission.gd` hard-codes hip pose, sight anchors, muzzle Z, ADS FOV and
  clearance hacks per weapon (`ads_near = 0.235` clips the 1911 hammer behind
  the rear sight; Browning ADS hides the `wood_dark` carry-handle surface).
- `ViewmodelRig` is a real improvement (arm-only skinned extraction from the
  selected mercenary GLB, two-bone IK to per-weapon grip anchors), but it
  uses `ARM_RIG_SCALE = 1.36` / `1.06` and hand-tuned grip coordinates to
  compensate for the mismatched procedural gun geometry.

### 1.2 Why it reads as toy-like

1. **Silhouette and proportions are wrong.** `view_rifle_m24` is 1.35 m long
   and labelled "M1 Garand" (real M1 Garand: ~1.10 m). Its side profile reads
   as a generic 1950s tube-stocked hunting/bolt rifle: a bulbous smooth butt,
   a tube-like forend, a boxy receiver, an oversized rear aperture ring
   sitting high on the receiver, and a tall front sight tower. There is no
   SMLE nose cap, no Gewehr 98 Lange Visier tangent sight, no Lee-Enfield
   magazine shape, no Mauser bolt shroud/flag safety, no Garand en-bloc
   receiver. The model names, content names and shapes disagree.
2. **Primitive construction shows everywhere.** `build_3d_assets.py`
   builds parts from `squircle_sweep`, `box_beveled`, `cylinder`, `ring` and
   `sweep` calls. There are no real fillets between receiver and stock, no
   undercut/negative space, no consistent wall thickness, no hand-cut
   checkering, no stock comb/heel/toe curves driven by real reference, no
   trigger guard/floorplate assembly that reads at first-person distance.
   Tiny detail primitives (screws, sling keepers, bands) are placed in world
   space and can float detached from the curved stock — the probe shows a
   brass keeper and two small blocks hanging under the stock.
3. **No high-poly -> low-poly bake.** Smooth-shaded swept tubes with sharp
   primitive intersections produce soft blobby forms next to hard boxy
   edges. There are no baked normal details (screw slots, serrations,
   checkering, stamped markings, weld seams, rolled edges), no AO in
   recesses, no curvature edge break-up. At 1080p first-person distance the
   eye sees the primitive origin immediately.
4. **Textures are flat tiling, not authored surfaces.** 256 px tiled
   wood/steel cannot hold stock-specific grain direction, end-grain, worn
   bluing at handling points, oil staining, scratches, mud in crevices or
   the metal/wood junction. UVs are not laid out for texel density or grain
   direction. Everything on the gun shares the same few maps, so receiver,
   barrel, butt plate and sling swivels look like the same material.
5. **Material response is wrong.** `metallic = 1.0` on every steel recipe
   with a tiled roughness map and no local reflection/environment probe makes
   the gun read as near-black chrome or flat grey stone depending on the
   lighting. Wood uses a single tiled roughness (0.78) with no variation
   between hand-worn grip, oiled stock and dry edges. Leather is the same
   tiling recipe. There is no contact AO or baked grime to ground the parts.
6. **Scale and first-person framing are off.** The gun is oversized relative
   to a 1.8 m character and the camera sits inside the rear stock volume
   (stock extends behind the camera plane at hip pose), so the lower-right
   quarter of the screen is a dark slab. The ADS pose was tuned around
   hand-entered sight points and near-plane clipping rather than a correctly
   proportioned model with a clean sight line. In the ADS probe the
   receiver/bolt fills the lower half and the front sight picture is
   crowded/obscured.
7. **Nine to twelve material slots per gun** means 9-12 draw calls and 9-12
   material instances per viewmodel. That is wasteful for a single weapon
   while still looking flat.
8. **No moving-part separation or action animation.** There is no bolt
   cycling, no clip/charger or magazine motion, no ejection port, no hammer/
   striker or toggle-lock motion; reload is only a whole-holder dip/roll/yaw.
   For WW1 bolt-action rifles, the bolt and clip are the signature motion and
   the biggest realism cue.

### 1.3 What to scrap vs reuse

| Scrap / replace | Reuse / keep |
|---|---|
| All five procedural `view_*` and world gun OBJ/MTL sets (`rifle_m24`, `pistol_1911`, `shotgun_12ga`, `rifle_30cal`, `mg_browning`) | `WeaponData` stats/config parsing, `CombatBallistics` fire modes, reserve ammo, burst/damage/recoil/spread rules |
| Python primitive gun builders in `tools/build_3d_assets.py` (`_gun_*`, `_gun_screw_*`, `_gun_band_*`, `_gun_sling`, `_gun_trigger_guard`) | Deterministic content validation and the model registry/asset-loader pattern (updated to glTF/GLB) |
| `char_weapon_wood` / `char_weapon_steel` 256 px tiling sets and `CharacterMaterialLibrary` weapon recipes/tints | `CharacterMaterialLibrary` architecture (texture cache, wetness, tint override) as a base, but replace weapon recipes with dedicated baked PBR assets |
| Hard-coded muzzle Z, ADS near-plane/toggle hacks, hidden carry-handle surface (`ads_hide_materials`) | `ads_pose_from_sights` / `_sight_pose` math and rig tests (anchor-driven ADS), generalized to per-model anchor data |
| WWII placeholder weapon names/data (`M1 Garand`, `M1918 Enfield`, `M1919A4`, generic shotgun) | Reload/recoil/sway/casing/muzzle-light/smoke FX pipeline and `ViewMotionRules` presentation layer |
| Single rigid mesh assumption for weapons | `ViewmodelRig` concept (skinned arm extraction + two-bone IK) and `first_person_arms.gdshader`; recalibrate scale and grips to real weapon geometry |
| 9-12 material slots per gun | Audio event hooks in `audio_rules.gd` / `AudioManager` (retune sounds later, keep dispatch pattern) |

**Do not** spend more time adding procedural detail to `build_3d_assets.py`
for hero guns. It is fine as a fallback/blockout generator; it is not a hero
asset pipeline.

---

## 2. Recommended WW1 Weapon Roster

Design target: **Western Front trench warfare, 1916-1918**, grounded realism,
faction-authentic silhouettes and actions. Map to existing classes
`vanguard`, `marksman`, `support`, `specialist` rather than inventing new
class names.

### 2.1 Faction rosters

| Slot | Britain / Empire | Germany | France | United States (1917-18) |
|---|---|---|---|---|
| Standard rifle | **Lee-Enfield SMLE No.1 MkIII** (.303, 10-rd box mag, charger clips, 1.245 m) | **Gewehr 98** (7.92x57, 5-rd internal mag, stripper clip, 1.25 m) | **Berthier Mle 1892 / 1907-15 / 1916** (3 or 5-rd clip) or **Lebel Mle 1886** (8-rd tube, 1.31 m) | **Springfield M1903** (.30-06, 5-rd stripper clip, 1.115 m) |
| Sidearm | **Webley Mk VI** (.455, 6-rd top-break revolver) | **Luger P08** (9 mm, 8-rd toggle-lock) | **Ruby** (7.65 mm, 7-rd) | **M1911** (.45 ACP, 7-rd) |
| Automatic / support | **Lewis Gun** (.303, 47-rd pan, ~550 rpm) | **MG08/15** (belt/drum, water-cooled, portable) or MG08 on sled | **Chauchat Mle 1915** (8 mm Lebel, 20-rd mag, ~250 rpm) | **BAR M1918** (20-rd, 550 rpm) |
| Grenade | **Mills No.5** | **Stielhandgranate M1917** (or M1915/16) | **F1** | Mk II (or rely on Mills/F1) |
| Melee | **Pattern 1907 bayonet**; trench club for raiders | **S98/05 bayonet**; trench club | **Mle 1886 "Rosalie" bayonet**; trench club | **M1917/M1918 trench knife**, M1905 bayonet |
| Special kit | wire cutters, small box respirator/gas mask, flare pistol (Webley & Scott / Signal Pistol), binoculars, whistle | wire cutters, gas mask (M15/M16), flare pistol, binoculars | wire cutters, gas mask (M2/ARD), flare pistol | wire cutters, gas mask, flare pistol |

### 2.2 Role fit

- **Vanguard (assault / raider):** SMLE or Gewehr 98 (carbine-length variant
  optional later), bayonet/trench club, grenades, wire cutters. A WW1
  vanguard should feel defined by the bolt cycle, bayonet and grenade, not
  a shotgun; if a close-quarters special is needed later, US M1897 trench
  gun or German MP18 (1918) are the only historically defensible additions.
- **Marksman:** Springfield M1903 with a WW1-pattern scope (e.g. Warner &
  Swasey / M1908 or German Zielvier on Gewehr 98) or scoped SMLE; sidearm
  Webley/Luger/M1911. Scope model must be a separate hero asset with real
  ocular axis and reticle overlay.
- **Support:** Lewis Gun, MG08/15, Chauchat, BAR, Vickers (emplacement/
  defensive missions). Support keeps the Support-only revive role in the
  existing rules; weapon handling (long reload, bipod/rest, heat/overheat or
  belt/pan ammo) is a rules extension to design separately.
- **Specialist (officer / sapper / signal):** pistol or revolver, flare
  pistol, wire cutters, gas mask, grenades, binoculars/whistle. Tools are
  mission-gated gear items, not first-person hero guns until a mission
  requires their use animation.

### 2.3 Vertical-slice cut list

**Build first (British vs German core, 10 assets):**
SMLE No.1 MkIII, Gewehr 98, Webley Mk VI, Luger P08, Lewis Gun, MG08/15,
Mills No.5, Stielhandgranate M1917, Pattern 1907 bayonet, German trench club.
World LODs can initially reuse hero models / cheaper LOD1; emplacement Vickers
and MG08 can follow.

**Second wave:** Berthier/Lebel, Springfield M1903, M1911, Ruby, Chauchat,
Vickers, BAR, F1, S98/05 bayonet, M1917 trench knife, scope assets, flare
pistol, gas mask and wire cutters as first-person tool items.

**Cut from the slice:** MP18, shotguns, SMG-heavy loadouts, mounted artillery,
specialist gadget trees, multiple trench-club variants, full inspect
animations for every weapon, and any WWII weapon remaining. Also cut the
current `shotgun_12ga` and `mg_browning` from the WW1 roster unless a
specific mission brief justifies an exception.

### 2.4 Mission design fit

- Trench raid / night patrol: SMLE/Gewehr 98 + grenades + wire cutters +
  gas mask; flare pistol as a mission tool for illumination/signaling.
- Strongpoint assault: Lewis/MG08/15 suppression from parapet/emplacement,
  grenades to clear dugouts, bayonet/club for trench fighting.
- Defense / hold-the-line: Vickers or MG08 emplaced, support gunner ammo
  discipline, riflemen on the parapet, gas-mask event, flare signals.
- Keep weapon roles readable in HUD copy and armory cards; each faction
  weapon should have a distinct report, fire rate, reload rhythm and sight
  picture (bolt-action vs self-loading, 5 vs 10 rounds, pan vs belt).

---

## 3. Asset Creation Pipeline for Realistic Hero Guns

### 3.1 Tooling reality

- **Blender is not installed on this workstation** (checked PATH, Program
  Files, local apps and `D:\\`; `bpy` not available; no Magick/ffmpeg/PIL).
  Godot 4.8 is at `C:\\Users\\Andrew\\Documents\\Godot_v4.8-stable_win64_console.exe`
  and rendered the Forward+ probe successfully.
- Free/$0 pipeline: **Blender 4.x LTS** (model/sculpt/retopo/UV/bake) +
  **ambientCG / Poly Haven CC0 PBR material libraries** + **GIMP/Krita** or
  **ArmorPaint / Material Maker** (open source) for texture painting. No
  runtime dependency is added to the game; Blender is an offline authoring
  tool only.
- Optional one-time-cost authoring tools (not required, flag separately):
  Substance 3D Painter perpetual/Steam licence, Marmoset Toolbag, or paid
  model packs. Avoid subscriptions/cloud services by default.

### 3.2 Pipeline stages

1. **Reference and scale lock**
   - Collect public-domain/Wikimedia reference photos and dimensioned
     drawings; record overall length, barrel length, sight height, stock
     drop, magazine/pan diameter and weight. Use real-world metres
     (1 unit = 1 m).
   - Get historical/art-direction sign-off on variant details (e.g. SMLE
     No.1 MkIII with magazine cutoff, charger bridge, Pattern 1907 bayonet
     lug; Gewehr 98 Lange Visier tangent sight, bolt shroud, stripper clip
     guide; MG08/15 with water jacket, hose, drum/belt feed and bipod).
2. **High-poly blockout -> sculpt/detail**
   - Build in Blender from primitives/curves with live bevels and weighted
     normals; use real boolean cuts for ejection ports, magazine wells,
     lightening cuts and stock inlets.
   - Add high-poly detail (not optional): screw slots, serrations, checkering
     or stock cartouches, rolled edges, stamped/rolled bands, barrel
     shoulders, sight graduations, bolt lugs/raceway, trigger guard welds,
     stock grain/repair stamps. High-poly can be 200k-800k tris and is never
     shipped.
   - Keep mechanical parts as separate logical objects from the start:
     bolt handle/body/shroud, safety, trigger, magazine, floorplate, pan
     magazine, bipod, sling, scope.
3. **Game-mesh retopo / UV**
   - Target 25k-45k tris for an FP hero rifle/LMG LOD0 (pistols/grenades at
     the lower end), 8k-12k LOD1, 1.5k-4k world LOD (or reuse LOD1 for
     third-person/dropped weapons).
   - Clean quad-dominant topology, hard edges supported by bevel geometry
     and weighted normals, no n-gons in deforming/close-up areas, watertight
     shells where visible, consistent wall thickness for thin parts.
   - Single 0-1 UV set for the gun body at 2K (aim 60-70% UV fill, consistent
     texel density, wood grain aligned along stock/forend). Separate UV
     islands/materials only where physically justified (glass lens, scope
     reticle, transparent lens, moving parts that need their own map, or a
     second map for pan magazine/ammo). Avoid the current 9-12 slots: aim
     for **1 main material slot** (2 at most) per weapon.
   - Export glTF/GLB (not OBJ): preserves hierarchy, named nodes, pivots,
     normals, tangents, vertex colors, UVs, ORM and material names.
4. **Bake (Cycles/Blender or Material Maker)**
   - Tangent-space normal (OpenGL Y+ for Godot), AO, curvature, thickness,
     ID/material masks, position/normal masks. Margin 8-16 px, consistent
     cage/ray distance, no flipped/mirrored detail where text/stamps exist.
   - Bake a single AO/normal set for the gun body; moving parts baked with
     the same texel density.
5. **PBR texturing (separate maps, not tiling)**
   - Use a common 2K material library tile set as a starting point, then
     author unique wear on the gun UVs:
     - **Walnut / beech stock:** desaturated warm brown; oiled/worn areas
       roughness ~0.45-0.62; dry edges ~0.72; visible pores and dents in
       normal; hand-worn polish at grip/comb; mud/dust low on butt and
       forend; metal/wood junctions darkened with oil and dirt.
     - **Blued steel:** very dark blue-grey albedo (not black), metallic 1.0,
       roughness ~0.28-0.42 on handled/high points, ~0.5-0.65 on oxidized
       flats; edge wear reveals raw steel (albedo ~0.55-0.65, roughness
       ~0.3-0.4); scratches and small rust freckles in humidity/crevices.
     - **Parkerized / phosphated steel (MG08/15, some small parts):**
       dark matte grey, roughness ~0.65-0.85, lower metallic (dielectric
       conversion coating, e.g. 0.2-0.5) with bare-steel wear edges.
     - **Brass:** metallic 1.0, roughness ~0.35-0.55, muted dark warm tone
       with tarnish in recesses (not bright gold).
     - **Leather sling/straps:** metallic 0, roughness ~0.55-0.8, grain
       normal, darkened edges and sweat/dirt wear.
     - **Grime/mud:** dielectric roughness ~0.85-0.95, desaturated earth
       colours, concentrated in crevices and lower surfaces; never a uniform
       noise overlay. Keep palette muted per `UNIFIED_ART_STYLE.md`.
   - Bake final maps: Albedo (sRGB), Normal (OpenGL), ORM (R=AO, G=Roughness,
     B=Metallic) or separate grayscale maps. Pack/compress in Godot 4.8.
6. **Godot material/import**
   - Use glTF/GLB and `ORMMaterial3D` (or `StandardMaterial3D` with
     `roughness_texture`/`metallic_texture`/`ao_texture` channel selection
     and `ao_light_affect` ~0.25-0.35).
   - sRGB albedo only; normal/ORM imported as linear; enable anisotropy,
     mipmaps, VRAM compression; ensure tangents exist (export or generate).
   - Do not leave `metallic = 1.0` on every steel recipe with no reflection:
     add an environment/reflection source for FP weapons (sky/reflection
     probe) or a viewmodel-local reflection probe, and validate under the
     actual overcast/rain/dusk mission lighting so metal reads as metal
     rather than black.
   - Keep per-weapon wetness modulation (darken, lower roughness slightly)
     but reduce it on wood and never make it look varnished.
7. **First-person arms and hands**
   - Keep `ViewmodelRig`'s skinned arm extraction and `first_person_arms.gdshader`,
     but remove the `1.36` scale hack: use a 1:1 human-scale arm rig (or a
     dedicated FP arm mesh calibrated to the same skeleton) and author
     grips/offsets per weapon from the actual model.
   - Use authored hand poses/IK targets per grip family: rifle forend,
     rifle pistol grip (trigger finger), bolt handle (left hand), pistol
     two-hand, MG spade grip/feed, grenade throw, bayonet/club. Avoid
     A-pose hand blocks and avoid fingers clipping through stock/forend.
   - Right hand stays on the grip while the left hand cycles the bolt on
     bolt-action rifles; trigger finger index extends along receiver when
     not firing if feasible.
   - Share one arm mesh/material set across all weapons; glove/sleeve
     style should match faction uniform (British khaki/webbing vs German
     field-grey later).

### 3.3 Budgets (recommended, to be confirmed by benchmark)

| Item | FP hero LOD0 | LOD1 / third-person | World / dropped LOD |
|---|---|---|---|
| Rifle / SMG / LMG tris | 25k-45k | 8k-12k | 1.5k-4k |
| Pistol / grenade / melee tris | 6k-15k | 3k-6k | 0.8k-2k |
| Texture resolution | 2K (albedo/normal/ORM) | 1K | 512-1K |
| Material slots / draw calls | 1 (max 2) | 1 | 1 |
| Moving-part nodes | bolt/action, trigger, mag/clip, sling (optional), scope | simplified or static | static |
| LODs | LOD0 + LOD1 + LOD2/world | — | — |

- Offline source maps may be 4K, but committed runtime maps stay <= 2K
  (no 4K runtime textures; consistent with environment budget rules).
- First-person arms: shared 8k-15k tris skinned arm mesh, 2K PBR maps.
- Aim to share one 2K trim/atlas across small parts (screws, sights) where
  possible; do not merge moving parts into the static atlas if it prevents
  clean animation.
- Keep total hero weapon payload manageable: ~10 weapons x (~3 maps x 2K
  compressed + LODs) fits comfortably under a 50-75 MiB weapon budget if
  packed and compressed; set an explicit cap in tests once the slice locks.

---

## 4. Functional and Visual Details That Sell Realism

### 4.1 Naming and moving parts (glTF/GLB node contract)

Each hero weapon should ship with named child nodes/pivots (or a clearly
documented naming convention) so Godot can animate without mesh surgery:

- Action: `BoltHandle`, `BoltBody`, `BoltShroud`, `Safety`, `CockingPiece`,
  `Trigger`, `Hammer`/`Striker`, `Slide` (pistols), `Toggle`/`ToggleKnuckle`
  (Luger), `Cylinder`/`Crane` (Webley/Ruby break-open or swing-out),
  `ChargingHandle` (Lewis).
- Feed: `Magazine` (SMLE/Luger/Chauchat/BAR), `Clip`/`ChargerClip` (Gewehr
  98, Springfield, Berthier), `FeedCover`, `PanMagazine` (Lewis),
  `BeltFeed`/`AmmoBox` (MG08/15, Vickers), `EjectionPort` empty / shell
  prefab, `Ejector` if visible.
- Accessories: `Bayonet`, `Sling`, `BipodLeft/Right`, `Scope`, `Lens` (glass).
- Hardpoints: `Muzzle` (at bore exit, axis -Z), `EjectPort` (casing spawn
  transform), `SightRear`, `SightFront`, `ScopeEye`, `GripRight`,
  `GripLeft`, `SlingFront`, `SlingRear`, `InspectPivot`, `MuzzleFlash`.

Current exported OBJs have none of this (one object, no groups). Importing
OBJ should be retired for weapons; glTF/GLB node hierarchy is required.

### 4.2 Animation set per weapon family

- **Bolt-action rifle:** fire/recoil; bolt cycle (handle up, pull back,
  extract/eject casing, push forward, handle down) with left hand off-grip;
  dry-fire click on empty; reload (charger clip into guide, push 5 rounds
  or 2x5 for SMLE, close bolt; or individual rounds for Lebel tube mag).
  Separate the bolt from the trigger/hammer so the action is mechanically
  legible. Bolt cycle should be visible in hip and ADS.
- **Revolver (Webley/Ruby):** fire with hammer/cylinder index; reload opens
  break-action (Webley) with auto-eject and reloads all 6; Ruby swing-out
  cylinder. No semi-auto slide.
- **Semi-auto pistol (Luger/M1911):** slide/toggle cycles each shot, slide
  locks back on empty, magazine drop + insert + release.
- **LMG (Lewis / MG08/15 / Chauchat):** open-bolt or visible action operate,
  pan magazine swap (Lewis) or belt/drum reload (MG08/15), charging handle,
  bipod fold, barrel/water jacket detail; ejection to side and belt-link/pan
  animation. No generic magazine box.
- **Grenade/melee:** throw/release animation, pin pull/arm, bayonet thrust/
  parry/affix; not just a rigid gun pose swap.
- **Reload state machine:** current mission reload is a single dip/roll/yaw
  timer. Needs per-weapon reload timeline events (mag out, mag in, bolt
  release, dry fire) so first-person arms, moving parts, audio and HUD sync.

### 4.3 Visual framing, sights, FX and lighting

- **Scale:** verify real dimensions in-engine against 1.8 m character and
  camera. Pivots near trigger/grip; no stock geometry behind the camera at
  hip unless intentionally clipped.
- **Hip framing:** lower-right, muzzle toward screen center-left, stock
  entering from bottom-right edge, weapon occupies roughly lower-right
  quadrant without blocking the crosshair area (no permanent crosshair).
- **ADS framing:** derive camera pose from real `SightRear`/`SightFront`
  anchors (keep existing `ads_pose_from_sights` math); camera just behind
  rear sight with real eye relief, near plane 0.03-0.05, no clipping hacks.
  Rear notch/aperture and front post must be clearly readable against the
  target; test every weapon at 1080p and 16:9/21:9. ADS FOV ~50-58 for iron
  sights (bolt rifles can use slightly narrower zoom if desired), 24-30 for
  scoped marksman overlay.
- **Muzzle/FX anchors:** flash and smoke at actual bore exit (`Muzzle`), no
  floating box aligned to hard-coded Z. Scale flash/smoke/light by weapon
  (pistol < rifle < MG), add a short barrel heat/haze later; casings from
  `EjectPort` with correct direction and ground-settle behavior.
- **Iron sights and sling:** rear sights should be real geometry (SMLE
  protected leaf, Gewehr 98 tangent leaf, pistol notch), not generic rings.
  World/dropped guns can keep a modeled sling; on the FP hero, either model
  the sling tight to the stock/out of the support-hand path or hide it in
  first person to prevent hand and sling intersection.
- **Sight picture readability:** avoid oversized front sight towers; check
  front post width (~1.5-2.5 mm real) at FOV; tune only via model geometry
  and ADS FOV, not by scaling the whole gun.
- **Inspect mode (armory/showroom):** optional slow turntable or scripted
  inspect with camera 0.35-0.6 m away, 50-60 FOV, subtle DOF and soft key/
  fill/rim lighting. Do not apply DOF during gameplay ADS (clarity and
  performance).
- **Lighting/reflections:** FP weapon should receive the mission sun/sky
  plus a neutral environment reflection (sky or ReflectionProbe) so blued
  steel has highlights; avoid a fake weapon-only spotlight that makes guns
  look detached from the world. Keep overcast muted palette and no plastic
  specular.
- **Draw call/performance:** one weapon mesh + moving parts as separate
  nodes on 1 material where possible; use `visibility_range` for world
  LODs; disable shadow casting on the FP viewmodel if not needed (it rarely
  reads and costs).

---

## 5. Prototype Evidence, Effort, Gates and Slice Priority

### 5.1 What was actually tested (2026-12-27)

**A. Godot 4.8 Forward+ render probe of the current `view_rifle_m24.obj`**
(temporary project outside the repo; replicated `CharacterMaterialLibrary`
tints/maps, 1280x720, GTX 1070 Ti, neutral grey studio background):

- Side view: confirms tube-like forend, bulbous buttstock, boxy receiver,
  oversized high rear aperture ring and tall front sight; several small
  detail boxes/brass keeper float detached below the stock; silhouette does
  not match an M1 Garand or a WW1 service rifle.
- Hip pose (same offsets as `mission.gd`: `(0.20, -0.21, -0.36)`, FOV 75):
  gun fills lower-right quadrant; rear stock is clipped by the near plane;
  metal reads black/flat; wood reads flat mid-brown.
- ADS pose (computed from current `SightRear`/`SightFront` values): rear
  sight ring and receiver dominate the frame; sight picture is cramped and
  the front post is not a clean sight picture. This is consistent with the
  code's near-plane and hide-surface hacks.

**B. CC0 candidate evaluation: OpenGameArt "Bolt action Rifle: Lee Enfield"**
(author Lucian Pavel; page lists CC0; zip 14,276,217 bytes, SHA-256
`bda94cf59c35d0a46a2157107acbf873f987726979028c91fd768fb5b6455847`;
downloaded and extracted outside the repo):

- Contents: `FP Hunting Rifle.fbx` (225,468 B), `.blend`, 2K albedo,
  normal and specular PNGs, preview images.
- Imported into the same temp Godot probe: **1 mesh node, 1 surface**,
  FBX AABB ~0.093 x 0.0045 x 0.016 m (needs ~13.4x rescale to a 1.245 m
  rifle); no separate bolt, magazine or trigger nodes; one loose cartridge
  is baked into the mesh. Triangle count per page: 5,424 tris.
- Close-up render: visibly faceted receiver/barrel, soft/blurred tiled wood
  grain, flat grey stone-like metal, no AO/grime/wear, no 2K ORM maps.
- Verdict: usable as a **world/background LOD or blockout/reference**, not
  acceptable as an FP hero asset without retopo/rebake/retexture. It proves
  that free CC0 WW1 guns exist but are not a turnkey hero-quality shortcut.

**C. Other downloaded/reviewed candidates (details in Section 6):**

- OpenGameArt "WW1 MG05/15 Portable LP" (CC0, Wiggilytuff/aaronw):
  downloaded; OBJ is 514 verts / 1,468 tris, untextured, zip SHA-256
  `26647855755e2444bf3223a4100d658bbfd3d6ddb083789e8caa0ca985574dac` —
  placeholder/world prop only.
- OpenGameArt "Various Small Arms" (Tabasco, public domain 2023-12-15):
  downloaded; `.blend` files for Mosin 91/30 and M1911, untextured low-poly,
  but bolts/slides are animated; useful mechanical reference / animation
  layout reference only. Zip SHA-256
  `fac981bb2df3dac9574e3567ef40df0fa5b77f0d6be0a36b83bdd95fcc86a492`.
- OpenGameArt "Stielhandgranate" (elmerenges, CC0): page verified; `.blend`
  only (11.2 MB), not inspected because Blender is not installed.

**D. Not done in this spike:** no Blender high-poly/sculpt/bake prototype
(Blender unavailable), no in-mission render with wear/weather, no new
SQL/Godot integration, no full test-suite run (per spike instructions).

### 5.2 Effort estimates (person-days, one experienced technical artist)

| Work item | Free/$0 in-house (Blender) | Notes |
|---|---:|---|
| Setup: install Blender LTS, bake/export template, Godot glTF/ORM probe, material library from CC0 maps | 1.5-2.5 | One-time; no runtime dep added |
| Hero rifle benchmark (SMLE No.1 MkIII): reference/measure, high-poly, retopo/UV, bake, PBR texture | 4-7 | First asset; reusable templates after this |
| Each additional hero rifle | 3-5 | SMLE/Gewehr 98/Springfield/Berthier |
| Hero pistol (revolver or semi-auto) | 3-5 | More small-detail time per cm |
| Hero LMG/MG (Lewis/MG08/15/Chauchat) | 6-10 | More parts, feed system, bipod/water jacket |
| Grenade / bayonet / trench club (hero FP + world) | 1.5-3 each | Low complexity, mostly texture/grime |
| Godot integration per weapon: GLB import, nodes, LODs, sights/ADS, muzzle/eject anchors, grip IK calibration | 1-2 each | Plus shared animation framework work |
| Action/reload animation framework + hand/arm poses (bolt cycle, clip/mag, revolver break, LMG reload, grenade/bayonet) | 5-9 | Shared across weapons; current reload is only holder motion |
| Mission lighting/reflection/ADS framing pass + 1080p visual QA | 2-4 | Fixes dark metal/metal readability |
| **Vertical-slice core (10 assets, first pass)** | **~50-75 total** | ~10-15 weeks for one artist; ~5-7 weeks for two |
| Paid pack route (if approved): licence review, import/retopo/retexture, moving-part split, animation, QA | 8-15 + $25-$80 one-time | Only if pack quality/ licence verified; often static meshes without moving parts |

### 5.3 Approval gates

1. **Gate 0 — Direction and roster approval:** confirm WW1 Western Front
   British vs German core roster, class mapping (`vanguard`/`marksman`/
   `support`/`specialist`), and explicit cut list. Confirm that WWII weapon
   IDs/content strings are retired or migrated with save/content compatibility.
2. **Gate 1 — Source/licence decision:** choose $0 in-house Blender pipeline
   (recommended default) vs CC0 harvesting vs approved paid pack. Any
   CC-BY/paid/Sketchfab asset needs written licence provenance and project
   approval before download/commit. Set a per-asset provenance manifest +
   `LICENSE.txt` rule like `game/assets/characters`.
3. **Gate 2 — Hero benchmark acceptance (SMLE No.1 MkIII):** one complete
   end-to-end asset in mission at 1080p (hip, ADS, reload, inspect, world
   dropped) passes art review against reference; <= 45k tris LOD0, 1-2
   material slots, 2K ORM maps, named moving parts/hardpoints, no floating
   geometry, readable iron sights. No roster expansion until this passes.
4. **Gate 3 — Animation/rig contract:** bolt/action/reload animations and
   hand poses approved in-engine; grip/sight tests updated and green;
   no near-plane/hide-surface hacks needed.
5. **Gate 4 — Slice content lock:** 10-asset core complete, world LODs and
   budgets validated, audio report pass retuned, and WW1 mission dressing
   (trenches, uniforms, environment) plan aligned.

### 5.4 What the vertical slice needs first

1. Approve WW1 roster/cut list and retire WWII-specific weapon names/data.
2. Install Blender LTS locally and build **one benchmark hero SMLE No.1 MkIII**
   with full hierarchy/hardpoints, 2K PBR maps, bolt/clip motion and FP arm
   grips — pass Gate 2 before scaling.
3. Define and implement the glTF/GLB weapon spec + Godot loader/material
   path (`ORMMaterial3D`, reflection setup, LOD/visibility, node-based FX
   anchors) while keeping old OBJ fallback only as a temporary boot fallback.
4. Add per-weapon reload/action timeline and left-hand bolt/reload IK poses
   (shared framework).
5. Then expand in order: Gewehr 98 -> Webley Mk VI -> Luger P08 -> Mills
   No.5 -> Stielhandgranate M1917 -> Pattern 1907 bayonet + trench club ->
   Lewis Gun -> MG08/15.

---

## 6. Sources, Licences and Provenance (verified 2026-12-27)

### 6.1 $0 / CC0 and public-domain candidates

| Asset / source | URL | Licence | Verified facts | Use / verdict |
|---|---|---|---|---|
| OGA — Bolt action Rifle: Lee Enfield (Lucian Pavel) | https://opengameart.org/content/bolt-action-rifle-lee-enfield | CC0 1.0 | 5,424 tris; 2K Diffuse/Normal/Spec; zip 14,276,217 B; SHA-256 `bda94cf5...6455847`; downloaded/inspected in Godot probe | Not hero-ready; world LOD/reference or retexture base |
| OGA — WW1 MG05/15 Portable LP (Wiggilytuff / aaronw) | https://opengameart.org/content/ww1-mg0515-portable-lp | CC0 1.0 | 514 verts / 1,468 tris OBJ, FBX, .blend; untextured; SHA-256 `26647855...5574dac`; downloaded | Placeholder/world only |
| OGA — Various Small Arms (Tabasco) | https://opengameart.org/content/various-small-arms-assault-rifles-sniper-pistol | CC0 / public domain (2023-12-15 note) | .blend only; Mosin 91/30, M1911 among set; untextured; bolts/slides animated; SHA-256 `fac981bb...fcc86a492`; downloaded | Mechanical/animation reference only |
| OGA — Stielhandgranate (elmerenges) | https://opengameart.org/content/stielhandgranate | CC0 1.0 | .blend 11.2 MB; not inspected (no Blender) | Worth inspecting as grenade base/world |
| OGA — Webley Mark II Revolver (ulf) | https://opengameart.org/content/webley-mark-ii-revolver | CC-BY 3.0 | 934 verts / 1,806 tris; rigged cylinder/break-open animations; not CC0 | Only if CC-BY approved; Mk II not Mk VI; low-poly |
| Sketchfab — Infantry Rifle mod. 1891 with Bayonet (Tula State Arms Museum / Arms Museum) | https://sketchfab.com/3d-models/infantry-rifle-mod-1891-with-bayonet-675e53749e2b4e778b6cee446d66ffaa | CC0 | 27.4k tris / 19k verts; page verified CC0; download requires Sketchfab account (not downloaded) | Best free CC0 museum reference/candidate; rescale/rework likely |
| Sketchfab — Firearms_Kit _1.0 (CC0) (britdawgmasterfunk) | https://sketchfab.com/3d-models/firearms-kit--10-cc0-386f0582c28d4dff96da967f42ba20f7 | CC0 per author (listed CC-BY by Sketchfab UI) | 1.3M tris kit of mixed old gun models; messy topology | Reference/kitbash only; provenance caveat |
| Sketchfab — Uju Studio "Free CC0 military weapons" collection | https://sketchfab.com/uotsabchakma/collections/free-cc0-military-weapons-3f2e1b5a82d744d0bc829fed10011c35 | Collection labelled CC0; verify each model page | Includes Chauchat, Mosin M91, DP28, etc.; download account required | Verify individually before any use |
| Sketchfab — CC-BY WW1 models (Luger P08, Webley Mk VI, M1911, SMLE, Lewis, Vickers, Chauchat, Stielhandgranate M17, Mills Bomb, trench knife, etc.) | https://sketchfab.com/3d-models/1908-luger-parabellum-c77653972b634122b9e1f1e041792158 ; https://sketchfab.com/3d-models/lewis-gun-fccd058c9c1640fba960aa44ba393f0a ; https://sketchfab.com/3d-models/low-poly-webley-mk-vi-0d530f68a0f24db8b91cdae79cd2a042 ; https://sketchfab.com/3d-models/m1911-3bc6e3cc466c46c19086082b376bbaf3 ; https://sketchfab.com/3d-models/lee-enfield-smle-mkiii-7c35777ac96f4c6693b21a145a6dd7d5 ; https://sketchfab.com/3d-models/vickers-machine-gun-d2cd48e443264e07976a32b1ae65c076 ; https://sketchfab.com/3d-models/stielhandgranate-17-german-ww1-game-ready-model-73bc5cfb1fc24707b5d85a2f222be8b3 | Mostly CC-BY 4.0 (some YorkArmyMuseum Mills Bomb CC-BY 4.0, 758k verts raw scan) | Pages verified CC-BY 4.0; account required for download; quality/rigging varies | Only if project approves CC-BY attribution; good hero candidates after retopo/retexture, not $0-CC0 |
| Poly Haven | https://polyhaven.com/license | CC0 | All assets CC0; models API checked — no firearm models; materials/textures usable | Use for CC0 wood/metal/leather/ground base maps |
| ambientCG | https://ambientcg.com/ ; https://ambientcg.com/view?asset=Wood | CC0 | All assets CC0; no attribution; PBR materials (Wood, Metal, Leather, Fabric, etc.) 1K-8K | Use as $0 PBR material source for Blender texturing |
| Grab3D | https://grab3d.com/models/weapons/ | CC0 | 3,045 models / 56 weapons; weapons category is stylized fantasy (swords, cannons, crossbow, etc.); no historical WW1 firearms found | Not useful for WW1 guns; fine for generic props (same source as character GLBs) |
| Wikimedia Commons / museum public-domain photos & drawings | https://commons.wikimedia.org/ | Public domain / per-file licence | Use per-file licence check; pre-1929 publications/photos are useful reference | Reference only; record source/licence |

### 6.2 Paid one-time-cost options (NOT default; require separate approval and licence review)

| Asset | Seller / URL | Listed price (observed 2026-12-27) | Notes / risks |
|---|---|---:|---|
| WW1 Trench Warfare Kit — Mills, F1, Stielhandgranate M1917 & Trench Club | Arborescence.Studio — https://www.fab.com/listings/84052010-4bf1-40bc-8878-ab053c093563 | $29.99 | 4K PBR; museum-sourced described; strongest-looking paid option for grenades/melee; covers only 4 assets, not rifles/MGs |
| The Great War Weapons Pack (SMLE Mk3 + removable P1907 bayonet, Mills, Lewis, Vickers, animated) | EyeCandyAnimation — https://www.fab.com/listings/013587bb-ca37-484e-9137-4aaca3487ab6 | $24.99 | British set only; animated MGs with shell/muzzle FX; listing showed 2.5/5 (2 reviews) — verify visual quality before purchase |
| WWI Weapon Pack | Red Blue Pixel Studio — https://www.fab.com/listings/cd5bf697-c27d-4a05-b730-4a32b99cc6d6 ; ArtStation https://www.artstation.com/marketplace/p/A38D3/wwi-weapon-pack | ~$14.99-$19.99 personal / $49.99-$99.99 extended | 1.4 GB; contents not verified by this spike; licence tier matters |
| WWI Knives realistic pack (5 nations) | CGTrader — https://www.cgtrader.com/3d-models/military/melee/wwi-knives-realistic-pack | $49 | 10 meshes, 4K; melee only; licence review required |
| WW1 Era Bladed Weapons (16 models) | Cubebrush (Pabst) — https://cubebrush.co/pabst/products/u3o2xq/ww1-era-bladed-weapons | $80 | Melee only; not required for first slice |
| Free CGTrader "Rifle Mauser 98" | CGTrader — https://www.cgtrader.com/free-3d-models/military/gun/rifle-mauser-98 | $0 | Royalty-free platform licence, not CC0; inspect licence/quality before use |
| Substance 3D Painter / Marmoset (optional authoring tools) | Adobe / Marmoset | subscription / perpetual | One-time/perpetual or subscription cost; not needed for $0 Blender pipeline; flag separately |

Notes: marketplace prices are regional/tax-dependent and licences often restrict
redistribution, require per-seat licences, or prohibit sharing raw files.
World/FP use in a distributed game should be checked against each licence
tier; do not commit marketplace files without a recorded licence and SHA-256
manifest. Many Sketchfab WW1 assets are CC-BY 4.0 (attribution required), not
CC0; project governance currently prefers CC0/public domain ("clearly
permissive" could cover CC-BY, but that needs an explicit decision).

---

## 7. Honest Gaps, Risks and Next Steps

### Gaps in this spike

- No Blender high-poly/sculpt/retopo/bake or PBR texture prototype was
  produced because Blender is not installed on this workstation. The
  pipeline above is a recommended specification, not an executed benchmark.
- Only one CC0 gun candidate (`Lee Enfield`) was downloaded and rendered;
  Sketchfab CC0/CC-BY candidates were page-verified but not downloaded
  (account-gated). Paid pack contents were not inspected.
- The Godot probe used a neutral studio background and replicated
  `CharacterMaterialLibrary` parameters; it is not a mission-lit 1080p
  validation and should be repeated inside the actual mission once a hero
  asset exists.
- No content/model code changes, no tests run, no full suite run (spike scope).
- This is weapons only: WW1 environment/trench dressing, uniforms/characters,
  audio report pass, weapon rules (bolt-action cycling, LMG belts/pans) and
  mission content are separate workstreams still needed for a WW1 pivot.

### Risks

- **Licence risk:** most visually strong WW1 models on Sketchfab are CC-BY
  or paid; true CC0 hero-quality WW1 firearms are scarce. Paid stock licence
  terms and CC-BY attribution must be approved and recorded before use;
  avoid AI-provenance ambiguity and NoAI-tagged models.
- **Quality risk:** free CC0 Lee Enfield is visibly below hero bar; paid
  packs may be inconsistent, static-only (no moving bolt/mag nodes), or
  overly stylized. Always render/inspect in Godot before committing.
- **Pipeline risk:** the project currently imports OBJ and single-mesh
  assumptions; moving to glTF/GLB with named nodes, ORM maps, LODs and
  per-weapon reload timelines touches `mission.gd`, `ViewmodelRig`,
  `CharacterMaterialLibrary`, model tests and content IDs. Needs coordinated
  integration work, not just new files.
- **Scale/rig risk:** `ViewmodelRig` scale hacks and hand-tuned grip/sight
  anchors will all need recalibration; hand poses and arm scale must match
  real 1:1 weapon dimensions or guns will again look toy-like in hands.
- **Historical accuracy risk:** variant details (SMLE MkIII vs MkIII*,
  Gewehr 98 sight variant, Berthier/Lebel pattern, MG08 vs MG08/15,
  Stielhandgranate M1915/16 vs M1917, gas-mask patterns) need reference and
  historical review; avoid generic "WW1-ish" guns.
- **Performance/content budget risk:** 10 hero weapons with 2K maps, LODs,
  moving parts and animations add memory and authoring time; define and
  test a weapon budget early. Existing automated tests assert current
  model/registry/material counts and will fail until updated deliberately.
- **Schedule risk:** in-house hero pass is ~50-75 person-days for the core
  ten; a $25-$80 paid pack could shortcut 1-2 asset families only after
  licence/quality approval, reducing effort to ~8-15 integration days but
  never eliminating retopo/moving-part/animation/QA work.

### Recommended immediate next steps

1. Get stakeholder approval on the WW1 British vs German core roster and cut
   list (Section 2.3), and on the $0 Blender authoring route vs paid pack
   option (Section 6.2).
2. Install Blender LTS locally; build the SMLE No.1 MkIII benchmark end to
   end (high-poly -> 25-45k LOD0 -> 2K PBR -> GLB nodes/hardpoints -> Godot
   mission hip/ADS/reload/inspect probe). Gate 2 decides go/no-go.
3. In parallel, define the weapon node/hardpoint spec and glTF/ORM loader
   changes, and run a mission-lighting reflection probe so blued steel reads
   correctly before scaling the roster.
4. Only after Gate 2 passes: Gewehr 98, Webley Mk VI, Luger P08, grenades,
   bayonet/club, then Lewis and MG08/15.
5. Keep the old OBJ prototype path as an explicit fallback only; mark all
   new hero assets with provenance manifest + `LICENSE.txt` and update
   `CURRENT_STATE.md` / `CHANGE_MAP.md` only when the actual implementation
   slice lands (not in this spike).

---

## Appendix: Commands / Probe Notes

- Godot binary: `C:\\Users\\Andrew\\Documents\\Godot_v4.8-stable_win64_console.exe`
  (reported `4.8.stable.official.6b1d9928d`); Forward+ Vulkan rendered on
  NVIDIA GTX 1070 Ti.
- Probe project and renders were created under
  `C:\\Users\\Andrew\\AppData\\Local\\Temp\\opencode\\weapon_spike\\` and
  are not part of the repository. Any Godot background processes started by
  the probe were terminated; temporary render files can be deleted freely.
- Current OBJ/material stats were measured directly with Python over
  `game/assets/models/view_*.obj` and `game/assets/models/*.obj`; PNG
  dimensions were read from PNG IHDR headers.
- SHA-256 hashes recorded above are for the downloaded zip archives, not
  for committed project files.
