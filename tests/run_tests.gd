extends SceneTree
## Headless test runner. Finds tests/test_*.gd, runs every test_* method, and also fails a test
## if the engine reports any error while it runs.
## Usage: godot --headless --script res://tests/run_tests.gd [name_filter]


class ErrorCatcher extends Logger:
	var errors: Array[String] = []
	var _mutex := Mutex.new()

	func _log_error(function: String, file: String, line: int, code: String, rationale: String,
			_editor_notify: bool, error_type: int, _script_backtrace: Array[ScriptBacktrace]) -> void:
		if error_type == ERROR_TYPE_WARNING:
			return
		_mutex.lock()
		errors.append("%s (%s:%d %s)" % [rationale if rationale != "" else code, file, line, function])
		_mutex.unlock()

	func take() -> Array[String]:
		_mutex.lock()
		var out := errors.duplicate()
		errors.clear()
		_mutex.unlock()
		return out


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	# games that end during tests keep their replays here, not with the player's
	# (loaded by path: this script compiles before the autoloads SaveFiles uses exist)
	var save_files: GDScript = load("res://scripts/core/save_files.gd")
	save_files.set("save_dir", "user://test_saves")
	save_files.set("replay_dir", "user://test_replays")
	var catcher := ErrorCatcher.new()
	OS.add_logger(catcher)
	var filter := ""
	for a in OS.get_cmdline_user_args() + OS.get_cmdline_args():
		if not a.begins_with("-") and not a.ends_with(".gd"):
			filter = a
	var passed := 0
	var failed := 0
	var files := DirAccess.get_files_at("res://tests")
	for file in files:
		if not (file.begins_with("test_") and file.ends_with(".gd")) or file == "test_case.gd":
			continue
		if filter != "" and not file.contains(filter):
			continue
		catcher.take()
		var script: GDScript = load("res://tests/" + file)
		if script == null or not script.can_instantiate():
			failed += 1
			print("  FAIL  %s :: (does not load)" % file)
			for e in catcher.take():
				print("        - " + e)
			continue
		for m in script.get_script_method_list():
			var name: String = m["name"]
			if not name.begins_with("test_"):
				continue
			var t: TestCase = script.new()
			t.tree = self
			catcher.take()
			await t.call(name)
			var errs := catcher.take()
			for e in errs:
				t.failures.append("engine error: " + e)
			if t.failures.is_empty():
				passed += 1
				print("  PASS  %s :: %s" % [file, name])
			else:
				failed += 1
				print("  FAIL  %s :: %s" % [file, name])
				for f in t.failures:
					print("        - " + f)
	print("\n%d passed, %d failed" % [passed, failed])
	OS.remove_logger(catcher)
	quit(1 if failed > 0 or passed == 0 else 0)
