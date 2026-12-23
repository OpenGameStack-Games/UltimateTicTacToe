extends "res://tests/test_base.gd"

## Unit tests for SaveManagerAutoLoad 5-slot persistence, atomic writes,
## strict schema validation, integer coercion, auto-flush hooks, and recovery.

const TEST_DIR: String = "user://test_save_manager_tmp"
const TEST_STATS_PATH: String = "user://test_save_manager_stats_tmp.json"

var _save_manager: SaveManagerAutoLoad = null
var _game_manager: GameManagerAutoLoad = null
var _time_manager: TimeManagerAutoLoad = null
var _stats_manager: StatsManagerAutoLoad = null


func before_each() -> void:
	_remove_test_storage()
	_time_manager = TimeManagerAutoLoad.new()
	_stats_manager = StatsManagerAutoLoad.new()
	_stats_manager.set_stats_path(TEST_STATS_PATH)
	_save_manager = SaveManagerAutoLoad.new()
	_save_manager.set_save_dir(TEST_DIR)
	_game_manager = GameManagerAutoLoad.new()
	_game_manager.ai_turn_delay_seconds = 0.0
	_game_manager.set_time_manager(_time_manager)
	_game_manager.set_stats_manager(_stats_manager)
	_game_manager.set_save_manager(_save_manager)
	_save_manager.set_game_manager(_game_manager)
	if test_root_window != null:
		test_root_window.add_child(_time_manager)
		test_root_window.add_child(_stats_manager)
		test_root_window.add_child(_save_manager)
		test_root_window.add_child(_game_manager)


func after_each() -> void:
	if _save_manager != null and is_instance_valid(_save_manager):
		_save_manager.free()
	if _game_manager != null and is_instance_valid(_game_manager):
		_game_manager.free()
	if _stats_manager != null and is_instance_valid(_stats_manager):
		_stats_manager.free()
	if _time_manager != null and is_instance_valid(_time_manager):
		_time_manager.free()
	_save_manager = null
	_game_manager = null
	_stats_manager = null
	_time_manager = null
	_remove_test_storage()


func cleanup() -> void:
	_remove_test_storage()
	var abs_dir: String = ProjectSettings.globalize_path(TEST_DIR)
	if DirAccess.dir_exists_absolute(abs_dir):
		DirAccess.remove_absolute(abs_dir)


func _remove_test_storage() -> void:
	var abs_dir: String = ProjectSettings.globalize_path(TEST_DIR)
	if DirAccess.dir_exists_absolute(abs_dir):
		var dir: DirAccess = DirAccess.open(abs_dir)
		if dir != null:
			dir.list_dir_begin()
			var entry: String = dir.get_next()
			while entry != "":
				if not dir.current_is_dir():
					DirAccess.remove_absolute(abs_dir.path_join(entry))
				entry = dir.get_next()
			dir.list_dir_end()
	for path: String in [TEST_STATS_PATH, TEST_STATS_PATH + ".tmp"]:
		var abs_path: String = ProjectSettings.globalize_path(path)
		if FileAccess.file_exists(abs_path):
			DirAccess.remove_absolute(abs_path)


func _make_valid_payload(slot_key: String, elapsed: int = 12) -> Dictionary:
	var board: UltimateBoard = UltimateBoard.new()
	var undo: UndoManager = UndoManager.new()
	var is_pp: bool = slot_key == SaveManagerAutoLoad.SLOT_PASS_AND_PLAY
	var mode: String = SaveManagerAutoLoad.MODE_PASS_AND_PLAY if is_pp else SaveManagerAutoLoad.MODE_VS_AI
	var diff: String = "" if is_pp else slot_key
	var side_choice: String = "" if is_pp else SaveManagerAutoLoad.SIDE_X
	var human_mark: int = 0 if is_pp else UltimateBoard.PLAYER_X
	undo.configure(mode, diff, human_mark)

	undo.record_snapshot(board)
	board.make_move(4, 2)

	return {
		"schema_version": SaveManagerAutoLoad.SCHEMA_VERSION,
		"slot_key": slot_key,
		"mode": mode,
		"ai_difficulty": diff,
		"human_side_choice": side_choice,
		"human_mark": human_mark,
		"cells": board.cells.duplicate(),
		"sub_board_states": board.sub_board_states.duplicate(),
		"active_target_board": board.active_target_board,
		"current_player": board.current_player,
		"last_move": {
			"sub_board": int(board.last_move["sub_board"]),
			"cell": int(board.last_move["cell"]),
		},
		"undo_history": undo.export_history(),
		"elapsed_seconds": elapsed,
		"status": SaveManagerAutoLoad.STATUS_IN_PROGRESS,
	}


