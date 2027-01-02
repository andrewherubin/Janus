"""Unit tests - deterministic WW1 weapon action timelines."""

from __future__ import annotations

import json
from pathlib import Path

import pytest
from core import ww1_actions as actions
from core.ww1_actions import (
    ActionEventSpec,
    ActionSpec,
    ActionResult,
    EmittedEvent,
    WeaponActionProfile,
    WeaponActionState,
    actions_for,
    build_ads_lower,
    build_ads_raise,
    build_bolt_cycle,
    build_grenade_fuse,
    build_grenade_throw,
    build_melee,
    build_reload,
    build_sprint_enter,
    build_sprint_exit,
)

ROOT = Path(__file__).resolve().parents[4]


def _shotgun_profile(**overrides):
    data = actions_for("webley_mk6").to_dict()
    data.update(
        {
            "weapon_id": "test_shotgun",
            "weapon_class": "shotgun",
            "capacity": 2,
            "reserve_ammo": 2,
            "reload_kind": "shotgun_shell",
            "reload_duration": 0.5,
            "bolt_cycle": None,
            "fire_interval": 0.5,
        }
    )
    data.update(overrides)
    return WeaponActionProfile(**data)


def _profile_without_grenade(**overrides):
    data = actions_for("webley_mk6").to_dict()
    data["throw_duration"] = None
    data["fuse_seconds"] = None
    data.update(overrides)
    return WeaponActionProfile(**data)


def _event_names(events):
    return [event.name for event in events]


class TestStandardsParity:
    def test_canonical_ranges_match_standards_manifest(self):
        standards = json.loads(
            (ROOT / "docs" / "design" / "ww1_standards.json").read_text(encoding="utf-8")
        )
        animation = standards["animation"]
        assert list(actions.ADS_RAISE_RANGE) == animation["ads_raise_s"]
        assert list(actions.ADS_LOWER_RANGE) == animation["ads_lower_s"]
        assert list(actions.BOLT_CYCLE_RANGE) == animation["bolt_cycle_s"]
        assert actions.SPRINT_OUT_TO_FIRE_MAX == animation["sprint_out_to_fire_s_max"]
        for key, range_key in (
            ("clip", "bolt_stripper_clip"),
            ("detachable_mag", "detachable_magazine"),
            ("pistol", "pistol"),
            ("shotgun_shell", "shotgun_per_shell"),
            ("mg_feed", "mg_feed"),
        ):
            assert list(actions.RELOAD_RANGES[key]) == animation["reload_s"][range_key]

    def test_data_overrides_match_core_profiles(self):
        roles_doc = json.loads(
            (ROOT / "game" / "data" / "eras" / "ww1" / "roles_ww1.json").read_text(encoding="utf-8")
        )
        for weapon_id in roles_doc["weapon_roster"]:
            profile = actions_for(weapon_id)
            expected = roles_doc["weapon_actions"][weapon_id]
            assert profile.to_dict() == {**expected, "weapon_id": weapon_id}


