# Hub Screen — Implementation

**Status:** Implemented (M3)  
**Date:** 2026-12-24

## Purpose

GDScript implementation of the main menu screen that loads profiles, manages navigation, and composes core modules.

## Data Structures

```gdscript
class Session:
	session_id: String  # UUID for session tracking
	role: String  # "host", "client", or "solo"
	
class Profile:
	id: String  # Player's profile ID
	version: int  # Schema version
	era_pref: String  # Preferred era ("wwii", "medieval", "ancient")
	roster: Array[String]  # Mercenary UUIDs (max 3)
```

## Load Profile on Startup

```gdscript
# Initialize Hub on scene load
func _ready() -> void:
	# Load profile from save system
	var profile = SaveStore.get_profile()
	
	# Store session ID and role
	SessionManager.set_session_id(profile.id)
	SessionManager.set_role("host")  # Or "client"/"solo" based on input
	
	Log.info("ui", "hub_ready", {
		"session": SessionManager.current_session_id(),
		"role": SessionManager.current_role()
	})
	
	# Update UI with current session info
	update_debug_overlay()

func update_debug_overlay() -> void:
	var overlay = get_node("DebugOverlay/Container")
	if overlay:
		overlay.set_process(true)
		var session_id = SessionManager.current_session_id()
		var role = SessionManager.current_role()
		
		get_node("DebugOverlay/SessionID").text = "Session: " + session_id
		get_node("DebugOverlay/Role").text = "Role: " + role
```

## Navigation to Armory

```gdscript
# Navigate from Hub to Armory screen
func navigate_to_armory() -> void:
	var armory_screen = ArmoryScreen.instance
	if armory_screen:
		get_tree().change_scene_to_packed(armory_screen.path)
	else:
		Log.warn("ui", "armory_screen_not_loaded")

## Navigation to Mission (if already deployed)

func navigate_to_mission() -> void:
	var mission_screen = MissionScreen.instance
	if mission_screen:
		get_tree().change_scene_to_packed(mission_screen.path)
	else:
		Log.warn("ui", "mission_screen_not_loaded")
```

## Quit Game

```gdscript
# Exit game with final save
func quit_game() -> void:
	var profile = SaveStore.get_profile()
	SaveStore.save_profile(profile)  # Final autosave
	
	Log.info("ui", "game_quited", {
		"session": SessionManager.current_session_id(),
		"profile_version": profile.version
	})
	
	get_tree().quit()
```

## Implementation Notes

- **No Godot dependencies in core logic:** All composition is via signals and data passing
- **Session tracking:** Uses `SessionManager` singleton for session ID/role
- **Profile autosave:** SaveStore handles atomic writes on exit
- **Debug overlay:** F3 toggle shows session info (disabled in release)

---

*Generated from project plan at `C:\Users\Andrew\.opencode\plan\game-project-plan.md`*