func _write_raw_file(path: String, contents: String) -> void:
	var abs_target: String = ProjectSettings.globalize_path(path)
	DirAccess.make_dir_recursive_absolute(abs_target.get_base_dir())
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	assert_not_null(file, "Test helper must open '%s' for writing." % path)
	if file != null:
		file.store_string(contents)
		file.flush()
		file.close()


func _make_pre_win_payload(slot_key: String) -> Dictionary:
	var cells: Array[int] = []
	cells.resize(UltimateBoard.TOTAL_CELLS)
	cells.fill(UltimateBoard.EMPTY)
	var states: Array[int] = []
	states.resize(UltimateBoard.SUB_BOARD_COUNT)
	states.fill(UltimateBoard.OPEN)

	# Sub-board 0 and 1 already won by X; sub-board 2 has two X marks at cells 0 and 1.
	cells[0 * 9 + 0] = UltimateBoard.PLAYER_X
	cells[0 * 9 + 1] = UltimateBoard.PLAYER_X
	cells[0 * 9 + 2] = UltimateBoard.PLAYER_X
	states[0] = UltimateBoard.WON_X

	cells[1 * 9 + 0] = UltimateBoard.PLAYER_X
	cells[1 * 9 + 1] = UltimateBoard.PLAYER_X
	cells[1 * 9 + 2] = UltimateBoard.PLAYER_X
	states[1] = UltimateBoard.WON_X

	cells[2 * 9 + 0] = UltimateBoard.PLAYER_X
	cells[2 * 9 + 1] = UltimateBoard.PLAYER_X

	# Place matching O marks in open sub-boards so position is clean and realistic.
	cells[3 * 9 + 0] = UltimateBoard.PLAYER_O
	cells[4 * 9 + 0] = UltimateBoard.PLAYER_O
	cells[5 * 9 + 0] = UltimateBoard.PLAYER_O
	cells[6 * 9 + 0] = UltimateBoard.PLAYER_O
	cells[7 * 9 + 0] = UltimateBoard.PLAYER_O
	cells[8 * 9 + 0] = UltimateBoard.PLAYER_O
	cells[8 * 9 + 1] = UltimateBoard.PLAYER_O

	var is_pp: bool = slot_key == SaveManagerAutoLoad.SLOT_PASS_AND_PLAY
	return {
		"schema_version": SaveManagerAutoLoad.SCHEMA_VERSION,
		"slot_key": slot_key,
		"mode": SaveManagerAutoLoad.MODE_PASS_AND_PLAY if is_pp else SaveManagerAutoLoad.MODE_VS_AI,
		"ai_difficulty": "" if is_pp else slot_key,
		"human_side_choice": "" if is_pp else SaveManagerAutoLoad.SIDE_X,
		"human_mark": 0 if is_pp else UltimateBoard.PLAYER_X,
		"cells": cells,
		"sub_board_states": states,
		"active_target_board": 2,
		"current_player": UltimateBoard.PLAYER_X,
		"last_move": {"sub_board": 8, "cell": 2},
		"undo_history": [],
		"elapsed_seconds": 33,
		"status": SaveManagerAutoLoad.STATUS_IN_PROGRESS,
	}


