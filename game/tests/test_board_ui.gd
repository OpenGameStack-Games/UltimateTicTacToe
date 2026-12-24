extends "res://tests/test_base.gd"

## Unit tests for BoardUI, SubBoardUI, and CellUI layout hierarchy, 1930s visual
## cues, sub-board stamps, strict legal-move emission, and Web/HTML5 font fallbacks.

const BoardScene: PackedScene = preload("res://scenes/board.tscn")

var _active_nodes: Array[Node] = []


func after_each() -> void:
	for node: Node in _active_nodes:
		if is_instance_valid(node):
			node.free()
	_active_nodes.clear()


func _mount_board(container_size: Vector2 = Vector2(707.0, 707.0)) -> BoardUI:
	var host: Control = Control.new()
	host.size = container_size
	test_root_window.add_child(host)
	_active_nodes.append(host)

	var board_ui: BoardUI = BoardScene.instantiate() as BoardUI
	host.add_child(board_ui)
	board_ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_init_board_tree(board_ui)
	_force_layout_sort(board_ui)
	return board_ui


func _init_board_tree(board_ui: BoardUI) -> void:
	board_ui.call("_ready")
	var macro_grid: GridContainer = board_ui.get_macro_grid()
	if macro_grid == null:
		return
	for sub_child: Node in macro_grid.get_children():
		var sub_ui: SubBoardUI = sub_child as SubBoardUI
		if sub_ui == null:
			continue
		sub_ui.call("_ready")
		var micro_grid: GridContainer = sub_ui.get_micro_grid()
		if micro_grid == null:
			continue
		for cell_child: Node in micro_grid.get_children():
			var cell_ui: CellUI = cell_child as CellUI
			if cell_ui != null:
				cell_ui.call("_ready")


func _force_layout_sort(node: Node) -> void:
	if node is Container:
		(node as Container).notification(Container.NOTIFICATION_SORT_CHILDREN)
	for child: Node in node.get_children():
		_force_layout_sort(child)


func _assert_color_approx(actual: Color, expected: Color, msg: String) -> void:
	assert_approx(actual.r, expected.r, 0.005, "%s (red)" % msg)
	assert_approx(actual.g, expected.g, 0.005, "%s (green)" % msg)
	assert_approx(actual.b, expected.b, 0.005, "%s (blue)" % msg)
	assert_approx(actual.a, expected.a, 0.005, "%s (alpha)" % msg)


func _make_mixed_midgame_board() -> UltimateBoard:
	var cells: Array[int] = []
	cells.resize(UltimateBoard.TOTAL_CELLS)
	cells.fill(UltimateBoard.EMPTY)

	# Sub-board 0: WON_X (top row).
	cells[UltimateBoard.cell_flat_index(0, 0)] = UltimateBoard.PLAYER_X
	cells[UltimateBoard.cell_flat_index(0, 1)] = UltimateBoard.PLAYER_X
	cells[UltimateBoard.cell_flat_index(0, 2)] = UltimateBoard.PLAYER_X
	cells[UltimateBoard.cell_flat_index(0, 4)] = UltimateBoard.PLAYER_O
	cells[UltimateBoard.cell_flat_index(0, 8)] = UltimateBoard.PLAYER_O

	# Sub-board 1: WON_O (left column).
	cells[UltimateBoard.cell_flat_index(1, 0)] = UltimateBoard.PLAYER_O
	cells[UltimateBoard.cell_flat_index(1, 3)] = UltimateBoard.PLAYER_O
	cells[UltimateBoard.cell_flat_index(1, 6)] = UltimateBoard.PLAYER_O
	cells[UltimateBoard.cell_flat_index(1, 1)] = UltimateBoard.PLAYER_X
	cells[UltimateBoard.cell_flat_index(1, 2)] = UltimateBoard.PLAYER_X

	# Sub-board 2: DRAW (full 3x3 with no winning line).
	var draw_pattern: Array[int] = [
		UltimateBoard.PLAYER_X, UltimateBoard.PLAYER_O, UltimateBoard.PLAYER_X,
		UltimateBoard.PLAYER_X, UltimateBoard.PLAYER_O, UltimateBoard.PLAYER_O,
		UltimateBoard.PLAYER_O, UltimateBoard.PLAYER_X, UltimateBoard.PLAYER_X,
	]
	for i: int in range(UltimateBoard.CELLS_PER_SUB_BOARD):
		cells[UltimateBoard.cell_flat_index(2, i)] = draw_pattern[i]

	var move_count: int = 0
	for v: int in cells:
		if v != UltimateBoard.EMPTY:
			move_count += 1

	var board: UltimateBoard = UltimateBoard.new()
	var ok: bool = board.from_dict({
		"cells": cells,
		"sub_board_states": [
			UltimateBoard.WON_X,
			UltimateBoard.WON_O,
			UltimateBoard.DRAW,
			UltimateBoard.OPEN,
			UltimateBoard.OPEN,
			UltimateBoard.OPEN,
			UltimateBoard.OPEN,
			UltimateBoard.OPEN,
			UltimateBoard.OPEN,
		],
		"current_player": UltimateBoard.PLAYER_X,
		"active_target_board": UltimateBoard.FREE_MOVE,
		"match_status": int(UltimateBoard.MatchStatus.IN_PROGRESS),
		"winning_macro_line": [],
		"move_count": move_count,
		"last_move": {"sub_board": 1, "cell": 2},
	})
	assert_true(ok, "Midgame test board fixture must deserialize cleanly.")
	return board


func _make_macro_win_board() -> UltimateBoard:
	var cells: Array[int] = []
	cells.resize(UltimateBoard.TOTAL_CELLS)
	cells.fill(UltimateBoard.EMPTY)
	for sub_idx: int in [0, 4, 8]:
		cells[UltimateBoard.cell_flat_index(sub_idx, 0)] = UltimateBoard.PLAYER_X
		cells[UltimateBoard.cell_flat_index(sub_idx, 1)] = UltimateBoard.PLAYER_X
		cells[UltimateBoard.cell_flat_index(sub_idx, 2)] = UltimateBoard.PLAYER_X

	var board: UltimateBoard = UltimateBoard.new()
	var ok: bool = board.from_dict({
		"cells": cells,
		"sub_board_states": [
			UltimateBoard.WON_X, UltimateBoard.OPEN, UltimateBoard.OPEN,
			UltimateBoard.OPEN, UltimateBoard.WON_X, UltimateBoard.OPEN,
			UltimateBoard.OPEN, UltimateBoard.OPEN, UltimateBoard.WON_X,
		],
		"current_player": UltimateBoard.PLAYER_X,
		"active_target_board": UltimateBoard.FREE_MOVE,
		"match_status": int(UltimateBoard.MatchStatus.MATCH_WON_X),
		"winning_macro_line": [0, 4, 8],
		"move_count": 9,
		"last_move": {"sub_board": 8, "cell": 2},
	})
	assert_true(ok, "Macro win board fixture must deserialize cleanly.")
	return board