class TestProfilesAndBuilders:
    def test_roster_profiles_and_specs(self):
        roster = (
            "smle_no1_mk3",
            "gewehr_98",
            "webley_mk6",
            "luger_p08",
            "lewis_gun",
            "mg08_15",
            "mills_no5",
            "stielhandgranate_m1917",
            "pattern_1907_bayonet",
            "trench_club",
        )
        for weapon_id in roster:
            profile = actions_for(weapon_id)
            specs = profile.action_specs()
            for spec in specs.values():
                assert spec.duration > 0
                assert spec.events[-1].offset <= spec.duration + 1e-9
                offsets = [event.offset for event in spec.events]
                assert offsets == sorted(offsets)
            assert profile.ads_raise_spec().kind == "ads_raise"
            assert profile.ads_lower_spec().kind == "ads_lower"
            assert profile.sprint_enter_spec().kind == "sprint_enter"
            assert profile.sprint_exit_spec().kind == "sprint_exit"
            assert profile.melee_spec().kind == "melee"
            assert specs["grenade_fuse"].event_names()[-1] == "detonate"

    def test_bolt_cycle_event_order_and_times(self):
        spec = build_bolt_cycle(0.8)
        assert spec.kind == "bolt_cycle"
        assert spec.event_names() == (
            "bolt_unlock",
            "bolt_back",
            "eject",
            "bolt_forward",
            "bolt_lock",
            "ready",
        )
        assert spec.event_offset("bolt_unlock") == 0.0
        assert spec.event_offset("bolt_back") == pytest.approx(0.8 * 0.22)
        assert spec.event_offset("eject") == pytest.approx(0.8 * 0.28)
        assert spec.event_offset("ready") == pytest.approx(0.8)
        with pytest.raises(KeyError):
            spec.event_offset("missing_event")
        assert spec.blocks_fire is True
        assert "sprint" in spec.interruptible_by

    @pytest.mark.parametrize(
        ("reload_kind", "duration", "expected_event"),
        [
            ("clip", 2.6, "clip_in"),
            ("detachable_mag", 2.2, "mag_release"),
            ("pistol", 1.5, "pistol_open"),
            ("shotgun_shell", 0.5, "shell_insert"),
            ("mg_feed", 4.5, "feed_cover_open"),
        ],
    )
    def test_reload_templates(self, reload_kind, duration, expected_event):
        spec = build_reload(reload_kind, duration)
        assert spec.kind == "reload"
        assert expected_event in spec.event_names()
        assert spec.event_names()[-1] == "ready"
        assert spec.event_offset("ready") == pytest.approx(duration)
        if reload_kind == "detachable_mag":
            assert spec.event_names() == (
                "reload_start",
                "mag_release",
                "mag_out",
                "mag_in",
                "mag_seat",
                "ready",
            )
        if reload_kind == "mg_feed":
            assert spec.event_names() == (
                "reload_start",
                "feed_cover_open",
                "feed_out",
                "feed_in",
                "feed_cover_close",
                "ready",
            )

    def test_melee_and_grenade_specs(self):
        for kind in ("bayonet", "club", "strike"):
            spec = build_melee(kind, 0.6)
            assert spec.event_names() == (
                "melee_start",
                "melee_windup",
                "melee_hit",
                "melee_recover",
                "ready",
            )
            assert spec.interruptible_by == frozenset()
        throw = build_grenade_throw(0.8)
        assert throw.event_names() == (
            "throw_start",
            "pin_pull",
            "throw_swing",
            "grenade_release",
            "throw_recover",
            "ready",
        )
        fuse = build_grenade_fuse(4.0)
        assert fuse.event_names() == ("fuse_start", "fuse_warning", "detonate")
        assert fuse.event_offset("fuse_warning") == pytest.approx(3.0)
        short_fuse = build_grenade_fuse(0.6)
        assert short_fuse.event_offset("fuse_warning") == 0.0
        assert short_fuse.event_names() == ("fuse_start", "fuse_warning", "detonate")

    @pytest.mark.parametrize(
        ("builder", "args"),
        [
            (build_ads_raise, (0.2,)),
            (build_ads_raise, (0.5,)),
            (build_ads_lower, (0.1,)),
            (build_ads_lower, (0.5,)),
            (build_sprint_enter, (0.0,)),
            (build_sprint_enter, (0.3,)),
            (build_sprint_exit, (0.0,)),
            (build_sprint_exit, (0.5,)),
            (build_bolt_cycle, (0.5,)),
            (build_bolt_cycle, (0.9,)),
            (build_reload, ("unknown", 2.0)),
            (build_reload, ("clip", 1.0)),
            (build_melee, ("spike", 0.5)),
            (build_melee, ("bayonet", 0.0)),
            (build_grenade_throw, (0.0,)),
            (build_grenade_fuse, (-1.0,)),
        ],
    )
    def test_builder_validation(self, builder, args):
        with pytest.raises(ValueError):
            builder(*args)

    def test_non_numeric_and_non_finite_durations_rejected(self):
        for bad in ("1.0", True, float("nan"), float("inf")):
            with pytest.raises(ValueError):
                build_sprint_enter(bad)
            with pytest.raises(ValueError):
                actions_for("smle_no1_mk3", overrides={"ads_raise": bad})

    def test_action_event_and_spec_validation(self):
        with pytest.raises(ValueError):
            ActionEventSpec(-0.1, "x")
        with pytest.raises(ValueError):
            ActionEventSpec(0.1, "")
        with pytest.raises(ValueError):
            ActionEventSpec(True, "x")
        with pytest.raises(ValueError):
            ActionSpec("", 1.0, (ActionEventSpec(0.0, "a"),))
        with pytest.raises(ValueError):
            ActionSpec("x", 0.0, (ActionEventSpec(0.0, "a"),))
        with pytest.raises(ValueError):
            ActionSpec("x", 1.0, ())
        with pytest.raises(ValueError):
            ActionSpec("x", 1.0, (ActionEventSpec(0.6, "a"), ActionEventSpec(0.2, "b")))
        with pytest.raises(ValueError):
            ActionSpec("x", 1.0, (ActionEventSpec(1.5, "a"),))
        spec = ActionSpec(
            "x",
            2.0,
            (ActionEventSpec(0.0, "start"), ActionEventSpec(2.0, "end")),
            interruptible_by={"sprint"},
        )
        payload = spec.to_dict()
        assert ActionSpec.from_dict(payload) == spec
        assert ActionEventSpec.from_dict({"offset": 1.5, "name": "e"}) == ActionEventSpec(1.5, "e")
        assert ActionEventSpec(1.5, "e").to_dict() == {"offset": 1.5, "name": "e"}

    def test_unknown_weapon_and_overrides(self):
        with pytest.raises(ValueError):
            actions_for("musket")
        profile = actions_for(
            "smle_no1_mk3",
            reload_kind="detachable_mag",
            overrides={"ads_raise": 0.4, "capacity": 10},
        )
        assert profile.reload_kind == "detachable_mag"
        assert profile.ads_raise == 0.4
        assert profile.reload_spec().event_names()[1] == "mag_release"
        with pytest.raises(ValueError):
            actions_for("smle_no1_mk3", overrides={"ads_raise": 0.9})
        with pytest.raises(ValueError):
            actions_for("smle_no1_mk3", reload_kind="detachable_mag", overrides={"reload_duration": 2.8})
        assert WeaponActionProfile.from_dict(profile.to_dict()) == profile

    @pytest.mark.parametrize(
        ("weapon_id", "overrides"),
        [
            ("smle_no1_mk3", {"weapon_class": "laser"}),
            ("smle_no1_mk3", {"capacity": 0}),
            ("smle_no1_mk3", {"reserve_ammo": -1}),
            ("smle_no1_mk3", {"reload_kind": "magic"}),
            ("smle_no1_mk3", {"reload_duration": 1.0}),
            ("smle_no1_mk3", {"fire_interval": 0.0}),
            ("smle_no1_mk3", {"bolt_cycle": None}),
            ("webley_mk6", {"bolt_cycle": 0.7}),
            ("mills_no5", {"capacity": 1}),
            ("mills_no5", {"reserve_ammo": 1}),
            ("mills_no5", {"reload_kind": "clip"}),
            ("mills_no5", {"reload_duration": 0.1}),
            ("mills_no5", {"bolt_cycle": 0.7}),
            ("mills_no5", {"fire_interval": 0.1}),
            ("smle_no1_mk3", {"sprint_enter": 0.3}),
            ("smle_no1_mk3", {"sprint_out_to_fire": 0.5}),
            ("smle_no1_mk3", {"melee_kind": "spike"}),
            ("smle_no1_mk3", {"melee_duration": 0.0}),
            ("smle_no1_mk3", {"throw_duration": 0.0}),
            ("smle_no1_mk3", {"fuse_seconds": 0.0}),
        ],
    )
    def test_profile_validation_rejections(self, weapon_id, overrides):
        with pytest.raises(ValueError):
            actions_for(weapon_id, overrides=overrides)

    def test_profile_without_grenade_is_valid(self):
        empty_id = actions_for("webley_mk6").to_dict()
        empty_id["weapon_id"] = ""
        with pytest.raises(ValueError):
            WeaponActionProfile(**empty_id)
        profile = _profile_without_grenade()
        assert profile.throw_spec() is None
        assert profile.fuse_spec() is None
        assert "grenade_throw" not in profile.action_specs()
        assert "grenade_fuse" not in profile.action_specs()
        state = WeaponActionState(profile)
        assert state.grenade_block_reason() == "no_grenade"
        assert state.request_grenade() == ActionResult(
            False, "no_grenade", ammo_in_mag=profile.capacity
        )

    def test_state_constructor_validation(self):
        profile = actions_for("webley_mk6")
        with pytest.raises(ValueError):
            WeaponActionState(profile, ammo_in_mag=-1)
        with pytest.raises(ValueError):
            WeaponActionState(profile, ammo_in_mag=profile.capacity + 1)
        with pytest.raises(ValueError):
            WeaponActionState(profile, reserve_ammo=-1)
        state = WeaponActionState(profile, ammo_in_mag=0, reserve_ammo=0, crouched=True)
        assert state.crouched is True
        assert state.ammo_in_mag == 0