func test_autoload_file_and_project_registration() -> void:
	assert_file_exists("res://autoloads/save_manager.gd", "save_manager.gd must exist in res://autoloads/.")
	var default_sm: SaveManagerAutoLoad = SaveManagerAutoLoad.new()
	assert_eq(default_sm.process_mode, Node.PROCESS_MODE_ALWAYS, "SaveManager must use PROCESS_MODE_ALWAYS.")
	assert_eq(default_sm.get_save_dir(), "user://saves", "Default save directory must be 'user://saves'.")
	default_sm.free()

	var proj_file: FileAccess = FileAccess.open("res://project.godot", FileAccess.READ)
	assert_not_null(proj_file, "project.godot must be readable.")
	if proj_file != null:
		var content: String = proj_file.get_as_text()
		proj_file.close()
		assert_contains(
			content,
			"SaveManager=\"*res://autoloads/save_manager.gd\"",
			"SaveManager autoload must be registered in project.godot."
		)


func test_slot_paths_and_unknown_slot_rejection() -> void:
	assert_eq(_save_manager.get_save_dir(), TEST_DIR, "Isolated test save dir must be active.")
	var expected_files: Dictionary = {
		"easy": "save_easy.json",
		"medium": "save_medium.json",
		"hard": "save_hard.json",
		"expert": "save_expert.json",
		"pass_and_play": "save_pass_and_play.json",
	}
	for slot_key: String in expected_files.keys():
		var expected_path: String = TEST_DIR.path_join(str(expected_files[slot_key]))
		assert_eq(_save_manager.get_slot_path(slot_key), expected_path, "Slot path mismatch for '%s'." % slot_key)

	_save_manager.set_save_dir("")
	assert_eq(_save_manager.get_save_dir(), TEST_DIR, "Empty save directory must be ignored.")

	assert_eq(_save_manager.get_slot_path("unknown"), "", "Unknown slot path must be empty.")
	assert_false(_save_manager.has_save("unknown"), "has_save must reject unknown slots.")
	assert_false(_save_manager.save_match("unknown", _make_valid_payload("easy")), "save_match must reject unknown slots.")
	assert_true(_save_manager.load_match("unknown").is_empty(), "load_match must return empty for unknown slots.")
	_save_manager.clear_save("unknown")


func test_five_slot_independence() -> void:
	var slots: Array[String] = ["easy", "medium", "hard", "expert", "pass_and_play"]
	for i: int in range(slots.size()):
		var slot: String = slots[i]
		assert_true(_save_manager.save_match(slot, _make_valid_payload(slot, 10 + i)), "Slot '%s' must save cleanly." % slot)
		assert_true(_save_manager.has_save(slot), "Slot '%s' must report has_save == true." % slot)

	_save_manager.clear_save("hard")
	assert_false(_save_manager.has_save("hard"), "Cleared 'hard' slot must report false.")

	for i: int in range(slots.size()):
		var slot: String = slots[i]
		if slot == "hard":
			continue
		assert_true(_save_manager.has_save(slot), "Unrelated slot '%s' must remain intact." % slot)
		var loaded: Dictionary = _save_manager.load_match(slot)
		assert_eq(str(loaded.get("slot_key", "")), slot, "Loaded slot_key must match '%s'." % slot)
		assert_eq(int(loaded.get("elapsed_seconds", -1)), 10 + i, "Elapsed seconds must remain isolated for '%s'." % slot)

	_save_manager.clear_all_saves()
	for slot: String in slots:
		assert_false(_save_manager.has_save(slot), "clear_all_saves must clear slot '%s'." % slot)


