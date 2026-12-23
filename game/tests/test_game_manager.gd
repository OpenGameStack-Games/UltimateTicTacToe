extends "res://tests/test_base.gd"

## Unit tests for GameManagerAutoLoad side resolution, AI turn pacing, input locking,
## mode-specific Undo policies, save/restore round-trips, and completion guards.

const TEST_SAVE_DIR: String = "user://test_game_manager_saves_tmp"
const TEST_STATS_PATH: String = "user://test_game_manager_stats_tmp.json"

var _game_manager: GameManagerAutoLoad = null
var _save_manager: SaveManagerAutoLoad = null
var _time_manager: TimeManagerAutoLoad = null
var _stats_manager: StatsManagerAutoLoad = null


func before_each() -> void:
	_remove_test_storage()
	_time_manager = TimeManagerAutoLoad.new()
	_stats_manager = StatsManagerAutoLoad.new()
	_stats_manager.set_stats_path(TEST_STATS_PATH)
	_save_manager = SaveManagerAutoLoad.new()
	_save_manager.set_save_dir(TEST_SAVE_DIR)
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
	_game_manager = null
	_save_manager = null
	_stats_manager = null
	_time_manager = null
	_remove_test_storage()


func cleanup() -> void:
	_remove_test_storage()
	var abs_dir: String = ProjectSettings.globalize_path(TEST_SAVE_DIR)
	if DirAccess.dir_exists_absolute(abs_dir):
		DirAccess.remove_absolute(abs_dir)


func _remove_test_storage() -> void:
	var abs_dir: String = ProjectSettings.globalize_path(TEST_SAVE_DIR)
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


func _make_pre_macro_win_payload(
	slot_key: String,
	winner_mark: int,
	human_mark: int,
	current_player: int,
	elapsed: int
) -> Dictionary:
	var cells: Array[int] = []
	cells.resize(UltimateBoard.TOTAL_CELLS)
	cells.fill(UltimateBoard.EMPTY)
	var states: Array[int] = []
	states.resize(UltimateBoard.SUB_BOARD_COUNT)
	states.fill(UltimateBoard.OPEN)

	var won_state: int = UltimateBoard.WON_X if winner_mark == UltimateBoard.PLAYER_X else UltimateBoard.WON_O
	var other_mark: int = UltimateBoard.opponent_of(winner_mark)

	# Sub-boards 0 and 1 captured by winner_mark; sub-board 2 has two in a row ready to win at cell 2.
	cells[0 * 9 + 0] = winner_mark
	cells[0 * 9 + 1] = winner_mark
	cells[0 * 9 + 2] = winner_mark
	states[0] = won_state

	cells[1 * 9 + 0] = winner_mark
	cells[1 * 9 + 1] = winner_mark
	cells[1 * 9 + 2] = winner_mark
	states[1] = won_state

	cells[2 * 9 + 0] = winner_mark
	cells[2 * 9 + 1] = winner_mark

	cells[3 * 9 + 0] = other_mark
	cells[4 * 9 + 0] = other_mark
	cells[5 * 9 + 0] = other_mark
	cells[6 * 9 + 0] = other_mark
	cells[7 * 9 + 0] = other_mark
	cells[8 * 9 + 0] = other_mark
	cells[8 * 9 + 1] = other_mark

	var is_pp: bool = slot_key == SaveManagerAutoLoad.SLOT_PASS_AND_PLAY
	var side_choice: String = ""
	if not is_pp:
		side_choice = SaveManagerAutoLoad.SIDE_X if human_mark == UltimateBoard.PLAYER_X else SaveManagerAutoLoad.SIDE_O
	return {
		"schema_version": SaveManagerAutoLoad.SCHEMA_VERSION,
		"slot_key": slot_key,
		"mode": SaveManagerAutoLoad.MODE_PASS_AND_PLAY if is_pp else SaveManagerAutoLoad.MODE_VS_AI,
		"ai_difficulty": "" if is_pp else slot_key,
		"human_side_choice": side_choice,
		"human_mark": 0 if is_pp else human_mark,
		"cells": cells,
		"sub_board_states": states,
		"active_target_board": 2,
		"current_player": current_player,
		"last_move": {"sub_board": 8, "cell": 1},
		"undo_history": [],
		"elapsed_seconds": elapsed,
		"status": SaveManagerAutoLoad.STATUS_IN_PROGRESS,
	}


