"""App screen state machine (pure Python subset; Godot scenes drive the UI)."""

from __future__ import annotations

from enum import Enum


class Screen(str, Enum):
    HUB = "hub"  # Tabbed command shell, Deploy tab
    CONTRACTS = "contracts"
    ARMORY = "armory"
    LOADING = "loading"
    MISSION = "mission"
    RESULTS = "results"


TRANSITIONS = {
    Screen.HUB: {Screen.CONTRACTS},
    Screen.CONTRACTS: {Screen.ARMORY},
    Screen.ARMORY: {Screen.LOADING},
    Screen.LOADING: {Screen.MISSION, Screen.HUB},
    Screen.MISSION: {Screen.RESULTS},
    Screen.RESULTS: {Screen.HUB},
}


class AppFlow:
    """Screen navigation state machine for the locked deployment flow:
    Command shell Deploy -> Contracts -> Armory -> Loading -> Mission -> Results -> Deploy."""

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

    def go_to_contracts(self) -> bool:
        return self.transition(Screen.CONTRACTS)

    def go_to_armory(self) -> bool:
        return self.transition(Screen.ARMORY)

    def begin_loading(self) -> bool:
        return self.transition(Screen.LOADING)

    def start_mission(self) -> bool:
        return self.transition(Screen.MISSION)

    def finish_mission(self) -> bool:
        return self.transition(Screen.RESULTS)

    def return_to_hub(self) -> bool:
        return self.transition(Screen.HUB)
