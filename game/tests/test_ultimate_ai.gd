extends "res://tests/test_base.gd"

## Unit tests for UltimateAI difficulty tiers, tactical correctness,
## determinism, non-mutation, Free-Move trap avoidance, and performance budgets.

const ALL_DIFFICULTIES: Array[String] = ["easy", "medium", "hard", "expert"]


func _make_empty_board_dict(
	current_player: int = UltimateBoard.PLAYER_X,
	target_board: int = UltimateBoard.FREE_MOVE
) -> Dictionary:
	var cells: Array[int] = []
	cells.resize(UltimateBoard.TOTAL_CELLS)
	cells.fill(UltimateBoard.EMPTY)
	var states: Array[int] = []
	states.resize(UltimateBoard.SUB_BOARD_COUNT)
	states.fill(UltimateBoard.OPEN)
	return {
		"cells": cells,
		"sub_board_states": states,
		"current_player": current_player,
		"active_target_board": target_board,
		"match_status": int(UltimateBoard.MatchStatus.IN_PROGRESS),
		"winning_macro_line": [],
		"move_count": 0,
		"last_move": {"sub_board": UltimateBoard.UNSET_INDEX, "cell": UltimateBoard.UNSET_INDEX},
	}


func _fill_won_sub_board(cells: Array[int], states: Array[int], sb: int, player: int) -> int:
	var base: int = sb * UltimateBoard.CELLS_PER_SUB_BOARD
	cells[base + 0] = player
	cells[base + 1] = player
	cells[base + 2] = player
	states[sb] = UltimateBoard.WON_X if player == UltimateBoard.PLAYER_X else UltimateBoard.WON_O
	return 3


func _fill_drawn_sub_board(cells: Array[int], states: Array[int], sb: int) -> int:
	var pattern: Array[int] = [
		UltimateBoard.PLAYER_X, UltimateBoard.PLAYER_O, UltimateBoard.PLAYER_X,
		UltimateBoard.PLAYER_X, UltimateBoard.PLAYER_O, UltimateBoard.PLAYER_O,
		UltimateBoard.PLAYER_O, UltimateBoard.PLAYER_X, UltimateBoard.PLAYER_X,
	]
	var base: int = sb * UltimateBoard.CELLS_PER_SUB_BOARD
	for c: int in range(UltimateBoard.CELLS_PER_SUB_BOARD):
		cells[base + c] = pattern[c]
	states[sb] = UltimateBoard.DRAW
	return 9


func _build_board_from_dict(data: Dictionary) -> UltimateBoard:
	var cells: Array = data["cells"] as Array
	var count: int = 0
	var last_sub: int = UltimateBoard.UNSET_INDEX
	var last_cell: int = UltimateBoard.UNSET_INDEX
	for i: int in range(cells.size()):
		if int(cells[i]) != UltimateBoard.EMPTY:
			count += 1
			last_sub = i / UltimateBoard.CELLS_PER_SUB_BOARD
			last_cell = i % UltimateBoard.CELLS_PER_SUB_BOARD
	data["move_count"] = count
	data["last_move"] = {"sub_board": last_sub, "cell": last_cell}

	var board: UltimateBoard = UltimateBoard.new()
	var ok: bool = board.from_dict(data)
	assert_true(ok, "Test fixture board must load cleanly via from_dict.")
	return board


func _is_move_in_legal_list(move: Dictionary, legal_moves: Array[Vector2i]) -> bool:
	if not move.has("sub_board") or not move.has("cell"):
		return false
	var sb: int = int(move["sub_board"])
	var cell: int = int(move["cell"])
	for mv: Vector2i in legal_moves:
		if mv.x == sb and mv.y == cell:
			return true
	return false


func _make_rng(seed_value: int) -> RandomNumberGenerator:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = seed_value
	return rng


