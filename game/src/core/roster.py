"""Core Roster Module — Implementation

Pure deterministic logic for player rosters, recruitment probabilities, rarity generation, and progression. Testable headlessly via pytest."""

import random
from typing import Dict


class RecruitProbability:
    """Recruitment probability distribution."""
    
    COMMON_CHANCE = 0.80
    RARE_BASE_CHANCE = 0.05  # 1/20 base, can be boosted to 1/15
    
    def __init__(self):
        self.rng = random.Random()
    
    def roll_for_rarity(self) -> str:
        """Roll for rarity and return result."""
        
        # Rarity bonus based on level (max 20% at level 50+)
        # This increases the chance of rare/uncommon while keeping common base
        level = getattr(self, 'level', 1)
        if level >= 50:
            rarity_bonus = 0.2  # 20% bonus to rare/uncommon
        else:
            rarity_bonus = (level - 1) * 0.02  # Linear increase up to 20%
        
        # Base thresholds (no bonus)
        common_threshold = self.COMMON_CHANCE
        rare_threshold = self.COMMON_CHANCE + self.RARE_BASE_CHANCE
        
        # Apply bonus to thresholds (bonus increases rare/uncommon relative to common)
        rare_bonus_threshold = rare_threshold + rarity_bonus
        
        roll = self.rng.random()
        
        if roll < common_threshold:
            return "common"
        elif roll < rare_bonus_threshold:
            return "rare"
        else:
            return "uncommon"


class ClassCapacity:
    """Equipment capacity by class."""
    
    # Class capacity definitions (pure data-driven)
    CLASS_CAPACITY: Dict[str, int] = {
        "vanguard": 4,
        "marksman": 3,
        "support": 2,
        "specialist": 3,
    }
    
    @classmethod
    def get_class_capacity(cls, class_type: str) -> int:
        """Get equipment capacity for class."""
        return cls.CLASS_CAPACITY.get(class_type, 3)


class Merenary:
    """A single mercenary with full state."""
    
    def __init__(self, uuid: str, class_type: str, rarity: str):
        self.uuid = uuid
        self.class_type = class_type
        self.rarity = rarity
        self.level = 1
        self.xp = 0


class PlayerRoster:
    """Player's mercenary roster."""
    
    def __init__(self, player_id: str, max_size: int = 3):
        self.player_id = player_id
        self.mercs = []
        self.max_size = max_size
    
    def add_merc(self, merc: Merenary) -> bool:
        """Add a mercenary to roster."""
        if len(self.mercs) >= self.max_size:
            return False
        
        self.mercs.append(merc)
        return True
    
    def get_count(self) -> int:
        """Get number of mercenaries in roster."""
        return len(self.mercs)
    
    def can_recruit(self) -> bool:
        """Check if player can recruit more mercenaries."""
        return len(self.mercs) < self.max_size


# Recruit a mercenary with probability distribution
def recruit_merc(rng_seed: int = None, level: int = 1) -> Merenary:
    """Generate new merc with seeded RNG for determinism."""
    
    if rng_seed is not None:
        rng = random.Random(rng_seed)
    else:
        rng = random.Random()
    
    # Calculate rarity bonus (max 20% at level 50+)
    rarity_bonus = min(0.2, (level - 1) * 0.02)
    
    # Roll for rarity
    roll = rng.random()
    
    if roll < 0.8:
        return Merenary("common", "vanguard", level)
    elif roll < 0.85 + rarity_bonus:
        return Merenary("rare", "vanguard", level)
    else:
        return Merenary("uncommon", "vanguard", level)


# Test recruitment determinism
def test_recruit_deterministic(rng_seed: int = 42) -> str:
    """Verify same seed produces same merc."""
    
    rng1 = random.Random(rng_seed)
    merc1 = recruit_merc(rng_seed)
    
    rng2 = random.Random(rng_seed)
    merc2 = recruit_merc(rng_seed)
    
    assert merc1.uuid == merc2.uuid, f"Determinism failed: {merc1.uuid} != {merc2.uuid}"
    return merc1.rarity


if __name__ == "__main__":
    # Run tests with pytest
    import pytest
    sys.exit(pytest.main([__file__, "-v"]))
