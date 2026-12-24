class_name SubBoardUI
extends PanelContainer

## Macro 3x3 sub-board container hosting a 3x3 MicroGrid of 9 CellUI buttons
## and a non-interactive StampOverlay rendering 1930s rubber-hose X/O stamps or
## a DRAW badge while keeping underlying micro cells faintly visible.

signal cell_selected(sub_board_index: int, cell_index: int)

const FRAME_BORDER_WIDTH: int = 4
const MICRO_GRID_SEPARATION: int = 2
const CLOSED_MICRO_ALPHA: float = 0.28
const OPEN_MICRO_ALPHA: float = 1.0

const COLOR_MICRO_DIVIDER_ACTIVE: Color = Color("#78787e")
const COLOR_MICRO_DIVIDER_INACTIVE: Color = Color("#26262a")
const COLOR_MICRO_DIVIDER_WIN: Color = Color("#b86814")
const COLOR_STAMP_BACKDROP_WON: Color = Color(0.055, 0.055, 0.063, 0.30)
const COLOR_STAMP_BACKDROP_DRAW: Color = Color(0.055, 0.055, 0.063, 0.44)
const COLOR_STAMP_SHADOW: Color = Color(0.0, 0.0, 0.0, 0.60)
const COLOR_DRAW_BADGE_TEXT: Color = Color("#e0e0e0")

const DRAW_FONT_MIN: int = 12
const DRAW_FONT_MAX: int = 38
const DRAW_FONT_SCALE: float = 0.145
const STAMP_ARC_SEGMENTS: int = 64

const STAMP_DELAY_SECONDS: float = 0.09
const STAMP_START_SCALE: float = 1.38
const STAMP_UNDERSHOOT_SCALE: float = 0.93
const STAMP_SLAM_DURATION: float = 0.14
const STAMP_SETTLE_DURATION: float = 0.17
const MICRO_DIM_DURATION: float = 0.24
const WIN_PULSE_PEAK_SCALE: float = 1.12
const WIN_PULSE_UP_DURATION: float = 0.11
const WIN_PULSE_DOWN_DURATION: float = 0.13
const COLOR_WIN_BORDER_PULSE: Color = Color("#ffffff")

@export var sub_board_index: int = 0

var _micro_grid: GridContainer = null
var _stamp_overlay: Control = null
var _stamp_label: Label = null
var _cells: Array[CellUI] = []
var _panel_style: StyleBoxFlat = null
var _stamp_font: FontVariation = null

var _sub_board_state: int = UltimateBoard.OPEN
var _is_active_target: bool = false
var _is_winning_sub_board: bool = false
var _match_in_progress: bool = true
var _board_interactive: bool = true
var _is_initialized: bool = false

var _stamp_scale: float = 1.0
var _stamp_alpha: float = 0.0
var _win_pulse_scale: float = 1.0
var _stamp_tween: Tween = null
var _win_pulse_tween: Tween = null
var _is_stamp_animating: bool = false
var _is_win_pulse_animating: bool = false
var _stamp_animation_count: int = 0
var _win_pulse_count: int = 0


func _ready() -> void:
	_ensure_initialized()
	_update_draw_label_font_size()
	_update_stamp_label_pivot()


func _exit_tree() -> void:
	_stop_stamp_animation(false)
	_stop_win_pulse_animation(false)


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED and _is_initialized:
		_update_draw_label_font_size()
		_update_stamp_label_pivot()
		if _stamp_overlay != null:
			_stamp_overlay.queue_redraw()


