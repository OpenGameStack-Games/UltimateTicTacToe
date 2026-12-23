class_name UndoManager
extends RefCounted

## Pure-GDScript snapshot history manager enforcing mode-specific undo rules.
## - Single Player vs. AI ("easy", "medium", "hard"): steps back to the human's
##   prior decision point (1 half-move before AI replies, 2 half-moves after).
##   Disabled when only the AI's opening move is on the board.
## - Single Player vs. AI ("expert"): strictly disabled at all times.
## - Pass & Play ("pass_and_play"): reverts strictly 1 half-move per undo.

const MODE_VS_AI: String = "vs_ai"
const MODE_PASS_AND_PLAY: String = "pass_and_play"

const DIFFICULTY_EASY: String = "easy"
const DIFFICULTY_MEDIUM: String = "medium"
const DIFFICULTY_HARD: String = "hard"
const DIFFICULTY_EXPERT: String = "expert"

const VALID_DIFFICULTIES: Array[String] = [
	DIFFICULTY_EASY,
	DIFFICULTY_MEDIUM,
	DIFFICULTY_HARD,
	DIFFICULTY_EXPERT,
]

## Match mode (`"vs_ai"` or `"pass_and_play"`).
var mode: String = MODE_PASS_AND_PLAY

## AI difficulty tier for `"vs_ai"`, or `""` for `"pass_and_play"`.
var ai_difficulty: String = ""

## Human mark (`UltimateBoard.PLAYER_X` or `UltimateBoard.PLAYER_O`) for `"vs_ai"`, or `0` for `"pass_and_play"`.
var human_mark: int = 0

## Stack of pre-move snapshots: `{"mover_mark": int, "board": Dictionary}`.
var _history: Array[Dictionary] = []


## Configures the undo policy for a match and clears any previous snapshot history.
func configure(new_mode: String, new_ai_difficulty: String = "", new_human_mark: int = 0) -> void:
	var normalized_mode: String = new_mode.strip_edges().to_lower()
	if normalized_mode != MODE_VS_AI and normalized_mode != MODE_PASS_AND_PLAY:
		push_warning("UndoManager.configure: Unknown mode '%s', defaulting to '%s'." % [new_mode, MODE_PASS_AND_PLAY])
		normalized_mode = MODE_PASS_AND_PLAY

	mode = normalized_mode
	if mode == MODE_VS_AI:
		var normalized_diff: String = new_ai_difficulty.strip_edges().to_lower()
		if not VALID_DIFFICULTIES.has(normalized_diff):
			push_warning("UndoManager.configure: Unknown AI difficulty '%s', defaulting to '%s'." % [new_ai_difficulty, DIFFICULTY_MEDIUM])
			normalized_diff = DIFFICULTY_MEDIUM
		ai_difficulty = normalized_diff

		if new_human_mark != UltimateBoard.PLAYER_X and new_human_mark != UltimateBoard.PLAYER_O:
			push_warning("UndoManager.configure: Invalid human_mark %d for vs_ai, defaulting to PLAYER_X." % new_human_mark)
			human_mark = UltimateBoard.PLAYER_X
		else:
			human_mark = new_human_mark
	else:
		ai_difficulty = ""
		human_mark = 0

	clear()


## Removes all recorded snapshots from the history stack.
func clear() -> void:
	_history.clear()


## Returns the number of snapshots currently stored in history.
func get_history_size() -> int:
	return _history.size()


## Records a deep pre-move snapshot of `board`. Call immediately before `board.make_move()`.
func record_snapshot(board: UltimateBoard) -> void:
	if board == null:
		push_warning("UndoManager.record_snapshot: Board is null.")
		return
	if board.is_match_over():
		push_warning("UndoManager.record_snapshot: Ignoring snapshot on completed match.")
		return

	_history.append({
		"mover_mark": board.current_player,
		"board": board.to_dict(),
	})


