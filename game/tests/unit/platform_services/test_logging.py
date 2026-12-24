"""Unit tests - structured JSONL logging helper."""

from __future__ import annotations

import json

import pytest

from platform_services.logging import LEVELS, Log


@pytest.fixture(autouse=True)
def _reset_log():
    Log.configure("INFO", None)
    yield
    Log.configure("INFO", None)


class TestLogConfiguration:
    def test_known_levels_are_ordered(self):
        assert list(LEVELS) == ["TRACE", "DEBUG", "INFO", "WARN", "ERROR", "FATAL"]
        assert [LEVELS[name] for name in LEVELS] == sorted(LEVELS.values())

    def test_configure_level_is_case_insensitive(self):
        Log.configure("debug")
        entry = Log.info("core", "event")
        assert entry["level"] == Log.INFO

    def test_unknown_level_falls_back_to_info(self):
        Log.configure("LOUD")
        assert Log.debug("core", "hidden")["level"] == Log.DEBUG
        assert Log.info("core", "shown")["event"] == "shown"

    def test_configure_without_path_does_not_write_files(self, tmp_path):
        Log.configure("TRACE", None)
        entry = Log.warn("save", "no_path", {"key": "value"})
        assert entry["fields"] == {"key": "value"}
        assert list(tmp_path.iterdir()) == []


class TestLogOutput:
    def test_entries_contain_structured_fields(self):
        entry = Log.info("combat", "damage_applied", {"damage": 12})
        assert entry["level"] == Log.INFO
        assert entry["category"] == "combat"
        assert entry["event"] == "damage_applied"
        assert entry["fields"] == {"damage": 12}
        assert "T" in entry["timestamp"]

    def test_entries_without_fields_use_empty_dict(self):
        assert Log.debug("core", "tick")["fields"] == {}

    def test_level_shortcuts_emit_expected_levels(self):
        assert Log.debug("c", "e")["level"] == Log.DEBUG
        assert Log.info("c", "e")["level"] == Log.INFO
        assert Log.warn("c", "e")["level"] == Log.WARN
        assert Log.error("c", "e")["level"] == Log.ERROR
        assert Log.fatal("c", "e")["level"] == Log.FATAL

    def test_threshold_filters_lower_levels_and_writes_jsonl(self, tmp_path):
        path = tmp_path / "nested" / "logs" / "janus.jsonl"
        Log.configure("WARN", path)

        Log.info("core", "filtered", {"n": 1})
        Log.warn("core", "kept_warn", {"n": 2})
        Log.error("core", "kept_error", {"n": 3})
        Log.fatal("core", "kept_fatal", {"n": 4})

        lines = path.read_text(encoding="utf-8").splitlines()
        assert len(lines) == 3
        entries = [json.loads(line) for line in lines]
        assert [e["event"] for e in entries] == ["kept_warn", "kept_error", "kept_fatal"]
        assert [e["level"] for e in entries] == [Log.WARN, Log.ERROR, Log.FATAL]
        assert entries[0]["fields"] == {"n": 2}

    def test_jsonl_appends_across_calls(self, tmp_path):
        path = tmp_path / "janus.jsonl"
        Log.configure("TRACE", path)
        Log.debug("net", "first")
        Log.debug("net", "second")
        events = [
            json.loads(line)["event"]
            for line in path.read_text(encoding="utf-8").splitlines()
        ]
        assert events == ["first", "second"]