func _ensure_initialized() -> void:
	if _is_initialized:
		return
	_is_initialized = true

	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL

	_panel_style = StyleBoxFlat.new()
	_panel_style.draw_center = true
	_panel_style.bg_color = COLOR_MICRO_DIVIDER_INACTIVE
	_panel_style.border_color = ThemeConstants.COLOR_INACTIVE_SUBBOARD
	_panel_style.border_width_left = FRAME_BORDER_WIDTH
	_panel_style.border_width_top = FRAME_BORDER_WIDTH
	_panel_style.border_width_right = FRAME_BORDER_WIDTH
	_panel_style.border_width_bottom = FRAME_BORDER_WIDTH
	_panel_style.corner_radius_top_left = 0
	_panel_style.corner_radius_top_right = 0
	_panel_style.corner_radius_bottom_right = 0
	_panel_style.corner_radius_bottom_left = 0
	_panel_style.content_margin_left = float(FRAME_BORDER_WIDTH)
	_panel_style.content_margin_top = float(FRAME_BORDER_WIDTH)
	_panel_style.content_margin_right = float(FRAME_BORDER_WIDTH)
	_panel_style.content_margin_bottom = float(FRAME_BORDER_WIDTH)
	add_theme_stylebox_override("panel", _panel_style)

	_micro_grid = get_node_or_null("MicroGrid") as GridContainer
	if _micro_grid == null:
		push_error("SubBoardUI: Missing required child GridContainer 'MicroGrid'.")
		return
	_micro_grid.columns = UltimateBoard.BOARD_SIZE
	_micro_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_micro_grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_micro_grid.add_theme_constant_override("h_separation", MICRO_GRID_SEPARATION)
	_micro_grid.add_theme_constant_override("v_separation", MICRO_GRID_SEPARATION)

	_cells.clear()
	for child: Node in _micro_grid.get_children():
		var cell: CellUI = child as CellUI
		if cell == null:
			continue
		var local_idx: int = _cells.size()
		cell.configure(sub_board_index, local_idx)
		if not cell.cell_clicked.is_connected(_on_cell_clicked):
			cell.cell_clicked.connect(_on_cell_clicked)
		_cells.append(cell)

	_stamp_overlay = get_node_or_null("StampOverlay") as Control
	if _stamp_overlay != null:
		_stamp_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_stamp_overlay.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_stamp_overlay.size_flags_vertical = Control.SIZE_EXPAND_FILL
		if not _stamp_overlay.draw.is_connected(_on_stamp_overlay_draw):
			_stamp_overlay.draw.connect(_on_stamp_overlay_draw)

		_stamp_label = _stamp_overlay.get_node_or_null("StampLabel") as Label
		if _stamp_label != null:
			_stamp_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_stamp_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			_stamp_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			_stamp_font = ThemeConstants.create_bold_font()
			_stamp_label.add_theme_font_override("font", _stamp_font)
			_stamp_label.add_theme_color_override("font_color", COLOR_DRAW_BADGE_TEXT)
			_update_draw_label_font_size()
			_update_stamp_label_pivot()
	else:
		push_error("SubBoardUI: Missing required child Control 'StampOverlay'.")


## Assigns this sub-board's row-major macro index (0..8) and updates child cells.
func configure(index: int) -> void:
	sub_board_index = index
	_ensure_initialized()
	for i: int in range(_cells.size()):
		_cells[i].configure(sub_board_index, i)


## Updates frame highlight, dimming, stamp overlay, and all 9 child CellUI states.
## When `allow_animation` is true, newly placed marks pop in immediately and a
## newly closed sub-board plays its staggered rubber-hose stamp thump.
func apply_from_board(
	board: UltimateBoard,
	is_active_target: bool,
	is_winning_sub_board: bool,
	board_interactive: bool,
	allow_animation: bool = false
) -> void:
	_ensure_initialized()
	if board == null:
		return

	var prev_state: int = _sub_board_state
	var state: int = board.get_sub_board_state(sub_board_index)
	var match_in_progress: bool = (board.match_status == UltimateBoard.MatchStatus.IN_PROGRESS)
	var lm_sub: int = int(board.last_move.get("sub_board", UltimateBoard.UNSET_INDEX))
	var lm_cell: int = int(board.last_move.get("cell", UltimateBoard.UNSET_INDEX))

	_sub_board_state = state
	_is_active_target = is_active_target and match_in_progress and state == UltimateBoard.OPEN
	_is_winning_sub_board = is_winning_sub_board
	_match_in_progress = match_in_progress
	_board_interactive = board_interactive

	var animate_stamp: bool = (allow_animation and prev_state == UltimateBoard.OPEN and state != UltimateBoard.OPEN)
	_apply_frame_and_stamp(animate_stamp, prev_state != state)

	var is_closed: bool = (state != UltimateBoard.OPEN)
	for cell_idx: int in range(_cells.size()):
		var mark: int = board.get_cell(sub_board_index, cell_idx)
		var is_last_move: bool = (lm_sub == sub_board_index and lm_cell == cell_idx)
		var is_playable: bool = (
			_board_interactive
			and _match_in_progress
			and _is_active_target
			and (not is_closed)
			and (mark == UltimateBoard.EMPTY)
		)
		_cells[cell_idx].apply_state(
			mark,
			is_last_move,
			is_playable,
			_is_active_target,
			_is_winning_sub_board,
			is_closed,
			allow_animation
		)