## Returns `true` if at least one legal undo step exists under the active match policy.
func can_undo(board: UltimateBoard = null) -> bool:
	if board != null and board.move_count <= 0:
		return false
	return _find_undo_target_index() >= 0


## Reverts `board` in-place according to the active match policy.
## Returns `false` without mutating `board` or history when undo is unavailable.
func undo(board: UltimateBoard) -> bool:
	if board == null:
		push_warning("UndoManager.undo: Board is null.")
		return false
	if board.move_count <= 0:
		return false

	var target_index: int = _find_undo_target_index()
	if target_index < 0:
		return false

	var entry: Dictionary = _history[target_index]
	var board_data_variant: Variant = entry.get("board", null)
	if not (board_data_variant is Dictionary):
		push_warning("UndoManager.undo: Corrupted snapshot board payload at index %d." % target_index)
		return false

	var restored: UltimateBoard = UltimateBoard.new()
	if not restored.from_dict(board_data_variant as Dictionary):
		push_warning("UndoManager.undo: Failed to deserialize snapshot at index %d." % target_index)
		return false

	board.copy_from(restored)
	_history.resize(target_index)
	return true


## Serializes the policy configuration and snapshot history into a JSON-safe Dictionary.
func to_dict() -> Dictionary:
	return {
		"mode": mode,
		"ai_difficulty": ai_difficulty,
		"human_mark": human_mark,
		"history": export_history(),
	}


## Validates and loads policy configuration and snapshot history from `data`.
## Leaves the current state untouched and logs a warning on malformed input.
func from_dict(data: Dictionary) -> bool:
	if data.is_empty():
		push_warning("UndoManager.from_dict: Payload is empty.")
		return false

	if not data.has("mode") or not data.has("history"):
		push_warning("UndoManager.from_dict: Missing required keys ('mode', 'history').")
		return false

	var raw_mode_variant: Variant = data.get("mode", null)
	if not (raw_mode_variant is String):
		push_warning("UndoManager.from_dict: 'mode' must be a String.")
		return false
	var parsed_mode: String = (raw_mode_variant as String).strip_edges().to_lower()
	if parsed_mode != MODE_VS_AI and parsed_mode != MODE_PASS_AND_PLAY:
		push_warning("UndoManager.from_dict: Unknown mode '%s'." % parsed_mode)
		return false

	var parsed_diff: String = ""
	var parsed_human_mark: int = 0
	if parsed_mode == MODE_VS_AI:
		if not data.has("ai_difficulty") or not data.has("human_mark"):
			push_warning("UndoManager.from_dict: vs_ai payload requires 'ai_difficulty' and 'human_mark'.")
			return false
		var raw_diff_variant: Variant = data.get("ai_difficulty", null)
		if not (raw_diff_variant is String):
			push_warning("UndoManager.from_dict: 'ai_difficulty' must be a String.")
			return false
		parsed_diff = (raw_diff_variant as String).strip_edges().to_lower()
		if not VALID_DIFFICULTIES.has(parsed_diff):
			push_warning("UndoManager.from_dict: Invalid 'ai_difficulty' '%s'." % parsed_diff)
			return false

		var raw_human_variant: Variant = data.get("human_mark", null)
		if not UltimateBoard.is_whole_number(raw_human_variant):
			push_warning("UndoManager.from_dict: 'human_mark' must be an integer.")
			return false
		parsed_human_mark = int(raw_human_variant)
		if parsed_human_mark != UltimateBoard.PLAYER_X and parsed_human_mark != UltimateBoard.PLAYER_O:
			push_warning("UndoManager.from_dict: Invalid 'human_mark' %d for vs_ai." % parsed_human_mark)
			return false
	else:
		if data.has("ai_difficulty"):
			var pp_diff_variant: Variant = data.get("ai_difficulty", "")
			if not (pp_diff_variant is String):
				push_warning("UndoManager.from_dict: 'ai_difficulty' must be a String.")
				return false
			var pp_diff: String = (pp_diff_variant as String).strip_edges()
			if pp_diff != "":
				push_warning("UndoManager.from_dict: Pass & Play 'ai_difficulty' must be empty.")
				return false
		if data.has("human_mark"):
			var pp_human_variant: Variant = data.get("human_mark", 0)
			if not UltimateBoard.is_whole_number(pp_human_variant) or int(pp_human_variant) != 0:
				push_warning("UndoManager.from_dict: Pass & Play 'human_mark' must be 0.")
				return false

	var raw_history_variant: Variant = data.get("history", null)
	if not (raw_history_variant is Array):
		push_warning("UndoManager.from_dict: 'history' must be an Array.")
		return false

	var parsed_history: Array[Dictionary] = []
	if not _parse_history_array(raw_history_variant as Array, parsed_history):
		return false

	mode = parsed_mode
	ai_difficulty = parsed_diff
	human_mark = parsed_human_mark
	_history = parsed_history
	return true


