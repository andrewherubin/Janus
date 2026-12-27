# Character Assets - Authored Rigged CC0 Characters

**Last updated:** 2026-12-26
**Status:** Implemented and tested (first rigged-asset integration slice)
**Source catalog / runtime:** `game/src/ui/character_asset_library.gd`,
`game/src/ui/character_actor.gd`
**Committed assets:** `game/assets/characters/<asset>/`

## Purpose

Replace blocky procedural / primitive character visuals with authored,
rigged, PBR-textured humanoid characters committed locally to the repository.
All runtime loading is local `res://game/assets/characters/...`; there is no
runtime download, vendor login, paid service, or recurring cost.

The cast is **era-agnostic** because Janus mercenaries are time travelers from
the future. Their base models are neutral / futuristic / modern tactical, not
World War II uniforms. WWII missions reuse the same base rig with era palette
tinting, period weapon overlays and (future work) gear/outfit meshes.

## Provenance, License, and Local Commitment

All six assets are **CC0 1.0 Universal (public domain)** from Grab3D
(`https://grab3d.com`), downloaded without login from the public rigged GLB
endpoints. Each asset folder keeps the original `LICENSE.txt` and
`manifest.json` beside the GLB. Grab3D discloses that these High Detail models
originate as AI-assisted (Meshy) base meshes cleaned up, rigged, textured and
checked in Blender; that disclosure is preserved here and in each local
`LICENSE.txt`.

| Asset id | Source page (slug) | License | Bytes | SHA-256 (GLB) | Triangles | Textures | Native height | Gender | Era tags | Outfit tags |
|---|---|---|---:|---|---:|---:|---:|---|---|---|
| `man_base` | `/models/characters/man-base-character/` | CC0-1.0 | 11,354,468 | `3038f56e1225d0ef9692189ed19ff688f1424e669281148a4cc6995fed568496` | 262,348 | 2K PBR | 1.80 m | male | neutral, base, era_agnostic, modern, future | base_layer, neutral |
| `woman_base` | `/models/characters/woman-base-character/` | CC0-1.0 | 12,902,608 | `ea49ef6644dfcaa503b2e009f37b43cf6b2069501201552dc10a5b5ab1fc8bfa` | 300,000 | 2K PBR | 1.68 m | female | neutral, base, era_agnostic, modern, future | base_layer, neutral |
| `cyberpunk_merc` | `/models/characters/cyberpunk-character/` | CC0-1.0 | 14,197,348 | `7e576aa204dcf841bd7c02c68c0d12505e540769d5ce638e173b472453d287f5` | 299,998 | 2K PBR | 1.82 m | male | future, time_traveler, modern | futuristic_jumpsuit, tactical_mercenary |
| `female_soldier` | `/models/characters/female-soldier/` | CC0-1.0 | 15,095,236 | `8cda1f60e5aa056cd2fc35ba38c0707f1fed8b2982349d7c2c951c2e0d8e325f` | 300,000 | 2K PBR | 1.70 m | female | modern, era_agnostic, wwii_repaint_ready | tactical_infantry, mercenary |
| `sci_fi_soldier` | `/models/characters/sci-fi-soldier/` | CC0-1.0 | 12,766,580 | `db5d7336f896483da0a7d0904a6c02218f607525d47c94d864db4b784a0cab4f` | 238,850 | 2K PBR | 1.85 m | unisex | future, time_traveler | powered_armor, sci_fi |
| `modern_soldier` | `/models/characters/soldier/` | CC0-1.0 | 13,566,236 | `b1f32017868a6f951c21c45b84646696431e6b4c813d563af37944123f673a59` | 278,969 | 2K PBR | 1.80 m | male | modern, era_agnostic, wwii_repaint_ready | tactical_infantry, mercenary |

- Total committed GLB payload: **79,882,476 bytes (~76.2 MiB)**, budget
  **180 MiB** (`CharacterAssetLibrary.BUDGET_BYTES`). Licenses/manifests add
  ~10 KB.
- Download URL pattern (recorded in catalog metadata, never used at runtime):
  `https://grab3d.com/dl/<source-slug>-rigged/<source-slug>-rigged.glb`.
- PBR texture maps embedded in each GLB: base color (sRGB), tangent-space
  normal, and packed metallic-roughness (`metallicRoughnessTexture`; Godot
  imports as `roughness_texture` green channel and `metallic_texture` blue
  channel). All 2048 x 2048 JPEG.
