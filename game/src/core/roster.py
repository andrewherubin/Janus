# Sample GDScript for formatting verification
class_name SampleNode extends Node2D

@export var max_roster_size: int = 3


func _ready() -> void:
	"""Initialize roster capacity."""
	pass


func can_recruit(player_roster: PackedInt32Array) -> bool:
	"""Check if player can recruit more mercenaries."""
	return len(player_roster) < max_roster_size
