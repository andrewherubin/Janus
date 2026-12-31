# Janus Release Checklist (Local-Only, No Paid Services)

**Last updated:** 2026-12-30
**Current build:** latest auto-published release (version derived from git tags;
no `VERSION` file is tracked in the repository)
**Related docs:** `docs/PLAYTEST.md`, `docs/KNOWN_ISSUES.md`,
`docs/RELEASE_NOTES.md`, `docs/context/COMMANDS.md`,
`docs/context/NET_SMOKE.md`.

This checklist is for cutting a playtest/release build. It assumes no
external services, secrets, cloud storage, or telemetry. Steps marked
**manual** cannot be fully automated in CI and must be recorded in the PR or
release notes before calling a build shipped.

## 1. Scope, truth, and version

- [ ] No release version is specified in project files: do not add a tracked
      `VERSION` file. The `release` job derives the next
      `<base>-playtest.<N>` version from existing git tags
      (`tools/release_version.py --next`) on every merge to `main`, injects a
      generated `VERSION` into the release package
      (`tools/build_release.py --version <version>`), and publishes
      `v<version>` without committing back to `main`. Use the `workflow_dispatch`
      `base_version` input only when intentionally seeding a new base version.
- [ ] `docs/context/CURRENT_STATE.md`, `docs/context/CHANGE_MAP.md`,
      `docs/V1_BACKLOG.md`, `docs/KNOWN_ISSUES.md`, `README.md`,
      `docs/PLAYTEST.md`, `docs/RELEASE_NOTES.md`, and `site/index.html`
      describe the shipped build truthfully (no unimplemented feature claimed).
- [ ] Docs/site do not hardcode a stale build version and point at the latest
      GitHub Release; the repository has no tracked `VERSION` (automated guard
      test: `game/tests/unit/tools/test_release_docs.py`).
- [ ] Known manual QA gaps are explicitly listed (2-PC LAN, reference GPU
      perf, listening QA, clean-PC install/update).

## 2. Static and automated gates

Run from the repository root (all must exit 0):

```bash
python tools/dev.py verify
python tools/dev.py coverage
python game/tests/harness/test_multiplayer.py
python tools/playtest_check.py release --out-dir dist
python tools/playtest_check.py release --out-dir dist --verify
```

`coverage` runs the full pytest unit/integration suite once under the >=95%
branch gate (parallel file shards by default); no separate `dev.py test` pass
is required before release. Use `python tools/dev.py quick --changed` for
scoped iteration during development (see `docs/design/TEST_LOOP_SPEEDUP.md`).

With Godot 4.8 (`GODOT_BIN` or `--godot`):

```bash
python tools/dev.py godot-test
python tools/dev.py net-smoke --auto
python tools/dev.py net-smoke --auto --mode mission
```

Or run everything local through:

```bash
python tools/playtest_check.py checks --godot "<path-to-Godot-4.8>"
```

- [ ] All gates above pass (`ci-required` includes static, coverage (full
      Python tests + >=95% branch), multiplayer harness, the consolidated
      `godot` job (GDScript tests + ENet lobby/mission smokes), and the
      Windows scripts/release job).
- [ ] `python tools/playtest_check.py save --save-dir <test-copy> --json`
      reports a healthy save/backup state on your QA profile copy.

## 3. Scripts, installer, and update pipeline

- [ ] `update.ps1`, `launch.ps1`, and `install.ps1` parse cleanly in
      PowerShell (`[System.Management.Automation.Language.Parser]::ParseFile`
      or the Windows CI job).
- [ ] `tools/installer/Installer.cs` compiles and `site/Janus-Setup.exe` is
      rebuilt from it with the Janus icon whenever installer source changes:

```powershell
C:\Windows\Microsoft.NET\Framework64\v4.0.30319\csc.exe /nologo /target:exe `
  /r:System.IO.Compression.dll /r:System.IO.Compression.FileSystem.dll `
  /out:site\Janus-Setup.exe /win32icon:game\assets\janus.ico `
  tools\installer\Installer.cs