func _fill_board_won(cells: Array[int], sub_board: int, mark: int) -> void:
	var base: int = sub_board * 9
	cells[base + 0] = mark
	cells[base + 1] = mark
	cells[base + 2] = mark


func _fill_board_draw(cells: Array[int], sub_board: int) -> void:
	# X O X / X O O / O X X -> full with no 3-in-a-row.
	var pattern: Array[int] = [1, 2, 1, 1, 2, 2, 2, 1, 1]
	var base: int = sub_board * 9
	for i: int in range(9):
		cells[base + i] = pattern[i]


func _make_pre_macro_draw_payload(slot_key: String, human_mark: int, elapsed: int) -> Dictionary:
	var cells: Array[int] = []
	cells.resize(UltimateBoard.TOTAL_CELLS)
	cells.fill(UltimateBoard.EMPTY)
	var states: Array[int] = []
	states.resize(UltimateBoard.SUB_BOARD_COUNT)
	states.fill(UltimateBoard.DRAW)

	# Closed macro grid with no 3-in-a-row:
	# Row 0: X O X | Row 1: O X O | Row 2: O X (open draw-in-1)
	_fill_board_won(cells, 0, UltimateBoard.PLAYER_X)
	states[0] = UltimateBoard.WON_X
	_fill_board_won(cells, 1, UltimateBoard.PLAYER_O)
	states[1] = UltimateBoard.WON_O
	_fill_board_won(cells, 2, UltimateBoard.PLAYER_X)
	states[2] = UltimateBoard.WON_X
	_fill_board_won(cells, 3, UltimateBoard.PLAYER_O)
	states[3] = UltimateBoard.WON_O
	_fill_board_won(cells, 4, UltimateBoard.PLAYER_X)
	states[4] = UltimateBoard.WON_X
	_fill_board_won(cells, 5, UltimateBoard.PLAYER_O)
	states[5] = UltimateBoard.WON_O
	_fill_board_won(cells, 6, UltimateBoard.PLAYER_O)
	states[6] = UltimateBoard.WON_O
	_fill_board_won(cells, 7, UltimateBoard.PLAYER_X)
	states[7] = UltimateBoard.WON_X

	# Sub-board 8 has 8 cells filled; placing X at cell 8 makes it DRAW with no macro line.
	# Pattern [1, 2, 1, 1, 2, 2, 2, 1, 0] -> wait, check lines for X at 8:
	# diag 0-4-8 = (1, 2, 1) no; row 6-7-8 = (2, 1, 1) no; col 2-5-8 = (1, 2, 1) no.
	var last_pattern: Array[int] = [1, 2, 1, 1, 2, 2, 2, 1, 0]
	for i: int in range(9):
		cells[8 * 9 + i] = last_pattern[i]
	states[8] = UltimateBoard.OPEN

	var is_pp: bool = slot_key == SaveManagerAutoLoad.SLOT_PASS_AND_PLAY
	var side_choice: String = ""
	if not is_pp:
		side_choice = SaveManagerAutoLoad.SIDE_X if human_mark == UltimateBoard.PLAYER_X else SaveManagerAutoLoad.SIDE_O
	return {
		"schema_version": SaveManagerAutoLoad.SCHEMA_VERSION,
		"slot_key": slot_key,
		"mode": SaveManagerAutoLoad.MODE_PASS_AND_PLAY if is_pp else SaveManagerAutoLoad.MODE_VS_AI,
		"ai_difficulty": "" if is_pp else slot_key,
		"human_side_choice": side_choice,
		"human_mark": 0 if is_pp else human_mark,
		"cells": cells,
		"sub_board_states": states,
		"active_target_board": 8,
		"current_player": UltimateBoard.PLAYER_X,
		"last_move": {"sub_board": 8, "cell": 7},
		"undo_history": [],
		"elapsed_seconds": elapsed,
		"status": SaveManagerAutoLoad.STATUS_IN_PROGRESS,
	}


