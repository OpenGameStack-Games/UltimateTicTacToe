extends "res://tests/test_base.gd"

## Unit tests for UndoManager mode-specific undo policies and snapshot serialization.

func _play_recorded(board: UltimateBoard, undo_mgr: UndoManager, sub_board: int, cell: int) -> bool:
	if not board.is_valid_move(sub_board, cell):
		return false
	undo_mgr.record_snapshot(board)
	return board.make_move(sub_board, cell)


func test_pass_and_play_reverts_one_half_move_and_restores_capture_and_win() -> void:
	var board: UltimateBoard = UltimateBoard.new()
	var undo_mgr: UndoManager = UndoManager.new()
	undo_mgr.configure(UndoManager.MODE_PASS_AND_PLAY)

	assert_false(undo_mgr.can_undo(), "Undo must be disabled at opening state.")
	assert_false(undo_mgr.can_undo(board), "Undo with board must be disabled at move_count 0.")
	assert_false(undo_mgr.undo(board), "undo() must return false when history is empty.")

	# Play 2 moves, undo 1 at a time.
	assert_true(_play_recorded(board, undo_mgr, 4, 2), "Move 1 should succeed.")
	assert_true(undo_mgr.can_undo(board), "Undo must be enabled after 1 move in Pass & Play.")
	assert_true(_play_recorded(board, undo_mgr, 2, 5), "Move 2 should succeed.")
	assert_eq(board.move_count, 2, "Move count should be 2.")

	assert_true(undo_mgr.undo(board), "First Pass & Play undo should revert 1 half-move.")
	assert_eq(board.move_count, 1, "Move count should drop to 1.")
	assert_eq(board.current_player, UltimateBoard.PLAYER_O, "Turn should return to O.")
	assert_eq(board.active_target_board, 2, "Target board should return to 2.")
	assert_eq(board.get_cell(2, 5), UltimateBoard.EMPTY, "Undone cell (2, 5) must be EMPTY.")
	assert_eq(int(board.last_move["sub_board"]), 4, "last_move.sub_board must revert to 4.")
	assert_eq(int(board.last_move["cell"]), 2, "last_move.cell must revert to 2.")

	assert_true(undo_mgr.undo(board), "Second Pass & Play undo should revert to opening state.")
	assert_eq(board.move_count, 0, "Move count should drop to 0.")
	assert_eq(board.current_player, UltimateBoard.PLAYER_X, "Turn should return to X.")
	assert_eq(board.active_target_board, UltimateBoard.FREE_MOVE, "Opening Free Move must be restored.")
	assert_eq(int(board.last_move["sub_board"]), -1, "last_move.sub_board must revert to -1.")
	assert_false(undo_mgr.can_undo(board), "Undo must be disabled again at empty board.")

	# Verify undoing a sub-board capture and macro win restores ownership, match_status, and winning_macro_line.
	var win_board: UltimateBoard = UltimateBoard.new()
	var win_undo: UndoManager = UndoManager.new()
	win_undo.configure(UndoManager.MODE_PASS_AND_PLAY)
	var cells: Array[int] = []
	cells.resize(81)
	cells.fill(UltimateBoard.EMPTY)
	var states: Array[int] = [
		UltimateBoard.WON_X, UltimateBoard.WON_X, UltimateBoard.OPEN,
		UltimateBoard.OPEN, UltimateBoard.OPEN, UltimateBoard.OPEN,
		UltimateBoard.OPEN, UltimateBoard.OPEN, UltimateBoard.OPEN,
	]
	cells[0] = UltimateBoard.PLAYER_X
	cells[1] = UltimateBoard.PLAYER_X
	cells[2] = UltimateBoard.PLAYER_X
	cells[9] = UltimateBoard.PLAYER_X
	cells[10] = UltimateBoard.PLAYER_X
	cells[11] = UltimateBoard.PLAYER_X
	cells[UltimateBoard.cell_flat_index(2, 0)] = UltimateBoard.PLAYER_X
	cells[UltimateBoard.cell_flat_index(2, 1)] = UltimateBoard.PLAYER_X
	var setup: Dictionary = {
		"cells": cells,
		"sub_board_states": states,
		"current_player": UltimateBoard.PLAYER_X,
		"active_target_board": 2,
		"match_status": int(UltimateBoard.MatchStatus.IN_PROGRESS),
		"winning_macro_line": [],
		"move_count": 8,
		"last_move": {"sub_board": 1, "cell": 2},
	}
	assert_true(win_board.from_dict(setup), "Macro-win undo setup must load.")
	assert_true(_play_recorded(win_board, win_undo, 2, 2), "Winning move (2, 2) should succeed.")
	assert_eq(win_board.match_status, UltimateBoard.MatchStatus.MATCH_WON_X, "Match should be MATCH_WON_X.")
	assert_eq(win_board.winning_macro_line, [0, 1, 2], "Winning line should be [0, 1, 2].")

	assert_true(win_undo.undo(win_board), "Undo after macro win in Pass & Play should succeed.")
	assert_eq(win_board.match_status, UltimateBoard.MatchStatus.IN_PROGRESS, "match_status must revert to IN_PROGRESS.")
	assert_eq(win_board.winning_macro_line.size(), 0, "winning_macro_line must revert to empty.")
	assert_eq(win_board.sub_board_states[2], UltimateBoard.OPEN, "Captured sub-board 2 must revert to OPEN.")
	assert_eq(win_board.active_target_board, 2, "active_target_board must revert to 2.")
	assert_eq(win_board.move_count, 8, "move_count must revert to 8.")


