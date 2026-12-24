class_name WeaponData
extends RefCounted

## Weapon stats used by GDScript combat rules.

var id: String = "rifle"
var weapon_name: String = "Rifle"
var damage_min: int = 35
var damage_max: int = 45
var fire_rate: float = 0.25
var weapon_range: float = 80.0
var accuracy: float = 0.9


func _init(p_id: String = "rifle", p_name: String = "Rifle", p_damage_min: int = 35, p_damage_max: int = 45) -> void:
	id = p_id
	weapon_name = p_name
	damage_min = p_damage_min
	damage_max = p_damage_max
	if damage_min < 1 or damage_max < damage_min:
		push_error("Weapon damage bounds must satisfy 1 <= min <= max")
