"""App screen state machine (pure Python subset; Godot scenes drive this later)."""

from __future__ import annotations

from enum import Enum
from typing import Optional


class Screen(str, Enum):
    HUB = "hub"
    ARMORY = "armory"
    MISSION = "mission"
    RESULTS = "results"


TRANSITIONS = {
    Screen.HUB: {Screen.ARMORY},
    Screen.ARMORY: {Screen.MISSION},
    Screen.MISSION: {Screen.RESULTS},
    Screen.RESULTS: {Screen.HUB},
}


class AppFlow:
    """Screen navigation state machine: Hub -> Armory -> Mission -> Results -> Hub."""

    def __init__(self, start: Screen = Screen.HUB):
        self.current = start
        self.history = [start]

    def can_transition(self, target: Screen) -> bool:
        return target in TRANSITIONS.get(self.current, set())

    def transition(self, target: Screen) -> bool:
        if not self.can_transition(target):
            return False
        self.current = target
        self.history.append(target)
        return True

    def go_to_armory(self) -> bool:
        return self.transition(Screen.ARMORY)

    def start_mission(self) -> bool:
        return self.transition(Screen.MISSION)

    def finish_mission(self) -> bool:
        return self.transition(Screen.RESULTS)

    def return_to_hub(self) -> bool:
        return self.transition(Screen.HUB)
