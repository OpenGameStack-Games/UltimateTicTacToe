class_name UltimateBoard
extends RefCounted

## Pure-GDScript rules engine and state container for classic Ultimate Tic-Tac-Toe.
## Manages the 9x9 nested grid (9 macro sub-boards of 9 micro cells), forced
## sub-board routing, Free Move fallback, strict macro 3-in-a-row win resolution
## without tie-breaking, deep cloning for AI search, and JSON-safe serialization.

const EMPTY: int = 0
const PLAYER_X: int = 1
const PLAYER_O: int = 2

const OPEN: int = 0
const WON_X: int = 1
const WON_O: int = 2
const DRAW: int = 3

const BOARD_SIZE: int = 3
const SUB_BOARD_COUNT: int = 9
const CELLS_PER_SUB_BOARD: int = 9
const TOTAL_CELLS: int = 81
const FREE_MOVE: int = -1
const UNSET_INDEX: int = -1

enum MatchStatus {
	IN_PROGRESS = 0,
	MATCH_WON_X = 1,
	MATCH_WON_O = 2,
	MATCH_DRAW = 3,
}

## All 8 standard 3x3 winning lines (rows, columns, diagonals) in row-major index order.
const WINNING_LINES: Array[Vector3i] = [
	Vector3i(0, 1, 2),
	Vector3i(3, 4, 5),
	Vector3i(6, 7, 8),
	Vector3i(0, 3, 6),
	Vector3i(1, 4, 7),
	Vector3i(2, 5, 8),
	Vector3i(0, 4, 8),
	Vector3i(2, 4, 6),
]

## Row-major array of all 81 micro cells indexed by `sub_board * 9 + cell`.
var cells: Array[int] = []

## Row-major array of the 9 macro sub-board ownership states (`OPEN`, `WON_X`, `WON_O`, `DRAW`).
var sub_board_states: Array[int] = []

## Active player mark (`PLAYER_X` or `PLAYER_O`). Remains on the winner when a match ends.
var current_player: int = PLAYER_X

## Forced macro sub-board index (`0..8`) for the next move, or `FREE_MOVE` (`-1`).
var active_target_board: int = FREE_MOVE

## Current match lifecycle state (`IN_PROGRESS`, `MATCH_WON_X`, `MATCH_WON_O`, `MATCH_DRAW`).
var match_status: MatchStatus = MatchStatus.IN_PROGRESS

## Winning 3 macro sub-board indices when won; empty while in progress or drawn.
var winning_macro_line: Array[int] = []

## Total number of marks placed on the board (`0..81`).
var move_count: int = 0

## Most recently played move as `{"sub_board": int, "cell": int}`, both `-1` when unset.
var last_move: Dictionary = {"sub_board": UNSET_INDEX, "cell": UNSET_INDEX}


func _init() -> void:
	reset()


## Resets the board cleanly to the opening match state (`X` moves first with Free Move).
func reset() -> void:
	cells.resize(TOTAL_CELLS)
	cells.fill(EMPTY)
	sub_board_states.resize(SUB_BOARD_COUNT)
	sub_board_states.fill(OPEN)
	current_player = PLAYER_X
	active_target_board = FREE_MOVE
	match_status = MatchStatus.IN_PROGRESS
	winning_macro_line.clear()
	move_count = 0
	last_move = {"sub_board": UNSET_INDEX, "cell": UNSET_INDEX}


## Converts `(sub_board, cell)` coordinates to the flat index inside `cells`.
static func cell_flat_index(sub_board: int, cell: int) -> int:
	return sub_board * CELLS_PER_SUB_BOARD + cell


## Returns the opposing player mark for `PLAYER_X` or `PLAYER_O`, or `EMPTY` otherwise.
static func opponent_of(player: int) -> int:
	if player == PLAYER_X:
		return PLAYER_O
	if player == PLAYER_O:
		return PLAYER_X
	return EMPTY


## Returns `true` if `value` is an integer or a finite whole-number float safe for `int()` coercion.
static func is_whole_number(value: Variant) -> bool:
	if value is int:
		return true
	if value is float:
		var float_val: float = value as float
		return is_finite(float_val) and floor(float_val) == float_val and float_val >= -2147483648.0 and float_val <= 2147483647.0
	return false


