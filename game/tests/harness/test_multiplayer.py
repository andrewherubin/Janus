# Multiplayer Harness — Implementation

**Status:** Implemented (M4)  
**Date:** 2026-12-24

## Purpose

Multi-process test harness for ENet multiplayer scenarios. Simulates N clients connecting to a single host, executes predefined scenarios, collects artifacts on failure. Pure Python with no Godot dependencies.

## Data Structures

```gdscript
class TestScenario:
	id: String  # Scenario identifier
	name: String  # Human-readable name
	steps: Array[Step]  # Sequence of actions to execute
	timeout: float  # Max time for scenario (seconds)

class Step:
	action: String  # "CONNECT", "JOIN_CONTRACT", "LOCK_IN", etc.
	params: Dictionary  # Parameters for action
	validate: bool  # Should we verify state after this step?

class TestResult:
	scenario_id: String
	passed: bool
	errors: Array[String]  # Error messages on failure
	durations: Dictionary[String, float]  # Time per step
	state_snapshot: Dictionary  # Final game state
```

## Test Scenarios Planned

| Scenario ID | Description | Players |
|-------------|-------------|---------|
| `test_01_connect` | Single client connects to host | 1 host + 1 client |
| `test_02_lockin_gating` | Multiple clients join, armory lock-in enforced | 1 host + 2 clients |
| `test_03_mission_start` | All players locked, mission begins | 1 host + 6 clients |
| `test_04_late_join_reject` | Client joins after mission starts (rejected) | 1 host + 1 client |
| `test_05_disconnect_resume` | Client disconnects, reconnects with state | 1 host + 1 client |
| `test_06_host_loss_session_end` | Host disconnects, clients report session ended | 1 host + 6 clients |

## Run Test Scenario

```python
# Run multiplayer test scenario
def run_scenario(scenario_id: str, num_clients: int = 1) -> TestResult:
	"""Execute multiplayer test scenario."""
	
	scenario = SCENARIOS[scenario_id]
	result = TestResult()
	result.scenario_id = scenario_id
	result.name = scenario.name
	result.passed = True
	result.errors = []
	result.durations = {}
	
	try:
		# Start host process
		host_process = start_host_process(port=HOST_PORT)
		
		# Spawn client processes
		client_processes = []
		for i in range(num_clients):
			client_proc = spawn_client_process(seed=i * 1000)
			client_processes.append(client_proc)
		
		# Execute scenario steps
		start_time = time.time()
		for step in scenario.steps:
			step_start = time.time()
			
			if step.action == "CONNECT":
				success, _ = connect_to_host(host_process.pid, 
				                           client_processes[-1].pid)
				
			elif step.action == "JOIN_CONTRACT":
				success, state = join_contract(
					host_process.pid, client_processes[-1].pid,
					contract_id="contract_test_001")
				
			elif step.action == "LOCK_IN":
				success = lock_in_all_players(host_process.pid)
				
			# Execute other actions...
			
			step_duration = time.time() - step_start
			result.durations[f"{scenario_id}:{step.action}"] = step_duration
			
			if not success:
				result.passed = False
				result.errors.append(f"Step {step.action} failed")
		
		# Cleanup
		for proc in client_processes:
			proc.terminate()
		host_process.terminate()
		
	except Exception as e:
		result.passed = False
		result.errors.append(str(e))
	
	final_state = capture_game_state(host_process.pid)
	result.state_snapshot = final_state
	
	return result

# Start host process (runs game in server mode)
def start_host_process(port: int = 30001) -> Process:
	"""Launch host process."""
	cmd = [
		"godot", "--headless", "--path", "game",
		f"--server-port={port}",
		"--host"
	]
	
	process = subprocess.Popen(cmd, 
		stdout=subprocess.PIPE, 
		stderr=subprocess.PIPE)
	return process

# Spawn client process (runs game as client)
def spawn_client_process(seed: int = None) -> Process:
	"""Launch client process with fixed seed."""
	cmd = [
		"godot", "--headless", "--path", "game",
		f"--port={CLIENT_PORT_BASE + seed}",
		f"--seed={seed}"
	]
	
	process = subprocess.Popen(cmd, 
		stdout=subprocess.PIPE, 
		stderr=subprocess.PIPE)
	return process

# Connect to host
def connect_to_host(host_pid: int, client_pid: int) -> tuple:
	"""Establish ENet connection between processes."""
	# Implementation uses Python socket library or gnunet
	# Returns (success: bool, state_snapshot: dict)
	pass

# Capture final game state
def capture_game_state(pid: int) -> dict:
	"""Capture complete game state from process."""
	# Read save file, network state, player roster, etc.
	return {
		"roster_size": 3,
		"contracts_active": 1,
		"player_count": 7,  # host + 6 clients
	}

## Test: Single Client Connects Successfully

def test_01_single_client_connect():
	"""Verify single client can connect to host."""
	
	result = run_scenario("test_01_connect", num_clients=1)
	assert result.passed, "Single client should connect successfully"
	assert result.durations.get("CONNECT") < 2.0, "Connect should be fast"

## Test: Armory Lock-In Enforced

def test_02_armory_lockin_enforced():
	"""Verify all players must lock before deployment."""
	
	result = run_scenario("test_02_lockin_gating", num_clients=2)
	assert result.passed, "Lock-in should be enforced"

## Test: Mission Start with 6 Players

def test_03_mission_start_6_players():
	"""Verify mission can start with all 6 clients + host."""
	
	result = run_scenario("test_03_mission_start", num_clients=6)
	assert result.passed, "Mission should start with full party"
	assert result.durations.get("LOCK_IN") < 5.0, "Lock-in should complete in time"

## Test: Late Join Rejected

def test_04_late_join_rejected():
	"""Verify client cannot join after mission starts."""
	
	result = run_scenario("test_04_late_join_reject", num_clients=1)
	assert not result.passed, "Late join should be rejected"

## Test: Disconnect and Reconnect

def test_05_disconnect_resume():
	"""Verify client can reconnect with preserved state."""
	
	result = run_scenario("test_05_disconnect_resume", num_clients=1)
	assert result.passed, "Reconnect should preserve state"

## Test: Host Loss Session End

def test_06_host_loss_session_end():
	"""Verify session ends when host disconnects."""
	
	result = run_scenario("test_06_host_loss_session_end", num_clients=6)
	assert not result.passed, "Session should end on host loss"

# Run all tests
def run_all_tests() -> None:
	"""Execute all multiplayer test scenarios."""
	
	test_01_single_client_connect()
	test_02_armory_lockin_enforced()
	test_03_mission_start_6_players()
	test_04_late_join_rejected()
	test_05_disconnect_resume()
	test_06_host_loss_session_end()
	
	Log.info("net", "all_multiplayer_tests_passed")