func _simulate_match(
	ai_x_diff: String,
	ai_o_diff: String,
	seed_value: int
) -> int:
	var board: UltimateBoard = UltimateBoard.new()
	var ai: UltimateAI = UltimateAI.new()
	# Tight deterministic node budgets keep headless simulation fast and repeatable.
	ai.max_nodes_hard = 3000
	ai.max_time_ms_hard = 1500
	ai.max_nodes_expert = 3800
	ai.max_time_ms_expert = 1500
	var rng: RandomNumberGenerator = _make_rng(seed_value)

	while not board.is_match_over():
		var mover: int = board.current_player
		var diff: String = ai_x_diff if mover == UltimateBoard.PLAYER_X else ai_o_diff
		var move: Dictionary = ai.choose_move(board, mover, diff, rng)
		var ok: bool = board.make_move(int(move["sub_board"]), int(move["cell"]))
		if not ok:
			return -1

	return board.get_winner()


func test_script_exists_and_invalid_inputs() -> void:
	assert_file_exists("res://scripts/ultimate_ai.gd", "UltimateAI script must exist.")

	var ai: UltimateAI = UltimateAI.new()
	var null_move: Dictionary = ai.choose_move(null, UltimateBoard.PLAYER_X, "medium", _make_rng(1))
	assert_eq(int(null_move["sub_board"]), -1, "Null board must return sub_board -1.")
	assert_eq(int(null_move["cell"]), -1, "Null board must return cell -1.")

	var board: UltimateBoard = UltimateBoard.new()
	var bad_mark: Dictionary = ai.choose_move(board, UltimateBoard.EMPTY, "medium", _make_rng(2))
	assert_eq(int(bad_mark["sub_board"]), -1, "Invalid ai_mark must return sub_board -1.")
	assert_eq(int(bad_mark["cell"]), -1, "Invalid ai_mark must return cell -1.")

	# Case-insensitive normalization and unknown difficulty fallback.
	var legal: Array[Vector2i] = board.get_legal_moves()
	var upper_move: Dictionary = ai.choose_move(board, UltimateBoard.PLAYER_X, "  EXPERT ", _make_rng(3))
	assert_true(_is_move_in_legal_list(upper_move, legal), "Case-insensitive difficulty must return a legal move.")

	var fallback_move: Dictionary = ai.choose_move(board, UltimateBoard.PLAYER_X, "grandmaster", _make_rng(4))
	assert_true(_is_move_in_legal_list(fallback_move, legal), "Unknown difficulty fallback must return a legal move.")

	# Default null RNG should also return a legal move cleanly.
	var default_rng_move: Dictionary = ai.choose_move(board, UltimateBoard.PLAYER_X, "easy", null)
	assert_true(_is_move_in_legal_list(default_rng_move, legal), "Null RNG must return a legal move.")


