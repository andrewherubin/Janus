# State Ownership - Janus

**Last updated:** 2026-12-27

## Ownership Rules (Design Invariants)

| State | Owner | Rules |
|-------|-------|-------|
| Player profile / roster | Host | Max 3 mercenaries per player; recruit probabilities deterministic with seeded RNG |
| Contract offering | Host | 2-3 hidden options; difficulty/reward revealed only after selection |
| Armory lock-in | Host | All connected players must lock in before mission start |
| Mission objectives / extraction | Host | Data-driven 4-8 entry chains (capture/secure/clear/destroy/recon/retrieve/defend/eliminate/extract); required objectives sequential, optional side objectives non-blocking; extraction only after all required objectives for that merc; per-kind enemy-gate/defend-timer validation in `_host_complete_objective`, completion RPCs/snapshot states; camp safe staging deterministic on host/client |
| Combat outcomes / downs / death | Host | 25% armor reduction/point, downed below 25% health, support-only revive, no regen; projectiles simulate host-side and damage/zones resolve on impact |
| Ambient battle state (hotspots, squads, members, casualties) | Host | `BattlefieldRules` deterministic state stepped on host/solo; compact net snapshots applied by clients (never stepped on clients); ambient actors never count for objectives or damage players (friendly fire disabled) |
| Final key capture / optional defense phase / bonus flag | Host | Local final-garrison clear + hold-E capture (after required chain); defense accept/wave progression/repel host-authoritative with data-driven wave lanes; defend timers mirrored in snapshots; bonus applied once by idempotent `extract_all` and replicated through snapshot/extract RPCs |
| Session membership | Host | Host + up to 6 clients; late joins rejected after mission start |
| Save file / profile / local settings / onboarding flags | Local player | Local filesystem only; atomic writes with backups; single local profile per PC (new/delete/restore/archive local actions); no cloud/telemetry |
| Recruit candidate pool / command-shell tab locks / shell tab request | Local player (ephemeral UI/session state) | Candidate pool and Deploy/Contracts lock-in/tab requests are in-memory only (not persisted); signing validates roster cap 3 and uses deterministic candidate pools; appearance customization persists through existing `MercenaryData` identity fields/local save |
| Loading transition | Local player | Preloads local res:// assets/content with progress/status/timeout; never mutates mission/network authority; headless tests take immediate deterministic fast path; failure returns to command shell |
| Diagnostics report / export | Local player | Generated from local profile/save/journal/save-status only; written to `user://diagnostics-*.json`; no uploads |

## Next-Era (WW1) Ownership & Standards (Pure Rules + GDScript Parity Implemented 2026-12-27; Runtime Pending)

| Area | Owner (target WW1 design) | Rules / standards |
|------|---------------------------|-------------------|
| Era pivot standards/carryover | Project docs + validator | `docs/design/ww1_standards.json` is canonical; `tools/validate_standards.py` runs in `verify`; pure rules/content and GDScript parity mirrors exist, while WW1 gameplay scene/UI/audio/runtime integration is still not implemented and must not be claimed |
| Save/profile migration (WW2 v2 -> WW1 v3) | Local player (host validates roster rules) | Preserve XP/level/settings/journal/names; deterministic identity/class remap per chosen Open Decision; archive old profile rather than silent wipe; not implemented yet |
| Sector/mission pure rules + parity (implemented) | Host (pure rules) | Python `game/src/core/ww1_sector.py` is reference; GDScript `game/src/rules/ww1_sector_rules.gd` mirrors phases/barrage/wire/node/dugout/counterattack RNG/relief/snapshots; shared fixtures `game/tests/parity/ww1_sector_cases.json`; runtime host snapshots/protocol v3 not wired yet |
| Weapon action/movement pure rules + parity (implemented) | Pure rules + local presentation (runtime wiring pending) | Python `ww1_actions.py`/`ww1_movement.py` are reference; GDScript `ww1_action_timeline.gd` canonical parity layer + `ww1_movement_rules.gd` mirror timings/gating/stamina/traversal/snapshots; shared fixtures `ww1_actions_cases.json`/`ww1_movement_cases.json` replayed by Python + GDScript tests |
| Character/weapon/terrain/audio assets | Local repo provenance | Authored/CC0-PD defaults; LOD/tri/material budgets from `ww1_standards.json`; per-asset provenance manifest required; procedural placeholder art/audio forbidden as production |
| Trench movement/interaction | Host rules + local presentation | Fire-step/ladder/vault/wire/dugout/grenade/bayonet/bolt/reload timings owned by pure rules; animation events are cosmetic; no timer-only action completion |
| Quality gates | User + reviewers | Gate 0 decisions recorded in `WW1_VERTICAL_SLICE.md`; Gates 1-5 (Look-Dev, hero benchmarks, Rifle Feel Lab, slice lock, release readiness) must be signed off honestly |

## Implementation Mapping

