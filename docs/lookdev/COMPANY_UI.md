# Company UI Probe & Phase 2 Visual Evidence (2026-12-28)

**Scope:** Phase 2 3-tab company UI (`DEPLOY` / `SECTION` / `LAN`), visual-first
full-bleed WW1 Somme treatment built from the actual mission world, typographic
rosters / dossiers / hiring / Hall plaque wall / person-first Results / LAN
squad board, and responsive layouts at 1920x1080, 1600x900 and 1280x720. This
is look-dev/UI evidence only; it does not sign off Gate 1 or replace manual
interactive/accessibility QA. Manual visual sign-off is still pending.

## Visual direction: real mission-world backdrop (no separate backdrop art)

The Phase 2 UI is a **visual-first, full-bleed atmospheric WW1 Somme
treatment** cohesive with the trench mission screens. Instead of painted
backdrop art or a separate backdrop scene, shared UI reuses the actual
committed mission world:

- **Runtime world plates:** `game/data/era_profiles.json` (`ww1` ->
  `map.backdrop`, schema kind `world_plates`) names the world script
  `res://game/src/ui/ww1_pocket_world.gd` (the same `WW1PocketWorld`
  terrain/strip/water/kit/overcast-HDRI/pocket-world loader used by the
  trench mission) and per-mode camera/environment views (position/look-at
  coordinates resolved against real terrain height, FOV, exposure, fog, sun
  and optional warm world light). `WorldBackdropCapture`
  (`game/src/ui/world_backdrop_capture.gd`) loads the real mission world once
  in a hidden `SubViewport` when the first UI screen opens, renders each
  configured view from those cameras/environment settings over a few frames,
  caches the resulting `ImageTexture` plates in memory, and frees the world.
  Subsequent screens/modes reuse the cached plates with zero 3D menu overhead.
  No new backdrop scene, silhouette drawing, sky painting or committed
  backdrop image is used.
- **Post-grade/composite only:** `CommandBackdrop`
  (`game/src/ui/command_backdrop.gd`) cover-fits the selected real-world plate
  and applies `game/shaders/ui/backdrop_grade.gdshader` — a light post-grade
  over the captured mission pixels (muted overcast grade, drifting haze/fog
  bands, sparse rain streaks/embers, soft glow/lantern pools, vignette, fine
  grain, per-mode darkness/paper lift) so typography and paper sheets stay
  legible. The shader does not synthesize landscape geometry or placeholder
  scenery. `BackdropGradient` now sits over the plate for extra top/bottom
  text legibility.
- **Era-generic / fallback:** shared backdrop/capture scripts contain no
  hardcoded `ww1`/sector/asset paths; world script, view positions and options
  come from era profile map metadata. Eras without `map.backdrop` (including
  the synthetic `test_1918_front` fixture) and headless runs show a neutral
  era-token gradient fallback, never WW1 imagery. If capture fails/times out
  the screen keeps the neutral fallback.
- **Performance / reduced motion:** the world is built/rendered once per run
  into cached plates (no live 3D backdrop or per-frame world updates in
  menus). Plate capture is skipped in headless mode. With reduced motion (or
  headless) shader time is frozen and plate drift/haze/rain/embers animation
  stops, leaving a static real-world plate; normal mode has only subtle slow
  drift/haze/rain overlay motion on the 2D shader. `$0`/CC0 provenance is
  unchanged because the backdrop uses only existing committed world assets and
  code.
- **Operations map reuse:** Deploy keeps the existing `TacticalMap` renderer
  and `StrategicMapRules` sector/map data (lines, NML, craters, landmarks,
  pins, selected dashed route) as a transparent ink-on-paper chart over the
  procedural parchment field sheet (`PaperStyle`), with the real pocket-world
  plate visible around the sheets.
- **No mercenary model cards or previews:** active screens never instantiate
  `MercenaryModelPreview` or `MercenaryPortrait`; there are no 3D character
  thumbnails, dossier portraits, Hall alcoves/dioramas or boot/lobby previews.
  All people are presented as typographic dossiers, ledger entries, plaques
  and ink stamps. The legacy `MercenaryModelPreview`/`MercenaryPortrait`/
  `PlatformBay` components and their component tests remain in the tree but
  are unused by active screens; tests and the probe assert their absence
  across Boot, Deploy, Roster, Hiring, Hall, Results, LAN and standalone Lobby.
- **Paper/board materials and typography:** `PaperStyle`
  (`game/src/ui/paper_style.gd`) procedurally generates cached 9-slice aged
  parchment/field-map/ruled-ledger/dark-board/plaque sheets with torn edges,
  stains, fibers and drop shadow; `UITheme.make_field_sheet(kind, margin)` and
  new `nav`/`nav_active`/`ink` button variants plus serif display headings and
  `InkStamp` (`game/src/ui/ink_stamp.gd`) complete the field-dossier look.