- Godot's glTF importer extracts those embedded images beside the GLB at
  import time as `<asset>_rig_basecolor.jpg`, `<asset>_rig_normal.jpg`, and
  `<asset>_rig_metallic-rig_roughness.jpg`. Those extracted files and `*.import`
  are generated artifacts and are ignored, not committed; the GLB remains the
  single source of truth.

## Shared Rig, Orientation, and Animation

- **Rig family:** all six GLBs use the same 24-bone Mixamo-style humanoid
  skeleton (`grab3d_humanoid_24`), so animation clips and future outfit /
  gear meshes can be shared across assets and eras.
- **Bones (24):** Hips, LeftUpLeg, LeftLeg, LeftFoot, LeftToeBase,
  RightUpLeg, RightLeg, RightFoot, RightToeBase, Spine02, Spine01, Spine,
  LeftShoulder, LeftArm, LeftForeArm, LeftHand, neck, Head, head_end,
  headfront, RightShoulder, RightArm, RightForeArm, RightHand.
  `CharacterAssetLibrary.SKELETON_BONES` is the canonical list.
- **Clips:** each GLB imports exactly two clips: `walk` (1.0 s) and `run`
  (0.625 s). There is **no idle, aim, shoot, reload, or death clip** in these
  source assets. Idle therefore holds the neutral `walk` frame 0.0 (a
  near-standing passing pose), and no fake idle animation is claimed.
- **Orientation / pivot:** all GLBs are Y-up with the mesh feet at local
  origin (AABB `position.y` ~ 0) and face Godot +Z (same facing convention as
  the existing models). Native heights vary 1.68-1.85 m.
- **Normalization:** `CharacterAssetLibrary.spawn_character` scales the rig
  uniformly to 1.8 m by default (computed from the mesh AABB), preserving the
  feet-at-origin pivot. Per-asset native heights remain in the catalog.
- **Deterministic playback:** `CharacterActor` pauses the `AnimationPlayer`
  and seeks clips explicitly from caller-driven time (`show_animation`,
  `advance_showcase`, `pose_locomotion`) instead of relying on wall-clock
  playback. This keeps headless tests and networked missions deterministic.
  `pose_locomotion` selects `run` above 2.8 m/s, `walk` above 0.15 m/s, and
  holds `walk` frame 0 while idle.

## Era-Agnostic Time-Traveling Mercenary Design

- **Mercenary cast mapping** (`CharacterAssetLibrary.mercenary_asset_for`):
  - male `vanguard` -> `cyberpunk_merc` (futuristic jumpsuit mercenary)
  - male `marksman` -> `modern_soldier` (era-neutral tactical)
  - male `support` -> `modern_soldier` or `cyberpunk_merc` (seeded by uuid)
  - any `specialist` -> `sci_fi_soldier` (futuristic armored trooper)
  - female identities (matched against `IdentityRules.FIRST_NAMES`) ->
    `female_soldier`, or `sci_fi_soldier` for `specialist`
  - `man_base` / `woman_base` are neutral base bodies reserved for future
    era outfit layering and explicit/forced lookups; dressed mercenaries do
    not default to bare base meshes.
- **Enemy mapping** (`enemy_asset_for`): `modern_soldier` (or
  `female_soldier` for female-coded ids) reused across WWII enemy/officer
  slots and tinted per archetype. Full WWII-uniform enemy meshes are a
  documented gap, not claimed as done.
- **Identity tint/overlay approach:** the authored base-color texture is
  preserved; `CharacterAssetLibrary.apply_material` duplicates the embedded
  `StandardMaterial3D` per instance and sets a subtle multiplying
  `albedo_color` (`identity_tint` = 18% blend toward the mercenary uniform
  palette lightened), plus weather wetness roughness/specular response.
  `enemy_tint` supplies muted field-grey/olive/charcoal washes per enemy
  archetype and differs for allies/officers/MG gunners.
- **Era overlays:** `CharacterAssetLibrary.ERA_OVERLAYS` records per-era
  `label`, `wash`, `accent`, and notes (`wwii`, `modern`, `future`, `ancient`)
  with `era_overlay(era)`, `era_overlay_id(era)`, and `era_tint(era, base)`.
  `wwii` uses a muted olive/field-grey wash and brass accent; `future` is the
  unmodified time-traveler base. Basic mission ally visuals apply identity
  tint only for now; wiring `era_tint` into mission deployment is a follow-up
  once era outfits exist.
