class_name WW1ActionTimeline
extends RefCounted

## Pure deterministic heavy-simulation action timelines for the WW1 bolt-action
## rifles (SMLE No.1 MkIII and Gewehr 98). No scene tree, nodes or engine state.
## Weapon handling, ADS/raise/lower, sprint gates, bolt cycle, reloads,
## interrupt/cancel rules, input buffering and event ordering live here so
## animation, FX and audio consume events rather than timers.

const WEAPON_SMLE := "smle_no1_mk3"
const WEAPON_G98 := "gewehr_98"

const HIP_FOV_DEG := 74.0
const ADS_FOV_DEG := 48.0
const ADS_EYE_RELIEF_M := 0.20
const SPRINT_FOV_ADD_DEG := 4.0
const SPRINT_FOV_BLEND_S := 0.25

## Canonical heavy-simulation numbers derived from docs/design/ww1_standards.json.
## ADS raise 0.30-0.42 s, lower 0.24-0.34 s, sprint enter <= 0.25 s,
## sprint-out-to-fire <= 0.45 s, bolt cycle 0.60-0.85 s,
## SMLE detachable magazine 2.0-2.6 s, G98 stripper clip 2.4-3.0 s.
const ADS_RAISE_S := 0.36
const ADS_LOWER_S := 0.29
const SPRINT_ENTER_S := 0.22
const SPRINT_OUT_S := 0.36
const SPRINT_OUT_TO_FIRE_S := 0.40
const BOLT_CYCLE_S := 0.72
const BOLT_UNLOCK_S := 0.15
const BOLT_BACK_S := 0.21
const BOLT_FORWARD_S := 0.19
const BOLT_LOCK_S := 0.17
const BOLT_LIFT_DEG := 62.0
const BOLT_TRAVEL_M := 0.085

const FIRE_DURATION_S := 0.10
const SHOT_FIRED_OFFSET_S := 0.04

const RELOAD_SMLE_S := 2.45
const RELOAD_G98_S := 2.62
const SMLE_INTERRUPT_WINDOW_S := 0.22
const G98_INTERRUPT_WINDOW_S := 0.26
const SMLE_MAG_DROP_M := 0.14

const INPUT_BUFFER_S := 0.18
const BAYONET_THRUST_S := 0.45
const BAYONET_HIT_OPEN_S := 0.15
const BAYONET_HIT_CLOSE_S := 0.22
const BAYONET_LUNGE_M := 0.32
const GRENADE_RELEASE_S := 0.62
const GRENADE_THROW_S := 0.95

const WALK_SPEED_M_S := 2.4
const CROUCH_SPEED_M_S := 1.4
const SPRINT_SPEED_M_S := 4.2
const WEAPON_HANDLING_MULTIPLIER := 1.25

const EVENT_HOOKS := {
	"trigger_pull": {"fx": "", "audio": "trigger_pull"},
	"shot_fired": {"fx": "muzzle_flash,smoke,recoil_kick", "audio": "rifle_shot"},
	"ads_raise_start": {"fx": "ads_pose_raise", "audio": "cloth_rustle"},
	"ads_ready": {"fx": "", "audio": ""},
	"ads_lower_start": {"fx": "ads_pose_lower", "audio": "cloth_rustle"},
	"sprint_enter_start": {"fx": "sprint_carry_lower", "audio": "cloth_rustle"},
	"sprint_entered": {"fx": "sprint_carry", "audio": ""},
	"sprint_exit_start": {"fx": "sprint_carry_raise", "audio": "cloth_rustle"},
	"sprint_out_ready": {"fx": "rifle_raised", "audio": ""},
	"sprint_denied": {"fx": "", "audio": ""},
	"bolt_cycle_start": {"fx": "bolt_hand_grab", "audio": "bolt_handle"},
	"bolt_unlock": {"fx": "bolt_lift", "audio": "bolt_unlock"},
	"bolt_back": {"fx": "bolt_back", "audio": "bolt_back"},
	"casing_eject": {"fx": "casing_eject", "audio": "casing_tinkle"},
	"bolt_forward": {"fx": "bolt_forward", "audio": "bolt_forward"},
	"bolt_lock": {"fx": "bolt_lock", "audio": "bolt_lock"},
	"reload_start": {"fx": "reload_pose", "audio": "reload_handle"},
	"reload_queued": {"fx": "", "audio": ""},
	"bolt_open": {"fx": "bolt_open", "audio": "bolt_back"},
	"mag_release": {"fx": "mag_release", "audio": "mag_release"},
	"mag_drop": {"fx": "mag_drop", "audio": "mag_drop"},
	"mag_fetch": {"fx": "mag_fetch", "audio": "mag_fetch"},
	"mag_insert": {"fx": "mag_insert", "audio": "mag_insert"},
	"mag_seated": {"fx": "mag_seat", "audio": "mag_seat"},
	"clip_guide": {"fx": "clip_guide", "audio": "clip_guide"},
	"clip_insert": {"fx": "clip_insert", "audio": "clip_insert"},
	"round_push": {"fx": "round_push", "audio": "round_push"},
	"clip_eject": {"fx": "clip_eject", "audio": "clip_eject"},
	"reload_ready": {"fx": "reload_ready", "audio": "reload_ready"},
	"reload_cancelled": {"fx": "reload_cancel", "audio": "reload_cancel"},
	"reload_committed": {"fx": "", "audio": ""},
	"fire_denied": {"fx": "", "audio": ""},
	"dry_click": {"fx": "", "audio": "dry_click"},
	"buffer_expired": {"fx": "", "audio": ""},
	"cancel_denied": {"fx": "", "audio": ""},
	"bayonet_start": {"fx": "bayonet_lunge", "audio": "bayonet_swing"},
	"bayonet_hit_open": {"fx": "bayonet_hit_window_open", "audio": ""},
	"bayonet_hit_close": {"fx": "bayonet_hit_window_close", "audio": ""},
	"bayonet_end": {"fx": "", "audio": ""},
	"grenade_start": {"fx": "grenade_reach", "audio": "cloth_rustle"},
	"grenade_pin_pull": {"fx": "grenade_pin_pull", "audio": "pin_pull"},
	"grenade_release": {"fx": "grenade_release", "audio": ""},
	"grenade_end": {"fx": "", "audio": ""},
}

