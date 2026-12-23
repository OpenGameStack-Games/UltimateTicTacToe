class_name SaveManagerAutoLoad
extends Node

## Atomic mid-match persistence autoload service across five independent save slots.
## Maps "easy", "medium", "hard", "expert", and "pass_and_play" 1-to-1 with Main Menu
## buttons under `user://saves/`, writes via Windows-safe `<target>.tmp` write-flush-
## close-verify-rename, strictly validates and coerces loaded JSON fields to integers,
## auto-flushes on `GameManager.match_state_changed` and focus/close notifications, and
## never resurrects cleared slots after match completion.

const SCHEMA_VERSION: int = 1
const DEFAULT_SAVE_DIR: String = "user://saves"

const SLOT_EASY: String = "easy"
const SLOT_MEDIUM: String = "medium"
const SLOT_HARD: String = "hard"
const SLOT_EXPERT: String = "expert"
const SLOT_PASS_AND_PLAY: String = "pass_and_play"

const AI_DIFFICULTIES: Array[String] = [
	SLOT_EASY,
	SLOT_MEDIUM,
	SLOT_HARD,
	SLOT_EXPERT,
]

const VALID_SLOTS: Array[String] = [
	SLOT_EASY,
	SLOT_MEDIUM,
	SLOT_HARD,
	SLOT_EXPERT,
	SLOT_PASS_AND_PLAY,
]

const SLOT_FILES: Dictionary = {
	SLOT_EASY: "save_easy.json",
	SLOT_MEDIUM: "save_medium.json",
	SLOT_HARD: "save_hard.json",
	SLOT_EXPERT: "save_expert.json",
	SLOT_PASS_AND_PLAY: "save_pass_and_play.json",
}

const MODE_VS_AI: String = "vs_ai"
const MODE_PASS_AND_PLAY: String = "pass_and_play"

const SIDE_X: String = "x"
const SIDE_O: String = "o"
const SIDE_RANDOM: String = "random"

const VALID_SIDE_CHOICES: Array[String] = [
	SIDE_X,
	SIDE_O,
	SIDE_RANDOM,
]

const STATUS_IN_PROGRESS: String = "IN_PROGRESS"
const STATUS_COMPLETED: String = "COMPLETED"

const REQUIRED_KEYS: Array[String] = [
	"schema_version",
	"slot_key",
	"mode",
	"ai_difficulty",
	"human_side_choice",
	"human_mark",
	"cells",
	"sub_board_states",
	"active_target_board",
	"current_player",
	"last_move",
	"undo_history",
	"elapsed_seconds",
	"status",
]

var _save_dir: String = DEFAULT_SAVE_DIR
var _game_manager: GameManagerAutoLoad = null
var _connected_game_manager: GameManagerAutoLoad = null
var _time_manager: TimeManagerAutoLoad = null


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_connect_game_manager()
	call_deferred("_connect_game_manager")


func _exit_tree() -> void:
	_disconnect_game_manager()


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_WM_WINDOW_FOCUS_OUT, NOTIFICATION_WM_CLOSE_REQUEST:
			flush_save()
		NOTIFICATION_EXIT_TREE:
			_disconnect_game_manager()


## Overrides the directory where per-slot JSON save files are stored (for isolated tests).
func set_save_dir(dir_path: String) -> void:
	var trimmed: String = dir_path.strip_edges()
	if trimmed == "":
		push_warning("SaveManager.set_save_dir: Ignoring empty save directory.")
		return
	if trimmed.length() > 1 and trimmed.ends_with("/") and not trimmed.ends_with("://"):
		trimmed = trimmed.trim_suffix("/")
	_save_dir = trimmed


## Returns the currently configured save directory path.
func get_save_dir() -> String:
	return _save_dir


## Injects or clears the GameManager reference and updates signal wiring.
func set_game_manager(manager: GameManagerAutoLoad) -> void:
	_disconnect_game_manager()
	_game_manager = manager
	_connect_game_manager()


## Connects to `manager.match_state_changed` only when no GameManager is currently bound.
func connect_game_manager_if_unbound(manager: GameManagerAutoLoad) -> void:
	if manager == null or not is_instance_valid(manager):
		return
	if _game_manager != null or _connected_game_manager != null:
		return
	if not manager.match_state_changed.is_connected(_on_match_state_changed):
		manager.match_state_changed.connect(_on_match_state_changed)
	_connected_game_manager = manager


## Injects or clears the TimeManager reference used during `flush_save()`.
func set_time_manager(manager: TimeManagerAutoLoad) -> void:
	_time_manager = manager


