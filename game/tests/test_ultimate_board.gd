extends "res://tests/test_base.gd"

## Unit tests for UltimateBoard pure-GDScript rules engine and serialization.

func _build_dict_with_sub_boards(
	states: Array[int],
	player: int = UltimateBoard.PLAYER_X,
	target_board: int = UltimateBoard.FREE_MOVE
) -> Dictionary:
	var cells: Array[int] = []
	cells.resize(UltimateBoard.TOTAL_CELLS)
	cells.fill(UltimateBoard.EMPTY)
	var move_total: int = 0
	var last_sub: int = UltimateBoard.UNSET_INDEX
	var last_cell: int = UltimateBoard.UNSET_INDEX

	for sb: int in range(UltimateBoard.SUB_BOARD_COUNT):
		var base: int = sb * UltimateBoard.CELLS_PER_SUB_BOARD
		var st: int = states[sb]
		if st == UltimateBoard.WON_X:
			cells[base + 0] = UltimateBoard.PLAYER_X
			cells[base + 1] = UltimateBoard.PLAYER_X
			cells[base + 2] = UltimateBoard.PLAYER_X
			move_total += 3
			last_sub = sb
			last_cell = 2
		elif st == UltimateBoard.WON_O:
			cells[base + 0] = UltimateBoard.PLAYER_O
			cells[base + 1] = UltimateBoard.PLAYER_O
			cells[base + 2] = UltimateBoard.PLAYER_O
			move_total += 3
			last_sub = sb
			last_cell = 2
		elif st == UltimateBoard.DRAW:
			# X O X / X O O / O X X (no 3-in-a-row)
			var pattern: Array[int] = [
				UltimateBoard.PLAYER_X, UltimateBoard.PLAYER_O, UltimateBoard.PLAYER_X,
				UltimateBoard.PLAYER_X, UltimateBoard.PLAYER_O, UltimateBoard.PLAYER_O,
				UltimateBoard.PLAYER_O, UltimateBoard.PLAYER_X, UltimateBoard.PLAYER_X,
			]
			for c: int in range(UltimateBoard.CELLS_PER_SUB_BOARD):
				cells[base + c] = pattern[c]
			move_total += 9
			last_sub = sb
			last_cell = 8

	return {
		"cells": cells,
		"sub_board_states": states.duplicate(),
		"current_player": player,
		"active_target_board": target_board,
		"match_status": int(UltimateBoard.MatchStatus.IN_PROGRESS),
		"winning_macro_line": [],
		"move_count": move_total,
		"last_move": {"sub_board": last_sub, "cell": last_cell},
	}


func test_opening_state() -> void:
	var board: UltimateBoard = UltimateBoard.new()
	assert_eq(board.current_player, UltimateBoard.PLAYER_X, "X must move first.")
	assert_eq(board.active_target_board, UltimateBoard.FREE_MOVE, "Opening move must be a Free Move (-1).")
	assert_eq(board.match_status, UltimateBoard.MatchStatus.IN_PROGRESS, "Match must start IN_PROGRESS.")
	assert_false(board.is_match_over(), "Opening board must not be finished.")
	assert_eq(board.get_winner(), UltimateBoard.EMPTY, "Opening board has no winner.")
	assert_eq(board.winning_macro_line.size(), 0, "Winning macro line must start empty.")
	assert_eq(board.move_count, 0, "Move count must start at 0.")
	assert_eq(int(board.last_move["sub_board"]), -1, "Initial last_move.sub_board must be -1.")
	assert_eq(int(board.last_move["cell"]), -1, "Initial last_move.cell must be -1.")
	assert_eq(board.cells.size(), 81, "Board must contain 81 micro cells.")
	assert_eq(board.sub_board_states.size(), 9, "Board must contain 9 sub-boards.")

	for i: int in range(81):
		assert_eq(board.cells[i], UltimateBoard.EMPTY, "Cell %d must start EMPTY." % i)
	for sb: int in range(9):
		assert_eq(board.sub_board_states[sb], UltimateBoard.OPEN, "Sub-board %d must start OPEN." % sb)

	var legal: Array[Vector2i] = board.get_legal_moves()
	assert_eq(legal.size(), 81, "Opening Free Move must expose 81 legal moves.")