var weapon_id: String = WEAPON_SMLE
var spec: Dictionary = {}
var clock: float = 0.0
var state: String = "hip"
var state_t: float = 0.0
var state_duration: float = INF
var aim_blend: float = 0.0
var sprint_blend: float = 0.0
var crouched: bool = false

var _events: Array[Dictionary] = []
var _schedule: Array = []
var _cursor: int = 0
var _aim_requested: bool = false
var _sprint_requested: bool = false
var _input_ads: bool = false
var _input_sprint: bool = false
var _bolt_ready: bool = true
var _rounds: int = 0
var _aim_from: float = 0.0
var _sprint_from: float = 0.0
var _pending_reload: bool = false
var _pending_sprint: bool = false
var _pending_fire: bool = false
var _pending_fire_source: String = ""
var _buffered_active: bool = false
var _buffer_remaining: float = 0.0
var _reload_prev_bolt_ready: bool = true
var _round_push_emitted: int = 0


func _init(p_weapon_id: String = WEAPON_SMLE, initial_rounds: int = -1) -> void:
	weapon_id = p_weapon_id
	spec = timeline_for(p_weapon_id)
	_rounds = int(spec["magazine_capacity"]) if initial_rounds < 0 else clampi(initial_rounds, 0, int(spec["magazine_capacity"]))


static func timeline_for(p_weapon_id: String) -> Dictionary:
	var is_smle := p_weapon_id == WEAPON_SMLE
	if not is_smle and p_weapon_id != WEAPON_G98:
		push_error("unknown WW1 rifle: %s" % p_weapon_id)
		return {}
	var display_name := "Lee-Enfield SMLE No.1 MkIII" if is_smle else "Gewehr 98"
	var faction := "british_commonwealth" if is_smle else "german_empire"
	var capacity := 10 if is_smle else 5
	var reload_type := "detachable_magazine" if is_smle else "stripper_clip"
	var bolt_phases := _bolt_phases_spec(is_smle)
	var bolt_events := _bolt_events_spec()
	var fire_events := [
		{"t": SHOT_FIRED_OFFSET_S, "event": "shot_fired", "fx": "muzzle_flash,smoke,recoil_kick", "audio": "rifle_shot"},
	]
	var reload_phases := _smle_reload_phases() if is_smle else _g98_reload_phases()
	var reload_events := _smle_reload_events() if is_smle else _g98_reload_events()
	var reload_duration := RELOAD_SMLE_S if is_smle else RELOAD_G98_S
	var interrupt_window := SMLE_INTERRUPT_WINDOW_S if is_smle else G98_INTERRUPT_WINDOW_S
	var bayonet_events := [
		{"t": 0.0, "event": "bayonet_start", "fx": "bayonet_lunge", "audio": "bayonet_swing"},
		{"t": BAYONET_HIT_OPEN_S, "event": "bayonet_hit_open", "fx": "bayonet_hit_window_open", "audio": ""},
		{"t": BAYONET_HIT_CLOSE_S, "event": "bayonet_hit_close", "fx": "bayonet_hit_window_close", "audio": ""},
		{"t": BAYONET_THRUST_S, "event": "bayonet_end", "fx": "", "audio": ""},
	]
	var grenade_events := [
		{"t": 0.0, "event": "grenade_start", "fx": "grenade_reach", "audio": "cloth_rustle"},
		{"t": 0.28, "event": "grenade_pin_pull", "fx": "grenade_pin_pull", "audio": "pin_pull"},
		{"t": GRENADE_RELEASE_S, "event": "grenade_release", "fx": "grenade_release", "audio": ""},
		{"t": GRENADE_THROW_S, "event": "grenade_end", "fx": "", "audio": ""},
	]
	return {
		"schema": "janus-ww1-action-timeline-v1",
		"weapon_id": p_weapon_id,
		"display_name": display_name,
		"faction": faction,
		"magazine_capacity": capacity,
		"reload_type": reload_type,
		"needs_manual_bolt": true,
		"hip_fov_deg": HIP_FOV_DEG,
		"ads_fov_deg": ADS_FOV_DEG,
		"ads_eye_relief_m": ADS_EYE_RELIEF_M,
		"sprint_fov_add_deg": SPRINT_FOV_ADD_DEG,
		"sprint_fov_blend_s": SPRINT_FOV_BLEND_S,
		"ads_raise_s": ADS_RAISE_S,
		"ads_lower_s": ADS_LOWER_S,
		"sprint_enter_s": SPRINT_ENTER_S,
		"sprint_out_s": SPRINT_OUT_S,
		"sprint_out_to_fire_s": SPRINT_OUT_TO_FIRE_S,
		"bolt_cycle_s": BOLT_CYCLE_S,
		"bolt_lift_deg": BOLT_LIFT_DEG,
		"bolt_travel_m": BOLT_TRAVEL_M,
		"bolt_phases": bolt_phases,
		"bolt_events": bolt_events,
		"fire": {"duration_s": FIRE_DURATION_S, "shot_time_s": SHOT_FIRED_OFFSET_S, "events": fire_events},
		"reload": {
			"type": reload_type,
			"duration_s": reload_duration,
			"interrupt_window_s": interrupt_window,
			"phases": reload_phases,
			"events": reload_events,
		},
		"bayonet": {
			"duration_s": BAYONET_THRUST_S,
			"hit_window_s": [BAYONET_HIT_OPEN_S, BAYONET_HIT_CLOSE_S],
			"lunge_m": BAYONET_LUNGE_M,
			"events": bayonet_events,
		},
		"grenade": {
			"duration_s": GRENADE_THROW_S,
			"release_time_s": GRENADE_RELEASE_S,
			"events": grenade_events,
		},
		"input_buffer_s": INPUT_BUFFER_S,
		"movement": {
			"mode": "heavy_simulation",
			"walk_speed_m_s": WALK_SPEED_M_S,
			"crouch_speed_m_s": CROUCH_SPEED_M_S,
			"sprint_speed_m_s": SPRINT_SPEED_M_S,
			"sprint_while_aiming": false,
			"sprint_while_crouched": false,
			"weapon_handling_multiplier": WEAPON_HANDLING_MULTIPLIER,
		},
	}


