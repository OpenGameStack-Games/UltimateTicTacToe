extends "res://tests/test_base.gd"

## Unit tests for StatsManagerAutoLoad bucket segregation, atomic JSON persistence, and recovery.

const TEST_DIR: String = "user://test_stats_manager_tmp"
const TEST_STATS_PATH: String = "user://test_stats_manager_tmp/stats.json"

var _stats_manager: StatsManagerAutoLoad = null


func before_each() -> void:
	_remove_test_files()
	_stats_manager = StatsManagerAutoLoad.new()
	_stats_manager.set_stats_path(TEST_STATS_PATH)
	if test_root_window != null:
		test_root_window.add_child(_stats_manager)


func after_each() -> void:
	if _stats_manager != null and is_instance_valid(_stats_manager):
		_stats_manager.free()
	_stats_manager = null
	_remove_test_files()


func cleanup() -> void:
	_remove_test_files()
	var abs_dir: String = ProjectSettings.globalize_path(TEST_DIR)
	if DirAccess.dir_exists_absolute(abs_dir):
		DirAccess.remove_absolute(abs_dir)


func _remove_test_files() -> void:
	var paths: Array[String] = [
		TEST_STATS_PATH,
		TEST_STATS_PATH + ".tmp",
	]
	for path: String in paths:
		var abs_path: String = ProjectSettings.globalize_path(path)
		if FileAccess.file_exists(abs_path):
			DirAccess.remove_absolute(abs_path)


func _assert_all_bucket_ints(bucket: Dictionary, keys: Array[String], label: String) -> void:
	for key: String in keys:
		assert_true(bucket.has(key), "%s must contain key '%s'." % [label, key])
		assert_eq(typeof(bucket.get(key, null)), TYPE_INT, "%s['%s'] must be TYPE_INT." % [label, key])


func test_autoload_file_and_project_registration() -> void:
	assert_file_exists("res://autoloads/stats_manager.gd", "stats_manager.gd must exist in res://autoloads/.")
	var proj_file: FileAccess = FileAccess.open("res://project.godot", FileAccess.READ)
	assert_not_null(proj_file, "project.godot must be readable.")
	if proj_file != null:
		var content: String = proj_file.get_as_text()
		proj_file.close()
		assert_contains(
			content,
			"StatsManager=\"*res://autoloads/stats_manager.gd\"",
			"StatsManager autoload must be registered in project.godot."
		)


func test_default_zeroed_buckets_and_path_isolation() -> void:
	assert_eq(_stats_manager.get_stats_path(), TEST_STATS_PATH, "Custom test stats path must be active.")
	var all_stats: Dictionary = _stats_manager.get_all_stats()
	var ai_keys: Array[String] = [
		"games_played",
		"wins",
		"losses",
		"draws",
		"win_rate_percent",
		"current_streak",
		"best_streak",
		"fastest_win_seconds",
	]
	for difficulty: String in ["easy", "medium", "hard", "expert"]:
		assert_true(all_stats.has(difficulty), "Default stats must include '%s'." % difficulty)
		var bucket: Dictionary = _stats_manager.get_ai_stats(difficulty)
		_assert_all_bucket_ints(bucket, ai_keys, difficulty)
		for key: String in ai_keys:
			assert_eq(int(bucket[key]), 0, "%s['%s'] must default to 0." % [difficulty, key])

	var pp_keys: Array[String] = ["games_played", "x_wins", "o_wins", "draws"]
	assert_true(all_stats.has("pass_and_play"), "Default stats must include 'pass_and_play'.")
	var pp: Dictionary = _stats_manager.get_pass_and_play_stats()
	_assert_all_bucket_ints(pp, pp_keys, "pass_and_play")
	for key: String in pp_keys:
		assert_eq(int(pp[key]), 0, "pass_and_play['%s'] must default to 0." % key)


func test_format_best_time() -> void:
	assert_eq(StatsManagerAutoLoad.format_best_time(-10), "--:--", "Negative best time must return '--:--'.")
	assert_eq(StatsManagerAutoLoad.format_best_time(0), "--:--", "Zero best time must return '--:--'.")
	assert_eq(StatsManagerAutoLoad.format_best_time(65), "01:05", "65s best time must return '01:05'.")
	assert_eq(StatsManagerAutoLoad.format_best_time(3661), "01:01:01", "3661s best time must return '01:01:01'.")