func test_autoload_file_and_project_registration() -> void:
	assert_file_exists("res://autoloads/game_manager.gd", "game_manager.gd must exist in res://autoloads/.")
	var default_gm: GameManagerAutoLoad = GameManagerAutoLoad.new()
	assert_eq(default_gm.process_mode, Node.PROCESS_MODE_ALWAYS, "GameManager must use PROCESS_MODE_ALWAYS.")
	assert_approx(default_gm.ai_turn_delay_seconds, 0.40, 0.001, "Default AI turn delay must be 0.40s.")
	default_gm.free()

	var proj_file: FileAccess = FileAccess.open("res://project.godot", FileAccess.READ)
	assert_not_null(proj_file, "project.godot must be readable.")
	if proj_file != null:
		var content: String = proj_file.get_as_text()
		proj_file.close()
		assert_contains(
			content,
			"GameManager=\"*res://autoloads/game_manager.gd\"",
			"GameManager autoload must be registered in project.godot."
		)


func test_side_resolution_and_restart_semantics() -> void:
	_game_manager.start_ai_match("easy", "x")
	assert_eq(_game_manager.get_mode(), "vs_ai", "Mode must be vs_ai.")
	assert_eq(_game_manager.get_active_slot_key(), "easy", "Slot key must be 'easy'.")
	assert_eq(_game_manager.get_ai_difficulty(), "easy", "Difficulty must be 'easy'.")
	assert_eq(_game_manager.get_human_side_choice(), "x", "Side choice must persist as 'x'.")
	assert_eq(_game_manager.get_human_mark(), UltimateBoard.PLAYER_X, "'x' must resolve to PLAYER_X.")
	assert_eq(_game_manager.get_active_board().move_count, 0, "Human opens first when playing X.")

	_game_manager.start_ai_match("medium", "o")
	assert_eq(_game_manager.get_human_side_choice(), "o", "Side choice must persist as 'o'.")
	assert_eq(_game_manager.get_human_mark(), UltimateBoard.PLAYER_O, "'o' must resolve to PLAYER_O.")
	assert_eq(_game_manager.get_active_board().move_count, 1, "AI must open as X immediately with 0.0s delay.")
	assert_eq(_game_manager.get_active_board().current_player, UltimateBoard.PLAYER_O, "Turn must hand to human O.")
	assert_false(_game_manager.is_ai_thinking(), "AI thinking must clear after opening move.")

	var rng_a: RandomNumberGenerator = RandomNumberGenerator.new()
	rng_a.seed = 2026
	var expected_rng: RandomNumberGenerator = RandomNumberGenerator.new()
	expected_rng.seed = 2026
	var expected_mark: int = UltimateBoard.PLAYER_X if expected_rng.randi_range(0, 1) == 0 else UltimateBoard.PLAYER_O

	_game_manager.start_ai_match("easy", "random", rng_a)
	assert_eq(_game_manager.get_human_side_choice(), "random", "Original side choice must remain 'random'.")
	assert_eq(_game_manager.get_human_mark(), expected_mark, "Seeded random side resolution must be deterministic.")

	# Reset Match (reset_same_side=true) must preserve resolved human_mark.
	for _i: int in range(5):
		_game_manager.restart_current_match(true)
		assert_eq(_game_manager.get_human_mark(), expected_mark, "restart_current_match(true) must preserve resolved human_mark.")

	# Play Again / New Match (reset_same_side=false) must re-roll random side selection.
	var saw_alternate: bool = false
	for _i: int in range(16):
		_game_manager.restart_current_match(false)
		if _game_manager.get_human_mark() != expected_mark:
			saw_alternate = true
			break
	assert_true(saw_alternate, "restart_current_match(false) must re-roll 'random' side choice.")