static func _phase_defs(entries: Array) -> Array:
	var out: Array = []
	var t := 0.0
	for entry in entries:
		var d: Dictionary = entry
		var dur: float = float(d["duration"])
		var p: Dictionary = d.duplicate(true)
		p["t0"] = t
		p["t1"] = t + dur
		out.append(p)
		t += dur
	return out


static func _smle_reload_phases() -> Array:
	return _phase_defs([
		{"id": "bolt_open", "duration": 0.28},
		{"id": "mag_release", "duration": 0.16},
		{"id": "mag_drop", "duration": 0.30},
		{"id": "mag_fetch", "duration": 0.38},
		{"id": "mag_insert", "duration": 0.46},
		{"id": "mag_seat", "duration": 0.16},
		{"id": "bolt_close", "duration": 0.36},
		{"id": "ready", "duration": 0.35},
	])


static func _g98_reload_phases() -> Array:
	return _phase_defs([
		{"id": "bolt_open", "duration": 0.36},
		{"id": "clip_guide", "duration": 0.34},
		{"id": "clip_insert", "duration": 0.38},
		{"id": "round_push", "duration": 0.44},
		{"id": "clip_eject", "duration": 0.28},
		{"id": "bolt_close", "duration": 0.44},
		{"id": "ready", "duration": 0.38},
	])


static func _smle_reload_events() -> Array:
	var ev: Array = [
		{"t": 0.0, "event": "reload_start", "fx": "reload_pose", "audio": "reload_handle"},
		{"t": 0.14, "event": "bolt_unlock", "fx": "bolt_lift", "audio": "bolt_unlock"},
		{"t": 0.28, "event": "bolt_back", "fx": "bolt_back", "audio": "bolt_back"},
		{"t": 0.28, "event": "bolt_open", "fx": "bolt_open", "audio": ""},
		{"t": 0.44, "event": "mag_release", "fx": "mag_release", "audio": "mag_release"},
		{"t": 0.74, "event": "mag_drop", "fx": "mag_drop", "audio": "mag_drop"},
		{"t": 1.12, "event": "mag_fetch", "fx": "mag_fetch", "audio": "mag_fetch"},
		{"t": 1.58, "event": "mag_insert", "fx": "mag_insert", "audio": "mag_insert"},
		{"t": 1.74, "event": "mag_seated", "fx": "mag_seat", "audio": "mag_seat"},
		{"t": 1.92, "event": "bolt_forward", "fx": "bolt_forward", "audio": "bolt_forward"},
		{"t": 2.10, "event": "bolt_lock", "fx": "bolt_lock", "audio": "bolt_lock"},
		{"t": RELOAD_SMLE_S, "event": "reload_ready", "fx": "reload_ready", "audio": "reload_ready"},
	]
	return ev


static func _g98_reload_events() -> Array:
	var ev: Array = [
		{"t": 0.0, "event": "reload_start", "fx": "reload_pose", "audio": "reload_handle"},
		{"t": 0.18, "event": "bolt_unlock", "fx": "bolt_lift", "audio": "bolt_unlock"},
		{"t": 0.36, "event": "bolt_back", "fx": "bolt_back", "audio": "bolt_back"},
		{"t": 0.36, "event": "bolt_open", "fx": "bolt_open", "audio": ""},
		{"t": 0.70, "event": "clip_guide", "fx": "clip_guide", "audio": "clip_guide"},
		{"t": 1.08, "event": "clip_insert", "fx": "clip_insert", "audio": "clip_insert"},
	]
	for i in range(5):
		ev.append({
			"t": 1.08 + 0.44 * float(i + 1) / 5.0,
			"event": "round_push",
			"fx": "round_push",
			"audio": "round_push",
			"data": {"round_index": i + 1, "total": 5},
		})
	ev.append({"t": 1.80, "event": "clip_eject", "fx": "clip_eject", "audio": "clip_eject"})
	ev.append({"t": 2.02, "event": "bolt_forward", "fx": "bolt_forward", "audio": "bolt_forward"})
	ev.append({"t": 2.24, "event": "bolt_lock", "fx": "bolt_lock", "audio": "bolt_lock"})
	ev.append({"t": RELOAD_G98_S, "event": "reload_ready", "fx": "reload_ready", "audio": "reload_ready"})
	return ev