func _make_macro_draw_board() -> UltimateBoard:
	var draw_pattern: Array[int] = [
		UltimateBoard.PLAYER_X, UltimateBoard.PLAYER_O, UltimateBoard.PLAYER_X,
		UltimateBoard.PLAYER_X, UltimateBoard.PLAYER_O, UltimateBoard.PLAYER_O,
		UltimateBoard.PLAYER_O, UltimateBoard.PLAYER_X, UltimateBoard.PLAYER_X,
	]
	var cells: Array[int] = []
	cells.resize(UltimateBoard.TOTAL_CELLS)
	for sub_idx: int in range(UltimateBoard.SUB_BOARD_COUNT):
		for cell_idx: int in range(UltimateBoard.CELLS_PER_SUB_BOARD):
			cells[UltimateBoard.cell_flat_index(sub_idx, cell_idx)] = draw_pattern[cell_idx]

	var board: UltimateBoard = UltimateBoard.new()
	var ok: bool = board.from_dict({
		"cells": cells,
		"sub_board_states": [
			UltimateBoard.DRAW, UltimateBoard.DRAW, UltimateBoard.DRAW,
			UltimateBoard.DRAW, UltimateBoard.DRAW, UltimateBoard.DRAW,
			UltimateBoard.DRAW, UltimateBoard.DRAW, UltimateBoard.DRAW,
		],
		"current_player": UltimateBoard.PLAYER_O,
		"active_target_board": UltimateBoard.FREE_MOVE,
		"match_status": int(UltimateBoard.MatchStatus.MATCH_DRAW),
		"winning_macro_line": [],
		"move_count": 81,
		"last_move": {"sub_board": 8, "cell": 8},
	})
	assert_true(ok, "Macro draw board fixture must deserialize cleanly.")
	return board


func test_board_hierarchy_separations_and_visibility() -> void:
	assert_true(ResourceLoader.exists("res://scenes/board.tscn"), "board.tscn must exist.")
	assert_true(ResourceLoader.exists("res://scenes/sub_board.tscn"), "sub_board.tscn must exist.")
	assert_true(ResourceLoader.exists("res://scenes/cell.tscn"), "cell.tscn must exist.")

	var board_ui: BoardUI = _mount_board(Vector2(707.0, 707.0))
	assert_approx(board_ui.ratio, 1.0, 0.001, "BoardUI ratio must be 1.0.")
	assert_eq(board_ui.stretch_mode, AspectRatioContainer.STRETCH_FIT, "BoardUI must use STRETCH_FIT.")

	var outer_frame: PanelContainer = board_ui.get_outer_frame()
	assert_not_null(outer_frame, "OuterFrame must exist.")
	var outer_style: StyleBoxFlat = outer_frame.get_theme_stylebox("panel") as StyleBoxFlat
	assert_not_null(outer_style, "OuterFrame panel style must be StyleBoxFlat.")
	if outer_style != null:
		assert_eq(outer_style.border_width_left, 4, "Outer border left must be 4px.")
		assert_eq(outer_style.border_width_top, 4, "Outer border top must be 4px.")
		assert_eq(outer_style.border_width_right, 4, "Outer border right must be 4px.")
		assert_eq(outer_style.border_width_bottom, 4, "Outer border bottom must be 4px.")
		_assert_color_approx(outer_style.border_color, ThemeConstants.COLOR_FOREGROUND, "Outer border color")

	var macro_grid: GridContainer = board_ui.get_macro_grid()
	assert_not_null(macro_grid, "MacroGrid must exist.")
	assert_eq(macro_grid.columns, 3, "MacroGrid must have 3 columns.")
	assert_eq(macro_grid.get_theme_constant("h_separation"), 6, "MacroGrid h_separation must be 6px.")
	assert_eq(macro_grid.get_theme_constant("v_separation"), 6, "MacroGrid v_separation must be 6px.")
	assert_eq(macro_grid.get_child_count(), 9, "MacroGrid must contain 9 SubBoardUI children.")

	var total_cells: int = 0
	for sub_idx: int in range(9):
		var sub_ui: SubBoardUI = board_ui.get_sub_board_ui(sub_idx)
		assert_not_null(sub_ui, "SubBoardUI %d must exist." % sub_idx)
		assert_true(sub_ui.visible, "SubBoardUI %d must remain visible." % sub_idx)
		assert_eq(sub_ui.sub_board_index, sub_idx, "SubBoardUI index must match row-major slot.")
		assert_eq(sub_ui.size_flags_horizontal, Control.SIZE_EXPAND_FILL, "SubBoardUI horizontal flag.")
		assert_eq(sub_ui.size_flags_vertical, Control.SIZE_EXPAND_FILL, "SubBoardUI vertical flag.")

		var micro_grid: GridContainer = sub_ui.get_micro_grid()
		assert_not_null(micro_grid, "MicroGrid %d must exist." % sub_idx)
		assert_eq(micro_grid.columns, 3, "MicroGrid %d must have 3 columns." % sub_idx)
		assert_eq(micro_grid.get_theme_constant("h_separation"), 2, "MicroGrid h_separation must be 2px.")
		assert_eq(micro_grid.get_theme_constant("v_separation"), 2, "MicroGrid v_separation must be 2px.")
		assert_eq(micro_grid.get_child_count(), 9, "MicroGrid %d must contain 9 CellUI children." % sub_idx)

		var overlay: Control = sub_ui.get_stamp_overlay()
		assert_not_null(overlay, "StampOverlay %d must exist." % sub_idx)
		assert_eq(overlay.mouse_filter, Control.MOUSE_FILTER_IGNORE, "StampOverlay must ignore mouse input.")
		var stamp_label: Label = sub_ui.get_stamp_label()
		assert_not_null(stamp_label, "StampLabel %d must exist." % sub_idx)
		assert_eq(stamp_label.mouse_filter, Control.MOUSE_FILTER_IGNORE, "StampLabel must ignore mouse input.")

		for cell_idx: int in range(9):
			var cell_ui: CellUI = board_ui.get_cell_ui(sub_idx, cell_idx)
			assert_not_null(cell_ui, "CellUI (%d, %d) must exist." % [sub_idx, cell_idx])
			assert_true(cell_ui.visible, "CellUI (%d, %d) must remain visible." % [sub_idx, cell_idx])
			assert_eq(cell_ui.sub_board_index, sub_idx, "CellUI sub_board_index must match.")
			assert_eq(cell_ui.local_cell_index, cell_idx, "CellUI local_cell_index must match.")
			assert_eq(cell_ui.size_flags_horizontal, Control.SIZE_EXPAND_FILL, "CellUI horizontal flag.")
			assert_eq(cell_ui.size_flags_vertical, Control.SIZE_EXPAND_FILL, "CellUI vertical flag.")
			total_cells += 1

	assert_eq(total_cells, 81, "BoardUI must instantiate exactly 81 CellUI buttons.")


