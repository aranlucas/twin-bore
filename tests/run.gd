extends SceneTree

const Suite = preload("res://tests/suite.gd")
const EXPECTED := {"smoke": 201, "quarry": 1405, "quarry_discovery": 334}

var errors := ErrorLog.new()


# A script error can end just one awaited helper and resume its caller normally.
class ErrorLog:
	extends Logger
	var failed := false
	var expected_line := ""
	var completed := false

	func _log_message(message: String, error: bool) -> void:
		if not error and message.strip_edges() == expected_line:
			completed = true

	func _log_error(
		_function: String,
		_file: String,
		_line: int,
		_code: String,
		_rationale: String,
		_editor_notify: bool,
		error_type: int,
		_script_backtraces: Array[ScriptBacktrace]
	) -> void:
		if error_type != ERROR_TYPE_WARNING:
			failed = true


func _initialize() -> void:
	OS.add_logger(errors)
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty() or not EXPECTED.has(args[0]):
		push_error("Expected a suite name after --")
		quit(1)
		return
	var suite_name := args[0]
	create_timer(240.0, true, false, true).timeout.connect(_timeout)
	var script := load("res://tests/%s_test.gd" % suite_name) as GDScript
	if not script or not script.can_instantiate():
		quit(1)
		return
	var suite: Suite = script.new()
	errors.expected_line = "PASS  %s checks=%d" % [suite_name, EXPECTED[suite_name]]
	@warning_ignore("redundant_await")  # All concrete suites await frames.
	await suite.execute()
	if errors.failed or suite.checks != EXPECTED[suite_name]:
		printerr(
			"FAIL  %s checks=%d expected=%d" % [suite_name, suite.checks, EXPECTED[suite_name]]
		)
		quit(1)
		return
	suite.finish(suite_name)
	if not errors.completed or errors.failed:
		printerr("FAIL  missing completion line for ", suite_name)
		quit(1)
		return
	quit()


func _timeout() -> void:
	printerr("FAIL  test timed out")
	quit(2)


func _finalize() -> void:
	OS.remove_logger(errors)
