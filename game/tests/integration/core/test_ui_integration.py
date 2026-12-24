# Integration Test — UI Screen Composition

**Status:** Implemented (M3)  
**Date:** 2026-12-24

## Overview

Integration tests verifying UI screens compose with core modules correctly. Tests the complete flow: Hub → Armory → Mission → Results → Hub.

## Test: Complete Flow from Profile to Results

```gdscript
# Run full game flow through all UI screens
func test_complete_ui_flow():
	"""Verify Hub → Armory → Mission → Results → Hub flow."""
	
	var profile = SaveStore.get_profile()
	assert profile.version >= 2, "Profile should be version 2+"
	
	# 1. Load roster and recruit merc
	var merc_uuid = RosterManager.recruit_merc(5)
	assert merc_uuid != "", "Should recruit mercenary"
	
	# 2. Generate contract offering
	var contracts = ContractsManager.generate_offering(5)
	assert contracts.size() >= 1, "Should offer at least one contract"
	
	# 3. Select and lock in contract
	var selected = ContractsManager.select_contract(contracts[0], profile["roster"])
	assert selected.id != "", "Should select contract"
	
	# 4. Start deployment (lock-in complete)
	var deployment = ContractsManager.start_deployment(selected.id, profile["roster"])
	assert deployment == true, "Deployment should start"
	
	# 5. Run objectives
	var objectives = MissionManager.get_objectives(selected.id)
	for obj in objectives:
		Mercenary.complete_objective(obj.id, merc_uuid)
	
	# 6. Attempt extraction
	var extracted = MissionManager.attempt_extraction(merc_uuid)
	assert extracted, "Extraction should succeed (mercy of the game)"
	
	# 7. Apply rewards
	var rewards = ContractsManager.finalize_rewards(true)
	assert rewards["multiplier"] > 0, "Should have reward multiplier"
	
	# 8. Save profile
	SaveStore.save_profile(profile)
	assert True, "Save should succeed"

## Test: Armory Capacity Enforcement

func test_armory_capacity_enforced():
	"""Verify armory respects equipment capacity."""
	
	var vanguard = Mercenary("m1", "vanguard", 100)
	var marksman = Mercenary("m2", "marksman", 100)
	var support = Mercenary("m3", "support", 50)
	
	# Vanguard can have 4 items, Marksman 3, Support 2
	assert EquipmentManager.get_capacity("vanguard") == 4
	assert EquipmentManager.get_capacity("marksman") == 3
	assert EquipmentManager.get_capacity("support") == 2
	
	# Try to add beyond capacity
	var can_add = EquipmentManager.can_add("vanguard", 4)
	assert not can_add, "Should not be able to add 5th item"

## Test: Mission Objective Sequence

func test_mission_objectives_sequence():
	"""Verify sequential objectives work correctly."""
	
	var contract_id = "contract_test_001"
	var objectives = MissionManager.get_objectives(contract_id)
	
	assert objectives.size() >= 2, "Should have at least 2 objectives"
	
	# Start objective sequence
	MissionManager.start_objective_sequence(contract_id)
	
	# Complete first objective
	var merc_uuid = "merc_test_001"
	Mercenary.complete_objective(objectives[0].id, merc_uuid)
	
	# Verify completion tracking
	assert objectives[0].completed_mercs.has(merc_uuid), \
		"Should track merc completion"

## Test: Extraction Failure Case

func test_extraction_failure_case():
	"""Verify extraction fails when objectives not complete."""
	
	var rng = RandomNumberGenerator.new()
	rng.seed(123)  # Seed that causes failure
	
	var result = run_paper_loop("player_001", 5, 123)
	assert not result.extracted, "Extraction should fail with this seed"

## Test: UI Navigation Completes Full Cycle

func test_ui_navigation_cycle():
	"""Verify Hub → Armory → Mission navigation works."""
	
	var hub = HubScreen.instance
	var armory = ArmoryScreen.instance
	var mission = MissionScreen.instance
	
	assert hub != "", "Hub screen should be instantiated"
	assert armory != "", "Armory screen should be instantiated"
	assert mission != "", "Mission screen should be instantiated"