func test_vs_ai_human_x_reverts_one_before_reply_and_two_after_reply() -> void:
	for difficulty: String in ["easy", "medium", "hard"]:
		var board: UltimateBoard = UltimateBoard.new()
		var undo_mgr: UndoManager = UndoManager.new()
		undo_mgr.configure(UndoManager.MODE_VS_AI, difficulty, UltimateBoard.PLAYER_X)

		assert_false(undo_mgr.can_undo(board), "Undo disabled before any move (%s)." % difficulty)

		# Human X plays, undo invoked immediately before AI replies (cancelling AI delay).
		assert_true(_play_recorded(board, undo_mgr, 4, 2), "Human X move 1 should succeed (%s)." % difficulty)
		assert_true(undo_mgr.can_undo(board), "Undo enabled immediately after human move (%s)." % difficulty)
		assert_true(undo_mgr.undo(board), "Undo before AI reply should revert 1 half-move (%s)." % difficulty)
		assert_eq(board.move_count, 0, "Board must return to opening move_count 0 (%s)." % difficulty)
		assert_eq(board.current_player, UltimateBoard.PLAYER_X, "Turn must return to human X (%s)." % difficulty)
		assert_false(undo_mgr.can_undo(board), "Undo disabled again at start (%s)." % difficulty)

		# Full 2-round sequence: X(4,2), O(2,5), X(5,1), O(1,3).
		assert_true(_play_recorded(board, undo_mgr, 4, 2), "Round 1 human move should succeed.")
		assert_true(_play_recorded(board, undo_mgr, 2, 5), "Round 1 AI reply should succeed.")
		assert_true(_play_recorded(board, undo_mgr, 5, 1), "Round 2 human move should succeed.")
		assert_true(_play_recorded(board, undo_mgr, 1, 3), "Round 2 AI reply should succeed.")
		assert_eq(board.move_count, 4, "Four half-moves should be on board.")

		assert_true(undo_mgr.undo(board), "Undo on human turn after AI reply must revert 2 half-moves (%s)." % difficulty)
		assert_eq(board.move_count, 2, "Should revert back to move_count 2 (%s)." % difficulty)
		assert_eq(board.current_player, UltimateBoard.PLAYER_X, "Turn must return to human X (%s)." % difficulty)
		assert_eq(board.active_target_board, 5, "Target board must return to 5 (%s)." % difficulty)
		assert_eq(board.get_cell(5, 1), UltimateBoard.EMPTY, "Round 2 human move must be cleared.")
		assert_eq(board.get_cell(1, 3), UltimateBoard.EMPTY, "Round 2 AI reply must be cleared.")
		assert_eq(board.get_cell(2, 5), UltimateBoard.PLAYER_O, "Round 1 AI reply must remain.")

		assert_true(undo_mgr.undo(board), "Second undo must revert Round 1 back to opening turn (%s)." % difficulty)
		assert_eq(board.move_count, 0, "Should return to move_count 0 (%s)." % difficulty)
		assert_false(undo_mgr.can_undo(board), "Undo disabled once history cleared (%s)." % difficulty)


