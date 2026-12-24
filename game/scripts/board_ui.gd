class_name BoardUI
extends AspectRatioContainer

## Responsive 1:1 portrait 9x9 Ultimate Tic-Tac-Toe board widget composed of an
## OuterFrame (4px #ffffff border), a 3x3 MacroGrid (6px dividers) with 9 SubBoardUI
## nodes, and 81 CellUI tap targets (2px micro dividers). Emits cell_pressed only
## when interactive and the move is legal on the bound UltimateBoard.

signal cell_pressed(sub_board_index: int, cell_index: int)

const OUTER_BORDER_WIDTH: int = 4
const MACRO_GRID_SEPARATION: int = 6

const WIN_LINE_SETTLE_DELAY: float = 0.25
const WIN_LINE_DRAW_DURATION: float = 0.45
const WIN_PULSE_STAGGER_DELAY: float = 0.11
const WIN_LINE_EXTEND_FACTOR: float = 0.38
const COLOR_WIN_LINE_SHADOW: Color = Color(0.0, 0.0, 0.0, 0.65)

var _outer_frame: PanelContainer = null
var _macro_grid: GridContainer = null
var _win_line_overlay: Control = null
var _sub_boards: Array[SubBoardUI] = []
var _bound_board: UltimateBoard = null
var _interactive: bool = true
var _is_initialized: bool = false

var _win_line_indices: Array[int] = []
var _win_line_progress: float = 0.0
var _win_line_tween: Tween = null
var _is_win_line_animating: bool = false
var _win_line_animation_count: int = 0

var _last_synced_board_ref: UltimateBoard = null
var _last_synced_move_count: int = -1
var _last_synced_match_status: int = -1


func _ready() -> void:
	_ensure_initialized()
	refresh_from_board()


func _exit_tree() -> void:
	_stop_win_line_animation()


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED and _is_initialized:
		if _win_line_overlay != null and _win_line_overlay.visible:
			_win_line_overlay.queue_redraw()


func _ensure_initialized() -> void:
	if _is_initialized:
		return
	_is_initialized = true

	ratio = 1.0
	stretch_mode = AspectRatioContainer.STRETCH_FIT
	alignment_horizontal = AspectRatioContainer.ALIGNMENT_CENTER
	alignment_vertical = AspectRatioContainer.ALIGNMENT_CENTER

	_outer_frame = get_node_or_null("OuterFrame") as PanelContainer
	if _outer_frame == null:
		push_error("BoardUI: Missing required child PanelContainer 'OuterFrame'.")
		return

	var outer_style: StyleBoxFlat = StyleBoxFlat.new()
	outer_style.draw_center = true
	outer_style.bg_color = ThemeConstants.COLOR_FOREGROUND
	outer_style.border_color = ThemeConstants.COLOR_FOREGROUND
	outer_style.border_width_left = OUTER_BORDER_WIDTH
	outer_style.border_width_top = OUTER_BORDER_WIDTH
	outer_style.border_width_right = OUTER_BORDER_WIDTH
	outer_style.border_width_bottom = OUTER_BORDER_WIDTH
	outer_style.corner_radius_top_left = 0
	outer_style.corner_radius_top_right = 0
	outer_style.corner_radius_bottom_right = 0
	outer_style.corner_radius_bottom_left = 0
	outer_style.content_margin_left = float(OUTER_BORDER_WIDTH)
	outer_style.content_margin_top = float(OUTER_BORDER_WIDTH)
	outer_style.content_margin_right = float(OUTER_BORDER_WIDTH)
	outer_style.content_margin_bottom = float(OUTER_BORDER_WIDTH)
	_outer_frame.add_theme_stylebox_override("panel", outer_style)

	_macro_grid = _outer_frame.get_node_or_null("MacroGrid") as GridContainer
	if _macro_grid == null:
		push_error("BoardUI: Missing required child GridContainer 'OuterFrame/MacroGrid'.")
		return

	_macro_grid.columns = UltimateBoard.BOARD_SIZE
	_macro_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_macro_grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_macro_grid.add_theme_constant_override("h_separation", MACRO_GRID_SEPARATION)
	_macro_grid.add_theme_constant_override("v_separation", MACRO_GRID_SEPARATION)

	_sub_boards.clear()
	for child: Node in _macro_grid.get_children():
		var sub_ui: SubBoardUI = child as SubBoardUI
		if sub_ui == null:
			continue
		var idx: int = _sub_boards.size()
		sub_ui.configure(idx)
		if not sub_ui.cell_selected.is_connected(_on_cell_clicked):
			sub_ui.cell_selected.connect(_on_cell_clicked)
		_sub_boards.append(sub_ui)

	_win_line_overlay = _outer_frame.get_node_or_null("WinLineOverlay") as Control
	if _win_line_overlay != null:
		_win_line_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_win_line_overlay.custom_minimum_size = Vector2.ZERO
		_win_line_overlay.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_win_line_overlay.size_flags_vertical = Control.SIZE_EXPAND_FILL
		_win_line_overlay.visible = false
		if not _win_line_overlay.draw.is_connected(_on_win_line_overlay_draw):
			_win_line_overlay.draw.connect(_on_win_line_overlay_draw)
	else:
		push_error("BoardUI: Missing required child Control 'OuterFrame/WinLineOverlay'.")


