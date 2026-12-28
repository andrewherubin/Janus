"""Unit tests - deterministic WW1 heavy-simulation movement and traversal."""

from __future__ import annotations

import json
from pathlib import Path

import pytest
from core import ww1_movement as movement
from core.ww1_movement import (
    CAPSULE_DIAMETER_M,
    CAPSULE_RADIUS_M,
    FLOOR_SNAP_M,
    MAX_FLOOR_ANGLE_DEG,
    MAX_STAMINA,
    ActiveTraversal,
    MovementActionResult,
    MovementState,
    MovementStepResult,
    TraversalPlan,
    capsule_profile,
    classify_traversal,
    effective_handling_time,
    movement_speed,
    plan_traversal,
    traversal_rule,
    validate_traversal_geometry,
    weapon_handling_multiplier,
)

ROOT = Path(__file__).resolve().parents[4]


class TestConstantsAndHelpers:
    def test_constants_match_standards_manifest(self):
        standards = json.loads(
            (ROOT / "docs" / "design" / "ww1_standards.json").read_text(encoding="utf-8")
        )
        move = standards["movement"]
        assert movement.WALK_SPEED_MPS == move["walk_speed_m_s"]
        assert movement.CROUCH_SPEED_MPS == move["crouch_speed_m_s"]
        assert movement.SPRINT_SPEED_MPS == move["sprint_speed_m_s"]
        assert movement.WEAPON_HANDLING_MULTIPLIER == move["weapon_handling_multiplier"]
        assert move["sprint_while_aiming"] is False
        assert move["sprint_while_crouched"] is False
        assert move["jump_enabled"] is True
        assert movement.MAX_STAMINA == move["max_stamina"] == 180.0
        assert movement.SPRINT_DRAIN_PER_S == move["sprint_drain_per_s"] == 9.0
        assert movement.SPRINT_RECOVERY_PER_S == move["sprint_recovery_per_s"] == 18.0
        assert movement.SPRINT_EXHAUST_COOLDOWN_S == move["sprint_exhaust_cooldown_s"] == 1.0
        assert movement.SPRINT_MIN_START_STAMINA == move["sprint_min_start_stamina"] == 5.0
        assert movement.AIM_RECOVERY_MULTIPLIER == move["aim_recovery_multiplier"] == 0.75
        assert movement.CROUCH_RECOVERY_MULTIPLIER == move["crouch_recovery_multiplier"] == 0.9
        assert movement.STEP_HEIGHT_M == move["step_height_m"] == 0.55
        assert movement.JUMP_VELOCITY_MPS == move["jump_velocity_m_s"] == 5.7
        assert movement.JUMP_GRAVITY_MPS2 == move["jump_gravity_m_s2"] == 16.5
        assert movement.JUMP_COYOTE_S == move["jump_coyote_s"] == 0.1
        assert movement.JUMP_BUFFER_S == move["jump_buffer_s"] == 0.1
        assert movement.jump_apex_height() == pytest.approx(move["jump_apex_m"], abs=1e-5)
        constants = movement.movement_constants()
        assert constants["capsule_radius_m"] == move["capsule_radius_m"] == 0.3
        assert constants["capsule_diameter_m"] == move["capsule_diameter_m"] == 0.6
        assert constants["floor_snap_m"] == move["floor_snap_m"] == 0.35
        assert constants["max_floor_angle_deg"] == move["max_floor_angle_deg"] == 46.0
        assert constants["fall_safe_height_m"] == move["fall_safe_height_m"] == 1.8
        assert constants["fall_damage_per_m"] == move["fall_damage_per_m"] == 14.0
        assert constants["fall_damage_max"] == move["fall_damage_max"] == 60.0
        assert constants["fall_damage_min_health"] == move["fall_damage_min_health"] == 1.0
        assert move["upper_level_walkable"] is True
        assert move["step_off_ledges_allowed"] is True

    def test_fall_damage_curve_and_validation(self):
        assert movement.fall_damage(0.0) == 0.0
        assert movement.fall_damage(0.9) == 0.0
        assert movement.fall_damage(1.8) == 0.0
        assert movement.fall_damage(2.4) == pytest.approx((2.4 - 1.8) * 14.0)
        assert movement.fall_damage(2.9) == pytest.approx((2.9 - 1.8) * 14.0)
        assert movement.fall_damage(8.0) == 60.0
        assert movement.fall_damage(8.0) == movement.FALL_DAMAGE_MAX
        with pytest.raises(ValueError):
            movement.fall_damage(-0.1)
        with pytest.raises(ValueError):
            movement.fall_damage("1.0")
        with pytest.raises(ValueError):
            movement.fall_damage(float("nan"))

    def test_movement_speed_multipliers(self):
        assert movement_speed() == 2.4
        assert movement_speed("stand") == 2.4
        assert movement_speed("crouch") == 1.4
        assert movement_speed("stand", aiming=True) == pytest.approx(2.4 * 0.62)
        assert movement_speed("crouch", aiming=True) == pytest.approx(1.4 * 0.62)
        assert movement_speed("stand", sprinting=True) == 4.2
        assert movement_speed("stand", sprinting=True, aiming=True) == 0.0
        assert movement_speed("crouch", sprinting=True) == 0.0
        assert movement_speed("stand", sprinting=True, traversing=True) == 0.0
        assert movement_speed("stand", traversing=True) == 0.0
        with pytest.raises(ValueError):
            movement_speed("prone")
        with pytest.raises(ValueError):
            movement_speed(None)

    def test_handling_multiplier_and_capsule_profile(self):
        assert weapon_handling_multiplier() == 1.25
        assert effective_handling_time(0.4) == pytest.approx(0.5)
        for bad in (0.0, -1.0, "0.4", True, float("nan")):
            with pytest.raises(ValueError):
                effective_handling_time(bad)
        profile = capsule_profile()
        assert profile["radius_m"] == CAPSULE_RADIUS_M == 0.3
        assert profile["diameter_m"] == CAPSULE_DIAMETER_M == 0.6
        assert profile["floor_snap_m"] == FLOOR_SNAP_M == 0.35
        assert profile["max_floor_angle_deg"] == MAX_FLOOR_ANGLE_DEG == 46.0
        assert profile["weapon_handling_multiplier"] == 1.25
        assert profile["step_height_m"] == 0.55
        assert profile["jump_enabled"] is True
        assert profile["jump_velocity_m_s"] == 5.7
        assert profile["jump_gravity_m_s2"] == 16.5
        assert profile["jump_apex_m"] == pytest.approx(movement.jump_apex_height())
        assert 0.85 <= profile["jump_apex_m"] <= 1.1
        assert profile["fall_safe_height_m"] == 1.8
        assert profile["fall_damage_per_m"] == 14.0
        assert profile["fall_damage_max"] == 60.0
        assert profile["fall_damage_min_health"] == 1.0


