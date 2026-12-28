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


static func _smoother01(x: float) -> float:
	var c: float = clampf(x, 0.0, 1.0)
	return c * c * c * (c * (c * 6.0 - 15.0) + 10.0)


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
	var in_blend: float = _smoother01(clampf(state_t / 0.34, 0.0, 1.0))
	var out_blend: float = _smoother01(clampf((duration - state_t) / 0.40, 0.0, 1.0))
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


# ---------------------------------------------------------------------------
# Canonical Python parity layer (mirrors game/src/core/ww1_actions.py).
# The Feel Lab presentation timeline above intentionally keeps its look-dev
# tuning constants and visual state; these builders/state mirror the canonical
# pure Python rules exactly for deterministic gameplay parity.
# ---------------------------------------------------------------------------

static func parity_actions_for(
	weapon_id: String, overrides: Dictionary = {}, reload_kind: String = ""
) -> Dictionary:
	return ParityState._actions_for(weapon_id, overrides, reload_kind)


static func parity_build_ads_raise(duration: Variant) -> Dictionary:
	return ParityState._build_ads_raise(duration)


static func parity_build_ads_lower(duration: Variant) -> Dictionary:
	return ParityState._build_ads_lower(duration)


static func parity_build_sprint_enter(duration: Variant) -> Dictionary:
	return ParityState._build_sprint_enter(duration)


static func parity_build_sprint_exit(duration: Variant) -> Dictionary:
	return ParityState._build_sprint_exit(duration)


static func parity_build_bolt_cycle(duration: Variant) -> Dictionary:
	return ParityState._build_bolt_cycle(duration)


static func parity_build_reload(reload_kind: String, duration: Variant) -> Dictionary:
	return ParityState._build_reload(reload_kind, duration)


static func parity_build_melee(melee_kind: String, duration: Variant) -> Dictionary:
	return ParityState._build_melee(melee_kind, duration)


static func parity_build_grenade_throw(duration: Variant) -> Dictionary:
	return ParityState._build_grenade_throw(duration)


static func parity_build_grenade_fuse(duration: Variant) -> Dictionary:
	return ParityState._build_grenade_fuse(duration)


static func parity_action_specs(profile: Dictionary) -> Dictionary:
	return ParityState._action_specs(profile)


static func parity_state_for(weapon_id: String, options: Dictionary = {}) -> Variant:
	var profile_value: Dictionary = ParityState._actions_for(weapon_id)
	if profile_value.has("error"):
		return profile_value
	return ParityState.create(profile_value, options)


static func parity_state_from_snapshot(data: Dictionary) -> Variant:
	return ParityState.from_snapshot(data)