- **Screen compositions:**
  - **Boot:** full-bleed real-world view over the British rear/line toward No
    Man's Land, quiet serif `JANUS` brand/tagline/tags, mustered-mercenary
    line and a compact dark `FIELD OFFICE / COMMAND POST` menu panel; no
    preview.
  - **Deploy:** left parchment `Operations Board` with ink chart/order rows;
    right parchment `Field Order` sheet with typographic Muster (name/traits/
    kit/soft roles + roster selector, no portrait) and one ink `DEPLOY`
    action; dark `KIT PREVIEW` board with read-only resolved kit + side
    toggle.
  - **Section Roster:** parchment Section Ledger bays (typographic buttons),
    centre typed dossier with ink stamp/checklist/actions (hold-to-confirm
    retirement modal), ruled ledger and field-journal sheets.
  - **Section Hiring:** parchment `Volunteer Draft` typed candidate slips +
    stamps and `SIGN - FREE`; dark `Notice Board` with stacked tier rows,
    pattern option, `POST NOTICE`, pinned paper notice candidates.
  - **Section Hall:** dark board memorial wall with plaque slots for up to 3
    Legends over the darkened real-world trench/field plate, plus typographic
    Roll of Honour / Veterans / Legacy sheets and fund/fixture actions.
  - **LAN:** dark `LAN Session` signal board plus parchment `Squad Muster`
    typographic active-merc card, host/slot rows and scrollable advisory
    `Section Coverage`; standalone `lobby.tscn` uses the same `lan` plate.
  - **Results:** mission-tinted real-world plate with full-bleed serif outcome
    masthead, left parchment `Field Debrief` ledger/Section Work/field-mod
    sheet and right parchment `Deployed` typed person record with ink stamp
    (no portrait), plus onward prompts.
  - **Loading:** mission-tinted full-bleed real-world plate, centred serif
    title, thin progress strip and concise percentage/stage (contract chip
    preserved in meta for tests).
  - **Onboarding / Profile / Settings:** parchment Field Manual sheet with ink
    typography/check glyphs; Profile and Settings use dark field sheets over
    the `utility` world plate while retaining diagnostics/settings logic.
- **Per-mode world views (`map.backdrop.views`):** `boot` (British
  rear/line looking across NML), `deploy` (elevated sector overview),
  `section` (low view over the British front line), `hall` (close dark trench
  revetment with warm world light), `results_success` (brighter wide line and
  sky), `results_fail` (low crater/NML view toward the pillbox with embers
  grade), `lan` (rear signal position with warm light), `loading` (wide
  foggy battlefield) and `utility` (calmer rear-line view). `default` maps to
  `boot`.

## Probe

`lookdev/ui_probe/company_ui_probe.gd` drives the real scenes with isolated
temp saves (`user://p2_ui_probe_save.json` / journal, cleaned up after run) and
asserts no legacy XP/class/rarity/Armory/refresh/shared-economy text, 3-tab
shell, Deploy orders/kit/map, Roster dossier, retirement modal, Hiring tiers/
cards, Hall plaques/Roll/legacy/fund, Results person-first fields, Loading
progress, LAN merc card/Section Coverage, no model cards/portraits on active
screens and synthetic second-era copy isolation. Before each Forward+ capture
it waits for every `BackdropArt` (`CommandBackdrop`) to report a ready world
plate and fails if a capture is not sourced from `world_plate`. It writes
screenshots + JSON reports and 2 contact sheets per resolution
(`p2_ui_flow_*`, `p2_ui_key_*`) under the `--out` directory.

```powershell
$g = "C:\Users\Andrew\Documents\Godot_v4.8-stable_win64_console.exe"
# Headless assertions (no GPU needed; neutral backdrop fallback)
& $g --headless --path . --script res://lookdev/ui_probe/company_ui_probe.gd -- `
  --out=C:/Users/Andrew/AppData/Local/Temp/opencode/lookdev-shots/p2_ui/v3/headless --width=1600 --height=900
# Forward+ screenshots + contact sheets per resolution (real captured world plates)
& $g --path . --script res://lookdev/ui_probe/company_ui_probe.gd -- `
  --out=C:/Users/Andrew/AppData/Local/Temp/opencode/lookdev-shots/p2_ui/v3/forwardplus/1920x1080 --width=1920 --height=1080
& $g --path . --script res://lookdev/ui_probe/company_ui_probe.gd -- `
  --out=C:/Users/Andrew/AppData/Local/Temp/opencode/lookdev-shots/p2_ui/v3/forwardplus/1600x900 --width=1600 --height=900
& $g --path . --script res://lookdev/ui_probe/company_ui_probe.gd -- `
  --out=C:/Users/Andrew/AppData/Local/Temp/opencode/lookdev-shots/p2_ui/v3/forwardplus/1280x720 --width=1280 --height=720
```

Captured screens (11 shots, 2 sheets): `boot_onboarding`, `boot`, `deploy`,
`section_roster`, `retirement_modal`, `section_hiring`, `section_hall`,
`results`, `loading`, `lan_lobby`, `synthetic_era_panel`.

## Evidence and caveats

- The original atmospheric pass under `lookdev-shots/p2_ui/v2` used a
  procedural sky/silhouette backdrop; it is superseded by this mission-world
  plate pass (`lookdev-shots/p2_ui/v3`). Forward+ 1920x1080, 1600x900 and
  1280x720 screenshots/contact sheets are stored outside the repo under
  `C:\Users\Andrew\AppData\Local\Temp\opencode\lookdev-shots\p2_ui\v3\`;
  screenshots are not committed.
- The probe reports `P2_UI_PROBE_DONE ok=true shots=11 sheets=2 errors=0` in
  Forward+ modes (headless reports 10 shots, 0 sheets) and asserts
  `boot_world_plate` plus world-plate source on every Forward+ capture.
- The synthetic `test_1918_front` panel remains rendered from profile
  colour/font/copy tokens with no WW1 strings and no world backdrop metadata;
  shared components read `EraContext`/`CompanyDisplay` labels rather than
  hardcoding era ids.
- Existing tests cover layout/node presence, visible text-density budgets,
  keyboard focus/accessibility tokens, v4 state/save, backdrop metadata/
  neutral fallback and synthetic-era copy. Manual visual, focus/contrast,
  interactive, reference-GPU and accessibility sign-off remain pending; Gates
  1-5 are unsigned.
