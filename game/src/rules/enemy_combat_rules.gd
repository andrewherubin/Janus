class_name EnemyCombatRules
extends RefCounted

## Deterministic enemy attack rules (GDScript runtime). Shared by mission enemy
## AI and tests so enemy fire is telegraphed, bounded and readable instead of
## guaranteed unavoidable damage.

const MIN_HIT_CHANCE := 0.10
const MAX_HIT_CHANCE := 0.70
const BASE_HIT_CHANCE := 0.62
const DISTANCE_FLOOR_FACTOR := 0.42
const CLOSE_RANGE_FRACTION := 0.42
const MOVING_PENALTY := 0.08
const SPRINT_PENALTY := 0.14
const CROUCH_PENALTY := 0.14
const MIN_DAMAGE_SCALE := 0.65
const INTRA_BURST_INTERVAL := 0.20
const BURST_COOLDOWN_BASE := 2.5
const BURST_COOLDOWN_VARIATION := 0.15
const AIM_DELAY_BASE := 0.62
const AIM_DELAY_STEP := 0.07
const MIN_EFFECTIVE_RANGE := 12.0
const MAX_EFFECTIVE_RANGE := 26.0


static func effective_range(attack_range: float) -> float:
	return clampf(maxf(MIN_EFFECTIVE_RANGE, attack_range), MIN_EFFECTIVE_RANGE, MAX_EFFECTIVE_RANGE)


static func aim_delay(index: int, _enemy_id: String = "") -> float:
	return AIM_DELAY_BASE + float(absi(index) % 5) * AIM_DELAY_STEP


static func burst_count(enemy_id: String) -> int:
	if enemy_id == "german_machine_gunner":
		return 3
	if enemy_id == "german_sergeant":
		return 2
	return 1


static func burst_cooldown(index: int, enemy_id: String = "") -> float:
	var base := BURST_COOLDOWN_BASE
	if enemy_id == "german_machine_gunner":
		base = 3.2
	elif enemy_id == "german_sergeant":
		base = 2.8
	return base + float(absi(index) % 3) * BURST_COOLDOWN_VARIATION


static func hit_chance(
	distance: float,
	attack_range: float,
	player_moving: bool,
	player_crouched: bool,
	player_sprinting: bool = false
) -> float:
	var reach := effective_range(attack_range)
	var dist := clampf(distance, 0.0, reach)
	var close := maxf(4.0, reach * CLOSE_RANGE_FRACTION)
	var distance_factor := 1.0
	if dist > close:
		var t := clampf((dist - close) / maxf(0.01, reach - close), 0.0, 1.0)
		distance_factor = lerpf(1.0, DISTANCE_FLOOR_FACTOR, t)
	var chance := BASE_HIT_CHANCE * distance_factor
	if player_crouched:
		chance -= CROUCH_PENALTY
	if player_sprinting:
		chance -= SPRINT_PENALTY
	elif player_moving:
		chance -= MOVING_PENALTY
	return clampf(chance, MIN_HIT_CHANCE, MAX_HIT_CHANCE)


static func damage_scale(distance: float, attack_range: float) -> float:
	var reach := effective_range(attack_range)
	var near := reach * 0.45
	if distance <= near:
		return 1.0
	var t := clampf((distance - near) / maxf(0.01, reach - near), 0.0, 1.0)
	return lerpf(1.0, MIN_DAMAGE_SCALE, t)


static func scaled_damage(base_damage: int, distance: float, attack_range: float) -> int:
	return maxi(1, int(round(float(maxi(1, base_damage)) * damage_scale(distance, attack_range))))


static func resolve_shot(
	roll: float,
	distance: float,
	attack_range: float,
	player_moving: bool,
	player_crouched: bool,
	player_sprinting: bool,
	base_damage: int
) -> Dictionary:
	var chance := hit_chance(distance, attack_range, player_moving, player_crouched, player_sprinting)
	var clamped_roll := clampf(roll, 0.0, 0.999999)
	var hit := clamped_roll < chance
	return {
		"hit": hit,
		"chance": chance,
		"damage": scaled_damage(base_damage, distance, attack_range) if hit else 0,
	}