## Updates sub-board frame and stamp visuals directly without touching cell marks.
func apply_state(
	sub_board_state: int,
	is_active_target: bool,
	is_winning_sub_board: bool,
	match_in_progress: bool,
	board_interactive: bool,
	allow_animation: bool = false
) -> void:
	_ensure_initialized()
	var prev_state: int = _sub_board_state
	_sub_board_state = sub_board_state
	_is_active_target = is_active_target and match_in_progress and sub_board_state == UltimateBoard.OPEN
	_is_winning_sub_board = is_winning_sub_board
	_match_in_progress = match_in_progress
	_board_interactive = board_interactive
	var animate_stamp: bool = (allow_animation and prev_state == UltimateBoard.OPEN and sub_board_state != UltimateBoard.OPEN)
	_apply_frame_and_stamp(animate_stamp, prev_state != sub_board_state)


func _apply_frame_and_stamp(animate_stamp: bool = false, state_changed: bool = true) -> void:
	# GridContainer children must always stay visible to preserve 3x3 positions.
	visible = true

	var border_color: Color = ThemeConstants.COLOR_INACTIVE_SUBBOARD
	var divider_color: Color = COLOR_MICRO_DIVIDER_INACTIVE
	if _is_winning_sub_board:
		border_color = ThemeConstants.COLOR_WIN_LINE_HIGHLIGHT
		divider_color = COLOR_MICRO_DIVIDER_WIN
	elif _is_active_target:
		border_color = ThemeConstants.COLOR_ACTIVE_BOARD_HIGHLIGHT
		divider_color = COLOR_MICRO_DIVIDER_ACTIVE

	if not _is_win_pulse_animating:
		_panel_style.border_color = border_color
	_panel_style.bg_color = divider_color

	var is_closed: bool = (_sub_board_state != UltimateBoard.OPEN)
	if _stamp_overlay != null:
		_stamp_overlay.visible = is_closed
		_stamp_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if _stamp_label != null:
			_stamp_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
			if _sub_board_state == UltimateBoard.DRAW:
				_stamp_label.text = "DRAW"
				_stamp_label.visible = true
			else:
				_stamp_label.text = ""
				_stamp_label.visible = false
		_update_draw_label_font_size()
		_update_stamp_label_pivot()

	if animate_stamp and is_closed:
		play_stamp_animation()
	elif not is_closed:
		_stop_stamp_animation(true)
	elif state_changed:
		_stop_stamp_animation(true)
	elif _stamp_overlay != null:
		_stamp_overlay.queue_redraw()


## Plays the staggered 1930s rubber-hose capture/draw stamp thump animation while
## smoothly dimming MicroGrid from 1.0 to 0.28. Snaps cleanly when detached.
func play_stamp_animation() -> void:
	_ensure_initialized()
	_stop_stamp_animation(false)
	if _sub_board_state == UltimateBoard.OPEN:
		return

	_stamp_animation_count += 1
	_update_stamp_label_pivot()

	if not is_inside_tree():
		_stamp_scale = 1.0
		_stamp_alpha = 1.0
		_is_stamp_animating = false
		if _micro_grid != null:
			_micro_grid.modulate = Color(1.0, 1.0, 1.0, CLOSED_MICRO_ALPHA)
		_sync_stamp_visual_transforms()
		return

	_is_stamp_animating = true
	_stamp_scale = STAMP_START_SCALE
	_stamp_alpha = 0.0
	if _micro_grid != null:
		_micro_grid.modulate = Color(1.0, 1.0, 1.0, OPEN_MICRO_ALPHA)
	_sync_stamp_visual_transforms()

	var tween: Tween = create_tween()
	if tween == null:
		_stop_stamp_animation(true)
		return
	_stamp_tween = tween
	tween.set_parallel(false)
	# Brief stagger lets the 3rd micro X/O mark pop before the stamp slams down.
	tween.tween_interval(STAMP_DELAY_SECONDS)
	tween.tween_method(_set_stamp_scale, STAMP_START_SCALE, STAMP_UNDERSHOOT_SCALE, STAMP_SLAM_DURATION).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_method(_set_stamp_alpha, 0.0, 1.0, STAMP_SLAM_DURATION).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	if _micro_grid != null:
		tween.parallel().tween_property(_micro_grid, "modulate:a", CLOSED_MICRO_ALPHA, MICRO_DIM_DURATION).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_method(_set_stamp_scale, STAMP_UNDERSHOOT_SCALE, 1.0, STAMP_SETTLE_DURATION).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	tween.tween_callback(_on_stamp_tween_finished)


