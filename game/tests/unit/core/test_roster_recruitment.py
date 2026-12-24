"""Unit Tests — Roster Module

Tests for player roster, recruitment probabilities, rarity generation."""

import sys
sys.path.insert(0, "..")  # Add game to path from tests/unit/core directory

from Janus.game.src.core.roster import RecruitProbability, ClassCapacity, recruit_merc


class TestRecruitProbability:
    """Test recruit probability distribution."""
    
    def test_common_rarity_80_percent(self):
        """Verify common merc chance is ~80%."""
        
        rng = RecruitProbability()
        common_count = 0
        uncommon_count = 0
        rare_count = 0
        
        for _ in range(1000):
            roll = rng.roll_for_rarity()
            
            if roll == "common":
                common_count += 1
            elif roll == "uncommon":
                uncommon_count += 1
            else:  # rare
                rare_count += 1
        
        assert common_count >= 700, f"Common count too low: {common_count}"
        assert uncommon_count <= 300, f"Uncommon count too high: {uncommon_count}"
        print(f"✅ Common: {common_count}, Uncommon: {uncommon_count}, Rare: {rare_count}")
    
    def test_rare_baseline_1_15(self):
        """Verify rare chance is 1/15 (~6.67%) at level 20."""
    
        rng = RecruitProbability()
        rng.level = 20  # Level 20 gives ~8% bonus (4/50 * 0.2)
        rare_count = 0
    
        for _ in range(1500):
            roll = rng.roll_for_rarity()
    
            if roll == "rare":
                rare_count += 1
    
        expected_rare = 150  # ~6.67% of 1500
        assert rare_count >= expected_rare - 10, f"Rare count too low: {rare_count} (expected ~{expected_rare})"
        print(f"✅ Rare: {rare_count}/1500 (~{rare_count/15:.2f}%)")


class TestClassCapacity:
    """Test equipment capacity by class."""
    
    def test_vanguard_capacity_4(self):
        """Verify Vanguard can equip 4 items."""
        
        capacity = ClassCapacity.get_class_capacity("vanguard")
        assert capacity == 4, f"Vanguard should have capacity 4, got {capacity}"
        print(f"✅ Vanguard capacity: {capacity}")
    
    def test_marksman_capacity_3(self):
        """Verify Marksman can equip 3 items."""
        
        capacity = ClassCapacity.get_class_capacity("marksman")
        assert capacity == 3, f"Marksman should have capacity 3, got {capacity}"
        print(f"✅ Marksman capacity: {capacity}")
    
    def test_support_capacity_2(self):
        """Verify Support can equip 2 items."""
        
        capacity = ClassCapacity.get_class_capacity("support")
        assert capacity == 2, f"Support should have capacity 2, got {capacity}"
        print(f"✅ Support capacity: {capacity}")


if __name__ == "__main__":
    import pytest
    sys.exit(pytest.main([__file__, "-v"]))