## Returns the occupancy state at `(sub_board, cell)`, or `UNSET_INDEX` (`-1`) if out of bounds.
func get_cell(sub_board: int, cell: int) -> int:
	if sub_board < 0 or sub_board >= SUB_BOARD_COUNT or cell < 0 or cell >= CELLS_PER_SUB_BOARD:
		push_warning("UltimateBoard.get_cell: Coordinate (%d, %d) out of bounds." % [sub_board, cell])
		return UNSET_INDEX
	return cells[sub_board * CELLS_PER_SUB_BOARD + cell]


## Returns the ownership state of `sub_board`, or `UNSET_INDEX` (`-1`) if out of bounds.
func get_sub_board_state(sub_board: int) -> int:
	if sub_board < 0 or sub_board >= SUB_BOARD_COUNT:
		push_warning("UltimateBoard.get_sub_board_state: Sub-board index %d out of bounds." % sub_board)
		return UNSET_INDEX
	return sub_board_states[sub_board]


## Returns `true` if the match has reached a terminal state (win or draw).
func is_match_over() -> bool:
	return match_status != MatchStatus.IN_PROGRESS


## Returns `PLAYER_X`, `PLAYER_O`, or `EMPTY` depending on `match_status`.
func get_winner() -> int:
	if match_status == MatchStatus.MATCH_WON_X:
		return PLAYER_X
	if match_status == MatchStatus.MATCH_WON_O:
		return PLAYER_O
	return EMPTY


## Returns `true` if playing `current_player` at `(sub_board, cell)` is currently legal.
func is_valid_move(sub_board: int, cell: int) -> bool:
	if match_status != MatchStatus.IN_PROGRESS:
		return false
	if sub_board < 0 or sub_board >= SUB_BOARD_COUNT:
		return false
	if cell < 0 or cell >= CELLS_PER_SUB_BOARD:
		return false
	if active_target_board != FREE_MOVE and sub_board != active_target_board:
		return false
	if sub_board_states[sub_board] != OPEN:
		return false
	if cells[sub_board * CELLS_PER_SUB_BOARD + cell] != EMPTY:
		return false
	return true


## Returns all currently legal moves as `Vector2i(sub_board, cell)`.
func get_legal_moves() -> Array[Vector2i]:
	var moves: Array[Vector2i] = []
	if match_status != MatchStatus.IN_PROGRESS:
		return moves

	if active_target_board != FREE_MOVE:
		if active_target_board >= 0 and active_target_board < SUB_BOARD_COUNT and sub_board_states[active_target_board] == OPEN:
			var base: int = active_target_board * CELLS_PER_SUB_BOARD
			for cell_idx: int in range(CELLS_PER_SUB_BOARD):
				if cells[base + cell_idx] == EMPTY:
					moves.append(Vector2i(active_target_board, cell_idx))
		return moves

	for sub_idx: int in range(SUB_BOARD_COUNT):
		if sub_board_states[sub_idx] != OPEN:
			continue
		var base: int = sub_idx * CELLS_PER_SUB_BOARD
		for cell_idx: int in range(CELLS_PER_SUB_BOARD):
			if cells[base + cell_idx] == EMPTY:
				moves.append(Vector2i(sub_idx, cell_idx))
	return moves


## Applies a move for `current_player` at `(sub_board, cell)`.
## Returns `false` without mutating state if the move is illegal.
func make_move(sub_board: int, cell: int) -> bool:
	if not is_valid_move(sub_board, cell):
		return false

	var mover: int = current_player
	cells[sub_board * CELLS_PER_SUB_BOARD + cell] = mover
	last_move = {"sub_board": sub_board, "cell": cell}
	move_count += 1

	_evaluate_sub_board(sub_board, mover)
	_evaluate_macro_match(mover)

	if match_status != MatchStatus.IN_PROGRESS:
		active_target_board = FREE_MOVE
		return true

	# Self-routing to a sub-board that was just captured or drawn yields a Free Move.
	if sub_board_states[cell] == OPEN:
		active_target_board = cell
	else:
		active_target_board = FREE_MOVE

	current_player = PLAYER_O if mover == PLAYER_X else PLAYER_X
	return true


## Returns a deep copy of this board suitable for isolated AI search and snapshots.
func clone() -> UltimateBoard:
	var copy: UltimateBoard = UltimateBoard.new()
	copy.copy_from(self)
	return copy