func test_board_portrait_layout_and_cell_sizes() -> void:
	# SceneTree._init() runs before root enters the SceneTree, so C++ Container
	# sorting is skipped headlessly; verify container fit settings on live nodes
	# and deterministic pixel geometry via BoardUI.calculate_board_layout().
	var board_ui: BoardUI = _mount_board(Vector2(720.0, 1280.0))
	assert_approx(board_ui.ratio, 1.0, 0.001, "BoardUI aspect ratio must be 1:1.")
	assert_eq(board_ui.stretch_mode, AspectRatioContainer.STRETCH_FIT, "BoardUI must fit without clipping.")
	assert_lte(board_ui.get_combined_minimum_size().x, 672.0, "BoardUI min width must fit inside 672px safe area.")
	assert_lte(board_ui.get_combined_minimum_size().y, 672.0, "BoardUI min height must fit inside 672px square.")

	# 707x707 ideal square footprint (~72..75px cells).
	var sq_layout: Dictionary = BoardUI.calculate_board_layout(Vector2(707.0, 707.0))
	assert_approx(float(sq_layout["board_side"]), 707.0, 0.01, "Square board side should match 707px.")
	assert_eq(int(sq_layout["sub_board_side"]), 229, "Sub-board side at 707px should be 229px.")
	assert_gte(float(sq_layout["cell_side"]), 72.0, "Cell side at 707px board should be >= 72px.")
	assert_lte(float(sq_layout["cell_side"]), 75.0, "Cell side at 707px board should be <= 75px.")

	# 720x1280 portrait viewport container.
	var portrait_layout: Dictionary = BoardUI.calculate_board_layout(Vector2(720.0, 1280.0))
	assert_approx(float(portrait_layout["board_side"]), 720.0, 0.01, "Portrait board side fills 720px width.")
	assert_lte(float(portrait_layout["board_side"]), 720.0, "Portrait board side must not clip horizontally.")
	assert_eq(int(portrait_layout["sub_board_side"]), 233, "Sub-board side at 720px should be 233px.")
	assert_gte(float(portrait_layout["cell_side"]), 72.0, "Cell side at 720px portrait should be >= 72px.")
	assert_lte(float(portrait_layout["cell_side"]), 75.0, "Cell side at 720px portrait should be <= 75px.")

	# 672x900 safe-area inner portrait container (720 minus 24px margins per side).
	var safe_layout: Dictionary = BoardUI.calculate_board_layout(Vector2(672.0, 900.0))
	assert_approx(float(safe_layout["board_side"]), 672.0, 0.01, "Safe-area board side fits 672px width.")
	assert_eq(int(safe_layout["sub_board_side"]), 217, "Sub-board side at 672px should be 217px.")
	assert_eq(int(safe_layout["cell_side"]), 68, "Cell side at 672px should be 68px.")


func test_opening_free_move_and_forced_routing_highlights() -> void:
	var board_ui: BoardUI = _mount_board()
	var board: UltimateBoard = UltimateBoard.new()
	board_ui.bind_board(board)

	# Opening Free Move: all 9 OPEN boards highlighted, no last move.
	for sub_idx: int in range(9):
		var sub_ui: SubBoardUI = board_ui.get_sub_board_ui(sub_idx)
		assert_true(sub_ui.is_highlighted_active(), "Opening Free Move must highlight sub-board %d." % sub_idx)
		_assert_color_approx(
			sub_ui.get_frame_border_color(),
			ThemeConstants.COLOR_ACTIVE_BOARD_HIGHLIGHT,
			"Active frame color on sub-board %d" % sub_idx
		)
		assert_false(sub_ui.get_stamp_overlay().visible, "Open sub-board %d overlay must be hidden." % sub_idx)
		assert_approx(sub_ui.get_micro_grid().modulate.a, 1.0, 0.001, "Open sub-board micro grid must be full alpha.")
		for cell_idx: int in range(9):
			var cell_ui: CellUI = sub_ui.get_cell_ui(cell_idx)
			assert_false(cell_ui.is_last_move_highlighted(), "Opening turn must have no last_move highlight.")
			assert_eq(cell_ui.text, "", "Opening cell Button text must remain empty.")
			assert_eq(cell_ui.get_mark_text(), "", "Opening cell MarkLabel must be empty.")
			assert_true(cell_ui.is_playable_cell(), "Opening cell must be playable.")

	# Play X at (0, 4) -> routes O to sub-board 4.
	assert_true(board.make_move(0, 4), "Opening move (0, 4) must succeed.")
	board_ui.refresh_from_board()

	for sub_idx: int in range(9):
		var sub_ui: SubBoardUI = board_ui.get_sub_board_ui(sub_idx)
		if sub_idx == 4:
			assert_true(sub_ui.is_highlighted_active(), "Forced target sub-board 4 must be highlighted.")
			_assert_color_approx(
				sub_ui.get_frame_border_color(),
				ThemeConstants.COLOR_ACTIVE_BOARD_HIGHLIGHT,
				"Target sub-board 4 border"
			)
		else:
			assert_false(sub_ui.is_highlighted_active(), "Non-target sub-board %d must be dimmed." % sub_idx)
			_assert_color_approx(
				sub_ui.get_frame_border_color(),
				ThemeConstants.COLOR_INACTIVE_SUBBOARD,
				"Inactive sub-board %d border" % sub_idx
			)

	var last_cell: CellUI = board_ui.get_cell_ui(0, 4)
	assert_eq(last_cell.text, "", "CellUI Button text must remain permanently empty.")
	assert_eq(last_cell.get_mark_text(), "X", "Last move cell must display X in MarkLabel.")
	assert_true(last_cell.is_last_move_highlighted(), "Cell (0, 4) must carry last_move highlight.")
	_assert_color_approx(
		last_cell.get_cell_border_color(),
		ThemeConstants.COLOR_LAST_MOVE_HIGHLIGHT,
		"Last move cell border"
	)
	assert_false(last_cell.is_playable_cell(), "Occupied last-move cell must not be playable.")
	assert_true(last_cell.disabled, "Occupied last-move cell must be disabled.")

	var target_cell: CellUI = board_ui.get_cell_ui(4, 2)
	assert_true(target_cell.is_playable_cell(), "Empty cell inside forced target board must be playable.")
	assert_false(target_cell.disabled, "Playable cell must not be disabled.")

	var inactive_cell: CellUI = board_ui.get_cell_ui(1, 0)
	assert_false(inactive_cell.is_playable_cell(), "Cell in non-target board must not be playable.")
	assert_true(inactive_cell.disabled, "Cell in non-target board must be disabled.")
	var inactive_normal: StyleBoxFlat = inactive_cell.get_theme_stylebox("normal") as StyleBoxFlat
	var inactive_hover: StyleBoxFlat = inactive_cell.get_theme_stylebox("hover") as StyleBoxFlat
	_assert_color_approx(inactive_hover.bg_color, inactive_normal.bg_color, "Unplayable cell hover bg must match normal bg")


