class_name GameManagerAutoLoad
extends Node

## Active match lifecycle coordinator autoload for Ultimate Tic-Tac-Toe.
## Orchestrates `UltimateBoard`, `UndoManager`, `UltimateAI`, `TimeManager`,
## `StatsManager`, and `SaveManager` across Single Player vs. AI and Pass & Play
## modes with side resolution, delta-stepped AI turn pacing, human input locking,
## mode-specific Undo policies, save restoration, and duplicate-guarded completion.

## Emitted when a new match starts, restarts, or restores from a saved slot.
signal match_started()

## Emitted after board or match state updates (start, move, undo, restore, completion).
signal match_state_changed()

## Emitted immediately after a legal move by either a human or the AI is committed.
signal move_committed(sub_board: int, cell: int, mark: int)

## Emitted when the AI thinking / delay-lock state toggles between active and idle.
signal ai_thinking_changed(is_thinking: bool)

## Emitted strictly once when a match reaches a win or draw terminal state.
signal match_completed(summary: Dictionary)

const DEFAULT_AI_TURN_DELAY_SECONDS: float = 0.40

## Delay before the AI executes its move, settable to `0.0` for immediate headless tests.
var ai_turn_delay_seconds: float = DEFAULT_AI_TURN_DELAY_SECONDS

var _board: UltimateBoard = UltimateBoard.new()
var _undo_manager: UndoManager = UndoManager.new()
var _ai_engine: UltimateAI = UltimateAI.new()

var _match_loaded: bool = false
var _match_completed_handled: bool = false
var _active_slot_key: String = ""
var _mode: String = ""
var _ai_difficulty: String = ""
var _human_side_choice: String = ""
var _human_mark: int = 0

var _ai_thinking: bool = false
var _ai_turn_pending: bool = false
var _ai_delay_remaining: float = 0.0
var _match_rng: RandomNumberGenerator = null

var _time_manager: TimeManagerAutoLoad = null
var _stats_manager: StatsManagerAutoLoad = null
var _save_manager: SaveManagerAutoLoad = null


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var sm: SaveManagerAutoLoad = _resolve_save_manager()
	if sm != null:
		sm.connect_game_manager_if_unbound(self)


func _process(delta: float) -> void:
	if not _ai_turn_pending or delta <= 0.0:
		return
	var tm: TimeManagerAutoLoad = _resolve_time_manager()
	if tm != null and (tm.is_manually_paused() or not tm.is_focused()):
		return
	_ai_delay_remaining -= delta
	if _ai_delay_remaining <= 0.0:
		_execute_pending_ai_move()


## Injects or clears the TimeManager dependency for isolated tests.
func set_time_manager(manager: TimeManagerAutoLoad) -> void:
	_time_manager = manager


## Injects or clears the StatsManager dependency for isolated tests.
func set_stats_manager(manager: StatsManagerAutoLoad) -> void:
	_stats_manager = manager


## Injects or clears the SaveManager dependency for isolated tests.
func set_save_manager(manager: SaveManagerAutoLoad) -> void:
	_save_manager = manager


## Starts a new Single Player vs. AI match with side resolution (`"x"`, `"o"`, `"random"`).
func start_ai_match(
	difficulty: String,
	side_choice: String,
	rng: RandomNumberGenerator = null
) -> void:
	var norm_difficulty: String = difficulty.strip_edges().to_lower()
	if not SaveManagerAutoLoad.AI_DIFFICULTIES.has(norm_difficulty):
		push_warning("GameManager.start_ai_match: Unknown difficulty '%s', defaulting to 'medium'." % difficulty)
		norm_difficulty = SaveManagerAutoLoad.SLOT_MEDIUM

	var norm_side: String = side_choice.strip_edges().to_lower()
	if not SaveManagerAutoLoad.VALID_SIDE_CHOICES.has(norm_side):
		push_warning("GameManager.start_ai_match: Unknown side_choice '%s', defaulting to 'x'." % side_choice)
		norm_side = SaveManagerAutoLoad.SIDE_X

	var active_rng: RandomNumberGenerator = rng
	if active_rng == null:
		active_rng = _match_rng
	if active_rng == null:
		active_rng = RandomNumberGenerator.new()
		active_rng.randomize()

	var resolved_mark: int = _resolve_human_mark(norm_side, active_rng)
	_begin_ai_match(norm_difficulty, norm_side, resolved_mark, active_rng if rng != null else null)