func test_legality_across_all_tiers_and_board_states() -> void:
	var ai: UltimateAI = UltimateAI.new()
	var rng: RandomNumberGenerator = _make_rng(42)

	# 1. Opening Free Move (81 legal moves)
	var opening: UltimateBoard = UltimateBoard.new()
	var opening_legal: Array[Vector2i] = opening.get_legal_moves()
	for diff: String in ALL_DIFFICULTIES:
		var mv: Dictionary = ai.choose_move(opening, UltimateBoard.PLAYER_X, diff, rng)
		assert_true(_is_move_in_legal_list(mv, opening_legal), "Opening move must be legal for '%s'." % diff)

	# 2. Forced sub-board routing
	var forced: UltimateBoard = UltimateBoard.new()
	assert_true(forced.make_move(4, 2), "Setup move (4, 2) must succeed.")
	var forced_legal: Array[Vector2i] = forced.get_legal_moves()
	for diff: String in ALL_DIFFICULTIES:
		var mv: Dictionary = ai.choose_move(forced, UltimateBoard.PLAYER_O, diff, rng)
		assert_true(_is_move_in_legal_list(mv, forced_legal), "Forced move must be legal for '%s'." % diff)
		assert_eq(int(mv["sub_board"]), 2, "Forced move must stay in sub-board 2 for '%s'." % diff)

	# 3. Free Move fallback after routing to a closed sub-board
	var data: Dictionary = _make_empty_board_dict(UltimateBoard.PLAYER_O, UltimateBoard.FREE_MOVE)
	var cells: Array = data["cells"] as Array
	var states: Array = data["sub_board_states"] as Array
	_fill_drawn_sub_board(cells, states, 0)
	_fill_won_sub_board(cells, states, 4, UltimateBoard.PLAYER_X)
	var fallback_board: UltimateBoard = _build_board_from_dict(data)
	var fallback_legal: Array[Vector2i] = fallback_board.get_legal_moves()
	for diff: String in ALL_DIFFICULTIES:
		var mv: Dictionary = ai.choose_move(fallback_board, UltimateBoard.PLAYER_O, diff, rng)
		assert_true(_is_move_in_legal_list(mv, fallback_legal), "Free Move fallback must be legal for '%s'." % diff)
		var sb: int = int(mv["sub_board"])
		assert_ne(sb, 0, "AI must not play in drawn sub-board 0 for '%s'." % diff)
		assert_ne(sb, 4, "AI must not play in won sub-board 4 for '%s'." % diff)

	# 4. Terminal boards: WON_X, WON_O, DRAW
	var won_x_data: Dictionary = _make_empty_board_dict(UltimateBoard.PLAYER_X, UltimateBoard.FREE_MOVE)
	var wx_cells: Array = won_x_data["cells"] as Array
	var wx_states: Array = won_x_data["sub_board_states"] as Array
	_fill_won_sub_board(wx_cells, wx_states, 0, UltimateBoard.PLAYER_X)
	_fill_won_sub_board(wx_cells, wx_states, 1, UltimateBoard.PLAYER_X)
	_fill_won_sub_board(wx_cells, wx_states, 2, UltimateBoard.PLAYER_X)
	won_x_data["match_status"] = int(UltimateBoard.MatchStatus.MATCH_WON_X)
	won_x_data["winning_macro_line"] = [0, 1, 2]
	var won_x_board: UltimateBoard = _build_board_from_dict(won_x_data)

	var won_o_data: Dictionary = _make_empty_board_dict(UltimateBoard.PLAYER_O, UltimateBoard.FREE_MOVE)
	var wo_cells: Array = won_o_data["cells"] as Array
	var wo_states: Array = won_o_data["sub_board_states"] as Array
	_fill_won_sub_board(wo_cells, wo_states, 3, UltimateBoard.PLAYER_O)
	_fill_won_sub_board(wo_cells, wo_states, 4, UltimateBoard.PLAYER_O)
	_fill_won_sub_board(wo_cells, wo_states, 5, UltimateBoard.PLAYER_O)
	won_o_data["match_status"] = int(UltimateBoard.MatchStatus.MATCH_WON_O)
	won_o_data["winning_macro_line"] = [3, 4, 5]
	var won_o_board: UltimateBoard = _build_board_from_dict(won_o_data)

	var draw_data: Dictionary = _make_empty_board_dict(UltimateBoard.PLAYER_X, UltimateBoard.FREE_MOVE)
	var d_cells: Array = draw_data["cells"] as Array
	var d_states: Array = draw_data["sub_board_states"] as Array
	for sb: int in range(9):
		_fill_drawn_sub_board(d_cells, d_states, sb)
	draw_data["match_status"] = int(UltimateBoard.MatchStatus.MATCH_DRAW)
	var draw_board: UltimateBoard = _build_board_from_dict(draw_data)

	for diff: String in ALL_DIFFICULTIES:
		var mv_x: Dictionary = ai.choose_move(won_x_board, UltimateBoard.PLAYER_X, diff, rng)
		var mv_o: Dictionary = ai.choose_move(won_o_board, UltimateBoard.PLAYER_O, diff, rng)
		var mv_d: Dictionary = ai.choose_move(draw_board, UltimateBoard.PLAYER_X, diff, rng)
		assert_eq(int(mv_x["sub_board"]), -1, "MATCH_WON_X must return -1 for '%s'." % diff)
		assert_eq(int(mv_x["cell"]), -1, "MATCH_WON_X cell must return -1 for '%s'." % diff)
		assert_eq(int(mv_o["sub_board"]), -1, "MATCH_WON_O must return -1 for '%s'." % diff)
		assert_eq(int(mv_o["cell"]), -1, "MATCH_WON_O cell must return -1 for '%s'." % diff)
		assert_eq(int(mv_d["sub_board"]), -1, "MATCH_DRAW must return -1 for '%s'." % diff)
		assert_eq(int(mv_d["cell"]), -1, "MATCH_DRAW cell must return -1 for '%s'." % diff)


