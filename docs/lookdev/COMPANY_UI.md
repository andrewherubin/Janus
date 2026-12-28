# Company UI Probe & Phase 2 Visual Evidence (v4 feedback pass, 2026-12-28)

**Scope:** Phase 2 3-tab company UI (`DEPLOY` / `MERCENARIES` / `LAN`), the
post-playtest v4 feedback pass on branch `ww1/ui-mercenary-models` (based on
merged Phase 2 `main` `8582e6e`, pending review/merge): real high-resolution 3D
mercenary showrooms as page centerpieces, visual-first compact entries with
progressive disclosure, one-focus-per-screen composition, visible
`MERCENARIES` copy, the real-game world-backdrop fix, and Forward+ layouts at
1920x1080, 1600x900 and 1280x720. This is look-dev/UI evidence only; it does
not sign off Gate 1 or replace manual interactive/accessibility/touch/reference-
GPU QA. Manual visual sign-off is still pending.

## Backdrop: real mission world + real-game startup fix

The Phase 2 UI keeps the full-bleed atmospheric WW1 Somme treatment cohesive
with the trench mission screens. Shared UI reuses the actual committed mission
world rather than separate backdrop art or a live menu 3D world:

- **Runtime world plates:** `game/data/era_profiles.json` (`ww1` ->
  `map.backdrop`, schema kind `world_plates`) names the world script
  `res://game/src/ui/ww1_pocket_world.gd` (the same `WW1PocketWorld` used by
  the trench mission) and per-mode camera/environment views (position/look-at
  coordinates resolved against real terrain height, FOV, exposure, fog, sun
  and optional warm world light). `WorldBackdropCapture`
  (`game/src/ui/world_backdrop_capture.gd`) builds the real world once in a
  hidden `SubViewport`, renders each configured view into cached
  `ImageTexture` plates, then frees the world. Later screens/modes reuse the
  cached plates with zero 3D menu overhead.
- **Post-grade/composite only:** `CommandBackdrop`
  (`game/src/ui/command_backdrop.gd`) cover-fits the selected plate and
  applies `game/shaders/ui/backdrop_grade.gdshader` - a light post-grade over
  the captured mission pixels (muted overcast grade, slow haze/fog/rain/embers
  overlay, soft glow/lantern pools, vignette, fine grain, per-mode
  darkness/paper lift) so paper sheets and typography stay legible. The shader
  does not synthesize landscape geometry or placeholder scenery.
- **Startup timing root cause (fixed):** in real installs built from
  `8582e6e`, `WorldBackdropCapture.request_plate()` synchronously attached the
  capture node with `tree.root.add_child(node)` while `CommandBackdrop._ready()`
  ran during a screen's child-setup pass. Godot rejected that with
  `Parent node is busy setting up children, add_child() failed`; the node's
  `_ready()` coroutine then ran with a null tree (`Parameter "data.tree" is
  null`, missing `process_frame`), so no plate was captured and every screen
  fell back to the neutral gradient.
- **Startup fix:** `WorldBackdropCapture.attach_capture_node()` now attaches
  via `tree.root.call_deferred("add_child", node)` and `_ready()` starts `_run`
  via `_run.call_deferred()`, so capture construction only happens once the
  node is inside the tree. `_exit_tree()` and failure paths clear the
  `_capturing` latch, record `_failed[era]`, and `push_warning` a diagnostic in
  non-headless runs. Waiting backdrops poll the cached plate and all screens
  pick it up when capture finishes. Headless and eras without backdrop
  metadata keep the neutral era-token fallback.
- **Regression coverage:** `tests/unit/era_profiles_test.gd`
  (`test_world_backdrop_capture_defers_attachment_and_cleans_up_failures`)
  locks the deferred-attach/`_ready` contract and capture-latch cleanup;
  `lookdev/ui_probe/company_ui_probe.gd` runs a real `ReadyBackdropHost` whose
  `_ready()` calls `UITheme.add_backdrop()` (the exact failing timing) and
  asserts a `world_plate` source in Forward+ on every capture. A direct real
  Boot run from the project main scene was also checked (`CommandBackdrop`
  reported `source=world_plate ready=true view=boot`, no console busy-tree or
  null-tree errors).