static func _bolt_phases_spec(is_smle: bool) -> Array:
	var _unused := is_smle
	return _phase_defs([
		{"id": "unlock", "duration": BOLT_UNLOCK_S, "events": ["bolt_unlock"]},
		{"id": "pull_back", "duration": BOLT_BACK_S, "events": ["bolt_back", "casing_eject"]},
		{"id": "push_forward", "duration": BOLT_FORWARD_S, "events": ["bolt_forward"]},
		{"id": "lock", "duration": BOLT_LOCK_S, "events": ["bolt_lock"]},
	])


static func _bolt_events_spec() -> Array:
	return [
		{"t": 0.0, "event": "bolt_cycle_start", "fx": "bolt_hand_grab", "audio": "bolt_handle"},
		{"t": BOLT_UNLOCK_S, "event": "bolt_unlock", "fx": "bolt_lift", "audio": "bolt_unlock"},
		{"t": BOLT_UNLOCK_S + BOLT_BACK_S, "event": "bolt_back", "fx": "bolt_back", "audio": "bolt_back"},
		{"t": BOLT_UNLOCK_S + BOLT_BACK_S, "event": "casing_eject", "fx": "casing_eject", "audio": "casing_tinkle"},
		{"t": BOLT_UNLOCK_S + BOLT_BACK_S + BOLT_FORWARD_S, "event": "bolt_forward", "fx": "bolt_forward", "audio": "bolt_forward"},
		{"t": BOLT_CYCLE_S, "event": "bolt_lock", "fx": "bolt_lock", "audio": "bolt_lock"},
	]


func _emit(name: String, data: Dictionary = {}) -> void:
	var hooks: Dictionary = EVENT_HOOKS.get(name, {})
	var ev: Dictionary = {
		"t": clock,
		"event": name,
		"state": state,
		"weapon": weapon_id,
		"fx": str(hooks.get("fx", "")),
		"audio": str(hooks.get("audio", "")),
		"data": data.duplicate(true),
	}
	_events.append(ev)


func events() -> Array:
	return _events.duplicate(true)


func drain_events() -> Array:
	var out: Array = _events.duplicate(true)
	_events.clear()
	return out


func clear_events() -> void:
	_events.clear()


func _set_state(new_state: String, duration: float, schedule: Array = []) -> void:
	state = new_state
	state_t = 0.0
	state_duration = duration
	_schedule = schedule
	_cursor = 0


func _begin_hip() -> void:
	aim_blend = 0.0
	sprint_blend = 0.0
	_set_state("hip", INF)


func _begin_ads_raise() -> void:
	_aim_from = aim_blend
	_emit("ads_raise_start", {"aim_from": _aim_from})
	_set_state("ads_raise", ADS_RAISE_S)
	_update_blends()


func _begin_ads_lower() -> void:
	_aim_from = aim_blend
	_emit("ads_lower_start", {"aim_from": _aim_from})
	_set_state("ads_lower", ADS_LOWER_S)
	_update_blends()


func _begin_sprint_enter() -> void:
	_pending_sprint = false
	_sprint_from = sprint_blend
	_emit("sprint_enter_start", {"sprint_from": _sprint_from})
	_set_state("sprint_enter", SPRINT_ENTER_S)
	_update_blends()


func _begin_sprint_out() -> void:
	_sprint_from = sprint_blend
	_emit("sprint_exit_start", {"sprint_from": _sprint_from})
	_set_state("sprint_out", SPRINT_OUT_S)
	_update_blends()


func _begin_fire(meta: Dictionary = {}) -> void:
	_clear_buffer()
	_pending_fire = false
	_pending_fire_source = ""
	_emit("trigger_pull", {"buffered": bool(meta.get("buffered", false)), "source": str(meta.get("source", ""))})
	var schedule: Array = []
	var spec_events: Array = (spec["fire"] as Dictionary)["events"] as Array
	for item in spec_events:
		var d: Dictionary = (item as Dictionary).duplicate(true)
		if not d.has("data"):
			d["data"] = {}
		(d["data"] as Dictionary)["buffered"] = bool(meta.get("buffered", false))
		(d["data"] as Dictionary)["source"] = str(meta.get("source", ""))
		schedule.append(d)
	_set_state("fire", FIRE_DURATION_S, schedule)


func _begin_bolt_cycle() -> void:
	_emit("bolt_cycle_start", {})
	var schedule: Array = []
	for item in (spec["bolt_events"] as Array):
		if float((item as Dictionary)["t"]) <= 0.000001:
			continue
		schedule.append((item as Dictionary).duplicate(true))
	_set_state("bolt_cycle", BOLT_CYCLE_S, schedule)


func _begin_reload() -> void:
	_pending_reload = false
	_reload_prev_bolt_ready = _bolt_ready
	_bolt_ready = false
	_round_push_emitted = 0
	var reload: Dictionary = spec["reload"] as Dictionary
	var schedule: Array = []
	for item in (reload["events"] as Array):
		if float((item as Dictionary)["t"]) <= 0.000001:
			continue
		schedule.append((item as Dictionary).duplicate(true))
	_emit("reload_start", {"type": str(reload["type"])})
	_set_state("reload", float(reload["duration_s"]), schedule)


func _begin_action(action_name: String) -> void:
	var def: Dictionary = spec[action_name] as Dictionary
	_emit("%s_start" % action_name, {})
	var schedule: Array = []
	for item in (def["events"] as Array):
		if float((item as Dictionary)["t"]) <= 0.000001:
			continue
		schedule.append((item as Dictionary).duplicate(true))
	_set_state(action_name, float(def["duration_s"]), schedule)


func _buffer_fire() -> void:
	_buffered_active = true
	_buffer_remaining = INPUT_BUFFER_S


func _clear_buffer() -> void:
	_buffered_active = false
	_buffer_remaining = 0.0


