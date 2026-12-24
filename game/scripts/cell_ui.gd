class_name CellUI
extends Button

## Individual micro cell button (1 of 81) inside a SubBoardUI 3x3 grid.
## Keeps Button.text permanently empty and renders UltimateBoard X/O marks inside
## a full-rect child MarkLabel so GridContainer track sizing never shifts when
## marks are placed. Applies ThemeConstants faux-bold bundled fallback fonts,
## last-move golden highlighting, and strict visual suppression of hover/press
## feedback when unplayable.

signal cell_clicked(sub_board_index: int, cell_index: int)

const COLOR_LAST_MOVE_BG: Color = Color("#2e2305")
const COLOR_DIMMED_MARK: Color = Color("#8e8e94")
const COLOR_CLOSED_MARK: Color = Color("#c8c8cc")
const COLOR_HOVER_BORDER: Color = Color("#ffffff")
const LAST_MOVE_BORDER_WIDTH: int = 4
const HOVER_BORDER_WIDTH: int = 2
const MIN_MARK_FONT_SIZE: int = 14
const MAX_MARK_FONT_SIZE: int = 56
const MARK_FONT_SCALE: float = 0.62

const MARK_POP_START_SCALE: float = 0.30
const MARK_POP_OVERSHOOT_SCALE: float = 1.15
const MARK_POP_UP_DURATION: float = 0.12
const MARK_POP_SETTLE_DURATION: float = 0.08

@export var sub_board_index: int = 0
@export var local_cell_index: int = 0

var _mark: int = UltimateBoard.EMPTY
var _is_last_move: bool = false
var _is_playable: bool = false
var _is_in_active_sub_board: bool = false
var _is_winning_sub_board: bool = false
var _is_sub_board_closed: bool = false
var _is_initialized: bool = false

var _mark_label: Label = null
var _mark_font: FontVariation = null
var _mark_tween: Tween = null
var _is_mark_animating: bool = false
var _mark_pop_count: int = 0
var _style_normal: StyleBoxFlat = null
var _style_hover: StyleBoxFlat = null
var _style_pressed: StyleBoxFlat = null
var _style_disabled: StyleBoxFlat = null


func _ready() -> void:
	_ensure_initialized()
	_update_mark_font_size()
	_update_mark_pivot()


func _exit_tree() -> void:
	_stop_mark_animation(false)


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED and _is_initialized:
		_update_mark_font_size()
		_update_mark_pivot()


func _ensure_initialized() -> void:
	if _is_initialized:
		return
	_is_initialized = true

	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	custom_minimum_size = Vector2(24.0, 24.0)
	text = ""
	flat = false

	_mark_font = ThemeConstants.create_bold_font()
	_mark_label = get_node_or_null("MarkLabel") as Label
	if _mark_label != null:
		_mark_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_mark_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_mark_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_mark_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_mark_label.clip_text = false
		_mark_label.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
		_mark_label.add_theme_font_override("font", _mark_font)
		_update_mark_pivot()
	else:
		push_error("CellUI: Missing required child Label 'MarkLabel'.")

	_style_normal = _create_base_stylebox()
	_style_hover = _create_base_stylebox()
	_style_pressed = _create_base_stylebox()
	_style_disabled = _create_base_stylebox()

	add_theme_stylebox_override("normal", _style_normal)
	add_theme_stylebox_override("hover", _style_hover)
	add_theme_stylebox_override("focus", _style_hover)
	add_theme_stylebox_override("pressed", _style_pressed)
	add_theme_stylebox_override("disabled", _style_disabled)

	if not pressed.is_connected(_on_pressed):
		pressed.connect(_on_pressed)

	_apply_visuals()


func _create_base_stylebox() -> StyleBoxFlat:
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.draw_center = true
	sb.bg_color = ThemeConstants.COLOR_BUTTON_NORMAL
	sb.border_color = ThemeConstants.COLOR_FOREGROUND
	sb.border_width_left = 0
	sb.border_width_top = 0
	sb.border_width_right = 0
	sb.border_width_bottom = 0
	sb.corner_radius_top_left = 0
	sb.corner_radius_top_right = 0
	sb.corner_radius_bottom_right = 0
	sb.corner_radius_bottom_left = 0
	sb.content_margin_left = 0.0
	sb.content_margin_top = 0.0
	sb.content_margin_right = 0.0
	sb.content_margin_bottom = 0.0
	return sb


