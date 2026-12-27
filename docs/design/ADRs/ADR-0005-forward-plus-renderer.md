# ADR-0005: Forward+ renderer for grounded WWII realism

**Status:** Accepted (decides V1-028 renderer selection; updates the GL
Compatibility default noted in ADR-0003 section 6)
**Date:** 2026-12-26
**Owner:** Rendering / mission presentation
**Related:** `docs/design/GRAPHICS_TARGET.md`, ADR-0003, `docs/V1_BACKLOG.md`
(V1-020, V1-025, V1-026, V1-027, V1-028), `project.godot`,
`game/src/ui/mission.gd`

## Context

ADR-0003 kept GL Compatibility as the default unless V1-028 chose otherwise,
and set the realism rubric: no flat placeholder hero surfaces, no arcade neon
markers, coherent muted WWII lighting, layered battlefield atmosphere and
living backdrop FX. The existing renderer blocked the effects that most
directly support that rubric:

- GL Compatibility cannot use SSAO, volumetric fog/fog volumes, Decals, or
  Forward+ quality glow.
- Contact shading, low sun shafts through overcast haze and subtle wet-ground
  depth are the largest visual gaps in the mission slice.
- The reference hardware (GTX 1050 2 GB / Intel Iris Xe class) supports Vulkan,
  so Forward+ is viable for the Windows x64 target at zero recurring cost.

CI runs Godot 4.8 headless (`--headless`), which uses the dummy rendering
driver regardless of the project rendering method, so switching the project
setting must be validated against the GDScript test suite and headless ENet
lobby/mission smokes.

## Decision

1. Switch the desktop renderer to **Forward+**:
   - `rendering/renderer/rendering_method="forward_plus"`
   - `rendering/renderer/rendering_method.mobile="mobile"`
   - project feature tag `"Forward Plus"`
2. Set clean CI-safe project defaults in `project.godot`:
   - FXAA screen-space AA level 1, anisotropic filtering level 3 (8x)
   - directional shadow atlas 4096, soft shadow filter quality 3
   - SSAO quality 2, glow upscale mode 1, volumetric fog volume 64x64x64
3. Use Forward+ features selectively in the mission Environment:
   - **Enabled:** SSAO, low-intensity soft-light glow (bounded HDR levels),
     low-density volumetric fog, height fog, up to six soft `FogVolume` ground
     mist banks, soft directional shadows, filmic tonemap + desaturated grade,
     capped `Decal` impact scorches, post-process canvas shader (vignette,
     film grain, subtle colour split).
   - **Disabled on the reference budget:** SSR, SSIL, SDFGI. They are valid
     follow-ups behind a quality option, not dependencies.
4. Keep all visual tuning in mission material/weather code and shaders; do not
   require new runtime packages, external shaders, or online services.

## Consequences

### Pros

- Grounded contact shading, light-through-haze, wet/material readability and
  subtle decals are available with a small amount of project configuration.
- The renderer decision matches the documented realism rubric and is captured
  in `docs/design/GRAPHICS_TARGET.md` with explicit budgets.
- Headless CI remains compatible: local/CI GDScript tests and ENet smokes run
  under the Forward+ project setting without a GPU.

### Cons / Risks

- Forward+ requires Vulkan-capable graphics. OpenGL-only hardware that ran GL
  Compatibility is no longer supported by the desktop default; the mobile
  renderer profile remains configured for lower-end/mobile-class targets.
- SSAO, volumetric fog, 4096 shadows and particle/FX budgets have not yet been
  profiled on the reference GTX 1050 / Iris Xe hardware. V1-027 must capture
  1080p frame-time measurements and adjust defaults/quality toggles if needed.
- Visual look must still be reviewed manually on a GPU; automated tests only
  verify settings/bounds and structural wiring. A local developer smoke render
  of the mission scene under Forward+ (Vulkan) ran 20 frames without engine
  errors/warnings, but that is not performance or visual QA evidence.

## Verification

- `tests/unit/mission_graphics_test.gd` asserts Forward+ project settings,
  Environment post-processing flags/bounds, decals/fog banks/particle budgets,
  and post-process shader wiring.
- Existing realism/model tests, full GDScript suite, and headless ENet
  lobby/mission smokes pass under the Forward+ project configuration.
- Manual GPU visual/performance QA on reference hardware remains tracked in
  `docs/design/GRAPHICS_TARGET.md` and V1-027/V1-028 follow-ups.

---

## Amendment (2026-12-26) - Environment PBR Materials on Forward+

The CC0 environment PBR pass (14 1K texture sets with albedo/normal/
roughness/AO/ARM metallic, triplanar slope rock, triplanar modular building
materials, SSAO/filmic/volumetric fog tuning) remains Forward+ only; mobile
profile stays configured as before. Environment maps are sampled through
existing StandardMaterial3D/terrain shader hooks with generated-texture
fallbacks, no new runtime dependency or rendering backend. See
`docs/design/ENVIRONMENT_ASSETS.md`.

## Amendment (2026-12-27) - Visibility/LOD Performance Pass

After local GTX 1070 Ti Forward+ profiling measured SSAO at roughly 12-20 ms
per frame in the 2 km battlefield, `project.godot` SSAO quality is lowered to
1 and the mission Environment keeps `ssao_enabled` off by default; PBR/AO
material maps and terrain AO carry contact shading. Forward+, bounded glow,
volumetric fog/fog banks, soft shadows, FXAA, capped particles/decals, SSR/
SSIL/SDFGI-off policy and headless CI behavior are unchanged. The pass also
adds lightweight scatter proxies with visibility ranges, distance-gated lights,
site visibility hysteresis, optimized terrain overlay/sky shaders and
view/proximity-gated `BattlefieldRules.step_subset` simulation; evidence and
remaining manual reference-GPU soak/visual QA are tracked in
`docs/context/CURRENT_STATE.md` and V1-027.