- **Era-generic / fallback:** shared backdrop/capture scripts contain no
  hardcoded `ww1`/sector/asset paths; world script, view positions and options
  come from era profile map metadata. Eras without `map.backdrop` (including
  the synthetic `test_1918_front` fixture) and headless runs show a neutral
  era-token gradient fallback, never WW1 imagery.
- **Reduced motion / performance:** plates are built/rendered once per run and
  cached. Headless skips capture. Under reduced motion the grade shader time
  is frozen and overlay drift stops; normal mode has only subtle 2D plate grade
  motion. `$0`/CC0 provenance is unchanged because the backdrop reuses only
  existing committed world assets and code.

## Real 3D mercenary showrooms (page centerpieces)

`MercenaryShowroom3D` (`game/src/ui/mercenary_showroom.gd`) replaces the
previous typographic-only presentation while keeping the legacy flat/low-res
`MercenaryModelPreview`/`MercenaryPortrait` widgets out of active screens:

- **Real committed assets:** loads the actual `WW1CharacterLibrary` LOD0
  British or German rigged GLB (`res://game/assets/ww1/characters/..._lod0.glb`)
  with side-correct rifle GLB (`smle_no1_mk3` / `gewehr_98`), `WW1SoldierPoser`
  guard/weary poses and the weapon fit/grip poses. No generated 2D art, fake
  silhouettes or low-res cards are used; missing assets/headless leave the
  showroom empty and the surrounding paper UI readable.
- **High-resolution static SubViewport:** transparent background, embedded
  `SubViewportContainer` with `stretch` and anisotropic linear filtering,
  2x display supersampling with a 960 px minimum hero render height (480 px for
  compact bust entries, capped at 1440 px max edge), MSAA 4x, FXAA, debanding,
  sRGB/tonemap-correct environment, overcast key/fill/rim + face/cool lights,
  soft contact shadow plane and full-body or bust framing. Rendering is
  `UPDATE_ONCE` on change only; hidden/unfocused showrooms disable updates; no
  per-frame 3D processing. Static frames are reduced-motion safe.
- **Where used:** Boot active mercenary; Deploy selected Muster hero; Mercenaries
  Roster dossier hero + compact bust entries in the Muster Roll; Hiring selected
  candidate hero + compact bust candidate rows; Hall of Fame, Roll of Honour and
  Veterans heroes + compact legend slot; Results deployed/debrief hero; LAN
  idle and connected Squad Muster hero + compact lineup busts. Legacy
  `MercenaryModelPreview`/`MercenaryPortrait`/`PlatformBay` components and their
  component tests remain in-tree but active screens never instantiate them;
  tests/probe assert their absence.

## Simplified visual-first composition (progressive disclosure)

One primary focus per screen, generous spacing, compact visual entries and
details revealed on demand:

- **Shared shell:** compact brand/ledger/utilities header with three top tabs
  `DEPLOY` / `MERCENARIES` / `LAN` (no stepper/breadcrumb/duplicate chrome).
  Copy renames: tab and header `MERCENARIES`, `MERCENARIES 1/3` ledger counter,
  `Muster Roll` / `Mercenary Ledger`, `Company Memorial`, `Mercenary
  Administration`, `Contracted Specialist Company`. Co-op system terms
  (`Section Work`, `Section Coverage`) stay unchanged. Internal ids
  (`"section"`, `SectionTab_*`, budget/routing keys) remain stable; the keepsake
  id `silk_section_scarf` stays stable while its visible label is `Silk Company
  Scarf`.
