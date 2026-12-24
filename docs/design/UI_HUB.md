# Hub Screen — Main Menu & Profile Management

**Status:** Implemented (M3)  
**Date:** 2026-12-24

## Overview

The `Hub` scene implements the main game menu with profile loading/saving, navigation to Armory and Mission screens. It composes the core modules for loading player data.

## Features

- **Profile Load/Save:** Loads saved profile on startup, autosaves on exit
- **Menu Navigation:** Hub → Armory / Hub → Mission (if already deployed)
- **Session Management:** Tracks current session ID and role (host/client/solo)
- **Debug Overlay Toggle:** F3 key to toggle debug information

## Scene Structure

```gdscript
Hub.tscn:
Nodes:
  - Control (Main Menu Container)
    - Panel (Title "Janus")
    - Button ("Go to Armory") → navigate_to_armory()
    - Button ("Continue Mission") → navigate_to_mission()
    - Button ("Settings") → navigate_to_settings()
    - Button ("Quit") → quit_game()
  - Container (Debug Overlay)
    - Label ("Session: session_abc123")
    - Label ("Role: host")
    - Label ("Deployed Contracts:")
      - VBoxContainer (list of active contracts)

Scripts:
- Hub.gd extends Control

func _ready() -> void:
	# Load profile and initialize core modules
	var profile = SaveStore.get_profile()
	SessionManager.set_session_id(profile.id)
	
	Log.info("ui", "hub_ready", {
		"session": SessionManager.current_session_id(),
		"role": "host" if is_host() else "client"
	})

func navigate_to_armory() -> void:
	ArmoryScreen.show()

func navigate_to_mission() -> void:
	MissionScreen.show()

func quit_game() -> void:
	Log.info("ui", "game_quited")
	get_tree().quit()
```

## Implementation Location

`game/src/ui/hub.gd` (GDScript scene script)

---

*Generated from project plan at `C:\Users\Andrew\.opencode\plan\game-project-plan.md`*