func test_ai_turn_delay_input_lock_and_delta_stepping() -> void:
	_game_manager.ai_turn_delay_seconds = 0.40
	var thinking_events: Array[bool] = []
	var committed_marks: Array[int] = []
	_game_manager.ai_thinking_changed.connect(func(thinking: bool) -> void:
		thinking_events.append(thinking)
	)
	_game_manager.move_committed.connect(func(_sb: int, _cell: int, mark: int) -> void:
		committed_marks.append(mark)
	)

	_game_manager.start_ai_match("easy", "o")
	assert_true(_game_manager.is_ai_thinking(), "AI must enter thinking state while opening delay runs.")
	assert_eq(thinking_events, [true], "ai_thinking_changed(true) must emit when AI turn is scheduled.")
	assert_false(_game_manager.submit_human_move(4, 4), "Human moves must be rejected while AI is thinking.")
	assert_eq(_game_manager.get_active_board().move_count, 0, "Board must stay empty before delay completes.")

	_game_manager._process(0.20)
	assert_true(_game_manager.is_ai_thinking(), "AI must still wait at 0.20s < 0.40s.")

	# Manual pause must halt the AI delay countdown until resumed.
	_time_manager.pause()
	_game_manager._process(0.60)
	assert_true(_game_manager.is_ai_thinking(), "AI countdown must pause while TimeManager is manually paused.")
	_time_manager.resume()

	_game_manager._process(0.25)
	assert_false(_game_manager.is_ai_thinking(), "AI must finish thinking once remaining delay elapses.")
	assert_eq(thinking_events, [true, false], "ai_thinking_changed must emit [true, false].")
	assert_eq(committed_marks, [UltimateBoard.PLAYER_X], "AI opening move must commit as PLAYER_X.")
	assert_eq(_game_manager.get_active_board().move_count, 1, "Board must contain AI opening move.")

	var target: int = _game_manager.get_active_board().active_target_board
	var human_cell: int = 0 if _game_manager.get_active_board().get_cell(target, 0) == UltimateBoard.EMPTY else 1
	assert_true(_game_manager.submit_human_move(target, human_cell), "Human move on unlocked turn must succeed.")
	assert_true(_game_manager.is_ai_thinking(), "Human move must schedule AI reply.")
	assert_false(_game_manager.submit_human_move(0, 0), "Human move must lock during AI reply delay.")


func test_ai_turn_cancellation_on_undo_and_clear() -> void:
	_game_manager.ai_turn_delay_seconds = 0.40
	var thinking_events: Array[bool] = []
	_game_manager.ai_thinking_changed.connect(func(thinking: bool) -> void:
		thinking_events.append(thinking)
	)

	_game_manager.start_ai_match("easy", "x")
	assert_true(_game_manager.submit_human_move(4, 4), "Human move must succeed.")
	assert_true(_game_manager.is_ai_thinking(), "AI reply timer must be pending.")
	assert_true(_game_manager.can_undo(), "Undo must be permitted during easy AI delay.")

	assert_true(_game_manager.undo_move(), "Undo must cancel pending AI turn and revert human move.")
	assert_false(_game_manager.is_ai_thinking(), "Undo must clear is_ai_thinking().")
	assert_eq(thinking_events, [true, false], "Undo cancellation must emit ai_thinking_changed(false).")
	assert_eq(_game_manager.get_active_board().move_count, 0, "Undo must revert human move back to move_count 0.")

	_game_manager._process(1.0)
	assert_eq(_game_manager.get_active_board().move_count, 0, "Cancelled AI timer must never fire afterward.")

	assert_true(_game_manager.submit_human_move(2, 2), "Second human move must succeed.")
	assert_true(_game_manager.is_ai_thinking(), "AI reply timer must start again.")
	_game_manager.clear_active_match()
	assert_false(_game_manager.is_ai_thinking(), "clear_active_match must cancel pending AI turn.")
	assert_false(_game_manager.has_match_loaded(), "clear_active_match must clear loaded flag.")
	assert_eq(thinking_events, [true, false, true, false], "clear_active_match must emit ai_thinking_changed(false).")
	_game_manager._process(1.0)
	assert_false(_game_manager.is_match_active(), "Cleared match must stay inactive after stepping _process.")


