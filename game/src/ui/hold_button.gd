class_name HoldButton
extends Button

## Hold-to-confirm button: press and hold for `hold_seconds` to emit
## `hold_completed`. Keyboard/gamepad activate also starts a hold via
## `_pressed()`; tests can call `hold_completed_now()` or step `_process`.

signal hold_completed

var hold_seconds: float = 1.2
var hold_progress: float = 0.0
var holding: bool = false
var _armed: bool = false


func _init() -> void:
	if not button_down.is_connected(_on_button_down):
		button_down.connect(_on_button_down)
	if not button_up.is_connected(_on_button_up):
		button_up.connect(_on_button_up)
	if not pressed.is_connected(_on_pressed):
		pressed.connect(_on_pressed)


func _process(delta: float) -> void:
	if not holding or disabled:
		return
	hold_progress = minf(hold_seconds, hold_progress + delta)
	if hold_progress >= hold_seconds - 0.0001:
		hold_completed_now()


func start_hold() -> void:
	if disabled:
		return
	holding = true
	hold_progress = 0.0
	_armed = true


func cancel_hold() -> void:
	holding = false
	hold_progress = 0.0
	_armed = false


func hold_completed_now() -> void:
	if disabled or not _armed:
		return
	holding = false
	hold_progress = hold_seconds
	_armed = false
	hold_completed.emit()


func _on_button_down() -> void:
	start_hold()


func _on_button_up() -> void:
	if holding:
		cancel_hold()


func _on_pressed() -> void:
	# Keyboard/gamepad activate: hold via frames while pressed would require a
	# custom input loop; keep keyboard accessible by starting a timed hold.
	if not _armed:
		start_hold()