## Starts a new local 2-player Pass & Play match (`X` moves first with a Free Move).
func start_pass_and_play_match() -> void:
	var was_thinking: bool = _cancel_pending_ai_turn()
	_board.reset()
	_mode = SaveManagerAutoLoad.MODE_PASS_AND_PLAY
	_active_slot_key = SaveManagerAutoLoad.SLOT_PASS_AND_PLAY
	_ai_difficulty = ""
	_human_side_choice = ""
	_human_mark = 0
	_match_rng = null
	_undo_manager.configure(UndoManager.MODE_PASS_AND_PLAY, "", 0)
	_match_loaded = true
	_match_completed_handled = false

	if was_thinking:
		ai_thinking_changed.emit(false)

	var tm: TimeManagerAutoLoad = _resolve_time_manager()
	if tm != null:
		tm.start(0)

	print_debug("GameManager: Started Pass & Play match.")
	match_started.emit()
	match_state_changed.emit()


## Loads and restores an `"IN_PROGRESS"` saved match from `slot_key` via SaveManager.
func resume_slot(slot_key: String) -> bool:
	var sm: SaveManagerAutoLoad = _resolve_save_manager()
	if sm == null:
		push_warning("GameManager.resume_slot: SaveManager is unavailable.")
		return false
	var payload: Dictionary = sm.load_match(slot_key)
	if payload.is_empty():
		return false
	return restore_match(payload)


## Restarts the current match mode and difficulty.
## When `reset_same_side` is `true`, preserves the resolved `human_mark` instead of re-rolling `"random"`.
func restart_current_match(reset_same_side: bool = false) -> void:
	if _mode == SaveManagerAutoLoad.MODE_PASS_AND_PLAY:
		start_pass_and_play_match()
		return
	if _mode != SaveManagerAutoLoad.MODE_VS_AI:
		push_warning("GameManager.restart_current_match: No match configuration is available to restart.")
		return

	if reset_same_side:
		_begin_ai_match(_ai_difficulty, _human_side_choice, _human_mark, _match_rng)
	else:
		start_ai_match(_ai_difficulty, _human_side_choice, _match_rng)


## Attempts to apply a human move at `(sub_board, cell)`.
## Returns `false` without mutating state if inactive, completed, locked by AI thinking,
## out of turn, or illegal under `UltimateBoard` rules.
func submit_human_move(sub_board: int, cell: int) -> bool:
	if not is_match_active():
		return false
	if _ai_thinking or _ai_turn_pending:
		return false
	if _mode == SaveManagerAutoLoad.MODE_VS_AI and _board.current_player != _human_mark:
		return false
	if not _board.is_valid_move(sub_board, cell):
		return false

	_undo_manager.record_snapshot(_board)
	var mover: int = _board.current_player
	if not _board.make_move(sub_board, cell):
		return false

	print_debug("GameManager: Human move committed at (%d, %d) by %d." % [sub_board, cell, mover])
	move_committed.emit(sub_board, cell, mover)

	if _board.is_match_over():
		var summary: Dictionary = _finalize_match_completion()
		match_state_changed.emit()
		if not summary.is_empty():
			match_completed.emit(summary)
		return true

	match_state_changed.emit()
	if _mode == SaveManagerAutoLoad.MODE_VS_AI and _board.current_player != _human_mark:
		_schedule_ai_turn_if_needed()
	return true


