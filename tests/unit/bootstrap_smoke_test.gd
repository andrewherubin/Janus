extends "res://tests/framework/test_case.gd"

## Smoke tests for the Janus Godot bootstrap.


func test_project_name_is_janus() -> void:
	assert_eq(ProjectSettings.get_setting("application/config/name"), "Janus")


func test_main_scene_is_boot() -> void:
	assert_eq(ProjectSettings.get_setting("application/run/main_scene"), "res://game/src/ui/boot.tscn")


func test_boot_scene_loads() -> void:
	var scene: PackedScene = load("res://game/src/ui/boot.tscn") as PackedScene
	assert_is_not_null(scene)
	var instance: Node = scene.instantiate()
	assert_is_not_null(instance)
	instance.free()


func test_project_icon_is_usable_brand_logo() -> void:
	assert_eq(str(ProjectSettings.get_setting("application/config/icon")), "res://game/assets/logo.svg")
	var icon: Texture2D = load("res://game/assets/logo.svg") as Texture2D
	assert_is_not_null(icon, "brand logo SVG should import as a Texture2D")
	if icon == null:
		return
	assert_greater(icon.get_width(), 0)
	assert_eq(icon.get_width(), icon.get_height())


func test_flow_scenes_load() -> void:
	var paths := [
		"res://game/src/ui/hub.tscn",
		"res://game/src/ui/loading.tscn",
		"res://game/src/ui/lobby.tscn",
		"res://game/src/ui/mission.tscn",
		"res://game/src/ui/results.tscn",
	]
	for path in paths:
		var scene: PackedScene = load(path) as PackedScene
		assert_is_not_null(scene, "scene should load: %s" % path)