class TestFireTimeline:
    def test_bolt_fire_cycle_timeline_and_events(self):
        state = WeaponActionState.for_weapon("smle_no1_mk3")
        assert state.can_fire() is True
        assert state.is_busy() is False
        result = state.request_fire()
        assert result.ok is True
        assert result.started == "bolt_cycle"
        assert result.ammo_in_mag == 9
        assert len(result.events) == 1
        assert result.events[0].name == "fire"
        assert result.events[0].time == 0.0
        assert state.active_kind == "bolt_cycle"
        assert state.fire_block_reason() == "action_busy:bolt_cycle"
        assert state.can_fire() is False
        assert state.step(0.0) == [EmittedEvent(0.0, "bolt_unlock", "bolt_cycle")]
        assert state.step(0.0) == []
        events = state.step(0.72)
        assert _event_names(events) == ["bolt_back", "eject", "bolt_forward", "bolt_lock", "ready"]
        assert events[0].time == pytest.approx(0.72 * 0.22)
        assert events[1].time == pytest.approx(0.72 * 0.28)
        assert events[-1].time == pytest.approx(0.72)
        assert state.active_kind == ""
        assert state.can_fire() is True
        assert state.time == pytest.approx(0.72)

    def test_weapon_empty_and_cooldown_gating(self):
        state = WeaponActionState.for_weapon("webley_mk6", ammo_in_mag=1)
        assert state.request_fire().ok is True
        assert state.ammo_in_mag == 0
        assert state.fire_block_reason() in ("cooldown", "magazine_empty")
        step_events = state.step(0.1)
        assert step_events == []
        assert state.fire_block_reason() == "cooldown"
        state.step(0.5)
        assert state.fire_block_reason() == "magazine_empty"
        assert state.request_fire().reason == "magazine_empty"

    def test_automatic_lmg_fire_interval(self):
        state = WeaponActionState.for_weapon("lewis_gun")
        first = state.request_fire()
        assert first.ok is True
        assert first.started == ""
        assert state.ammo_in_mag == 46
        assert state.request_fire().reason == "cooldown"
        state.step(0.05)
        assert state.request_fire().reason == "cooldown"
        state.step(0.1)
        assert state.can_fire() is True
        second = state.request_fire()
        assert second.ok is True
        assert state.ammo_in_mag == 45

    def test_non_firearm_weapons_cannot_fire(self):
        for weapon_id in ("mills_no5", "pattern_1907_bayonet"):
            state = WeaponActionState.for_weapon(weapon_id)
            result = state.request_fire()
            assert result.ok is False
            assert result.reason == "not_firearm"
            assert state.fire_block_reason() == "not_firearm"

    def test_ads_raise_lower_and_fire_interrupt(self):
        state = WeaponActionState.for_weapon("smle_no1_mk3")
        assert state.request_ads(True).started == "ads_raise"
        assert state.aiming is True
        assert state.request_ads(True).reason == "already_aiming"
        assert state.request_sprint(True).reason == "aiming"
        assert state.aim_block_reason() == ""
        assert state.aim_block_reason() == ""
        events = state.step(0.36)
        assert _event_names(events) == ["ads_raise_start", "ads_raised"]
        assert state.active_kind == ""
        assert state.can_fire() is True
        fire = state.request_fire()
        assert fire.ok is True
        assert fire.started == "bolt_cycle"
        assert state.aiming is True
        blocked_lower = state.request_ads(False)
        assert blocked_lower.ok is False
        assert blocked_lower.reason == "action_busy:bolt_cycle"
        state.step(0.72)
        lower = state.request_ads(False)
        assert lower.ok is True
        assert lower.started == "ads_lower"
        assert state.aiming is False
        raise_again = state.request_ads(True)
        assert raise_again.ok is True
        assert raise_again.cancelled == "ads_lower"
        assert raise_again.started == "ads_raise"
        state.step(0.36)
        lower2 = state.request_ads(False)
        assert lower2.ok is True
        assert lower2.started == "ads_lower"
        assert state.request_ads(False).reason == "not_aiming"
        fire_while_lowering = state.request_fire()
        assert fire_while_lowering.ok is True
        assert fire_while_lowering.cancelled == "ads_lower"
        assert state.aiming is False
        state.step(0.72)
        assert state.request_ads(False).reason == "not_aiming"

    def test_fire_during_ads_raise_cancels_to_hip(self):
        state = WeaponActionState.for_weapon("webley_mk6")
        state.request_ads(True)
        state.step(0.1)
        result = state.request_fire()
        assert result.ok is True
        assert result.cancelled == "ads_raise"
        assert state.aiming is False
        assert state.active_kind == ""

    def test_ads_raise_canceled_by_melee_reload_throw(self):
        for weapon_id in ("smle_no1_mk3", "webley_mk6"):
            state = WeaponActionState.for_weapon(weapon_id)
            state.request_ads(True)
            melee = state.request_melee()
            assert melee.ok is True
            assert melee.cancelled == "ads_raise"
            assert state.aiming is False
            state.step(state.profile.melee_duration)
            state.request_ads(True)
            reload_res = state.request_reload(force=True)
            assert reload_res.ok is True
            assert reload_res.cancelled == "ads_raise"
            assert state.aiming is False
            state.step(state.profile.reload_duration)
            state.request_ads(True)
            throw = state.request_grenade()
            assert throw.ok is True
            assert throw.cancelled == "ads_raise"