## Stores the UltimateBoard model reference, suppresses bulk animations, clears
## any active celebration tweens, and refreshes all visual cues immediately.
func bind_board(board: UltimateBoard) -> void:
	_ensure_initialized()
	_bound_board = board
	_last_synced_board_ref = null
	_last_synced_move_count = -1
	_last_synced_match_status = -1
	_stop_all_child_animations()
	clear_win_line()
	refresh_from_board()


## Synchronizes all 9 sub-boards, 81 cell marks, active-target illumination,
## inactive dimming, last-move indicator, and macro win highlights from the bound
## UltimateBoard. Safely resets visual highlights if no board is bound.
func refresh_from_board() -> void:
	_ensure_initialized()
	if _bound_board == null:
		_last_synced_board_ref = null
		_last_synced_move_count = -1
		_last_synced_match_status = -1
		_stop_all_child_animations()
		clear_win_line()
		for sub_ui: SubBoardUI in _sub_boards:
			sub_ui.apply_state(UltimateBoard.OPEN, false, false, false, false, false)
		return

	var is_same_board: bool = (_last_synced_board_ref == _bound_board)
	var prev_move_count: int = _last_synced_move_count
	var prev_match_status: int = _last_synced_match_status
	var cur_move_count: int = _bound_board.move_count
	var cur_match_status: int = int(_bound_board.match_status)

	var is_reset_or_undo: bool = (is_same_board and prev_move_count >= 0 and cur_move_count < prev_move_count)
	var is_bulk_jump: bool = ((not is_same_board) or prev_move_count < 0 or cur_move_count > prev_move_count + 1)
	var allow_animation: bool = (is_same_board and prev_move_count >= 0 and cur_move_count == prev_move_count + 1)

	if is_reset_or_undo or is_bulk_jump:
		_stop_all_child_animations()

	var match_in_progress: bool = (_bound_board.match_status == UltimateBoard.MatchStatus.IN_PROGRESS)
	var is_won: bool = (
		_bound_board.match_status == UltimateBoard.MatchStatus.MATCH_WON_X
		or _bound_board.match_status == UltimateBoard.MatchStatus.MATCH_WON_O
	)
	var active_target: int = _bound_board.active_target_board

	for sub_idx: int in range(_sub_boards.size()):
		var sub_state: int = _bound_board.get_sub_board_state(sub_idx)
		var is_active_target: bool = false
		if match_in_progress and sub_state == UltimateBoard.OPEN:
			if active_target == UltimateBoard.FREE_MOVE or active_target == sub_idx:
				is_active_target = true

		var is_winning_sub: bool = is_won and _bound_board.winning_macro_line.has(sub_idx)
		_sub_boards[sub_idx].apply_from_board(
			_bound_board,
			is_active_target,
			is_winning_sub,
			_interactive,
			allow_animation
		)

	var has_win_line: bool = (is_won and _bound_board.winning_macro_line.size() == 3)
	if has_win_line:
		if allow_animation and prev_match_status == int(UltimateBoard.MatchStatus.IN_PROGRESS):
			_start_win_line_animation(_bound_board.winning_macro_line)
		elif is_bulk_jump or is_reset_or_undo or not _arrays_equal(_win_line_indices, _bound_board.winning_macro_line):
			_show_static_win_line(_bound_board.winning_macro_line)
	else:
		clear_win_line()

	_last_synced_board_ref = _bound_board
	_last_synced_move_count = cur_move_count
	_last_synced_match_status = cur_match_status


## Clears the winning macro strike line overlay and stops any celebration tween.
func clear_win_line() -> void:
	_stop_win_line_animation()
	_win_line_indices.clear()
	_win_line_progress = 0.0
	if _win_line_overlay != null:
		_win_line_overlay.visible = false
		_win_line_overlay.queue_redraw()


func _show_static_win_line(line_indices: Array[int]) -> void:
	_stop_win_line_animation()
	_win_line_indices = line_indices.duplicate()
	_win_line_progress = 1.0
	if _win_line_overlay != null:
		_win_line_overlay.visible = true
		_win_line_overlay.queue_redraw()