func test_vs_ai_human_o_protects_ai_opening_move() -> void:
	for difficulty: String in ["easy", "medium", "hard"]:
		var board: UltimateBoard = UltimateBoard.new()
		var undo_mgr: UndoManager = UndoManager.new()
		undo_mgr.configure(UndoManager.MODE_VS_AI, difficulty, UltimateBoard.PLAYER_O)

		# AI opens first as X.
		assert_true(_play_recorded(board, undo_mgr, 4, 4), "AI opening X move should succeed (%s)." % difficulty)
		assert_false(undo_mgr.can_undo(), "Undo must be disabled when only AI opening move exists (%s)." % difficulty)
		assert_false(undo_mgr.can_undo(board), "Undo(board) must be disabled after AI opening move (%s)." % difficulty)
		assert_false(undo_mgr.undo(board), "undo() must refuse to revert AI opening move (%s)." % difficulty)
		assert_eq(board.move_count, 1, "AI opening move must remain untouched (%s)." % difficulty)
		assert_eq(undo_mgr.get_history_size(), 1, "Refused undo must not drop AI opening snapshot (%s)." % difficulty)

		# Human O replies; undo before AI replies reverts only human O move (1 half-move).
		assert_true(_play_recorded(board, undo_mgr, 4, 0), "Human O move should succeed (%s)." % difficulty)
		assert_true(undo_mgr.can_undo(board), "Undo enabled after human O moves (%s)." % difficulty)
		assert_true(undo_mgr.undo(board), "Undo before AI reply reverts human O move (%s)." % difficulty)
		assert_eq(board.move_count, 1, "AI opening move must stay intact (%s)." % difficulty)
		assert_eq(board.current_player, UltimateBoard.PLAYER_O, "Turn must return to human O (%s)." % difficulty)
		assert_false(undo_mgr.can_undo(board), "Undo disabled again once back at AI opening move (%s)." % difficulty)

		# Human O replies, AI X replies; undo reverts 2 half-moves back to human O decision point.
		assert_true(_play_recorded(board, undo_mgr, 4, 0), "Human O move should succeed (%s)." % difficulty)
		assert_true(_play_recorded(board, undo_mgr, 0, 4), "AI X reply should succeed (%s)." % difficulty)
		assert_eq(board.move_count, 3, "Three half-moves on board (%s)." % difficulty)
		assert_true(undo_mgr.undo(board), "Undo after AI reply reverts 2 half-moves (%s)." % difficulty)
		assert_eq(board.move_count, 1, "Must stop at AI opening move (%s)." % difficulty)
		assert_eq(board.current_player, UltimateBoard.PLAYER_O, "Turn must return to human O (%s)." % difficulty)
		assert_eq(board.get_cell(4, 4), UltimateBoard.PLAYER_X, "AI opening cell (4, 4) must remain X.")
		assert_eq(board.get_cell(4, 0), UltimateBoard.EMPTY, "Human cell (4, 0) must be cleared.")
		assert_eq(board.get_cell(0, 4), UltimateBoard.EMPTY, "AI reply cell (0, 4) must be cleared.")
		assert_false(undo_mgr.can_undo(board), "Undo must be disabled again after returning to AI opening move (%s)." % difficulty)