## Reverts board state according to the active mode's Undo policy and cancels pending AI delay.
func undo_move() -> bool:
	if not can_undo():
		return false

	var was_thinking: bool = _cancel_pending_ai_turn()
	var undone: bool = _undo_manager.undo(_board)
	if was_thinking:
		ai_thinking_changed.emit(false)
	if not undone:
		return false

	print_debug("GameManager: Undo applied (move_count=%d, current_player=%d)." % [_board.move_count, _board.current_player])
	match_state_changed.emit()
	return true


## Returns `true` when Undo is permitted under the active match state and mode policy.
func can_undo() -> bool:
	if not is_match_active():
		return false
	if _mode == SaveManagerAutoLoad.MODE_VS_AI and _ai_difficulty == SaveManagerAutoLoad.SLOT_EXPERT:
		return false
	return _undo_manager.can_undo(_board)


## Returns `true` while an AI turn delay or move execution is currently active.
func is_ai_thinking() -> bool:
	return _ai_thinking


## Returns `true` when a match is loaded and strictly in progress (not completed or cleared).
func is_match_active() -> bool:
	return _match_loaded and not _match_completed_handled and not _board.is_match_over()


## Returns `true` when a match session (in-progress or completed) is currently loaded.
func has_match_loaded() -> bool:
	return _match_loaded


## Returns `true` when the loaded match has reached a completed terminal state.
func is_match_completed() -> bool:
	return _match_completed_handled or (_match_loaded and _board.is_match_over())


## Returns the active `UltimateBoard` instance managed by GameManager.
func get_active_board() -> UltimateBoard:
	return _board


## Returns the active `UndoManager` instance managed by GameManager.
func get_undo_manager() -> UndoManager:
	return _undo_manager


## Returns the active save slot key (`"easy"`, `"medium"`, `"hard"`, `"expert"`, `"pass_and_play"`, or `""`).
func get_active_slot_key() -> String:
	return _active_slot_key


## Returns the active match mode (`"vs_ai"`, `"pass_and_play"`, or `""`).
func get_mode() -> String:
	return _mode


## Returns the active AI difficulty tier, or `""` for Pass & Play / no match.
func get_ai_difficulty() -> String:
	return _ai_difficulty


## Returns the selected human side preference (`"x"`, `"o"`, `"random"`, or `""`).
func get_human_side_choice() -> String:
	return _human_side_choice


## Returns the resolved human mark (`PLAYER_X`, `PLAYER_O`, or `0` for Pass & Play / no match).
func get_human_mark() -> int:
	return _human_mark


## Serializes the currently loaded match state into a JSON-safe Dictionary matching SaveManager's schema.
## Returns `{}` when no match session is loaded.
func serialize_active_match() -> Dictionary:
	if not _match_loaded:
		return {}

	var tm: TimeManagerAutoLoad = _resolve_time_manager()
	var elapsed: int = maxi(tm.get_elapsed_seconds(), 0) if tm != null else 0
	var status_str: String = (
		SaveManagerAutoLoad.STATUS_COMPLETED
		if (_match_completed_handled or _board.is_match_over())
		else SaveManagerAutoLoad.STATUS_IN_PROGRESS
	)

	return {
		"schema_version": SaveManagerAutoLoad.SCHEMA_VERSION,
		"slot_key": _active_slot_key,
		"mode": _mode,
		"ai_difficulty": _ai_difficulty,
		"human_side_choice": _human_side_choice,
		"human_mark": _human_mark,
		"cells": _board.cells.duplicate(),
		"sub_board_states": _board.sub_board_states.duplicate(),
		"active_target_board": _board.active_target_board,
		"current_player": _board.current_player,
		"last_move": {
			"sub_board": int(_board.last_move.get("sub_board", UltimateBoard.UNSET_INDEX)),
			"cell": int(_board.last_move.get("cell", UltimateBoard.UNSET_INDEX)),
		},
		"undo_history": _undo_manager.export_history(),
		"elapsed_seconds": elapsed,
		"status": status_str,
	}


