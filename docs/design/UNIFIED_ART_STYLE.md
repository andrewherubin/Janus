# Unified Art Style - Grounded Realistic PBR

**Last updated:** 2026-12-26
**Status:** Living cross-slice direction (landscape and character passes
coordinate against this file; each slice owns only its section)

## Shared Direction

- Grounded, realistic PBR at game scale (semi-photoreal, never stylized or
  cartoon): natural wear, dirt, damp, muted earthy palette (olive/field
  green, bone/khaki, leather brown, slate/steel, muted brass/rust), natural
  roughness/metal response, soft overcast key/fill/rim lighting and filmic
  tone mapping.
- Characters and terrain must read as one world: no high-saturation arcade
  colors, no flat untextured hero surfaces, no neon blockout markers.

## Character Direction (character asset pass)

- Base characters are **not WWII-locked**: Janus mercenaries are time
  travelers from the future, so the base cast is neutral / futuristic /
  modern tactical CC0 rigged GLBs (`game/assets/characters/`, catalogued in
  `CharacterAssetLibrary` and documented in `docs/design/CHARACTER_ASSETS.md`).
- V1 WWII missions reuse those era-agnostic bases with muted olive/field-grey
  palette washes (`ERA_OVERLAYS.wwii`), period weapon models, and future era
  outfit/gear overlays on the shared 24-bone skeleton instead of baking a
  WWII-only body.
- Materials use the authored 2K PBR sets (base color, normal, metallic-
  roughness) with subtle identity palette washes, weather wetness gloss and
  restrained enemy/officer tints. Legacy modular/primitive fallbacks remain
  for missing assets.
- Showroom lighting matches the overcast world target: soft neutral-warm key,
  cool fill, warm and cool rims, filmic tonemap, SSAO, muted olive/slate
  backdrop and pedestal with a subdued brass rim.

## Landscape Direction (owned by the landscape asset pass)

See the landscape slice and `docs/design/GRAPHICS_TARGET.md` for terrain,
foliage, building, sky and lighting details. Coordinate palette, roughness/
metallic ranges and overcast lighting against the character values above.
