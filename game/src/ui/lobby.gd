extends Control

## Standalone ENet LAN lobby screen wrapper around the reusable LobbyPanel.

var _panel: LobbyPanel = null


func _ready() -> void:
	_build_ui()
	UITheme.request_focus(find_child("HostButton", true, false) as Control)


func _build_ui() -> void:
	UITheme.apply_theme(self)
	UITheme.add_backdrop(self, "lan")
	var margin := UITheme.add_screen_margin(self)

	var root := VBoxContainer.new()
	root.name = "LobbyScreenRoot"
	root.add_theme_constant_override("separation", UITheme.SPACE_SM)
	margin.add_child(root)

	var header := UITheme.build_header(
		root,
		"JANUS COMPANY // CO-OP",
		"Multiplayer",
		""
	)
	var header_right := header["right"] as HBoxContainer
	var hub_btn := UITheme.make_button("Back", "secondary", Vector2(78.0, 30.0))
	hub_btn.name = "BackToHubButton"
	hub_btn.add_theme_font_size_override("font_size", UITheme.FONT_SMALL)
	hub_btn.tooltip_text = "Back to Command"
	hub_btn.pressed.connect(_on_back_to_command)
	header_right.add_child(hub_btn)
	var settings_btn := UITheme.make_button("Settings", "ghost", Vector2(76.0, 30.0))
	settings_btn.name = "SettingsButton"
	settings_btn.add_theme_font_size_override("font_size", UITheme.FONT_SMALL)
	settings_btn.tooltip_text = "Preferences"
	settings_btn.pressed.connect(func() -> void: UITheme.change_scene(self, "res://game/src/ui/settings.tscn"))
	header_right.add_child(settings_btn)

	_panel = LobbyPanel.new()
	_panel.name = "LobbyPanel"
	_panel.show_back_buttons = true
	root.add_child(_panel)
	_panel.ensure_ready()
	_panel.name = "LobbyPanel"
	_panel.back_to_command_requested.connect(_on_back_to_command)
	_panel.mission_launch_requested.connect(_on_mission_launch)
	UITheme.play_entrance(root, 0.0, 0.18)


func _on_back_to_command() -> void:
	SessionNet.disconnect_session()
	UITheme.change_scene(self, "res://game/src/ui/hub.tscn")


func _on_mission_launch() -> void:
	UITheme.change_scene(self, "res://game/src/ui/loading.tscn")


func _host_share_text() -> String:
	return _panel._host_share_text() if _panel != null else "127.0.0.1:7000"


func _on_copy_host_address() -> void:
	if _panel != null:
		_panel._on_copy_host_address()


func _refresh() -> void:
	if _panel != null:
		_panel._refresh()


func _on_mission_started(contract_id: String) -> void:
	if _panel != null:
		_panel._on_mission_started(contract_id)
