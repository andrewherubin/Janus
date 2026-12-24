# Janus
> Co-op Historical Mercenary Shooter in Godot 4.8

A first-person cooperative PvE historical mercenary shooter supporting 1–6 players, persistent rosters, four classes, randomized contracts with risk/reward extraction, and permadeath across three periods: Ancient Mediterranean, Medieval, and WWII.

Peer-hosted multiplayer over ENet with direct IP/LAN connectivity. Local saves only. **Zero recurring operating cost.**

## Quick Start

```bash
# Prerequisites (see docs/context/COMMANDS.md)
python --version  # Python 3.13+ required
godot --version   # Godot 4.8-stable

# Install dependencies
python -m venv .venv
.venv\Scripts\activate
pip install -r tools\requirements.txt

# Run static checks and tests locally
python tools\dev.py verify
```

## Project Structure

See `ARCHITECTURE.md` for the complete structure. Briefly:

- `game/` — Godot project root (4.8)
- `game/src/` — Pure deterministic core logic (no Godot dependencies)
- `game/src/app/` — Orchestration, screen state machine
- `game/src/core/` — Rules engine: roster, contracts, missions, combat
- `game/src/content/` — Data loaders + JSON Schemas
- `game/src/platform/` — Save system, flags, logging
- `game/src/net/` — ENet multiplayer transport
- `game/src/ui/` — Screen/view implementations
- `game/data/` — Content JSON files (eras, weapons, factions, etc.)
- `game/schemas/` — JSON Schema definitions
- `game/tests/` — Unit, integration, regression tests
- `docs/` — Design docs, ADRs, runbooks, context for agents
- `tools/` — Python helpers, CI checks, dev CLI
- `.github/workflows/` — GitHub Actions CI

## Phase 0 (Current)

This is the first PR. We are executing **Phase 0** as defined in the project plan:

- Bootstrap repo with protected main branch and basic workflows
- Verify gdUnit4 v7.0.0 + coverage tooling on Godot 4.8 (ADR-0002)
- Validate gdtoolkit 4.8.0 lint/format checks
- Prototype JSON content schema validator
- Smoke test ENet two-process handshake

## Next Steps

1. Ensure local build: `python tools\dev.py verify` passes
2. Create the first commit with bootstrap files
3. Push to main and trigger CI
4. Implement M1 foundations (logging, save store, content loader)

## Open Questions (D1–D7 from the plan)

See `docs/context/COMMANDS.md` for decisions required before execution:

- **D1:** Working title / repo name → ✅ Janus
- **D2:** GitHub owner → andrewherubin
- **D3:** Visibility → Public
- **D4:** Local directory → D:\Users\Andrew\Documents\Janus
- **D5:** License → MIT
- **D6:** BftA reference only → Yes (no code reuse)
- **D7:** Initial scope → Phase 0 + M0 + M1

## Contributing

This is a solo-dev project. All contributions must:

- Reference the relevant ADR/OQ/INV in the PR description
- Include tests for new behavior or bug fixes
- Update `CURRENT_STATE.md` if structure changes
- Pass `python tools\dev.py verify` locally before submitting

## Code of Conduct

Be respectful, write clear code and tests, and respect the $0 recurring cost constraint.

---

*Generated from project plan at `C:\Users\Andrew\.opencode\plan\game-project-plan.md`*