func test_forced_sub_board_routing_and_illegal_move_rejection() -> void:
	var board: UltimateBoard = UltimateBoard.new()
	assert_true(board.make_move(4, 2), "Opening move (4, 2) should succeed.")
	assert_eq(board.get_cell(4, 2), UltimateBoard.PLAYER_X, "Cell (4, 2) should hold X.")
	assert_eq(board.current_player, UltimateBoard.PLAYER_O, "Turn should switch to O.")
	assert_eq(board.active_target_board, 2, "Move in local cell 2 must route to sub-board 2.")
	assert_eq(board.move_count, 1, "Move count should increment to 1.")
	assert_eq(int(board.last_move["sub_board"]), 4, "last_move.sub_board should be 4.")
	assert_eq(int(board.last_move["cell"]), 2, "last_move.cell should be 2.")

	var legal: Array[Vector2i] = board.get_legal_moves()
	assert_eq(legal.size(), 9, "Forced open sub-board must expose 9 legal moves.")
	for mv: Vector2i in legal:
		assert_eq(mv.x, 2, "Every legal move must lie in forced sub-board 2.")

	assert_false(board.is_valid_move(4, 0), "Out-of-target sub-board must be rejected.")
	assert_false(board.make_move(4, 0), "Illegal out-of-target move must return false.")
	assert_eq(board.move_count, 1, "Illegal move must not increment move_count.")
	assert_eq(board.current_player, UltimateBoard.PLAYER_O, "Illegal move must not toggle player.")

	assert_false(board.is_valid_move(-1, 0), "Negative sub-board index must be rejected.")
	assert_false(board.is_valid_move(9, 0), "Sub-board index >= 9 must be rejected.")
	assert_false(board.is_valid_move(2, -1), "Negative cell index must be rejected.")
	assert_false(board.is_valid_move(2, 9), "Cell index >= 9 must be rejected.")

	assert_true(board.make_move(2, 5), "Legal forced move (2, 5) should succeed.")
	assert_eq(board.get_cell(2, 5), UltimateBoard.PLAYER_O, "Cell (2, 5) should hold O.")
	assert_eq(board.active_target_board, 5, "Move in local cell 5 must route to sub-board 5.")
	assert_eq(board.current_player, UltimateBoard.PLAYER_X, "Turn should switch back to X.")

	# Verify occupied cell rejection when routed back to sub-board 4.
	assert_true(board.make_move(5, 4), "Move (5, 4) should route to sub-board 4.")
	assert_false(board.is_valid_move(4, 2), "Occupied cell (4, 2) must be rejected.")
	assert_false(board.make_move(4, 2), "make_move on occupied cell must fail.")
	assert_eq(board.move_count, 3, "Failed occupied-cell move must not mutate move_count.")


