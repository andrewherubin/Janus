# Character Assets - Era-Pool Rigged CC0 Characters

> **Next-era note:** This document describes the current WW2 playtest build.
> Binding WW1 next-era approach/quality/LOD standards live in
> [`WW1_QUALITY_STANDARDS.md`](WW1_QUALITY_STANDARDS.md) and
> [`NEXT_ERA_CARRYOVER.md`](NEXT_ERA_CARRYOVER.md).


**Last updated:** 2026-12-26
**Status:** Implemented and tested (era-pool period portraits, static unarmed showroom, hand-held mission weapons)
**Source catalog / runtime:** `game/src/ui/character_asset_library.gd`,
`game/src/ui/character_actor.gd`
**Committed assets:** `game/assets/characters/<asset>/`

## Purpose

Replace blocky procedural / primitive character visuals with authored,
rigged, PBR-textured humanoid characters committed locally to the repository.
All runtime loading is local `res://game/assets/characters/...`; there is no
runtime download, vendor login, paid service, or recurring cost.

Janus mercenaries are elite heroes pulled out of their own eras into an
interdimensional mercenary company. Each mercenary gets a deterministic
`origin_era`; the portrait/model is drawn from that era's character pool.
**Only the `wwii` (1940s) era pool is enabled right now**, and it contains
five grounded period characters. When more era pools are added, the same
selection logic will give each recruit a random era (with matching portrait)
instead of locking every character to WWII.

**No cyborgs or sci-fi armor:** the earlier `cyberpunk_merc`, `sci_fi_soldier`,
`man_base`, and `woman_base` files/assets were removed from the catalog and
repository. All seven current assets are human characters.

## Provenance, License, and Local Commitment

All seven assets are **CC0 1.0 Universal (public domain)** from Grab3D
(`https://grab3d.com`), downloaded without login from the public rigged GLB
endpoints. Each asset folder keeps `LICENSE.txt` (CC0 1.0 + Grab3D/Meshy
AI-assisted disclosure) and `manifest.json` beside the GLB.

| Asset id | Source page (slug) | Bytes | SHA-256 (GLB) | Triangles | Textures | Native height | Gender | Era tags | Outfit tags |
|---|---|---:|---|---:|---:|---:|---|---|---|
| `female_pilot` | `/models/characters/female-pilot/` | 14,547,796 | `43ae16b900c09edb0c6464f1157a5b9d4c6c3709c0e6634c18d4a1f0c4dc1c09` | 300,000 | 4K PBR | 1.72 m | female | wwii, 1940s, period, time_traveler_pool | aviator_jacket, flight_gear, 1940s |
| `mechanic` | `/models/characters/mechanic/` | 14,341,128 | `05142fc3469def0cf51d719b6f66b144e3737aa939f22f4f84f9a1a2f4992978` | 300,000 | 4K PBR | 1.80 m | male | wwii, 1940s, period, time_traveler_pool | work_apron, mechanic, 1940s |
| `jungle_explorer` | `/models/characters/jungle-explorer/` | 14,314,540 | `b3c869c2f9c1f7c9b043e015455262b6dffa834ffbc29ed30e44ffe7bc0fa332` | 300,000 | 4K PBR | 1.70 m | female | wwii, 1940s, period, time_traveler_pool | field_explorer, expedition, 1940s |
| `female_mechanic` | `/models/characters/female-mechanic/` | 14,612,292 | `253671b5eee8ea4b0b55f689d829f028996a99597c3a7cee5bf286f695300e71` | 300,000 | 4K PBR | 1.70 m | female | wwii, 1940s, period, time_traveler_pool | work_coverall, mechanic, 1940s |
| `fisherman` | `/models/characters/fisherman/` | 14,512,292 | `3986f102ad6828cd1b54c24cfda640dbab4b55d577f2c13eb4967bf8830b387a` | 300,000 | 4K PBR | 1.76 m | male | wwii, 1940s, period, time_traveler_pool | knit_sweater, fisherman, 1940s |
| `female_soldier` | `/models/characters/female-soldier/` | 15,095,236 | `8cda1f60e5aa056cd2fc35ba38c0707f1fed8b2982349d7c2c951c2e0d8e325f` | 300,000 | 2K PBR | 1.70 m | female | modern, era_agnostic, wwii_repaint_ready | tactical_infantry, mercenary |
| `modern_soldier` | `/models/characters/soldier/` | 13,566,236 | `b1f32017868a6f951c21c45b84646696431e6b4c813d563af37944123f673a59` | 278,969 | 2K PBR | 1.80 m | male | modern, era_agnostic, wwii_repaint_ready | tactical_infantry, mercenary |