func test_ai_match_recording_streaks_win_rate_and_fastest_win() -> void:
	_stats_manager.record_ai_match("hard", "win", 95)
	_stats_manager.record_ai_match("hard", "win", 72)
	_stats_manager.record_ai_match("hard", "loss", 40)
	_stats_manager.record_ai_match("hard", "win", 120)
	_stats_manager.record_ai_match("hard", "draw", 180)
	_stats_manager.record_ai_match("hard", "win", 0)

	var hard: Dictionary = _stats_manager.get_ai_stats("hard")
	assert_eq(int(hard["games_played"]), 6, "Hard games_played must be 6.")
	assert_eq(int(hard["wins"]), 4, "Hard wins must be 4.")
	assert_eq(int(hard["losses"]), 1, "Hard losses must be 1.")
	assert_eq(int(hard["draws"]), 1, "Hard draws must be 1.")
	assert_eq(int(hard["win_rate_percent"]), 67, "4/6 win rate must round to 67%.")
	assert_eq(int(hard["current_streak"]), 1, "Current streak after loss->win->draw->win must be 1.")
	assert_eq(int(hard["best_streak"]), 2, "Best streak must remain 2.")
	assert_eq(int(hard["fastest_win_seconds"]), 72, "Fastest win must be 72s (ignoring 0s win and 40s loss).")

	# Verify defensive copy: mutating returned dictionary must not affect internal state.
	hard["wins"] = 999
	assert_eq(int(_stats_manager.get_ai_stats("hard")["wins"]), 4, "Returned stats must be a deep copy.")


func test_bucket_segregation_and_pass_and_play_tracking() -> void:
	_stats_manager.record_ai_match("easy", "win", 45)
	_stats_manager.record_ai_match("medium", "loss", 60)
	_stats_manager.record_ai_match("expert", "draw", 300)
	_stats_manager.record_pass_and_play_match("x_win")
	_stats_manager.record_pass_and_play_match("o_win")
	_stats_manager.record_pass_and_play_match("o_win")
	_stats_manager.record_pass_and_play_match("draw")

	assert_eq(int(_stats_manager.get_ai_stats("easy")["wins"]), 1, "Easy must have 1 win.")
	assert_eq(int(_stats_manager.get_ai_stats("easy")["losses"]), 0, "Easy must not reflect medium loss.")
	assert_eq(int(_stats_manager.get_ai_stats("medium")["losses"]), 1, "Medium must have 1 loss.")
	assert_eq(int(_stats_manager.get_ai_stats("hard")["games_played"]), 0, "Hard must remain untouched.")
	assert_eq(int(_stats_manager.get_ai_stats("expert")["draws"]), 1, "Expert must have 1 draw.")

	var pp: Dictionary = _stats_manager.get_pass_and_play_stats()
	assert_eq(int(pp["games_played"]), 4, "Pass & Play games_played must be 4.")
	assert_eq(int(pp["x_wins"]), 1, "Pass & Play x_wins must be 1.")
	assert_eq(int(pp["o_wins"]), 2, "Pass & Play o_wins must be 2.")
	assert_eq(int(pp["draws"]), 1, "Pass & Play draws must be 1.")


func test_invalid_arguments_are_ignored() -> void:
	var emitted: Array[String] = []
	_stats_manager.stats_updated.connect(func(key: String, _data: Dictionary) -> void:
		emitted.append(key)
	)

	_stats_manager.record_ai_match("impossible", "win", 30)
	_stats_manager.record_ai_match("easy", "x_win", 30)
	_stats_manager.record_pass_and_play_match("win")
	_stats_manager.record_pass_and_play_match("forfeit")

	assert_eq(emitted.size(), 0, "Invalid arguments must not emit stats_updated.")
	assert_eq(int(_stats_manager.get_ai_stats("easy")["games_played"]), 0, "Invalid AI outcome must not record.")
	assert_eq(int(_stats_manager.get_pass_and_play_stats()["games_played"]), 0, "Invalid Pass & Play outcome must not record.")


func test_atomic_save_reload_round_trip_and_strict_int_types() -> void:
	_stats_manager.record_ai_match("easy", "win", 55)
	_stats_manager.record_ai_match("easy", "win", 32)
	_stats_manager.record_ai_match("expert", "loss", 210)
	_stats_manager.record_pass_and_play_match("x_win")

	assert_file_exists(TEST_STATS_PATH, "Atomic save must create target stats JSON file.")
	assert_false(FileAccess.file_exists(TEST_STATS_PATH + ".tmp"), "Temporary .tmp file must be cleaned up by atomic rename.")

	var reloaded: StatsManagerAutoLoad = StatsManagerAutoLoad.new()
	reloaded.set_stats_path(TEST_STATS_PATH)

	var ai_keys: Array[String] = [
		"games_played",
		"wins",
		"losses",
		"draws",
		"win_rate_percent",
		"current_streak",
		"best_streak",
		"fastest_win_seconds",
	]
	for difficulty: String in ["easy", "medium", "hard", "expert"]:
		_assert_all_bucket_ints(reloaded.get_ai_stats(difficulty), ai_keys, "reloaded:" + difficulty)

	var easy: Dictionary = reloaded.get_ai_stats("easy")
	assert_eq(int(easy["games_played"]), 2, "Reloaded easy games_played must be 2.")
	assert_eq(int(easy["wins"]), 2, "Reloaded easy wins must be 2.")
	assert_eq(int(easy["win_rate_percent"]), 100, "Reloaded easy win_rate_percent must be 100.")
	assert_eq(int(easy["current_streak"]), 2, "Reloaded easy current_streak must be 2.")
	assert_eq(int(easy["best_streak"]), 2, "Reloaded easy best_streak must be 2.")
	assert_eq(int(easy["fastest_win_seconds"]), 32, "Reloaded easy fastest_win_seconds must be 32.")

	var expert: Dictionary = reloaded.get_ai_stats("expert")
	assert_eq(int(expert["losses"]), 1, "Reloaded expert losses must be 1.")

	var pp: Dictionary = reloaded.get_pass_and_play_stats()
	_assert_all_bucket_ints(pp, ["games_played", "x_wins", "o_wins", "draws"], "reloaded:pass_and_play")
	assert_eq(int(pp["x_wins"]), 1, "Reloaded pass_and_play x_wins must be 1.")

	reloaded.free()