func test_vs_ai_expert_strictly_disables_undo() -> void:
	for human_mark: int in [UltimateBoard.PLAYER_X, UltimateBoard.PLAYER_O]:
		var board: UltimateBoard = UltimateBoard.new()
		var undo_mgr: UndoManager = UndoManager.new()
		undo_mgr.configure(UndoManager.MODE_VS_AI, UndoManager.DIFFICULTY_EXPERT, human_mark)

		assert_false(undo_mgr.can_undo(board), "Expert undo must be false at start.")
		assert_true(_play_recorded(board, undo_mgr, 4, 2), "Move 1 should succeed.")
		assert_true(_play_recorded(board, undo_mgr, 2, 5), "Move 2 should succeed.")
		assert_true(_play_recorded(board, undo_mgr, 5, 1), "Move 3 should succeed.")
		assert_true(_play_recorded(board, undo_mgr, 1, 3), "Move 4 should succeed.")

		assert_false(undo_mgr.can_undo(), "Expert can_undo() must always be false.")
		assert_false(undo_mgr.can_undo(board), "Expert can_undo(board) must always be false.")
		assert_false(undo_mgr.undo(board), "Expert undo() must always return false.")
		assert_eq(board.move_count, 4, "Expert undo() must never mutate board.")
		assert_eq(undo_mgr.get_history_size(), 4, "Expert undo() must never mutate history.")


func test_serialization_json_round_trip_and_export_import() -> void:
	var board: UltimateBoard = UltimateBoard.new()
	var original: UndoManager = UndoManager.new()
	original.configure(UndoManager.MODE_VS_AI, UndoManager.DIFFICULTY_MEDIUM, UltimateBoard.PLAYER_O)

	assert_true(_play_recorded(board, original, 4, 4), "AI X opening move should succeed.")
	assert_true(_play_recorded(board, original, 4, 0), "Human O move should succeed.")
	assert_true(_play_recorded(board, original, 0, 4), "AI X reply should succeed.")

	var json_str: String = JSON.stringify(original.to_dict())
	var parsed_variant: Variant = JSON.parse_string(json_str)
	assert_true(parsed_variant is Dictionary, "Serialized UndoManager JSON must parse as Dictionary.")

	var restored: UndoManager = UndoManager.new()
	assert_true(restored.from_dict(parsed_variant as Dictionary), "from_dict must accept JSON-parsed UndoManager payload.")
	assert_eq(restored.mode, UndoManager.MODE_VS_AI, "mode must match.")
	assert_eq(restored.ai_difficulty, UndoManager.DIFFICULTY_MEDIUM, "ai_difficulty must match.")
	assert_eq(restored.human_mark, UltimateBoard.PLAYER_O, "human_mark must match.")
	assert_eq(typeof(restored.human_mark), TYPE_INT, "human_mark must be TYPE_INT.")
	assert_eq(restored.get_history_size(), 3, "History size must match.")
	assert_true(restored.can_undo(board), "Restored medium human-O manager must allow undo.")

	assert_true(restored.undo(board), "Undo on restored manager must step back cleanly.")
	assert_eq(board.move_count, 1, "Restored undo must leave AI opening move intact.")
	assert_false(restored.can_undo(board), "Undo must disable after returning to AI opening move.")

	# Export / import history array helper.
	var exported: Array = original.export_history()
	var history_target: UndoManager = UndoManager.new()
	history_target.configure(UndoManager.MODE_VS_AI, UndoManager.DIFFICULTY_EXPERT, UltimateBoard.PLAYER_O)
	assert_true(history_target.import_history(exported), "import_history must load valid array.")
	assert_eq(history_target.get_history_size(), 3, "Imported history size must match.")
	assert_false(history_target.can_undo(), "Expert policy must remain strictly disabled after import.")


