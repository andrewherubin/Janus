"""Run the WW1 animation library probe in an isolated Godot 4.8 scratch project.

Copies the committed animation library/manifest, British/German LOD0/LOD1/LOD2
character GLBs and their textures, plus the probe scripts into a scratch
project outside the repository (no .godot/.import/.uid files are written into
the repo). Imports them, runs validation + AnimationTree + CPU measurement +
Forward+ renders at 1920x1080 and 1600x900, composes 2560x1440 contact sheets,
and writes probe_results.json / probe_summary.json under --shots.

Usage:
  python lookdev/anim_probe/run_probe.py \
      --godot "C:/Users/Andrew/Documents/Godot_v4.8-stable_win64_console.exe" \
      --shots C:/Users/Andrew/AppData/Local/Temp/opencode/lookdev-shots/anim_library/final_shots
"""

from __future__ import annotations

import argparse
import hashlib
import json
import os
import shutil
import struct
import subprocess
import sys
from pathlib import Path
from typing import Dict, List

PROBE_DIR = Path(__file__).resolve().parent
REPO_ROOT = PROBE_DIR.parents[1]


def sha256_file(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as handle:
        for chunk in iter(lambda: handle.read(1 << 20), b""):
            digest.update(chunk)
    return digest.hexdigest()


def png_size(path: Path) -> tuple[int, int]:
    data = path.read_bytes()[:24]
    if data[:8] != b"\x89PNG\r\n\x1a\n" or data[12:16] != b"IHDR":
        raise ValueError(f"{path} is not a PNG")
    return struct.unpack(">II", data[16:24])


def write_project_files(work: Path) -> None:
    for name in ("project.godot", "main.tscn", "main.gd", "mud_ground.gdshader"):
        shutil.copy2(PROBE_DIR / name, work / name)


def stage_assets(work: Path) -> None:
    assets = work / "assets"
    assets.mkdir(parents=True, exist_ok=True)
    chars = REPO_ROOT / "game" / "assets" / "ww1" / "characters"
    for faction in ("british", "german"):
        fdir = chars / faction
        for glb in sorted(fdir.glob("*.glb")):
            shutil.copy2(glb, assets / glb.name)
        tex_src = fdir / "textures"
        tex_dst = assets / "textures"
        tex_dst.mkdir(parents=True, exist_ok=True)
        for tex in sorted(tex_src.glob("*")):
            if tex.is_file():
                shutil.copy2(tex, tex_dst / tex.name)
    anim_root = REPO_ROOT / "game" / "assets" / "ww1" / "animations"
    anim_dir = work / "anim"
    anim_dir.mkdir(parents=True, exist_ok=True)
    for name in ("ww1_animation_library.res", "manifest.json", "PROVENANCE.md", "LICENSE.txt"):
        shutil.copy2(anim_root / name, anim_dir / name)


def make_sheet_jobs(shots_dir: Path, renders_dir: Path, sheets_dir: Path) -> List[dict]:
    def cell(shot: str, label: str) -> dict:
        return {"path": (renders_dir / f"{shot}.png").resolve().as_posix(), "label": label}

    jobs: List[dict] = []
    loco = [
        ("british_idle_unarmed_t000", "idle_unarmed @ 0.0 s"),
        ("british_idle_unarmed_t50", "idle_unarmed @ 50% (breathing)"),
        ("british_walk_fwd_25", "walk_fwd @ 25%"),
        ("british_walk_fwd_50", "walk_fwd @ 50%"),
        ("british_jog_fwd_25", "jog_fwd @ 25%"),
        ("british_jog_fwd_50", "jog_fwd @ 50%"),
        ("british_sprint_fwd_25", "sprint_fwd @ 25%"),
        ("british_crouch_idle_50", "crouch_idle @ 50%"),
        ("british_crouch_walk_fwd_50", "crouch_walk_fwd @ 50%"),
    ]
    jobs.append({
        "output": str(sheets_dir / "sheet_british_locomotion.png"),
        "title": "WW1 animation library - British locomotion snapshots",
        "subtitle": "Shared CC0 Quaternius UAL 1/2 Standard retargeted to 53-bone game_engine rig - 30 fps - in-place - Forward+ 1920x1080",
        "cols": 3,
        "cells": [cell(s, l) for s, l in loco],
    })
    actions = [
        ("british_walk_carry_fwd_50", "walk_carry_fwd @ 50%"),
        ("british_jump_start_launch", "jump_start @ 55%"),
        ("british_jump_air_50", "jump_air @ 50%"),
        ("british_jump_land_35", "jump_land @ 35%"),
        ("british_climb_up_1m_50", "climb_up_1m @ 50% (ledge vault base)"),
        ("british_idle_pistol_50", "idle_pistol @ 50%"),
        ("british_aim_pistol", "aim_pistol (one-handed, no rifle)"),
        ("british_shoot_pistol_20", "shoot_pistol @ 20%"),
        ("british_reload_pistol_50", "reload_pistol @ 50%"),
    ]
    jobs.append({
        "output": str(sheets_dir / "sheet_british_actions.png"),
        "title": "WW1 animation library - British traversal, pistol and combat snapshots",
        "subtitle": "Free UAL Standard has no two-handed rifle clips; pistol aim/shoot/reload are one-handed placeholders. Clips are weaponless/eventless.",
        "cols": 3,
        "cells": [cell(s, l) for s, l in actions],
    })
    reactions = [
        ("british_hit_chest_35", "hit_chest @ 35%"),
        ("british_hit_head_35", "hit_head @ 35%"),
        ("british_hit_knockback_35", "hit_knockback @ 35%"),
        ("british_death_front_55", "death_front @ 55%"),
        ("british_death_front_end", "death_front @ 100%"),
        ("british_melee_hook_35", "melee_hook @ 35%"),
        ("british_overhand_throw_22", "overhand_throw @ 22% (wind-up)"),
        ("british_interact_50", "interact @ 50%"),
        ("german_idle_unarmed_t000", "German idle_unarmed @ 0.0 s"),
    ]
    jobs.append({
        "output": str(sheets_dir / "sheet_british_reactions_german.png"),
        "title": "WW1 animation library - British reactions/melee/throw and German rig check",
        "subtitle": "Same committed library plays on British and German 53-bone rigs without editing character GLBs",
        "cols": 3,
        "cells": [cell(s, l) for s, l in reactions],
    })
    german = [
        ("german_idle_unarmed_t000", "German idle_unarmed @ 0.0 s"),
        ("german_walk_fwd_50", "German walk_fwd @ 50%"),
        ("german_jog_fwd_25", "German jog_fwd @ 25%"),
        ("german_crouch_idle_50", "German crouch_idle @ 50%"),
        ("german_aim_pistol", "German aim_pistol"),
        ("german_death_front_55", "German death_front @ 55%"),
        ("british_lod1_walk_fwd_50", "British LOD1 walk_fwd @ 50%"),
        ("british_lod1_aim_pistol", "British LOD1 aim_pistol"),
        ("german_lod1_walk_fwd_50", "German LOD1 walk_fwd @ 50%"),
    ]
    jobs.append({
        "output": str(sheets_dir / "sheet_german_lod1.png"),
        "title": "WW1 animation library - German LOD0 and LOD1 rig checks",
        "subtitle": "German 53-bone rig LOD0/LOD1 and British LOD1 share the same AnimationLibrary tracks",
        "cols": 3,
        "cells": [cell(s, l) for s, l in german],
    })
    return jobs


def docker_sheets(godot: str, work: Path, jobs: List[dict], timeout: int) -> List[dict]:
    (work / "sheets_job.json").write_text(json.dumps({"sheets": jobs}, indent=2) + "\n", encoding="utf-8")
    shutil.copy2(PROBE_DIR / "sheets.gd", work / "sheets.gd")
    proc = subprocess.run(
        [godot, "--path", str(work), "--resolution", "1280x720", "--windowed", "--position", "40,40",
         "--script", "res://sheets.gd"],
        capture_output=True, text=True, timeout=120,
    )
    lines = (proc.stdout + "\n" + proc.stderr).splitlines()
    out: List[dict] = []
    for job in jobs:
        path = Path(job["output"])
        if not path.is_file():
            for ln in lines[-30:]:
                print("  " + ln)
            raise RuntimeError(f"contact sheet missing: {path}")
        w, h = png_size(path)
        out.append({
            "file": path.name, "path": str(path), "w": w, "h": h,
            "bytes": path.stat().st_size, "sha256": sha256_file(path), "cells": len(job["cells"]),
        })
        print(f"SHEET {path.name} {w}x{h} {path.stat().st_size / 1e6:.2f} MB cells={len(job['cells'])}")
    if proc.returncode != 0:
        raise RuntimeError(f"sheets.gd exited {proc.returncode}")
    return out


def main(argv: List[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", default=r"C:\Users\Andrew\Documents\Godot_v4.8-stable_win64_console.exe")
    parser.add_argument("--shots", default=r"C:\Users\Andrew\AppData\Local\Temp\opencode\lookdev-shots\anim_library\final_shots")
    parser.add_argument("--work", default=r"C:\Users\Andrew\AppData\Local\Temp\opencode\lookdev-shots\anim_library\probe_project")
    parser.add_argument("--timeout", type=int, default=900)
    parser.add_argument("--render-res", default="both", choices=["both", "1920x1080", "1600x900"])
    parser.add_argument("--skip-render", action="store_true")
    args = parser.parse_args(argv)

    work = Path(args.work).resolve()
    shots = Path(args.shots).resolve()
    if work.exists():
        shutil.rmtree(work)
    shots.mkdir(parents=True, exist_ok=True)
    work.mkdir(parents=True, exist_ok=True)
    write_project_files(work)
    stage_assets(work)

    import_proc = subprocess.run(
        [args.godot, "--headless", "--path", str(work), "--import"],
        capture_output=True, text=True, timeout=args.timeout,
    )
    if import_proc.returncode != 0:
        # One retry for transient editor-import startup failures on busy machines.
        import_proc = subprocess.run(
            [args.godot, "--headless", "--path", str(work), "--import"],
            capture_output=True, text=True, timeout=args.timeout,
        )
    print("IMPORT", "ok" if import_proc.returncode == 0 else f"FAILED ({import_proc.returncode})", flush=True)
    if import_proc.returncode != 0:
        print((import_proc.stdout + "\n" + import_proc.stderr)[-3000:])
        return 1

    cmd = [args.godot, "--path", str(work), "--resolution", "1920x1080", "--windowed", "--position", "20,20", "--", "--shots", str(shots)]
    if args.skip_render:
        cmd.append("--skip-render")
    proc = subprocess.run(cmd, capture_output=True, text=True, timeout=args.timeout)
    stdout = proc.stdout or ""
    stderr = proc.stderr or ""
    all_lines = stdout.splitlines() + stderr.splitlines()
    for line in all_lines:
        if line.startswith(("PROBE_", "SCRIPT ERROR", "ERROR")):
            print(line)
    results_path = shots / "probe_results.json"
    results: dict = {}
    if results_path.is_file():
        results = json.loads(results_path.read_text(encoding="utf-8"))

    sheets: List[dict] = []
    if not args.skip_render and args.render_res == "both":
        sheets_dir = shots / "sheets"
        sheets_dir.mkdir(parents=True, exist_ok=True)
        jobs = make_sheet_jobs(shots, shots / "1920x1080", sheets_dir)
        try:
            sheets = docker_sheets(args.godot, work, jobs, args.timeout)
        except Exception as exc:
            print("ERROR contact sheets:", exc)
            results.setdefault("errors", []).append(f"contact sheets: {exc}")

    summary = {
        "godot_exit": proc.returncode,
        "probe_errors": results.get("errors", []),
        "library": results.get("library", {}),
        "rigs": results.get("rigs", {}),
        "animation_tree": results.get("animation_tree", {}),
        "perf": results.get("perf", {}),
        "sheets": sheets,
        "shots": {k: len(v) for k, v in results.get("shots", {}).items()},
        "results_json": str(results_path),
    }
    summary_path = shots / "probe_summary.json"
    summary_path.write_text(json.dumps(summary, indent=2) + "\n", encoding="utf-8")
    print("PROBE_SUMMARY", summary_path)
    ok = proc.returncode == 0 and not results.get("errors") and not (sheets and any(s["w"] != 2560 or s["h"] != 1440 for s in sheets))
    return 0 if ok else 1


if __name__ == "__main__":
    raise SystemExit(main())