func test_micro_sub_board_capture_horizontal_vertical_diagonal_and_closed_rejection() -> void:
	# Test all 8 winning lines via real make_move calls on sub-board 0.
	var lines: Array[Vector3i] = UltimateBoard.WINNING_LINES
	for line_idx: int in range(lines.size()):
		var line: Vector3i = lines[line_idx]
		var target_player: int = UltimateBoard.PLAYER_X if (line_idx % 2 == 0) else UltimateBoard.PLAYER_O
		var expected_state: int = UltimateBoard.WON_X if target_player == UltimateBoard.PLAYER_X else UltimateBoard.WON_O

		var board: UltimateBoard = UltimateBoard.new()
		var data: Dictionary = _build_dict_with_sub_boards(
			[0, 0, 0, 0, 0, 0, 0, 0, 0],
			target_player,
			0
		)
		var cells: Array = data["cells"] as Array
		cells[line.x] = target_player
		cells[line.y] = target_player
		data["move_count"] = 2
		data["last_move"] = {"sub_board": 1, "cell": 0}
		assert_true(board.from_dict(data), "Setup for winning line %d must load." % line_idx)

		assert_true(board.make_move(0, line.z), "Completing line %s should succeed." % str(line))
		assert_eq(board.sub_board_states[0], expected_state, "Sub-board 0 must transition to %d for line %s." % [expected_state, str(line)])

		# Closed sub-board must reject moves to remaining empty cells.
		for c: int in range(9):
			assert_false(board.is_valid_move(0, c), "Closed sub-board 0 must reject cell %d." % c)
		for mv: Vector2i in board.get_legal_moves():
			assert_ne(mv.x, 0, "Legal moves must never include closed sub-board 0.")


func test_micro_sub_board_draw_closure_and_free_move() -> void:
	# Fill sub-board 0 with:
	# X O X
	# X O O
	# O X _  (final move (0, 8) by X draws sub-board 0)
	var board: UltimateBoard = UltimateBoard.new()
	var data: Dictionary = _build_dict_with_sub_boards(
		[0, 0, 0, 0, 0, 0, 0, 0, 0],
		UltimateBoard.PLAYER_X,
		0
	)
	var cells: Array = data["cells"] as Array
	cells[0] = UltimateBoard.PLAYER_X
	cells[1] = UltimateBoard.PLAYER_O
	cells[2] = UltimateBoard.PLAYER_X
	cells[3] = UltimateBoard.PLAYER_X
	cells[4] = UltimateBoard.PLAYER_O
	cells[5] = UltimateBoard.PLAYER_O
	cells[6] = UltimateBoard.PLAYER_O
	cells[7] = UltimateBoard.PLAYER_X
	data["move_count"] = 8
	data["last_move"] = {"sub_board": 4, "cell": 0}
	assert_true(board.from_dict(data), "Setup for sub-board draw must load.")

	assert_true(board.make_move(0, 8), "Final move (0, 8) should succeed.")
	assert_eq(board.sub_board_states[0], UltimateBoard.DRAW, "Full sub-board without 3-in-a-row must be DRAW.")
	assert_eq(board.active_target_board, 8, "Local cell 8 should route to open sub-board 8.")

	# Routing back to drawn sub-board 0 must grant Free Move.
	assert_true(board.make_move(8, 0), "Move (8, 0) routing to drawn sub-board 0 should succeed.")
	assert_eq(board.active_target_board, UltimateBoard.FREE_MOVE, "Routing to DRAW sub-board must trigger Free Move.")
	for mv: Vector2i in board.get_legal_moves():
		assert_ne(mv.x, 0, "DRAW sub-board 0 must not appear in legal moves.")
	assert_eq(board.get_legal_moves().size(), 71, "Expected 8 open sub-boards (72 cells minus 1 played in sub-board 8).")