- **Compact entries:** every roster/hiring/hall/LAN lineup entry is a
  keyboard-focusable/touch-friendly button with a high-res 3D bust, one-line
  name and one-line role/status summary; hover or focus updates a quick-info
  line; click/Enter expands the selected dossier/showroom. Dark-board entries
  use light text/accent styling (readable in notice mode and Hall of Fame).
- **Boot:** quiet left brand/title, center `BootMercShowroom` full-body
  showroom, compact dark `COMMAND POST` menu right over the boot world plate.
- **Deploy:** left parchment Operations Board with ink-on-paper Ancre/Juniper
  map + compact transparent order rows; right Field Order sheet with compact
  order/muster text + vertical roster selector (full-width compact entries, no
  truncated names); large hero showroom; bottom `KIT & CAPABILITIES` toggle and
  single `DEPLOY` action. Kit resolution/side toggle lives in a drawer overlay
  (`KitDrawerLayer`, hidden by default) instead of a competing permanent panel.
- **Mercenaries Roster:** left paper `Muster Roll` compact visual list with a
  `LEDGER & JOURNAL` button; right expanded dossier paper with scrollable
  traits/kit/record/Legend checklist/TREAT/RETIRE actions beside the large
  dossier showroom. Ledger/journal opens in `LedgerModal` on demand; retirement
  keeps its hold-to-confirm modal and deployed/Legend gating.
- **Hiring:** clear mode bar `VOLUNTEER DRAFT - FREE` vs `NOTICE BOARD - PAID`
  swaps one left panel at a time (no competing side-by-side boards). Free mode
  shows three compact candidate rows (`SIGN FREE`) and the selected candidate's
  hero showroom + detail paper. Notice mode shows a dark Notice Board with
  three tier rows (GBP 40/80/140), pattern option, `POST NOTICE`, compact
  posted-candidate rows on dark-board styling with `SIGN`, and the selected
  candidate showcase; feedback text stays on one clipped line in the mode bar.
- **Hall:** one view at a time via `HALL OF FAME / ROLL OF HONOUR / VETERANS /
  LEGACY` tabs. Hall of Fame shows compact legend slot(s) on the dark Company
  Memorial panel + large legend showroom + parchment plaque detail. Roll and
  Veterans use compact rows + their own showroom + detail sheet. Legacy holds
  the Benevolent Fund, donations and cosmetic fixtures. Empty-state copy
  explains how to retire a Legend-Elect mercenary.
- **LAN:** left dark LAN signal board; right idle parchment sheet with its own
  showroom before hosting. Connected `Squad Muster` shows host/slot rows,
  compact vertical `Company Lineup` entries, large `LobbyMercShowroom`,
  concise active-merc card and a collapsed `SECTION COVERAGE` disclosure
  (`SectionCoveragePanel` hidden by default, advisory only, no caps/locks).
  Legacy mission path/protocol v3 unchanged until Phase 4.
- **Results:** compact serif masthead over mission-tinted world plate, left
  parchment Field Debrief (cause/objectives/ledger/Section Work/field-mod
  offers) and right parchment Deployed paper + large deployed showroom, with
  onward prompts. Still person-first, no XP/level/spec/rarity.
- **Loading / Onboarding / Profile / Settings:** full-bleed world plates and
  existing v4 parchment/dark field sheets; copy updated to MERCENARIES/company
  terms; synthetic `test_1918_front` panel remains profile-token driven on the
  neutral fallback.

## Probe

`lookdev/ui_probe/company_ui_probe.gd` drives real scenes with isolated temp
saves (`user://p2_ui_probe_save.json` / journal, cleaned up after run) and
asserts: deferred ready()-timing backdrop capture; Boot/Deploy/Roster/Hiring/
Hall/Results/LAN 3D showroom contracts (real LOD0 WW1 GLB, side-correct weapon,
MSAA 4x + FXAA + debanding, transparent target >= 900 px, anisotropic
container, >= 4 lights, environment) and absence of old
`MercenaryModelPreview`/`MercenaryPortrait` nodes; `MERCENARIES` copy and no
legacy `SECTION`/XP/class/rarity/Armory/refresh/shared-economy text; kit drawer
collapsed/expanded, ledger modal, Hiring free/notice mode swap, Hall tabs,
retirement modal, compact-entry hover/click expansion, LAN host/lineup and
collapsed/expanded Section Coverage, world-plate source on every Forward+
capture, and synthetic-era copy isolation. It writes screenshots + JSON report
and 2 contact sheets per resolution under the `--out` directory.