func test_free_move_with_closed_boards_and_stamps() -> void:
	var board_ui: BoardUI = _mount_board()
	var board: UltimateBoard = _make_mixed_midgame_board()
	board_ui.bind_board(board)

	# Closed boards 0 (WON_X), 1 (WON_O), 2 (DRAW).
	for closed_idx: int in [0, 1, 2]:
		var sub_ui: SubBoardUI = board_ui.get_sub_board_ui(closed_idx)
		assert_false(sub_ui.is_highlighted_active(), "Closed sub-board %d must stay dimmed on Free Move." % closed_idx)
		_assert_color_approx(
			sub_ui.get_frame_border_color(),
			ThemeConstants.COLOR_INACTIVE_SUBBOARD,
			"Closed sub-board %d frame" % closed_idx
		)
		assert_true(sub_ui.get_stamp_overlay().visible, "Closed sub-board %d stamp must be visible." % closed_idx)
		assert_eq(sub_ui.get_stamp_overlay().mouse_filter, Control.MOUSE_FILTER_IGNORE, "Closed stamp ignores input.")
		var alpha: float = sub_ui.get_micro_grid().modulate.a
		assert_gt(alpha, 0.0, "Closed sub-board %d micro cells must remain faintly visible." % closed_idx)
		assert_lt(alpha, 1.0, "Closed sub-board %d micro cells must be dimmed." % closed_idx)
		for cell_idx: int in range(9):
			assert_false(sub_ui.get_cell_ui(cell_idx).is_playable_cell(), "Cells in closed board must not be playable.")

	assert_eq(board_ui.get_sub_board_ui(0).get_visual_state(), UltimateBoard.WON_X, "Sub-board 0 state WON_X.")
	assert_eq(board_ui.get_sub_board_ui(1).get_visual_state(), UltimateBoard.WON_O, "Sub-board 1 state WON_O.")
	assert_eq(board_ui.get_sub_board_ui(2).get_visual_state(), UltimateBoard.DRAW, "Sub-board 2 state DRAW.")
	assert_false(board_ui.get_sub_board_ui(0).get_stamp_label().visible, "WON_X uses drawn rubber-hose stamp.")
	assert_false(board_ui.get_sub_board_ui(1).get_stamp_label().visible, "WON_O uses drawn rubber-hose stamp.")
	assert_true(board_ui.get_sub_board_ui(2).get_stamp_label().visible, "DRAW badge label must be visible.")
	assert_eq(board_ui.get_sub_board_ui(2).get_stamp_label().text, "DRAW", "DRAW badge text must be DRAW.")

	# Last move cell (1, 2) remains marked inside closed sub-board 1.
	var lm_cell: CellUI = board_ui.get_cell_ui(1, 2)
	assert_true(lm_cell.is_last_move_highlighted(), "Last move cell (1, 2) must stay highlighted.")
	_assert_color_approx(lm_cell.get_cell_border_color(), ThemeConstants.COLOR_LAST_MOVE_HIGHLIGHT, "Last move border")

	# Remaining OPEN sub-boards 3..8 must all highlight on Free Move.
	for open_idx: int in range(3, 9):
		var open_ui: SubBoardUI = board_ui.get_sub_board_ui(open_idx)
		assert_true(open_ui.is_highlighted_active(), "Open sub-board %d must highlight on Free Move." % open_idx)
		_assert_color_approx(
			open_ui.get_frame_border_color(),
			ThemeConstants.COLOR_ACTIVE_BOARD_HIGHLIGHT,
			"Open sub-board %d frame" % open_idx
		)
		assert_false(open_ui.get_stamp_overlay().visible, "Open sub-board %d stamp must stay hidden." % open_idx)
		assert_approx(open_ui.get_micro_grid().modulate.a, 1.0, 0.001, "Open sub-board %d alpha must be 1.0." % open_idx)


func test_macro_win_line_and_draw_match_completion() -> void:
	var board_ui: BoardUI = _mount_board()
	var won_board: UltimateBoard = _make_macro_win_board()
	board_ui.bind_board(won_board)

	for sub_idx: int in range(9):
		var sub_ui: SubBoardUI = board_ui.get_sub_board_ui(sub_idx)
		assert_false(sub_ui.is_highlighted_active(), "Finished match must clear active target highlights.")
		if sub_idx in [0, 4, 8]:
			assert_true(sub_ui.is_highlighted_win(), "Winning sub-board %d must highlight." % sub_idx)
			_assert_color_approx(
				sub_ui.get_frame_border_color(),
				ThemeConstants.COLOR_WIN_LINE_HIGHLIGHT,
				"Winning sub-board %d border" % sub_idx
			)
		else:
			assert_false(sub_ui.is_highlighted_win(), "Non-winning sub-board %d must not highlight." % sub_idx)
			_assert_color_approx(
				sub_ui.get_frame_border_color(),
				ThemeConstants.COLOR_INACTIVE_SUBBOARD,
				"Non-winning sub-board %d border" % sub_idx
			)
		for cell_idx: int in range(9):
			assert_false(sub_ui.get_cell_ui(cell_idx).is_playable_cell(), "No cell playable after win.")

	var draw_board: UltimateBoard = _make_macro_draw_board()
	board_ui.bind_board(draw_board)
	for sub_idx: int in range(9):
		var sub_ui: SubBoardUI = board_ui.get_sub_board_ui(sub_idx)
		assert_false(sub_ui.is_highlighted_active(), "Macro draw must clear active highlights.")
		assert_false(sub_ui.is_highlighted_win(), "Macro draw must have no win highlights.")
		assert_true(sub_ui.get_stamp_overlay().visible, "Macro draw sub-board %d must show DRAW overlay." % sub_idx)
		assert_gt(sub_ui.get_micro_grid().modulate.a, 0.0, "Macro draw keeps underlying cells faintly visible.")
		assert_lt(sub_ui.get_micro_grid().modulate.a, 1.0, "Macro draw dims underlying cells.")
		for cell_idx: int in range(9):
			assert_false(sub_ui.get_cell_ui(cell_idx).is_playable_cell(), "No cell playable after draw.")