## Returns the resolved file path for `slot_key`, or `""` if the slot key is invalid.
func get_slot_path(slot_key: String) -> String:
	var norm_slot: String = _normalize_slot_key(slot_key)
	if norm_slot == "":
		push_warning("SaveManager: Unknown slot key '%s'." % slot_key)
		return ""
	var file_name: String = str(SLOT_FILES.get(norm_slot, ""))
	return _save_dir.path_join(file_name)


## Returns `true` if `slot_key` has a valid, resumable `"IN_PROGRESS"` save file.
func has_save(slot_key: String) -> bool:
	var norm_slot: String = _normalize_slot_key(slot_key)
	if norm_slot == "":
		push_warning("SaveManager.has_save: Unknown slot key '%s'." % slot_key)
		return false
	var target_path: String = _save_dir.path_join(str(SLOT_FILES.get(norm_slot, "")))
	if not FileAccess.file_exists(target_path):
		return false
	return not load_match(norm_slot).is_empty()


## Validates and atomically persists `payload` to the file assigned to `slot_key`.
func save_match(slot_key: String, payload: Dictionary) -> bool:
	var norm_slot: String = _normalize_slot_key(slot_key)
	if norm_slot == "":
		push_warning("SaveManager.save_match: Unknown slot key '%s'." % slot_key)
		return false

	var normalized: Dictionary = validate_and_normalize_payload(norm_slot, payload)
	if normalized.is_empty():
		return false

	var target_path: String = _save_dir.path_join(str(SLOT_FILES.get(norm_slot, "")))
	var abs_target: String = ProjectSettings.globalize_path(target_path)
	var abs_dir: String = abs_target.get_base_dir()
	var mkdir_err: Error = DirAccess.make_dir_recursive_absolute(abs_dir)
	if mkdir_err != OK:
		push_warning("SaveManager.save_match: Failed to create save directory '%s' (error %d)." % [abs_dir, mkdir_err])
		return false

	var tmp_path: String = target_path + ".tmp"
	var abs_tmp: String = abs_target + ".tmp"
	var file: FileAccess = FileAccess.open(tmp_path, FileAccess.WRITE)
	if file == null:
		push_warning("SaveManager.save_match: Failed to open temp file '%s' (error %d)." % [tmp_path, FileAccess.get_open_error()])
		return false

	var serialized: String = JSON.stringify(normalized, "\t")
	file.store_string(serialized)
	file.flush()
	var write_err: Error = file.get_error()
	file.close()

	if write_err != OK:
		push_warning("SaveManager.save_match: Failed writing temp file '%s' (error %d)." % [tmp_path, write_err])
		_remove_file_if_exists(abs_tmp)
		return false

	if not _verify_temp_file(tmp_path):
		push_warning("SaveManager.save_match: Verification failed for temp file '%s'." % tmp_path)
		_remove_file_if_exists(abs_tmp)
		return false

	var rename_err: Error = DirAccess.rename_absolute(abs_tmp, abs_target)
	if rename_err != OK:
		push_warning("SaveManager.save_match: Failed atomic rename from '%s' to '%s' (error %d)." % [abs_tmp, abs_target, rename_err])
		_remove_file_if_exists(abs_tmp)
		return false

	print_debug("SaveManager: Saved slot '%s' (status=%s, elapsed=%ds)." % [
		norm_slot,
		str(normalized.get("status", "")),
		int(normalized.get("elapsed_seconds", 0)),
	])
	return true