func _start_win_line_animation(line_indices: Array[int]) -> void:
	_stop_win_line_animation()
	_win_line_indices = line_indices.duplicate()
	_win_line_animation_count += 1

	for i: int in range(_win_line_indices.size()):
		var sub_ui: SubBoardUI = get_sub_board_ui(_win_line_indices[i])
		if sub_ui != null:
			sub_ui.play_win_pulse(WIN_LINE_SETTLE_DELAY + float(i) * WIN_PULSE_STAGGER_DELAY)

	if _win_line_overlay != null:
		_win_line_overlay.visible = true

	if not is_inside_tree():
		_win_line_progress = 1.0
		_is_win_line_animating = false
		if _win_line_overlay != null:
			_win_line_overlay.queue_redraw()
		return

	_win_line_progress = 0.0
	_is_win_line_animating = true
	if _win_line_overlay != null:
		_win_line_overlay.queue_redraw()

	var tween: Tween = create_tween()
	if tween == null:
		_win_line_progress = 1.0
		_is_win_line_animating = false
		if _win_line_overlay != null:
			_win_line_overlay.queue_redraw()
		return
	_win_line_tween = tween
	tween.set_parallel(false)
	tween.tween_interval(WIN_LINE_SETTLE_DELAY)
	tween.tween_method(_set_win_line_progress, 0.0, 1.0, WIN_LINE_DRAW_DURATION).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_callback(_on_win_line_tween_finished)


func _stop_win_line_animation() -> void:
	if _win_line_tween != null and is_instance_valid(_win_line_tween):
		_win_line_tween.kill()
	_win_line_tween = null
	_is_win_line_animating = false


func _stop_all_child_animations() -> void:
	for sub_ui: SubBoardUI in _sub_boards:
		sub_ui.reset_animations()


func _set_win_line_progress(value: float) -> void:
	_win_line_progress = clampf(value, 0.0, 1.0)
	if _win_line_overlay != null:
		_win_line_overlay.queue_redraw()


func _on_win_line_tween_finished() -> void:
	_win_line_tween = null
	_is_win_line_animating = false
	_win_line_progress = 1.0
	if _win_line_overlay != null:
		_win_line_overlay.queue_redraw()


func _on_win_line_overlay_draw() -> void:
	if _win_line_overlay == null:
		return
	if _win_line_indices.size() != 3 or _win_line_progress <= 0.0:
		return
	var overlay_size: Vector2 = _win_line_overlay.size
	if overlay_size.x <= 0.0 or overlay_size.y <= 0.0:
		return

	var start_center: Vector2 = _get_sub_board_center_in_overlay(_win_line_indices[0], overlay_size)
	var end_center: Vector2 = _get_sub_board_center_in_overlay(_win_line_indices[2], overlay_size)
	var delta_vec: Vector2 = end_center - start_center
	if delta_vec.length_squared() <= 0.001:
		return

	var dir: Vector2 = delta_vec.normalized()
	var board_min: float = minf(overlay_size.x, overlay_size.y)
	var extend: float = (board_min / float(UltimateBoard.BOARD_SIZE)) * WIN_LINE_EXTEND_FACTOR
	var p_start: Vector2 = start_center - dir * extend
	var p_full_end: Vector2 = end_center + dir * extend
	var p_end: Vector2 = p_start.lerp(p_full_end, clampf(_win_line_progress, 0.0, 1.0))

	var core_w: float = clampf(board_min * 0.016, 6.0, 14.0)
	var accent_w: float = core_w + clampf(board_min * 0.020, 8.0, 16.0)
	var ink_w: float = accent_w + clampf(board_min * 0.018, 6.0, 14.0)
	var shadow_offset: Vector2 = Vector2(4.0, 5.0)

	_draw_win_line_stroke(p_start + shadow_offset, p_end + shadow_offset, ink_w, COLOR_WIN_LINE_SHADOW)
	_draw_win_line_stroke(p_start, p_end, ink_w, ThemeConstants.COLOR_PANEL_BG)
	_draw_win_line_stroke(p_start, p_end, accent_w, ThemeConstants.COLOR_WIN_LINE_HIGHLIGHT)
	_draw_win_line_stroke(p_start, p_end, core_w, ThemeConstants.COLOR_FOREGROUND)


func _draw_win_line_stroke(from_pos: Vector2, to_pos: Vector2, width: float, color: Color) -> void:
	_win_line_overlay.draw_line(from_pos, to_pos, color, width, true)
	var cap_radius: float = width * 0.5
	_win_line_overlay.draw_circle(from_pos, cap_radius, color)
	_win_line_overlay.draw_circle(to_pos, cap_radius, color)