- Total committed GLB payload: **100,989,520 bytes (~96.3 MiB)**, under the
  **180 MiB** hard budget (`CharacterAssetLibrary.BUDGET_BYTES`) and the
  100 MiB compact-library test cap. Licenses/manifests add ~10 KB.
- Download URL pattern (recorded in catalog metadata, never used at runtime):
  `https://grab3d.com/dl/<source-slug>-rigged/<source-slug>-rigged.glb`.
- PBR texture maps embedded in each GLB: base color (sRGB), tangent-space
  normal, and packed metallic-roughness; Godot imports them as base color,
  normal, roughness (green) and metallic (blue). Godot extracts embedded
  images beside the GLB at import time; those generated files and `*.import`
  are ignored, not committed.
- `female_pilot`, `mechanic`, `jungle_explorer`, `female_mechanic`, and
  `fisherman` are the five enabled **WWII/1940s era pool** characters.
  `modern_soldier` and `female_soldier` remain as human combat soldier rigs
  for WWII enemy/officer slots and allied mission actors; they are not placed
  in the 1940s mercenary portrait pool.

## Shared Rig, Orientation, and Animation

- **Rig family:** all seven GLBs use the same 24-bone Mixamo-style humanoid
  skeleton (`grab3d_humanoid_24`), so animation clips and future era outfits
  can be shared across assets.
- **Bones (24):** Hips, LeftUpLeg, LeftLeg, LeftFoot, LeftToeBase,
  RightUpLeg, RightLeg, RightFoot, RightToeBase, Spine02, Spine01, Spine,
  LeftShoulder, LeftArm, LeftForeArm, LeftHand, neck, Head, head_end,
  headfront, RightShoulder, RightArm, RightForeArm, RightHand.
- **Clips:** each GLB imports exactly two clips: `walk` (1.0 s) and `run`
  (0.625 s). There is **no idle, aim, shoot, reload, or death clip** in these
  source assets. Idle holds `walk` frame 0.0 (a near-standing passing pose).
- **Orientation / pivot:** all GLBs are Y-up with mesh feet at local origin
  and face Godot +Z. Native heights vary 1.70-1.80 m; `spawn_character`
  normalizes uniformly to 1.8 m by default.
- **Deterministic playback:** `CharacterActor` pauses the `AnimationPlayer`
  and seeks clips explicitly from caller-driven time. `pose_locomotion`
  selects `run` above 2.8 m/s, `walk` above 0.15 m/s, and holds `walk` frame 0
  while idle.

## Era Pools and Time-Traveler Roster

- **Era list:** `IdentityRules.ORIGIN_ERAS = ["wwii"]` and
  `CharacterAssetLibrary.CHARACTER_ERA_IDS = ["wwii"]` currently expose
  WWII only. `MercenaryData.origin_era` is persisted in saves and migrated
  deterministically from the mercenary UUID for legacy entries.
- **Era pool table:** `CharacterAssetLibrary.ERA_CHARACTER_POOLS["wwii"]`
  maps to `["female_pilot", "mechanic", "jungle_explorer", "female_mechanic",
  "fisherman"]`; `era_pool(era)` returns the valid locally committed assets.
  Adding a future era requires a new era id/label, a new pool entry and its
  local character assets; no roster or save schema rewrite is needed.
- **Per-mercenary selection:** `mercenary_asset_for(merc)` reads
  `merc.origin_era`, filters the pool by the identity's gender, and picks
  deterministically from `IdentityRules.seed_from_uuid("<uuid>:<class>")`.
  `mercenary_era_for(merc)` reports the resolved era. A roster of recruits
  spans multiple period models (verified against 16 seeded recruits).
- **Identity/UI:** `IdentityRules.generate` sets `origin_era`
  (`ORIGIN_ERAS[0]` while one era is enabled; future multi-era builds pick
  randomly from the enabled list), `origin_era_label(era)` returns
  "World War II" for `wwii`, and the recruit reveal, Hub identity panel and
  Armory loadout line show the era alongside origin/rarity.
- **Enemy mapping:** `enemy_asset_for(style, enemy_id)` returns
  `modern_soldier` (or `female_soldier` for female-coded ids), tinted per
  archetype. Enemies are human soldiers; WWII-specific enemy uniforms remain
  a future asset upgrade.
- **First-person viewmodels:** the player's first-person hands/arms are rendered by
  `ViewmodelRig` from a cached arm-only skinned extraction of the active
  mercenary's rigged GLB (same 24-bone skeleton, skin binds, PBR maps and
  `first_person_arms.gdshader` palette/skin/glove grading), IK-posed onto
  per-weapon grip anchors; the 5 `view_*` meshes are detailed gun-only PBR
  models (no baked procedural arm blocks). Legacy modular/primitive fallbacks
  remain for missing assets.
