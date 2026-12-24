extends SceneTree

## Headless test entrypoint.
##
## Usage:
##   godot --headless --path . --script res://tests/run_tests.gd
##   godot --headless --path . --script res://tests/run_tests.gd -- --filter rng
##   godot --headless --path . --script res://tests/run_tests.gd -- --dir res://tests/fixtures/runner/pass
##
## Exit codes: 0 = all tests passed; 1 = test failure or runner error; 2 = bad arguments.

const TestRunner = preload("res://tests/framework/test_runner.gd")
const USAGE: String = "Usage: -- [--filter <text>] [--dir <res://path>]..."


func _initialize() -> void:
	var parsed: Dictionary = _parse_args(OS.get_cmdline_user_args())
	if not bool(parsed["ok"]):
		print("ERROR: %s" % parsed["error"])
		print(USAGE)
		quit(2)
		return

	var runner: RefCounted = TestRunner.new(parsed["dirs"], parsed["filter"])
	var summary: Dictionary = runner.run()
	var failed: bool = int(summary["failed"]) > 0 or not str(summary["error"]).is_empty()
	quit(1 if failed else 0)


func _parse_args(args: PackedStringArray) -> Dictionary:
	var dirs: Array[String] = []
	var filter: String = ""
	var index: int = 0
	while index < args.size():
		var arg: String = args[index]
		if arg == "--filter":
			if index + 1 >= args.size():
				return {"ok": false, "error": "--filter requires a value", "dirs": dirs, "filter": filter}
			index += 1
			filter = args[index]
		elif arg == "--dir":
			if index + 1 >= args.size():
				return {"ok": false, "error": "--dir requires a value", "dirs": dirs, "filter": filter}
			index += 1
			dirs.append(args[index])
		else:
			return {"ok": false, "error": "unknown argument: %s" % arg, "dirs": dirs, "filter": filter}
		index += 1
	return {"ok": true, "error": "", "dirs": dirs, "filter": filter}