## Validates and restores an `"IN_PROGRESS"` match dictionary into active state.
## Leaves existing state untouched and returns `false` on invalid or non-`"IN_PROGRESS"` payloads.
func restore_match(data: Dictionary) -> bool:
	var normalized: Dictionary = SaveManagerAutoLoad.validate_and_normalize_payload("", data)
	if normalized.is_empty():
		return false

	var status_str: String = str(normalized.get("status", ""))
	if status_str != SaveManagerAutoLoad.STATUS_IN_PROGRESS:
		push_warning("GameManager.restore_match: Cannot restore non-IN_PROGRESS save (status='%s')." % status_str)
		return false

	var restored_board: UltimateBoard = UltimateBoard.new()
	var board_dict: Dictionary = {
		"cells": normalized["cells"],
		"sub_board_states": normalized["sub_board_states"],
		"active_target_board": normalized["active_target_board"],
		"current_player": normalized["current_player"],
		"last_move": normalized["last_move"],
	}
	if not restored_board.from_dict(board_dict):
		push_warning("GameManager.restore_match: Failed to reconstruct UltimateBoard state.")
		return false

	var restored_undo: UndoManager = UndoManager.new()
	var parsed_mode: String = str(normalized["mode"])
	var parsed_diff: String = str(normalized["ai_difficulty"])
	var parsed_human_mark: int = int(normalized["human_mark"])
	restored_undo.configure(parsed_mode, parsed_diff, parsed_human_mark)
	if not restored_undo.import_history(normalized["undo_history"] as Array):
		push_warning("GameManager.restore_match: Failed to reconstruct UndoManager history.")
		return false

	var was_thinking: bool = _cancel_pending_ai_turn()

	_board.copy_from(restored_board)
	_undo_manager = restored_undo
	_active_slot_key = str(normalized["slot_key"])
	_mode = parsed_mode
	_ai_difficulty = parsed_diff
	_human_side_choice = str(normalized["human_side_choice"])
	_human_mark = parsed_human_mark
	_match_loaded = true
	_match_completed_handled = false

	if was_thinking:
		ai_thinking_changed.emit(false)

	var tm: TimeManagerAutoLoad = _resolve_time_manager()
	if tm != null:
		tm.start(int(normalized["elapsed_seconds"]))

	print_debug("GameManager: Restored slot '%s' (move_count=%d, elapsed=%ds)." % [
		_active_slot_key,
		_board.move_count,
		int(normalized["elapsed_seconds"]),
	])
	match_started.emit()
	match_state_changed.emit()

	if _mode == SaveManagerAutoLoad.MODE_VS_AI and _board.current_player != _human_mark and not _board.is_match_over():
		_schedule_ai_turn_if_needed()

	return true


## Clears the active in-memory match state and cancels any pending AI delay timer.
## Does not delete persisted slot files managed by SaveManager.
func clear_active_match() -> void:
	var was_thinking: bool = _cancel_pending_ai_turn()
	_board.reset()
	_undo_manager.clear()
	_match_loaded = false
	_match_completed_handled = false
	_active_slot_key = ""
	_mode = ""
	_ai_difficulty = ""
	_human_side_choice = ""
	_human_mark = 0
	_match_rng = null

	if was_thinking:
		ai_thinking_changed.emit(false)

	print_debug("GameManager: Cleared active match.")