## Sequentially pulses a winning macro sub-board's stamp and frame border color
## without changing panel widths or container minimum dimensions.
func play_win_pulse(delay_seconds: float = 0.0) -> void:
	_ensure_initialized()
	_stop_win_pulse_animation(false)
	if not _is_winning_sub_board:
		return

	_win_pulse_count += 1
	_update_stamp_label_pivot()

	if not is_inside_tree():
		_win_pulse_scale = 1.0
		_is_win_pulse_animating = false
		_panel_style.border_color = ThemeConstants.COLOR_WIN_LINE_HIGHLIGHT
		_sync_stamp_visual_transforms()
		return

	_is_win_pulse_animating = true
	var tween: Tween = create_tween()
	if tween == null:
		_stop_win_pulse_animation(true)
		return
	_win_pulse_tween = tween
	tween.set_parallel(false)
	if delay_seconds > 0.0:
		tween.tween_interval(delay_seconds)
	tween.tween_method(_set_win_pulse_scale, 1.0, WIN_PULSE_PEAK_SCALE, WIN_PULSE_UP_DURATION).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_method(_set_border_color, ThemeConstants.COLOR_WIN_LINE_HIGHLIGHT, COLOR_WIN_BORDER_PULSE, WIN_PULSE_UP_DURATION).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_method(_set_win_pulse_scale, WIN_PULSE_PEAK_SCALE, 1.0, WIN_PULSE_DOWN_DURATION).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	tween.parallel().tween_method(_set_border_color, COLOR_WIN_BORDER_PULSE, ThemeConstants.COLOR_WIN_LINE_HIGHLIGHT, WIN_PULSE_DOWN_DURATION).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	tween.tween_callback(_on_win_pulse_finished)


## Cancels any active stamp, pulse, and child cell mark animations and snaps to rest.
func reset_animations() -> void:
	_stop_stamp_animation(true)
	_stop_win_pulse_animation(true)
	for cell: CellUI in _cells:
		cell.reset_animations()


func _stop_stamp_animation(snap_to_rest: bool = true) -> void:
	if _stamp_tween != null and is_instance_valid(_stamp_tween):
		_stamp_tween.kill()
	_stamp_tween = null
	_is_stamp_animating = false
	if snap_to_rest:
		var is_closed: bool = (_sub_board_state != UltimateBoard.OPEN)
		_stamp_scale = 1.0
		_stamp_alpha = 1.0 if is_closed else 0.0
		if _micro_grid != null:
			var target_alpha: float = CLOSED_MICRO_ALPHA if is_closed else OPEN_MICRO_ALPHA
			_micro_grid.modulate = Color(1.0, 1.0, 1.0, target_alpha)
		_sync_stamp_visual_transforms()


func _stop_win_pulse_animation(snap_to_rest: bool = true) -> void:
	if _win_pulse_tween != null and is_instance_valid(_win_pulse_tween):
		_win_pulse_tween.kill()
	_win_pulse_tween = null
	_is_win_pulse_animating = false
	if snap_to_rest:
		_win_pulse_scale = 1.0
		if _panel_style != null:
			var border_color: Color = ThemeConstants.COLOR_INACTIVE_SUBBOARD
			if _is_winning_sub_board:
				border_color = ThemeConstants.COLOR_WIN_LINE_HIGHLIGHT
			elif _is_active_target:
				border_color = ThemeConstants.COLOR_ACTIVE_BOARD_HIGHLIGHT
			_panel_style.border_color = border_color
		_sync_stamp_visual_transforms()


