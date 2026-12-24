## Summary

<!-- What changed and why? Link issue / ADR / design doc. -->

## Type of Change

- [ ] Bug fix (regression test included)
- [ ] Feature (unit/integration tests included)
- [ ] Tooling / CI / docs only
- [ ] Refactor (no behaviour change)

## Context References

- ADR / design doc:
- Invariant(s) affected (`docs/context/INVARIANTS.md`):
- Context docs updated:
  - [ ] `docs/context/CURRENT_STATE.md`
  - [ ] `docs/context/CHANGE_MAP.md`
  - [ ] `docs/ARCHITECTURE.md` / `STATE_OWNERSHIP.md` (if boundaries changed)

## Verification

- [ ] `python tools/dev.py verify` passes
- [ ] `python tools/dev.py test` passes
- [ ] `python tools/dev.py coverage` passes (branch coverage >= 95% on `game/src`; `fail_under` in `.coveragerc` was not lowered)
- [ ] Multiplayer harness passes (if session/net logic changed)
- [ ] No stub/placeholder production code, no Markdown in code/data files
- [ ] No Godot/third-party runtime dependency added to pure-Python core
- [ ] Documentation reflects real implemented status only

## Notes for Reviewers

<!-- Risks, follow-ups, or explicit non-goals. Partial work must state what is NOT implemented. -->