```

- [ ] `game/tests/unit/tools/test_updater_scripts.py` passes, including the
      Windows PowerShell fixture smoke covering verified release apply,
      tamper rejection, rollback, and main-archive fallback.
- [ ] Hidden-launch marker smoke documented/verified (no visible console):

```powershell
$marker = Join-Path $env:TEMP "janus-hidden-marker.txt"
Remove-Item $marker -ErrorAction SilentlyContinue
wscript.exe //B //Nologo launch-hidden.vbs cmd.exe /c "echo hidden > `"$marker`""
Start-Sleep -Milliseconds 800
Get-Content $marker
```

  (The marker file should contain `hidden`. `launch-hidden.vbs` stays ASCII
  and uses `shell.Run command, 0, False`.)

## 4. Versioned release artifacts

`tools/build_release.py` builds deterministic, offline artifacts using
stdlib only:

- `dist/Janus-<version>.zip` - tracked files, fixed timestamps/permissions,
  deflate level 9, generated artifacts excluded.
- `dist/Janus-<version>.json` - schema v1 manifest with source commit/dirty
  state, per-file size/SHA-256 list, package size/SHA-256.
- `dist/SHA256SUMS.txt` - LF-only checksums covering package + manifest.

- [ ] Build + verify both exit 0; manifest `source_state` is `clean` for a
      real release cut (build from committed tree; commit the build inputs).
- [ ] The `release` job derives the next playtest version from existing git
      tags (`tools/release_version.py --next`) on each merge to `main`, builds
      with a generated `VERSION` injected via `--version`, and publishes a fresh
      `v<version>` tag without committing back to `main`. Main-branch workflow
      runs are queued rather than cancelled so every merge completes its
      release. It skips publishing with a notice if a concurrent merge already
      published the tag (it never overwrites a prior release). Transient GitHub API errors (e.g. an
      intermittent HTTP 500 while publishing) are retried with backoff before
      the job fails.
- [ ] `dist/` artifacts are **not committed** (gitignored); publish them as
      GitHub Release assets for tag `v<version>` (filename prefix `Janus-<version>`)
      if using the verified auto-update path, or explicitly note that only the
      main-archive fallback is currently published.
- [ ] Confirm installer/updater behavior for the release:
      - `Installer.cs` / `update.ps1` resolve the latest release tag from
        `https://api.github.com/repos/andrewherubin/Janus/releases/latest` and
        prefer
        `https://github.com/andrewherubin/Janus/releases/download/v<version>/Janus-<version>.zip`
        + `Janus-<version>.json` + `SHA256SUMS.txt`, verify hashes/manifest,
        back up overwritten files, and roll back on failure;
      - no `git reset --hard` anywhere in the update path;
      - if no release asset exists, fallback is clearly reported as
        unverified main archive (or git `pull --ff-only` for clean git
        installs).
- [ ] **Manual:** publish/copy artifacts + `site/` to the Pages/download
      target, verify download links, checksums, and that the Pages page shows
      current version/known issues.

## 5. Manual QA sign-off (record evidence in PR/release notes)

Execute the checklists in `docs/PLAYTEST.md`:

- [ ] **Manual:** clean Windows install via `site/Janus-Setup.exe` (also path
      with spaces/non-ASCII): install, Godot 4.8 setup, desktop shortcut,
      first-run import, launch with no console.
- [ ] **Manual:** boot updater check/apply/relaunch against a real installed
      copy (verified release asset path and fallback path); save/roster
      survives; rollback/error path leaves install usable.
- [ ] **Manual:** 2-PC LAN checklist in `docs/context/NET_SMOKE.md` (host,
      join, lock-in, start, mission sync, disconnect, host loss, version
      mismatch, late join rejection); update sign-off table in that file.
- [ ] **Manual:** reference-GPU performance/visual review (1080p, four
      sectors/weather presets, peak ambient battle, interiors, startup/load
      timing) per ADR-0003 targets; record hardware and results.
- [ ] **Manual:** mouse/focus/input feel, pause/briefing/results transitions,
      HUD readability at 1280x720/1600x900/1920x1080.
- [ ] **Manual:** save persistence + corrupt-save recovery using
      `tools/playtest_check.py save`; confirm no network/telemetry activity.
- [ ] **Manual (synthetic audio pass present; sign-off pending):** listening
      QA pass for SFX, ambience, music, `RADIO: ...` subtitle cues,
      spatialization, mix/clipping, pause/focus ducking and volume/mute
      persistence (see `docs/design/AUDIO.md`).
- [ ] **Manual:** accessibility/contrast/keyboard focus; list any unimplemented
      options as known gaps (not regressions).

## 6. Final release decision

- [ ] No P0 blockers open/unacknowledged; all known limitations documented in
      `docs/KNOWN_ISSUES.md` and `docs/RELEASE_NOTES.md`.
- [ ] Required CI check `ci-required` is green on the release commit.
- [ ] Branch protection respected; no bypassed checks, no secrets/deps added.
- [ ] If any item above is incomplete, ship as an **early playtest** with the
      gap explicitly stated (current status) rather than claiming V1
      completion.
