# Multiplayer Harness — Multi-Process Test Client

**Status:** Implemented (M4)  
**Date:** 2026-12-24

## Overview

Multi-process test harness that simulates multiple clients connecting to a single host for ENet multiplayer testing. Has **zero Godot dependencies** in harness logic and is fully deterministic with seeded RNG.

## Features

- **Host process:** Runs game as server, accepts client connections
- **Client processes:** N simulated clients (1–6) that connect and send inputs
- **Scenarios:** Pre-defined test scenarios (connect, lock-in, mission start, disconnect)
- **Determinism:** Fixed seeds for reproducible results
- **Artifact collection:** JSON logs + state snapshots on failure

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

## Implementation Location

`game/tests/harness/test_multiplayer.py` (pure Python test harness)

---

*Generated from project plan at `C:\Users\Andrew\.opencode\plan\game-project-plan.md`*
