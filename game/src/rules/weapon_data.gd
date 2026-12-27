class_name WeaponData
extends RefCounted

## Weapon stats used by GDScript combat rules.

var id: String = "rifle"
var weapon_name: String = "Rifle"
var weapon_type: String = "rifle"
var damage_min: int = 35
var damage_max: int = 45
var fire_rate: float = 0.25
var weapon_range: float = 80.0
var accuracy: float = 0.9
var magazine_size: int = 8
var reload_time: float = 1.5
var recoil: float = 0.3
var recoil_vertical: float = 1.5
var recoil_horizontal: float = 0.5
var recoil_horizontal_bias: float = 0.0
var recoil_recovery: float = 9.0
var recoil_growth: float = 0.08
var spread_hip: float = 1.0
var spread_ads: float = 0.2
var spread_move: float = 0.8
var spread_bloom: float = 0.4
var spread_max: float = 3.0
var spread_recovery: float = 4.0
var falloff_start: float = 30.0
var falloff_min: float = 0.6
var pellet_count: int = 1
var automatic: bool = false
var fire_modes: Array[String] = ["single"]
var reserve_ammo: int = 24
var burst_rounds: int = 3
var bullet_speed: float = 600.0
var bullet_gravity: float = 9.81
var bullet_drag: float = 0.0
var projectile_lifetime: float = 1.2
var projectile_range: float = 360.0


func _init(p_id: String = "rifle", p_name: String = "Rifle", p_damage_min: int = 35, p_damage_max: int = 45) -> void:
	id = p_id
	weapon_name = p_name
	damage_min = p_damage_min
	damage_max = p_damage_max
	if damage_min < 1 or damage_max < damage_min:
		push_error("Weapon damage bounds must satisfy 1 <= min <= max")


func apply_config(config: Dictionary) -> void:
	id = str(config.get("id", id))
	weapon_name = str(config.get("name", weapon_name))
	weapon_type = str(config.get("type", weapon_type))
	damage_min = int(config.get("damage_min", damage_min))
	damage_max = int(config.get("damage_max", damage_max))
	fire_rate = float(config.get("fire_rate", fire_rate))
	weapon_range = float(config.get("range", config.get("weapon_range", weapon_range)))
	accuracy = float(config.get("accuracy", accuracy))
	magazine_size = int(config.get("magazine_size", magazine_size))
	reload_time = float(config.get("reload_time", reload_time))
	var params: Dictionary = CombatBallistics.weapon_params(config)
	recoil = float(params.get("recoil", recoil))
	recoil_vertical = float(params.get("recoil_vertical", recoil_vertical))
	recoil_horizontal = float(params.get("recoil_horizontal", recoil_horizontal))
	recoil_horizontal_bias = float(params.get("recoil_horizontal_bias", recoil_horizontal_bias))
	recoil_recovery = float(params.get("recoil_recovery", recoil_recovery))
	recoil_growth = float(params.get("recoil_growth", recoil_growth))
	spread_hip = float(params.get("spread_hip", spread_hip))
	spread_ads = float(params.get("spread_ads", spread_ads))
	spread_move = float(params.get("spread_move", spread_move))
	spread_bloom = float(params.get("spread_bloom", spread_bloom))
	spread_max = float(params.get("spread_max", spread_max))
	spread_recovery = float(params.get("spread_recovery", spread_recovery))
	falloff_start = float(params.get("falloff_start", falloff_start))
	falloff_min = float(params.get("falloff_min", falloff_min))
	pellet_count = maxi(1, int(params.get("pellet_count", pellet_count)))
	automatic = bool(params.get("automatic", automatic))
	fire_modes = CombatBallistics.weapon_fire_modes(config)
	reserve_ammo = maxi(1, int(params.get("reserve_ammo", reserve_ammo)))
	burst_rounds = maxi(1, int(params.get("burst_rounds", burst_rounds)))
	bullet_speed = float(params.get("bullet_speed", bullet_speed))
	bullet_gravity = float(params.get("bullet_gravity", bullet_gravity))
	bullet_drag = float(params.get("bullet_drag", bullet_drag))
	projectile_lifetime = float(params.get("projectile_lifetime", projectile_lifetime))
	projectile_range = float(params.get("projectile_range", projectile_range))


static func from_config(config: Dictionary) -> WeaponData:
	var weapon := WeaponData.new(
		str(config.get("id", "rifle")),
		str(config.get("name", "Rifle")),
		int(config.get("damage_min", 35)),
		int(config.get("damage_max", 45))
	)
	weapon.apply_config(config)
	return weapon