## Copies all state fields from `other` into this board as deep copies.
func copy_from(other: UltimateBoard) -> void:
	if other == null:
		push_warning("UltimateBoard.copy_from: Source board is null.")
		return
	cells = other.cells.duplicate()
	sub_board_states = other.sub_board_states.duplicate()
	current_player = other.current_player
	active_target_board = other.active_target_board
	match_status = other.match_status
	winning_macro_line = other.winning_macro_line.duplicate()
	move_count = other.move_count
	last_move = {
		"sub_board": int(other.last_move.get("sub_board", UNSET_INDEX)),
		"cell": int(other.last_move.get("cell", UNSET_INDEX)),
	}


## Serializes full board state into a JSON-safe Dictionary with deep-copied arrays.
func to_dict() -> Dictionary:
	return {
		"cells": cells.duplicate(),
		"sub_board_states": sub_board_states.duplicate(),
		"current_player": current_player,
		"active_target_board": active_target_board,
		"match_status": int(match_status),
		"winning_macro_line": winning_macro_line.duplicate(),
		"move_count": move_count,
		"last_move": {
			"sub_board": int(last_move.get("sub_board", UNSET_INDEX)),
			"cell": int(last_move.get("cell", UNSET_INDEX)),
		},
	}


## Validates and loads board state from `data`, coercing JSON numeric values to `int`.
## Leaves the current board untouched and logs a warning if validation fails.
func from_dict(data: Dictionary) -> bool:
	if data.is_empty():
		push_warning("UltimateBoard.from_dict: Payload is empty.")
		return false

	if not data.has("cells") or not data.has("sub_board_states") or not data.has("current_player") or not data.has("active_target_board") or not data.has("last_move"):
		push_warning("UltimateBoard.from_dict: Missing required board state keys.")
		return false

	var raw_cells_variant: Variant = data.get("cells", null)
	if not (raw_cells_variant is Array):
		push_warning("UltimateBoard.from_dict: 'cells' must be an Array.")
		return false
	var raw_cells: Array = raw_cells_variant as Array
	if raw_cells.size() != TOTAL_CELLS:
		push_warning("UltimateBoard.from_dict: 'cells' must contain exactly %d entries." % TOTAL_CELLS)
		return false

	var parsed_cells: Array[int] = []
	parsed_cells.resize(TOTAL_CELLS)
	var non_empty_count: int = 0
	for i: int in range(TOTAL_CELLS):
		var cell_val_variant: Variant = raw_cells[i]
		if not is_whole_number(cell_val_variant):
			push_warning("UltimateBoard.from_dict: Invalid cell value type at index %d." % i)
			return false
		var cell_val: int = int(cell_val_variant)
		if cell_val < EMPTY or cell_val > PLAYER_O:
			push_warning("UltimateBoard.from_dict: Cell value %d out of range at index %d." % [cell_val, i])
			return false
		parsed_cells[i] = cell_val
		if cell_val != EMPTY:
			non_empty_count += 1

	var raw_states_variant: Variant = data.get("sub_board_states", null)
	if not (raw_states_variant is Array):
		push_warning("UltimateBoard.from_dict: 'sub_board_states' must be an Array.")
		return false
	var raw_states: Array = raw_states_variant as Array
	if raw_states.size() != SUB_BOARD_COUNT:
		push_warning("UltimateBoard.from_dict: 'sub_board_states' must contain exactly %d entries." % SUB_BOARD_COUNT)
		return false

	var parsed_states: Array[int] = []
	parsed_states.resize(SUB_BOARD_COUNT)
	for i: int in range(SUB_BOARD_COUNT):
		var state_val_variant: Variant = raw_states[i]
		if not is_whole_number(state_val_variant):
			push_warning("UltimateBoard.from_dict: Invalid sub-board state type at index %d." % i)
			return false
		var state_val: int = int(state_val_variant)
		if state_val < OPEN or state_val > DRAW:
			push_warning("UltimateBoard.from_dict: Sub-board state %d out of range at index %d." % [state_val, i])
			return false
		parsed_states[i] = state_val

	var raw_player_variant: Variant = data.get("current_player", null)
	if not is_whole_number(raw_player_variant):
		push_warning("UltimateBoard.from_dict: 'current_player' must be an integer.")
		return false
	var parsed_player: int = int(raw_player_variant)
	if parsed_player != PLAYER_X and parsed_player != PLAYER_O:
		push_warning("UltimateBoard.from_dict: Invalid 'current_player' value %d." % parsed_player)
		return false

	var raw_target_variant: Variant = data.get("active_target_board", null)
	if not is_whole_number(raw_target_variant):
		push_warning("UltimateBoard.from_dict: 'active_target_board' must be an integer.")
		return false
	var parsed_target: int = int(raw_target_variant)
	if parsed_target < FREE_MOVE or parsed_target >= SUB_BOARD_COUNT:
		push_warning("UltimateBoard.from_dict: Invalid 'active_target_board' value %d." % parsed_target)
		return false

	var raw_last_move_variant: Variant = data.get("last_move", null)
	if not (raw_last_move_variant is Dictionary):
		push_warning("UltimateBoard.from_dict: 'last_move' must be a Dictionary.")
		return false
	var raw_last_move: Dictionary = raw_last_move_variant as Dictionary
	if not raw_last_move.has("sub_board") or not raw_last_move.has("cell"):
		push_warning("UltimateBoard.from_dict: 'last_move' must include 'sub_board' and 'cell'.")
		return false
	var lm_sub_variant: Variant = raw_last_move.get("sub_board", null)
	var lm_cell_variant: Variant = raw_last_move.get("cell", null)
	if not is_whole_number(lm_sub_variant) or not is_whole_number(lm_cell_variant):
		push_warning("UltimateBoard.from_dict: 'last_move' coordinates must be integers.")
		return false
	var lm_sub: int = int(lm_sub_variant)
	var lm_cell: int = int(lm_cell_variant)
	var lm_unset: bool = (lm_sub == UNSET_INDEX and lm_cell == UNSET_INDEX)
	var lm_valid: bool = (lm_sub >= 0 and lm_sub < SUB_BOARD_COUNT and lm_cell >= 0 and lm_cell < CELLS_PER_SUB_BOARD)
	if not lm_unset and not lm_valid:
		push_warning("UltimateBoard.from_dict: Invalid 'last_move' coordinates (%d, %d)." % [lm_sub, lm_cell])
		return false

	var parsed_move_count: int = non_empty_count
	if data.has("move_count"):
		var raw_move_count_variant: Variant = data.get("move_count", null)
		if not is_whole_number(raw_move_count_variant):
			push_warning("UltimateBoard.from_dict: 'move_count' must be an integer.")
			return false
		parsed_move_count = int(raw_move_count_variant)
		if parsed_move_count < 0 or parsed_move_count > TOTAL_CELLS or parsed_move_count != non_empty_count:
			push_warning("UltimateBoard.from_dict: 'move_count' (%d) does not match cell occupancy (%d)." % [parsed_move_count, non_empty_count])
			return false

	var parsed_status: MatchStatus = MatchStatus.IN_PROGRESS
	var parsed_winning_line: Array[int] = []
	if data.has("match_status"):
		var raw_status_variant: Variant = data.get("match_status", null)
		if not is_whole_number(raw_status_variant):
			push_warning("UltimateBoard.from_dict: 'match_status' must be an integer.")
			return false
		var status_int: int = int(raw_status_variant)
		if status_int < int(MatchStatus.IN_PROGRESS) or status_int > int(MatchStatus.MATCH_DRAW):
			push_warning("UltimateBoard.from_dict: Invalid 'match_status' value %d." % status_int)
			return false
		parsed_status = status_int as MatchStatus
	else:
		var derived: Dictionary = _derive_macro_status(parsed_states)
		parsed_status = derived["status"] as MatchStatus
		parsed_winning_line = derived["line"] as Array[int]

	if data.has("winning_macro_line"):
		var raw_line_variant: Variant = data.get("winning_macro_line", null)
		if not (raw_line_variant is Array):
			push_warning("UltimateBoard.from_dict: 'winning_macro_line' must be an Array.")
			return false
		var raw_line: Array = raw_line_variant as Array
		parsed_winning_line.clear()
		for i: int in range(raw_line.size()):
			var idx_variant: Variant = raw_line[i]
			if not is_whole_number(idx_variant):
				push_warning("UltimateBoard.from_dict: Invalid index type in 'winning_macro_line'.")
				return false
			var idx: int = int(idx_variant)
			if idx < 0 or idx >= SUB_BOARD_COUNT:
				push_warning("UltimateBoard.from_dict: 'winning_macro_line' index %d out of range." % idx)
				return false
			parsed_winning_line.append(idx)

		var expects_line: bool = (parsed_status == MatchStatus.MATCH_WON_X or parsed_status == MatchStatus.MATCH_WON_O)
		if expects_line and parsed_winning_line.size() != BOARD_SIZE:
			push_warning("UltimateBoard.from_dict: Won match status requires exactly 3 indices in 'winning_macro_line'.")
			return false
		if not expects_line and not parsed_winning_line.is_empty():
			push_warning("UltimateBoard.from_dict: Non-won match status must have an empty 'winning_macro_line'.")
			return false
	elif parsed_status == MatchStatus.MATCH_WON_X or parsed_status == MatchStatus.MATCH_WON_O:
		var target_state: int = WON_X if parsed_status == MatchStatus.MATCH_WON_X else WON_O
		parsed_winning_line = _find_winning_line(parsed_states, target_state)
		if parsed_winning_line.is_empty():
			push_warning("UltimateBoard.from_dict: Won match status has no matching 3-in-a-row line.")
			return false

	if parsed_status == MatchStatus.IN_PROGRESS and parsed_target != FREE_MOVE and parsed_states[parsed_target] != OPEN:
		push_warning("UltimateBoard.from_dict: 'active_target_board' %d points to a closed sub-board." % parsed_target)
		return false

	cells = parsed_cells
	sub_board_states = parsed_states
	current_player = parsed_player
	active_target_board = parsed_target
	match_status = parsed_status
	winning_macro_line = parsed_winning_line
	move_count = parsed_move_count
	last_move = {"sub_board": lm_sub, "cell": lm_cell}
	return true


