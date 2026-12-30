extends Logger
## Counts the script errors of a test run: an error ends only its own function, the test goes on and could still
## report success. Game puts it in for a test scene, test_exit.gd adds the count to the exit code.

static var count := 0
static var _lock := Mutex.new()


func _log_error(_function: String, _file: String, _line: int, _code: String, _rationale: String, _editor_notify: bool,
		error_type: int, _script_backtraces: Array[ScriptBacktrace]) -> void:
	if error_type == ERROR_TYPE_SCRIPT:
		_lock.lock()   # errors come from other threads too
		count += 1
		_lock.unlock()
