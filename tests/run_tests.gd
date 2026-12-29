extends SceneTree
## Headless test runner:
##   godot --headless --path . --script res://tests/run_tests.gd
## Exits with code 1 when any test fails; a script error while a test runs
## fails it too. Optional filter: only files whose
## name contains it, e.g. `... --script res://tests/run_tests.gd -- soldier`.

const TEST_DIR: String = "res://tests"


## Collects script errors: GDScript drops out of the function and carries on,
## so without this a crash in a test would pass unseen.
class ScriptErrors extends Logger:
	var seen: Array[String] = []
	var _lock: Mutex = Mutex.new()

	func _log_error(_function: String, file: String, line: int, code: String, rationale: String,
			_editor_notify: bool, error_type: int, _backtraces: Array[ScriptBacktrace]) -> void:
		if error_type != ERROR_TYPE_SCRIPT:
			return
		_lock.lock()
		seen.append("script error at %s:%d: %s" % [file, line, rationale if rationale != "" else code])
		_lock.unlock()


func _initialize() -> void:
	var passed: int = 0
	var failed: int = 0
	var errors: ScriptErrors = ScriptErrors.new()
	OS.add_logger(errors)
	# Never the player's own settings.
	GameSettings.path = "user://test_settings.cfg"
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var only: String = args[0] if args.size() > 0 else ""
	for file: String in DirAccess.get_files_at(TEST_DIR):
		if not (file.begins_with("test_") and file.ends_with(".gd")) or file == "test_case.gd":
			continue
		if only != "" and not file.contains(only):
			continue
		var script: GDScript = load(TEST_DIR.path_join(file))
		if script == null or not script.can_instantiate():
			failed += 1
			printerr("FAIL %s  does not load" % file)
			continue
		for method: Dictionary in script.get_script_method_list():
			var name: String = method["name"]
			if not name.begins_with("test_"):
				continue
			var t: TestCase = script.new()
			errors.seen.clear()
			t.call(name)
			t.failures.append_array(errors.seen)
			if t.failures.is_empty():
				passed += 1
			else:
				failed += 1
				for f: String in t.failures:
					printerr("FAIL %s::%s  %s" % [file, name, f])
	print("%d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)