func _emit_scheduled(item: Dictionary) -> void:
	var name: String = str(item["event"])
	var data: Dictionary = item.get("data", {}) as Dictionary
	if name == "round_push":
		_round_push_emitted += 1
	elif name == "shot_fired":
		_rounds = maxi(0, _rounds - 1)
		_bolt_ready = false
		data = data.duplicate(true)
		data["rounds_after"] = _rounds
		data["weapon"] = weapon_id
	elif name == "bolt_lock":
		_bolt_ready = true
	_emit(name, data)


func _update_blends() -> void:
	if state == "ads_raise":
		var p := clampf(state_t / maxf(0.0001, ADS_RAISE_S), 0.0, 1.0)
		aim_blend = clampf(_aim_from + (1.0 - _aim_from) * p, 0.0, 1.0)
	elif state == "ads_lower":
		var p2 := clampf(state_t / maxf(0.0001, ADS_LOWER_S), 0.0, 1.0)
		aim_blend = clampf(_aim_from * (1.0 - p2), 0.0, 1.0)
	elif state == "sprint_enter":
		var p3 := clampf(state_t / maxf(0.0001, SPRINT_ENTER_S), 0.0, 1.0)
		sprint_blend = clampf(_sprint_from + (1.0 - _sprint_from) * p3, 0.0, 1.0)
	elif state == "sprint_out":
		var p4 := clampf(state_t / maxf(0.0001, SPRINT_OUT_S), 0.0, 1.0)
		sprint_blend = clampf(_sprint_from * (1.0 - p4), 0.0, 1.0)


func _on_state_end() -> void:
	match state:
		"ads_raise":
			aim_blend = 1.0
			_set_state("ads", INF)
			_emit("ads_ready", {})
			_consume_ready_buffer()
		"ads_lower":
			aim_blend = 0.0
			if _pending_reload:
				_begin_reload()
			elif _pending_sprint:
				_begin_sprint_enter()
			else:
				_begin_hip()
				_consume_ready_buffer()
		"sprint_enter":
			sprint_blend = 1.0
			_set_state("sprint", INF)
			_emit("sprint_entered", {})
		"sprint_out":
			sprint_blend = 0.0
			_emit("sprint_out_ready", {})
			if _pending_fire:
				_begin_fire({"source": _pending_fire_source if _pending_fire_source != "" else "sprint_out", "buffered": true})
			elif _aim_requested:
				_begin_ads_raise()
			else:
				_begin_hip()
		"fire", "bolt_cycle", "bayonet", "grenade":
			_finish_action_to_ready()
		"reload":
			_rounds = int(spec["magazine_capacity"])
			_bolt_ready = true
			_finish_action_to_ready()


func _consume_ready_buffer() -> void:
	if _buffered_active and _bolt_ready and _rounds > 0:
		_begin_fire({"source": "buffered", "buffered": true})


func _finish_action_to_ready() -> void:
	if _buffered_active:
		if _bolt_ready and _rounds > 0:
			var src := "buffered"
			_begin_fire({"source": src, "buffered": true})
			return
		_clear_buffer()
	if _aim_requested:
		if aim_blend >= 0.999:
			_set_state("ads", INF)
			_emit("ads_ready", {})
		else:
			_begin_ads_raise()
	else:
		if aim_blend > 0.001:
			_begin_ads_lower()
		else:
			_begin_hip()


func _can_start_fire() -> bool:
	return (state == "hip" or state == "ads") and _bolt_ready and _rounds > 0


func request_ads(pressed: bool) -> Dictionary:
	_aim_requested = pressed
	if pressed:
		match state:
			"hip":
				_begin_ads_raise()
				return {"accepted": true, "reason": ""}
			"ads", "ads_raise":
				return {"accepted": true, "reason": ""}
			"ads_lower":
				_begin_ads_raise()
				return {"accepted": true, "reason": ""}
			"sprint", "sprint_enter":
				_begin_sprint_out()
				return {"accepted": true, "reason": "queued_after_sprint"}
			"fire", "bolt_cycle", "reload", "sprint_out", "bayonet", "grenade":
				return {"accepted": true, "reason": "queued"}
		return {"accepted": true, "reason": ""}
	match state:
		"ads":
			_begin_ads_lower()
		"ads_raise":
			_begin_ads_lower()
		_:
			pass
	return {"accepted": true, "reason": ""}


func request_sprint(pressed: bool) -> Dictionary:
	if not pressed:
		_sprint_requested = false
		if state == "sprint" or state == "sprint_enter":
			_begin_sprint_out()
			return {"accepted": true, "reason": ""}
		return {"accepted": true, "reason": ""}
	if crouched:
		_sprint_requested = false
		_emit("sprint_denied", {"reason": "crouched"})
		return {"accepted": false, "reason": "crouched"}
	if _aim_requested or state == "ads" or state == "ads_raise":
		_sprint_requested = false
		_emit("sprint_denied", {"reason": "aiming"})
		return {"accepted": false, "reason": "aiming"}
	match state:
		"hip":
			_sprint_requested = true
			_begin_sprint_enter()
			return {"accepted": true, "reason": ""}
		"sprint", "sprint_enter":
			_sprint_requested = true
			return {"accepted": true, "reason": ""}
		"sprint_out":
			_sprint_requested = false
			return {"accepted": false, "reason": "sprint_out"}
		"ads_lower":
			if _pending_reload:
				_sprint_requested = false
				_emit("sprint_denied", {"reason": "reloading"})
				return {"accepted": false, "reason": "reloading"}
			_sprint_requested = true
			_pending_sprint = true
			return {"accepted": true, "reason": "queued"}
		"reload":
			var window: float = float((spec["reload"] as Dictionary)["interrupt_window_s"])
			if state_t < window:
				_cancel_reload("sprint")
				_sprint_requested = true
				_begin_sprint_enter()
				return {"accepted": true, "reason": "reload_interrupted"}
			_sprint_requested = false
			_emit("sprint_denied", {"reason": "reload_committed"})
			return {"accepted": false, "reason": "reload_committed"}
		_:
			_sprint_requested = false
			_emit("sprint_denied", {"reason": "busy"})
			return {"accepted": false, "reason": "busy"}