func test_choose_move_does_not_mutate_board() -> void:
	var board: UltimateBoard = UltimateBoard.new()
	assert_true(board.make_move(4, 0), "Move (4, 0) must succeed.")
	assert_true(board.make_move(0, 4), "Move (0, 4) must succeed.")
	assert_true(board.make_move(4, 8), "Move (4, 8) must succeed.")
	assert_true(board.make_move(8, 4), "Move (8, 4) must succeed.")

	var snapshot_before: Dictionary = board.to_dict()
	var ai: UltimateAI = UltimateAI.new()
	for diff: String in ALL_DIFFICULTIES:
		var mv: Dictionary = ai.choose_move(board, board.current_player, diff, _make_rng(77))
		assert_true(_is_move_in_legal_list(mv, board.get_legal_moves()), "Returned move must be legal for '%s'." % diff)
		assert_eq(board.to_dict(), snapshot_before, "choose_move('%s') must not mutate caller board." % diff)


func test_deterministic_seeded_replay_across_all_tiers() -> void:
	for diff: String in ALL_DIFFICULTIES:
		var ai_a: UltimateAI = UltimateAI.new()
		var ai_b: UltimateAI = UltimateAI.new()
		# Use deterministic node cap so wall-clock jitter cannot affect replay.
		ai_a.max_time_ms_hard = 5000
		ai_a.max_time_ms_expert = 5000
		ai_b.max_time_ms_hard = 5000
		ai_b.max_time_ms_expert = 5000

		var board_a: UltimateBoard = UltimateBoard.new()
		var board_b: UltimateBoard = UltimateBoard.new()
		var rng_a: RandomNumberGenerator = _make_rng(12345)
		var rng_b: RandomNumberGenerator = _make_rng(12345)

		for turn: int in range(6):
			var mv_a: Dictionary = ai_a.choose_move(board_a, board_a.current_player, diff, rng_a)
			var mv_b: Dictionary = ai_b.choose_move(board_b, board_b.current_player, diff, rng_b)
			assert_eq(mv_a, mv_b, "Seed 12345 must replay identically on turn %d for '%s'." % [turn, diff])
			assert_true(board_a.make_move(int(mv_a["sub_board"]), int(mv_a["cell"])), "Move A must succeed.")
			assert_true(board_b.make_move(int(mv_b["sub_board"]), int(mv_b["cell"])), "Move B must succeed.")


