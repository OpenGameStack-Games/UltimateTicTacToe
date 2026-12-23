class_name BoardUI
extends AspectRatioContainer

## Responsive 1:1 portrait 9x9 Ultimate Tic-Tac-Toe board widget composed of an
## OuterFrame (4px #ffffff border), a 3x3 MacroGrid (6px dividers) with 9 SubBoardUI
## nodes, and 81 CellUI tap targets (2px micro dividers). Emits cell_pressed only
## when interactive and the move is legal on the bound UltimateBoard.

signal cell_pressed(sub_board_index: int, cell_index: int)

const OUTER_BORDER_WIDTH: int = 4
const MACRO_GRID_SEPARATION: int = 6

var _outer_frame: PanelContainer = null
var _macro_grid: GridContainer = null
var _sub_boards: Array[SubBoardUI] = []
var _bound_board: UltimateBoard = null
var _interactive: bool = true
var _is_initialized: bool = false


func _ready() -> void:
	_ensure_initialized()
	refresh_from_board()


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


## Stores the UltimateBoard model reference and refreshes all visual cues immediately.
func bind_board(board: UltimateBoard) -> void:
	_ensure_initialized()
	_bound_board = board
	refresh_from_board()


## Synchronizes all 9 sub-boards, 81 cell marks, active-target illumination,
## inactive dimming, last-move indicator, and macro win highlights from the bound
## UltimateBoard. Safely resets visual highlights if no board is bound.
func refresh_from_board() -> void:
	_ensure_initialized()
	if _bound_board == null:
		for sub_ui: SubBoardUI in _sub_boards:
			sub_ui.apply_state(UltimateBoard.OPEN, false, false, false, false)
		return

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
		_sub_boards[sub_idx].apply_from_board(_bound_board, is_active_target, is_winning_sub, _interactive)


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