func test_mode_specific_undo_policy() -> void:
	# Expert: strictly disabled at all times.
	_game_manager.start_ai_match("expert", "x")
	assert_false(_game_manager.can_undo(), "Expert undo must be disabled at start.")
	assert_true(_game_manager.submit_human_move(4, 4), "Expert human move must succeed.")
	assert_eq(_game_manager.get_active_board().move_count, 2, "Expert AI must reply immediately.")
	assert_false(_game_manager.can_undo(), "Expert undo must remain strictly disabled after moves.")
	assert_false(_game_manager.undo_move(), "Expert undo_move must return false.")
	assert_eq(_game_manager.get_active_board().move_count, 2, "Expert board must remain unchanged.")

	# Easy/Medium/Hard when AI opens as X: disabled before human moves, enabled after.
	for diff: String in ["easy", "medium", "hard"]:
		_game_manager.start_ai_match(diff, "o")
		assert_eq(_game_manager.get_active_board().move_count, 1, "%s AI must open as X." % diff)
		assert_false(_game_manager.can_undo(), "%s undo must be disabled before human's first move." % diff)
		assert_false(_game_manager.undo_move(), "%s undo_move must return false before human moves." % diff)

		var target: int = _game_manager.get_active_board().active_target_board
		var cell: int = 0 if _game_manager.get_active_board().get_cell(target, 0) == UltimateBoard.EMPTY else 1
		assert_true(_game_manager.submit_human_move(target, cell), "%s human move must succeed." % diff)
		assert_eq(_game_manager.get_active_board().move_count, 3, "%s AI reply must bring move_count to 3." % diff)
		assert_true(_game_manager.can_undo(), "%s undo must be enabled after human decision." % diff)
		assert_true(_game_manager.undo_move(), "%s undo_move must succeed." % diff)
		assert_eq(_game_manager.get_active_board().move_count, 1, "%s undo must return to human's prior decision point." % diff)
		assert_eq(_game_manager.get_active_board().current_player, UltimateBoard.PLAYER_O, "Turn must remain human O.")
		assert_false(_game_manager.can_undo(), "%s undo must disable again once back at AI's opening move." % diff)

	# Pass & Play: reverts strictly 1 half-move per undo.
	_game_manager.start_pass_and_play_match()
	assert_false(_game_manager.can_undo(), "Pass & Play undo must be disabled at 0 moves.")
	assert_true(_game_manager.submit_human_move(0, 4), "P&P move 1 (X) must succeed.")
	assert_true(_game_manager.submit_human_move(4, 1), "P&P move 2 (O) must succeed.")
	assert_eq(_game_manager.get_active_board().move_count, 2, "P&P move_count must be 2.")

	assert_true(_game_manager.undo_move(), "P&P first undo must succeed.")
	assert_eq(_game_manager.get_active_board().move_count, 1, "P&P undo must revert strictly 1 half-move.")
	assert_eq(_game_manager.get_active_board().current_player, UltimateBoard.PLAYER_O, "Turn must revert to O.")

	assert_true(_game_manager.undo_move(), "P&P second undo must succeed.")
	assert_eq(_game_manager.get_active_board().move_count, 0, "P&P second undo must reach 0 moves.")
	assert_eq(_game_manager.get_active_board().current_player, UltimateBoard.PLAYER_X, "Turn must revert to X.")
	assert_false(_game_manager.undo_move(), "P&P undo must fail at 0 moves.")


