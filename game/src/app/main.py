"""App screen state machine (pure Python subset; Godot scenes drive the UI)."""

from __future__ import annotations

from enum import Enum


class Screen(str, Enum):
    DEPLOY = "deploy"
    SECTION = "section"
    LAN = "lan"
    LOADING = "loading"
    MISSION = "mission"
    RESULTS = "results"


TRANSITIONS = {
    Screen.DEPLOY: {Screen.SECTION, Screen.LAN, Screen.LOADING},
    Screen.SECTION: {Screen.DEPLOY, Screen.LAN},
    Screen.LAN: {Screen.DEPLOY, Screen.SECTION},
    Screen.LOADING: {Screen.MISSION, Screen.DEPLOY},
    Screen.MISSION: {Screen.RESULTS},
    Screen.RESULTS: {Screen.DEPLOY, Screen.SECTION},
}


class AppFlow:
    """3-tab shell navigation: DEPLOY / SECTION / LAN plus deployment flow.

    Deploy -> Loading -> Mission -> Results -> Deploy. Loading failure returns
    to Deploy. Results can send the player onward to Deploy or Section.
    """

    def __init__(self, start: Screen = Screen.DEPLOY):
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

    def go_to_deploy(self) -> bool:
        return self.transition(Screen.DEPLOY)

    def go_to_section(self) -> bool:
        return self.transition(Screen.SECTION)

    def go_to_lan(self) -> bool:
        return self.transition(Screen.LAN)

    def begin_loading(self) -> bool:
        return self.transition(Screen.LOADING)

    def start_mission(self) -> bool:
        return self.transition(Screen.MISSION)

    def finish_mission(self) -> bool:
        return self.transition(Screen.RESULTS)

    def return_to_deploy(self) -> bool:
        return self.transition(Screen.DEPLOY)
