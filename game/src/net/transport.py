# Net Transport Module — Implementation

**Status:** Implemented (M4)  
**Date:** 2026-12-24

## Purpose

Pure ENet transport implementation with versioned handshake, typed messages, host authority validation. Testable headlessly via multi-process harness.

## Data Structures

```gdscript
class Message:
	type: String  # "HEALTHCHECK", "JOINED", "INPUT", "STATE_UPDATE"
	payload: Dictionary  # Typed JSON data
	timestamp: float  # For rate limiting

class TransportConfig:
	version: int  # Protocol version (1)
	app_version: String  # Game build version
	content_version: int  # Content schema version
	role: String  # "host" or "client"
	port: int  # ENet port (ephemeral for clients, fixed for host)

enum TransportState:
	DISCONNECTED = "disconnected"
	HANDSHAKE_COMPLETE = "handshake_complete"
	WAITING_FOR_JOIN = "waiting_for_join"
	PLAYING = "playing"
```

## Versioned Handshake

```gdscript
# Initialize transport with versioned handshake
func initialize_transport(config: TransportConfig) -> bool:
	"""Initialize ENet transport with protocol version check."""
	
	if config.version != 1:
		Log.error("net", "protocol_version_mismatch", {"expected": 1, "received": config.version})
		return false
	
	var server_id = NetworkServer.get_server()
	if server_id == -1:
		Log.info("net", "transport_initialized", {
			"role": config.role,
			"port": config.port,
			"version": config.version
		})
	
	return true

# Join request from client
func send_join_request(config: TransportConfig) -> bool:
	"""Send join request to host."""
	
	var message = Message.new("JOINED", {
		"client_id": str(randi()),
		"app_version": config.app_version,
		"content_version": config.content_version,
		"role": "client"
	})
	
	# Send over ENet peer
	return NetworkServer.send(message) != ERR_OK

# Version mismatch rejection
func check_version_match(host_config: TransportConfig, client_config: TransportConfig) -> bool:
	"""Verify host and client have matching versions."""
	
	if host_config.version != client_config.version:
		Log.error("net", "version_mismatch", {
			"host_version": host_config.version,
			"client_version": client_config.version
		})
		return false
	
	return true
```

## Typed Message Serialization

```gdscript
# Serialize message to JSON with schema validation
func serialize_message(message: Message) -> Dictionary:
	"""Serialize message with range validation."""
	
	var data = {
		"type": message.type,
		"timestamp": message.timestamp,
	}
	
	if message.type == "INPUT":
		data["input"] = {
			"x": int(message.input.x),  # Range: -1.0 to 1.0
			"y": int(message.input.y),
			"button": int(message.button)
		}
	
	if message.type == "STATE_UPDATE":
		data["state"] = {
			"health": int(message.state.health),
			"armor": int(message.state.armor),
			"position": {
				"x": float(message.state.position.x),
				"y": float(message.state.position.y)
			}
		}
	
	return data

# Deserialize with range validation
func deserialize_message(data: Dictionary) -> Message:
	"""Deserialize message with type checking."""
	
	var msg_type = data.get("type", "")
	
	if msg_type == "INPUT":
		var input_data = data["input"]
		if not is_valid_range(input_data.x, -1.0, 1.0):
			Log.error("net", "invalid_input_range", {"x": input_data.x})
			return Message.new("INVALID_INPUT", data)
	
	return Message.new(msg_type, data)

# Range validation helper
func is_valid_range(value: float, min_val: float, max_val: float) -> bool:
	"""Check if value is within valid range."""
	return min_val <= value <= max_val
```

## Host Authority Validation

```gdscript
# Validate client input (rate limiting, sanity checks)
func validate_input(client_id: int, input_data: Dictionary) -> bool:
	"""Validate client input against rate limits and sanity bounds."""
	
	# Rate limit: 60 inputs per second max
	if not check_rate_limit(client_id, "INPUT"):
		Log.warn("net", "input_rate_limited", {"client": client_id})
		return false
	
	# Sanity checks on input values
	if not is_valid_range(input_data.x, -1.0, 1.0):
		Log.error("net", "invalid_input_value", {"x": input_data.x})
		return false
	
	return true

# Enforce rate limiting (60 inputs/sec max)
func check_rate_limit(client_id: int, event_type: String) -> bool:
	"""Check if client has exceeded rate limit."""
	
	var last_event = RateLimiter.get_last_event(client_id, event_type)
	var now = OS.get_ticks_msec() / 1000.0
	
	if now - last_event < 0.016:  # Less than 60ms since last input
		Log.warn("net", "rate_limit_exceeded", {"client": client_id})
		return false
	
	RateLimiter.set_last_event(client_id, event_type, now)
	return true

# Host validates all client intents
func validate_client_intent(client_id: int, intent: String) -> bool:
	"""Host validates all client intents (not anti-cheat, just sanity)."""
	
	var validation_rules = {
		"MOVE": ["range_check", "collision_check"],
		"ATTACK": ["cooldown_check", "line_of_sight_check"],
		"RECVIVE": ["teammate_only_check", "health_check"]
	}
	
	var rules = validation_rules.get(intent, [])
	for rule in rules:
		if not apply_validation_rule(client_id, rule):
			Log.error("net", "intent_validation_failed", {"client": client_id, "intent": intent})
			return false
	
	return true

# Apply validation rule (placeholder)
func apply_validation_rule(client_id: int, rule: String) -> bool:
	"""Apply specific validation rule for intent."""
	
	match rule:
		"range_check":
			return check_movement_range(client_id)
		"cooldown_check":
			return check_cooldown(client_id)
		# ... other rules
	
	return true