func test_float_json_values_coerced_to_int() -> void:
	var abs_dir: String = ProjectSettings.globalize_path(TEST_DIR)
	DirAccess.make_dir_recursive_absolute(abs_dir)
	var file: FileAccess = FileAccess.open(TEST_STATS_PATH, FileAccess.WRITE)
	assert_not_null(file, "Should be able to write float fixture JSON.")
	if file != null:
		file.store_string("{\"medium\":{\"games_played\":3.0,\"wins\":2.0,\"losses\":1.0,\"draws\":0.0,\"current_streak\":1.0,\"best_streak\":2.0,\"fastest_win_seconds\":88.0},\"pass_and_play\":{\"games_played\":5.0,\"x_wins\":2.0,\"o_wins\":2.0,\"draws\":1.0}}")
		file.close()

	_stats_manager.load_stats()
	var medium: Dictionary = _stats_manager.get_ai_stats("medium")
	_assert_all_bucket_ints(
		medium,
		["games_played", "wins", "losses", "draws", "win_rate_percent", "current_streak", "best_streak", "fastest_win_seconds"],
		"coerced:medium"
	)
	assert_eq(int(medium["games_played"]), 3, "Float 3.0 must coerce to int 3.")
	assert_eq(int(medium["win_rate_percent"]), 67, "Reloaded 2/3 win rate must recompute to 67.")
	assert_eq(int(medium["fastest_win_seconds"]), 88, "Float 88.0 must coerce to int 88.")

	var pp: Dictionary = _stats_manager.get_pass_and_play_stats()
	_assert_all_bucket_ints(pp, ["games_played", "x_wins", "o_wins", "draws"], "coerced:pass_and_play")
	assert_eq(int(pp["games_played"]), 5, "Pass & Play float 5.0 must coerce to int 5.")


func test_recovery_from_missing_empty_malformed_and_non_dict_json() -> void:
	var abs_dir: String = ProjectSettings.globalize_path(TEST_DIR)
	DirAccess.make_dir_recursive_absolute(abs_dir)

	var payloads: Array[String] = [
		"",
		"{bad json!!!",
		"[1, 2, 3]",
		"\"just a string\"",
	]

	for payload: String in payloads:
		var file: FileAccess = FileAccess.open(TEST_STATS_PATH, FileAccess.WRITE)
		assert_not_null(file, "Should write corrupt fixture payload.")
		if file != null:
			file.store_string(payload)
			file.close()
		_stats_manager.load_stats()
		assert_eq(int(_stats_manager.get_ai_stats("easy")["games_played"]), 0, "Corrupt payload must recover to zeroed easy stats.")
		assert_eq(int(_stats_manager.get_pass_and_play_stats()["games_played"]), 0, "Corrupt payload must recover to zeroed Pass & Play stats.")

	_remove_test_files()
	_stats_manager.load_stats()
	assert_eq(int(_stats_manager.get_ai_stats("easy")["games_played"]), 0, "Missing file must recover to zeroed easy stats.")


func test_signals_and_reset_stats() -> void:
	var emitted_keys: Array[String] = []
	_stats_manager.stats_updated.connect(func(key: String, _data: Dictionary) -> void:
		emitted_keys.append(key)
	)

	_stats_manager.record_ai_match("easy", "win", 42)
	_stats_manager.record_pass_and_play_match("o_win")
	assert_eq(emitted_keys, ["easy", "pass_and_play"], "Recording matches must emit stats_updated with matching bucket keys.")

	emitted_keys.clear()
	_stats_manager.reset_stats()
	assert_eq(emitted_keys.size(), 5, "reset_stats() must notify all 5 buckets.")
	assert_contains(emitted_keys, "easy", "reset_stats() must emit 'easy'.")
	assert_contains(emitted_keys, "medium", "reset_stats() must emit 'medium'.")
	assert_contains(emitted_keys, "hard", "reset_stats() must emit 'hard'.")
	assert_contains(emitted_keys, "expert", "reset_stats() must emit 'expert'.")
	assert_contains(emitted_keys, "pass_and_play", "reset_stats() must emit 'pass_and_play'.")

	var reloaded: StatsManagerAutoLoad = StatsManagerAutoLoad.new()
	reloaded.set_stats_path(TEST_STATS_PATH)
	assert_eq(int(reloaded.get_ai_stats("easy")["games_played"]), 0, "Reset must persist zeroed easy stats.")
	assert_eq(int(reloaded.get_pass_and_play_stats()["games_played"]), 0, "Reset must persist zeroed Pass & Play stats.")
	reloaded.free()
