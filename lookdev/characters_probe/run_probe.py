"""Build and run the Godot 4.8 Forward+ character look-dev probe in a temp project.

Copies the committed probe scene + generated GLBs into a scratch Godot project
outside the repo (so no .import/.uid/.godot files are written into the repo),
imports them (which produces VRAM-compressed .ctex textures) and renders the
standard screenshot set at 1920x1080 and 1600x900.

Usage:
  python lookdev/characters_probe/run_probe.py \
      --assets game/assets/ww1/characters \
      --godot C:/Users/Andrew/Documents/Godot_v4.8-stable_win64_console.exe \
      --shots C:/Users/Andrew/AppData/Local/Temp/opencode/lookdev-shots/characters/final_shots
"""
from __future__ import annotations

import argparse
import json
import os
import shutil
import subprocess
import sys
from pathlib import Path

PROBE_DIR = Path(__file__).resolve().parent


def sha_files(root: Path) -> dict:
    out = {}
    for p in sorted(root.glob("*.glb")):
        out[p.name] = p.stat().st_size
    return out


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--assets", default=str(PROBE_DIR.parents[1] / "game" / "assets" / "ww1" / "characters"))
    ap.add_argument("--godot", default=r"C:\Users\Andrew\Documents\Godot_v4.8-stable_win64_console.exe")
    ap.add_argument("--work", default=r"C:\Users\Andrew\AppData\Local\Temp\opencode\lookdev-shots\characters\probe_project")
    ap.add_argument("--shots", default=r"C:\Users\Andrew\AppData\Local\Temp\opencode\lookdev-shots\characters\final_shots")
    ap.add_argument("--slug", default="british_rifleman")
    ap.add_argument("--german-slug", default="german_rifleman")
    ap.add_argument("--kit-dir", default="", help="optional trench_kit asset root (GLBs+textures) for cohesion renders")
    ap.add_argument("--grips-only", action="store_true", help="only render the grip-pose hand checks (fast iteration)")
    args = ap.parse_args()
    assets = Path(args.assets).resolve()
    work = Path(args.work).resolve()
    shots = Path(args.shots).resolve()
    if work.exists():
        shutil.rmtree(work)
    (work / "assets").mkdir(parents=True, exist_ok=True)
    shots.mkdir(parents=True, exist_ok=True)
    for name in ("project.godot", "main.tscn", "main.gd", "mud_ground.gdshader"):
        shutil.copy2(PROBE_DIR / name, work / name)
    # shared world-space poser + grip pose presets for the grip-pose hand checks
    poser_src = PROBE_DIR.parent / "integrated_bay" / "soldier_poser.gd"
    if poser_src.is_file():
        shutil.copy2(poser_src, work / "soldier_poser.gd")
    grips_src = PROBE_DIR.parents[1] / "game" / "assets" / "ww1" / "characters" / "grip_poses.json"
    if grips_src.is_file():
        shutil.copy2(grips_src, work / "grip_poses.json")
    char_root = PROBE_DIR.parents[1] / "game" / "assets" / "ww1" / "characters"
    if (char_root / "grip_poses.json").is_file() and not grips_src.is_file():
        shutil.copy2(char_root / "grip_poses.json", work / "grip_poses.json")
    weapons_root = PROBE_DIR.parents[1] / "game" / "assets" / "ww1" / "weapons"
    for wid in ("smle_no1_mk3", "gewehr_98", "mills_no5"):
        wsrc = weapons_root / wid
        if not (wsrc / f"{wid}_lod0.glb").is_file():
            continue
        wdst = work / "weapons" / wid
        wdst.mkdir(parents=True, exist_ok=True)
        shutil.copy2(wsrc / f"{wid}_lod0.glb", wdst / f"{wid}_lod0.glb")
        if (wsrc / "textures").is_dir():
            (wdst / "textures").mkdir(parents=True, exist_ok=True)
            for tex in sorted((wsrc / "textures").glob(f"{wid}_lod0_*")):
                shutil.copy2(tex, wdst / "textures" / tex.name)
    for faction in ("british", "german"):
        fdir = assets / faction
        for glb in sorted(fdir.glob("*.glb")):
            shutil.copy2(glb, work / "assets" / glb.name)
    kit_dir = Path(args.kit_dir).resolve() if args.kit_dir else None
    if kit_dir and (kit_dir / "glb").is_dir():
        (work / "kit" / "glb").mkdir(parents=True, exist_ok=True)
        (work / "kit" / "textures").mkdir(parents=True, exist_ok=True)
        for mid in ("sandbag_parapet_4m", "sandbag_pile_a", "crate_ammo_a", "duckboard_2p4_a", "barrel_a"):
            src = kit_dir / "glb" / f"{mid}.glb"
            if src.is_file():
                shutil.copy2(src, work / "kit" / "glb" / src.name)
        tdir = kit_dir / "textures"
        if tdir.is_dir():
            for tex in sorted(tdir.glob("*.jpg")):
                shutil.copy2(tex, work / "kit" / "textures" / tex.name)
    print("probe assets:", sha_files(work / "assets"))
    r = subprocess.run([args.godot, "--headless", "--path", str(work), "--import"], capture_output=True, text=True)
    if r.returncode != 0:
        print(r.stdout[-2000:])
        print(r.stderr[-2000:])
        print("IMPORT_FAILED")
    # map imported .ctex files back to source GLB by the importer's filename prefix
    imported = work / ".godot" / "imported"
    ctex: dict = {}
    if imported.is_dir():
        for p in sorted(imported.glob("*.ctex")):
            name = p.name
            for glb in sorted((work / "assets").glob("*.glb")):
                stem = glb.stem
                if name.startswith(stem + "_"):
                    ctex.setdefault(stem, []).append({"file": name, "bytes": p.stat().st_size})
    env = os.environ.copy()
    godot_args = ["--path", str(work), "--", "--shots", str(shots), "--slug", args.slug, "--german-slug", args.german_slug]
    if args.grips_only:
        godot_args.append("--grips-only")
    proc = subprocess.run(
        [args.godot] + godot_args,
        capture_output=True, text=True, env=env, timeout=600,
    )
    tail = (proc.stdout or "")[-4000:]
    for line in tail.splitlines():
        if line.startswith(("PROBE_", "SCRIPT ERROR")):
            print(line)
    summary_path = shots / "probe_summary.json"
    summary = {"ctex_by_glb": ctex, "godot_exit": proc.returncode}
    results_path = shots / "probe_results.json"
    if results_path.is_file():
        summary["probe_results"] = json.loads(results_path.read_text(encoding="utf-8"))
    summary_path.write_text(json.dumps(summary, indent=2), encoding="utf-8")
    print("probe_summary:", summary_path)
    for stem in sorted(ctex):
        total = sum(x["bytes"] for x in ctex[stem])
        print(f"CTEX {stem}: {total} bytes ({total / (1024*1024):.2f} MiB) across {len(ctex[stem])} textures")
    check_script = PROBE_DIR / "check_shots.py"
    diag_rc = 0
    if check_script.is_file() and any(shots.glob("1920x1080_grip_*.png")):
        diag_out = shots / "diag_check.json"
        chk = subprocess.run(
            [sys.executable, str(check_script), "--shots", str(shots), "--json-out", str(diag_out)],
            capture_output=True, text=True,
        )
        diag_rc = chk.returncode
        if chk.returncode == 0:
            print(f"DIAG_CHECK PASS ({diag_out})")
        else:
            print("DIAG_CHECK FAIL")
            print((chk.stdout or "")[-2000:])
            print((chk.stderr or "")[-1000:])
    return 0 if (proc.returncode == 0 and diag_rc == 0) else 1


if __name__ == "__main__":
    raise SystemExit(main())