## Loads, validates, and returns a normalized `"IN_PROGRESS"` match dictionary for `slot_key`.
## Returns `{}` when missing, unreadable, malformed, schema-invalid, or non-`"IN_PROGRESS"`.
func load_match(slot_key: String) -> Dictionary:
	var norm_slot: String = _normalize_slot_key(slot_key)
	if norm_slot == "":
		push_warning("SaveManager.load_match: Unknown slot key '%s'." % slot_key)
		return {}

	var target_path: String = _save_dir.path_join(str(SLOT_FILES.get(norm_slot, "")))
	if not FileAccess.file_exists(target_path):
		print_debug("SaveManager: No save file for slot '%s' at '%s'." % [norm_slot, target_path])
		return {}

	var file: FileAccess = FileAccess.open(target_path, FileAccess.READ)
	if file == null:
		push_warning("SaveManager.load_match: Unable to open '%s' (error %d)." % [target_path, FileAccess.get_open_error()])
		return {}

	var raw_text: String = file.get_as_text()
	file.close()

	if raw_text.strip_edges() == "":
		push_warning("SaveManager.load_match: Save file '%s' is empty." % target_path)
		return {}

	var json_parser: JSON = JSON.new()
	var parse_err: Error = json_parser.parse(raw_text)
	if parse_err != OK:
		push_warning("SaveManager.load_match: Malformed JSON in '%s' (line %d: %s)." % [
			target_path,
			json_parser.get_error_line(),
			json_parser.get_error_message(),
		])
		return {}

	var root_variant: Variant = json_parser.data
	if not (root_variant is Dictionary):
		push_warning("SaveManager.load_match: Root JSON value in '%s' is not a Dictionary." % target_path)
		return {}

	var normalized: Dictionary = validate_and_normalize_payload(norm_slot, root_variant as Dictionary)
	if normalized.is_empty():
		return {}

	var save_status: String = str(normalized.get("status", ""))
	if save_status != STATUS_IN_PROGRESS:
		print_debug("SaveManager: Slot '%s' has non-resumable status '%s'." % [norm_slot, save_status])
		return {}

	return normalized


## Removes the persisted save file and any stale `.tmp` file for `slot_key`.
func clear_save(slot_key: String) -> void:
	var norm_slot: String = _normalize_slot_key(slot_key)
	if norm_slot == "":
		push_warning("SaveManager.clear_save: Unknown slot key '%s'." % slot_key)
		return

	var target_path: String = _save_dir.path_join(str(SLOT_FILES.get(norm_slot, "")))
	var abs_target: String = ProjectSettings.globalize_path(target_path)
	var abs_tmp: String = abs_target + ".tmp"
	_remove_file_if_exists(abs_target)
	_remove_file_if_exists(abs_tmp)
	print_debug("SaveManager: Cleared slot '%s'." % norm_slot)


## Removes all five slot save files and any stale `.tmp` files.
func clear_all_saves() -> void:
	for slot_key: String in VALID_SLOTS:
		clear_save(slot_key)


## Flushes the active GameManager match strictly when it is present and `"IN_PROGRESS"`.
## Never resurrects a completed or cleared save slot.
func flush_save() -> bool:
	var gm: GameManagerAutoLoad = _resolve_game_manager()
	if gm == null:
		return false
	if not gm.is_match_active():
		return false

	var payload: Dictionary = gm.serialize_active_match()
	if payload.is_empty():
		return false

	if str(payload.get("status", "")) != STATUS_IN_PROGRESS:
		return false

	var norm_slot: String = _normalize_slot_key(str(payload.get("slot_key", "")))
	if norm_slot == "":
		push_warning("SaveManager.flush_save: Active match reported unknown slot_key.")
		return false

	# Only override elapsed_seconds when a TimeManager was explicitly injected on SaveManager.
	if _time_manager != null and is_instance_valid(_time_manager):
		payload["elapsed_seconds"] = maxi(_time_manager.get_elapsed_seconds(), 0)

	return save_match(norm_slot, payload)