```powershell
$g = "C:\Users\Andrew\Documents\Godot_v4.8-stable_win64_console.exe"
# Headless assertions (no GPU; neutral backdrop fallback)
& $g --headless --path . --script res://lookdev/ui_probe/company_ui_probe.gd -- `
  --out=C:/Users/Andrew/AppData/Local/Temp/opencode/lookdev-shots/p2_ui/v4/headless --width=1600 --height=900
# Forward+ screenshots + contact sheets per resolution (real captured world plates)
& $g --path . --script res://lookdev/ui_probe/company_ui_probe.gd -- `
  --out=C:/Users/Andrew/AppData/Local/Temp/opencode/lookdev-shots/p2_ui/v4/forwardplus/1920x1080 --width=1920 --height=1080
& $g --path . --script res://lookdev/ui_probe/company_ui_probe.gd -- `
  --out=C:/Users/Andrew/AppData/Local/Temp/opencode/lookdev-shots/p2_ui/v4/forwardplus/1600x900 --width=1600 --height=900
& $g --path . --script res://lookdev/ui_probe/company_ui_probe.gd -- `
  --out=C:/Users/Andrew/AppData/Local/Temp/opencode/lookdev-shots/p2_ui/v4/forwardplus/1280x720 --width=1280 --height=720
```

Captured screens (16 shots, 2 sheets per resolution): `boot_onboarding`,
`boot`, `deploy`, `deploy_kit_expanded`, `mercenaries_hiring`,
`mercenaries_hiring_notice`, `mercenaries_roster`, `retirement_modal`,
`mercenaries_hall`, `mercenaries_roll`, `mercenaries_legacy`, `results`,
`loading`, `lan_lobby`, `lan_coverage_expanded`, `synthetic_era_panel`.

## Evidence and caveats

- Evidence is stored outside the repo under
  `C:\Users\Andrew\AppData\Local\Temp\opencode\lookdev-shots\p2_ui\v4\`
  (`forwardplus/1920x1080`, `forwardplus/1600x900`, `forwardplus/1280x720` with
  matching `forwardplus/sheets_*/p2_ui_{flow,key}_*.png` contact sheets and
  per-resolution JSON reports). Screenshots are
  not committed. The v3 typographic-only pass is superseded.
- Forward+ probe runs report `P2_UI_PROBE_DONE ok=true shots=16 sheets=2
  errors=0` at all three resolutions; the headless assertions report
  `P2_UI_PROBE_DONE ok=true shots=15 sheets=0 errors=0` (the first-run overlay
  screenshot is Forward+-only; all core screens/checks still run headless).
- The synthetic `test_1918_front` panel still renders profile colour/font/copy
  tokens with no WW1 strings and no world backdrop metadata; shared components
  read `EraContext`/`CompanyDisplay` labels rather than hardcoding era ids.
- Existing tests cover the showroom asset/render contract, backdrop deferred
  attach/cleanup, MERCENARIES/company terminology, progressive disclosure
  toggles, hover/focus summaries, keyboard focus, text-density budgets, v4
  state/save, neutral fallback and synthetic-era copy.
- **Still pending:** manual visual/focus/contrast/accessibility/touch QA,
  reference-GPU performance verification of menu showrooms/plates, interactive
  manual pass on a clean install, 2-PC LAN QA, and Gates 1-5 sign-off. Phase 3
  runtime integration and Phase 4 WW1 co-op remain unimplemented as documented
  in `docs/context/CURRENT_STATE.md`.
