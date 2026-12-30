---
name: project-status
description: Where Janus implementation status lives and how to keep it truthful. Use when changing features, docs, roadmap claims, or PR summaries.
---

# Project Status / Truthfulness

Use when a task changes behaviour, scope, or public-facing claims.

## Source of truth
- `docs/context/CURRENT_STATE.md` - implemented vs planned (update when features/structure change).
- `docs/context/CHANGE_MAP.md` - what changed and where (update when features/structure change).
- `docs/KNOWN_ISSUES.md`, `docs/V1_BACKLOG.md`, `docs/V1_AUDIT.md` - gaps/backlog/audit (historical/planning; keep truthful).
- `docs/PLAYTEST.md`, `docs/RELEASE_NOTES.md`, `docs/RELEASE_CHECKLIST.md`, `README.md` - player/release-facing status.

## Rules
- Never describe a milestone/feature as complete without code and passing relevant tests/gates.
- Distinguish implemented+tested, partial, and not implemented. Name pending gates/manual QA.
- When install/play/update/public status or download-page visuals change, update `site/` artifacts and README links as relevant in the same PR; keep Pages/download claims truthful.
- For roadmap/phase work, align claims with `docs/design/PLAYTEST_ROADMAP.md` and `docs/design/MERCENARY_AND_SECTION_WORK.md`.