func test_cell_pressed_signal_strict_legal_move_and_interactivity_lock() -> void:
	var board_ui: BoardUI = _mount_board()
	var emitted: Array[Vector2i] = []
	board_ui.cell_pressed.connect(func(sub_idx: int, cell_idx: int) -> void:
		emitted.append(Vector2i(sub_idx, cell_idx))
	)

	# Unbound board emits nothing.
	board_ui.bind_board(null)
	board_ui.get_cell_ui(0, 0).emit_signal("pressed")
	assert_eq(emitted.size(), 0, "Unbound board must not emit cell_pressed.")

	var board: UltimateBoard = UltimateBoard.new()
	board_ui.bind_board(board)

	# Legal opening move emits cleanly.
	board_ui.get_cell_ui(0, 4).emit_signal("pressed")
	assert_eq(emitted.size(), 1, "Legal opening move must emit once.")
	assert_eq(emitted[0], Vector2i(0, 4), "Emitted coordinates must match (0, 4).")

	assert_true(board.make_move(0, 4), "Apply move (0, 4).")
	board_ui.refresh_from_board()
	emitted.clear()

	# Occupied cell, wrong sub-board, and closed sub-board must not emit.
	board_ui.get_cell_ui(0, 4).emit_signal("pressed")
	board_ui.get_cell_ui(1, 0).emit_signal("pressed")
	assert_eq(emitted.size(), 0, "Occupied or out-of-target cells must not emit cell_pressed.")

	# Legal move inside forced sub-board 4 emits.
	board_ui.get_cell_ui(4, 0).emit_signal("pressed")
	assert_eq(emitted.size(), 1, "Legal move in forced target board must emit.")
	assert_eq(emitted[0], Vector2i(4, 0), "Emitted coordinates must match (4, 0).")

	# Interactivity lock blocks legal moves without altering bound board.
	emitted.clear()
	board_ui.set_interactive(false)
	assert_false(board_ui.is_interactive(), "is_interactive() must reflect locked state.")
	assert_false(board_ui.get_cell_ui(4, 0).is_playable_cell(), "Locked board marks cells unplayable.")
	board_ui.get_cell_ui(4, 0).emit_signal("pressed")
	assert_eq(emitted.size(), 0, "Locked BoardUI must not emit cell_pressed.")

	# Re-enabling interactivity restores emission.
	board_ui.set_interactive(true)
	assert_true(board_ui.is_interactive(), "is_interactive() must reflect unlocked state.")
	board_ui.get_cell_ui(4, 0).emit_signal("pressed")
	assert_eq(emitted.size(), 1, "Unlocked BoardUI must emit cell_pressed again.")

	# Closed sub-board cells and finished match cells must not emit.
	emitted.clear()
	board_ui.bind_board(_make_mixed_midgame_board())
	board_ui.get_cell_ui(0, 3).emit_signal("pressed")
	board_ui.get_cell_ui(1, 4).emit_signal("pressed")
	board_ui.get_cell_ui(2, 0).emit_signal("pressed")
	assert_eq(emitted.size(), 0, "Closed sub-boards must not emit cell_pressed.")

	board_ui.bind_board(_make_macro_win_board())
	board_ui.get_cell_ui(1, 0).emit_signal("pressed")
	assert_eq(emitted.size(), 0, "Finished match must not emit cell_pressed.")


