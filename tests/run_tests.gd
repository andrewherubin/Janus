extends SceneTree

## Headless test entrypoint.
##
## Usage:
##   godot --headless --path . --script res://tests/run_tests.gd
##   godot --headless --path . --script res://tests/run_tests.gd -- --filter rng
##   godot --headless --path . --script res://tests/run_tests.gd -- --dir res://tests/fixtures/runner/pass
##   godot --headless --path . --script res://tests/run_tests.gd -- --shard-index 0 --shard-count 2
##
## Exit codes: 0 = all tests passed; 1 = test failure or runner error; 2 = bad arguments.

const TestRunner = preload("res://tests/framework/test_runner.gd")
const RunnerArgs = preload("res://tests/framework/runner_args.gd")
const USAGE: String = RunnerArgs.USAGE


func _initialize() -> void:
	var parsed: Dictionary = RunnerArgs.parse(OS.get_cmdline_user_args())
	if not bool(parsed["ok"]):
		print("ERROR: %s" % parsed["error"])
		print(USAGE)
		quit(2)
		return

	var runner: RefCounted = TestRunner.new(
		parsed["dirs"],
		parsed["filter"],
		parsed["files"],
		parsed["shard_index"],
		parsed["shard_count"],
		parsed["timings_json"],
		parsed["allow_empty"],
	)
	var summary: Dictionary = runner.run()
	var failed: bool = int(summary["failed"]) > 0 or not str(summary["error"]).is_empty()
	quit(1 if failed else 0)