func _on_stamp_tween_finished() -> void:
	_stamp_tween = null
	_is_stamp_animating = false
	_stamp_scale = 1.0
	_stamp_alpha = 1.0 if _sub_board_state != UltimateBoard.OPEN else 0.0
	if _micro_grid != null and _sub_board_state != UltimateBoard.OPEN:
		_micro_grid.modulate = Color(1.0, 1.0, 1.0, CLOSED_MICRO_ALPHA)
	_sync_stamp_visual_transforms()


func _on_win_pulse_finished() -> void:
	_win_pulse_tween = null
	_is_win_pulse_animating = false
	_win_pulse_scale = 1.0
	if _panel_style != null and _is_winning_sub_board:
		_panel_style.border_color = ThemeConstants.COLOR_WIN_LINE_HIGHLIGHT
	_sync_stamp_visual_transforms()


func _set_stamp_scale(value: float) -> void:
	_stamp_scale = value
	_sync_stamp_visual_transforms()


func _set_stamp_alpha(value: float) -> void:
	_stamp_alpha = clampf(value, 0.0, 1.0)
	_sync_stamp_visual_transforms()


func _set_win_pulse_scale(value: float) -> void:
	_win_pulse_scale = value
	_sync_stamp_visual_transforms()


func _set_border_color(color: Color) -> void:
	if _panel_style != null:
		_panel_style.border_color = color


func _sync_stamp_visual_transforms() -> void:
	var total_scale: float = _stamp_scale * _win_pulse_scale
	if _stamp_label != null:
		_update_stamp_label_pivot()
		_stamp_label.scale = Vector2(total_scale, total_scale)
		_stamp_label.modulate.a = _stamp_alpha
	if _stamp_overlay != null:
		_stamp_overlay.queue_redraw()


func _update_stamp_label_pivot() -> void:
	if _stamp_label == null:
		return
	var target_size: Vector2 = _stamp_label.size
	if (target_size.x <= 0.0 or target_size.y <= 0.0) and _stamp_overlay != null:
		target_size = _stamp_overlay.size
	if target_size.x <= 0.0 or target_size.y <= 0.0:
		target_size = size
	_stamp_label.pivot_offset = target_size * 0.5


func _update_draw_label_font_size() -> void:
	if _stamp_label == null:
		return
	var min_dim: float = minf(size.x, size.y)
	var font_size: int = 28
	if min_dim > 0.0:
		font_size = clampi(int(round(min_dim * DRAW_FONT_SCALE)), DRAW_FONT_MIN, DRAW_FONT_MAX)
	_stamp_label.add_theme_font_size_override("font_size", font_size)


func _on_stamp_overlay_draw() -> void:
	if _stamp_overlay == null:
		return
	if _stamp_alpha <= 0.0:
		return
	var rect_size: Vector2 = _stamp_overlay.size
	if rect_size.x <= 0.0 or rect_size.y <= 0.0:
		return
	var center: Vector2 = rect_size * 0.5
	var min_dim: float = minf(rect_size.x, rect_size.y)
	var total_scale: float = _stamp_scale * _win_pulse_scale

	if _sub_board_state == UltimateBoard.WON_X:
		_stamp_overlay.draw_rect(Rect2(Vector2.ZERO, rect_size), _with_alpha(COLOR_STAMP_BACKDROP_WON, _stamp_alpha), true)
		_stamp_overlay.draw_set_transform(center, 0.0, Vector2(total_scale, total_scale))
		_draw_rubber_hose_x(Vector2.ZERO, min_dim, _stamp_alpha)
		_stamp_overlay.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	elif _sub_board_state == UltimateBoard.WON_O:
		_stamp_overlay.draw_rect(Rect2(Vector2.ZERO, rect_size), _with_alpha(COLOR_STAMP_BACKDROP_WON, _stamp_alpha), true)
		_stamp_overlay.draw_set_transform(center, 0.0, Vector2(total_scale, total_scale))
		_draw_rubber_hose_o(Vector2.ZERO, min_dim, _stamp_alpha)
		_stamp_overlay.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	elif _sub_board_state == UltimateBoard.DRAW:
		_stamp_overlay.draw_rect(Rect2(Vector2.ZERO, rect_size), _with_alpha(COLOR_STAMP_BACKDROP_DRAW, _stamp_alpha), true)
		_stamp_overlay.draw_set_transform(center, 0.0, Vector2(total_scale, total_scale))
		_draw_draw_badge(Vector2.ZERO, rect_size, _stamp_alpha)
		_stamp_overlay.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _with_alpha(color: Color, alpha_mult: float) -> Color:
	return Color(color.r, color.g, color.b, color.a * clampf(alpha_mult, 0.0, 1.0))