func request_fire() -> Dictionary:
	if state == "hip" or state == "ads":
		if _rounds <= 0:
			_emit("dry_click", {"weapon": weapon_id})
			_emit("fire_denied", {"reason": "empty"})
			return {"accepted": false, "reason": "empty"}
		if not _bolt_ready:
			_emit("fire_denied", {"reason": "needs_bolt_cycle"})
			return {"accepted": false, "reason": "needs_bolt_cycle"}
		_begin_fire({"source": "trigger", "buffered": false})
		return {"accepted": true, "reason": ""}
	match state:
		"sprint", "sprint_enter":
			if _rounds <= 0:
				_emit("fire_denied", {"reason": "empty"})
				return {"accepted": false, "reason": "empty"}
			if not _bolt_ready:
				_emit("fire_denied", {"reason": "needs_bolt_cycle"})
				return {"accepted": false, "reason": "needs_bolt_cycle"}
			_pending_fire = true
			_pending_fire_source = "sprint_out"
			if state == "sprint":
				_begin_sprint_out()
			return {"accepted": true, "reason": "buffered_sprint_out", "buffered": true}
		"sprint_out":
			_pending_fire = true
			_pending_fire_source = "sprint_out"
			return {"accepted": true, "reason": "buffered_sprint_out", "buffered": true}
		"ads_raise", "ads_lower", "bolt_cycle", "reload":
			if _rounds <= 0:
				_emit("fire_denied", {"reason": "empty"})
				return {"accepted": false, "reason": "empty"}
			if not _bolt_ready and state != "reload" and state != "bolt_cycle":
				_emit("fire_denied", {"reason": "needs_bolt_cycle"})
				return {"accepted": false, "reason": "needs_bolt_cycle"}
			_buffer_fire()
			return {"accepted": true, "reason": "buffered", "buffered": true}
		_:
			_emit("fire_denied", {"reason": "busy"})
			return {"accepted": false, "reason": "busy"}


func request_bolt_cycle() -> Dictionary:
	match state:
		"hip", "ads":
			if _bolt_ready:
				return {"accepted": false, "reason": "bolt_ready"}
			_begin_bolt_cycle()
			return {"accepted": true, "reason": ""}
		_:
			return {"accepted": false, "reason": "busy"}


func request_reload() -> Dictionary:
	match state:
		"hip":
			if _rounds >= int(spec["magazine_capacity"]):
				return {"accepted": false, "reason": "mag_full"}
			_begin_reload()
			return {"accepted": true, "reason": ""}
		"ads", "ads_raise", "ads_lower":
			if _rounds >= int(spec["magazine_capacity"]):
				return {"accepted": false, "reason": "mag_full"}
			if state == "ads_lower":
				_pending_reload = true
				_emit("reload_queued", {"reason": "lowering"})
				return {"accepted": true, "reason": "lowering"}
			_pending_reload = true
			_emit("reload_queued", {"reason": "lowering"})
			_begin_ads_lower()
			return {"accepted": true, "reason": "lowering"}
		_:
			return {"accepted": false, "reason": "busy"}


func request_cancel() -> Dictionary:
	match state:
		"reload":
			var window: float = float((spec["reload"] as Dictionary)["interrupt_window_s"])
			if state_t < window:
				_cancel_reload("cancel")
				_begin_hip()
				return {"accepted": true, "reason": ""}
			_emit("cancel_denied", {"reason": "reload_committed"})
			return {"accepted": false, "reason": "reload_committed"}
		"ads", "ads_raise", "ads_lower":
			_aim_requested = false
			if state == "ads":
				_begin_ads_lower()
			elif state == "ads_raise":
				_begin_ads_lower()
			return {"accepted": true, "reason": ""}
		"sprint", "sprint_enter":
			_sprint_requested = false
			_begin_sprint_out()
			return {"accepted": true, "reason": ""}
		"bayonet", "grenade":
			_emit("cancel_denied", {"reason": "committed"})
			return {"accepted": false, "reason": "committed"}
	if _buffered_active:
		_clear_buffer()
		return {"accepted": true, "reason": ""}
	return {"accepted": false, "reason": "nothing_to_cancel"}


func _cancel_reload(source: String) -> void:
	var reload: Dictionary = spec["reload"] as Dictionary
	var phase_id := _phase_id_at(reload["phases"] as Array, state_t)
	_emit("reload_cancelled", {"phase": phase_id, "elapsed": state_t, "source": source})
	_bolt_ready = _reload_prev_bolt_ready
	_pending_reload = false
	_pending_sprint = false
	_clear_buffer()
	_round_push_emitted = 0


func request_bayonet() -> Dictionary:
	match state:
		"hip", "ads":
			_begin_action("bayonet")
			return {"accepted": true, "reason": ""}
		_:
			return {"accepted": false, "reason": "busy"}


func request_grenade() -> Dictionary:
	match state:
		"hip", "ads":
			_begin_action("grenade")
			return {"accepted": true, "reason": ""}
		_:
			return {"accepted": false, "reason": "busy"}


func set_crouched(value: bool) -> void:
	crouched = value