- **Material tint approach:** `CharacterAssetLibrary.apply_material` duplicates the
  embedded `StandardMaterial3D` per instance and sets a subtle multiplying
  `albedo_color` (`identity_tint` = 18% blend toward the mercenary uniform
  palette lightened) plus weather wetness roughness/specular response.
  `enemy_tint` supplies muted field-grey/olive/charcoal washes.
- **Era overlays:** `ERA_OVERLAYS` still records `wwii`, `modern`, `future`
  and `ancient` label/wash/accent metadata for future outfit overlays and
  explicit tint helpers.

## Showroom / Character Portraits

`MercenaryModelPreview` (`game/src/ui/mercenary_model_preview.gd`) renders
static unarmed human portraits in the Boot "Active Operative" showroom, Hub,
Armory, Lobby, Recruit reveal and Results cards:

- Instantiates the selected era `CharacterActor` (`CharacterRig`), places
  feet on the pedestal (`y = -0.80`), and applies the identity PBR tint.
- **No weapon is rendered** in any showroom layout (rigged, legacy modular
  or primitive fallback): portraits are unarmed.
- **Stands still:** default `_showcase_animation = "idle"` (held walk frame
  0, not advancing) and default `_auto_rotate = false`; drag-to-rotate still
  works, and `set_showcase_animation("walk"/"run")` / `set_auto_rotate(true)`
  remain available as explicit helpers.
- **Material cleanup:** rebuilding a preview clears the old rig's surface
  override materials before freeing it, so multiple portraits sharing the
  same GLB asset (Hub/Armory cards + main preview) release cleanly.
- **Fallback chain:** rigged GLB -> legacy modular OBJ parts -> primitive box
  fallback; fallback showroom portraits are also unarmed and static.
- Showroom lighting uses the unified muted overcast key/fill/rim, filmic
  tonemap and SSAO.

## Mission Integration

- `_build_character_visual(...)` tries `_build_rigged_character_visual`
  first, then legacy modular OBJ, then primitive fallback.
- `_build_rigged_character_visual` creates `ModelRoot` -> `CharacterActor`,
  normalizes height, aligns feet to the capsule bottom (`-0.80` ally /
  `-0.70` enemy local y), applies identity/enemy tint and builds `Gun` /
  `Muzzle`.
- Weapons are mounted at the animated right-hand bone via
  `CharacterAssetLibrary.hand_anchor_in_space(...)`: `_pose_rigged_character`
  updates the gun position from the `RightHand` bone each tick with
  body-relative low-ready/aim/recoil/flinch orientation. Allies/enemies
  visibly hold their guns; no fixed torso/hip offset remains.
- Hitboxes, projectile ballistics, network sync, enemy labels/HP bars, aim
  glints, hit flash and all fallback paths remain unchanged.
- **Remaining mission gaps:** no authored aim/shoot/death clips (ranged
  attacks use pose/recoil/muzzle FX), weapon orientation follows the body
  rather than a full bone-parented grip, and WWII enemies reuse human modern
  soldier rigs with era tint until dedicated period enemy meshes are added.

## Verification

- `tests/unit/character_asset_library_test.gd` (6 tests): catalog/manifest/
  license/GLB header/SHA-256/size budget, spawn metadata/scale/clip/PBR for
  all seven assets, `CharacterActor` adapter, era-pool range/gender/deterministic
  mapping and tints/overlays, and right-hand hand-anchor tracking.
- `tests/unit/mercenary_model_preview_test.gd` (7 tests): static unarmed
  showroom portrait, explicit walk/run helpers, legacy/primitive fallback,
  turntable/drag, attachments, and clean shared-asset material release.
- `tests/unit/viewmodel_quality_test.gd` (6 tests): rigged GLB arm extraction/
  weights/PBR map sourcing and cache, selected-merc palette/skin/glove/helmet/
  gear material params, detailed PBR view gun meshes + sight-anchor bounds,
  ADS anchors/clearance/arm scaling/scoped hide, stable bounded grip IK and
  no per-frame rebuilds, and asset-absent fallback/headless safety.
- `character_materials_test.gd`, `mercenary_visuals_test.gd`,
  `mission_graphics_test.gd`, `model_assets_test.gd` cover rigged mission
  actors, right-hand weapon mounts and gun-only PBR view models.
- Current combined suite: **463 GDScript tests / 56 files**; Python suite (649 tests)
  includes `origin_era` identity/roster migration tests. Local Forward+
  renders verified all seven source characters, static unarmed showroom
  portraits, hand-held mission actors, all five WWII mercenary first-person
  arm rigs and all five view guns in hip/ADS/lowered/reload/firing poses at
  1600x900 and 1280x720.