class TestTraversalRules:
    def test_plan_durations_and_costs(self):
        vault = plan_traversal("vault", height_m=0.8, clearance_m=1.0, gap_m=1.0, floor_angle_deg=10)
        assert vault.duration == pytest.approx(0.55 + 0.35 * 0.8)
        assert vault.stamina_cost == pytest.approx(4.0 + 3.0 * 0.8)
        assert vault.capsule_radius_m == 0.3
        assert TraversalPlan.from_dict(vault.to_dict()) == vault

        mantle = plan_traversal("mantle", height_m=1.2)
        assert mantle.duration == pytest.approx(0.85 + 0.30 * 1.2)
        assert mantle.stamina_cost == pytest.approx(6.0 + 4.0 * 1.2)

        climb = plan_traversal("climb", height_m=2.0)
        assert climb.duration == pytest.approx(1.10 + 0.35 * 2.0)
        assert climb.stamina_cost == pytest.approx(10.0 + 5.0 * 2.0)

        ladder = plan_traversal("ladder", height_m=2.2, has_ladder=True)
        assert ladder.duration == pytest.approx(0.35 + 0.40 + 2.2 / 1.1)
        assert ladder.stamina_cost == pytest.approx(3.0 + 1.5 * 2.2)

    def test_ladder_requires_support(self):
        with pytest.raises(ValueError):
            plan_traversal("ladder", height_m=2.0, has_ladder=False)
        with pytest.raises(ValueError):
            traversal_rule("slide")

    @pytest.mark.parametrize(
        ("kind", "kwargs"),
        [
            ("vault", {"height_m": 0.2}),
            ("vault", {"height_m": 1.3}),
            ("vault", {"height_m": 0.8, "gap_m": -0.1}),
            ("vault", {"height_m": 0.8, "gap_m": 1.7}),
            ("vault", {"height_m": 0.8, "clearance_m": 0.5}),
            ("vault", {"height_m": 0.8, "floor_angle_deg": 47.0}),
            ("vault", {"height_m": 0.8, "floor_angle_deg": -1.0}),
            ("mantle", {"height_m": 0.5}),
            ("mantle", {"height_m": 2.1}),
            ("climb", {"height_m": 1.2}),
            ("climb", {"height_m": 3.5}),
            ("ladder", {"height_m": 6.5, "has_ladder": True}),
            ("vault", {"height_m": "0.8"}),
        ],
    )
    def test_invalid_geometry_rejected(self, kind, kwargs):
        with pytest.raises(ValueError):
            validate_traversal_geometry(kind, **kwargs)

    def test_classify_traversal(self):
        assert classify_traversal(0.2) == "step"
        assert classify_traversal(0.35) == "step"
        assert classify_traversal(0.5) == "vault"
        assert classify_traversal(0.5, gap_m=1.6) == "vault"
        assert classify_traversal(0.5, gap_m=1.7) == "blocked"
        assert classify_traversal(1.3, gap_m=0.5) == "mantle"
        assert classify_traversal(1.3, gap_m=0.7) == "blocked"
        assert classify_traversal(2.0, gap_m=0.7) == "climb"
        assert classify_traversal(2.0, gap_m=0.9) == "blocked"
        assert classify_traversal(2.0, has_ladder=True) == "ladder"
        assert classify_traversal(7.0, has_ladder=True) == "blocked"
        assert classify_traversal(0.5, clearance_m=0.5) == "blocked"
        assert classify_traversal(0.5, floor_angle_deg=47.0) == "blocked"
        assert classify_traversal(0.5, floor_angle_deg=46.0) == "vault"
        with pytest.raises(ValueError):
            classify_traversal(-0.1)
        with pytest.raises(ValueError):
            classify_traversal(0.5, gap_m=-0.1)
        with pytest.raises(ValueError):
            classify_traversal("0.5")
        with pytest.raises(ValueError):
            classify_traversal(0.5, clearance_m="1")