class TestSprintAndInterrupts:
    def test_sprint_blocks_and_sprint_out_to_fire(self):
        state = WeaponActionState.for_weapon("smle_no1_mk3")
        start = state.request_sprint(True)
        assert start.ok is True
        assert start.started == "sprint_enter"
        assert state.sprinting is True
        assert state.request_sprint(True).reason == "already_sprinting"
        assert state.fire_block_reason() == "sprinting"
        assert state.request_reload().reason == "sprinting"
        assert state.request_grenade().reason == "sprinting"
        assert state.request_ads(True).reason == "sprinting"
        assert state.request_fire().reason == "sprint_out"
        assert state.active_kind == "sprint_exit"
        assert state.request_fire().reason == "sprint_out"
        events = state.step(state.profile.sprint_out_to_fire)
        assert _event_names(events) == ["sprint_exit_start", "sprint_exited"]
        assert state.sprinting is False
        assert state.can_fire() is True

    def test_sprint_from_idle_and_stop_requests(self):
        state = WeaponActionState.for_weapon("webley_mk6")
        assert state.request_sprint(False).reason == "not_sprinting"
        state.request_sprint(True)
        state.step(state.profile.sprint_enter)
        assert state.active_kind == ""
        assert state.sprinting is True
        fire = state.request_fire()
        assert fire.ok is False
        assert fire.started == "sprint_exit"
        assert fire.cancelled == ""
        assert fire.ready_in == pytest.approx(state.profile.sprint_out_to_fire)
        stop = state.request_sprint(False)
        assert stop.ok is True
        assert stop.reason == "already_exiting"
        assert stop.ready_in > 0.0
        state.step(state.profile.sprint_out_to_fire)
        assert state.sprinting is False

    def test_sprint_stop_cancels_sprint_enter(self):
        state = WeaponActionState.for_weapon("webley_mk6")
        state.request_sprint(True)
        stop = state.request_sprint(False)
        assert stop.ok is True
        assert stop.started == "sprint_exit"
        assert stop.cancelled == "sprint_enter"
        assert stop.ready_in == pytest.approx(state.profile.sprint_out_to_fire)
        state.step(state.profile.sprint_out_to_fire)
        assert state.sprinting is False
        assert state.request_sprint(False).reason == "not_sprinting"

    def test_sprint_blocked_while_crouched(self):
        state = WeaponActionState.for_weapon("smle_no1_mk3", crouched=True)
        assert state.sprint_block_reason() == "crouched"
        assert state.request_sprint(True).reason == "crouched"
        assert state.can_sprint() is False
        state.crouched = False
        assert state.can_sprint() is True

    def test_sprint_cancels_reload_and_bolt_cycle(self):
        state = WeaponActionState.for_weapon("smle_no1_mk3")
        state.request_fire()
        sprint = state.request_sprint(True)
        assert sprint.ok is True
        assert sprint.cancelled == "bolt_cycle"
        state.step(0.2)
        state.step(0.1)
        state.request_fire()
        state.step(0.2)
        state.request_sprint(False)
        state.step(0.4)
        fired = state.request_fire()
        assert fired.ok is True
        reload_res = state.request_reload()
        assert reload_res.ok is True
        assert reload_res.started == "reload"
        sprint_during_reload = state.request_sprint(True)
        assert sprint_during_reload.ok is True
        assert sprint_during_reload.cancelled == "reload"
        assert state.ammo_in_mag == 8
        assert state.active_kind == "sprint_enter"

    def test_actions_block_sprint(self):
        state = WeaponActionState.for_weapon("smle_no1_mk3")
        state.request_melee()
        assert state.sprint_block_reason() == "action_busy:melee"
        assert state.request_sprint(True).reason == "action_busy:melee"
        assert state.fire_block_reason() == "action_busy:melee"

    def test_melee_from_sprint_and_cancels_actions(self):
        state = WeaponActionState.for_weapon("smle_no1_mk3")
        state.request_sprint(True)
        melee = state.request_melee()
        assert melee.ok is True
        assert melee.cancelled == "sprint_enter"
        assert state.sprinting is False
        assert state.active_kind == "melee"
        state.step(state.profile.melee_duration)
        assert state.active_kind == ""
        state.request_sprint(True)
        state.step(state.profile.sprint_enter)
        melee_idle = state.request_melee()
        assert melee_idle.ok is True
        assert melee_idle.cancelled == "sprint"
        state.step(state.profile.melee_duration)
        state.request_reload(force=True)
        melee_reload = state.request_melee()
        assert melee_reload.ok is True
        assert melee_reload.cancelled == "reload"
        state.step(state.profile.melee_duration)
        state.request_ads(True)
        melee_ads = state.request_melee()
        assert melee_ads.cancelled == "ads_raise"
        state.step(state.profile.melee_duration)
        state.request_fire()
        melee_bolt = state.request_melee()
        assert melee_bolt.cancelled == "bolt_cycle"
        state.step(state.profile.melee_duration)
        first = state.request_melee()
        assert first.ok is True
        second = state.request_melee()
        assert second.ok is False
        assert second.reason == "action_busy:melee"

    def test_grenade_throw_fuse_and_blocks(self):
        state = WeaponActionState.for_weapon("mills_no5")
        throw = state.request_grenade()
        assert throw.ok is True
        assert throw.started == "grenade_throw"
        assert state.fire_block_reason() == "not_firearm"
        assert state.request_grenade().reason == "action_busy:grenade_throw"
        assert state.request_melee().reason == "action_busy:grenade_throw"
        assert state.request_reload().reason == "cannot_reload"
        assert state.aim_block_reason() == "action_busy:grenade_throw"
        assert state.request_ads(True).reason == "action_busy:grenade_throw"
        assert state.sprint_block_reason() == "action_busy:grenade_throw"
        events = state.step(0.75)
        assert _event_names(events)[-1] == "ready"
        assert state.fuse_active is True
        assert state.request_grenade().reason == "fuse_active"
        fuse_events = state.step(4.0)
        names = _event_names(fuse_events)
        assert names[0] == "fuse_start"
        assert "fuse_warning" in names
        assert names[-1] == "detonate"
        assert state.fuse_active is False
        assert state.grenades_detonated == 1
        assert state.request_grenade().ok is True

    def test_grenade_charge_cancels_ads_and_bolt_but_not_reload(self):
        state = WeaponActionState.for_weapon("smle_no1_mk3")
        state.request_ads(True)
        throw = state.request_grenade()
        assert throw.ok is True
        assert throw.cancelled == "ads_raise"
        state.step(state.profile.throw_duration + state.profile.fuse_seconds)
        assert state.grenades_detonated == 1
        state.request_fire()
        state.step(0.1)
        throw_bolt = state.request_grenade()
        assert throw_bolt.ok is True
        assert throw_bolt.cancelled == "bolt_cycle"
        state.step(state.profile.throw_duration + state.profile.fuse_seconds)
        state.request_reload(force=True)
        blocked = state.request_grenade()
        assert blocked.ok is False
        assert blocked.reason == "action_busy:reload"

    def test_concurrent_fuse_and_active_action(self):
        state = WeaponActionState.for_weapon("smle_no1_mk3")
        state.request_grenade()
        state.step(state.profile.throw_duration)
        assert state.fuse_active is True
        reload_res = state.request_reload(force=True)
        assert reload_res.ok is True
        events = state.step(5.0)
        names = _event_names(events)
        assert "detonate" in names
        assert "ready" in names
        assert state.grenades_detonated == 1
        assert state.active_kind == ""
        times = [event.time for event in events]
        assert times == sorted(times)


