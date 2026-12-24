extends RefCounted

## Base class for headless tests. Test files extend this script and define
## methods whose names start with `test_`. Assertions collect failures so a
## test can report all problems at once; the runner turns collected failures
## into a failing run.

var _failures: Array[String] = []
var _test_name: String = ""
var _assertion_count: int = 0


func set_current_test(test_name: String) -> void:
	_test_name = test_name
	_failures.clear()
	_assertion_count = 0


func get_failures() -> Array[String]:
	return _failures.duplicate()


## Number of assertion calls made in the current test. The runner rejects tests
## that make no assertions; this catches empty tests and methods that abort early.
func get_assertion_count() -> int:
	return _assertion_count


## Optional hook run before each test method.
func before_each() -> void:
	pass


## Optional hook run after each test method.
func after_each() -> void:
	pass


func fail(message: String = "explicit failure") -> void:
	_assertion_count += 1
	_fail(message)


func assert_true(condition: bool, message: String = "") -> void:
	_assertion_count += 1
	if not condition:
		_fail(message if not message.is_empty() else "expected condition to be true")


func assert_false(condition: bool, message: String = "") -> void:
	_assertion_count += 1
	if condition:
		_fail(message if not message.is_empty() else "expected condition to be false")


func assert_eq(actual: Variant, expected: Variant, message: String = "") -> void:
	_assertion_count += 1
	if actual != expected:
		var detail: String = "expected %s, got %s" % [_describe(expected), _describe(actual)]
		_fail(_with_message(detail, message))


func assert_ne(actual: Variant, unexpected: Variant, message: String = "") -> void:
	_assertion_count += 1
	if actual == unexpected:
		var detail: String = "expected a value different from %s" % _describe(unexpected)
		_fail(_with_message(detail, message))


func assert_greater(actual: Variant, threshold: Variant, message: String = "") -> void:
	_assertion_count += 1
	if not (actual > threshold):
		var detail: String = "expected %s > %s" % [_describe(actual), _describe(threshold)]
		_fail(_with_message(detail, message))


func assert_greater_equal(actual: Variant, threshold: Variant, message: String = "") -> void:
	_assertion_count += 1
	if not (actual >= threshold):
		var detail: String = "expected %s >= %s" % [_describe(actual), _describe(threshold)]
		_fail(_with_message(detail, message))


func assert_less(actual: Variant, threshold: Variant, message: String = "") -> void:
	_assertion_count += 1
	if not (actual < threshold):
		var detail: String = "expected %s < %s" % [_describe(actual), _describe(threshold)]
		_fail(_with_message(detail, message))


func assert_less_equal(actual: Variant, threshold: Variant, message: String = "") -> void:
	_assertion_count += 1
	if not (actual <= threshold):
		var detail: String = "expected %s <= %s" % [_describe(actual), _describe(threshold)]
		_fail(_with_message(detail, message))


func assert_is_null(value: Variant, message: String = "") -> void:
	_assertion_count += 1
	if value != null:
		var detail: String = "expected null, got %s" % _describe(value)
		_fail(_with_message(detail, message))


func assert_is_not_null(value: Variant, message: String = "") -> void:
	_assertion_count += 1
	if value == null:
		_fail(message if not message.is_empty() else "expected a non-null value")


func assert_has(container: Variant, key: Variant, message: String = "") -> void:
	_assertion_count += 1
	if not (key in container):
		var detail: String = "expected container to contain %s" % _describe(key)
		_fail(_with_message(detail, message))


func assert_does_not_have(container: Variant, key: Variant, message: String = "") -> void:
	_assertion_count += 1
	if key in container:
		var detail: String = "expected container not to contain %s" % _describe(key)
		_fail(_with_message(detail, message))


func assert_in_delta(actual: float, expected: float, delta: float, message: String = "") -> void:
	_assertion_count += 1
	if absf(actual - expected) > delta:
		var detail: String = "expected %s within %s of %s" % [str(actual), str(delta), str(expected)]
		_fail(_with_message(detail, message))


func _with_message(detail: String, message: String) -> String:
	if message.is_empty():
		return detail
	return "%s (%s)" % [message, detail]


func _describe(value: Variant) -> String:
	if value == null:
		return "<null>"
	if value is String:
		return '"%s"' % value
	if value is StringName:
		return '&"%s"' % str(value)
	return str(value)


func _fail(message: String) -> void:
	var prefix: String = _test_name if not _test_name.is_empty() else "<test>"
	_failures.append("%s: %s" % [prefix, message])