func test_free_move_fallback_closed_targets_and_self_routing() -> void:
	# Already WON_X, WON_O, and DRAW routing must all trigger Free Move.
	var states: Array[int] = [
		UltimateBoard.WON_X,
		UltimateBoard.WON_O,
		UltimateBoard.DRAW,
		UltimateBoard.OPEN,
		UltimateBoard.OPEN,
		UltimateBoard.OPEN,
		UltimateBoard.OPEN,
		UltimateBoard.OPEN,
		UltimateBoard.OPEN,
	]
	for closed_idx: int in [0, 1, 2]:
		var board: UltimateBoard = UltimateBoard.new()
		var data: Dictionary = _build_dict_with_sub_boards(states, UltimateBoard.PLAYER_X, 4)
		assert_true(board.from_dict(data), "Setup should load for closed target %d." % closed_idx)
		assert_true(board.make_move(4, closed_idx), "Move routing to closed sub-board %d should succeed." % closed_idx)
		assert_eq(board.active_target_board, UltimateBoard.FREE_MOVE, "Routing to closed sub-board %d must yield Free Move." % closed_idx)

	# Self-routing capture: winning sub-board 4 via cell 4 must trigger Free Move.
	var capture_board: UltimateBoard = UltimateBoard.new()
	var cap_data: Dictionary = _build_dict_with_sub_boards(
		[0, 0, 0, 0, 0, 0, 0, 0, 0],
		UltimateBoard.PLAYER_X,
		4
	)
	var cap_cells: Array = cap_data["cells"] as Array
	cap_cells[UltimateBoard.cell_flat_index(4, 0)] = UltimateBoard.PLAYER_X
	cap_cells[UltimateBoard.cell_flat_index(4, 8)] = UltimateBoard.PLAYER_X
	cap_data["move_count"] = 2
	cap_data["last_move"] = {"sub_board": 1, "cell": 4}
	assert_true(capture_board.from_dict(cap_data), "Self-routing capture setup must load.")
	assert_true(capture_board.make_move(4, 4), "Winning sub-board 4 at local cell 4 must succeed.")
	assert_eq(capture_board.sub_board_states[4], UltimateBoard.WON_X, "Sub-board 4 must be WON_X.")
	assert_eq(capture_board.active_target_board, UltimateBoard.FREE_MOVE, "Self-routing to just-captured sub-board must trigger Free Move.")

	# Self-routing draw: drawing sub-board 0 via cell 0 must trigger Free Move.
	var draw_board: UltimateBoard = UltimateBoard.new()
	var draw_data: Dictionary = _build_dict_with_sub_boards(
		[0, 0, 0, 0, 0, 0, 0, 0, 0],
		UltimateBoard.PLAYER_X,
		0
	)
	var draw_cells: Array = draw_data["cells"] as Array
	# _ O X / X O O / O X X -> cell 0 filled by X completes draw at local cell 0.
	draw_cells[1] = UltimateBoard.PLAYER_O
	draw_cells[2] = UltimateBoard.PLAYER_X
	draw_cells[3] = UltimateBoard.PLAYER_X
	draw_cells[4] = UltimateBoard.PLAYER_O
	draw_cells[5] = UltimateBoard.PLAYER_O
	draw_cells[6] = UltimateBoard.PLAYER_O
	draw_cells[7] = UltimateBoard.PLAYER_X
	draw_cells[8] = UltimateBoard.PLAYER_X
	draw_data["move_count"] = 8
	draw_data["last_move"] = {"sub_board": 5, "cell": 0}
	assert_true(draw_board.from_dict(draw_data), "Self-routing draw setup must load.")
	assert_true(draw_board.make_move(0, 0), "Drawing sub-board 0 at local cell 0 must succeed.")
	assert_eq(draw_board.sub_board_states[0], UltimateBoard.DRAW, "Sub-board 0 must be DRAW.")
	assert_eq(draw_board.active_target_board, UltimateBoard.FREE_MOVE, "Self-routing to just-drawn sub-board must trigger Free Move.")