func test_from_dict_malformed_input_preserves_state() -> void:
	var board: UltimateBoard = UltimateBoard.new()
	var undo_mgr: UndoManager = UndoManager.new()
	undo_mgr.configure(UndoManager.MODE_VS_AI, UndoManager.DIFFICULTY_HARD, UltimateBoard.PLAYER_X)
	assert_true(_play_recorded(board, undo_mgr, 4, 2), "Seed move should succeed.")
	var valid_dict: Dictionary = undo_mgr.to_dict()

	assert_false(undo_mgr.from_dict({}), "Empty dict must be rejected.")

	var missing_mode: Dictionary = valid_dict.duplicate(true)
	missing_mode.erase("mode")
	assert_false(undo_mgr.from_dict(missing_mode), "Missing mode must be rejected.")

	var bad_mode: Dictionary = valid_dict.duplicate(true)
	bad_mode["mode"] = "online"
	assert_false(undo_mgr.from_dict(bad_mode), "Unknown mode must be rejected.")

	var bad_diff: Dictionary = valid_dict.duplicate(true)
	bad_diff["ai_difficulty"] = "impossible"
	assert_false(undo_mgr.from_dict(bad_diff), "Invalid ai_difficulty must be rejected.")

	var bad_human: Dictionary = valid_dict.duplicate(true)
	bad_human["human_mark"] = 0
	assert_false(undo_mgr.from_dict(bad_human), "human_mark 0 in vs_ai must be rejected.")

	var bad_pp: Dictionary = valid_dict.duplicate(true)
	bad_pp["mode"] = UndoManager.MODE_PASS_AND_PLAY
	assert_false(undo_mgr.from_dict(bad_pp), "Pass & Play with non-empty ai_difficulty must be rejected.")

	var mismatched_mover: Dictionary = valid_dict.duplicate(true)
	((mismatched_mover["history"] as Array)[0] as Dictionary)["mover_mark"] = UltimateBoard.PLAYER_O
	assert_false(undo_mgr.from_dict(mismatched_mover), "Snapshot mover_mark mismatching board.current_player must be rejected.")

	var bad_board_entry: Dictionary = valid_dict.duplicate(true)
	((bad_board_entry["history"] as Array)[0] as Dictionary)["board"] = {}
	assert_false(undo_mgr.from_dict(bad_board_entry), "Snapshot with empty board payload must be rejected.")

	assert_eq(undo_mgr.mode, UndoManager.MODE_VS_AI, "mode must remain unchanged after failures.")
	assert_eq(undo_mgr.ai_difficulty, UndoManager.DIFFICULTY_HARD, "ai_difficulty must remain unchanged.")
	assert_eq(undo_mgr.human_mark, UltimateBoard.PLAYER_X, "human_mark must remain unchanged.")
	assert_eq(undo_mgr.get_history_size(), 1, "History size must remain unchanged.")


func test_configure_and_clear_reset_history() -> void:
	var board: UltimateBoard = UltimateBoard.new()
	var undo_mgr: UndoManager = UndoManager.new()
	undo_mgr.configure(UndoManager.MODE_PASS_AND_PLAY)
	assert_true(_play_recorded(board, undo_mgr, 0, 0), "Move should succeed.")
	assert_eq(undo_mgr.get_history_size(), 1, "History should contain 1 snapshot.")

	undo_mgr.clear()
	assert_eq(undo_mgr.get_history_size(), 0, "clear() must empty history.")

	assert_true(_play_recorded(board, undo_mgr, 0, 1), "Move should succeed.")
	assert_eq(undo_mgr.get_history_size(), 1, "History should contain 1 snapshot before reconfigure.")

	undo_mgr.configure(UndoManager.MODE_VS_AI, UndoManager.DIFFICULTY_EASY, UltimateBoard.PLAYER_X)
	assert_eq(undo_mgr.get_history_size(), 0, "configure() must clear previous match history.")