func test_hard_and_expert_take_immediate_macro_win() -> void:
	# X owns sub-boards 0 and 1, needs cell 2 in sub-board 2 to win macro row (0, 1, 2).
	var data: Dictionary = _make_empty_board_dict(UltimateBoard.PLAYER_X, 2)
	var cells: Array = data["cells"] as Array
	var states: Array = data["sub_board_states"] as Array
	_fill_won_sub_board(cells, states, 0, UltimateBoard.PLAYER_X)
	_fill_won_sub_board(cells, states, 1, UltimateBoard.PLAYER_X)
	var b2: int = 2 * 9
	cells[b2 + 0] = UltimateBoard.PLAYER_X
	cells[b2 + 1] = UltimateBoard.PLAYER_X
	var board: UltimateBoard = _build_board_from_dict(data)

	var ai: UltimateAI = UltimateAI.new()
	for diff: String in ["hard", "expert"]:
		var mv: Dictionary = ai.choose_move(board, UltimateBoard.PLAYER_X, diff, _make_rng(99))
		assert_eq(int(mv["sub_board"]), 2, "'%s' must play in sub-board 2 for immediate macro win." % diff)
		assert_eq(int(mv["cell"]), 2, "'%s' must pick winning cell 2." % diff)

	# Also verify Free Move immediate macro win detection.
	data["active_target_board"] = UltimateBoard.FREE_MOVE
	var free_board: UltimateBoard = _build_board_from_dict(data)
	for diff: String in ["medium", "hard", "expert"]:
		var mv: Dictionary = ai.choose_move(free_board, UltimateBoard.PLAYER_X, diff, _make_rng(100))
		assert_eq(int(mv["sub_board"]), 2, "'%s' must spot Free Move macro win in sub-board 2." % diff)
		assert_eq(int(mv["cell"]), 2, "'%s' must pick Free Move macro winning cell 2." % diff)


func test_hard_and_expert_block_direct_macro_threat() -> void:
	# O owns sub-boards 0 and 1, threatens sub-board 2 via cells (0, 1) -> needs cell 2.
	# Close sub-boards 3..8 without giving X a macro 3-in-a-row so any move other than
	# (2, 2) gifts O a Free Move and an immediate ply-2 macro win in sub-board 2.
	var data: Dictionary = _make_empty_board_dict(UltimateBoard.PLAYER_X, 2)
	var cells: Array = data["cells"] as Array
	var states: Array = data["sub_board_states"] as Array
	_fill_won_sub_board(cells, states, 0, UltimateBoard.PLAYER_O)
	_fill_won_sub_board(cells, states, 1, UltimateBoard.PLAYER_O)
	_fill_won_sub_board(cells, states, 3, UltimateBoard.PLAYER_X)
	_fill_won_sub_board(cells, states, 4, UltimateBoard.PLAYER_X)
	_fill_drawn_sub_board(cells, states, 5)
	_fill_drawn_sub_board(cells, states, 6)
	_fill_won_sub_board(cells, states, 7, UltimateBoard.PLAYER_X)
	_fill_drawn_sub_board(cells, states, 8)
	var b2: int = 2 * 9
	cells[b2 + 0] = UltimateBoard.PLAYER_O
	cells[b2 + 1] = UltimateBoard.PLAYER_O
	var board: UltimateBoard = _build_board_from_dict(data)

	var ai: UltimateAI = UltimateAI.new()
	for diff: String in ["medium", "hard", "expert"]:
		var mv: Dictionary = ai.choose_move(board, UltimateBoard.PLAYER_X, diff, _make_rng(202))
		assert_eq(int(mv["sub_board"]), 2, "'%s' must play in sub-board 2." % diff)
		assert_eq(int(mv["cell"]), 2, "'%s' must block O's macro winning cell 2." % diff)


func test_hard_and_expert_avoid_routing_to_fatal_macro_loss() -> void:
	# O owns sub-boards 0 and 1, and threatens sub-board 2 with O at (2,0) and (2,1).
	# X is forced into sub-board 4. Playing cell 2 routes O directly to sub-board 2 for an instant macro win.
	var data: Dictionary = _make_empty_board_dict(UltimateBoard.PLAYER_X, 4)
	var cells: Array = data["cells"] as Array
	var states: Array = data["sub_board_states"] as Array
	_fill_won_sub_board(cells, states, 0, UltimateBoard.PLAYER_O)
	_fill_won_sub_board(cells, states, 1, UltimateBoard.PLAYER_O)
	var b2: int = 2 * 9
	cells[b2 + 0] = UltimateBoard.PLAYER_O
	cells[b2 + 1] = UltimateBoard.PLAYER_O
	var board: UltimateBoard = _build_board_from_dict(data)

	var ai: UltimateAI = UltimateAI.new()
	for diff: String in ["medium", "hard", "expert"]:
		var mv: Dictionary = ai.choose_move(board, UltimateBoard.PLAYER_X, diff, _make_rng(303))
		assert_eq(int(mv["sub_board"]), 4, "'%s' must move in forced sub-board 4." % diff)
		assert_ne(int(mv["cell"]), 2, "'%s' must not route O into fatal macro win board 2." % diff)