func test_strict_macro_win_x_and_o_halt_play() -> void:
	# X wins macro diagonal [0, 4, 8].
	var board_x: UltimateBoard = UltimateBoard.new()
	var states_x: Array[int] = [
		UltimateBoard.WON_X, UltimateBoard.DRAW, UltimateBoard.WON_O,
		UltimateBoard.OPEN, UltimateBoard.WON_X, UltimateBoard.OPEN,
		UltimateBoard.WON_O, UltimateBoard.OPEN, UltimateBoard.OPEN,
	]
	var data_x: Dictionary = _build_dict_with_sub_boards(states_x, UltimateBoard.PLAYER_X, 8)
	var cells_x: Array = data_x["cells"] as Array
	cells_x[UltimateBoard.cell_flat_index(8, 0)] = UltimateBoard.PLAYER_X
	cells_x[UltimateBoard.cell_flat_index(8, 1)] = UltimateBoard.PLAYER_X
	data_x["move_count"] = int(data_x["move_count"]) + 2
	assert_true(board_x.from_dict(data_x), "Macro win X setup must load.")

	assert_true(board_x.make_move(8, 2), "Winning move (8, 2) for X must succeed.")
	assert_eq(board_x.match_status, UltimateBoard.MatchStatus.MATCH_WON_X, "Match must transition to MATCH_WON_X.")
	assert_true(board_x.is_match_over(), "Won match must report match over.")
	assert_eq(board_x.get_winner(), UltimateBoard.PLAYER_X, "Winner must be PLAYER_X.")
	assert_eq(board_x.current_player, UltimateBoard.PLAYER_X, "current_player should stay on winner X.")
	assert_eq(board_x.winning_macro_line, [0, 4, 8], "Winning macro line must be [0, 4, 8].")
	assert_eq(board_x.active_target_board, UltimateBoard.FREE_MOVE, "active_target_board must reset to FREE_MOVE when match ends.")
	assert_eq(board_x.get_legal_moves().size(), 0, "No legal moves may remain after macro win.")
	assert_false(board_x.make_move(3, 0), "Subsequent moves after win must be rejected.")

	# O wins macro column [1, 4, 7].
	var board_o: UltimateBoard = UltimateBoard.new()
	var states_o: Array[int] = [
		UltimateBoard.WON_X, UltimateBoard.WON_O, UltimateBoard.DRAW,
		UltimateBoard.OPEN, UltimateBoard.WON_O, UltimateBoard.OPEN,
		UltimateBoard.WON_X, UltimateBoard.OPEN, UltimateBoard.OPEN,
	]
	var data_o: Dictionary = _build_dict_with_sub_boards(states_o, UltimateBoard.PLAYER_O, 7)
	var cells_o: Array = data_o["cells"] as Array
	cells_o[UltimateBoard.cell_flat_index(7, 3)] = UltimateBoard.PLAYER_O
	cells_o[UltimateBoard.cell_flat_index(7, 4)] = UltimateBoard.PLAYER_O
	data_o["move_count"] = int(data_o["move_count"]) + 2
	assert_true(board_o.from_dict(data_o), "Macro win O setup must load.")

	assert_true(board_o.make_move(7, 5), "Winning move (7, 5) for O must succeed.")
	assert_eq(board_o.match_status, UltimateBoard.MatchStatus.MATCH_WON_O, "Match must transition to MATCH_WON_O.")
	assert_eq(board_o.get_winner(), UltimateBoard.PLAYER_O, "Winner must be PLAYER_O.")
	assert_eq(board_o.current_player, UltimateBoard.PLAYER_O, "current_player should stay on winner O.")
	assert_eq(board_o.winning_macro_line, [1, 4, 7], "Winning macro line must be [1, 4, 7].")
	assert_eq(board_o.get_legal_moves().size(), 0, "No legal moves may remain after O win.")


