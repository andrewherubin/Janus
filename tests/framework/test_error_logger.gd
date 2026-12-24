extends Logger

## Captures engine errors (script errors, push_error, engine ERROR lines) emitted
## while a test runs. The runner treats any captured error as a test failure, so a
## test cannot silently pass after aborting partway through.

var _errors: Array[String] = []


func reset() -> void:
	_errors.clear()


func get_errors() -> Array[String]:
	return _errors.duplicate()


func _log_error(
	function: String,
	file: String,
	line: int,
	code: String,
	rationale: String,
	_editor_notify: bool,
	_error_type: int,
	_script_backtraces: Array[ScriptBacktrace]
) -> void:
	var location: String = file if not file.is_empty() else "<unknown>"
	if line > 0:
		location += ":%d" % line
	var function_text: String = function if not function.is_empty() else "<unknown>"
	_errors.append("%s in %s: %s [%s]" % [location, function_text, rationale, code])


func _log_message(message: String, error: bool) -> void:
	if error:
		_errors.append(message)