func test_expert_avoids_free_move_trap() -> void:
	# O owns sub-boards 0 and 1 and threatens sub-board 2 with O at (2,0) and (2,1).
	# X is forced into sub-board 4. Cell 0 routes to closed board 0 (Free Move -> O wins via (2,2)).
	# Cell 1 routes to closed board 1 (Free Move -> O wins via (2,2)).
	# Cell 2 routes directly to fatal board 2 (O wins via (2,2)).
	# Safe moves are cells 3..8 which route O to open non-fatal boards.
	var data: Dictionary = _make_empty_board_dict(UltimateBoard.PLAYER_X, 4)
	var cells: Array = data["cells"] as Array
	var states: Array = data["sub_board_states"] as Array
	_fill_won_sub_board(cells, states, 0, UltimateBoard.PLAYER_O)
	_fill_won_sub_board(cells, states, 1, UltimateBoard.PLAYER_O)
	var b2: int = 2 * 9
	cells[b2 + 0] = UltimateBoard.PLAYER_O
	cells[b2 + 1] = UltimateBoard.PLAYER_O
	var board: UltimateBoard = _build_board_from_dict(data)

	var ai: UltimateAI = UltimateAI.new()
	var mv: Dictionary = ai.choose_move(board, UltimateBoard.PLAYER_X, "expert", _make_rng(404))
	var chosen_cell: int = int(mv["cell"])
	assert_eq(int(mv["sub_board"]), 4, "Expert must play in forced sub-board 4.")
	assert_ne(chosen_cell, 0, "Expert must avoid gifting Free Move via closed board 0.")
	assert_ne(chosen_cell, 1, "Expert must avoid gifting Free Move via closed board 1.")
	assert_ne(chosen_cell, 2, "Expert must avoid routing directly to fatal board 2.")

	# Also test self-routing close trap: X can win sub-board 4 by playing (4,4),
	# which closes board 4 and routes to board 4 -> Free Move -> O wins via (2,2)!
	var self_trap_data: Dictionary = _make_empty_board_dict(UltimateBoard.PLAYER_X, 4)
	var st_cells: Array = self_trap_data["cells"] as Array
	var st_states: Array = self_trap_data["sub_board_states"] as Array
	_fill_won_sub_board(st_cells, st_states, 0, UltimateBoard.PLAYER_O)
	_fill_won_sub_board(st_cells, st_states, 1, UltimateBoard.PLAYER_O)
	st_cells[b2 + 0] = UltimateBoard.PLAYER_O
	st_cells[b2 + 1] = UltimateBoard.PLAYER_O
	var b4: int = 4 * 9
	st_cells[b4 + 3] = UltimateBoard.PLAYER_X
	st_cells[b4 + 5] = UltimateBoard.PLAYER_X
	var self_trap_board: UltimateBoard = _build_board_from_dict(self_trap_data)

	var st_mv: Dictionary = ai.choose_move(self_trap_board, UltimateBoard.PLAYER_X, "expert", _make_rng(405))
	assert_eq(int(st_mv["sub_board"]), 4, "Expert must play in forced sub-board 4.")
	assert_ne(int(st_mv["cell"]), 4, "Expert must avoid self-routing local win (4,4) that gifts a fatal Free Move.")