func test_strict_macro_draw_five_to_four_no_tie_breaker() -> void:
	# Final macro layout:
	# X O X
	# X O O
	# O X X   -> 5 WON_X vs 4 WON_O, zero 3-in-a-row => MUST be MATCH_DRAW.
	var states: Array[int] = [
		UltimateBoard.WON_X, UltimateBoard.WON_O, UltimateBoard.WON_X,
		UltimateBoard.WON_X, UltimateBoard.WON_O, UltimateBoard.WON_O,
		UltimateBoard.WON_O, UltimateBoard.WON_X, UltimateBoard.OPEN,
	]
	var board: UltimateBoard = UltimateBoard.new()
	var data: Dictionary = _build_dict_with_sub_boards(states, UltimateBoard.PLAYER_X, 8)
	var cells: Array = data["cells"] as Array
	cells[UltimateBoard.cell_flat_index(8, 0)] = UltimateBoard.PLAYER_X
	cells[UltimateBoard.cell_flat_index(8, 1)] = UltimateBoard.PLAYER_X
	data["move_count"] = int(data["move_count"]) + 2
	assert_true(board.from_dict(data), "5-to-4 draw setup must load.")

	assert_true(board.make_move(8, 2), "Final sub-board capture (8, 2) must succeed.")
	var x_boards: int = 0
	var o_boards: int = 0
	for st: int in board.sub_board_states:
		if st == UltimateBoard.WON_X:
			x_boards += 1
		elif st == UltimateBoard.WON_O:
			o_boards += 1
	assert_eq(x_boards, 5, "X must hold 5 sub-boards.")
	assert_eq(o_boards, 4, "O must hold 4 sub-boards.")
	assert_eq(board.match_status, UltimateBoard.MatchStatus.MATCH_DRAW, "5-to-4 split without macro 3-in-a-row must be MATCH_DRAW.")
	assert_eq(board.get_winner(), UltimateBoard.EMPTY, "Macro draw must have no winner.")
	assert_eq(board.winning_macro_line.size(), 0, "Macro draw winning_macro_line must be empty.")
	assert_true(board.is_match_over(), "Macro draw must end the match.")
	assert_eq(board.get_legal_moves().size(), 0, "Macro draw must expose 0 legal moves.")
	assert_false(board.make_move(8, 3), "No moves allowed after MATCH_DRAW.")


func test_reset_restores_opening_state() -> void:
	var board: UltimateBoard = UltimateBoard.new()
	assert_true(board.make_move(0, 4), "Move 1 should succeed.")
	assert_true(board.make_move(4, 0), "Move 2 should succeed.")
	board.reset()

	assert_eq(board.current_player, UltimateBoard.PLAYER_X, "reset must restore PLAYER_X.")
	assert_eq(board.active_target_board, UltimateBoard.FREE_MOVE, "reset must restore FREE_MOVE.")
	assert_eq(board.match_status, UltimateBoard.MatchStatus.IN_PROGRESS, "reset must restore IN_PROGRESS.")
	assert_eq(board.move_count, 0, "reset must zero move_count.")
	assert_eq(int(board.last_move["sub_board"]), -1, "reset must clear last_move.sub_board.")
	assert_eq(int(board.last_move["cell"]), -1, "reset must clear last_move.cell.")
	assert_eq(board.winning_macro_line.size(), 0, "reset must clear winning_macro_line.")
	assert_eq(board.get_legal_moves().size(), 81, "reset must restore 81 legal moves.")


func test_clone_isolation() -> void:
	var original: UltimateBoard = UltimateBoard.new()
	assert_true(original.make_move(4, 4), "Move 1 should succeed.")
	assert_true(original.make_move(4, 0), "Move 2 should succeed.")
	assert_true(original.make_move(0, 4), "Move 3 should succeed.")

	var copy: UltimateBoard = original.clone()
	assert_true(copy.make_move(4, 1), "Move on clone should succeed.")
	copy.sub_board_states[0] = UltimateBoard.WON_O
	copy.winning_macro_line.append(0)
	copy.last_move["sub_board"] = 8
	copy.last_move["cell"] = 8

	assert_eq(original.move_count, 3, "Original move_count must remain unchanged.")
	assert_eq(original.current_player, UltimateBoard.PLAYER_O, "Original current_player must remain O.")
	assert_eq(original.active_target_board, 4, "Original active_target_board must remain 4.")
	assert_eq(original.get_cell(4, 1), UltimateBoard.EMPTY, "Original cell (4, 1) must stay EMPTY.")
	assert_eq(original.sub_board_states[0], UltimateBoard.OPEN, "Original sub-board 0 must stay OPEN.")
	assert_eq(original.winning_macro_line.size(), 0, "Original winning_macro_line must stay empty.")
	assert_eq(int(original.last_move["sub_board"]), 0, "Original last_move.sub_board must stay 0.")
	assert_eq(int(original.last_move["cell"]), 4, "Original last_move.cell must stay 4.")