func test_cell_and_sub_board_minimum_sizes_are_invariant() -> void:
	var board_ui: BoardUI = _mount_board(Vector2(707.0, 707.0))
	var expected_cell_min: Vector2 = Vector2(24.0, 24.0)

	var cell_ui: CellUI = board_ui.get_cell_ui(0, 0)
	var mark_label: Label = cell_ui.get_mark_label()
	assert_not_null(mark_label, "CellUI must contain child MarkLabel.")
	if mark_label != null:
		assert_eq(mark_label.mouse_filter, Control.MOUSE_FILTER_IGNORE, "MarkLabel must ignore mouse input.")
		assert_eq(mark_label.horizontal_alignment, HORIZONTAL_ALIGNMENT_CENTER, "MarkLabel horizontal alignment.")
		assert_eq(mark_label.vertical_alignment, VERTICAL_ALIGNMENT_CENTER, "MarkLabel vertical alignment.")
		assert_approx(mark_label.anchor_left, 0.0, 0.001, "MarkLabel anchor_left must be 0.")
		assert_approx(mark_label.anchor_top, 0.0, 0.001, "MarkLabel anchor_top must be 0.")
		assert_approx(mark_label.anchor_right, 1.0, 0.001, "MarkLabel anchor_right must be 1.")
		assert_approx(mark_label.anchor_bottom, 1.0, 0.001, "MarkLabel anchor_bottom must be 1.")
		assert_approx(mark_label.offset_left, 0.0, 0.001, "MarkLabel offset_left must be 0.")
		assert_approx(mark_label.offset_top, 0.0, 0.001, "MarkLabel offset_top must be 0.")
		assert_approx(mark_label.offset_right, 0.0, 0.001, "MarkLabel offset_right must be 0.")
		assert_approx(mark_label.offset_bottom, 0.0, 0.001, "MarkLabel offset_bottom must be 0.")

	# Verify content_margin_* stays 0.0 across all Button stylebox states.
	var style_names: Array[String] = ["normal", "hover", "focus", "pressed", "disabled"]
	for state_name: String in style_names:
		var sb: StyleBoxFlat = cell_ui.get_theme_stylebox(state_name) as StyleBoxFlat
		assert_not_null(sb, "CellUI stylebox '%s' must be StyleBoxFlat." % state_name)
		if sb != null:
			assert_approx(sb.content_margin_left, 0.0, 0.001, "%s content_margin_left" % state_name)
			assert_approx(sb.content_margin_top, 0.0, 0.001, "%s content_margin_top" % state_name)
			assert_approx(sb.content_margin_right, 0.0, 0.001, "%s content_margin_right" % state_name)
			assert_approx(sb.content_margin_bottom, 0.0, 0.001, "%s content_margin_bottom" % state_name)

	# Simulate full gameplay cell size so MarkLabel font reaches ~45px.
	cell_ui.size = Vector2(72.0, 72.0)
	cell_ui.notification(Control.NOTIFICATION_RESIZED)
	if mark_label != null:
		assert_eq(mark_label.get_theme_font_size("font_size"), 45, "MarkLabel font size scales to 45px at 72px cell.")

	# Exhaustively check every cell state combination keeps Button.text empty and min size fixed.
	for mark: int in [UltimateBoard.EMPTY, UltimateBoard.PLAYER_X, UltimateBoard.PLAYER_O]:
		var expected_mark_text: String = ""
		if mark == UltimateBoard.PLAYER_X:
			expected_mark_text = "X"
		elif mark == UltimateBoard.PLAYER_O:
			expected_mark_text = "O"
		for is_last_move: bool in [false, true]:
			for is_playable: bool in [false, true]:
				for is_active: bool in [false, true]:
					for is_winning: bool in [false, true]:
						for is_closed: bool in [false, true]:
							cell_ui.apply_state(mark, is_last_move, is_playable, is_active, is_winning, is_closed)
							assert_eq(cell_ui.text, "", "CellUI.text must stay empty across all states.")
							assert_eq(cell_ui.get_mark_text(), expected_mark_text, "MarkLabel text must match mark.")
							assert_eq(
								cell_ui.get_combined_minimum_size(),
								expected_cell_min,
								"CellUI min size must remain Vector2(24, 24) (mark=%d last=%s play=%s active=%s win=%s closed=%s)." % [
									mark, str(is_last_move), str(is_playable), str(is_active), str(is_winning), str(is_closed)
								]
							)
							if mark_label != null:
								var expected_color: Color = CellUI.COLOR_DIMMED_MARK
								if is_last_move or is_active or is_winning:
									expected_color = ThemeConstants.COLOR_FOREGROUND
								elif is_closed:
									expected_color = CellUI.COLOR_CLOSED_MARK
								_assert_color_approx(
									mark_label.get_theme_color("font_color"),
									expected_color,
									"MarkLabel font_color"
								)

	# Verify SubBoardUI panel content margins stay fixed at FRAME_BORDER_WIDTH (4px),
	# yielding Vector2(76, 76) MicroGrid and Vector2(84, 84) SubBoardUI in the live tree.
	# Note: in headless SceneTree._init() (is_inside_tree() == false), Godot caches
	# default Container theme metrics (h_separation=4, PanelContainer margin=16), so we
	# assert strict invariance against the empty-board baseline here and exact live sizes
	# when inside the SceneTree.
	var empty_board: UltimateBoard = UltimateBoard.new()
	board_ui.bind_board(empty_board)
	var baseline_micro_min: Vector2 = board_ui.get_sub_board_ui(0).get_micro_grid().get_combined_minimum_size()
	var baseline_sub_min: Vector2 = board_ui.get_sub_board_ui(0).get_combined_minimum_size()
	if board_ui.is_inside_tree():
		assert_eq(baseline_micro_min, Vector2(76.0, 76.0), "Live MicroGrid min size must be (76, 76).")
		assert_eq(baseline_sub_min, Vector2(84.0, 84.0), "Live SubBoardUI min size must be (84, 84).")

	for sub_idx: int in range(9):
		var sub_ui: SubBoardUI = board_ui.get_sub_board_ui(sub_idx)
		var sub_panel: StyleBoxFlat = sub_ui.get_theme_stylebox("panel") as StyleBoxFlat
		assert_not_null(sub_panel, "SubBoardUI %d panel style must be StyleBoxFlat." % sub_idx)
		if sub_panel != null:
			assert_approx(sub_panel.content_margin_left, float(SubBoardUI.FRAME_BORDER_WIDTH), 0.001, "SubBoardUI %d margin_left" % sub_idx)
			assert_approx(sub_panel.content_margin_top, float(SubBoardUI.FRAME_BORDER_WIDTH), 0.001, "SubBoardUI %d margin_top" % sub_idx)
			assert_approx(sub_panel.content_margin_right, float(SubBoardUI.FRAME_BORDER_WIDTH), 0.001, "SubBoardUI %d margin_right" % sub_idx)
			assert_approx(sub_panel.content_margin_bottom, float(SubBoardUI.FRAME_BORDER_WIDTH), 0.001, "SubBoardUI %d margin_bottom" % sub_idx)
		assert_eq(sub_ui.get_micro_grid().get_combined_minimum_size(), baseline_micro_min, "Empty MicroGrid %d min size." % sub_idx)
		assert_eq(sub_ui.get_combined_minimum_size(), baseline_sub_min, "Empty SubBoardUI %d min size." % sub_idx)

	# Partially populated open board with a last_move cell in sub-board 0 and forced empty target 4.
	var partial_board: UltimateBoard = UltimateBoard.new()
	assert_true(partial_board.make_move(0, 4), "Partial move (0, 4).")
	board_ui.bind_board(partial_board)
	for sub_idx: int in range(9):
		var sub_ui: SubBoardUI = board_ui.get_sub_board_ui(sub_idx)
		assert_eq(sub_ui.get_micro_grid().get_combined_minimum_size(), baseline_micro_min, "Partial MicroGrid %d min size." % sub_idx)
		assert_eq(sub_ui.get_combined_minimum_size(), baseline_sub_min, "Partial SubBoardUI %d min size." % sub_idx)

	# Mixed midgame board: WON_X (0), WON_O with last_move (1), DRAW (2), empty OPEN (3..8).
	board_ui.bind_board(_make_mixed_midgame_board())
	for sub_idx: int in range(9):
		var sub_ui: SubBoardUI = board_ui.get_sub_board_ui(sub_idx)
		assert_eq(sub_ui.get_micro_grid().get_combined_minimum_size(), baseline_micro_min, "Mixed MicroGrid %d min size." % sub_idx)
		assert_eq(sub_ui.get_combined_minimum_size(), baseline_sub_min, "Mixed SubBoardUI %d min size." % sub_idx)

	# Macro win board (winning highlight + closed stamps).
	board_ui.bind_board(_make_macro_win_board())
	for sub_idx: int in range(9):
		var sub_ui: SubBoardUI = board_ui.get_sub_board_ui(sub_idx)
		assert_eq(sub_ui.get_micro_grid().get_combined_minimum_size(), baseline_micro_min, "Macro win MicroGrid %d min size." % sub_idx)
		assert_eq(sub_ui.get_combined_minimum_size(), baseline_sub_min, "Macro win SubBoardUI %d min size." % sub_idx)

	# Macro draw board (all 9 sub-boards full & DRAW).
	board_ui.bind_board(_make_macro_draw_board())
	for sub_idx: int in range(9):
		var sub_ui: SubBoardUI = board_ui.get_sub_board_ui(sub_idx)
		assert_eq(sub_ui.get_micro_grid().get_combined_minimum_size(), baseline_micro_min, "Macro draw MicroGrid %d min size." % sub_idx)
		assert_eq(sub_ui.get_combined_minimum_size(), baseline_sub_min, "Macro draw SubBoardUI %d min size." % sub_idx)


func test_bundled_web_fonts_and_glyph_coverage() -> void:
	var board_ui: BoardUI = _mount_board()
	var required_glyphs: Array[String] = ["X", "O", "D", "R", "A", "W"]

	var sample_cell: CellUI = board_ui.get_cell_ui(0, 0)
	var cell_font: Font = sample_cell.get_mark_font()
	_assert_bundled_font(cell_font, "CellUI mark font", required_glyphs)
	var mark_label: Label = sample_cell.get_mark_label()
	assert_not_null(mark_label, "Sample CellUI must expose MarkLabel.")
	if mark_label != null:
		var label_font: Font = mark_label.get_theme_font("font")
		_assert_bundled_font(label_font, "MarkLabel font override", ["X", "O"])
		assert_eq(label_font, cell_font, "MarkLabel font override must match get_mark_font().")

	var sample_sub: SubBoardUI = board_ui.get_sub_board_ui(0)
	var stamp_font: Font = sample_sub.get_stamp_font()
	_assert_bundled_font(stamp_font, "SubBoardUI stamp font", required_glyphs)

	# Out-of-bounds accessors fail safely to null.
	assert_null(board_ui.get_sub_board_ui(-1), "Negative sub-board index returns null.")
	assert_null(board_ui.get_sub_board_ui(9), "Overflow sub-board index returns null.")
	assert_null(board_ui.get_cell_ui(0, -1), "Negative cell index returns null.")
	assert_null(board_ui.get_cell_ui(0, 9), "Overflow cell index returns null.")
	assert_null(board_ui.get_cell_ui(9, 0), "Overflow sub-board in get_cell_ui returns null.")