func _draw_rubber_hose_x(center: Vector2, min_dim: float, alpha_mult: float) -> void:
	var half_span: float = min_dim * 0.255
	var core_w: float = maxf(min_dim * 0.145, 8.0)
	var ink_w: float = core_w + maxf(min_dim * 0.06, 4.0)
	var halo_w: float = ink_w + maxf(min_dim * 0.04, 3.0)
	var shadow_offset: Vector2 = Vector2(3.0, 4.0)

	var a1: Vector2 = center + Vector2(-half_span, -half_span)
	var a2: Vector2 = center + Vector2(half_span, half_span)
	var b1: Vector2 = center + Vector2(half_span, -half_span)
	var b2: Vector2 = center + Vector2(-half_span, half_span)

	# Drop shadow pass.
	_draw_rounded_stroke(a1 + shadow_offset, a2 + shadow_offset, ink_w, _with_alpha(COLOR_STAMP_SHADOW, alpha_mult))
	_draw_rounded_stroke(b1 + shadow_offset, b2 + shadow_offset, ink_w, _with_alpha(COLOR_STAMP_SHADOW, alpha_mult))

	# Optional winning-line accent halo.
	if _is_winning_sub_board:
		_draw_rounded_stroke(a1, a2, halo_w, _with_alpha(ThemeConstants.COLOR_WIN_LINE_HIGHLIGHT, alpha_mult))
		_draw_rounded_stroke(b1, b2, halo_w, _with_alpha(ThemeConstants.COLOR_WIN_LINE_HIGHLIGHT, alpha_mult))

	# Chunky 1930s black ink outline pass.
	_draw_rounded_stroke(a1, a2, ink_w, _with_alpha(ThemeConstants.COLOR_PANEL_BG, alpha_mult))
	_draw_rounded_stroke(b1, b2, ink_w, _with_alpha(ThemeConstants.COLOR_PANEL_BG, alpha_mult))

	# Crisp white rubber-hose inner fill pass.
	_draw_rounded_stroke(a1, a2, core_w, _with_alpha(ThemeConstants.COLOR_FOREGROUND, alpha_mult))
	_draw_rounded_stroke(b1, b2, core_w, _with_alpha(ThemeConstants.COLOR_FOREGROUND, alpha_mult))


func _draw_rounded_stroke(from_pos: Vector2, to_pos: Vector2, width: float, color: Color) -> void:
	_stamp_overlay.draw_line(from_pos, to_pos, color, width, true)
	var cap_radius: float = width * 0.5
	_stamp_overlay.draw_circle(from_pos, cap_radius, color)
	_stamp_overlay.draw_circle(to_pos, cap_radius, color)


