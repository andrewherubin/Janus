class_name LoadingRules
extends RefCounted

## Pure helpers for the loading transition: planned resource categories,
## progress mapping, stage labels and failure copy. UI/render work lives in
## loading_screen.gd so this rules file stays deterministic and headless-testable.

const MISSION_SCENE := "res://game/src/ui/mission.tscn"
const COMMAND_SCENE := "res://game/src/ui/hub.tscn"
const MIN_DISPLAY_SECONDS := 0.9
const TIMEOUT_SECONDS := 30.0

const SHADER_PATHS: Array[String] = [
	"res://game/shaders/post_process.gdshader",
	"res://game/shaders/overcast_sky.gdshader",
	"res://game/shaders/terrain_ground.gdshader",
	"res://game/shaders/water_surface.gdshader",
]

const AUDIO_PATHS: Array[String] = [
	"res://game/assets/ww1/audio/ui/metal_click_01.wav",
	"res://game/assets/ww1/audio/weapons/smle/smle_fire_close_01.wav",
	"res://game/assets/ww1/audio/ambience/wind_trench.ogg",
	"res://game/assets/ww1/audio/ambience/distant_battle.ogg",
]

const CONTENT_PATHS: Array[String] = [
	"res://game/data/eras.json",
	"res://game/data/weapons.json",
	"res://game/data/enemies.json",
	"res://game/data/maps.json",
	"res://game/data/missions.json",
	"res://game/data/ww1/roles_ww1.json",
	"res://game/data/ww1/missions_ww1.json",
	"res://game/data/ww1/sector_ancre_juniper.json",
	"res://game/data/ww1/identity_ww1.json",
]


static func overall_progress(effective_done: float, total: float) -> float:
	if total <= 0.0:
		return 1.0
	return clampf(effective_done / total, 0.0, 1.0)


static func percent(progress01: float) -> int:
	return int(round(clampf(progress01, 0.0, 1.0) * 100.0))


static func stage_label_for_path(path: String) -> String:
	if path.contains("/characters/"):
		return "Loading era character assets"
	if path.contains("/audio/"):
		return "Loading audio beds and cues"
	if path.ends_with(".gdshader"):
		return "Compiling mission shaders"
	if path.contains("/data/"):
		return "Reading local content tables"
	if path.ends_with("mission.tscn"):
		return "Preparing mission scenes and world"
	return "Preparing deployment resources"


static func failure_message(reason: String) -> String:
	var clean := reason.strip_edges()
	if clean == "":
		return "Deployment preparation failed. Return to the command post and try again."
	return "Deployment preparation failed: %s. Return to the command post and try again." % clean


static func timeout_message() -> String:
	return "Deployment preparation timed out while loading mission resources. Return to the command post and try again."


static func ready_status() -> String:
	return "Mission resources ready. Entering the briefing."