class TestReloadsAndContent:
    def test_rifle_reload_refills_from_reserve(self):
        state = WeaponActionState.for_weapon("smle_no1_mk3", ammo_in_mag=7, reserve_ammo=2)
        result = state.request_reload()
        assert result.ok is True
        assert result.started == "reload"
        assert state.active_kind == "reload"
        assert state.can_fire() is False
        assert state.request_reload().reason == "action_busy:reload"
        events = state.step(0.5)
        assert _event_names(events) == ["reload_start", "clip_in"]
        remaining = state.step(state.profile.reload_duration - 0.5 + 0.01)
        assert _event_names(remaining)[-1] == "ready"
        assert state.ammo_in_mag == 9
        assert state.reserve_ammo == 0
        assert state.request_reload().reason == "no_reserve"
        assert state.can_reload() is False

    def test_reload_full_and_force(self):
        state = WeaponActionState.for_weapon("webley_mk6")
        assert state.request_reload().reason == "magazine_full"
        assert state.reload_block_reason() == "magazine_full"
        forced = state.request_reload(force=True)
        assert forced.ok is True
        state.step(state.profile.reload_duration)
        assert state.ammo_in_mag == 6
        assert state.reserve_ammo == 18

    def test_reload_canceled_by_melee_loses_progress(self):
        state = WeaponActionState.for_weapon("smle_no1_mk3", ammo_in_mag=0, reserve_ammo=10)
        state.request_reload()
        state.step(1.0)
        melee = state.request_melee()
        assert melee.ok is True
        assert melee.cancelled == "reload"
        state.step(state.profile.melee_duration)
        assert state.ammo_in_mag == 0
        assert state.reserve_ammo == 10

    def test_reload_blocked_by_melee_and_throw_blocks_reload(self):
        state = WeaponActionState.for_weapon("smle_no1_mk3", ammo_in_mag=0)
        state.request_melee()
        blocked = state.request_reload()
        assert blocked.ok is False
        assert blocked.reason == "action_busy:melee"
        state.step(state.profile.melee_duration)
        state.request_grenade()
        blocked_throw = state.request_reload()
        assert blocked_throw.reason == "action_busy:grenade_throw"
        state.step(state.profile.throw_duration + state.profile.fuse_seconds)

    def test_shotgun_shell_incremental_reload(self):
        profile = _shotgun_profile()
        state = WeaponActionState(profile, ammo_in_mag=0, reserve_ammo=2)
        assert state.request_reload().ok is True
        state.step(0.5)
        assert state.ammo_in_mag == 1
        assert state.reserve_ammo == 1
        assert state.request_reload().ok is True
        state.step(0.5)
        assert state.ammo_in_mag == 2
        assert state.reserve_ammo == 0
        assert state.request_reload().reason == "no_reserve"
        full_state = WeaponActionState(profile, ammo_in_mag=2, reserve_ammo=1)
        assert full_state.request_reload().reason == "magazine_full"
        assert full_state.request_reload(force=True).ok is True
        full_state.step(0.5)
        assert full_state.ammo_in_mag == 2
        assert full_state.reserve_ammo == 1
        fired = full_state.request_fire()
        assert fired.ok is True
        assert full_state.ammo_in_mag == 1
        full_state.step(0.5)
        assert full_state.can_fire() is True

    def test_shotgun_shell_with_empty_reserve_does_not_change_ammo(self):
        profile = _shotgun_profile()
        state = WeaponActionState(profile, ammo_in_mag=0, reserve_ammo=0)
        assert state.request_reload().reason == "no_reserve"

    def test_custom_semi_auto_profile_fires_without_bolt_action(self):
        data = actions_for("webley_mk6").to_dict()
        data.update({"weapon_id": "custom_sidearm"})
        state = WeaponActionState(WeaponActionProfile(**data))
        assert state.request_fire().started == ""
        assert state.active_kind == ""


