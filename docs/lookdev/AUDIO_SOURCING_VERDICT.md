# Audio Sourcing Verdict: WW1 Period Firearms & Trench Foley (CC0)

**Status:** Research verdict (2026-12-30). No new external audio was committed;
all newly added one-shots are deterministically synthesised by
`tools/build_audio_assets.py` (stdlib only). This documents what could and could
not be legally sourced, and why synthesis was the fallback for the rest.

License policy applied (see `tools/ww1_audio/audio_spec.py` and
`docs/design/WW1_QUALITY_STANDARDS.md`): only `CC0-1.0` / Public Domain /
`Original-CC0`, or `CC-BY-4.0` with a committed attribution note. Never
CC-BY-NC/ND, unknown, or attribution-missing assets; never paid/account-gated
sources. Every external asset must carry a page-verified provenance record.

## What has trustworthy CC0 recordings (usable, with the ffmpeg pipeline)

- **SMLE / Lee-Enfield .303 shot + dry-fire:** Freesound CC0 — kyles IDs
  `450852`/`450854` ("gun lee enfield 303 rifle fire shot"), beerbelly38
  `362345` (lee-enfield dry fire), qubodup `238916` (rifle shot). The existing
  WW1 catalog already uses `450854` as its SMLE close-core base
  (`docs/lookdev/AUDIO_FOUNDATION.md`).
- **Incoming shell whistle (descending aerial scream):** sfxmint.com publishes a
  set of CC0-claimed artillery/projectile whistle WAVs (e.g. "Heavy Incoming
  Projectile Whistle", "Whistling Shell Artillery"). Note: sfxmint is a small
  single-author aggregator, not in this repo's established allowlist; its pages
  would still need per-asset license verification plus conversion/EBU-R128
  loudness normalisation (ffmpeg, dev-only) before any commit.
- **Grenade pin / spoon release:** sfxmint.com "Spoon Release Grenade Pin" (CC0);
  Freesound CGEffex `93837` "Grenade pin pull" and ljudman `33245` grenade —
  candidates but the second and third require page-level CC0 verification.
- **Generic machine-gun burst:** qubodup `482122` "Clean Machine Gun Burst"
  (US military public-domain source), plus CC0 pistol/rifle bases already in the
  catalog.

## What does NOT have committable CC0 recordings

- **Gewehr 98 / Mauser 98, MG 08, Vickers, Lewis gun, Chauchat (CSRG) model-specific**
  fire or mechanical recordings were not found under any verifiable CC0/PD
  license. Community threads confirm these are absent from the major free
  libraries ("can't find MAUSER MG08 / G98 / CHAUCHAT ..."). Non-CC0 commercial
  libraries (asoundeffect, Zapsplat, Pixabay, SoundBible) and BBC RemArc are
  excluded by policy.
- **Mills No.5 / Stielhandgranate fuse + pin foley** and **gas-mask/alarm** foley
  have no page-verified CC0 source found in this pass.

## What was synthesised instead (this pass, deterministic stdlib)

Added to `tools/build_audio_assets.py` -> `game/assets/audio/` and registered in
`AudioRules.ALL_SOUNDS`:

| Sound | Why synthesised |
|---|---|
| `event_shell_whistle_1/2` | Descending Doppler scream; no page-verified CC0 source was committed (sfxmint integration deferred to the ffmpeg pipeline). |
| `grenade_pin`, `grenade_fuse` | Ring scrape + detent click + spoon ping, and a spark/hiss; no verified CC0 pin foley committed. |
| `bolt_cycle_2/3` | Round-robin variety for the existing synthesized bolt cycle. |
| `footstep_duckboard_1/2/3` | Hollow-timber trench steps (surface variety without recorded foley). |
| `weapon_mg_burst` | Short automatic burst for sustained MG fire. |

Also improved in the same generator: layered gunshot synthesis (biquad crack/
body/thump/tail replacing the single-pole + swept-sine boom) and equal-power loop
crossfades. All output is tool-owned, no external license or attribution risk.

## Recommended next steps (requires the owning agents / ffmpeg pipeline)

1. If real recorded CC0 is wanted for the WW1 runtime: page-verify and run the
   existing sfxmint/Freesound candidates through `tools/ww1_audio/build_audio.py`
   (ffmpeg EBU-R128 normalisation) and add them to `ww1_audio_manifest.json` +
   `sources.json` with provenance. The validator's loudness/true-peak/synthetic-tone
   gate must pass.
2. Keep the synthesized one-shots as placeholders until then; they carry no license
   risk and remain deterministic/reproducible.