func test_expert_bounded_execution_time_and_budget_fallback() -> void:
	var board: UltimateBoard = UltimateBoard.new()
	var ai: UltimateAI = UltimateAI.new()
	var start_ms: int = Time.get_ticks_msec()
	var mv: Dictionary = ai.choose_move(board, UltimateBoard.PLAYER_X, "expert", _make_rng(505))
	var elapsed_ms: int = Time.get_ticks_msec() - start_ms

	assert_true(_is_move_in_legal_list(mv, board.get_legal_moves()), "Expert opening move must be legal.")
	assert_lt(float(elapsed_ms), 1000.0, "Expert open 81-move Free Move search must stay bounded (got %d ms)." % elapsed_ms)

	# Forced-board search should stay well under mobile/Web interactive latency budget.
	var forced: UltimateBoard = UltimateBoard.new()
	assert_true(forced.make_move(4, 2), "Setup move (4, 2) must succeed.")
	var f_start_ms: int = Time.get_ticks_msec()
	var f_mv: Dictionary = ai.choose_move(forced, UltimateBoard.PLAYER_O, "expert", _make_rng(506))
	var f_elapsed_ms: int = Time.get_ticks_msec() - f_start_ms
	assert_true(_is_move_in_legal_list(f_mv, forced.get_legal_moves()), "Expert forced move must be legal.")
	assert_lt(float(f_elapsed_ms), 1000.0, "Expert forced-board search must stay bounded (got %d ms)." % f_elapsed_ms)

	# Verify safe fallback when node/time budget is extremely tight.
	ai.max_nodes_expert = 1
	ai.max_time_ms_expert = 1
	var tight_mv: Dictionary = ai.choose_move(forced, UltimateBoard.PLAYER_O, "expert", _make_rng(507))
	assert_true(_is_move_in_legal_list(tight_mv, forced.get_legal_moves()), "Tiny budget fallback must still return a legal move.")


func test_tier_strength_progression_vs_easy() -> void:
	# 6 alternating-side games each: Hard vs Easy and Expert vs Easy.
	var hard_wins: int = 0
	var hard_losses: int = 0
	for i: int in range(6):
		var hard_is_x: bool = (i % 2 == 0)
		var winner: int = _simulate_match(
			"hard" if hard_is_x else "easy",
			"easy" if hard_is_x else "hard",
			700 + i
		)
		var hard_mark: int = UltimateBoard.PLAYER_X if hard_is_x else UltimateBoard.PLAYER_O
		var easy_mark: int = UltimateBoard.opponent_of(hard_mark)
		if winner == hard_mark:
			hard_wins += 1
		elif winner == easy_mark:
			hard_losses += 1
		assert_ne(winner, -1, "Simulated Hard vs Easy match %d must make only legal moves." % i)

	var expert_wins: int = 0
	var expert_losses: int = 0
	for i: int in range(6):
		var expert_is_x: bool = (i % 2 == 0)
		var winner: int = _simulate_match(
			"expert" if expert_is_x else "easy",
			"easy" if expert_is_x else "expert",
			800 + i
		)
		var expert_mark: int = UltimateBoard.PLAYER_X if expert_is_x else UltimateBoard.PLAYER_O
		var easy_mark: int = UltimateBoard.opponent_of(expert_mark)
		if winner == expert_mark:
			expert_wins += 1
		elif winner == easy_mark:
			expert_losses += 1
		assert_ne(winner, -1, "Simulated Expert vs Easy match %d must make only legal moves." % i)

	assert_gt(float(hard_wins), float(hard_losses), "Hard must outperform Easy (W:%d L:%d)." % [hard_wins, hard_losses])
	assert_gte(float(hard_wins), 4.0, "Hard should win at least 4 of 6 games vs Easy (W:%d L:%d)." % [hard_wins, hard_losses])
	assert_gt(float(expert_wins), float(expert_losses), "Expert must outperform Easy (W:%d L:%d)." % [expert_wins, expert_losses])
	assert_gte(float(expert_wins), 5.0, "Expert should win at least 5 of 6 games vs Easy (W:%d L:%d)." % [expert_wins, expert_losses])