func _draw_rubber_hose_o(center: Vector2, min_dim: float, alpha_mult: float) -> void:
	var radius: float = min_dim * 0.275
	var core_w: float = maxf(min_dim * 0.135, 8.0)
	var ink_w: float = core_w + maxf(min_dim * 0.06, 4.0)
	var halo_w: float = ink_w + maxf(min_dim * 0.04, 3.0)
	var shadow_offset: Vector2 = Vector2(3.0, 4.0)

	_stamp_overlay.draw_arc(center + shadow_offset, radius, 0.0, TAU, STAMP_ARC_SEGMENTS, _with_alpha(COLOR_STAMP_SHADOW, alpha_mult), ink_w, true)
	if _is_winning_sub_board:
		_stamp_overlay.draw_arc(center, radius, 0.0, TAU, STAMP_ARC_SEGMENTS, _with_alpha(ThemeConstants.COLOR_WIN_LINE_HIGHLIGHT, alpha_mult), halo_w, true)
	_stamp_overlay.draw_arc(center, radius, 0.0, TAU, STAMP_ARC_SEGMENTS, _with_alpha(ThemeConstants.COLOR_PANEL_BG, alpha_mult), ink_w, true)
	_stamp_overlay.draw_arc(center, radius, 0.0, TAU, STAMP_ARC_SEGMENTS, _with_alpha(ThemeConstants.COLOR_FOREGROUND, alpha_mult), core_w, true)


func _draw_draw_badge(center: Vector2, rect_size: Vector2, alpha_mult: float) -> void:
	var badge_w: float = rect_size.x * 0.72
	var badge_h: float = clampf(rect_size.y * 0.28, 28.0, 62.0)
	var badge_pos: Vector2 = center - Vector2(badge_w * 0.5, badge_h * 0.5)
	var badge_rect: Rect2 = Rect2(badge_pos, Vector2(badge_w, badge_h))
	var shadow_rect: Rect2 = Rect2(badge_pos + Vector2(2.0, 3.0), Vector2(badge_w, badge_h))

	_stamp_overlay.draw_rect(shadow_rect, _with_alpha(COLOR_STAMP_SHADOW, alpha_mult), true)
	_stamp_overlay.draw_rect(badge_rect, _with_alpha(ThemeConstants.COLOR_INACTIVE_SUBBOARD, alpha_mult), true)
	_stamp_overlay.draw_rect(badge_rect, _with_alpha(ThemeConstants.COLOR_TEXT_MUTED, alpha_mult), false, 3.0)


func _on_cell_clicked(sub_idx: int, cell_idx: int) -> void:
	cell_selected.emit(sub_idx, cell_idx)


## Returns the child CellUI at `cell_index` (0..8), or null if out of bounds.
func get_cell_ui(cell_index: int) -> CellUI:
	_ensure_initialized()
	if cell_index < 0 or cell_index >= _cells.size():
		return null
	return _cells[cell_index]


## Returns the internal 3x3 MicroGrid container.
func get_micro_grid() -> GridContainer:
	_ensure_initialized()
	return _micro_grid


## Returns the non-interactive StampOverlay control layered above MicroGrid.
func get_stamp_overlay() -> Control:
	_ensure_initialized()
	return _stamp_overlay


## Returns the centered StampLabel inside StampOverlay (used for DRAW and font verification).
func get_stamp_label() -> Label:
	_ensure_initialized()
	return _stamp_label


## Returns the current ownership state rendered by this sub-board.
func get_visual_state() -> int:
	return _sub_board_state


## Returns true if this sub-board currently displays the active target highlight.
func is_highlighted_active() -> bool:
	return _is_active_target


## Returns true if this sub-board currently displays the macro win line highlight.
func is_highlighted_win() -> bool:
	return _is_winning_sub_board


## Returns the current sub-board frame border color for assertions.
func get_frame_border_color() -> Color:
	_ensure_initialized()
	return _panel_style.border_color


## Returns the active bundled FontVariation attached to StampLabel.
func get_stamp_font() -> FontVariation:
	_ensure_initialized()
	return _stamp_font


## Returns the current stamp draw scale multiplier.
func get_stamp_scale() -> float:
	return _stamp_scale


## Returns the current stamp draw alpha multiplier.
func get_stamp_alpha() -> float:
	return _stamp_alpha


## Returns true while a live stamp thump tween is actively running.
func is_stamp_animating() -> bool:
	return _is_stamp_animating


## Returns the total number of live stamp animations triggered on this sub-board.
func get_stamp_animation_count() -> int:
	return _stamp_animation_count


## Returns true while a live winning-line pulse tween is actively running.
func is_win_pulse_animating() -> bool:
	return _is_win_pulse_animating


## Returns the total number of winning-line pulses triggered on this sub-board.
func get_win_pulse_count() -> int:
	return _win_pulse_count