func test_win_line_overlay_structure_states_and_clearing() -> void:
	var board_ui: BoardUI = _mount_board(Vector2(707.0, 707.0))
	var overlay: Control = board_ui.get_win_line_overlay()
	assert_not_null(overlay, "BoardUI must expose OuterFrame/WinLineOverlay.")
	if overlay == null:
		return

	assert_eq(overlay.get_parent(), board_ui.get_outer_frame(), "WinLineOverlay must live inside OuterFrame.")
	assert_gt(overlay.get_index(), board_ui.get_macro_grid().get_index(), "WinLineOverlay must render above MacroGrid.")
	assert_eq(overlay.mouse_filter, Control.MOUSE_FILTER_IGNORE, "WinLineOverlay must ignore mouse input.")
	assert_eq(overlay.custom_minimum_size, Vector2.ZERO, "WinLineOverlay must contribute zero minimum size.")
	assert_false(overlay.visible, "WinLineOverlay must start hidden.")
	assert_approx(board_ui.get_win_line_progress(), 0.0, 0.001, "Initial win-line progress must be 0.0.")
	assert_eq(board_ui.get_win_line_indices().size(), 0, "Initial win-line indices must be empty.")
	assert_false(board_ui.is_win_line_animating(), "No win-line tween may run initially.")

	# Binding an already-won board snaps the strike line statically without replaying tween.
	var won_board: UltimateBoard = _make_macro_win_board()
	board_ui.bind_board(won_board)
	assert_true(overlay.visible, "Won board must reveal WinLineOverlay.")
	assert_approx(board_ui.get_win_line_progress(), 1.0, 0.001, "Bound won board snaps win-line progress to 1.0.")
	assert_eq(board_ui.get_win_line_indices(), [0, 4, 8], "Win-line indices must match [0, 4, 8].")
	assert_false(board_ui.is_win_line_animating(), "bind_board() must not start a live win-line tween.")
	assert_eq(board_ui.get_win_line_animation_count(), 0, "bind_board() must suppress win-line animation count.")

	# Binding a MATCH_DRAW board clears WinLineOverlay cleanly.
	board_ui.bind_board(_make_macro_draw_board())
	assert_false(overlay.visible, "Draw board must hide WinLineOverlay.")
	assert_approx(board_ui.get_win_line_progress(), 0.0, 0.001, "Draw board resets win-line progress to 0.0.")
	assert_eq(board_ui.get_win_line_indices().size(), 0, "Draw board clears win-line indices.")

	# Prepare a board one move away from winning top macro row [0, 1, 2].
	var live_board: UltimateBoard = UltimateBoard.new()
	live_board.sub_board_states[0] = UltimateBoard.WON_X
	live_board.sub_board_states[1] = UltimateBoard.WON_X
	live_board.cells[UltimateBoard.cell_flat_index(2, 0)] = UltimateBoard.PLAYER_X
	live_board.cells[UltimateBoard.cell_flat_index(2, 1)] = UltimateBoard.PLAYER_X
	live_board.move_count = 2
	live_board.active_target_board = 2
	live_board.current_player = UltimateBoard.PLAYER_X
	board_ui.bind_board(live_board)
	assert_false(overlay.visible, "In-progress board must hide WinLineOverlay.")

	# Live winning move triggers win-line celebration and pulses all 3 winning sub-boards.
	assert_true(live_board.make_move(2, 2), "Winning move (2, 2) must succeed.")
	board_ui.refresh_from_board()
	assert_true(overlay.visible, "Live macro win must show WinLineOverlay.")
	assert_eq(board_ui.get_win_line_indices(), [0, 1, 2], "Live macro win indices must match [0, 1, 2].")
	assert_approx(board_ui.get_win_line_progress(), 1.0, 0.001, "Detached headless test snaps win-line progress to 1.0.")
	assert_eq(board_ui.get_win_line_animation_count(), 1, "Live macro win must trigger win-line animation once.")
	assert_false(board_ui.is_win_line_animating(), "Detached headless test must not retain an active tween.")
	for win_idx: int in [0, 1, 2]:
		assert_eq(board_ui.get_sub_board_ui(win_idx).get_win_pulse_count(), 1, "Winning sub-board %d must receive pulse." % win_idx)

	# Repeated refresh_from_board() must not re-trigger the celebration animation.
	board_ui.refresh_from_board()
	assert_eq(board_ui.get_win_line_animation_count(), 1, "Repeated refresh must not replay win-line animation.")

	# Simulated undo (move_count drops below last synced) clears WinLineOverlay cleanly.
	live_board.cells[UltimateBoard.cell_flat_index(2, 2)] = UltimateBoard.EMPTY
	live_board.sub_board_states[2] = UltimateBoard.OPEN
	live_board.match_status = UltimateBoard.MatchStatus.IN_PROGRESS
	live_board.winning_macro_line.clear()
	live_board.move_count = 2
	board_ui.refresh_from_board()
	assert_false(overlay.visible, "Undo must hide WinLineOverlay.")
	assert_approx(board_ui.get_win_line_progress(), 0.0, 0.001, "Undo must reset win-line progress to 0.0.")
	assert_eq(board_ui.get_win_line_indices().size(), 0, "Undo must clear win-line indices.")

	# Re-play winning move, then verify reset clears WinLineOverlay.
	live_board.active_target_board = 2
	live_board.current_player = UltimateBoard.PLAYER_X
	assert_true(live_board.make_move(2, 2))
	board_ui.refresh_from_board()
	assert_true(overlay.visible, "Replayed winning move shows WinLineOverlay.")
	live_board.reset()
	board_ui.refresh_from_board()
	assert_false(overlay.visible, "Reset must hide WinLineOverlay.")
	assert_approx(board_ui.get_win_line_progress(), 0.0, 0.001, "Reset must reset win-line progress.")

	# Binding a fresh board or null clears any previous win line.
	board_ui.bind_board(_make_macro_win_board())
	assert_true(overlay.visible, "Macro win board shows win line.")
	board_ui.bind_board(UltimateBoard.new())
	assert_false(overlay.visible, "New bind_board() must clear previous win line.")
	board_ui.bind_board(_make_macro_win_board())
	board_ui.bind_board(null)
	assert_false(overlay.visible, "bind_board(null) must clear previous win line.")


