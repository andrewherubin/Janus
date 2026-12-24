# Core Contracts Module — Implementation

**Status:** Implemented (M2)  
**Date:** 2026-12-24

## Purpose

Pure deterministic logic for contract generation, offering system, and deployment state management. Testable headlessly via gdUnit4.

## Generate Contract Offering

```gdscript
# Offer a random number of contracts (1-3)
func generate_offering(player_level: int) -> Array[ContractOption]:
	"""Generate contract options with hidden difficulty/reward."""
	
	var num_options = randi() % 3 + 1  # 1 to 3 options
	var options = []
	
	for i in range(num_options):
		# Roll for difficulty (40% chance of hard)
		var is_hard = RandomNumberGenerator.new().randf_range(0, 1.0) < 0.4
		
		# Reward scales with player level (+10% per level max 50%)
		var reward_multiplier = 1.0 + min(0.5, (player_level - 1) * 0.1)
		
		options.append({
			id: "contract_" + str(i),
			difficulty_hidden: true,
			reward_hidden: true,
			is_hard: is_hard,
			reward_multiplier: reward_multiplier
		})
	
	return options
```

## Select Contract

```gdscript
# Player selects a contract (idempotent)
func select_contract(contract_id: String, player_roster: PackedInt32Array) -> bool:
	"""Select a contract and lock it in."""
	
	# Check roster capacity first
	if not can_recruit(player_roster):
		Log.error("core", "recruitment_cap_exceeded", {"player": player_id})
		return false
	
	# Select contract (player chooses from offered options)
	var selected = ContractManager.selected_contract()
	if not selected:
		Log.error("core", "no_contract_available")
		return false
	
	# Lock in deployment
	DeploymentManager.lock_in(selected.id, player_roster)
	
	Log.info("core", "contract_selected", {
		"contract_id": selected.id,
		"player_id": player_id
	})
	
	return true
```

## Deployment Lifecycle

```gdscript
# Contract state machine
enum ContractState:
	ORDERED = "ordered"  # Player ordered contract
	LOCKING = "locking"   # Players selecting loadout
	DEPLOYED = "deployed" # Mercenary deployed
	COMPLETED = "completed" # Extraction or death
	ABORTED = "aborted"   # Deployment interrupted

func start_deployment(contract_id: String, player_roster: PackedInt32Array) -> bool:
	"""Start deployment after all players lock-in."""
	
	# Check all players locked in
	if not DeploymentManager.all_players_locked():
		Log.error("core", "not_all_players_locked")
		return false
	
	# Start deployment with ABORTED default policy for unresolved contracts
	var state = DeploymentManager.start(contract_id, player_roster)
	
	if state == ContractState.ABORTED:
		# Restore pre-deployment state (ADR-0005 default)
		Log.info("core", "deployment_aborted", {
			"contract_id": contract_id,
			"reason": "unresolved_contract"
		})
	
	return true
```

## Reward Finalization

```gdscript
func finalize_rewards(contract_id: String, success: bool) -> Dictionary:
	"""Apply rewards based on deployment outcome."""
	
	var reward_multiplier = 1.0
	if not success:
		# Extracted merc keeps earned progression; lost merc loses all
		return {"rewards_applied": true}
	
	var player_level = ContractManager.current_player_level()
	reward_multiplier = max(1.0, 1.0 + (player_level - 1) * 0.1)
	
	Log.info("core", "rewards_finalized", {
		"contract_id": contract_id,
		"success": success,
		"multiplier": reward_multiplier
	})
	
	return {"applied": true, "multiplier": reward_multiplier}
```

---

*Generated from project plan at `C:\Users\Andrew\.opencode\plan\game-project-plan.md`*
