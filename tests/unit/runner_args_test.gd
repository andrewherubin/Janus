extends "res://tests/framework/test_case.gd"

## Headless test runner argument parser and sharding/timings tests.

const RunnerArgs = preload("res://tests/framework/runner_args.gd")
const TestRunner = preload("res://tests/framework/test_runner.gd")
const ALPHA := "res://tests/fixtures/runner/sample/alpha_test.gd"
const BETA := "res://tests/fixtures/runner/sample/beta_test.gd"


func test_parse_defaults_and_options() -> void:
	var defaults: Dictionary = RunnerArgs.parse(PackedStringArray())
	assert_true(defaults["ok"])
	assert_eq(defaults["error"], "")
	assert_eq(defaults["dirs"], [])
	assert_eq(defaults["files"], [])
	assert_eq(defaults["filter"], "")
	assert_eq(defaults["shard_index"], 0)
	assert_eq(defaults["shard_count"], 1)
	assert_eq(defaults["timings_json"], "")
	assert_false(defaults["allow_empty"])

	var parsed: Dictionary = RunnerArgs.parse(
		PackedStringArray([
			"--filter",
			"rng",
			"--dir",
			"res://tests/unit",
			"--file",
			ALPHA,
			"--shard-index",
			"1",
			"--shard-count",
			"3",
			"--timings-json",
			"user://timings.json",
			"--allow-empty",
		])
	)
	assert_true(parsed["ok"])
	assert_eq(parsed["filter"], "rng")
	assert_eq(parsed["dirs"], ["res://tests/unit"])
	assert_eq(parsed["files"], [ALPHA])
	assert_eq(parsed["shard_index"], 1)
	assert_eq(parsed["shard_count"], 3)
	assert_eq(parsed["timings_json"], "user://timings.json")
	assert_true(parsed["allow_empty"])


func test_parse_rejects_invalid_arguments() -> void:
	for args: Array in [
		["--filter"],
		["--dir"],
		["--file"],
		["--shard-index"],
		["--shard-count"],
		["--timings-json"],
		["--unknown"],
		["--shard-index", "x"],
		["--shard-count", "x"],
		["--shard-count", "0"],
		["--shard-index", "-1"],
		["--shard-index", "2", "--shard-count", "2"],
	]:
		var parsed: Dictionary = RunnerArgs.parse(PackedStringArray(args))
		assert_false(parsed["ok"], str(args))
		assert_true(not str(parsed["error"]).is_empty(), str(args))


func test_runner_explicit_files_shards_and_timings_json() -> void:
	var timing_path := "user://runner_framework_timing.json"
	var global_timing := ProjectSettings.globalize_path(timing_path)
	DirAccess.remove_absolute(global_timing)
	var runner := TestRunner.new([], "", [ALPHA, BETA], 0, 2, timing_path, true)
	var summary: Dictionary = runner.run()
	assert_true(str(summary["error"]).is_empty(), str(summary["error"]))
	assert_eq(summary["passed"], 1)
	assert_eq(summary["failed"], 0)
	assert_eq(summary["total"], 1)
	assert_eq(summary["test_files"], 1)

	var timing_file := FileAccess.open(timing_path, FileAccess.READ)
	assert_true(timing_file != null)
	var payload: Variant = JSON.parse_string(timing_file.get_as_text())
	timing_file.close()
	assert_true(payload is Dictionary)
	var payload_dict: Dictionary = payload
	var files: Dictionary = payload_dict["files"]
	var tests: Dictionary = payload_dict["tests"]
	assert_true(files.has(ALPHA))
	assert_false(files.has(BETA))
	assert_true(tests.has(ALPHA + "::test_alpha"))
	assert_true(float(tests[ALPHA + "::test_alpha"]) >= 0.0)
	DirAccess.remove_absolute(global_timing)

	var other := TestRunner.new([], "", [ALPHA, BETA], 1, 2, "", false)
	var other_summary: Dictionary = other.run()
	assert_eq(other_summary["passed"], 1)
	assert_eq(other_summary["failed"], 0)


func test_runner_allow_empty_and_no_match_error() -> void:
	var strict := TestRunner.new([], "does_not_exist_filter", [ALPHA], 0, 1, "", false)
	var strict_summary: Dictionary = strict.run()
	assert_eq(strict_summary["total"], 0)
	assert_true(str(strict_summary["error"]).contains("No tests matched"))

	var relaxed := TestRunner.new([], "does_not_exist_filter", [ALPHA], 0, 1, "", true)
	var relaxed_summary: Dictionary = relaxed.run()
	assert_eq(relaxed_summary["passed"], 0)
	assert_eq(relaxed_summary["failed"], 0)
	assert_true(str(relaxed_summary["error"]).is_empty())