func test_atomic_round_trip_int_coercion_and_tmp_cleanup() -> void:
	var first_payload: Dictionary = _make_valid_payload("medium", 21)
	assert_true(_save_manager.save_match("medium", first_payload), "Initial atomic save must succeed.")
	var medium_path: String = _save_manager.get_slot_path("medium")
	assert_true(FileAccess.file_exists(medium_path), "Persisted slot file must exist.")
	assert_false(FileAccess.file_exists(medium_path + ".tmp"), "Temp file must be cleaned up after atomic rename.")

	# Overwrite existing file to verify Windows-safe atomic replacement.
	var second_payload: Dictionary = _make_valid_payload("medium", 48)
	assert_true(_save_manager.save_match("medium", second_payload), "Overwrite atomic save must succeed.")
	assert_false(FileAccess.file_exists(medium_path + ".tmp"), "Temp file must be cleaned up after overwrite.")

	# Manually write float-encoded JSON numbers to ensure strict TYPE_INT coercion on load.
	var float_cells: Array[float] = []
	for i: int in range(UltimateBoard.TOTAL_CELLS):
		float_cells.append(0.0)
	float_cells[4 * 9 + 2] = 1.0
	var float_states: Array[float] = []
	for i: int in range(UltimateBoard.SUB_BOARD_COUNT):
		float_states.append(0.0)
	var board_zero: UltimateBoard = UltimateBoard.new()
	var float_history: Array = [{
		"mover_mark": 1.0,
		"board": board_zero.to_dict(),
	}]
	var raw_json_dict: Dictionary = {
		"schema_version": 1.0,
		"slot_key": "medium",
		"mode": "vs_ai",
		"ai_difficulty": "medium",
		"human_side_choice": "random",
		"human_mark": 1.0,
		"cells": float_cells,
		"sub_board_states": float_states,
		"active_target_board": 2.0,
		"current_player": 2.0,
		"last_move": {"sub_board": 4.0, "cell": 2.0},
		"undo_history": float_history,
		"elapsed_seconds": 75.0,
		"status": "IN_PROGRESS",
	}
	_write_raw_file(medium_path, JSON.stringify(raw_json_dict, "\t"))

	var loaded: Dictionary = _save_manager.load_match("medium")
	assert_false(loaded.is_empty(), "Float-encoded valid JSON save must load cleanly.")
	for key: String in SaveManagerAutoLoad.REQUIRED_KEYS:
		assert_true(loaded.has(key), "Loaded save must include required key '%s'." % key)

	assert_eq(typeof(loaded["schema_version"]), TYPE_INT, "schema_version must be TYPE_INT.")
	assert_eq(typeof(loaded["human_mark"]), TYPE_INT, "human_mark must be TYPE_INT.")
	assert_eq(typeof(loaded["active_target_board"]), TYPE_INT, "active_target_board must be TYPE_INT.")
	assert_eq(typeof(loaded["current_player"]), TYPE_INT, "current_player must be TYPE_INT.")
	assert_eq(typeof(loaded["elapsed_seconds"]), TYPE_INT, "elapsed_seconds must be TYPE_INT.")
	assert_eq(int(loaded["elapsed_seconds"]), 75, "elapsed_seconds must match 75.")

	var loaded_cells: Array = loaded["cells"] as Array
	assert_eq(loaded_cells.size(), 81, "cells must have length 81.")
	for i: int in range(loaded_cells.size()):
		assert_eq(typeof(loaded_cells[i]), TYPE_INT, "cells[%d] must be TYPE_INT." % i)
	assert_eq(int(loaded_cells[4 * 9 + 2]), UltimateBoard.PLAYER_X, "Saved move mark must persist.")

	var loaded_states: Array = loaded["sub_board_states"] as Array
	assert_eq(loaded_states.size(), 9, "sub_board_states must have length 9.")
	for i: int in range(loaded_states.size()):
		assert_eq(typeof(loaded_states[i]), TYPE_INT, "sub_board_states[%d] must be TYPE_INT." % i)

	var last_move: Dictionary = loaded["last_move"] as Dictionary
	assert_eq(typeof(last_move["sub_board"]), TYPE_INT, "last_move.sub_board must be TYPE_INT.")
	assert_eq(typeof(last_move["cell"]), TYPE_INT, "last_move.cell must be TYPE_INT.")
	assert_eq(int(last_move["sub_board"]), 4, "last_move.sub_board must be 4.")
	assert_eq(int(last_move["cell"]), 2, "last_move.cell must be 2.")

	var history: Array = loaded["undo_history"] as Array
	assert_eq(history.size(), 1, "undo_history must preserve 1 snapshot.")
	var entry: Dictionary = history[0] as Dictionary
	assert_eq(typeof(entry["mover_mark"]), TYPE_INT, "undo_history[0].mover_mark must be TYPE_INT.")
	var entry_board: Dictionary = entry["board"] as Dictionary
	var entry_cells: Array = entry_board["cells"] as Array
	assert_eq(typeof(entry_cells[0]), TYPE_INT, "undo snapshot cells must be TYPE_INT.")