class ParityState extends RefCounted:
	const ADS_RAISE_RANGE: Array[float] = [0.30, 0.42]
	const ADS_LOWER_RANGE: Array[float] = [0.24, 0.34]
	const BOLT_CYCLE_RANGE: Array[float] = [0.60, 0.85]
	const SPRINT_ENTER_MAX: float = 0.25
	const SPRINT_OUT_TO_FIRE_MAX: float = 0.45
	const DEFAULT_SPRINT_ENTER: float = 0.18
	const DEFAULT_SPRINT_OUT: float = 0.34
	const WEAPON_CLASSES: Array[String] = ["bolt_rifle", "pistol", "shotgun", "lmg", "throwable", "melee"]
	const FIREARM_CLASSES: Array[String] = ["bolt_rifle", "pistol", "shotgun", "lmg"]
	const MELEE_KINDS: Array[String] = ["bayonet", "club", "strike"]
	const EPS: float = 1e-9
	const RELOAD_RANGES := {
		"clip": [2.4, 3.0],
		"detachable_mag": [2.0, 2.6],
		"pistol": [1.3, 1.8],
		"shotgun_shell": [0.45, 0.65],
		"mg_feed": [4.0, 5.0],
	}
	const RELOAD_TEMPLATES := {
		"clip": [[0.0, "reload_start"], [0.18, "clip_in"], [0.56, "clip_out"], [0.82, "bolt_close"], [1.0, "ready"]],
		"detachable_mag": [[0.0, "reload_start"], [0.12, "mag_release"], [0.28, "mag_out"], [0.58, "mag_in"], [0.80, "mag_seat"], [1.0, "ready"]],
		"pistol": [[0.0, "reload_start"], [0.18, "pistol_open"], [0.55, "rounds_loaded"], [0.80, "pistol_close"], [1.0, "ready"]],
		"shotgun_shell": [[0.0, "reload_start"], [0.42, "shell_insert"], [0.85, "shell_seated"], [1.0, "ready"]],
		"mg_feed": [[0.0, "reload_start"], [0.14, "feed_cover_open"], [0.30, "feed_out"], [0.60, "feed_in"], [0.84, "feed_cover_close"], [1.0, "ready"]],
	}
	const WEAPON_OVERRIDES := {
		"smle_no1_mk3": {
			"weapon_class": "bolt_rifle", "capacity": 10, "reserve_ammo": 40,
			"reload_kind": "clip", "reload_duration": 2.55, "bolt_cycle": 0.72,
			"fire_interval": 0.72, "ads_raise": 0.36, "ads_lower": 0.28,
			"sprint_enter": 0.18, "sprint_out_to_fire": 0.36, "melee_kind": "bayonet",
			"melee_duration": 0.78, "throw_duration": 0.80, "fuse_seconds": 4.0,
		},
		"gewehr_98": {
			"weapon_class": "bolt_rifle", "capacity": 5, "reserve_ammo": 30,
			"reload_kind": "clip", "reload_duration": 2.90, "bolt_cycle": 0.84,
			"fire_interval": 0.84, "ads_raise": 0.40, "ads_lower": 0.32,
			"sprint_enter": 0.20, "sprint_out_to_fire": 0.40, "melee_kind": "bayonet",
			"melee_duration": 0.82, "throw_duration": 0.86, "fuse_seconds": 4.5,
		},
		"webley_mk6": {
			"weapon_class": "pistol", "capacity": 6, "reserve_ammo": 18,
			"reload_kind": "pistol", "reload_duration": 1.60, "bolt_cycle": null,
			"fire_interval": 0.38, "ads_raise": 0.30, "ads_lower": 0.24,
			"sprint_enter": 0.15, "sprint_out_to_fire": 0.26, "melee_kind": "strike",
			"melee_duration": 0.62, "throw_duration": 0.80, "fuse_seconds": 4.0,
		},
		"luger_p08": {
			"weapon_class": "pistol", "capacity": 8, "reserve_ammo": 24,
			"reload_kind": "pistol", "reload_duration": 1.45, "bolt_cycle": null,
			"fire_interval": 0.18, "ads_raise": 0.30, "ads_lower": 0.25,
			"sprint_enter": 0.15, "sprint_out_to_fire": 0.24, "melee_kind": "strike",
			"melee_duration": 0.60, "throw_duration": 0.80, "fuse_seconds": 4.0,
		},
		"lewis_gun": {
			"weapon_class": "lmg", "capacity": 47, "reserve_ammo": 94,
			"reload_kind": "mg_feed", "reload_duration": 4.40, "bolt_cycle": null,
			"fire_interval": 0.11, "ads_raise": 0.42, "ads_lower": 0.34,
			"sprint_enter": 0.24, "sprint_out_to_fire": 0.45, "melee_kind": "strike",
			"melee_duration": 0.95, "throw_duration": 0.90, "fuse_seconds": 4.0,
		},
		"mg08_15": {
			"weapon_class": "lmg", "capacity": 100, "reserve_ammo": 200,
			"reload_kind": "mg_feed", "reload_duration": 4.80, "bolt_cycle": null,
			"fire_interval": 0.10, "ads_raise": 0.42, "ads_lower": 0.34,
			"sprint_enter": 0.24, "sprint_out_to_fire": 0.45, "melee_kind": "strike",
			"melee_duration": 1.00, "throw_duration": 0.90, "fuse_seconds": 4.5,
		},
		"mills_no5": {
			"weapon_class": "throwable", "capacity": 0, "reserve_ammo": 0,
			"reload_kind": "none", "reload_duration": 0.0, "bolt_cycle": null,
			"fire_interval": 0.0, "ads_raise": 0.34, "ads_lower": 0.28,
			"sprint_enter": 0.18, "sprint_out_to_fire": 0.30, "melee_kind": "strike",
			"melee_duration": 0.70, "throw_duration": 0.75, "fuse_seconds": 4.0,
		},
		"stielhandgranate_m1917": {
			"weapon_class": "throwable", "capacity": 0, "reserve_ammo": 0,
			"reload_kind": "none", "reload_duration": 0.0, "bolt_cycle": null,
			"fire_interval": 0.0, "ads_raise": 0.34, "ads_lower": 0.28,
			"sprint_enter": 0.18, "sprint_out_to_fire": 0.30, "melee_kind": "strike",
			"melee_duration": 0.72, "throw_duration": 0.90, "fuse_seconds": 4.5,
		},
		"pattern_1907_bayonet": {
			"weapon_class": "melee", "capacity": 0, "reserve_ammo": 0,
			"reload_kind": "none", "reload_duration": 0.0, "bolt_cycle": null,
			"fire_interval": 0.0, "ads_raise": 0.30, "ads_lower": 0.24,
			"sprint_enter": 0.14, "sprint_out_to_fire": 0.25, "melee_kind": "bayonet",
			"melee_duration": 0.72, "throw_duration": 0.80, "fuse_seconds": 4.0,
		},
		"trench_club": {
			"weapon_class": "melee", "capacity": 0, "reserve_ammo": 0,
			"reload_kind": "none", "reload_duration": 0.0, "bolt_cycle": null,
			"fire_interval": 0.0, "ads_raise": 0.30, "ads_lower": 0.24,
			"sprint_enter": 0.14, "sprint_out_to_fire": 0.28, "melee_kind": "club",
			"melee_duration": 0.55, "throw_duration": 0.80, "fuse_seconds": 4.0,
		},
	}

	var profile: Dictionary = {}
	var time: float = 0.0
	var aiming: bool = false
	var crouched: bool = false
	var sprinting: bool = false
	var ammo_in_mag: int = 0
	var reserve_ammo: int = 0
	var fire_cooldown: float = 0.0
	var active: Variant = null
	var fuse: Variant = null
	var grenades_detonated: int = 0

	static func _error(message: String) -> Dictionary:
		return {"error": message}

	static func _is_error(value: Variant) -> bool:
		return typeof(value) == TYPE_DICTIONARY and (value as Dictionary).has("error")

	static func _is_numeric(value: Variant) -> bool:
		var kind: int = typeof(value)
		return kind == TYPE_INT or kind == TYPE_FLOAT

	static func _finite_number(value: Variant) -> Variant:
		if not _is_numeric(value):
			return _error("timing values must be numeric")
		var number: float = float(value)
		if is_nan(number) or is_inf(number):
			return _error("timing values must be finite")
		return number

	static func _int_like(value: Variant) -> bool:
		if typeof(value) == TYPE_INT:
			return true
		if typeof(value) == TYPE_FLOAT:
			var number: float = float(value)
			return not is_nan(number) and not is_inf(number) and floor(number) == number
		return false

	static func _fmt(value: float) -> String:
		if value == floor(value) and absf(value) < 1e15:
			return "%d" % int(value)
		return str(value)

	static func _check_range(value: float, low: float, high: float, label: String) -> String:
		if value < low - EPS or value > high + EPS:
			return "%s must be in [%s, %s], got %s" % [label, _fmt(low), _fmt(high), _fmt(value)]
		return ""

	static func _event(offset: float, event_name: String) -> Dictionary:
		return {"offset": offset, "name": event_name}

	static func _spec(
		kind: String, duration: float, events: Array, interruptible: Array, blocks_fire: bool
	) -> Dictionary:
		var interrupts: Array = interruptible.duplicate()
		interrupts.sort()
		return {
			"kind": kind,
			"duration": duration,
			"events": events,
			"interruptible_by": interrupts,
			"blocks_fire": blocks_fire,
		}

	static func _build_ads_raise(duration: Variant) -> Dictionary:
		var value_v: Variant = _finite_number(duration)
		if _is_error(value_v):
			return value_v as Dictionary
		var value: float = float(value_v)
		var range_error: String = _check_range(value, ADS_RAISE_RANGE[0], ADS_RAISE_RANGE[1], "ads_raise")
		if range_error != "":
			return _error(range_error)
		return _spec(
			"ads_raise", value,
			[_event(0.0, "ads_raise_start"), _event(value, "ads_raised")],
			["reload", "melee", "throw", "fire"], false
		)

	static func _build_ads_lower(duration: Variant) -> Dictionary:
		var value_v: Variant = _finite_number(duration)
		if _is_error(value_v):
			return value_v as Dictionary
		var value: float = float(value_v)
		var range_error: String = _check_range(value, ADS_LOWER_RANGE[0], ADS_LOWER_RANGE[1], "ads_lower")
		if range_error != "":
			return _error(range_error)
		return _spec(
			"ads_lower", value,
			[_event(0.0, "ads_lower_start"), _event(value, "ads_lowered")],
			["sprint", "reload", "melee", "throw", "fire", "ads"], false
		)

	static func _build_sprint_enter(duration: Variant) -> Dictionary:
		var value_v: Variant = _finite_number(duration)
		if _is_error(value_v):
			return value_v as Dictionary
		var value: float = float(value_v)
		if value <= 0.0 or value > SPRINT_ENTER_MAX + EPS:
			return _error("sprint_enter must be in (0, %s], got %s" % [_fmt(SPRINT_ENTER_MAX), _fmt(value)])
		return _spec(
			"sprint_enter", value,
			[_event(0.0, "sprint_enter_start"), _event(value, "sprint_ready")],
			["fire", "sprint_stop", "melee"], true
		)

	static func _build_sprint_exit(duration: Variant) -> Dictionary:
		var value_v: Variant = _finite_number(duration)
		if _is_error(value_v):
			return value_v as Dictionary
		var value: float = float(value_v)
		if value <= 0.0 or value > SPRINT_OUT_TO_FIRE_MAX + EPS:
			return _error(
				"sprint_out_to_fire must be in (0, %s], got %s" % [
					_fmt(SPRINT_OUT_TO_FIRE_MAX), _fmt(value)
				]
			)
		return _spec(
			"sprint_exit", value,
			[_event(0.0, "sprint_exit_start"), _event(value, "sprint_exited")],
			[], true
		)

	static func _build_bolt_cycle(duration: Variant) -> Dictionary:
		var value_v: Variant = _finite_number(duration)
		if _is_error(value_v):
			return value_v as Dictionary
		var value: float = float(value_v)
		var range_error: String = _check_range(value, BOLT_CYCLE_RANGE[0], BOLT_CYCLE_RANGE[1], "bolt_cycle")
		if range_error != "":
			return _error(range_error)
		return _spec(
			"bolt_cycle", value,
			[
				_event(0.0, "bolt_unlock"),
				_event(value * 0.22, "bolt_back"),
				_event(value * 0.28, "eject"),
				_event(value * 0.58, "bolt_forward"),
				_event(value * 0.82, "bolt_lock"),
				_event(value, "ready"),
			],
			["reload", "sprint", "melee", "throw"], true
		)

	static func _build_reload(reload_kind: String, duration: Variant) -> Dictionary:
		if not RELOAD_RANGES.has(reload_kind):
			return _error("unknown reload kind: '%s'" % reload_kind)
		var value_v: Variant = _finite_number(duration)
		if _is_error(value_v):
			return value_v as Dictionary
		var value: float = float(value_v)
		var bounds: Array = RELOAD_RANGES[reload_kind] as Array
		var range_error: String = _check_range(
			value, float(bounds[0]), float(bounds[1]), "reload[%s]" % reload_kind
		)
		if range_error != "":
			return _error(range_error)
		var events: Array = []
		for item in (RELOAD_TEMPLATES[reload_kind] as Array):
			var pair: Array = item as Array
			events.append(_event(value * float(pair[0]), str(pair[1])))
		return _spec("reload", value, events, ["sprint", "melee"], true)

	static func _build_melee(melee_kind: String, duration: Variant) -> Dictionary:
		if not MELEE_KINDS.has(melee_kind):
			return _error("unknown melee kind: '%s'" % melee_kind)
		var value_v: Variant = _finite_number(duration)
		if _is_error(value_v):
			return value_v as Dictionary
		var value: float = float(value_v)
		if value <= 0.0:
			return _error("melee duration must be positive")
		return _spec(
			"melee", value,
			[
				_event(0.0, "melee_start"),
				_event(value * 0.22, "melee_windup"),
				_event(value * 0.48, "melee_hit"),
				_event(value * 0.78, "melee_recover"),
				_event(value, "ready"),
			],
			[], true
		)

	static func _build_grenade_throw(duration: Variant) -> Dictionary:
		var value_v: Variant = _finite_number(duration)
		if _is_error(value_v):
			return value_v as Dictionary
		var value: float = float(value_v)
		if value <= 0.0:
			return _error("grenade throw duration must be positive")
		return _spec(
			"grenade_throw", value,
			[
				_event(0.0, "throw_start"),
				_event(value * 0.18, "pin_pull"),
				_event(value * 0.50, "throw_swing"),
				_event(value * 0.68, "grenade_release"),
				_event(value * 0.86, "throw_recover"),
				_event(value, "ready"),
			],
			[], true
		)

	static func _build_grenade_fuse(duration: Variant) -> Dictionary:
		var value_v: Variant = _finite_number(duration)
		if _is_error(value_v):
			return value_v as Dictionary
		var value: float = float(value_v)
		if value <= 0.0:
			return _error("grenade fuse duration must be positive")
		var warning: float = maxf(0.0, value - 1.0)
		return _spec(
			"grenade_fuse", value,
			[
				_event(0.0, "fuse_start"),
				_event(warning, "fuse_warning"),
				_event(value, "detonate"),
			],
			[], false
		)

	static func _validate_profile(data: Dictionary) -> Dictionary:
		var weapon_id: String = str(data.get("weapon_id", ""))
		if weapon_id == "":
			return _error("weapon_id must be non-empty")
		var weapon_class: String = str(data.get("weapon_class", ""))
		if not WEAPON_CLASSES.has(weapon_class):
			return _error("unknown weapon class: '%s'" % weapon_class)
		if not data.has("capacity") or not _int_like(data.get("capacity")):
			if weapon_class in FIREARM_CLASSES:
				return _error("firearm capacity must be a positive integer")
		if not data.has("reserve_ammo") or not _int_like(data.get("reserve_ammo")):
			if weapon_class in FIREARM_CLASSES:
				return _error("firearm reserve_ammo must be a non-negative integer")
		var capacity: int = int(data.get("capacity", 0))
		var reserve: int = int(data.get("reserve_ammo", 0))
		var reload_kind: String = str(data.get("reload_kind", "none"))
		var reload_duration: float = 0.0
		var bolt_cycle: Variant = data.get("bolt_cycle", null)
		var fire_interval: float = 0.0
		if weapon_class in FIREARM_CLASSES:
			if capacity < 1:
				return _error("firearm capacity must be a positive integer")
			if reserve < 0:
				return _error("firearm reserve_ammo must be a non-negative integer")
			if not RELOAD_RANGES.has(reload_kind):
				return _error("firearm reload kind must be known, got '%s'" % reload_kind)
			var reload_spec: Dictionary = _build_reload(reload_kind, data.get("reload_duration", null))
			if reload_spec.has("error"):
				return reload_spec
			reload_duration = float(reload_spec["duration"])
			var interval_v: Variant = _finite_number(data.get("fire_interval", null))
			if _is_error(interval_v):
				return interval_v as Dictionary
			fire_interval = float(interval_v)
			if fire_interval <= 0.0:
				return _error("firearm fire_interval must be positive")
			if weapon_class == "bolt_rifle":
				if bolt_cycle == null:
					return _error("bolt rifle requires bolt_cycle")
				var bolt_spec: Dictionary = _build_bolt_cycle(bolt_cycle)
				if bolt_spec.has("error"):
					return bolt_spec
				bolt_cycle = float(bolt_spec["duration"])
			else:
				if bolt_cycle != null:
					return _error("only bolt rifles define bolt_cycle")
		else:
			if capacity != 0 or reserve != 0:
				return _error("non-firearm weapons have no magazine capacity")
			if reload_kind != "none" or float(data.get("reload_duration", 0.0)) != 0.0:
				return _error("non-firearm weapons do not reload")
			if bolt_cycle != null:
				return _error("non-firearm weapons do not bolt cycle")
			var interval_zero: Variant = _finite_number(data.get("fire_interval", 0.0))
			if _is_error(interval_zero):
				return interval_zero as Dictionary
			if float(interval_zero) != 0.0:
				return _error("non-firearm weapons do not have a fire interval")
			reload_duration = 0.0
			fire_interval = 0.0
		var ads_raise_v: Variant = _finite_number(data.get("ads_raise", null))
		if _is_error(ads_raise_v):
			return ads_raise_v as Dictionary
		var ads_raise: float = float(ads_raise_v)
		var spec_ar: Dictionary = _build_ads_raise(ads_raise)
		if spec_ar.has("error"):
			return spec_ar
		var ads_lower_v: Variant = _finite_number(data.get("ads_lower", null))
		if _is_error(ads_lower_v):
			return ads_lower_v as Dictionary
		var ads_lower: float = float(ads_lower_v)
		var spec_al: Dictionary = _build_ads_lower(ads_lower)
		if spec_al.has("error"):
			return spec_al
		var sprint_enter_v: Variant = _finite_number(data.get("sprint_enter", null))
		if _is_error(sprint_enter_v):
			return sprint_enter_v as Dictionary
		var sprint_enter: float = float(sprint_enter_v)
		var spec_se: Dictionary = _build_sprint_enter(sprint_enter)
		if spec_se.has("error"):
			return spec_se
		var sprint_out_v: Variant = _finite_number(data.get("sprint_out_to_fire", null))
		if _is_error(sprint_out_v):
			return sprint_out_v as Dictionary
		var sprint_out: float = float(sprint_out_v)
		var spec_so: Dictionary = _build_sprint_exit(sprint_out)
		if spec_so.has("error"):
			return spec_so
		var melee_kind: String = str(data.get("melee_kind", ""))
		var melee_duration_v: Variant = _finite_number(data.get("melee_duration", null))
		if _is_error(melee_duration_v):
			return melee_duration_v as Dictionary
		var melee_duration: float = float(melee_duration_v)
		var spec_melee: Dictionary = _build_melee(melee_kind, melee_duration)
		if spec_melee.has("error"):
			return spec_melee
		var throw_duration: Variant = data.get("throw_duration", null)
		if throw_duration != null:
			var throw_v: Variant = _finite_number(throw_duration)
			if _is_error(throw_v):
				return throw_v as Dictionary
			throw_duration = float(throw_v)
			var spec_throw: Dictionary = _build_grenade_throw(throw_duration)
			if spec_throw.has("error"):
				return spec_throw
		var fuse_seconds: Variant = data.get("fuse_seconds", null)
		if fuse_seconds != null:
			var fuse_v: Variant = _finite_number(fuse_seconds)
			if _is_error(fuse_v):
				return fuse_v as Dictionary
			fuse_seconds = float(fuse_v)
			var spec_fuse: Dictionary = _build_grenade_fuse(fuse_seconds)
			if spec_fuse.has("error"):
				return spec_fuse
		return {
			"weapon_id": weapon_id,
			"weapon_class": weapon_class,
			"capacity": capacity,
			"reserve_ammo": reserve,
			"reload_kind": reload_kind,
			"reload_duration": reload_duration,
			"bolt_cycle": bolt_cycle if bolt_cycle == null else float(bolt_cycle),
			"fire_interval": fire_interval,
			"ads_raise": ads_raise,
			"ads_lower": ads_lower,
			"sprint_enter": sprint_enter,
			"sprint_out_to_fire": sprint_out,
			"melee_kind": melee_kind,
			"melee_duration": melee_duration,
			"throw_duration": throw_duration if throw_duration == null else float(throw_duration),
			"fuse_seconds": fuse_seconds if fuse_seconds == null else float(fuse_seconds),
		}

	static func _actions_for(weapon_id: String, overrides: Dictionary = {}, reload_kind: String = "") -> Dictionary:
		if not WEAPON_OVERRIDES.has(weapon_id):
			return _error("unknown WW1 weapon id: '%s'" % weapon_id)
		var merged: Dictionary = (WEAPON_OVERRIDES[weapon_id] as Dictionary).duplicate(true)
		if reload_kind != "":
			merged["reload_kind"] = reload_kind
		if not overrides.is_empty():
			for key in overrides.keys():
				merged[key] = overrides[key]
		merged["weapon_id"] = weapon_id
		return _validate_profile(merged)

	static func _spec_for(profile: Dictionary, action_kind: String) -> Variant:
		match action_kind:
			"ads_raise":
				return _build_ads_raise(profile["ads_raise"])
			"ads_lower":
				return _build_ads_lower(profile["ads_lower"])
			"sprint_enter":
				return _build_sprint_enter(profile["sprint_enter"])
			"sprint_exit":
				return _build_sprint_exit(profile["sprint_out_to_fire"])
			"melee":
				return _build_melee(str(profile["melee_kind"]), profile["melee_duration"])
			"reload":
				if str(profile["reload_kind"]) == "none":
					return null
				return _build_reload(str(profile["reload_kind"]), profile["reload_duration"])
			"bolt_cycle":
				if profile["bolt_cycle"] == null:
					return null
				return _build_bolt_cycle(profile["bolt_cycle"])
			"grenade_throw":
				if profile["throw_duration"] == null:
					return null
				return _build_grenade_throw(profile["throw_duration"])
			"grenade_fuse":
				if profile["fuse_seconds"] == null:
					return null
				return _build_grenade_fuse(profile["fuse_seconds"])
		return null

	static func _action_specs(profile: Dictionary) -> Dictionary:
		var specs: Dictionary = {
			"ads_raise": _spec_for(profile, "ads_raise"),
			"ads_lower": _spec_for(profile, "ads_lower"),
			"sprint_enter": _spec_for(profile, "sprint_enter"),
			"sprint_exit": _spec_for(profile, "sprint_exit"),
			"melee": _spec_for(profile, "melee"),
		}
		var reload_spec: Variant = _spec_for(profile, "reload")
		if reload_spec != null:
			specs["reload"] = reload_spec
		var bolt_spec: Variant = _spec_for(profile, "bolt_cycle")
		if bolt_spec != null:
			specs["bolt_cycle"] = bolt_spec
		var throw_spec: Variant = _spec_for(profile, "grenade_throw")
		if throw_spec != null:
			specs["grenade_throw"] = throw_spec
		var fuse_spec: Variant = _spec_for(profile, "grenade_fuse")
		if fuse_spec != null:
			specs["grenade_fuse"] = fuse_spec
		return specs

	static func create(profile: Dictionary, options: Dictionary = {}) -> Variant:
		var capacity: int = int(profile["capacity"])
		var ammo_value: Variant = options.get("ammo_in_mag", null)
		var ammo: int = capacity
		if ammo_value != null:
			if not _int_like(ammo_value):
				return _error("ammo_in_mag out of range")
			ammo = int(ammo_value)
		if ammo < 0 or ammo > capacity:
			return _error("ammo_in_mag out of range")
		var reserve_value: Variant = options.get("reserve_ammo", null)
		var reserve: int = int(profile["reserve_ammo"])
		if reserve_value != null:
			if not _int_like(reserve_value):
				return _error("reserve_ammo must be a non-negative integer")
			reserve = int(reserve_value)
		if reserve < 0:
			return _error("reserve_ammo must be a non-negative integer")
		var state: ParityState = ParityState.new()
		state.profile = profile.duplicate(true)
		state.time = 0.0
		state.aiming = false
		state.crouched = bool(options.get("crouched", false))
		state.sprinting = false
		state.ammo_in_mag = ammo
		state.reserve_ammo = reserve
		state.fire_cooldown = 0.0
		state.active = null
		state.fuse = null
		state.grenades_detonated = 0
		return state

	func active_kind() -> String:
		if active == null:
			return ""
		return str((active as Dictionary)["spec"]["kind"])

	func fuse_active() -> bool:
		return fuse != null

	func is_busy() -> bool:
		return active != null

	func _start(spec: Dictionary) -> void:
		active = {"spec": spec, "started_at": time, "event_index": 0}

	func _cancel_active() -> String:
		var act: Dictionary = active as Dictionary
		active = null
		return str(act["spec"]["kind"])

	func _remaining_active() -> float:
		var act: Dictionary = active as Dictionary
		var spec: Dictionary = act["spec"] as Dictionary
		return maxf(0.0, float(spec["duration"]) - (time - float(act["started_at"])))

	func fire_block_reason() -> String:
		if not FIREARM_CLASSES.has(str(profile["weapon_class"])):
			return "not_firearm"
		if sprinting:
			return "sprinting"
		if active != null and bool((active as Dictionary)["spec"]["blocks_fire"]):
			return "action_busy:%s" % str((active as Dictionary)["spec"]["kind"])
		if fire_cooldown > 0.0:
			return "cooldown"
		if ammo_in_mag <= 0:
			return "magazine_empty"
		return ""

	func can_fire() -> bool:
		return fire_block_reason() == ""

	func sprint_block_reason() -> String:
		if sprinting:
			return "already_sprinting"
		if aiming:
			return "aiming"
		if crouched:
			return "crouched"
		if active != null:
			var interrupts: Array = (active as Dictionary)["spec"]["interruptible_by"] as Array
			if not interrupts.has("sprint"):
				return "action_busy:%s" % str((active as Dictionary)["spec"]["kind"])
		return ""

	func can_sprint() -> bool:
		return sprint_block_reason() == ""

	func aim_block_reason() -> String:
		if sprinting:
			return "sprinting"
		if active != null:
			var kind: String = str((active as Dictionary)["spec"]["kind"])
			if kind == "ads_raise" or kind == "ads_lower":
				return ""
			return "action_busy:%s" % kind
		return ""

	func can_aim() -> bool:
		return aim_block_reason() == ""

	func reload_block_reason(force: bool = false) -> String:
		if str(profile["reload_kind"]) == "none":
			return "cannot_reload"
		if sprinting:
			return "sprinting"
		if active != null:
			var kind: String = str((active as Dictionary)["spec"]["kind"])
			if kind == "reload":
				return "action_busy:reload"
			var interrupts: Array = (active as Dictionary)["spec"]["interruptible_by"] as Array
			if not interrupts.has("reload"):
				return "action_busy:%s" % kind
		if reserve_ammo <= 0:
			return "no_reserve"
		if not force and ammo_in_mag >= int(profile["capacity"]):
			return "magazine_full"
		return ""

	func can_reload(force: bool = false) -> bool:
		return reload_block_reason(force) == ""

	func melee_block_reason() -> String:
		if active != null:
			var kind: String = str((active as Dictionary)["spec"]["kind"])
			if kind == "melee":
				return "action_busy:melee"
			var interrupts: Array = (active as Dictionary)["spec"]["interruptible_by"] as Array
			if not interrupts.has("melee"):
				return "action_busy:%s" % kind
		return ""

	func can_melee() -> bool:
		return melee_block_reason() == ""

	func grenade_block_reason() -> String:
		if profile["throw_duration"] == null or profile["fuse_seconds"] == null:
			return "no_grenade"
		if sprinting:
			return "sprinting"
		if fuse != null:
			return "fuse_active"
		if active != null:
			var kind: String = str((active as Dictionary)["spec"]["kind"])
			if kind == "grenade_throw":
				return "action_busy:grenade_throw"
			var interrupts: Array = (active as Dictionary)["spec"]["interruptible_by"] as Array
			if not interrupts.has("throw"):
				return "action_busy:%s" % kind
		return ""

	func can_throw_grenade() -> bool:
		return grenade_block_reason() == ""

	func _base_result(ok: bool, reason: String = "", extra: Dictionary = {}) -> Dictionary:
		var result: Dictionary = {
			"ok": ok,
			"reason": reason,
			"started": "",
			"cancelled": "",
			"ready_in": 0.0,
			"ammo_in_mag": ammo_in_mag,
			"events": [],
		}
		for key in extra.keys():
			result[key] = extra[key]
		return result

	func request_ads(enabled: bool) -> Dictionary:
		if enabled:
			if aiming:
				return _base_result(true, "already_aiming")
			var reason: String = aim_block_reason()
			if reason != "":
				return _base_result(false, reason)
			var cancelled: String = _cancel_active() if active != null else ""
			aiming = true
			var spec: Dictionary = _build_ads_raise(profile["ads_raise"])
			_start(spec)
			return _base_result(true, "", {"started": str(spec["kind"]), "cancelled": cancelled})
		if not aiming:
			return _base_result(true, "not_aiming")
		var cancelled_lower: String = ""
		if active != null and str((active as Dictionary)["spec"]["kind"]) != "ads_raise":
			return _base_result(
				false, "action_busy:%s" % str((active as Dictionary)["spec"]["kind"])
			)
		if active != null:
			cancelled_lower = _cancel_active()
		aiming = false
		var spec_lower: Dictionary = _build_ads_lower(profile["ads_lower"])
		_start(spec_lower)
		return _base_result(
			true, "", {"started": str(spec_lower["kind"]), "cancelled": cancelled_lower}
		)

	func request_sprint(enabled: bool) -> Dictionary:
		if enabled:
			if sprinting:
				return _base_result(true, "already_sprinting")
			var reason: String = sprint_block_reason()
			if reason != "":
				return _base_result(false, reason)
			var cancelled: String = _cancel_active() if active != null else ""
			sprinting = true
			var spec: Dictionary = _build_sprint_enter(profile["sprint_enter"])
			_start(spec)
			return _base_result(true, "", {"started": str(spec["kind"]), "cancelled": cancelled})
		if not sprinting:
			return _base_result(true, "not_sprinting")
		var cancelled_stop: String = ""
		if active != null and str((active as Dictionary)["spec"]["kind"]) == "sprint_enter":
			cancelled_stop = _cancel_active()
		if active != null and str((active as Dictionary)["spec"]["kind"]) == "sprint_exit":
			return _base_result(
				true, "already_exiting",
				{"cancelled": cancelled_stop, "ready_in": _remaining_active()}
			)
		var spec_exit: Dictionary = _build_sprint_exit(profile["sprint_out_to_fire"])
		_start(spec_exit)
		return _base_result(
			true, "",
			{
				"started": str(spec_exit["kind"]),
				"cancelled": cancelled_stop,
				"ready_in": float(spec_exit["duration"]),
			}
		)

	func request_fire() -> Dictionary:
		var reason: String = fire_block_reason()
		if reason == "sprinting":
			if active != null and str((active as Dictionary)["spec"]["kind"]) == "sprint_exit":
				return _base_result(false, "sprint_out", {"ready_in": _remaining_active()})
			var cancelled: String = ""
			if active != null and str((active as Dictionary)["spec"]["kind"]) == "sprint_enter":
				cancelled = _cancel_active()
			var spec_exit: Dictionary = _build_sprint_exit(profile["sprint_out_to_fire"])
			_start(spec_exit)
			return _base_result(
				false, "sprint_out",
				{
					"started": str(spec_exit["kind"]),
					"cancelled": cancelled,
					"ready_in": float(spec_exit["duration"]),
				}
			)
		if reason != "":
			return _base_result(false, reason)
		var cancelled_fire: String = ""
		if active != null:
			var kind: String = str((active as Dictionary)["spec"]["kind"])
			if kind == "ads_raise" or kind == "ads_lower":
				cancelled_fire = _cancel_active()
				aiming = false
		ammo_in_mag -= 1
		fire_cooldown = float(profile["fire_interval"])
		var event: Dictionary = {"time": time, "name": "fire", "action": "fire"}
		var started: String = ""
		if str(profile["weapon_class"]) == "bolt_rifle":
			var bolt_spec: Variant = _build_bolt_cycle(profile["bolt_cycle"])
			_start(bolt_spec as Dictionary)
			started = "bolt_cycle"
		return _base_result(
			true, "",
			{"started": started, "cancelled": cancelled_fire, "events": [event]}
		)

	func request_reload(force: bool = false) -> Dictionary:
		var reason: String = reload_block_reason(force)
		if reason != "":
			return _base_result(false, reason)
		var cancelled: String = _cancel_active() if active != null else ""
		aiming = false
		var spec: Dictionary = _build_reload(
			str(profile["reload_kind"]), profile["reload_duration"]
		)
		_start(spec)
		return _base_result(true, "", {"started": str(spec["kind"]), "cancelled": cancelled})

	func request_melee() -> Dictionary:
		var reason: String = melee_block_reason()
		if reason != "":
			return _base_result(false, reason)
		var was_sprinting: bool = sprinting
		var cancelled: String = _cancel_active() if active != null else ""
		if was_sprinting and cancelled == "":
			cancelled = "sprint"
		sprinting = false
		aiming = false
		var spec: Dictionary = _build_melee(
			str(profile["melee_kind"]), profile["melee_duration"]
		)
		_start(spec)
		return _base_result(true, "", {"started": str(spec["kind"]), "cancelled": cancelled})

	func request_grenade() -> Dictionary:
		var reason: String = grenade_block_reason()
		if reason != "":
			return _base_result(false, reason)
		var cancelled: String = _cancel_active() if active != null else ""
		aiming = false
		var spec: Dictionary = _build_grenade_throw(profile["throw_duration"])
		_start(spec)
		return _base_result(true, "", {"started": str(spec["kind"]), "cancelled": cancelled})

	func _emit_due(run: Dictionary, events: Array, force: bool = false) -> bool:
		var emitted: bool = false
		var elapsed: float = time - float(run["started_at"])
		var spec: Dictionary = run["spec"] as Dictionary
		var spec_events: Array = spec["events"] as Array
		var index: int = int(run["event_index"])
		while index < spec_events.size():
			var event: Dictionary = spec_events[index] as Dictionary
			if not force and float(event["offset"]) > elapsed + EPS:
				break
			events.append({
				"time": float(run["started_at"]) + float(event["offset"]),
				"name": str(event["name"]),
				"action": str(spec["kind"]),
			})
			index += 1
			emitted = true
		run["event_index"] = index
		return emitted

	func _next_run_time(run: Dictionary) -> float:
		var spec: Dictionary = run["spec"] as Dictionary
		var next_time: float = float(run["started_at"]) + float(spec["duration"])
		var events: Array = spec["events"] as Array
		var index: int = int(run["event_index"])
		if index < events.size():
			var event: Dictionary = events[index] as Dictionary
			next_time = minf(next_time, float(run["started_at"]) + float(event["offset"]))
		return next_time

	func _complete_active() -> void:
		var act: Dictionary = active as Dictionary
		var spec: Dictionary = act["spec"] as Dictionary
		active = null
		var kind: String = str(spec["kind"])
		if kind == "reload":
			_apply_reload()
		elif kind == "sprint_exit":
			sprinting = false
		elif kind == "grenade_throw":
			var fuse_seconds: float = float(profile["fuse_seconds"])
			fuse = {
				"spec": _build_grenade_fuse(fuse_seconds),
				"started_at": time,
				"event_index": 0,
			}

	func _apply_reload() -> void:
		if str(profile["reload_kind"]) == "shotgun_shell":
			if reserve_ammo > 0 and ammo_in_mag < int(profile["capacity"]):
				ammo_in_mag += 1
				reserve_ammo -= 1
			return
		var needed: int = int(profile["capacity"]) - ammo_in_mag
		var transfer: int = mini(needed, reserve_ammo)
		if transfer > 0:
			ammo_in_mag += transfer
			reserve_ammo -= transfer

	func step(dt: Variant) -> Variant:
		var delta_v: Variant = _finite_number(dt)
		if _is_error(delta_v):
			return delta_v
		var delta: float = float(delta_v)
		if delta < 0.0:
			return _error("dt must be non-negative")
		var events: Array = []
		fire_cooldown = maxf(0.0, fire_cooldown - delta)
		var target_time: float = time + delta
		var guard: int = 0
		while true:
			guard += 1
			if guard > 256:
				return _error("weapon timeline step did not converge")
			var next_time: float = target_time
			if active != null:
				next_time = minf(next_time, _next_run_time(active as Dictionary))
			if fuse != null:
				next_time = minf(next_time, _next_run_time(fuse as Dictionary))
			if next_time > time + 1e-12:
				time = next_time
			var emitted: bool = false
			if active != null:
				if _emit_due(active as Dictionary, events, false):
					emitted = true
			if fuse != null:
				if _emit_due(fuse as Dictionary, events, false):
					emitted = true
			var completed: bool = false
			if active != null:
				var act: Dictionary = active as Dictionary
				var spec: Dictionary = act["spec"] as Dictionary
				if time - float(act["started_at"]) >= float(spec["duration"]) - EPS:
					_emit_due(act, events, true)
					_complete_active()
					completed = true
			if fuse != null:
				var fr: Dictionary = fuse as Dictionary
				var fspec: Dictionary = fr["spec"] as Dictionary
				if time - float(fr["started_at"]) >= float(fspec["duration"]) - EPS:
					_emit_due(fr, events, true)
					fuse = null
					grenades_detonated += 1
					completed = true
			if time >= target_time - EPS:
				if delta == 0.0 and not emitted and not completed:
					if active != null:
						_emit_due(active as Dictionary, events, false)
					if fuse != null:
						_emit_due(fuse as Dictionary, events, false)
				time = target_time
				break
		var sorted_events: Array = []
		for item in events:
			var event: Dictionary = item as Dictionary
			var insert_at: int = sorted_events.size()
			while (
				insert_at > 0
				and float(event["time"]) < float((sorted_events[insert_at - 1] as Dictionary)["time"])
			):
				insert_at -= 1
			sorted_events.insert(insert_at, event)
		return sorted_events

	static func _spec_to_dict(spec: Dictionary) -> Dictionary:
		var events_out: Array = []
		for item in (spec.get("events", []) as Array):
			var event: Dictionary = item as Dictionary
			events_out.append({
				"offset": float(event.get("offset", event.get("t", 0.0))),
				"name": str(event.get("name", event.get("event", ""))),
			})
		var interrupts: Array = []
		for item in (spec.get("interruptible_by", []) as Array):
			interrupts.append(str(item))
		interrupts.sort()
		return {
			"kind": str(spec.get("kind", "")),
			"duration": float(spec.get("duration", 0.0)),
			"events": events_out,
			"interruptible_by": interrupts,
			"blocks_fire": bool(spec.get("blocks_fire", false)),
		}

	static func _run_to_dict(run: Variant) -> Variant:
		if run == null:
			return null
		var r: Dictionary = run as Dictionary
		return {
			"spec": _spec_to_dict(r["spec"] as Dictionary),
			"started_at": float(r.get("started_at", 0.0)),
			"event_index": int(r.get("event_index", 0)),
		}

	static func _run_from_dict(raw: Variant) -> Variant:
		if raw == null:
			return null
		var data: Dictionary = raw as Dictionary
		var spec_raw: Dictionary = data.get("spec", {}) as Dictionary
		return {
			"spec": _spec_to_dict(spec_raw),
			"started_at": float(data.get("started_at", 0.0)),
			"event_index": int(data.get("event_index", 0)),
		}

	func snapshot() -> Dictionary:
		return {
			"schema": "janus-ww1-actions-state-v1",
			"profile": profile.duplicate(true),
			"time": time,
			"aiming": aiming,
			"crouched": crouched,
			"sprinting": sprinting,
			"ammo_in_mag": ammo_in_mag,
			"reserve_ammo": reserve_ammo,
			"fire_cooldown": fire_cooldown,
			"grenades_detonated": grenades_detonated,
			"active": _run_to_dict(active),
			"fuse": _run_to_dict(fuse),
		}

	static func from_snapshot(data: Dictionary) -> Variant:
		if str(data.get("schema", "")) != "janus-ww1-actions-state-v1":
			return _error("unsupported weapon action snapshot schema")
		var profile_raw: Variant = data.get("profile", null)
		if typeof(profile_raw) != TYPE_DICTIONARY:
			return _error("weapon action snapshot missing profile")
		var profile_value: Dictionary = _validate_profile(profile_raw as Dictionary)
		if profile_value.has("error"):
			return profile_value
		var created: Variant = create(
			profile_value,
			{
				"ammo_in_mag": int(data.get("ammo_in_mag", 0)),
				"reserve_ammo": int(data.get("reserve_ammo", 0)),
				"crouched": bool(data.get("crouched", false)),
			}
		)
		if _is_error(created):
			return created
		var state: ParityState = created as ParityState
		state.time = float(data.get("time", 0.0))
		state.aiming = bool(data.get("aiming", false))
		state.sprinting = bool(data.get("sprinting", false))
		state.fire_cooldown = float(data.get("fire_cooldown", 0.0))
		state.grenades_detonated = int(data.get("grenades_detonated", 0))
		state.active = _run_from_dict(data.get("active", null))
		state.fuse = _run_from_dict(data.get("fuse", null))
		return state