func test_serialization_json_round_trip_and_type_coercion() -> void:
	var original: UltimateBoard = UltimateBoard.new()
	var states: Array[int] = [
		UltimateBoard.WON_X, UltimateBoard.WON_X, UltimateBoard.OPEN,
		UltimateBoard.WON_O, UltimateBoard.DRAW, UltimateBoard.OPEN,
		UltimateBoard.OPEN, UltimateBoard.OPEN, UltimateBoard.OPEN,
	]
	var setup: Dictionary = _build_dict_with_sub_boards(states, UltimateBoard.PLAYER_X, 2)
	assert_true(original.from_dict(setup), "Mid-match setup should load.")
	assert_true(original.make_move(2, 5), "Legal move should succeed.")

	var json_str: String = JSON.stringify(original.to_dict())
	var parsed_variant: Variant = JSON.parse_string(json_str)
	assert_true(parsed_variant is Dictionary, "JSON round-trip must parse as Dictionary.")

	var restored: UltimateBoard = UltimateBoard.new()
	assert_true(restored.from_dict(parsed_variant as Dictionary), "from_dict must accept JSON-parsed floats via int coercion.")
	assert_eq(restored.cells, original.cells, "Cells must match after JSON round-trip.")
	assert_eq(restored.sub_board_states, original.sub_board_states, "Sub-board states must match after JSON round-trip.")
	assert_eq(restored.current_player, original.current_player, "current_player must match.")
	assert_eq(restored.active_target_board, original.active_target_board, "active_target_board must match.")
	assert_eq(restored.match_status, original.match_status, "match_status must match.")
	assert_eq(restored.winning_macro_line, original.winning_macro_line, "winning_macro_line must match.")
	assert_eq(restored.move_count, original.move_count, "move_count must match.")
	assert_eq(restored.last_move, original.last_move, "last_move must match.")

	assert_eq(typeof(restored.current_player), TYPE_INT, "current_player must be TYPE_INT.")
	assert_eq(typeof(restored.active_target_board), TYPE_INT, "active_target_board must be TYPE_INT.")
	assert_eq(typeof(restored.move_count), TYPE_INT, "move_count must be TYPE_INT.")
	assert_eq(typeof(restored.last_move["sub_board"]), TYPE_INT, "last_move.sub_board must be TYPE_INT.")
	assert_eq(typeof(restored.last_move["cell"]), TYPE_INT, "last_move.cell must be TYPE_INT.")
	assert_eq(typeof(restored.cells[0]), TYPE_INT, "cells entries must be TYPE_INT.")
	assert_eq(typeof(restored.sub_board_states[0]), TYPE_INT, "sub_board_states entries must be TYPE_INT.")

	# Minimal payload omitting match_status, winning_macro_line, and move_count derives them cleanly.
	var minimal: Dictionary = original.to_dict()
	minimal.erase("match_status")
	minimal.erase("winning_macro_line")
	minimal.erase("move_count")
	var derived_board: UltimateBoard = UltimateBoard.new()
	assert_true(derived_board.from_dict(minimal), "Minimal payload omitting derived fields should succeed.")
	assert_eq(derived_board.move_count, original.move_count, "Derived move_count must match.")
	assert_eq(derived_board.match_status, original.match_status, "Derived match_status must match.")


