"""WW1 P0 audio catalog recipe (events, variants, filters, loudness classes)."""

from __future__ import annotations

from typing import TYPE_CHECKING, Any, Dict, List, Optional

if TYPE_CHECKING:
    from build_audio import Builder

SEG_SHOT = {
    "threshold_db": -40.0,
    "min_s": 0.07,
    "max_s": 3.4,
    "pre_s": 0.01,
    "post_s": 0.08,
    "min_gap_s": 0.12,
    "relative": 0.07,
    "merge_gap_s": 0.12,
}
SEG_STEP = {
    "threshold_db": -40.0,
    "min_s": 0.1,
    "max_s": 1.2,
    "pre_s": 0.015,
    "post_s": 0.08,
    "min_gap_s": 0.08,
    "relative": 0.08,
    "merge_gap_s": 0.05,
}
SEG_LONG = {
    "threshold_db": -40.0,
    "min_s": 0.12,
    "max_s": 3.8,
    "pre_s": 0.015,
    "post_s": 0.12,
    "min_gap_s": 0.15,
    "relative": 0.06,
    "merge_gap_s": 0.15,
}
SEG_GEAR = {
    "threshold_db": -43.0,
    "min_s": 0.08,
    "max_s": 1.0,
    "pre_s": 0.012,
    "post_s": 0.06,
    "min_gap_s": 0.08,
    "relative": 0.08,
    "merge_gap_s": 0.05,
}
SEG_SPARSE = {
    "threshold_db": -45.0,
    "min_s": 0.06,
    "max_s": 1.6,
    "pre_s": 0.012,
    "post_s": 0.08,
    "min_gap_s": 0.1,
    "relative": 0.1,
    "merge_gap_s": 0.08,
}


def _seg(
    out: str,
    source: str,
    index: int = 0,
    filters: Optional[List[str]] = None,
    params: Optional[Dict[str, Any]] = None,
    select: str = "time",
    trim_silence_db: Optional[float] = None,
    layer_role: str = "processed-recorded",
) -> Dict[str, Any]:
    extract: Dict[str, Any] = {
        "mode": "segments",
        "index": index,
        "select": select,
        "params": params or SEG_SHOT,
    }
    if trim_silence_db is not None:
        extract["trim_silence_db"] = trim_silence_db
    return {
        "out": out,
        "source": source,
        "extract": extract,
        "filters": filters or [],
        "layer_role": layer_role,
    }


def _window(
    out: str,
    source: str,
    start: float = 0.0,
    end: Optional[float] = None,
    filters: Optional[List[str]] = None,
    trim_silence_db: Optional[float] = -50.0,
    layer_role: str = "processed-recorded",
) -> Dict[str, Any]:
    extract: Dict[str, Any] = {"mode": "window", "start": start}
    if end is not None:
        extract["end"] = end
    if trim_silence_db is not None:
        extract["trim_silence_db"] = trim_silence_db
    return {
        "out": out,
        "source": source,
        "extract": extract,
        "filters": filters or [],
        "layer_role": layer_role,
    }