| Rule area | Implemented in | Notes |
|-----------|----------------|-------|
| Roster, recruitment, capacities, generated identity/appearance | `game/src/core/roster.py`, `game/src/core/identity.py` | Pure deterministic Python; persisted with legacy-v2 migration |
| Combat | `game/src/core/combat.py`, `game/src/core/ballistics.py` | Pure Python, no engine deps; recoil/spread/bias/projectile ballistics/hit zones/damage falloff parity with `game/src/rules/combat_ballistics.gd`; mission simulates host-authoritative projectiles and validates client fire/reload requests |
| Contract offering/deployment | `game/src/core/contracts.py` | Host-side state machine |
| Mission sequencing | `game/src/core/missions.py` | Pure Python |
| Progression, mission rewards, player XP/levels, specialization unlocks | `game/src/core/progression.py` | `game/tests/unit/core/test_mission_rewards.py`, `game/tests/integration/core/test_paper_loop.py` |
| Session membership/lock-in/host loss | `game/src/net/transport.py`, `game/src/net/session_net.gd` | Pure host-authoritative model + real Godot ENet LAN session wrapper (basic transform/snapshot sync; full replication/reconnect pending) |
| Local save/logging | `game/src/platform_services/`, `game/src/app/save_service.gd` | Local filesystem only; Godot client uses `user://`; appearance edits reuse persisted `MercenaryData` identity fields (no schema bump) |
| Screen flow | `game/src/app/main.py`, `game/src/ui/*.gd`/`*.tscn` | Pure model (Deploy(HUB)->Contracts->Armory->Loading->Mission->Results->HUB) + runnable Godot screens: Boot, tabbed Command shell (`hub.tscn`: Deploy/Mercenaries/Recruit/Contracts/Armory/Multiplayer), standalone/reusable Lobby (`lobby_panel.gd`/`lobby.tscn`), Loading, Mission, Results, Settings, Profile, onboarding/field-manual overlay |
| Command-shell UI state, candidate pool, appearance customization | `game/src/app/game_state.gd`, `game/src/ui/hub.gd`, `game/src/ui/platform_bay.gd`, `game/src/ui/tactical_map.gd`, `game/src/rules/strategic_map_rules.gd`, `game/src/rules/identity_rules.gd` | Ephemeral candidate pool/locks/tab request; validated+persisted era uniform/helmet/class-kit appearance via existing merc identity fields; 4 historical map pin mappings; static unarmed platform previews (`UPDATE_ONCE` on change, disabled when tab hidden) |
| Shared menu UI visuals/accessibility | `game/src/ui/ui_theme.gd`, `game/src/ui/command_backdrop.gd`, `game/src/ui/command_emblem.gd`, `game/src/ui/command_glyph.gd`, `game/src/ui/mercenary_model_preview.gd`, `game/src/ui/tactical_map.gd` | Procedural-only assets (no runtime deps); command-post palette/high-contrast/focus/reduced-motion helpers; static SubViewport previews (`UPDATE_ONCE`/disabled hidden); backdrop flicker low-rate 2D redraw only when non-headless/reduced-motion off; visible text-density budgets guarded by `tests/unit/ui_polish_test.gd` |
| Loading transition rules/UI | `game/src/rules/loading_rules.gd`, `game/src/ui/loading.gd`/`.tscn` | Local resource plan/progress/stage/failure helpers; threaded preload + min display/timeout in Forward+; deterministic headless fast path; Retry/Return to Command; Armory + lobby/shell Multiplayer handoff |
| Onboarding/help copy + pure hint/state rules | `game/src/rules/story_copy.gd`, `game/src/rules/onboarding_rules.gd`, `game/src/rules/contextual_help.gd`, `game/src/ui/onboarding_overlay.gd` | Central company voice, persisted onboarding transitions, rate-limited in-mission hints |
| Local profile/save management + diagnostics | `game/src/app/save_service.gd`, `game/src/app/game_state.gd`, `game/src/ui/profile.gd` | Backup listing/validity recovery, archive/reset/delete/restore, load/save status, journal summary, local-only diagnostics export |
| Shared map/site layout, elevation + mission binding | `game/data/maps.json`, `game/data/missions.json`, `game/src/app/content_service.gd`, `game/src/rules/mission_layout.gd`, `game/src/rules/terrain_height.gd`, `game/src/ui/mission.gd` | Active contract resolves its map/site/weather/assault/defense layout and deterministic terrain heights; Python validation is strict, legacy 120 m flat fallback retained if maps content is missing |
| WW1 pure rules + GDScript parity | `game/src/core/ww1_actions.py`, `ww1_movement.py`, `ww1_sector.py`; `game/src/rules/ww1_action_timeline.gd`, `ww1_movement_rules.gd`, `ww1_sector_rules.gd`; `game/tests/parity/ww1_*_cases.json`; `tools/build_ww1_parity_fixtures.py` | Pure deterministic host-authoritative rule reference (stdlib only) + exact GDScript mirrors verified against shared golden fixtures in `game/tests/unit/core/test_ww1_parity_fixtures.py` and `tests/unit/ww1_python_parity_test.gd`; wired into no WW1 runtime scene yet |
| Living two-sided battlefield rules + view-gated LOD runtime | `game/src/rules/battlefield_rules.gd`, `game/src/ui/battlefield_runtime.gd` | Pure deterministic seeded sector/hotspot simulation (4 sites + crossroads, 20 squads, 60 combatants) with capture/reinforce events, `step_subset` active-hotspot stepping, view/proximity-gated `active_hotspot_ids_for_view` (205 m proximity / 340 m frustum / 45 m release hysteresis); runtime actor LOD within 205 m (max 2 sectors/24 actors, 1 spawn/frame, lightweight combined soldier visual, far actor update/pose throttling), capped corpses/FX, host snapshot RPC; far/unseen hotspots sleep, clients apply snapshots only |

## Boundary Rules

- `core` is the source of truth for rules and depends only on itself/stdlib.
- `content` loads/validates data and depends only on stdlib.
- `platform_services` handles local I/O and logging; no core business rules.
- `net` models host authority and may depend on `core`, not on `app`/platform.
- `app` composes layers; `core` must never import `app`, `net`, or platform code.

If ownership or boundaries change, update this file and
`docs/ARCHITECTURE.md` in the same PR.