class TestSnapshotAndStepEdges:
    def test_snapshot_round_trip_mid_bolt_and_continued_timeline(self):
        state = WeaponActionState.for_weapon("smle_no1_mk3")
        state.request_fire()
        state.step(0.1)
        raw = json.loads(json.dumps(state.snapshot()))
        restored = WeaponActionState.from_snapshot(raw)
        assert restored.snapshot() == state.snapshot()
        left = state.step(0.7)
        right = restored.step(0.7)
        assert left == right
        assert restored.snapshot() == state.snapshot()
        assert state.ammo_in_mag == 9

    def test_snapshot_round_trip_with_fuse_and_failed_schema(self):
        state = WeaponActionState.for_weapon("stielhandgranate_m1917")
        state.request_grenade()
        state.step(0.5)
        restored = WeaponActionState.from_snapshot(state.snapshot())
        assert restored.snapshot() == state.snapshot()
        left = state.step(5.0)
        right = restored.step(5.0)
        assert left == right
        assert state.grenades_detonated == 1
        assert restored.grenades_detonated == 1
        with pytest.raises(ValueError):
            WeaponActionState.from_snapshot({"schema": "wrong"})

    def test_snapshot_without_runs_and_with_crouched(self):
        state = WeaponActionState.for_weapon("lewis_gun", crouched=True)
        raw = state.snapshot()
        assert raw["active"] is None
        assert raw["fuse"] is None
        restored = WeaponActionState.from_snapshot(raw)
        assert restored.snapshot() == state.snapshot()

    def test_step_validation_and_zero_step(self):
        state = WeaponActionState.for_weapon("webley_mk6")
        with pytest.raises(ValueError):
            state.step(-0.1)
        with pytest.raises(ValueError):
            state.step("0.1")
        state.request_ads(True)
        assert _event_names(state.step(0.0)) == ["ads_raise_start"]
        assert state.step(0.0) == []

    def test_step_across_multiple_actions_and_fuse(self):
        state = WeaponActionState.for_weapon("mills_no5")
        state.request_grenade()
        events = state.step(10.0)
        names = _event_names(events)
        assert names[0] == "throw_start"
        assert "grenade_release" in names
        assert "fuse_start" in names
        assert "fuse_warning" in names
        assert names[-1] == "detonate"
        assert state.grenades_detonated == 1
        assert state.time == pytest.approx(10.0)
        times = [event.time for event in events]
        assert times == sorted(times)

    def test_query_helpers_and_cancel_raise_to_lower(self):
        state = WeaponActionState.for_weapon("smle_no1_mk3")
        assert state.can_aim() is True
        assert state.can_melee() is True
        assert state.can_throw_grenade() is True
        state.request_sprint(True)
        assert state.can_sprint() is False
        assert state.sprint_block_reason() == "already_sprinting"
        state.request_sprint(False)
        state.step(state.profile.sprint_out_to_fire)
        assert state.request_ads(True).ok is True
        state.step(0.05)
        events = state.step(0.0)
        assert events == []
        lower = state.request_ads(False)
        assert lower.ok is True
        assert lower.cancelled == "ads_raise"
        assert lower.started == "ads_lower"
        state.step(state.profile.ads_lower)
        assert state.can_aim() is True

    def test_zero_step_with_fuse_only(self):
        state = WeaponActionState.for_weapon("mills_no5")
        state.request_grenade()
        state.step(0.75)
        assert state.fuse_active is True
        first = state.step(0.0)
        assert _event_names(first) == ["fuse_start"]
        second = state.step(0.0)
        assert second == []
        assert state.active is None
        assert state.fuse is not None

    def test_step_guard_raises_if_timeline_does_not_converge(self):
        state = WeaponActionState.for_weapon("smle_no1_mk3")
        state.request_ads(True)
        state._next_run_time = lambda run: state.time  # type: ignore[method-assign]
        with pytest.raises(RuntimeError, match="did not converge"):
            state.step(0.5)

    def test_snapshot_action_without_end_event(self):
        state = WeaponActionState.for_weapon("smle_no1_mk3")
        snapshot = state.snapshot()
        custom = ActionSpec(
            "ads_raise",
            2.0,
            (ActionEventSpec(0.0, "ads_raise_start"),),
            interruptible_by=frozenset({"reload"}),
        )
        snapshot["active"] = {
            "spec": custom.to_dict(),
            "started_at": 0.0,
            "event_index": 0,
        }
        restored = WeaponActionState.from_snapshot(snapshot)
        events = restored.step(0.5)
        assert _event_names(events) == ["ads_raise_start"]
        assert restored.active_kind == "ads_raise"
        done = restored.step(2.0)
        assert done == []
        assert restored.active_kind == ""

    def test_result_and_event_helpers(self):
        result = ActionResult(True, "ok", "reload", "ads_raise", 1.2, 5, ())
        assert result.ok is True
        assert result.ammo_in_mag == 5
        event = EmittedEvent(1.0, "ready", "reload")
        assert event.action == "reload"
        assert event.time == 1.0
        assert event.name == "ready"