func _advance(dt: float) -> void:
	var remaining: float = maxf(0.0, dt)
	var guard: int = 0
	while remaining > 1e-9 and guard < 512:
		guard += 1
		var boundary: float = state_duration
		if _cursor < _schedule.size():
			boundary = minf(boundary, float((_schedule[_cursor] as Dictionary)["t"]))
		if _buffered_active:
			boundary = minf(boundary, state_t + _buffer_remaining)
		var wait: float = boundary - state_t
		if wait <= 1e-9:
			while _cursor < _schedule.size() and float((_schedule[_cursor] as Dictionary)["t"]) <= state_t + 1e-7:
				_emit_scheduled(_schedule[_cursor] as Dictionary)
				_cursor += 1
			if state_t >= state_duration - 1e-7 and state_duration < INF:
				_on_state_end()
				continue
			if _buffered_active and _buffer_remaining <= 1e-9:
				_buffered_active = false
				_buffer_remaining = 0.0
				_emit("buffer_expired", {"state": state})
				continue
			if _cursor >= _schedule.size() and state_duration >= INF and not _buffered_active:
				break
			continue
		var sub: float = minf(remaining, wait)
		state_t += sub
		clock += sub
		remaining -= sub
		if _buffered_active:
			_buffer_remaining = maxf(0.0, _buffer_remaining - sub)
		_update_blends()
		if _buffered_active and _buffer_remaining <= 1e-9:
			_buffered_active = false
			_buffer_remaining = 0.0
			_emit("buffer_expired", {"state": state})


func step(delta: float, input: Dictionary = {}) -> Dictionary:
	if input.has("crouched"):
		set_crouched(bool(input["crouched"]))
	if input.has("ads"):
		var ads_value: bool = bool(input["ads"])
		if ads_value != _input_ads:
			_input_ads = ads_value
			request_ads(ads_value)
	if input.has("sprint"):
		var sprint_value: bool = bool(input["sprint"])
		if sprint_value != _input_sprint:
			_input_sprint = sprint_value
			request_sprint(sprint_value)
	if bool(input.get("fire", false)):
		request_fire()
	if bool(input.get("reload", false)):
		request_reload()
	if bool(input.get("bolt_cycle", false)):
		request_bolt_cycle()
	if bool(input.get("cancel", false)):
		request_cancel()
	if bool(input.get("bayonet", false)):
		request_bayonet()
	if bool(input.get("grenade", false)):
		request_grenade()
	_advance(maxf(0.0, delta))
	return current_state()


func _phase_at(phases: Array, t: float) -> Dictionary:
	if phases.is_empty():
		return {}
	var last: Dictionary = phases[phases.size() - 1] as Dictionary
	for item in phases:
		var p: Dictionary = item as Dictionary
		if t < float(p["t1"]) - 1e-9:
			return p
	return last


func _phase_id_at(phases: Array, t: float) -> String:
	var p: Dictionary = _phase_at(phases, t)
	return str(p.get("id", ""))


func _phase_progress(p: Dictionary, t: float) -> float:
	if p.is_empty():
		return 0.0
	var t0: float = float(p["t0"])
	var t1: float = float(p["t1"])
	return clampf((t - t0) / maxf(0.000001, t1 - t0), 0.0, 1.0)


static func _smooth01(x: float) -> float:
	var c: float = clampf(x, 0.0, 1.0)
	return c * c * (3.0 - 2.0 * c)


func _bolt_cycle_visuals() -> Dictionary:
	var phases: Array = spec["bolt_phases"] as Array
	var p: Dictionary = _phase_at(phases, state_t)
	var prog: float = _phase_progress(p, state_t)
	var pid: String = str(p.get("id", "unlock"))
	var lift := 0.0
	var travel := 0.0
	match pid:
		"unlock":
			lift = BOLT_LIFT_DEG * _smooth01(prog)
		"pull_back":
			lift = BOLT_LIFT_DEG
			travel = BOLT_TRAVEL_M * _smooth01(prog)
		"push_forward":
			lift = BOLT_LIFT_DEG
			travel = BOLT_TRAVEL_M * (1.0 - _smooth01(prog))
		"lock":
			lift = BOLT_LIFT_DEG * (1.0 - _smooth01(prog))
	return {"lift": lift, "travel": travel, "phase": pid, "progress": prog}