## Assigns this cell's row-major macro sub-board and micro cell coordinates.
func configure(sub_idx: int, cell_idx: int) -> void:
	sub_board_index = sub_idx
	local_cell_index = cell_idx


## Synchronizes mark display, playability lock, active/dimmed tone, and
## last-move golden highlighting from BoardUI state. When `allow_animation` is
## true and the cell transitions from EMPTY to occupied, plays a snappy 1930s
## rubber-hose pop-in on MarkLabel without altering layout dimensions.
func apply_state(
	mark: int,
	is_last_move: bool,
	is_playable: bool,
	is_in_active_sub_board: bool,
	is_winning_sub_board: bool,
	is_sub_board_closed: bool,
	allow_animation: bool = false
) -> void:
	_ensure_initialized()
	var prev_mark: int = _mark
	_mark = mark
	_is_last_move = is_last_move
	_is_playable = is_playable
	_is_in_active_sub_board = is_in_active_sub_board
	_is_winning_sub_board = is_winning_sub_board
	_is_sub_board_closed = is_sub_board_closed
	_apply_visuals()

	if allow_animation and prev_mark == UltimateBoard.EMPTY and mark != UltimateBoard.EMPTY:
		play_mark_pop()
	elif mark == UltimateBoard.EMPTY or prev_mark != mark:
		_stop_mark_animation(true)


## Plays a 0.20s rubber-hose pop-in on MarkLabel (scale 0.30 -> 1.15 -> 1.0,
## alpha 0.0 -> 1.0 around its centered pivot). Snaps safely when detached.
func play_mark_pop() -> void:
	_ensure_initialized()
	_stop_mark_animation(false)
	if _mark_label == null or _mark == UltimateBoard.EMPTY:
		return

	_mark_pop_count += 1
	_update_mark_pivot()

	if not is_inside_tree():
		_mark_label.scale = Vector2.ONE
		_mark_label.modulate.a = 1.0
		_is_mark_animating = false
		return

	_is_mark_animating = true
	_mark_label.scale = Vector2(MARK_POP_START_SCALE, MARK_POP_START_SCALE)
	_mark_label.modulate.a = 0.0

	var tween: Tween = create_tween()
	if tween == null:
		_stop_mark_animation(true)
		return
	_mark_tween = tween
	tween.set_parallel(false)
	tween.tween_property(
		_mark_label,
		"scale",
		Vector2(MARK_POP_OVERSHOOT_SCALE, MARK_POP_OVERSHOOT_SCALE),
		MARK_POP_UP_DURATION
	).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(
		_mark_label,
		"modulate:a",
		1.0,
		MARK_POP_UP_DURATION * 0.75
	).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(
		_mark_label,
		"scale",
		Vector2.ONE,
		MARK_POP_SETTLE_DURATION
	).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	tween.tween_callback(_on_mark_tween_finished)


## Cancels any active mark pop tween and snaps MarkLabel back to resting state.
func reset_animations() -> void:
	_stop_mark_animation(true)


func _stop_mark_animation(snap_to_rest: bool = true) -> void:
	if _mark_tween != null and is_instance_valid(_mark_tween):
		_mark_tween.kill()
	_mark_tween = null
	_is_mark_animating = false
	if snap_to_rest and _mark_label != null:
		_update_mark_pivot()
		_mark_label.scale = Vector2.ONE
		_mark_label.modulate.a = 1.0


func _on_mark_tween_finished() -> void:
	_mark_tween = null
	_is_mark_animating = false
	if _mark_label != null:
		_mark_label.scale = Vector2.ONE
		_mark_label.modulate.a = 1.0


func _update_mark_pivot() -> void:
	if _mark_label == null:
		return
	var target_size: Vector2 = _mark_label.size if _mark_label.size.x > 0.0 and _mark_label.size.y > 0.0 else size
	_mark_label.pivot_offset = target_size * 0.5