## Returns a deep-copied JSON-safe Array of snapshot entries for persistence (e.g., `SaveManager`).
func export_history() -> Array:
	var result: Array = []
	for entry: Dictionary in _history:
		var board_data: Dictionary = entry.get("board", {}) as Dictionary
		result.append({
			"mover_mark": int(entry.get("mover_mark", 0)),
			"board": board_data.duplicate(true),
		})
	return result


## Validates and replaces only the snapshot stack from `history_data`, leaving state untouched on failure.
func import_history(history_data: Array) -> bool:
	var parsed_history: Array[Dictionary] = []
	if not _parse_history_array(history_data, parsed_history):
		return false
	_history = parsed_history
	return true


func _find_undo_target_index() -> int:
	if _history.is_empty():
		return -1

	if mode == MODE_VS_AI:
		if ai_difficulty == DIFFICULTY_EXPERT:
			return -1
		for idx: int in range(_history.size() - 1, -1, -1):
			if int(_history[idx].get("mover_mark", 0)) == human_mark:
				return idx
		return -1

	return _history.size() - 1


func _parse_history_array(raw_history: Array, out_history: Array[Dictionary]) -> bool:
	out_history.clear()
	for i: int in range(raw_history.size()):
		var entry_variant: Variant = raw_history[i]
		if not (entry_variant is Dictionary):
			push_warning("UndoManager: Snapshot entry at index %d must be a Dictionary." % i)
			return false
		var entry: Dictionary = entry_variant as Dictionary
		if not entry.has("mover_mark") or not entry.has("board"):
			push_warning("UndoManager: Snapshot entry at index %d missing 'mover_mark' or 'board'." % i)
			return false

		var mover_variant: Variant = entry.get("mover_mark", null)
		if not UltimateBoard.is_whole_number(mover_variant):
			push_warning("UndoManager: Snapshot entry at index %d has invalid 'mover_mark' type." % i)
			return false
		var mover_mark: int = int(mover_variant)
		if mover_mark != UltimateBoard.PLAYER_X and mover_mark != UltimateBoard.PLAYER_O:
			push_warning("UndoManager: Snapshot entry at index %d has invalid 'mover_mark' value %d." % [i, mover_mark])
			return false

		var board_variant: Variant = entry.get("board", null)
		if not (board_variant is Dictionary):
			push_warning("UndoManager: Snapshot entry at index %d has invalid 'board' payload." % i)
			return false
		var validator: UltimateBoard = UltimateBoard.new()
		if not validator.from_dict(board_variant as Dictionary):
			push_warning("UndoManager: Snapshot entry at index %d contains an invalid board state." % i)
			return false
		if validator.current_player != mover_mark:
			push_warning("UndoManager: Snapshot entry at index %d has mover_mark %d mismatching board.current_player %d." % [i, mover_mark, validator.current_player])
			return false

		out_history.append({
			"mover_mark": mover_mark,
			"board": validator.to_dict(),
		})
	return true