func test_save_restore_round_trip_and_ai_turn_resume() -> void:
	_game_manager.start_ai_match("hard", "x")
	_time_manager._process(17.0)
	assert_true(_game_manager.submit_human_move(4, 2), "Human move must succeed.")
	var snapshot_before: Dictionary = _game_manager.serialize_active_match()
	assert_eq(int(snapshot_before["elapsed_seconds"]), 17, "Serialized match must capture 17s elapsed.")
	assert_eq(str(snapshot_before["human_side_choice"]), "x", "Serialized side choice must be 'x'.")
	assert_eq(int(snapshot_before["human_mark"]), UltimateBoard.PLAYER_X, "Serialized human_mark must be PLAYER_X.")

	var board_before: Dictionary = _game_manager.get_active_board().to_dict()
	var history_before: Array = _game_manager.get_undo_manager().export_history()
	assert_true(_save_manager.has_save("hard"), "Hard match must be auto-saved.")

	_game_manager.clear_active_match()
	assert_false(_game_manager.is_match_active(), "Match must be inactive after clear.")

	assert_true(_game_manager.resume_slot("hard"), "resume_slot('hard') must restore cleanly.")
	assert_eq(_game_manager.get_active_slot_key(), "hard", "Restored slot key must be 'hard'.")
	assert_eq(_game_manager.get_human_side_choice(), "x", "Restored side choice must be 'x'.")
	assert_eq(_game_manager.get_human_mark(), UltimateBoard.PLAYER_X, "Restored human_mark must be PLAYER_X.")
	assert_eq(_time_manager.get_elapsed_seconds(), 17, "Restored timer must start at 17s.")
	assert_eq(_game_manager.get_active_board().to_dict(), board_before, "Restored board state must match exactly.")
	assert_eq(_game_manager.get_undo_manager().export_history(), history_before, "Restored undo history must match exactly.")

	# Restoring an IN_PROGRESS save where it is the AI's turn must resume AI scheduling.
	var ai_turn_payload: Dictionary = _make_pre_macro_win_payload("easy", UltimateBoard.PLAYER_O, UltimateBoard.PLAYER_X, UltimateBoard.PLAYER_O, 22)
	_game_manager.ai_turn_delay_seconds = 0.25
	assert_true(_game_manager.restore_match(ai_turn_payload), "Mid-AI-turn payload must restore cleanly.")
	assert_true(_game_manager.is_ai_thinking(), "Restoring on AI turn must schedule AI move automatically.")

	# Reject COMPLETED save without mutating active match.
	var completed_payload: Dictionary = _make_pre_macro_win_payload("medium", UltimateBoard.PLAYER_X, UltimateBoard.PLAYER_X, UltimateBoard.PLAYER_X, 40)
	completed_payload["status"] = SaveManagerAutoLoad.STATUS_COMPLETED
	assert_false(_game_manager.restore_match(completed_payload), "restore_match must reject COMPLETED payload.")
	assert_eq(_game_manager.get_active_slot_key(), "easy", "Rejected restore must leave active match untouched.")