func _apply_visuals() -> void:
	# GridContainer children must stay visible to keep fixed 3x3 slot positions.
	visible = true

	# Keep Button.text permanently empty so Button._get_minimum_size() never
	# expands occupied rows or columns in MicroGrid / MacroGrid.
	text = ""

	var mark_text: String = ""
	if _mark == UltimateBoard.PLAYER_X:
		mark_text = "X"
	elif _mark == UltimateBoard.PLAYER_O:
		mark_text = "O"
	if _mark_label != null:
		_mark_label.text = mark_text

	disabled = not _is_playable
	focus_mode = Control.FOCUS_ALL if _is_playable else Control.FOCUS_NONE
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if _is_playable else Control.CURSOR_ARROW

	var base_bg: Color = ThemeConstants.COLOR_INACTIVE_SUBBOARD
	if _is_last_move:
		base_bg = COLOR_LAST_MOVE_BG
	elif _is_in_active_sub_board or _is_winning_sub_board:
		base_bg = ThemeConstants.COLOR_BUTTON_NORMAL

	var border_w: int = LAST_MOVE_BORDER_WIDTH if _is_last_move else 0
	var border_col: Color = ThemeConstants.COLOR_LAST_MOVE_HIGHLIGHT if _is_last_move else base_bg

	_set_stylebox(_style_normal, base_bg, border_w, border_col)
	_set_stylebox(_style_disabled, base_bg, border_w, border_col)

	if _is_playable:
		_set_stylebox(_style_hover, ThemeConstants.COLOR_BUTTON_HOVER, HOVER_BORDER_WIDTH, COLOR_HOVER_BORDER)
		_set_stylebox(_style_pressed, ThemeConstants.COLOR_BUTTON_PRESSED, HOVER_BORDER_WIDTH, ThemeConstants.COLOR_ACTIVE_BOARD_HIGHLIGHT)
	else:
		_set_stylebox(_style_hover, base_bg, border_w, border_col)
		_set_stylebox(_style_pressed, base_bg, border_w, border_col)

	var mark_color: Color = COLOR_DIMMED_MARK
	if _is_last_move or _is_in_active_sub_board or _is_winning_sub_board:
		mark_color = ThemeConstants.COLOR_FOREGROUND
	elif _is_sub_board_closed:
		mark_color = COLOR_CLOSED_MARK

	if _mark_label != null:
		_mark_label.add_theme_color_override("font_color", mark_color)

	_update_mark_font_size()


func _set_stylebox(sb: StyleBoxFlat, bg: Color, border_width: int, border_color: Color) -> void:
	sb.bg_color = bg
	sb.border_width_left = border_width
	sb.border_width_top = border_width
	sb.border_width_right = border_width
	sb.border_width_bottom = border_width
	sb.border_color = border_color


func _update_mark_font_size() -> void:
	if _mark_label == null:
		return
	var min_dim: float = minf(size.x, size.y)
	var target_size: int = 44
	if min_dim > 0.0:
		target_size = clampi(int(round(min_dim * MARK_FONT_SCALE)), MIN_MARK_FONT_SIZE, MAX_MARK_FONT_SIZE)
	_mark_label.add_theme_font_size_override("font_size", target_size)


func _on_pressed() -> void:
	cell_clicked.emit(sub_board_index, local_cell_index)


## Returns the currently rendered UltimateBoard cell mark.
func get_mark() -> int:
	return _mark


## Returns true if this cell displays the last-move golden highlight.
func is_last_move_highlighted() -> bool:
	return _is_last_move


## Returns true if this cell is currently enabled for user input.
func is_playable_cell() -> bool:
	return _is_playable


## Returns the current normal/disabled border color for visual assertions.
func get_cell_border_color() -> Color:
	_ensure_initialized()
	return _style_normal.border_color


## Returns the current normal/disabled background fill color for visual assertions.
func get_cell_bg_color() -> Color:
	_ensure_initialized()
	return _style_normal.bg_color


## Returns the cell's active FontVariation instance.
func get_mark_font() -> FontVariation:
	_ensure_initialized()
	return _mark_font


## Returns the mark string rendered inside MarkLabel ("X", "O", or "").
func get_mark_text() -> String:
	_ensure_initialized()
	if _mark_label == null:
		return ""
	return _mark_label.text


## Returns the child MarkLabel rendering this cell's X/O glyph.
func get_mark_label() -> Label:
	_ensure_initialized()
	return _mark_label


## Returns true while a live MarkLabel pop tween is actively running.
func is_mark_animating() -> bool:
	return _is_mark_animating


## Returns the total number of live mark pop animations triggered on this cell.
func get_mark_pop_count() -> int:
	return _mark_pop_count
