extends "res://tests/framework/test_case.gd"

## Fixture used by runner_args_test.gd to verify explicit file/shard selection.


func test_alpha() -> void:
	assert_true(true, "fixture test passes")