func _begin_ai_match(
	difficulty: String,
	side_choice: String,
	resolved_human_mark: int,
	seeded_rng: RandomNumberGenerator
) -> void:
	var was_thinking: bool = _cancel_pending_ai_turn()
	_board.reset()
	_mode = SaveManagerAutoLoad.MODE_VS_AI
	_active_slot_key = difficulty
	_ai_difficulty = difficulty
	_human_side_choice = side_choice
	_human_mark = resolved_human_mark
	_match_rng = seeded_rng
	_undo_manager.configure(UndoManager.MODE_VS_AI, difficulty, resolved_human_mark)
	_match_loaded = true
	_match_completed_handled = false

	if was_thinking:
		ai_thinking_changed.emit(false)

	var tm: TimeManagerAutoLoad = _resolve_time_manager()
	if tm != null:
		tm.start(0)

	print_debug("GameManager: Started AI match (difficulty='%s', side_choice='%s', human_mark=%d)." % [
		_ai_difficulty,
		_human_side_choice,
		_human_mark,
	])
	match_started.emit()
	match_state_changed.emit()

	if _board.current_player != _human_mark:
		_schedule_ai_turn_if_needed()


func _resolve_human_mark(side_choice: String, rng: RandomNumberGenerator) -> int:
	if side_choice == SaveManagerAutoLoad.SIDE_X:
		return UltimateBoard.PLAYER_X
	if side_choice == SaveManagerAutoLoad.SIDE_O:
		return UltimateBoard.PLAYER_O
	return UltimateBoard.PLAYER_X if rng.randi_range(0, 1) == 0 else UltimateBoard.PLAYER_O


func _schedule_ai_turn_if_needed() -> void:
	if not is_match_active():
		return
	if _mode != SaveManagerAutoLoad.MODE_VS_AI:
		return
	if _board.current_player == _human_mark:
		return
	if _ai_turn_pending:
		return

	_ai_thinking = true
	_ai_turn_pending = true
	_ai_delay_remaining = maxf(ai_turn_delay_seconds, 0.0)
	ai_thinking_changed.emit(true)

	if _ai_delay_remaining <= 0.0:
		_execute_pending_ai_move()


func _execute_pending_ai_move() -> void:
	if not _ai_turn_pending:
		return
	if not is_match_active() or _mode != SaveManagerAutoLoad.MODE_VS_AI or _board.current_player == _human_mark:
		var was_thinking: bool = _cancel_pending_ai_turn()
		if was_thinking:
			ai_thinking_changed.emit(false)
		return

	var ai_mark: int = _board.current_player
	var choice: Dictionary = _ai_engine.choose_move(_board, ai_mark, _ai_difficulty, _match_rng)
	var sb: int = int(choice.get("sub_board", UltimateBoard.UNSET_INDEX))
	var cell: int = int(choice.get("cell", UltimateBoard.UNSET_INDEX))

	_ai_turn_pending = false
	_ai_delay_remaining = 0.0
	_ai_thinking = false

	if sb < 0 or cell < 0 or not _board.is_valid_move(sb, cell):
		push_warning("GameManager: UltimateAI returned invalid move (%d, %d) for difficulty '%s'." % [sb, cell, _ai_difficulty])
		ai_thinking_changed.emit(false)
		return

	_undo_manager.record_snapshot(_board)
	if not _board.make_move(sb, cell):
		push_warning("GameManager: Failed to apply AI move (%d, %d)." % [sb, cell])
		ai_thinking_changed.emit(false)
		return

	print_debug("GameManager: AI move committed at (%d, %d) by %d." % [sb, cell, ai_mark])
	move_committed.emit(sb, cell, ai_mark)

	if _board.is_match_over():
		var summary: Dictionary = _finalize_match_completion()
		match_state_changed.emit()
		if not summary.is_empty():
			match_completed.emit(summary)
	else:
		match_state_changed.emit()

	ai_thinking_changed.emit(false)


func _cancel_pending_ai_turn() -> bool:
	var was_thinking: bool = _ai_thinking or _ai_turn_pending
	_ai_thinking = false
	_ai_turn_pending = false
	_ai_delay_remaining = 0.0
	return was_thinking