func _reload_visuals() -> Dictionary:
	var out: Dictionary = {
		"phase": "",
		"progress": 0.0,
		"bolt_lift": 0.0,
		"bolt_travel": 0.0,
		"mag_drop": 0.0,
		"clip_visible": false,
		"clip_stage": "",
		"clip_progress": 0.0,
		"clip_rounds_pushed": 0,
		"reload_pose": 0.0,
	}
	if state != "reload":
		return out
	var reload: Dictionary = spec["reload"] as Dictionary
	var phases: Array = reload["phases"] as Array
	var p: Dictionary = _phase_at(phases, state_t)
	var pid: String = str(p.get("id", ""))
	var prog: float = _phase_progress(p, state_t)
	out["phase"] = pid
	out["progress"] = prog
	var duration: float = float(reload["duration_s"])
	var in_blend: float = _smooth01(clampf(state_t / 0.16, 0.0, 1.0))
	var out_blend: float = _smooth01(clampf((duration - state_t) / 0.22, 0.0, 1.0))
	out["reload_pose"] = minf(in_blend, out_blend)
	match pid:
		"bolt_open":
			if prog < 0.5:
				out["bolt_lift"] = BOLT_LIFT_DEG * _smooth01(prog * 2.0)
			else:
				out["bolt_lift"] = BOLT_LIFT_DEG
				out["bolt_travel"] = BOLT_TRAVEL_M * _smooth01((prog - 0.5) * 2.0)
		"bolt_close":
			if prog < 0.5:
				out["bolt_lift"] = BOLT_LIFT_DEG
				out["bolt_travel"] = BOLT_TRAVEL_M * (1.0 - _smooth01(prog * 2.0))
			else:
				out["bolt_lift"] = BOLT_LIFT_DEG * (1.0 - _smooth01((prog - 0.5) * 2.0))
		"mag_release":
			out["bolt_lift"] = BOLT_LIFT_DEG
			out["bolt_travel"] = BOLT_TRAVEL_M
		"mag_drop":
			out["bolt_lift"] = BOLT_LIFT_DEG
			out["bolt_travel"] = BOLT_TRAVEL_M
			out["mag_drop"] = SMLE_MAG_DROP_M * _smooth01(prog)
		"mag_fetch":
			out["bolt_lift"] = BOLT_LIFT_DEG
			out["bolt_travel"] = BOLT_TRAVEL_M
			out["mag_drop"] = SMLE_MAG_DROP_M
		"mag_insert":
			out["bolt_lift"] = BOLT_LIFT_DEG
			out["bolt_travel"] = BOLT_TRAVEL_M
			out["mag_drop"] = SMLE_MAG_DROP_M * (1.0 - _smooth01(prog))
		"mag_seat":
			out["bolt_lift"] = BOLT_LIFT_DEG
			out["bolt_travel"] = BOLT_TRAVEL_M
		"clip_guide", "clip_insert", "round_push", "clip_eject":
			out["bolt_lift"] = BOLT_LIFT_DEG
			out["bolt_travel"] = BOLT_TRAVEL_M
			out["clip_visible"] = true
			out["clip_stage"] = pid
			out["clip_progress"] = prog
			if pid == "round_push":
				out["clip_rounds_pushed"] = roundi(prog * 5.0)
			elif pid == "clip_eject":
				out["clip_rounds_pushed"] = 5
	return out


func current_state() -> Dictionary:
	var bolt := {"lift": 0.0, "travel": 0.0, "phase": "", "progress": 0.0}
	var reload_vis := _reload_visuals()
	var reload_phase: String = str(reload_vis["phase"])
	var reload_progress: float = float(reload_vis["progress"])
	if state == "bolt_cycle":
		bolt = _bolt_cycle_visuals()
	elif state == "reload" and reload_phase != "":
		bolt = {"lift": reload_vis["bolt_lift"], "travel": reload_vis["bolt_travel"], "phase": reload_phase, "progress": reload_progress}
	var trigger_pull := 0.0
	if state == "fire":
		if state_t < SHOT_FIRED_OFFSET_S:
			trigger_pull = clampf(state_t / SHOT_FIRED_OFFSET_S, 0.0, 1.0)
		else:
			trigger_pull = clampf(1.0 - (state_t - SHOT_FIRED_OFFSET_S) / maxf(0.0001, FIRE_DURATION_S - SHOT_FIRED_OFFSET_S), 0.0, 1.0)
	var fov_deg: float = lerpf(HIP_FOV_DEG, ADS_FOV_DEG, clampf(aim_blend, 0.0, 1.0)) + SPRINT_FOV_ADD_DEG * clampf(sprint_blend, 0.0, 1.0)
	var reload_window: float = float((spec["reload"] as Dictionary)["interrupt_window_s"])
	var interruptible: bool = state == "reload" and state_t < reload_window
	var bayonet_hit: bool = state == "bayonet" and state_t >= BAYONET_HIT_OPEN_S - 1e-6 and state_t <= BAYONET_HIT_CLOSE_S + 1e-6
	var progress: float = 0.0
	if state_duration < INF:
		progress = clampf(state_t / maxf(0.000001, state_duration), 0.0, 1.0)
	return {
		"weapon_id": weapon_id,
		"state": state,
		"state_t": state_t,
		"state_duration": state_duration,
		"action_progress": progress,
		"clock": clock,
		"aim_blend": clampf(aim_blend, 0.0, 1.0),
		"sprint_blend": clampf(sprint_blend, 0.0, 1.0),
		"fov_deg": fov_deg,
		"crouched": crouched,
		"aim_requested": _aim_requested,
		"sprint_requested": _sprint_requested,
		"bolt_ready": _bolt_ready,
		"bolt_open": float(bolt["travel"]) > 0.001,
		"bolt_phase": str(bolt["phase"]),
		"bolt_phase_progress": float(bolt["progress"]),
		"bolt_lift_deg": float(bolt["lift"]),
		"bolt_travel_m": float(bolt["travel"]),
		"rounds": _rounds,
		"magazine_capacity": int(spec["magazine_capacity"]),
		"reload_phase": reload_phase,
		"reload_phase_progress": reload_progress,
		"reload_elapsed": state_t if state == "reload" else 0.0,
		"reload_interruptible": interruptible,
		"mag_drop_m": float(reload_vis["mag_drop"]),
		"reload_pose": float(reload_vis["reload_pose"]),
		"clip_visible": bool(reload_vis["clip_visible"]),
		"clip_stage": str(reload_vis["clip_stage"]),
		"clip_progress": float(reload_vis["clip_progress"]),
		"clip_rounds_pushed": int(reload_vis["clip_rounds_pushed"]),
		"trigger_pull": trigger_pull,
		"buffered_fire": _buffered_active,
		"buffer_remaining_s": _buffer_remaining,
		"pending_fire": _pending_fire,
		"can_fire": _can_start_fire(),
		"bayonet_hit_window": bayonet_hit,
		"bayonet_hit_active": bayonet_hit,
	}