## Validates `raw` against the full save schema and returns a deep-copied Dictionary with
## strict `int` / `Array[int]` coercion. Returns `{}` and logs `push_warning` on failure.
static func validate_and_normalize_payload(expected_slot_key: String, raw: Dictionary) -> Dictionary:
	if raw.is_empty():
		push_warning("SaveManager: Save payload is empty.")
		return {}

	for key: String in REQUIRED_KEYS:
		if not raw.has(key):
			push_warning("SaveManager: Save payload missing required key '%s'." % key)
			return {}

	var raw_version_variant: Variant = raw.get("schema_version", null)
	if not UltimateBoard.is_whole_number(raw_version_variant):
		push_warning("SaveManager: 'schema_version' must be an integer.")
		return {}
	var parsed_version: int = int(raw_version_variant)
	if parsed_version != SCHEMA_VERSION:
		push_warning("SaveManager: Unsupported 'schema_version' %d (expected %d)." % [parsed_version, SCHEMA_VERSION])
		return {}

	var raw_slot_variant: Variant = raw.get("slot_key", null)
	if not (raw_slot_variant is String):
		push_warning("SaveManager: 'slot_key' must be a String.")
		return {}
	var parsed_slot: String = _normalize_slot_key(raw_slot_variant as String)
	if parsed_slot == "":
		push_warning("SaveManager: Invalid 'slot_key' value '%s'." % str(raw_slot_variant))
		return {}

	var trimmed_expected: String = expected_slot_key.strip_edges()
	if trimmed_expected != "":
		var norm_expected: String = _normalize_slot_key(trimmed_expected)
		if norm_expected == "" or parsed_slot != norm_expected:
			push_warning("SaveManager: 'slot_key' mismatch (payload='%s', expected='%s')." % [parsed_slot, expected_slot_key])
			return {}

	var raw_mode_variant: Variant = raw.get("mode", null)
	if not (raw_mode_variant is String):
		push_warning("SaveManager: 'mode' must be a String.")
		return {}
	var parsed_mode: String = (raw_mode_variant as String).strip_edges().to_lower()
	if parsed_mode != MODE_VS_AI and parsed_mode != MODE_PASS_AND_PLAY:
		push_warning("SaveManager: Invalid 'mode' value '%s'." % parsed_mode)
		return {}

	var raw_diff_variant: Variant = raw.get("ai_difficulty", null)
	if not (raw_diff_variant is String):
		push_warning("SaveManager: 'ai_difficulty' must be a String.")
		return {}
	var parsed_diff: String = (raw_diff_variant as String).strip_edges().to_lower()

	var raw_side_variant: Variant = raw.get("human_side_choice", null)
	if not (raw_side_variant is String):
		push_warning("SaveManager: 'human_side_choice' must be a String.")
		return {}
	var parsed_side: String = (raw_side_variant as String).strip_edges().to_lower()

	var raw_human_mark_variant: Variant = raw.get("human_mark", null)
	if not UltimateBoard.is_whole_number(raw_human_mark_variant):
		push_warning("SaveManager: 'human_mark' must be an integer.")
		return {}
	var parsed_human_mark: int = int(raw_human_mark_variant)

	if parsed_slot == SLOT_PASS_AND_PLAY:
		if parsed_mode != MODE_PASS_AND_PLAY:
			push_warning("SaveManager: Slot 'pass_and_play' requires mode 'pass_and_play'.")
			return {}
		if parsed_diff != "":
			push_warning("SaveManager: Pass & Play save requires empty 'ai_difficulty'.")
			return {}
		if parsed_side != "":
			push_warning("SaveManager: Pass & Play save requires empty 'human_side_choice'.")
			return {}
		if parsed_human_mark != 0:
			push_warning("SaveManager: Pass & Play save requires 'human_mark' == 0.")
			return {}
	else:
		if parsed_mode != MODE_VS_AI:
			push_warning("SaveManager: AI slot '%s' requires mode 'vs_ai'." % parsed_slot)
			return {}
		if parsed_diff != parsed_slot:
			push_warning("SaveManager: 'ai_difficulty' '%s' does not match slot '%s'." % [parsed_diff, parsed_slot])
			return {}
		if not VALID_SIDE_CHOICES.has(parsed_side):
			push_warning("SaveManager: Invalid 'human_side_choice' '%s' for vs_ai." % parsed_side)
			return {}
		if parsed_human_mark != UltimateBoard.PLAYER_X and parsed_human_mark != UltimateBoard.PLAYER_O:
			push_warning("SaveManager: Invalid 'human_mark' %d for vs_ai." % parsed_human_mark)
			return {}
		if parsed_side == SIDE_X and parsed_human_mark != UltimateBoard.PLAYER_X:
			push_warning("SaveManager: 'human_side_choice' 'x' conflicts with human_mark %d." % parsed_human_mark)
			return {}
		if parsed_side == SIDE_O and parsed_human_mark != UltimateBoard.PLAYER_O:
			push_warning("SaveManager: 'human_side_choice' 'o' conflicts with human_mark %d." % parsed_human_mark)
			return {}

	var raw_elapsed_variant: Variant = raw.get("elapsed_seconds", null)
	if not UltimateBoard.is_whole_number(raw_elapsed_variant):
		push_warning("SaveManager: 'elapsed_seconds' must be an integer.")
		return {}
	var parsed_elapsed: int = int(raw_elapsed_variant)
	if parsed_elapsed < 0:
		push_warning("SaveManager: 'elapsed_seconds' must be >= 0 (got %d)." % parsed_elapsed)
		return {}

	var raw_status_variant: Variant = raw.get("status", null)
	if not (raw_status_variant is String):
		push_warning("SaveManager: 'status' must be a String.")
		return {}
	var parsed_status: String = (raw_status_variant as String).strip_edges().to_upper()
	if parsed_status != STATUS_IN_PROGRESS and parsed_status != STATUS_COMPLETED:
		push_warning("SaveManager: Invalid 'status' value '%s'." % parsed_status)
		return {}

	var board_payload: Dictionary = {
		"cells": raw.get("cells", null),
		"sub_board_states": raw.get("sub_board_states", null),
		"active_target_board": raw.get("active_target_board", null),
		"current_player": raw.get("current_player", null),
		"last_move": raw.get("last_move", null),
	}
	if raw.has("move_count"):
		board_payload["move_count"] = raw.get("move_count", null)
	if raw.has("match_status"):
		board_payload["match_status"] = raw.get("match_status", null)
	if raw.has("winning_macro_line"):
		board_payload["winning_macro_line"] = raw.get("winning_macro_line", null)

	var board_validator: UltimateBoard = UltimateBoard.new()
	if not board_validator.from_dict(board_payload):
		push_warning("SaveManager: Board state validation failed for slot '%s'." % parsed_slot)
		return {}
	if parsed_status == STATUS_IN_PROGRESS and board_validator.is_match_over():
		push_warning("SaveManager: Slot '%s' is marked IN_PROGRESS but board is already finished." % parsed_slot)
		return {}

	var raw_history_variant: Variant = raw.get("undo_history", null)
	if not (raw_history_variant is Array):
		push_warning("SaveManager: 'undo_history' must be an Array.")
		return {}
	var undo_validator: UndoManager = UndoManager.new()
	undo_validator.configure(parsed_mode, parsed_diff, parsed_human_mark)
	if not undo_validator.import_history(raw_history_variant as Array):
		push_warning("SaveManager: 'undo_history' validation failed for slot '%s'." % parsed_slot)
		return {}

	return {
		"schema_version": parsed_version,
		"slot_key": parsed_slot,
		"mode": parsed_mode,
		"ai_difficulty": parsed_diff,
		"human_side_choice": parsed_side,
		"human_mark": parsed_human_mark,
		"cells": board_validator.cells.duplicate(),
		"sub_board_states": board_validator.sub_board_states.duplicate(),
		"active_target_board": board_validator.active_target_board,
		"current_player": board_validator.current_player,
		"last_move": {
			"sub_board": int(board_validator.last_move.get("sub_board", UltimateBoard.UNSET_INDEX)),
			"cell": int(board_validator.last_move.get("cell", UltimateBoard.UNSET_INDEX)),
		},
		"undo_history": undo_validator.export_history(),
		"elapsed_seconds": parsed_elapsed,
		"status": parsed_status,
	}