func _finalize_match_completion() -> Dictionary:
	if _match_completed_handled:
		return {}
	if not _board.is_match_over():
		return {}

	_match_completed_handled = true
	var was_thinking: bool = _cancel_pending_ai_turn()

	var elapsed_seconds: int = 0
	var tm: TimeManagerAutoLoad = _resolve_time_manager()
	if tm != null:
		elapsed_seconds = maxi(tm.get_elapsed_seconds(), 0)
		tm.pause()

	var winner_mark: int = _board.get_winner()
	var outcome: String = _compute_outcome(winner_mark)

	var stats: StatsManagerAutoLoad = _resolve_stats_manager()
	if stats != null:
		if _mode == SaveManagerAutoLoad.MODE_VS_AI:
			stats.record_ai_match(_ai_difficulty, outcome, elapsed_seconds)
		elif _mode == SaveManagerAutoLoad.MODE_PASS_AND_PLAY:
			stats.record_pass_and_play_match(outcome)

	var sm: SaveManagerAutoLoad = _resolve_save_manager()
	if sm != null and _active_slot_key != "":
		sm.clear_save(_active_slot_key)

	if was_thinking:
		ai_thinking_changed.emit(false)

	var summary: Dictionary = {
		"mode": _mode,
		"slot_key": _active_slot_key,
		"ai_difficulty": _ai_difficulty,
		"human_mark": _human_mark,
		"match_status": int(_board.match_status),
		"winner_mark": winner_mark,
		"outcome": outcome,
		"elapsed_seconds": elapsed_seconds,
		"winning_macro_line": _board.winning_macro_line.duplicate(),
	}
	print_debug("GameManager: Match completed (slot='%s', outcome='%s', elapsed=%ds)." % [
		_active_slot_key,
		outcome,
		elapsed_seconds,
	])
	return summary


func _compute_outcome(winner_mark: int) -> String:
	if _mode == SaveManagerAutoLoad.MODE_VS_AI:
		if winner_mark == UltimateBoard.EMPTY:
			return StatsManagerAutoLoad.OUTCOME_DRAW
		if winner_mark == _human_mark:
			return StatsManagerAutoLoad.OUTCOME_WIN
		return StatsManagerAutoLoad.OUTCOME_LOSS
	if winner_mark == UltimateBoard.PLAYER_X:
		return StatsManagerAutoLoad.OUTCOME_X_WIN
	if winner_mark == UltimateBoard.PLAYER_O:
		return StatsManagerAutoLoad.OUTCOME_O_WIN
	return StatsManagerAutoLoad.OUTCOME_DRAW


func _resolve_time_manager() -> TimeManagerAutoLoad:
	if _time_manager != null and is_instance_valid(_time_manager):
		return _time_manager
	return _lookup_autoload("TimeManager") as TimeManagerAutoLoad


func _resolve_stats_manager() -> StatsManagerAutoLoad:
	if _stats_manager != null and is_instance_valid(_stats_manager):
		return _stats_manager
	return _lookup_autoload("StatsManager") as StatsManagerAutoLoad


func _resolve_save_manager() -> SaveManagerAutoLoad:
	if _save_manager != null and is_instance_valid(_save_manager):
		return _save_manager
	return _lookup_autoload("SaveManager") as SaveManagerAutoLoad


func _lookup_autoload(autoload_name: String) -> Node:
	if is_inside_tree():
		var direct: Node = get_node_or_null("/root/" + autoload_name)
		if direct != null and is_instance_valid(direct):
			return direct

	var main_loop: MainLoop = Engine.get_main_loop()
	if main_loop is SceneTree:
		var tree_root: Window = (main_loop as SceneTree).root
		if tree_root != null:
			var from_root: Node = tree_root.get_node_or_null(autoload_name)
			if from_root != null and is_instance_valid(from_root):
				return from_root

	var cursor: Node = get_parent()
	while cursor != null:
		var sibling: Node = cursor.get_node_or_null(autoload_name)
		if sibling != null and is_instance_valid(sibling) and sibling != self:
			return sibling
		if cursor is Window:
			break
		cursor = cursor.get_parent()

	return null
