extends RefCounted

## Minimal headless test runner. Discovers `*_test.gd` files under the configured
## directories, runs every `test_*` method on a fresh instance, and reports
## failures. It has no scene-tree, rendering, or addon dependency.

const DEFAULT_TEST_DIRS: Array[String] = [
	"res://tests/unit",
	"res://tests/integration",
	"res://tests/regression",
	"res://tests/e2e",
]
const TestErrorLogger = preload("res://tests/framework/test_error_logger.gd")

var _test_dirs: Array[String] = []
var _explicit_files: Array[String] = []
var _filter: String = ""
var _shard_index: int = 0
var _shard_count: int = 1
var _timings_json: String = ""
var _allow_empty: bool = false
var _passed: int = 0
var _failed: int = 0
var _test_files: int = 0
var _error: String = ""
var _logger = null
var _timings_files: Dictionary = {}
var _timings_tests: Dictionary = {}


func _init(
	test_dirs: Array[String] = [],
	filter: String = "",
	explicit_files: Array[String] = [],
	shard_index: int = 0,
	shard_count: int = 1,
	timings_json: String = "",
	allow_empty: bool = false,
) -> void:
	_test_dirs = test_dirs if not test_dirs.is_empty() else DEFAULT_TEST_DIRS.duplicate()
	_explicit_files = explicit_files.duplicate()
	_filter = filter
	_shard_index = shard_index
	_shard_count = max(1, shard_count)
	_timings_json = timings_json
	_allow_empty = allow_empty


## Run all matching tests. Returns a summary dictionary and prints a machine-readable
## summary line. `error` is empty on a clean run.
func run() -> Dictionary:
	_passed = 0
	_failed = 0
	_test_files = 0
	_error = ""
	_timings_files = {}
	_timings_tests = {}

	_logger = TestErrorLogger.new()
	OS.add_logger(_logger)
	var all_files: Array[String] = _discover_test_files()
	var files: Array[String] = []
	for index: int in range(all_files.size()):
		if index % _shard_count == _shard_index:
			files.append(all_files[index])
	for file_path: String in files:
		var file_start: int = Time.get_ticks_usec()
		_run_file(file_path)
		_timings_files[file_path] = float(Time.get_ticks_usec() - file_start) / 1000.0
	OS.remove_logger(_logger)
	_logger = null

	if not _allow_empty and _passed == 0 and _failed == 0 and _error.is_empty():
		_error = "No tests matched (dirs=%s, filter=%s)" % [str(_test_dirs), _filter]
	if _error.is_empty() and not _timings_json.is_empty():
		_write_timings()

	var summary: Dictionary = {
		"passed": _passed,
		"failed": _failed,
		"total": _passed + _failed,
		"test_files": _test_files,
		"error": _error,
	}
	if not _error.is_empty():
		print("ERROR: %s" % _error)
	print(
		(
			"SUMMARY passed=%d failed=%d total=%d files=%d"
			% [summary["passed"], summary["failed"], summary["total"], summary["test_files"]]
		)
	)
	return summary


func _write_timings() -> void:
	var file: FileAccess = FileAccess.open(_timings_json, FileAccess.WRITE)
	if file == null:
		_error = "Could not write timings JSON: %s" % _timings_json
		return
	file.store_string(JSON.stringify({"files": _timings_files, "tests": _timings_tests}))
	file.close()


func _discover_test_files() -> Array[String]:
	if not _explicit_files.is_empty():
		var explicit: Array[String] = []
		for path: String in _explicit_files:
			if not explicit.has(path):
				explicit.append(path)
		explicit.sort()
		return explicit
	var files: Array[String] = []
	for root: String in _test_dirs:
		_collect_test_files(root, files)
	files.sort()
	return files


func _collect_test_files(dir_path: String, out: Array[String]) -> void:
	var dir: DirAccess = DirAccess.open(dir_path)
	if dir == null:
		return
	dir.list_dir_begin()
	var entry: String = dir.get_next()
	while not entry.is_empty():
		if not entry.begins_with("."):
			var full_path: String = dir_path.path_join(entry)
			if dir.current_is_dir():
				_collect_test_files(full_path, out)
			elif entry.ends_with("_test.gd"):
				out.append(full_path)
		entry = dir.get_next()
	dir.list_dir_end()


func _run_file(path: String) -> void:
	var script: GDScript = load(path) as GDScript
	if script == null or not script.can_instantiate():
		_failed += 1
		print("FAIL %s" % path)
		print("    could not load test script (parse error or missing dependency)")
		return

	var probe: Object = script.new()
	if probe == null or not probe.has_method("get_failures") or not probe.has_method("set_current_test"):
		_failed += 1
		print("FAIL %s" % path)
		print("    test script must extend res://tests/framework/test_case.gd")
		return

	_test_files += 1
	var method_names: Array[String] = []
	for method: Dictionary in probe.get_method_list():
		var method_name: String = str(method["name"])
		if method_name.begins_with("test_") and not method_names.has(method_name):
			method_names.append(method_name)
	method_names.sort()

	for method_name: String in method_names:
		var display_name: String = "%s::%s" % [path, method_name]
		if not _filter.is_empty() and not display_name.to_lower().contains(_filter.to_lower()):
			continue
		_run_test(script, display_name, method_name)


func _run_test(script: GDScript, display_name: String, method_name: String) -> void:
	# Fresh instance per test isolates state between test methods.
	var test_start: int = Time.get_ticks_usec()
	var instance: Object = script.new()
	instance.call("set_current_test", display_name)
	_logger.reset()
	if instance.has_method("before_each"):
		instance.call("before_each")
	instance.call(method_name)
	if instance.has_method("after_each"):
		instance.call("after_each")

	var failures: Array = instance.call("get_failures") as Array
	var engine_errors: Array[String] = _logger.get_errors()
	for engine_error: String in engine_errors:
		failures.append("%s: engine error during test: %s" % [display_name, engine_error])
	if failures.is_empty() and int(instance.call("get_assertion_count")) == 0:
		failures.append("%s: test made no assertions (empty test or aborted by a runtime error)" % display_name)
	_timings_tests[display_name] = float(Time.get_ticks_usec() - test_start) / 1000.0
	if failures.is_empty():
		_passed += 1
		print("PASS %s" % display_name)
	else:
		_failed += 1
		print("FAIL %s" % display_name)
		for failure: Variant in failures:
			print("    %s" % str(failure))