static func _normalize_slot_key(slot_key: String) -> String:
	var norm: String = slot_key.strip_edges().to_lower()
	if VALID_SLOTS.has(norm):
		return norm
	return ""


func _on_match_state_changed() -> void:
	flush_save()


func _connect_game_manager() -> void:
	var target: GameManagerAutoLoad = _resolve_game_manager()
	if target == _connected_game_manager:
		return
	_disconnect_game_manager()
	if target != null and not target.match_state_changed.is_connected(_on_match_state_changed):
		target.match_state_changed.connect(_on_match_state_changed)
		_connected_game_manager = target


func _disconnect_game_manager() -> void:
	if _connected_game_manager != null and is_instance_valid(_connected_game_manager):
		if _connected_game_manager.match_state_changed.is_connected(_on_match_state_changed):
			_connected_game_manager.match_state_changed.disconnect(_on_match_state_changed)
	_connected_game_manager = null


func _resolve_game_manager() -> GameManagerAutoLoad:
	if _game_manager != null and is_instance_valid(_game_manager):
		return _game_manager
	return _lookup_autoload("GameManager") as GameManagerAutoLoad


func _resolve_time_manager() -> TimeManagerAutoLoad:
	if _time_manager != null and is_instance_valid(_time_manager):
		return _time_manager
	return _lookup_autoload("TimeManager") as TimeManagerAutoLoad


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


func _verify_temp_file(tmp_path: String) -> bool:
	if not FileAccess.file_exists(tmp_path):
		return false
	var verify_file: FileAccess = FileAccess.open(tmp_path, FileAccess.READ)
	if verify_file == null:
		return false
	var text: String = verify_file.get_as_text()
	verify_file.close()
	if text.strip_edges() == "":
		return false
	var parser: JSON = JSON.new()
	if parser.parse(text) != OK:
		return false
	return parser.data is Dictionary


func _remove_file_if_exists(abs_path: String) -> void:
	if FileAccess.file_exists(abs_path):
		DirAccess.remove_absolute(abs_path)