func _evaluate_sub_board(sub_board: int, mover: int) -> void:
	if sub_board_states[sub_board] != OPEN:
		return

	var base: int = sub_board * CELLS_PER_SUB_BOARD
	for line: Vector3i in WINNING_LINES:
		if cells[base + line.x] == mover and cells[base + line.y] == mover and cells[base + line.z] == mover:
			sub_board_states[sub_board] = WON_X if mover == PLAYER_X else WON_O
			return

	for cell_idx: int in range(CELLS_PER_SUB_BOARD):
		if cells[base + cell_idx] == EMPTY:
			return
	sub_board_states[sub_board] = DRAW


func _evaluate_macro_match(mover: int) -> void:
	var target_state: int = WON_X if mover == PLAYER_X else WON_O
	var line: Array[int] = _find_winning_line(sub_board_states, target_state)
	if not line.is_empty():
		match_status = MatchStatus.MATCH_WON_X if mover == PLAYER_X else MatchStatus.MATCH_WON_O
		winning_macro_line = line
		return

	for sub_idx: int in range(SUB_BOARD_COUNT):
		if sub_board_states[sub_idx] == OPEN:
			return
	# Strict macro draw: no sub-board count tie-breaking.
	match_status = MatchStatus.MATCH_DRAW
	winning_macro_line.clear()


func _find_winning_line(states: Array[int], target_state: int) -> Array[int]:
	for line: Vector3i in WINNING_LINES:
		if states[line.x] == target_state and states[line.y] == target_state and states[line.z] == target_state:
			return [line.x, line.y, line.z]
	return []


func _derive_macro_status(states: Array[int]) -> Dictionary:
	var x_line: Array[int] = _find_winning_line(states, WON_X)
	if not x_line.is_empty():
		return {"status": MatchStatus.MATCH_WON_X, "line": x_line}

	var o_line: Array[int] = _find_winning_line(states, WON_O)
	if not o_line.is_empty():
		return {"status": MatchStatus.MATCH_WON_O, "line": o_line}

	for sub_idx: int in range(SUB_BOARD_COUNT):
		if states[sub_idx] == OPEN:
			var empty_line: Array[int] = []
			return {"status": MatchStatus.IN_PROGRESS, "line": empty_line}

	var draw_empty: Array[int] = []
	return {"status": MatchStatus.MATCH_DRAW, "line": draw_empty}