func test_match_completion_outcomes_stats_clear_and_duplicate_guard() -> void:
	var summaries: Array[Dictionary] = []
	_game_manager.match_completed.connect(func(summary: Dictionary) -> void:
		summaries.append(summary)
	)

	# 1. AI Win (human X wins macro row [0, 1, 2]).
	assert_true(_game_manager.restore_match(_make_pre_macro_win_payload("hard", UltimateBoard.PLAYER_X, UltimateBoard.PLAYER_X, UltimateBoard.PLAYER_X, 45)), "AI win fixture must restore.")
	assert_true(_game_manager.submit_human_move(2, 2), "Winning move must succeed.")
	assert_eq(summaries.size(), 1, "match_completed must emit once.")
	var win_summary: Dictionary = summaries[0]
	assert_eq(str(win_summary["mode"]), "vs_ai", "Summary mode must be vs_ai.")
	assert_eq(str(win_summary["slot_key"]), "hard", "Summary slot_key must be hard.")
	assert_eq(str(win_summary["ai_difficulty"]), "hard", "Summary ai_difficulty must be hard.")
	assert_eq(int(win_summary["human_mark"]), UltimateBoard.PLAYER_X, "Summary human_mark must be X.")
	assert_eq(int(win_summary["match_status"]), int(UltimateBoard.MatchStatus.MATCH_WON_X), "Summary match_status must be MATCH_WON_X.")
	assert_eq(int(win_summary["winner_mark"]), UltimateBoard.PLAYER_X, "Summary winner_mark must be X.")
	assert_eq(str(win_summary["outcome"]), "win", "Summary outcome must be 'win'.")
	assert_eq(int(win_summary["elapsed_seconds"]), 45, "Summary elapsed_seconds must be 45.")
	assert_eq(win_summary["winning_macro_line"], [0, 1, 2], "Summary winning_macro_line must be [0, 1, 2].")
	assert_true(_time_manager.is_manually_paused(), "TimeManager must be paused on completion.")
	assert_false(_save_manager.has_save("hard"), "Save slot must be cleared on completion.")
	assert_false(_game_manager.can_undo(), "Undo must be disabled after completion.")
	assert_false(_game_manager.submit_human_move(3, 1), "Moves must be rejected after completion.")
	assert_eq(int(_stats_manager.get_ai_stats("hard")["wins"]), 1, "Hard wins must increment to 1.")
	assert_eq(int(_stats_manager.get_ai_stats("hard")["fastest_win_seconds"]), 45, "Hard fastest win must be 45s.")

	# Duplicate completion guard must prevent double stats or signals.
	assert_true(_game_manager._finalize_match_completion().is_empty(), "Duplicate finalize must return empty Dictionary.")
	assert_eq(summaries.size(), 1, "Duplicate finalize must not re-emit match_completed.")
	assert_eq(int(_stats_manager.get_ai_stats("hard")["wins"]), 1, "Duplicate finalize must not double-count stats.")

	# 2. AI Loss (AI O completes macro row [0, 1, 2]).
	_game_manager.ai_turn_delay_seconds = 0.0
	assert_true(_game_manager.restore_match(_make_pre_macro_win_payload("medium", UltimateBoard.PLAYER_O, UltimateBoard.PLAYER_X, UltimateBoard.PLAYER_O, 30)), "AI loss fixture must restore.")
	assert_eq(summaries.size(), 2, "AI winning move must emit match_completed.")
	assert_eq(str(summaries[1]["outcome"]), "loss", "AI victory must record outcome 'loss'.")
	assert_eq(int(_stats_manager.get_ai_stats("medium")["losses"]), 1, "Medium losses must increment to 1.")
	assert_false(_save_manager.has_save("medium"), "Medium save slot must be cleared on AI win.")

	# 3. AI Draw.
	assert_true(_game_manager.restore_match(_make_pre_macro_draw_payload("easy", UltimateBoard.PLAYER_X, 60)), "AI draw fixture must restore.")
	assert_true(_game_manager.submit_human_move(8, 8), "Final draw move must succeed.")
	assert_eq(summaries.size(), 3, "AI draw must emit match_completed.")
	assert_eq(str(summaries[2]["outcome"]), "draw", "AI draw must record 'draw'.")
	assert_eq(int(summaries[2]["winner_mark"]), UltimateBoard.EMPTY, "Draw winner_mark must be EMPTY.")
	assert_eq(int(_stats_manager.get_ai_stats("easy")["draws"]), 1, "Easy draws must increment to 1.")
	assert_false(_save_manager.has_save("easy"), "Easy save slot must be cleared on draw.")

	# 4. Pass & Play X Win, O Win, and Draw.
	assert_true(_game_manager.restore_match(_make_pre_macro_win_payload("pass_and_play", UltimateBoard.PLAYER_X, 0, UltimateBoard.PLAYER_X, 20)), "P&P X win fixture must restore.")
	assert_true(_game_manager.submit_human_move(2, 2), "P&P X winning move must succeed.")
	assert_eq(str(summaries[3]["outcome"]), "x_win", "P&P X win must emit 'x_win'.")

	assert_true(_game_manager.restore_match(_make_pre_macro_win_payload("pass_and_play", UltimateBoard.PLAYER_O, 0, UltimateBoard.PLAYER_O, 25)), "P&P O win fixture must restore.")
	assert_true(_game_manager.submit_human_move(2, 2), "P&P O winning move must succeed.")
	assert_eq(str(summaries[4]["outcome"]), "o_win", "P&P O win must emit 'o_win'.")

	assert_true(_game_manager.restore_match(_make_pre_macro_draw_payload("pass_and_play", 0, 50)), "P&P draw fixture must restore.")
	assert_true(_game_manager.submit_human_move(8, 8), "P&P draw move must succeed.")
	assert_eq(str(summaries[5]["outcome"]), "draw", "P&P draw must emit 'draw'.")

	var pp_stats: Dictionary = _stats_manager.get_pass_and_play_stats()
	assert_eq(int(pp_stats["games_played"]), 3, "P&P games_played must be 3.")
	assert_eq(int(pp_stats["x_wins"]), 1, "P&P x_wins must be 1.")
	assert_eq(int(pp_stats["o_wins"]), 1, "P&P o_wins must be 1.")
	assert_eq(int(pp_stats["draws"]), 1, "P&P draws must be 1.")
	assert_false(_save_manager.has_save("pass_and_play"), "P&P save slot must be cleared on completion.")