func _get_sub_board_center_in_overlay(sub_idx: int, overlay_size: Vector2) -> Vector2:
	var sub_ui: SubBoardUI = get_sub_board_ui(sub_idx)
	if sub_ui != null and sub_ui.size.x > 0.0 and sub_ui.size.y > 0.0:
		return sub_ui.position + sub_ui.size * 0.5
	var row: int = int(floor(float(sub_idx) / float(UltimateBoard.BOARD_SIZE)))
	var col: int = sub_idx % UltimateBoard.BOARD_SIZE
	var cell_w: float = maxf((overlay_size.x - float(MACRO_GRID_SEPARATION * (UltimateBoard.BOARD_SIZE - 1))) / float(UltimateBoard.BOARD_SIZE), 0.0)
	var cell_h: float = maxf((overlay_size.y - float(MACRO_GRID_SEPARATION * (UltimateBoard.BOARD_SIZE - 1))) / float(UltimateBoard.BOARD_SIZE), 0.0)
	return Vector2(
		float(col) * (cell_w + float(MACRO_GRID_SEPARATION)) + cell_w * 0.5,
		float(row) * (cell_h + float(MACRO_GRID_SEPARATION)) + cell_h * 0.5
	)


func _arrays_equal(a: Array[int], b: Array[int]) -> bool:
	if a.size() != b.size():
		return false
	for i: int in range(a.size()):
		if a[i] != b[i]:
			return false
	return true


## Locks or unlocks user input across the entire board without destroying visuals.
func set_interactive(enabled: bool) -> void:
	_ensure_initialized()
	if _interactive == enabled:
		return
	_interactive = enabled
	refresh_from_board()


## Returns true if BoardUI currently accepts player input on legal moves.
func is_interactive() -> bool:
	return _interactive


## Returns the currently bound UltimateBoard model, or null if unbound.
func get_bound_board() -> UltimateBoard:
	return _bound_board


## Returns the SubBoardUI at macro index `sub_board_index` (0..8), or null if out of bounds.
func get_sub_board_ui(sub_board_index: int) -> SubBoardUI:
	_ensure_initialized()
	if sub_board_index < 0 or sub_board_index >= _sub_boards.size():
		return null
	return _sub_boards[sub_board_index]


## Returns the CellUI at `(sub_board_index, cell_index)`, or null if out of bounds.
func get_cell_ui(sub_board_index: int, cell_index: int) -> CellUI:
	var sub_ui: SubBoardUI = get_sub_board_ui(sub_board_index)
	if sub_ui == null:
		return null
	return sub_ui.get_cell_ui(cell_index)


## Returns the OuterFrame PanelContainer enforcing the 4px #ffffff outer border.
func get_outer_frame() -> PanelContainer:
	_ensure_initialized()
	return _outer_frame


## Returns the 3x3 MacroGrid container holding all 9 SubBoardUI nodes.
func get_macro_grid() -> GridContainer:
	_ensure_initialized()
	return _macro_grid


## Returns the non-interactive WinLineOverlay control layered above MacroGrid.
func get_win_line_overlay() -> Control:
	_ensure_initialized()
	return _win_line_overlay


## Returns the current winning strike line sweep progress (0.0..1.0).
func get_win_line_progress() -> float:
	return _win_line_progress


## Returns a copy of the active winning macro line sub-board indices.
func get_win_line_indices() -> Array[int]:
	return _win_line_indices.duplicate()


## Returns true while a live winning strike line tween is actively running.
func is_win_line_animating() -> bool:
	return _is_win_line_animating


## Returns the total number of live win-line celebration animations started.
func get_win_line_animation_count() -> int:
	return _win_line_animation_count


## Computes the square 1:1 board footprint and integer sub-board/cell pixel
## dimensions matching Godot's AspectRatioContainer and GridContainer allocation.
static func calculate_board_layout(container_size: Vector2) -> Dictionary:
	var side: float = maxf(minf(container_size.x, container_size.y), 0.0)
	var macro_inner: float = maxf(side - float(OUTER_BORDER_WIDTH * 2), 0.0)
	var macro_cells_span: float = maxf(macro_inner - float(MACRO_GRID_SEPARATION * (UltimateBoard.BOARD_SIZE - 1)), 0.0)
	var sub_side: int = int(floor(macro_cells_span / float(UltimateBoard.BOARD_SIZE)))
	var micro_inner: float = maxf(float(sub_side) - float(SubBoardUI.FRAME_BORDER_WIDTH * 2), 0.0)
	var micro_cells_span: float = maxf(micro_inner - float(SubBoardUI.MICRO_GRID_SEPARATION * (UltimateBoard.BOARD_SIZE - 1)), 0.0)
	var cell_side: int = int(floor(micro_cells_span / float(UltimateBoard.BOARD_SIZE)))
	return {
		"board_side": side,
		"sub_board_side": sub_side,
		"cell_side": cell_side,
	}


func _on_cell_clicked(sub_board_index: int, cell_index: int) -> void:
	if not _interactive:
		return
	if _bound_board == null:
		return
	if not _bound_board.is_valid_move(sub_board_index, cell_index):
		return
	cell_pressed.emit(sub_board_index, cell_index)