def build_catalog(b: Builder) -> None:
    # ------------------------------------------------------------------
    # Bolt rifles: SMLE + Gewehr 98 (recorded CC0 .30-cal bases + processing)
    # ------------------------------------------------------------------
    smle_shot_sources = [
        ("fs_450854_lee_enfield_shot", 0, 3.4, None),
        ("fs_710084_rifle_gunshot_one", 5.0, None, None),
        ("fs_411567_centerfire_rifle_01", 0, 3.0, None),
        ("fs_483536_centerfire_rifle_02", 0, None, None),
        ("fs_512942_single_gunshot", 0, None, None),
        ("fs_410442_enfield_rifle", 0, 3.2, None),
    ]
    smle_close: List[Dict[str, Any]] = []
    for i, (source, start, end, _f) in enumerate(smle_shot_sources, start=1):
        if source == "fs_450854_lee_enfield_shot":
            smle_close.append(
                _window(
                    f"weapons/smle/smle_fire_close_{i:02d}.wav",
                    source,
                    0.0,
                    end,
                    ["highpass=f=35"],
                )
            )
        elif source == "fs_710084_rifle_gunshot_one":
            smle_close.append(
                _window(
                    f"weapons/smle/smle_fire_close_{i:02d}.wav",
                    source,
                    0.0,
                    end,
                    ["highpass=f=35"],
                )
            )
        else:
            smle_close.append(
                _window(
                    f"weapons/smle/smle_fire_close_{i:02d}.wav",
                    source,
                    0.0,
                    end,
                    ["highpass=f=35", "equalizer=f=3200:t=q:w=1.1:g=1.5"],
                )
            )
    b.add_one_shot_event(
        "weapon.smle.fire.close",
        "weapon_rifle",
        "weapon_close",
        "SFX.Weapons",
        "close_core",
        smle_close,
        priority_score=85.0,
        max_distance_m=700.0,
        unit_size_m=7.0,
        occlusion_policy="raycast",
        concurrency_cap=6,
        random_pitch_pct=1.5,
        random_volume_db=1.0,
        notes="SMLE No.1 MkIII close core; recorded .303 Lee-Enfield base plus CC0 bolt-rifle bases; manual QA pending.",
    )
    b.add_one_shot_event(
        "weapon.smle.fire.mid",
        "weapon_rifle",
        "weapon_close",
        "SFX.Weapons",
        "mid_core",
        [
            _window(
                f"weapons/smle/smle_fire_mid_{i:02d}.wav",
                source,
                0.0,
                2.4,
                ["highpass=f=45", "lowpass=f=3800"],
            )
            for i, source in enumerate(
                ["fs_450854_lee_enfield_shot", "fs_710084_rifle_gunshot_one", "fs_411567_centerfire_rifle_01"],
                start=1,
            )
        ],
        priority_score=70.0,
        max_distance_m=450.0,
        unit_size_m=10.0,
        occlusion_policy="raycast",
        concurrency_cap=6,
        random_pitch_pct=1.5,
        random_volume_db=1.0,
        notes="Mid-distance layer (>35-150 m) from the same recorded bases low-passed.",
    )
    b.add_one_shot_event(
        "weapon.smle.fire.far",
        "weapon_rifle",
        "weapon_far",
        "SFX.DistantBattle",
        "far_boom",
        [
            _window(
                f"weapons/smle/smle_fire_far_{i:02d}.wav",
                source,
                0.0,
                2.2,
                ["highpass=f=45", "lowpass=f=1900", "aecho=0.8:0.75:120|260:0.18|0.08"],
            )
            for i, source in enumerate(
                ["fs_450854_lee_enfield_shot", "fs_411567_centerfire_rifle_01", "fs_483536_centerfire_rifle_02"],
                start=1,
            )
        ],
        priority_score=35.0,
        max_distance_m=1800.0,
        unit_size_m=18.0,
        occlusion_policy="raycast",
        concurrency_cap=4,
        random_pitch_pct=1.5,
        random_volume_db=1.5,
        notes="Far layer (150-800+ m): recorded shot low-passed with short diffusion delay; not a separate field recording.",
    )
    b.add_one_shot_event(
        "weapon.smle.fire.tail",
        "weapon_rifle",
        "weapon_tail",
        "SFX.Weapons",
        "tail",
        [
            _window(
                f"weapons/smle/smle_fire_tail_{i:02d}.wav",
                source,
                0.0,
                3.5,
                ["highpass=f=60", "lowpass=f=2600", "aecho=0.8:0.88:220|470:0.3|0.16"],
            )
            for i, source in enumerate(
                ["fs_450854_lee_enfield_shot", "fs_710084_rifle_gunshot_one"],
                start=1,
            )
        ],
        priority_score=30.0,
        max_distance_m=0.0,
        occlusion_policy="none",
        concurrency_cap=4,
        random_pitch_pct=0.0,
        random_volume_db=1.0,
        notes="Outdoor reflection/rolling tail layer derived from recorded shot decay.",
    )
    b.add_one_shot_event(
        "weapon.smle.bolt.cycle",
        "mechanical_foley",
        "mechanical_foley",
        "SFX.Foley",
        "mechanical",
        [
            _seg(
                f"weapons/smle/smle_bolt_cycle_{i:02d}.wav",
                "fs_370345_mosin_bolt_cycle",
                i,
                ["highpass=f=70"],
                SEG_STEP,
            )
            for i in range(4)
        ],
        priority_score=60.0,
        max_distance_m=40.0,
        unit_size_m=1.8,
        occlusion_policy="raycast",
        concurrency_cap=2,
        random_pitch_pct=2.0,
        random_volume_db=1.0,
        notes="Bolt manipulation phases from a recorded CC0 bolt-action cycle; timing owned by pure rules.",
    )
    b.add_one_shot_event(
        "weapon.smle.clip.insert",
        "mechanical_foley",
        "mechanical_foley",
        "SFX.Foley",
        "clip",
        [
            _seg(
                f"weapons/smle/smle_clip_insert_{i:02d}.wav",
                "fs_508747_bolt_rifle_reload",
                i,
                ["highpass=f=70"],
                SEG_STEP,
            )
            for i in range(3)
        ],
        priority_score=55.0,
        max_distance_m=30.0,
        unit_size_m=1.7,
        occlusion_policy="raycast",
        concurrency_cap=2,
        random_pitch_pct=2.0,
        random_volume_db=1.0,
        notes="Charger/stripper clip foley derived from recorded bolt-rifle reload; not an authentic SMLE clip recording.",
    )
    b.add_one_shot_event(
        "weapon.smle.dry_fire",
        "mechanical_foley",
        "mechanical_foley",
        "SFX.Foley",
        "dry_fire",
        [
            _window("weapons/smle/smle_dry_fire_01.wav", "fs_107795_gunfiddle", 0.0, None, ["highpass=f=90"]),
            _seg(
                "weapons/smle/smle_dry_fire_02.wav",
                "fs_370345_mosin_bolt_cycle",
                4,
                ["highpass=f=90"],
                SEG_STEP,
            ),
        ],
        priority_score=50.0,
        max_distance_m=25.0,
        unit_size_m=1.6,
        occlusion_policy="raycast",
        concurrency_cap=2,
        random_pitch_pct=1.5,
        random_volume_db=1.0,
        notes="Dry-fire click from recorded gun foley.",
    )

    gew_deep = [
        "highpass=f=35",
        "equalizer=f=110:t=q:w=0.9:g=3.0",
        "equalizer=f=3400:t=q:w=1.1:g=-2.0",
    ]
    gew_close = [
        _window(
            f"weapons/gew98/gew98_fire_close_{i:02d}.wav",
            source,
            0.0,
            end,
            gew_deep,
        )
        for i, (source, end) in enumerate(
            [
                ("fs_411567_centerfire_rifle_01", 3.0),
                ("fs_483536_centerfire_rifle_02", None),
                ("fs_433858_rifle_shot_01", None),
                ("fs_484036_rifle_shot_02", None),
                ("fs_569847_gun_shot_1", None),
                ("fs_710084_rifle_gunshot_one", 3.2),
            ],
            start=1,
        )
    ]
    b.add_one_shot_event(
        "weapon.gew98.fire.close",
        "weapon_rifle",
        "weapon_close",
        "SFX.Weapons",
        "close_core",
        gew_close,
        priority_score=85.0,
        max_distance_m=700.0,
        unit_size_m=7.0,
        occlusion_policy="raycast",
        concurrency_cap=6,
        random_pitch_pct=1.5,
        random_volume_db=1.0,
        notes="Gewehr 98 close core; deeper recorded CC0 bolt-rifle bases shaped with low-mid EQ, no authentic Gew98 recording.",
    )
    b.add_one_shot_event(
        "weapon.gew98.fire.mid",
        "weapon_rifle",
        "weapon_close",
        "SFX.Weapons",
        "mid_core",
        [
            _window(
                f"weapons/gew98/gew98_fire_mid_{i:02d}.wav",
                source,
                0.0,
                2.4,
                gew_deep + ["lowpass=f=3400"],
            )
            for i, source in enumerate(
                ["fs_483536_centerfire_rifle_02", "fs_484036_rifle_shot_02", "fs_569847_gun_shot_1"],
                start=1,
            )
        ],
        priority_score=70.0,
        max_distance_m=450.0,
        unit_size_m=10.0,
        occlusion_policy="raycast",
        concurrency_cap=6,
        random_pitch_pct=1.5,
        random_volume_db=1.0,
        notes="Gewehr 98 mid-distance layer from shaped recorded bases.",
    )
    b.add_one_shot_event(
        "weapon.gew98.fire.far",
        "weapon_rifle",
        "weapon_far",
        "SFX.DistantBattle",
        "far_boom",
        [
            _window(
                f"weapons/gew98/gew98_fire_far_{i:02d}.wav",
                source,
                0.0,
                2.3,
                ["highpass=f=40", "lowpass=f=1600", "equalizer=f=120:t=q:w=0.9:g=2.0", "aecho=0.8:0.75:130|280:0.2|0.1"],
            )
            for i, source in enumerate(
                ["fs_433858_rifle_shot_01", "fs_569847_gun_shot_1", "fs_483536_centerfire_rifle_02"],
                start=1,
            )
        ],
        priority_score=35.0,
        max_distance_m=1800.0,
        unit_size_m=18.0,
        occlusion_policy="raycast",
        concurrency_cap=4,
        random_pitch_pct=1.5,
        random_volume_db=1.5,
        notes="Gewehr 98 far layer: processed recorded base, darker low-mid identity.",
    )
    b.add_one_shot_event(
        "weapon.gew98.fire.tail",
        "weapon_rifle",
        "weapon_tail",
        "SFX.Weapons",
        "tail",
        [
            _window(
                f"weapons/gew98/gew98_fire_tail_{i:02d}.wav",
                source,
                0.0,
                3.5,
                ["highpass=f=55", "lowpass=f=2300", "aecho=0.8:0.88:240|500:0.32|0.18"],
            )
            for i, source in enumerate(
                ["fs_483536_centerfire_rifle_02", "fs_569847_gun_shot_1"],
                start=1,
            )
        ],
        priority_score=30.0,
        max_distance_m=0.0,
        occlusion_policy="none",
        concurrency_cap=4,
        random_pitch_pct=0.0,
        random_volume_db=1.0,
        notes="Gewehr 98 outdoor tail layer derived from recorded shot decay.",
    )
    b.add_one_shot_event(
        "weapon.gew98.bolt.cycle",
        "mechanical_foley",
        "mechanical_foley",
        "SFX.Foley",
        "mechanical",
        [
            _seg(
                f"weapons/gew98/gew98_bolt_cycle_{i:02d}.wav",
                "fs_347360_gun_bolt",
                i,
                ["highpass=f=65", "equalizer=f=180:t=q:w=1.0:g=2.0"],
                SEG_STEP,
            )
            for i in range(4)
        ],
        priority_score=60.0,
        max_distance_m=40.0,
        unit_size_m=1.8,
        occlusion_policy="raycast",
        concurrency_cap=2,
        random_pitch_pct=2.0,
        random_volume_db=1.0,
        notes="Gewehr 98 bolt-cycle foley from recorded CC0 gun-bolt handling; identity shaped via EQ.",
    )
    b.add_one_shot_event(
        "weapon.gew98.clip.insert",
        "mechanical_foley",
        "mechanical_foley",
        "SFX.Foley",
        "clip",
        [
            _seg(
                f"weapons/gew98/gew98_clip_insert_{i:02d}.wav",
                "fs_508747_bolt_rifle_reload",
                i + 4,
                ["highpass=f=65", "equalizer=f=400:t=q:w=1.0:g=-1.5"],
                SEG_STEP,
            )
            for i in range(3)
        ],
        priority_score=55.0,
        max_distance_m=30.0,
        unit_size_m=1.7,
        occlusion_policy="raycast",
        concurrency_cap=2,
        random_pitch_pct=2.0,
        random_volume_db=1.0,
        notes="Stripper-clip foley derived from recorded bolt-rifle reload; not a Gew98-specific recording.",
    )
    b.add_one_shot_event(
        "weapon.gew98.dry_fire",
        "mechanical_foley",
        "mechanical_foley",
        "SFX.Foley",
        "dry_fire",
        [
            _seg(
                "weapons/gew98/gew98_dry_fire_01.wav",
                "fs_347360_gun_bolt",
                4,
                ["highpass=f=80"],
                SEG_STEP,
            ),
            _window(
                "weapons/gew98/gew98_dry_fire_02.wav",
                "fs_107795_gunfiddle",
                0.0,
                None,
                ["highpass=f=80", "equalizer=f=180:t=q:w=1.0:g=2.0"],
            ),
        ],
        priority_score=50.0,
        max_distance_m=25.0,
        unit_size_m=1.6,
        occlusion_policy="raycast",
        concurrency_cap=2,
        random_pitch_pct=1.5,
        random_volume_db=1.0,
        notes="Dry-fire/bolt click from recorded gun handling.",
    )

    # ------------------------------------------------------------------
    # Pistol (Webley/Luger class shared base)
    # ------------------------------------------------------------------
    pistol_close = [
        _window("weapons/pistol/pistol_fire_close_01.wav", "fs_163456_pistol_shot", 0.0, None, ["highpass=f=40"]),
        _window("weapons/pistol/pistol_fire_close_02.wav", "fs_668348_handgun_one_shot", 0.0, None, ["highpass=f=40"]),
    ]
    for i in range(4):
        pistol_close.append(
            _seg(
                f"weapons/pistol/pistol_fire_close_{i + 3:02d}.wav",
                "fs_541818_revolver_shots",
                i,
                ["highpass=f=40"],
                SEG_SHOT,
            )
        )
    b.add_one_shot_event(
        "weapon.pistol.fire.close",
        "weapon_pistol",
        "weapon_close",
        "SFX.Weapons",
        "close_core",
        pistol_close,
        priority_score=85.0,
        max_distance_m=400.0,
        unit_size_m=4.0,
        occlusion_policy="raycast",
        concurrency_cap=6,
        random_pitch_pct=1.5,
        random_volume_db=1.0,
        notes="Pistol/revolver close core (Webley Mk VI / Luger P08 shared base); recorded CC0 pistol/revolver shots.",
    )
    b.add_one_shot_event(
        "weapon.pistol.fire.far",
        "weapon_pistol",
        "weapon_far",
        "SFX.DistantBattle",
        "far_boom",
        [
            _window(
                f"weapons/pistol/pistol_fire_far_{i:02d}.wav",
                source,
                0.0,
                1.8,
                ["highpass=f=50", "lowpass=f=2000", "aecho=0.8:0.75:110|240:0.18|0.08"],
            )
            for i, source in enumerate(
                ["fs_163456_pistol_shot", "fs_668348_handgun_one_shot"],
                start=1,
            )
        ],
        priority_score=35.0,
        max_distance_m=1000.0,
        unit_size_m=10.0,
        occlusion_policy="raycast",
        concurrency_cap=4,
        random_pitch_pct=1.5,
        random_volume_db=1.5,
        notes="Pistol far layer: processed recorded base.",
    )
    b.add_one_shot_event(
        "weapon.pistol.handling.cock",
        "mechanical_foley",
        "mechanical_foley",
        "SFX.Foley",
        "mechanical",
        [
            _window("weapons/pistol/pistol_cock_01.wav", "fs_405538_pistol_cock", 0.0, None, ["highpass=f=80"]),
            _window("weapons/pistol/pistol_cock_02.wav", "fs_111676_revolver_cock", 0.0, None, ["highpass=f=80"]),
            _seg("weapons/pistol/pistol_cock_03.wav", "fs_240698_revolver_cocking", 0, ["highpass=f=80"], SEG_STEP),
        ],
        priority_score=55.0,
        max_distance_m=25.0,
        unit_size_m=1.5,
        occlusion_policy="raycast",
        concurrency_cap=2,
        random_pitch_pct=2.0,
        random_volume_db=1.0,
        notes="Pistol/revolver cocking foley from recorded CC0 sources.",
    )
    b.add_one_shot_event(
        "weapon.pistol.handling.reload",
        "mechanical_foley",
        "mechanical_foley",
        "SFX.Foley",
        "reload",
        [
            _seg(
                f"weapons/pistol/pistol_reload_{i:02d}.wav",
                "fs_348155_pistol_manipulation",
                i,
                ["highpass=f=80"],
                SEG_STEP,
            )
            for i in range(3)
        ],
        priority_score=55.0,
        max_distance_m=25.0,
        unit_size_m=1.5,
        occlusion_policy="raycast",
        concurrency_cap=2,
        random_pitch_pct=2.0,
        random_volume_db=1.0,
        notes="Pistol manipulation/reload foley from recorded CC0 source.",
    )
    b.add_one_shot_event(
        "weapon.pistol.dry_fire",
        "mechanical_foley",
        "mechanical_foley",
        "SFX.Foley",
        "dry_fire",
        [
            _seg("weapons/pistol/pistol_dry_fire_01.wav", "fs_240698_revolver_cocking", 1, ["highpass=f=90"], SEG_STEP),
            _window("weapons/pistol/pistol_dry_fire_02.wav", "fs_405538_pistol_cock", 0.0, None, ["highpass=f=90"]),
        ],
        priority_score=50.0,
        max_distance_m=25.0,
        unit_size_m=1.5,
        occlusion_policy="raycast",
        concurrency_cap=2,
        random_pitch_pct=1.5,
        random_volume_db=1.0,
        notes="Pistol dry-fire click from recorded cocking foley.",
    )

    # ------------------------------------------------------------------
    # Machine guns (Lewis / MG08 shared LMG/HMG base layers)
    # ------------------------------------------------------------------
    b.add_one_shot_event(
        "weapon.mg.fire.burst",
        "weapon_mg",
        "weapon_close",
        "SFX.Weapons",
        "close_core",
        [
            _window("weapons/mg/mg_burst_close_01.wav", "fs_482122_clean_mg_burst", 0.0, None, ["highpass=f=35"]),
            _window("weapons/mg/mg_burst_close_02.wav", "fs_482121_mg_burst", 0.0, None, ["highpass=f=35"]),
            _seg("weapons/mg/mg_burst_close_03.wav", "fs_165394_heavy_machine_gun", 0, ["highpass=f=35"], SEG_LONG),
            _seg("weapons/mg/mg_burst_close_04.wav", "fs_417688_light_machine_gun", 0, ["highpass=f=35"], SEG_LONG),
            _seg("weapons/mg/mg_burst_close_05.wav", "fs_417688_light_machine_gun", 1, ["highpass=f=35"], SEG_LONG),
            _seg("weapons/mg/mg_burst_close_06.wav", "fs_205901_mg_firing_blanks", 0, ["highpass=f=35"], SEG_LONG),
        ],
        priority_score=85.0,
        max_distance_m=900.0,
        unit_size_m=8.0,
        occlusion_policy="raycast",
        concurrency_cap=4,
        random_pitch_pct=1.2,
        random_volume_db=1.0,
        notes="LMG/HMG burst base from recorded CC0 machine-gun sources; Lewis/MG08 identity is layered via mechanical/far design, not model-specific recordings.",
    )
    b.add_one_shot_event(
        "weapon.mg.fire.shot",
        "weapon_mg",
        "weapon_close",
        "SFX.Weapons",
        "shot_cyclic",
        [
            _seg(
                f"weapons/mg/mg_shot_close_{i + 1:02d}.wav",
                "fs_205901_mg_firing_blanks",
                i,
                ["highpass=f=40"],
                SEG_SHOT,
            )
            for i in range(5)
        ],
        priority_score=80.0,
        max_distance_m=800.0,
        unit_size_m=7.0,
        occlusion_policy="raycast",
        concurrency_cap=6,
        random_pitch_pct=1.2,
        random_volume_db=1.0,
        notes="Single-round cyclic variants sliced from recorded MG bursts.",
    )
    b.add_one_shot_event(
        "weapon.mg.fire.far",
        "weapon_mg",
        "weapon_far",
        "SFX.DistantBattle",
        "far_boom",
        [
            _window(
                f"weapons/mg/mg_far_{i:02d}.wav",
                source,
                0.0,
                2.5,
                ["highpass=f=40", "lowpass=f=1500", "aecho=0.8:0.75:150|320:0.2|0.1"],
            )
            for i, source in enumerate(
                ["fs_482122_clean_mg_burst", "fs_165394_heavy_machine_gun", "fs_205901_mg_firing_blanks"],
                start=1,
            )
        ],
        priority_score=35.0,
        max_distance_m=1800.0,
        unit_size_m=20.0,
        occlusion_policy="raycast",
        concurrency_cap=4,
        random_pitch_pct=1.0,
        random_volume_db=1.5,
        notes="Far MG layer: burst bases low-passed and diffused; reads as low thud-thud at distance.",
    )
    b.add_one_shot_event(
        "weapon.mg.tail",
        "weapon_mg",
        "weapon_tail",
        "SFX.Weapons",
        "tail",
        [
            _window(
                "weapons/mg/mg_tail_01.wav",
                "fs_482122_clean_mg_burst",
                0.0,
                3.0,
                ["highpass=f=60", "lowpass=f=2400", "aecho=0.8:0.88:210|460:0.3|0.16"],
            ),
            _window(
                "weapons/mg/mg_tail_02.wav",
                "fs_165394_heavy_machine_gun",
                0.0,
                3.0,
                ["highpass=f=60", "lowpass=f=2200", "aecho=0.8:0.88:230|480:0.32|0.17"],
            ),
        ],
        priority_score=30.0,
        max_distance_m=0.0,
        occlusion_policy="none",
        concurrency_cap=4,
        random_pitch_pct=0.0,
        random_volume_db=1.0,
        notes="MG burst tail layer derived from recorded burst decay.",
    )
    b.add_one_shot_event(
        "weapon.mg.handling.feed",
        "mechanical_foley",
        "mechanical_foley",
        "SFX.Foley",
        "reload",
        [
            _seg(
                f"weapons/mg/mg_feed_{i:02d}.wav",
                "fs_272394_gun_handling",
                i,
                ["highpass=f=65"],
                SEG_STEP,
            )
            for i in range(3)
        ],
        priority_score=55.0,
        max_distance_m=35.0,
        unit_size_m=1.8,
        occlusion_policy="raycast",
        concurrency_cap=2,
        random_pitch_pct=2.0,
        random_volume_db=1.0,
        notes="MG feed/reload foley slices from recorded gun-handling source.",
    )
    b.add_one_shot_event(
        "weapon.mg.handling.bolt",
        "mechanical_foley",
        "mechanical_foley",
        "SFX.Foley",
        "mechanical",
        [
            _seg("weapons/mg/mg_bolt_01.wav", "fs_406226_gun_handling_near", 0, ["highpass=f=70"], SEG_STEP),
            _seg("weapons/mg/mg_bolt_02.wav", "fs_406226_gun_handling_near", 1, ["highpass=f=70"], SEG_STEP),
            _seg("weapons/mg/mg_bolt_03.wav", "fs_272394_gun_handling", 4, ["highpass=f=70"], SEG_STEP),
        ],
        priority_score=55.0,
        max_distance_m=35.0,
        unit_size_m=1.8,
        occlusion_policy="raycast",
        concurrency_cap=2,
        random_pitch_pct=2.0,
        random_volume_db=1.0,
        notes="MG cocking/handling foley slices from recorded gun-handling source.",
    )

    # ------------------------------------------------------------------
    # Grenades / explosions / artillery
    # ------------------------------------------------------------------
    b.add_one_shot_event(
        "explosion.grenade.near",
        "explosion",
        "explosion_near",
        "SFX.Explosions",
        "near_core",
        [
            _window("explosions/grenade_near_01.wav", "fs_366091_huge_explosion_shockwave", 0.0, None, ["highpass=f=30"]),
            _window("explosions/grenade_near_02.wav", "fs_482993_large_explosion", 0.0, 3.6, ["highpass=f=30"]),
            _window("explosions/grenade_near_03.wav", "fs_446624_explosion_2", 0.0, None, ["highpass=f=30"]),
            _window("explosions/grenade_near_04.wav", "fs_554807_grenade", 0.0, None, ["highpass=f=30"]),
            _seg("explosions/grenade_near_05.wav", "fs_560510_explosion_debris", 0, ["highpass=f=30"], SEG_LONG),
            _seg("explosions/grenade_near_06.wav", "fs_239137_artillery_gunfire", 0, ["highpass=f=30"], SEG_LONG),
        ],
        priority_score=90.0,
        max_distance_m=500.0,
        unit_size_m=14.0,
        occlusion_policy="raycast",
        concurrency_cap=4,
        random_pitch_pct=2.0,
        random_volume_db=1.0,
        notes="Grenade/near explosion cores from recorded CC0 explosion/artillery sources; Mills/Stielhandgranate distinction deferred to layering/foley.",
    )
    b.add_one_shot_event(
        "explosion.grenade.far",
        "explosion",
        "explosion_far",
        "SFX.Explosions",
        "far_boom",
        [
            _window("explosions/grenade_far_01.wav", "fs_372086_distant_explosion", 0.0, 3.4, ["highpass=f=30", "lowpass=f=2400"]),
            _window("explosions/grenade_far_02.wav", "fs_324277_distant_explosion_long", 0.0, 3.8, ["highpass=f=30", "lowpass=f=2200"]),
            _window("explosions/grenade_far_03.wav", "fs_255527_very_distant_explosion", 0.0, None, ["highpass=f=30", "lowpass=f=2000"]),
            _window("explosions/grenade_far_04.wav", "fs_517747_distant_explosion_short", 0.0, None, ["highpass=f=30", "lowpass=f=2200"]),
        ],
        priority_score=45.0,
        max_distance_m=1800.0,
        unit_size_m=22.0,
        occlusion_policy="raycast",
        concurrency_cap=6,
        random_pitch_pct=2.0,
        random_volume_db=1.5,
        notes="Recorded distant explosions used for far boom layer.",
    )
    b.add_one_shot_event(
        "explosion.grenade.tail",
        "explosion",
        "explosion_tail",
        "SFX.Explosions",
        "tail",
        [
            _seg("explosions/explosion_tail_01.wav", "fs_560510_explosion_debris", 1, ["highpass=f=35", "lowpass=f=6000"], SEG_LONG),
            _seg("explosions/explosion_tail_02.wav", "fs_560510_explosion_debris", 2, ["highpass=f=35", "lowpass=f=6000"], SEG_LONG),
            _window("explosions/explosion_tail_03.wav", "fs_324277_distant_explosion_long", 3.0, 7.0, ["highpass=f=35", "lowpass=f=4000"]),
        ],
        priority_score=30.0,
        max_distance_m=0.0,
        occlusion_policy="none",
        concurrency_cap=4,
        random_pitch_pct=0.5,
        random_volume_db=1.0,
        notes="Rolling explosion/debris tails from recorded debris and distant explosion recordings.",
    )
    b.add_one_shot_event(
        "explosion.debris",
        "explosion",
        "impact",
        "SFX.Impacts",
        "debris",
        [
            _seg("explosions/debris_fall_01.wav", "fs_319214_sticks_in_dirt", 0, ["highpass=f=60"], SEG_STEP),
            _seg("explosions/debris_fall_02.wav", "fs_319214_sticks_in_dirt", 1, ["highpass=f=60"], SEG_STEP),
            _seg("explosions/debris_fall_03.wav", "fs_319214_sticks_in_dirt", 2, ["highpass=f=60"], SEG_STEP),
            _window("explosions/debris_fall_04.wav", "fs_560510_explosion_debris", 6.0, 9.5, ["highpass=f=50", "lowpass=f=7000"], trim_silence_db=-45.0),
        ],
        priority_score=45.0,
        max_distance_m=80.0,
        unit_size_m=3.0,
        occlusion_policy="raycast",
        concurrency_cap=4,
        random_pitch_pct=2.0,
        random_volume_db=1.0,
        notes="Dirt/debris spray and fall after nearby explosion.",
    )
    b.add_one_shot_event(
        "artillery.gun.near",
        "artillery",
        "explosion_near",
        "SFX.Explosions",
        "near_core",
        [
            _seg("artillery/artillery_gun_near_01.wav", "fs_187767_cannon_shot", 0, ["highpass=f=30"], SEG_LONG),
            _seg("artillery/artillery_gun_near_02.wav", "fs_239137_artillery_gunfire", 1, ["highpass=f=30"], SEG_LONG),
            _seg("artillery/artillery_gun_near_03.wav", "fs_239137_artillery_gunfire", 2, ["highpass=f=30"], SEG_LONG),
            _seg("artillery/artillery_gun_near_04.wav", "fs_184365_k55_artillery", 0, ["highpass=f=30"], SEG_LONG),
        ],
        priority_score=92.0,
        max_distance_m=2500.0,
        unit_size_m=28.0,
        occlusion_policy="raycast",
        concurrency_cap=4,
        random_pitch_pct=2.0,
        random_volume_db=1.5,
        notes="Field-gun muzzle blasts from recorded CC0 cannon/artillery sources.",
    )
    b.add_one_shot_event(
        "artillery.distant.boom",
        "artillery",
        "explosion_far",
        "SFX.DistantBattle",
        "far_boom",
        [
            _seg("artillery/artillery_distant_boom_01.wav", "fs_209769_explosion_distant", 0, ["highpass=f=25", "lowpass=f=1600"], SEG_LONG),
            _seg("artillery/artillery_distant_boom_02.wav", "fs_209769_explosion_distant", 1, ["highpass=f=25", "lowpass=f=1600"], SEG_LONG),
            _seg("artillery/artillery_distant_boom_03.wav", "fs_209769_explosion_distant", 2, ["highpass=f=25", "lowpass=f=1600"], SEG_LONG),
            _window("artillery/artillery_distant_boom_04.wav", "fs_324277_distant_explosion_long", 0.0, 4.0, ["highpass=f=25", "lowpass=f=1600"]),
        ],
        priority_score=40.0,
        max_distance_m=2500.0,
        unit_size_m=30.0,
        occlusion_policy="raycast",
        concurrency_cap=8,
        random_pitch_pct=2.5,
        random_volume_db=2.0,
        notes="Distant drumfire booms for 300-1500 m barrage emitters; each has recorded distance character.",
    )

    # ------------------------------------------------------------------
    # Footsteps: 5 surfaces x 5 variants + gear
    # ------------------------------------------------------------------
    surface_defs = [
        (
            "mud_wet",
            "footstep.mud.walk",
            [
                ("fs_488068_footsteps_mud_01", 0),
                ("fs_488068_footsteps_mud_01", 1),
                ("fs_548384_boots_mud", 1),
                ("fs_548384_boots_mud", 3),
                ("fs_548384_boots_mud", 5),
            ],
            ["highpass=f=45"],
            SEG_STEP,
        ),
        (
            "duckboard",
            "footstep.duckboard.walk",
            [
                ("fs_463669_boots_wood_planks", 0),
                ("fs_463669_boots_wood_planks", 1),
                ("fs_463669_boots_wood_planks", 2),
                ("fs_459970_footsteps_hollow_wood", 0),
                ("fs_459970_footsteps_hollow_wood", 1),
            ],
            ["highpass=f=55"],
            SEG_STEP,
        ),
        (
            "gravel",
            "footstep.gravel.walk",
            [
                ("fs_556002_boots_gravel", 0),
                ("fs_556002_boots_gravel", 1),
                ("fs_556002_boots_gravel", 2),
                ("fs_521588_hiking_boot_gravel", 0),
                ("fs_521588_hiking_boot_gravel", 1),
            ],
            ["highpass=f=55"],
            SEG_STEP,
        ),
        (
            "rubble",
            "footstep.rubble.walk",
            [
                ("fs_207372_rubble_walk", 0),
                ("fs_207372_rubble_walk", 1),
                ("fs_207372_rubble_walk", 2),
                ("fs_511786_walking_on_debris", 0),
                ("fs_511786_walking_on_debris", 1),
            ],
            ["highpass=f=55"],
            SEG_STEP,
        ),
        (
            "water",
            "footstep.water.walk",
            [
                ("fs_531571_squelchy_puddle_steps", 0),
                ("fs_531571_squelchy_puddle_steps", 1),
                ("fs_531571_squelchy_puddle_steps", 2),
                ("fs_531566_puddle_footsteps", 0),
                ("fs_531566_puddle_footsteps", 1),
            ],
            ["highpass=f=55"],
            SEG_STEP,
        ),
    ]
    for surface, event_id, choices, filters, params in surface_defs:
        variants = [
            _seg(f"footsteps/{surface}_{i:02d}.wav", source, index, filters, params)
            for i, (source, index) in enumerate(choices, start=1)
        ]
        b.add_one_shot_event(
            event_id,
            "footstep",
            "footstep_walk",
            "SFX.Foley",
            "surface_walk",
            variants,
            priority_score=40.0,
            max_distance_m=35.0,
            unit_size_m=1.8,
            occlusion_policy="raycast",
            concurrency_cap=6,
            random_pitch_pct=2.0,
            random_volume_db=1.0,
            notes=f"Surface '{surface}' walk footsteps, 5 recorded round-robin variants; stance/sprint reuse handled at runtime.",
        )
    b.add_one_shot_event(
        "gear.rattle.sprint",
        "gear",
        "mechanical_foley",
        "SFX.Foley",
        "gear",
        [
            _seg("gear/gear_rattle_sprint_01.wav", "fs_555307_cloth_jacket", 0, ["highpass=f=80"], SEG_GEAR),
            _seg("gear/gear_rattle_sprint_02.wav", "fs_555307_cloth_jacket", 1, ["highpass=f=80"], SEG_GEAR),
            _seg("gear/gear_rattle_sprint_03.wav", "fs_256310_clothing_movement", 0, ["highpass=f=80"], SEG_GEAR),
        ],
        priority_score=35.0,
        max_distance_m=25.0,
        unit_size_m=1.6,
        occlusion_policy="raycast",
        concurrency_cap=3,
        random_pitch_pct=2.0,
        random_volume_db=1.5,
        notes="Cloth/webbing movement and gear rattle from recorded CC0 clothing foley.",
    )
    b.add_one_shot_event(
        "gear.leather.creak",
        "gear",
        "mechanical_foley",
        "SFX.Foley",
        "gear",
        [
            _window("gear/leather_creak_01.wav", "fs_501015_leather_stress", 0.0, None, ["highpass=f=80"]),
            _seg("gear/leather_creak_02.wav", "fs_536187_leather_creak_stretch", 0, ["highpass=f=80"], SEG_GEAR),
            _seg("gear/leather_creak_03.wav", "fs_584396_belt_leather_creak", 0, ["highpass=f=80"], SEG_GEAR),
        ],
        priority_score=35.0,
        max_distance_m=20.0,
        unit_size_m=1.5,
        occlusion_policy="raycast",
        concurrency_cap=3,
        random_pitch_pct=2.0,
        random_volume_db=1.5,
        notes="Leather webbing/belt creak foley from recorded CC0 sources.",
    )

    # ------------------------------------------------------------------
    # Impacts / whiz / ricochet
    # ------------------------------------------------------------------
    b.add_one_shot_event(
        "impact.whiz.crack",
        "impact",
        "whiz_crack",
        "SFX.Impacts",
        "whiz_crack",
        [
            _seg("impacts/whiz_crack_01.wav", "fs_886465_bullet_flyby_ricochet", 0, ["highpass=f=120"], SEG_SHOT),
            _seg("impacts/whiz_crack_02.wav", "fs_886465_bullet_flyby_ricochet", 1, ["highpass=f=120"], SEG_SHOT),
            _window("impacts/whiz_crack_03.wav", "fs_855248_real_bullet_flyby", 0.0, None, ["highpass=f=120"]),
            _window("impacts/whiz_crack_04.wav", "fs_789222_flyby_whiz", 0.0, None, ["highpass=f=120"]),
        ],
        priority_score=55.0,
        max_distance_m=45.0,
        unit_size_m=2.0,
        occlusion_policy="none",
        concurrency_cap=4,
        random_pitch_pct=2.0,
        random_volume_db=1.0,
        notes="Real bullet fly-by/crack assets; spawn at projectile closest-approach point, never at player origin.",
    )
    b.add_one_shot_event(
        "impact.ricochet",
        "impact",
        "impact",
        "SFX.Impacts",
        "ricochet",
        [
            _window("impacts/ricochet_01.wav", "fs_392975_ricochet_2", 0.0, None, ["highpass=f=120"]),
            _seg("impacts/ricochet_02.wav", "fs_394187_ricochet_4", 0, ["highpass=f=120"], SEG_STEP),
            _seg("impacts/ricochet_03.wav", "fs_886465_bullet_flyby_ricochet", 2, ["highpass=f=120"], SEG_SHOT),
            _seg("impacts/ricochet_04.wav", "fs_886465_bullet_flyby_ricochet", 3, ["highpass=f=120"], SEG_SHOT),
        ],
        priority_score=45.0,
        max_distance_m=120.0,
        unit_size_m=3.0,
        occlusion_policy="raycast",
        concurrency_cap=3,
        random_pitch_pct=2.0,
        random_volume_db=1.0,
        notes="Recorded bullet ricochets.",
    )
    b.add_one_shot_event(
        "impact.mud",
        "impact",
        "impact",
        "SFX.Impacts",
        "material_impact",
        [
            _window("impacts/impact_mud_01.wav", "fs_789388_bullet_impact_ground", 0.0, None, ["highpass=f=50"]),
            _seg("impacts/impact_mud_02.wav", "fs_319214_sticks_in_dirt", 3, ["highpass=f=50"], SEG_STEP),
            _seg("impacts/impact_mud_03.wav", "fs_319214_sticks_in_dirt", 4, ["highpass=f=50"], SEG_STEP),
            _seg("impacts/impact_mud_04.wav", "fs_319214_sticks_in_dirt", 5, ["highpass=f=50"], SEG_STEP),
        ],
        priority_score=45.0,
        max_distance_m=90.0,
        unit_size_m=2.5,
        occlusion_policy="raycast",
        concurrency_cap=4,
        random_pitch_pct=2.0,
        random_volume_db=1.0,
        notes="Mud/earth impact variants from recorded ground/dirt impacts.",
    )
    b.add_one_shot_event(
        "impact.wood",
        "impact",
        "impact",
        "SFX.Impacts",
        "material_impact",
        [
            _window("impacts/impact_wood_01.wav", "fs_381617_wood_impact_small", 0.0, None, ["highpass=f=60"]),
        ],
        priority_score=45.0,
        max_distance_m=90.0,
        unit_size_m=2.5,
        occlusion_policy="raycast",
        concurrency_cap=3,
        random_pitch_pct=2.0,
        random_volume_db=1.0,
        notes="Wood impact single recorded variant; more variants planned for Phase 2.",
    )
    b.add_one_shot_event(
        "impact.metal",
        "impact",
        "impact",
        "SFX.Impacts",
        "material_impact",
        [
            _window("impacts/impact_metal_01.wav", "fs_650701_metal_hit", 0.0, None, ["highpass=f=80"]),
            _window("impacts/impact_metal_02.wav", "fs_489924_metal_impact_rock", 0.0, None, ["highpass=f=80"]),
            _seg("impacts/impact_metal_03.wav", "fs_492020_light_metal_impacts", 0, ["highpass=f=80"], SEG_STEP),
        ],
        priority_score=45.0,
        max_distance_m=90.0,
        unit_size_m=2.5,
        occlusion_policy="raycast",
        concurrency_cap=3,
        random_pitch_pct=2.0,
        random_volume_db=1.0,
        notes="Metal/helmet/equipment impact variants from recorded metal hits.",
    )
    b.add_one_shot_event(
        "impact.water",
        "impact",
        "impact",
        "SFX.Impacts",
        "material_impact",
        [
            _seg(f"impacts/impact_water_{i:02d}.wav", "fs_50623_water_splash_shots", i, ["highpass=f=60"], SEG_SHOT)
            for i in range(4)
        ],
        priority_score=45.0,
        max_distance_m=90.0,
        unit_size_m=2.5,
        occlusion_policy="raycast",
        concurrency_cap=4,
        random_pitch_pct=2.0,
        random_volume_db=1.0,
        notes="Water/puddle impact splashes sliced from recorded splash sequence.",
    )

    # ------------------------------------------------------------------
    # Bayonet / melee / scabbard
    # ------------------------------------------------------------------
    b.add_one_shot_event(
        "melee.bayonet.swish",
        "weapon_melee",
        "mechanical_foley",
        "SFX.Foley",
        "swish",
        [
            _window("melee/bayonet_swish_01.wav", "fs_471097_knife_sword_swing", 0.0, 1.1, ["highpass=f=120"], trim_silence_db=-45.0),
            _window("melee/bayonet_swish_02.wav", "fs_471097_knife_sword_swing", 1.2, 2.4, ["highpass=f=120"], trim_silence_db=-45.0),
            _window("melee/bayonet_swish_03.wav", "fs_367182_swing", 0.0, None, ["highpass=f=120"]),
            _window("melee/bayonet_swish_04.wav", "fs_277322_sword_swing", 0.0, None, ["highpass=f=120"]),
        ],
        priority_score=55.0,
        max_distance_m=20.0,
        unit_size_m=1.5,
        occlusion_policy="raycast",
        concurrency_cap=3,
        random_pitch_pct=2.0,
        random_volume_db=1.0,
        notes="Recorded bladed-weapon swing/swish variants.",
    )
    b.add_one_shot_event(
        "melee.bayonet.stab",
        "weapon_melee",
        "impact",
        "SFX.Foley",
        "stab",
        [
            _window("melee/bayonet_stab_01.wav", "fs_344404_knife_stab_melon", 0.0, None, ["highpass=f=70"]),
            _seg("melee/bayonet_stab_02.wav", "fs_411742_knife_stab_pull", 0, ["highpass=f=70"], SEG_STEP),
            _seg("melee/bayonet_stab_03.wav", "fs_411742_knife_stab_pull", 1, ["highpass=f=70"], SEG_STEP),
            _seg("melee/bayonet_stab_04.wav", "fs_411742_knife_stab_pull", 2, ["highpass=f=70"], SEG_STEP),
        ],
        priority_score=65.0,
        max_distance_m=20.0,
        unit_size_m=1.5,
        occlusion_policy="raycast",
        concurrency_cap=2,
        random_pitch_pct=1.5,
        random_volume_db=1.0,
        notes="Recorded stab/impact foley (wet cloth/flesh character).",
    )
    b.add_one_shot_event(
        "melee.scabbard.rattle",
        "weapon_melee",
        "mechanical_foley",
        "SFX.Foley",
        "scabbard",
        [
            _window("melee/scabbard_rattle_01.wav", "fs_323373_metal_flick_reload", 0.0, None, ["highpass=f=90"]),
            _window("melee/scabbard_rattle_02.wav", "fs_501015_leather_stress", 0.0, None, ["highpass=f=80"]),
        ],
        priority_score=45.0,
        max_distance_m=15.0,
        unit_size_m=1.4,
        occlusion_policy="raycast",
        concurrency_cap=2,
        random_pitch_pct=2.0,
        random_volume_db=1.0,
        notes="Scabbard/leather rattle from recorded metal/leather foley.",
    )

    # ------------------------------------------------------------------
    # Ambience beds (stereo OGG Vorbis, 60-120 s, crossfaded loops)
    # ------------------------------------------------------------------
    beds = [
        (
            "ambience.wind_open",
            "ambience/wind_open_field.ogg",
            "fs_553733_wind_open_field",
            6.0,
            84.0,
            ["highpass=f=35"],
            "Open-field wind bed from recorded CC0 field recording; 2 s seam-matched crossfade loop.",
        ),
        (
            "ambience.wind_trench",
            "ambience/wind_trench.ogg",
            "fs_861757_wind_low_strong",
            0.0,
            72.0,
            ["highpass=f=40", "lowpass=f=1400", "equalizer=f=220:t=q:w=1.0:g=2.0"],
            "Trench-level low wind bed processed from recorded low-frequency wind source.",
        ),
        (
            "ambience.rain",
            "ambience/rain.ogg",
            "fs_856405_rain_bangkok",
            12.0,
            88.0,
            ["highpass=f=70", "lowpass=f=10000"],
            "Rain bed from recorded CC0 field recording.",
        ),
        (
            "ambience.distant_rumble",
            "ambience/distant_rumble.ogg",
            "fs_823852_distant_rumbling_battle",
            24.0,
            88.0,
            ["highpass=f=25", "lowpass=f=1100"],
            "Continuous distant battle rumble layer from recorded CC0 distant battle bed.",
        ),
        (
            "ambience.drip",
            "ambience/drip.ogg",
            "fs_459983_rain_water_dripping",
            15.0,
            78.0,
            ["highpass=f=80"],
            "Water-drip detail bed from recorded CC0 dripping water.",
        ),
        (
            "ambience.rats_flies",
            "ambience/rats_flies.ogg",
            "fs_567732_flies_buzzing",
            10.0,
            78.0,
            ["highpass=f=120", "lowpass=f=9000"],
            "Flies/rat-lull bed layer from recorded CC0 stereo fly recording.",
        ),
        (
            "ambience.fire_crackle",
            "ambience/fire_crackle.ogg",
            "fs_182368_fire_crackling_02",
            20.0,
            82.0,
            ["highpass=f=60"],
            "Fire crackle bed from recorded CC0 fire recording.",
        ),
        (
            "ambience.distant_battle",
            "ambience/distant_battle.ogg",
            "fs_675609_bombardment",
            4.0,
            80.0,
            ["highpass=f=30", "lowpass=f=5000"],
            "Distant bombardment/barrage texture bed from recorded CC0 bombardment recording.",
        ),
    ]
    for event_id, out_rel, source, start_s, length_s, filters, notes in beds:
        b.add_bed_event(
            event_id,
            "ambience_bed",
            "Ambient.Beds",
            "bed",
            out_rel,
            [source],
            {"source": source, "start_s": start_s, "length_s": length_s, "crossfade_s": 2.0},
            filters,
            priority_score=20.0,
            bus_volume_db=-2.0,
            notes=notes,
        )

    # ------------------------------------------------------------------
    # 3D detail emitters / one-shots
    # ------------------------------------------------------------------
    b.add_one_shot_event(
        "detail.drip",
        "detail_emitter",
        "detail_emitter",
        "Ambient.Emitters",
        "detail",
        [
            _seg(f"detail/drip_{i:02d}.wav", "fs_461211_dripping_water", i, ["highpass=f=100"], SEG_SPARSE)
            for i in range(2)
        ]
        + [
            _seg(f"detail/drip_{i + 3:02d}.wav", "fs_442480_water_dripping_bridge", i, ["highpass=f=100"], SEG_SPARSE)
            for i in range(2)
        ],
        priority_score=55.0,
        max_distance_m=30.0,
        unit_size_m=3.0,
        occlusion_policy="none",
        concurrency_cap=3,
        random_pitch_pct=3.0,
        random_volume_db=2.0,
        notes="Water drip one-shots for 3D emitters under traverses/dugout roofs.",
    )
    b.add_one_shot_event(
        "detail.wood_creak",
        "detail_emitter",
        "detail_emitter",
        "Ambient.Emitters",
        "detail",
        [
            _window("detail/wood_creak_01.wav", "fs_590171_creaking_room", 0.0, None, ["highpass=f=70"]),
            _window("detail/wood_creak_02.wav", "fs_506665_wood_creak_v10", 0.0, None, ["highpass=f=70"]),
            _window("detail/wood_creak_03.wav", "fs_618085_wood_creak_1", 0.0, None, ["highpass=f=70"]),
            _window("detail/wood_creak_04.wav", "fs_618082_wood_creak_4", 0.0, None, ["highpass=f=70"]),
        ],
        priority_score=55.0,
        max_distance_m=28.0,
        unit_size_m=3.0,
        occlusion_policy="none",
        concurrency_cap=2,
        random_pitch_pct=3.0,
        random_volume_db=2.0,
        notes="Wood creak/groan one-shots for trench revetment/duckboard detail.",
    )
    b.add_one_shot_event(
        "detail.rat",
        "detail_emitter",
        "detail_emitter",
        "Ambient.Emitters",
        "detail",
        [
            _seg("detail/rat_01.wav", "fs_557703_mice_squeak", 0, ["highpass=f=200"], SEG_SPARSE),
            _seg("detail/rat_02.wav", "fs_557703_mice_squeak", 1, ["highpass=f=200"], SEG_SPARSE),
            _seg("detail/rat_03.wav", "fs_585835_rats_nest", 0, ["highpass=f=200"], SEG_SPARSE),
        ],
        priority_score=45.0,
        max_distance_m=18.0,
        unit_size_m=2.0,
        occlusion_policy="none",
        concurrency_cap=2,
        random_pitch_pct=3.0,
        random_volume_db=2.0,
        notes="Rat/mouse detail one-shots from recorded CC0 sources.",
    )
    b.add_one_shot_event(
        "detail.field_telephone",
        "detail_emitter",
        "detail_emitter",
        "Ambient.Emitters",
        "detail",
        [
            _seg("detail/field_telephone_01.wav", "fs_328760_old_telephone_winch", 0, ["highpass=f=90"], SEG_STEP),
            _seg("detail/field_telephone_02.wav", "fs_328760_old_telephone_winch", 1, ["highpass=f=90"], SEG_STEP),
            _window("detail/field_telephone_03.wav", "fs_182579_outgoing_call", 0.5, 1.8, ["highpass=f=90"], trim_silence_db=-45.0),
        ],
        priority_score=55.0,
        max_distance_m=22.0,
        unit_size_m=2.5,
        occlusion_policy="none",
        concurrency_cap=2,
        random_pitch_pct=2.0,
        random_volume_db=1.5,
        notes="Field telephone/handset detail one-shots from recorded CC0 telephone sources.",
    )

    # ------------------------------------------------------------------
    # UI foley (non-tonal, tactile)
    # ------------------------------------------------------------------
    b.add_one_shot_event(
        "ui.paper.rustle",
        "ui_foley",
        "ui_foley",
        "UI",
        "paper",
        [
            _seg(f"ui/paper_rustle_{i:02d}.wav", "fs_181774_rustling_paper", i, ["highpass=f=100"], SEG_GEAR)
            for i in range(2)
        ]
        + [
            _window("ui/paper_rustle_03.wav", "fs_390863_paper_rustling_01", 0.0, 0.9, ["highpass=f=100"], trim_silence_db=-45.0),
            _window("ui/paper_rustle_04.wav", "fs_390863_paper_rustling_01", 1.2, 2.1, ["highpass=f=100"], trim_silence_db=-45.0),
        ],
        priority_score=60.0,
        max_distance_m=0.0,
        occlusion_policy="none",
        concurrency_cap=3,
        random_pitch_pct=1.0,
        random_volume_db=1.0,
        notes="UI paper/map rustle foley; no tonal chimes.",
    )
    b.add_one_shot_event(
        "ui.wood.click",
        "ui_foley",
        "ui_foley",
        "UI",
        "wood_click",
        [
            _window("ui/wood_click_01.wav", "fs_321083_wooden_click", 0.0, None, ["highpass=f=100"]),
            _seg("ui/wood_click_02.wav", "fs_565027_wooden_clicks", 0, ["highpass=f=100"], SEG_GEAR),
            _seg("ui/wood_click_03.wav", "fs_565027_wooden_clicks", 1, ["highpass=f=100"], SEG_GEAR),
            _seg("ui/wood_click_04.wav", "fs_565027_wooden_clicks", 2, ["highpass=f=100"], SEG_GEAR),
        ],
        priority_score=60.0,
        max_distance_m=0.0,
        occlusion_policy="none",
        concurrency_cap=3,
        random_pitch_pct=1.0,
        random_volume_db=1.0,
        notes="UI wooden/brass click foley for confirm/back/navigation.",
    )
    b.add_one_shot_event(
        "ui.metal.click",
        "ui_foley",
        "ui_foley",
        "UI",
        "metal_click",
        [
            _window("ui/metal_click_01.wav", "fs_475435_metal_click", 0.0, None, ["highpass=f=100"], trim_silence_db=-45.0),
            _window("ui/metal_click_02.wav", "fs_323373_metal_flick_reload", 0.0, None, ["highpass=f=100"]),
            _seg("ui/metal_click_03.wav", "fs_492020_light_metal_impacts", 0, ["highpass=f=100"], SEG_GEAR),
        ],
        priority_score=60.0,
        max_distance_m=0.0,
        occlusion_policy="none",
        concurrency_cap=3,
        random_pitch_pct=1.0,
        random_volume_db=1.0,
        notes="UI metal latch/flick foley.",
    )
    b.add_one_shot_event(
        "ui.leather.pouch",
        "ui_foley",
        "ui_foley",
        "UI",
        "leather",
        [
            _window("ui/leather_pouch_01.wav", "fs_501015_leather_stress", 0.0, None, ["highpass=f=90"]),
            _seg("ui/leather_pouch_02.wav", "fs_536187_leather_creak_stretch", 0, ["highpass=f=90"], SEG_GEAR),
            _seg("ui/leather_pouch_03.wav", "fs_584396_belt_leather_creak", 0, ["highpass=f=90"], SEG_GEAR),
        ],
        priority_score=60.0,
        max_distance_m=0.0,
        occlusion_policy="none",
        concurrency_cap=3,
        random_pitch_pct=1.0,
        random_volume_db=1.0,
        notes="UI leather pouch/webbing foley.",
    )
    b.add_one_shot_event(
        "ui.typewriter.key",
        "ui_foley",
        "ui_foley",
        "UI",
        "teleprinter",
        [
            _seg(f"ui/typewriter_key_{i:02d}.wav", "fs_550340_typewriter_keys", i, ["highpass=f=100"], SEG_GEAR)
            for i in range(2)
        ]
        + [
            _seg(f"ui/typewriter_key_{i + 3:02d}.wav", "fs_335898_typewriters_key", i, ["highpass=f=100"], SEG_GEAR)
            for i in range(2)
        ],
        priority_score=60.0,
        max_distance_m=0.0,
        occlusion_policy="none",
        concurrency_cap=3,
        random_pitch_pct=1.0,
        random_volume_db=1.0,
        notes="UI typewriter/telegraph key foley for dispatch/order cues.",
    )
    b.add_one_shot_event(
        "ui.field_telephone",
        "ui_foley",
        "ui_foley",
        "UI",
        "telephone",
        [
            _seg("ui/field_telephone_01.wav", "fs_328760_old_telephone_winch", 2, ["highpass=f=90"], SEG_STEP),
            _seg("ui/field_telephone_02.wav", "fs_328760_old_telephone_winch", 3, ["highpass=f=90"], SEG_STEP),
            _window("ui/field_telephone_03.wav", "fs_182579_outgoing_call", 2.6, 3.8, ["highpass=f=90"], trim_silence_db=-45.0),
        ],
        priority_score=60.0,
        max_distance_m=0.0,
        occlusion_policy="none",
        concurrency_cap=2,
        random_pitch_pct=1.0,
        random_volume_db=1.0,
        notes="Field telephone cue foley (handset/winch mechanism), non-tonal.",
    )