class TestMovementStateRequests:
    def test_constructor_validation_and_coercion(self):
        with pytest.raises(ValueError):
            MovementState(stance="prone")
        with pytest.raises(ValueError):
            MovementState(stamina=-1.0)
        with pytest.raises(ValueError):
            MovementState(stamina=MAX_STAMINA + 1.0)
        with pytest.raises(ValueError):
            MovementState(x="0")
        state = MovementState(aiming=True, sprinting=True, stance="crouch")
        assert state.sprinting is False
        assert state.aiming is True
        assert state.stance == "crouch"
        assert state.current_speed() == pytest.approx(1.4 * 0.62)

    def test_crouch_and_aim_requests(self):
        state = MovementState()
        assert state.request_crouch(True).action == "crouch"
        assert state.request_crouch(True).reason == "already_crouched"
        assert state.current_speed() == 1.4
        assert state.request_crouch(False).action == "stand"
        assert state.request_crouch(False).reason == "already_standing"
        assert state.request_aim(True).action == "aim"
        assert state.request_aim(True).reason == "already_aiming"
        assert state.aiming is True
        assert state.can_sprint() is False
        assert state.request_sprint(True).reason == "aiming"
        assert state.request_aim(False).action == "lower_aim"
        assert state.request_aim(False).reason == "not_aiming"
        assert state.aiming is False

    def test_sprint_requests_and_blocks(self):
        state = MovementState()
        assert state.can_sprint() is True
        assert state.request_sprint(False).reason == "not_sprinting"
        assert state.request_sprint(True).action == "sprint_start"
        assert state.sprinting is True
        assert state.request_sprint(True).reason == "already_sprinting"
        assert state.current_speed() == 4.2
        assert state.request_sprint(False).action == "sprint_stop"
        assert state.sprinting is False

        crouched = MovementState(stance="crouch")
        assert crouched.sprint_block_reason() == "crouched"
        assert crouched.request_sprint(True).reason == "crouched"

        cooldown = MovementState()
        cooldown.sprint_cooldown = 1.0
        assert cooldown.request_sprint(True).reason == "cooldown"

        tired = MovementState(stamina=3.0)
        assert tired.request_sprint(True).reason == "exhausted"

        sprinting = MovementState(sprinting=True)
        assert sprinting.request_crouch(True).cancelled == "sprint"
        assert sprinting.sprinting is False
        sprinting2 = MovementState(sprinting=True)
        aiming = sprinting2.request_aim(True)
        assert aiming.cancelled == "sprint"
        assert sprinting2.sprinting is False

    def test_traversal_requests_and_blocks(self):
        state = MovementState(sprinting=True, aiming=True)
        state.sprinting = True
        result = state.request_traversal("vault", height_m=0.6, gap_m=0.5)
        assert result.ok is True
        assert result.action == "vault"
        assert result.cancelled == "sprint+aim"
        assert result.duration == pytest.approx(0.55 + 0.35 * 0.6)
        assert result.stamina_cost == pytest.approx(4.0 + 3.0 * 0.6)
        assert state.sprinting is False
        assert state.aiming is False
        assert state.traversal_active == "vault"
        assert state.stamina == pytest.approx(MAX_STAMINA - result.stamina_cost)
        assert state.current_speed() == 0.0
        assert state.request_traversal("vault", height_m=0.6).reason == "busy"
        assert state.request_crouch(True).reason == "traversal"
        assert state.request_aim(True).reason == "traversal"
        assert state.request_sprint(True).reason == "traversal"
        assert state.request_jump().ok is False
        assert state.request_jump().reason == "traversal"

        jumping = MovementState()
        jump = jumping.request_jump()
        assert jump.ok is True
        assert jump.action == "jump"
        assert jump.duration == 0.0
        assert jump.stamina_cost == 0.0
        jumping.request_aim(True)
        assert jumping.request_jump().reason == "aiming"
        jumping.request_aim(False)
        jumping.request_crouch(True)
        assert jumping.request_jump().reason == "crouched"
        jumping.request_crouch(False)
        assert jumping.request_jump().ok is True

        exhausted = MovementState(stamina=0.0)
        assert exhausted.request_traversal("vault", height_m=0.6).reason == "exhausted"
        state.step(5.0)
        assert state.traversal_active == ""
        with pytest.raises(ValueError):
            state.request_traversal("vault", height_m=0.2)

    def test_traversal_cancelled_single_action_strings(self):
        sprinting = MovementState(sprinting=True)
        res = sprinting.request_traversal("vault", height_m=0.6)
        assert res.cancelled == "sprint"
        aiming = MovementState(aiming=True)
        res2 = aiming.request_traversal("vault", height_m=0.6)
        assert res2.cancelled == "aim"
        plain = MovementState()
        assert plain.request_traversal("vault", height_m=0.6).cancelled == ""