func test_graceful_recovery_from_corrupt_and_invalid_saves() -> void:
	# Preserve an unrelated valid save in 'medium'.
	assert_true(_save_manager.save_match("medium", _make_valid_payload("medium", 55)), "Valid medium save must succeed.")

	var easy_path: String = _save_manager.get_slot_path("easy")
	# Missing file.
	assert_false(_save_manager.has_save("easy"), "Missing slot must report false.")
	assert_true(_save_manager.load_match("easy").is_empty(), "Missing slot must return {}.")

	# Empty file.
	_write_raw_file(easy_path, "   \n")
	assert_false(_save_manager.has_save("easy"), "Empty save file must report false.")
	assert_true(_save_manager.load_match("easy").is_empty(), "Empty save file must return {}.")

	# Truncated / malformed JSON.
	_write_raw_file(easy_path, "{\"schema_version\": 1, \"slot_key\":")
	assert_false(_save_manager.has_save("easy"), "Malformed JSON must report false.")
	assert_true(_save_manager.load_match("easy").is_empty(), "Malformed JSON must return {}.")

	# Non-Dictionary JSON root.
	_write_raw_file(easy_path, "[1, 2, 3]")
	assert_false(_save_manager.has_save("easy"), "Non-Dictionary JSON root must report false.")
	assert_true(_save_manager.load_match("easy").is_empty(), "Non-Dictionary JSON root must return {}.")

	# Mismatched slot_key.
	var wrong_slot: Dictionary = _make_valid_payload("hard", 12)
	_write_raw_file(easy_path, JSON.stringify(wrong_slot))
	assert_false(_save_manager.has_save("easy"), "Mismatched slot_key must report false.")
	assert_true(_save_manager.load_match("easy").is_empty(), "Mismatched slot_key must return {}.")

	# Missing required key.
	var missing_key: Dictionary = _make_valid_payload("easy", 12)
	missing_key.erase("undo_history")
	_write_raw_file(easy_path, JSON.stringify(missing_key))
	assert_true(_save_manager.load_match("easy").is_empty(), "Missing required key must return {}.")

	# Unsupported schema_version.
	var bad_version: Dictionary = _make_valid_payload("easy", 12)
	bad_version["schema_version"] = 99
	assert_false(_save_manager.save_match("easy", bad_version), "save_match must reject unsupported schema_version.")

	# Conflicting human_side_choice and human_mark.
	var bad_side: Dictionary = _make_valid_payload("easy", 12)
	bad_side["human_side_choice"] = "o"
	bad_side["human_mark"] = UltimateBoard.PLAYER_X
	assert_false(_save_manager.save_match("easy", bad_side), "save_match must reject conflicting side/mark.")

	# Negative elapsed_seconds.
	var neg_time: Dictionary = _make_valid_payload("easy", -5)
	assert_false(_save_manager.save_match("easy", neg_time), "save_match must reject negative elapsed_seconds.")

	# Unrelated valid slot must remain intact.
	assert_true(_save_manager.has_save("medium"), "Valid 'medium' slot must not be affected by 'easy' errors.")
	assert_eq(int(_save_manager.load_match("medium").get("elapsed_seconds", 0)), 55, "'medium' elapsed must stay 55.")


func test_non_in_progress_save_is_non_resumable() -> void:
	var completed_payload: Dictionary = _make_valid_payload("expert", 90)
	completed_payload["status"] = SaveManagerAutoLoad.STATUS_COMPLETED
	assert_true(_save_manager.save_match("expert", completed_payload), "Completed schema payload may be stored for testing.")
	assert_false(_save_manager.has_save("expert"), "Non-IN_PROGRESS save must report has_save == false.")
	assert_true(_save_manager.load_match("expert").is_empty(), "Non-IN_PROGRESS save must return {}.")