func test_from_dict_malformed_input_preserves_existing_state() -> void:
	var board: UltimateBoard = UltimateBoard.new()
	assert_true(board.make_move(4, 2), "Seed move should succeed.")
	var valid_snapshot: Dictionary = board.to_dict()

	# Empty dict.
	assert_false(board.from_dict({}), "Empty dict must be rejected.")

	# Missing required key.
	var missing_key: Dictionary = valid_snapshot.duplicate(true)
	missing_key.erase("cells")
	assert_false(board.from_dict(missing_key), "Missing 'cells' must be rejected.")

	# Wrong cells length.
	var short_cells: Dictionary = valid_snapshot.duplicate(true)
	var cells_80: Array = short_cells["cells"] as Array
	cells_80.resize(80)
	assert_false(board.from_dict(short_cells), "cells length != 81 must be rejected.")

	# Wrong sub_board_states length.
	var short_states: Dictionary = valid_snapshot.duplicate(true)
	var states_8: Array = short_states["sub_board_states"] as Array
	states_8.resize(8)
	assert_false(board.from_dict(short_states), "sub_board_states length != 9 must be rejected.")

	# Out-of-range cell value.
	var bad_cell_val: Dictionary = valid_snapshot.duplicate(true)
	(bad_cell_val["cells"] as Array)[0] = 3
	assert_false(board.from_dict(bad_cell_val), "Cell value 3 must be rejected.")

	# Non-integer float and bool/string types.
	var bad_float: Dictionary = valid_snapshot.duplicate(true)
	(bad_float["cells"] as Array)[0] = 1.5
	assert_false(board.from_dict(bad_float), "Non-integer float cell value must be rejected.")

	var bad_bool: Dictionary = valid_snapshot.duplicate(true)
	bad_bool["current_player"] = true
	assert_false(board.from_dict(bad_bool), "Boolean current_player must be rejected.")

	var bad_string: Dictionary = valid_snapshot.duplicate(true)
	bad_string["active_target_board"] = "2"
	assert_false(board.from_dict(bad_string), "String active_target_board must be rejected.")

	# Out-of-range player / target / status.
	var bad_player: Dictionary = valid_snapshot.duplicate(true)
	bad_player["current_player"] = 0
	assert_false(board.from_dict(bad_player), "current_player 0 must be rejected.")

	var bad_target: Dictionary = valid_snapshot.duplicate(true)
	bad_target["active_target_board"] = 9
	assert_false(board.from_dict(bad_target), "active_target_board 9 must be rejected.")

	var bad_status: Dictionary = valid_snapshot.duplicate(true)
	bad_status["match_status"] = 99
	assert_false(board.from_dict(bad_status), "match_status 99 must be rejected.")

	# Partial unset last_move.
	var bad_last_move: Dictionary = valid_snapshot.duplicate(true)
	bad_last_move["last_move"] = {"sub_board": 2, "cell": -1}
	assert_false(board.from_dict(bad_last_move), "Partially unset last_move must be rejected.")

	# Mismatched move_count.
	var bad_count: Dictionary = valid_snapshot.duplicate(true)
	bad_count["move_count"] = 5
	assert_false(board.from_dict(bad_count), "Mismatched move_count must be rejected.")

	# active_target_board pointing to a closed sub-board while IN_PROGRESS.
	var closed_target: Dictionary = valid_snapshot.duplicate(true)
	(closed_target["sub_board_states"] as Array)[2] = UltimateBoard.WON_X
	assert_false(board.from_dict(closed_target), "active_target_board pointing to closed sub-board must be rejected.")

	# Non-won match with non-empty winning_macro_line.
	var bad_line: Dictionary = valid_snapshot.duplicate(true)
	bad_line["winning_macro_line"] = [0, 1, 2]
	assert_false(board.from_dict(bad_line), "IN_PROGRESS match with non-empty winning_macro_line must be rejected.")

	# Existing valid state must remain untouched after every failure.
	assert_eq(board.move_count, 1, "Failed from_dict calls must not mutate move_count.")
	assert_eq(board.get_cell(4, 2), UltimateBoard.PLAYER_X, "Failed from_dict calls must not mutate cells.")
	assert_eq(board.current_player, UltimateBoard.PLAYER_O, "Failed from_dict calls must not mutate current_player.")
	assert_eq(board.active_target_board, 2, "Failed from_dict calls must not mutate active_target_board.")