class TestMovementStep:
    def test_step_validation_and_stationary_recovery(self):
        state = MovementState(stamina=50.0)
        with pytest.raises(ValueError):
            state.step(-0.1)
        with pytest.raises(ValueError):
            state.step("1")
        result = state.step(1.0)
        assert result.distance == 0.0
        assert result.dx == 0.0
        assert result.dz == 0.0
        assert result.stamina == pytest.approx(68.0)
        assert result.time == pytest.approx(1.0)
        assert result.traversal_active == ""
        assert result.traversal_completed == ""
        assert result.sprint_exhausted is False
        with pytest.raises(ValueError):
            state.step(1.0, move_x="1")
        with pytest.raises(ValueError):
            state.step(1.0, move_z=float("inf"))

    def test_walk_crouch_aim_movement_and_clamping(self):
        state = MovementState()
        result = state.step(1.0, move_x=1.0, move_z=0.0)
        assert result.distance == pytest.approx(2.4)
        assert result.dx == pytest.approx(2.4)
        assert result.speed == pytest.approx(2.4)
        assert state.x == pytest.approx(2.4)

        state2 = MovementState()
        partial = state2.step(1.0, move_x=0.5, move_z=0.0)
        assert partial.distance == pytest.approx(1.2)

        state3 = MovementState()
        clamped = state3.step(1.0, move_x=3.0, move_z=4.0)
        assert clamped.distance == pytest.approx(2.4)
        assert state3.x == pytest.approx(2.4 * 0.6)
        assert state3.z == pytest.approx(2.4 * 0.8)

        crouched = MovementState(stance="crouch")
        result_crouch = crouched.step(2.0, move_x=0.0, move_z=1.0)
        assert result_crouch.distance == pytest.approx(2.8)

        aiming = MovementState(aiming=True)
        result_aim = aiming.step(1.0, move_x=1.0)
        assert result_aim.distance == pytest.approx(2.4 * 0.62)

        state_cooldown = MovementState()
        state_cooldown.sprint_cooldown = 0.5
        state_cooldown.step(0.2)
        assert state_cooldown.sprint_cooldown == pytest.approx(0.3)
        state_cooldown.step(0.5)
        assert state_cooldown.sprint_cooldown == 0.0

    def test_sprint_drain_exhaustion_and_recovery(self):
        state = MovementState()
        state.request_sprint(True)
        fast = state.step(1.0, move_x=1.0)
        assert fast.sprinting is True
        assert fast.distance == pytest.approx(4.2)
        assert fast.stamina == pytest.approx(171.0)
        full_sprint = state.step(19.0, move_x=1.0)
        assert full_sprint.sprint_exhausted is True
        assert full_sprint.sprinting is False
        assert full_sprint.distance == pytest.approx(4.2 * 19.0)
        assert full_sprint.stamina == pytest.approx(0.0)
        assert state.sprint_cooldown == pytest.approx(1.0)
        assert state.sprint_block_reason() == "cooldown"

        exhaust = MovementState(stamina=4.5, sprinting=True)
        out = exhaust.step(1.0, move_x=1.0)
        assert out.sprint_exhausted is True
        assert out.sprinting is False
        sprint_time = 4.5 / 9.0
        leftover = 1.0 - sprint_time
        assert out.distance == pytest.approx(4.2 * sprint_time + 2.4 * leftover)
        assert out.stamina == pytest.approx(18.0 * leftover)
        assert exhaust.sprint_cooldown == pytest.approx(1.0 - leftover)
        assert exhaust.sprint_block_reason() == "cooldown"
        exhaust.step(0.5)
        assert exhaust.sprint_cooldown == 0.0
        assert exhaust.stamina >= 5.0
        assert exhaust.request_sprint(True).ok is True

    def test_exhaustion_at_exact_step_end_and_zero_stamina_sprint(self):
        exact = MovementState(stamina=9.0, sprinting=True)
        out = exact.step(1.0, move_x=1.0)
        assert out.sprint_exhausted is True
        assert out.distance == pytest.approx(4.2)
        assert out.stamina == 0.0
        assert exact.sprint_cooldown == pytest.approx(1.0)
        assert out.speed == pytest.approx(2.4)

        zero = MovementState(stamina=0.0, sprinting=True)
        result = zero.step(0.5, move_x=1.0)
        assert result.sprint_exhausted is True
        assert result.distance == pytest.approx(2.4 * 0.5)
        assert result.stamina == pytest.approx(18.0 * 0.5)
        assert zero.sprint_cooldown == pytest.approx(1.0 - 0.5)

    def test_recovery_multipliers(self):
        aiming = MovementState(stamina=50.0, aiming=True)
        res = aiming.step(1.0)
        assert res.stamina == pytest.approx(50.0 + 18.0 * 0.75)
        crouched = MovementState(stamina=50.0, stance="crouch")
        res2 = crouched.step(1.0)
        assert res2.stamina == pytest.approx(50.0 + 18.0 * 0.9)
        full = MovementState(stamina=MAX_STAMINA - 1.0)
        res3 = full.step(1.0)
        assert res3.stamina == MAX_STAMINA

    def test_traversal_step_and_completion_with_remaining_time(self):
        state = MovementState()
        plan = state.request_traversal("vault", height_m=0.6)
        assert state.step(0.5, move_x=1.0).traversal_active == "vault"
        assert state.step(0.5, move_x=1.0).traversal_completed == "vault"
        assert state.traversal_active == ""
        assert state.time == pytest.approx(1.0)
        remaining = 1.0 - plan.duration
        assert state.x == pytest.approx(2.4 * remaining)
        assert state.stamina == pytest.approx(
            MAX_STAMINA - plan.stamina_cost + 18.0 * remaining
        )
        assert capsule_profile()["radius_m"] == 0.3

    def test_snapshot_round_trip_and_invalid_schema(self):
        state = MovementState(stance="crouch", stamina=50.0, x=1.0, z=2.0, aiming=True)
        state.request_traversal("mantle", height_m=1.2)
        state.step(0.3, move_x=1.0)
        raw = json.loads(json.dumps(state.snapshot()))
        restored = MovementState.from_snapshot(raw)
        assert restored.snapshot() == state.snapshot()
        left = state.step(1.5, move_x=1.0, move_z=0.5)
        right = restored.step(1.5, move_x=1.0, move_z=0.5)
        assert left == right
        assert restored.snapshot() == state.snapshot()
        with pytest.raises(ValueError):
            MovementState.from_snapshot({"schema": "wrong"})

    def test_snapshot_without_traversal(self):
        state = MovementState(sprinting=True)
        raw = state.snapshot()
        assert raw["traversal"] is None
        restored = MovementState.from_snapshot(raw)
        assert restored.snapshot() == state.snapshot()
        traversal = ActiveTraversal(
            plan=plan_traversal("vault", height_m=0.6), started_at=1.0
        )
        assert ActiveTraversal.from_dict(traversal.to_dict()) == traversal

    def test_step_clears_invalid_sprint_state(self):
        state = MovementState()
        state.sprinting = True
        state.aiming = True
        result = state.step(0.1, move_x=1.0)
        assert state.sprinting is False
        assert result.sprinting is False
        assert result.distance == pytest.approx(2.4 * 0.62 * 0.1)

    def test_result_dataclasses_expose_fields(self):
        action = MovementActionResult(True, "", "vault", "sprint", 0.8, 6.0)
        assert action.duration == 0.8
        step = MovementStepResult(1.0, 1.0, 0.0, 1.0, 2.4, 90.0, "stand", False, False, "", "", False)
        assert step.stamina == 90.0
        assert step.sprinting is False