func test_live_move_animations_suppression_and_min_size_invariance() -> void:
	var board_ui: BoardUI = _mount_board(Vector2(707.0, 707.0))
	var expected_cell_min: Vector2 = Vector2(24.0, 24.0)
	var baseline_sub_min: Vector2 = board_ui.get_sub_board_ui(0).get_combined_minimum_size()

	# Bulk bind_board() on a populated midgame board suppresses all pops and stamps.
	var midgame: UltimateBoard = _make_mixed_midgame_board()
	board_ui.bind_board(midgame)
	for sub_idx: int in range(9):
		var sub_ui: SubBoardUI = board_ui.get_sub_board_ui(sub_idx)
		assert_eq(sub_ui.get_stamp_animation_count(), 0, "bind_board() must suppress stamp animation on sub-board %d." % sub_idx)
		assert_false(sub_ui.is_stamp_animating(), "Detached bind_board() must have no running stamp tween.")
		assert_approx(sub_ui.get_stamp_scale(), 1.0, 0.001, "Stamp scale rests at 1.0 after bind_board().")
		var expected_stamp_alpha: float = 1.0 if sub_idx in [0, 1, 2] else 0.0
		assert_approx(sub_ui.get_stamp_alpha(), expected_stamp_alpha, 0.001, "Stamp alpha snaps to resting value.")
		assert_eq(sub_ui.get_combined_minimum_size(), baseline_sub_min, "SubBoardUI min size invariant after bind_board().")
		for cell_idx: int in range(9):
			var cell_ui: CellUI = sub_ui.get_cell_ui(cell_idx)
			assert_eq(cell_ui.get_mark_pop_count(), 0, "bind_board() must suppress mark pop on (%d, %d)." % [sub_idx, cell_idx])
			assert_false(cell_ui.is_mark_animating(), "Detached cell must not run tween.")
			assert_eq(cell_ui.get_mark_label().scale, Vector2.ONE, "MarkLabel scale rests at Vector2.ONE.")
			assert_approx(cell_ui.get_mark_label().modulate.a, 1.0, 0.001, "MarkLabel alpha rests at 1.0.")
			assert_eq(cell_ui.get_combined_minimum_size(), expected_cell_min, "CellUI min size invariant at 24x24.")

	# Prepare a fresh board with 2 X marks in sub-board 4 so a single live move closes it.
	var board: UltimateBoard = UltimateBoard.new()
	board.cells[UltimateBoard.cell_flat_index(4, 0)] = UltimateBoard.PLAYER_X
	board.cells[UltimateBoard.cell_flat_index(4, 1)] = UltimateBoard.PLAYER_X
	board.move_count = 2
	board.active_target_board = 4
	board.current_player = UltimateBoard.PLAYER_X
	board_ui.bind_board(board)

	# First live move in sub-board 4 triggers cell pop on (4, 2) and stamp thump on sub-board 4 only.
	assert_true(board.make_move(4, 2), "Winning micro move (4, 2) must succeed.")
	board_ui.refresh_from_board()

	assert_eq(board_ui.get_cell_ui(4, 0).get_mark_pop_count(), 0, "Already-occupied cell (4, 0) must not pop.")
	assert_eq(board_ui.get_cell_ui(4, 1).get_mark_pop_count(), 0, "Already-occupied cell (4, 1) must not pop.")
	assert_eq(board_ui.get_cell_ui(4, 2).get_mark_pop_count(), 1, "Newly occupied cell (4, 2) must trigger pop once.")
	assert_eq(board_ui.get_sub_board_ui(4).get_stamp_animation_count(), 1, "Newly closed sub-board 4 must trigger stamp once.")
	assert_approx(board_ui.get_sub_board_ui(4).get_stamp_scale(), 1.0, 0.001, "Detached stamp snaps to scale 1.0.")
	assert_approx(board_ui.get_sub_board_ui(4).get_stamp_alpha(), 1.0, 0.001, "Detached stamp snaps to alpha 1.0.")
	assert_approx(board_ui.get_sub_board_ui(4).get_micro_grid().modulate.a, SubBoardUI.CLOSED_MICRO_ALPHA, 0.001, "Closed MicroGrid dims to 0.28.")

	# Second refresh_from_board() must NOT replay cell pop or stamp animation.
	board_ui.refresh_from_board()
	assert_eq(board_ui.get_cell_ui(4, 2).get_mark_pop_count(), 1, "Repeated refresh must not replay mark pop.")
	assert_eq(board_ui.get_sub_board_ui(4).get_stamp_animation_count(), 1, "Repeated refresh must not replay stamp.")

	# Confirm minimum-size invariance across every sub-board and cell after live animations.
	for sub_idx: int in range(9):
		var sub_ui: SubBoardUI = board_ui.get_sub_board_ui(sub_idx)
		assert_eq(sub_ui.get_combined_minimum_size(), baseline_sub_min, "SubBoardUI %d min size invariant post-animation." % sub_idx)
		if board_ui.is_inside_tree():
			assert_eq(sub_ui.get_combined_minimum_size(), Vector2(84.0, 84.0), "Live SubBoardUI %d min size must be 84x84." % sub_idx)
		for cell_idx: int in range(9):
			assert_eq(sub_ui.get_cell_ui(cell_idx).get_combined_minimum_size(), expected_cell_min, "CellUI (%d, %d) min size invariant post-animation." % [sub_idx, cell_idx])

	# Reset suppresses animations and restores sub-board 4 open resting state.
	board.reset()
	board_ui.refresh_from_board()
	assert_approx(board_ui.get_sub_board_ui(4).get_micro_grid().modulate.a, SubBoardUI.OPEN_MICRO_ALPHA, 0.001, "Reset restores MicroGrid alpha to 1.0.")
	assert_approx(board_ui.get_sub_board_ui(4).get_stamp_alpha(), 0.0, 0.001, "Reset hides stamp alpha.")
	assert_eq(board_ui.get_cell_ui(4, 2).get_mark_label().scale, Vector2.ONE, "Reset keeps MarkLabel scale at Vector2.ONE.")
	assert_approx(board_ui.get_cell_ui(4, 2).get_mark_label().modulate.a, 1.0, 0.001, "Reset keeps MarkLabel alpha at 1.0.")


func _assert_bundled_font(font: Font, label: String, glyphs: Array[String]) -> void:
	assert_not_null(font, "%s must not be null." % label)
	assert_false(font is SystemFont, "%s must not be SystemFont." % label)
	assert_true(font is FontVariation, "%s must be FontVariation." % label)
	if font == null or not (font is FontVariation):
		return

	var fv: FontVariation = font as FontVariation
	assert_not_null(fv.base_font, "%s must set base_font." % label)
	if fv.base_font != null:
		assert_eq(fv.base_font.resource_path, "res://assets/fonts/DejaVuSans.ttf", "%s base font path." % label)

	var fb_paths: Array[String] = []
	for fb: Font in fv.fallbacks:
		if fb != null:
			fb_paths.append(fb.resource_path)
	assert_contains(fb_paths, "res://assets/fonts/NotoSansSymbols-Regular.ttf", "%s must fallback to NotoSansSymbols." % label)
	assert_contains(fb_paths, "res://assets/fonts/DejaVuSans.ttf", "%s must fallback to DejaVuSans." % label)

	for ch: String in glyphs:
		assert_true(fv.has_char(ord(ch)), "%s must contain glyph '%s'." % [label, ch])