- **Weapon / gear overlay:** the existing authored weapon OBJ for the
  mercenary class is attached as a `Gun` holder under the character visual
  (same recoil/muzzle API as before). It is held at the right hand/hip area
  and is not yet bone-parented; a `BoneAttachment3D` on `RightHand` and
  per-era webbing/helmet meshes can be layered onto the shared 24-bone
  skeleton without replacing the base body.

## Showroom Integration

`MercenaryModelPreview` (`game/src/ui/mercenary_model_preview.gd`) now tries
the rigged GLB path first:

- Instantiates `CharacterActor` (`CharacterRig`) using the mercenary mapping,
  places feet on the pedestal top (`y = -0.80`), applies the identity PBR
  material tint, and keeps the class weapon model (`Gun/GunMesh`).
- Advances `walk` (default), `run`, or `idle` (held neutral frame) in
  `_process` while the turntable rotates; `set_showcase_animation`,
  `get_character_asset_id`, `get_character_actor`, `get_animation_player`,
  and `is_using_rigged_models` are public helpers.
- Showroom lighting was softened toward the unified overcast look (muted
  key/fill/rim, filmic tonemap, tightened 30 deg camera framing for 1.8 m
  characters, unchanged backdrop/pedestal).
- **Fallback chain:** rigged GLB -> legacy modular OBJ ally parts (textured
  via `CharacterMaterialLibrary`) -> primitive box fallback. Setting
  `use_rigged_assets = false` exercises the legacy path; `force_fallback =
  true` exercises the primitive path. All existing preview attachments,
  helper methods and tests for the legacy path remain.

## Mission Integration (isolated diff)

`game/src/ui/mission.gd` keeps the change small so a concurrent world pass
can merge cleanly:

- `_build_character_visual(...)` now accepts an optional trailing
  `enemy_id: String = ""` and first calls `_build_rigged_character_visual`.
  On failure it falls through to the existing modular OBJ path and then
  primitive fallback.
- `_build_rigged_character_visual` creates `ModelRoot` -> `CharacterActor`
  (`CharacterRig`), parented under the enemy/player node, normalized to
  1.8 m (1.71 m for enemies via existing 0.95 scale), feet aligned to the
  capsule bottom (`-0.80` ally / `-0.70` enemy local y), applies identity or
  enemy tint with mission wetness, and builds the same `Gun`/`Muzzle`
  children the mission already drives.
- `_pose_character_rig` checks `ModelRoot` metadata `rigged_character`; the
  new `_pose_rigged_character` advances `CharacterActor.pose_locomotion`
  (walk/run/idle) and keeps the existing root bob/lean/flinch and gun
  recoil/muzzle behavior. Legacy modular limb posing is untouched.
- `_spawn_enemy` passes `enemy_id` into `_build_character_visual`.
- **Unchanged:** hitboxes/body-zone damage, projectile/combat logic, network
  transform sync, ADS, enemy labels/HP bars, hit flash (`flash_parts` is the
  skinned mesh), and all fallback paths.
- **Remaining mission gaps:** gun is not bone-socketed to the right hand;
  no aim/shoot/death clips (ranged attacks still use recoil/muzzle FX);
  corpses and distant patrol silhouettes still use the legacy static meshes;
  WWII enemies reuse the modern tactical rig with era wash instead of period
  uniform meshes.

## Verification

- `tests/unit/character_asset_library_test.gd` (4 tests): catalog/manifest/
  license/GLB header/SHA-256/size budget checks, spawn metadata/scale/clip/
  PBR checks for all six assets, `CharacterActor` adapter behaviour, and
  mercenary/enemy variant, tint and era-overlay mappings.
- Updated `tests/unit/mercenary_model_preview_test.gd` (6 tests, rigged
  showroom + animation + legacy/primitive fallback),
  `character_materials_test.gd` (rigged preview PBR + legacy/mission PBR),
  `mercenary_visuals_test.gd`, `mission_graphics_test.gd`, and
  `model_assets_test.gd` for the rigged mission actor.
- Full local suite at character PR: **314 GDScript tests across 35 files** (combined main after battlefield + environment passes: 338 tests / 38 files), clean headless
  `--import`, Forward+ local render probes of six raw GLBs, the showroom
  preview and mission-built actors. Visual assessment: authored, grounded,
  2K-PBR game-scale characters with clear faces/gear/fabric detail, a large
  step beyond the procedural/blocky models; **not** PUBG-parity photoreal.
