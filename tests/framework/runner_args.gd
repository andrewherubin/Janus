extends RefCounted

## Argument parser for the headless test runner entrypoint.

const USAGE: String = (
	"Usage: -- [--filter <text>] [--dir <res://path>]... [--file <res://path>]..."
	+ " [--shard-index <i> --shard-count <n>] [--timings-json <path>] [--allow-empty]"
)


static func parse(args: PackedStringArray) -> Dictionary:
	var dirs: Array[String] = []
	var files: Array[String] = []
	var result: Dictionary = {
		"ok": true,
		"error": "",
		"dirs": dirs,
		"files": files,
		"filter": "",
		"shard_index": 0,
		"shard_count": 1,
		"timings_json": "",
		"allow_empty": false,
	}
	var index: int = 0
	while index < args.size():
		var arg: String = args[index]
		if arg == "--filter":
			if index + 1 >= args.size():
				return _fail(result, "--filter requires a value")
			index += 1
			result["filter"] = args[index]
		elif arg == "--dir":
			if index + 1 >= args.size():
				return _fail(result, "--dir requires a value")
			index += 1
			dirs.append(args[index])
		elif arg == "--file":
			if index + 1 >= args.size():
				return _fail(result, "--file requires a value")
			index += 1
			files.append(args[index])
		elif arg == "--shard-index":
			if index + 1 >= args.size():
				return _fail(result, "--shard-index requires a value")
			index += 1
			if not args[index].is_valid_int():
				return _fail(result, "--shard-index must be an integer")
			result["shard_index"] = int(args[index])
		elif arg == "--shard-count":
			if index + 1 >= args.size():
				return _fail(result, "--shard-count requires a value")
			index += 1
			if not args[index].is_valid_int():
				return _fail(result, "--shard-count must be an integer")
			result["shard_count"] = int(args[index])
		elif arg == "--timings-json":
			if index + 1 >= args.size():
				return _fail(result, "--timings-json requires a value")
			index += 1
			result["timings_json"] = args[index]
		elif arg == "--allow-empty":
			result["allow_empty"] = true
		else:
			return _fail(result, "unknown argument: %s" % arg)
		index += 1
	var shard_count: int = int(result["shard_count"])
	var shard_index: int = int(result["shard_index"])
	if shard_count < 1:
		return _fail(result, "--shard-count must be >= 1")
	if shard_index < 0 or shard_index >= shard_count:
		return _fail(result, "--shard-index must be between 0 and shard-count - 1")
	return result


static func _fail(result: Dictionary, message: String) -> Dictionary:
	result["ok"] = false
	result["error"] = message
	return result