func test_auto_flush_on_match_state_changed_and_notifications() -> void:
	_game_manager.start_ai_match("easy", "x")
	_time_manager._process(9.0)
	assert_true(_game_manager.submit_human_move(4, 3), "Human move must succeed.")
	assert_true(_save_manager.has_save("easy"), "match_state_changed must auto-flush 'easy' save.")
	var flushed: Dictionary = _save_manager.load_match("easy")
	assert_eq(int(flushed.get("elapsed_seconds", -1)), 9, "Auto-flushed save must include TimeManager elapsed seconds.")

	var notifications: Array[int] = [
		Node.NOTIFICATION_APPLICATION_FOCUS_OUT,
		Node.NOTIFICATION_APPLICATION_PAUSED,
		Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT,
		Node.NOTIFICATION_WM_CLOSE_REQUEST,
	]
	for note: int in notifications:
		_save_manager.clear_save("easy")
		assert_false(_save_manager.has_save("easy"), "Slot must be cleared before notification %d." % note)
		_time_manager._process(1.0)
		_save_manager.notification(note)
		assert_true(_save_manager.has_save("easy"), "Notification %d must flush active in-progress match." % note)


func test_flush_save_time_manager_override_and_sibling_lookup() -> void:
	var override_tm: TimeManagerAutoLoad = TimeManagerAutoLoad.new()
	override_tm.start(123)
	_save_manager.set_time_manager(override_tm)
	_game_manager.start_pass_and_play_match()
	assert_true(_save_manager.flush_save(), "flush_save must succeed with injected TimeManager.")
	var loaded: Dictionary = _save_manager.load_match("pass_and_play")
	assert_eq(int(loaded.get("elapsed_seconds", -1)), 123, "Injected SaveManager TimeManager must supply elapsed_seconds.")
	_save_manager.set_time_manager(null)
	override_tm.free()

	# Verify 3-step sibling lookup under test_root_window without explicit injection.
	var named_gm: GameManagerAutoLoad = GameManagerAutoLoad.new()
	named_gm.name = "GameManager"
	var named_tm: TimeManagerAutoLoad = TimeManagerAutoLoad.new()
	named_tm.name = "TimeManager"
	var lookup_sm: SaveManagerAutoLoad = SaveManagerAutoLoad.new()
	lookup_sm.set_save_dir(TEST_DIR)
	named_gm.set_save_manager(lookup_sm)
	named_gm.set_time_manager(named_tm)
	if test_root_window != null:
		test_root_window.add_child(named_gm)
		test_root_window.add_child(named_tm)
		test_root_window.add_child(lookup_sm)
	lookup_sm.clear_all_saves()
	named_gm.start_pass_and_play_match()
	named_tm._process(4.0)
	assert_true(lookup_sm.flush_save(), "SaveManager must resolve sibling GameManager in headless root window.")
	assert_eq(int(lookup_sm.load_match("pass_and_play").get("elapsed_seconds", -1)), 4, "Resolved sibling match must flush accurately.")
	lookup_sm.free()
	named_tm.free()
	named_gm.free()


func test_completion_guard_never_resurrects_cleared_save() -> void:
	var pre_win: Dictionary = _make_pre_win_payload("easy")
	assert_true(_game_manager.restore_match(pre_win), "Pre-win payload must restore cleanly.")
	assert_true(_save_manager.has_save("easy"), "Restored IN_PROGRESS match must be persisted.")

	# Human plays winning move (2, 2) completing top macro row [0, 1, 2].
	assert_true(_game_manager.submit_human_move(2, 2), "Winning move must succeed.")
	assert_false(_save_manager.has_save("easy"), "Completed match must clear 'easy' slot.")
	assert_false(FileAccess.file_exists(_save_manager.get_slot_path("easy")), "Save file must be deleted on completion.")

	assert_false(_save_manager.flush_save(), "flush_save must return false after match completion.")
	_save_manager.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	assert_false(_save_manager.has_save("easy"), "Focus-out notification must not resurrect cleared completed save.")
	assert_false(FileAccess.file_exists(_save_manager.get_slot_path("easy")), "Cleared save file must remain absent.")
