class_name StatsManagerAutoLoad
extends Node

## Segregated lifetime player statistics autoload service.
## Persists per-difficulty AI metrics ("easy", "medium", "hard", "expert") and
## local 2-player "pass_and_play" counts atomically as JSON, strictly coercing
## numeric values to integers and recovering cleanly from corrupt or missing files.

## Emitted when a stats bucket is updated by a recorded match or `reset_stats()`.
signal stats_updated(bucket_key: String, bucket_stats: Dictionary)

const DEFAULT_STATS_PATH: String = "user://stats.json"

const BUCKET_EASY: String = "easy"
const BUCKET_MEDIUM: String = "medium"
const BUCKET_HARD: String = "hard"
const BUCKET_EXPERT: String = "expert"
const BUCKET_PASS_AND_PLAY: String = "pass_and_play"

const AI_DIFFICULTIES: Array[String] = [
	BUCKET_EASY,
	BUCKET_MEDIUM,
	BUCKET_HARD,
	BUCKET_EXPERT,
]

const OUTCOME_WIN: String = "win"
const OUTCOME_LOSS: String = "loss"
const OUTCOME_DRAW: String = "draw"
const OUTCOME_X_WIN: String = "x_win"
const OUTCOME_O_WIN: String = "o_win"

const BEST_TIME_UNSET: String = "--:--"

const _MIN_SAFE_INT_FLOAT: float = -2147483648.0
const _MAX_SAFE_INT_FLOAT: float = 2147483647.0

var _stats_path: String = DEFAULT_STATS_PATH
var _stats: Dictionary = {}


func _init() -> void:
	_stats = _create_default_stats()


func _ready() -> void:
	load_stats()


## Overrides the persistence file path (for isolated tests) and reloads stats from it.
func set_stats_path(path: String) -> void:
	var trimmed: String = path.strip_edges()
	if trimmed == "":
		push_warning("StatsManager.set_stats_path: Ignoring empty path.")
		return
	_stats_path = trimmed
	load_stats()


## Returns the active JSON persistence path.
func get_stats_path() -> String:
	return _stats_path


## Loads and normalizes statistics from disk, falling back to zeroed defaults on failure.
func load_stats() -> void:
	_stats = _create_default_stats()

	if not FileAccess.file_exists(_stats_path):
		push_warning("StatsManager: Stats file missing at '%s', initializing defaults." % _stats_path)
		return

	var file: FileAccess = FileAccess.open(_stats_path, FileAccess.READ)
	if file == null:
		push_warning("StatsManager: Unable to open stats file at '%s' (error %d), initializing defaults." % [_stats_path, FileAccess.get_open_error()])
		return

	var raw_text: String = file.get_as_text()
	file.close()

	if raw_text.strip_edges() == "":
		push_warning("StatsManager: Stats file at '%s' is empty, initializing defaults." % _stats_path)
		return

	var json_parser: JSON = JSON.new()
	var parse_err: Error = json_parser.parse(raw_text)
	if parse_err != OK:
		push_warning("StatsManager: Malformed JSON in '%s' (line %d: %s), initializing defaults." % [_stats_path, json_parser.get_error_line(), json_parser.get_error_message()])
		return

	var parsed_root: Variant = json_parser.data
	if not (parsed_root is Dictionary):
		push_warning("StatsManager: Root JSON value in '%s' is not a Dictionary, initializing defaults." % _stats_path)
		return

	var root_dict: Dictionary = parsed_root as Dictionary
	for difficulty: String in AI_DIFFICULTIES:
		var bucket_variant: Variant = root_dict.get(difficulty, null)
		if bucket_variant is Dictionary:
			_stats[difficulty] = _normalize_ai_bucket(bucket_variant as Dictionary)

	var pp_variant: Variant = root_dict.get(BUCKET_PASS_AND_PLAY, null)
	if pp_variant is Dictionary:
		_stats[BUCKET_PASS_AND_PLAY] = _normalize_pass_and_play_bucket(pp_variant as Dictionary)


## Records a completed Single Player vs. AI match in its segregated difficulty bucket.
func record_ai_match(difficulty: String, outcome: String, elapsed_seconds: int) -> void:
	var norm_difficulty: String = difficulty.strip_edges().to_lower()
	if not AI_DIFFICULTIES.has(norm_difficulty):
		push_warning("StatsManager.record_ai_match: Invalid difficulty '%s'." % difficulty)
		return

	var norm_outcome: String = outcome.strip_edges().to_lower()
	if norm_outcome != OUTCOME_WIN and norm_outcome != OUTCOME_LOSS and norm_outcome != OUTCOME_DRAW:
		push_warning("StatsManager.record_ai_match: Invalid outcome '%s'." % outcome)
		return

	var bucket: Dictionary = _stats[norm_difficulty] as Dictionary
	var games_played: int = int(bucket.get("games_played", 0)) + 1
	var wins: int = int(bucket.get("wins", 0))
	var losses: int = int(bucket.get("losses", 0))
	var draws: int = int(bucket.get("draws", 0))
	var current_streak: int = int(bucket.get("current_streak", 0))
	var best_streak: int = int(bucket.get("best_streak", 0))
	var fastest_win_seconds: int = int(bucket.get("fastest_win_seconds", 0))

	match norm_outcome:
		OUTCOME_WIN:
			wins += 1
			current_streak += 1
			best_streak = maxi(best_streak, current_streak)
			if elapsed_seconds > 0 and (fastest_win_seconds == 0 or elapsed_seconds < fastest_win_seconds):
				fastest_win_seconds = elapsed_seconds
		OUTCOME_LOSS:
			losses += 1
			current_streak = 0
		OUTCOME_DRAW:
			draws += 1
			current_streak = 0

	bucket["games_played"] = games_played
	bucket["wins"] = wins
	bucket["losses"] = losses
	bucket["draws"] = draws
	bucket["win_rate_percent"] = _calculate_win_rate(wins, games_played)
	bucket["current_streak"] = current_streak
	bucket["best_streak"] = best_streak
	bucket["fastest_win_seconds"] = fastest_win_seconds

	_save_stats()
	var snapshot: Dictionary = bucket.duplicate(true)
	print_debug("StatsManager: Recorded AI match (%s, %s, %d s)." % [norm_difficulty, norm_outcome, elapsed_seconds])
	stats_updated.emit(norm_difficulty, snapshot)


## Records a completed local 2-player Pass & Play match in its dedicated bucket.
func record_pass_and_play_match(outcome: String) -> void:
	var norm_outcome: String = outcome.strip_edges().to_lower()
	if norm_outcome != OUTCOME_X_WIN and norm_outcome != OUTCOME_O_WIN and norm_outcome != OUTCOME_DRAW:
		push_warning("StatsManager.record_pass_and_play_match: Invalid outcome '%s'." % outcome)
		return

	var bucket: Dictionary = _stats[BUCKET_PASS_AND_PLAY] as Dictionary
	var games_played: int = int(bucket.get("games_played", 0)) + 1
	var x_wins: int = int(bucket.get("x_wins", 0))
	var o_wins: int = int(bucket.get("o_wins", 0))
	var draws: int = int(bucket.get("draws", 0))

	match norm_outcome:
		OUTCOME_X_WIN:
			x_wins += 1
		OUTCOME_O_WIN:
			o_wins += 1
		OUTCOME_DRAW:
			draws += 1

	bucket["games_played"] = games_played
	bucket["x_wins"] = x_wins
	bucket["o_wins"] = o_wins
	bucket["draws"] = draws

	_save_stats()
	var snapshot: Dictionary = bucket.duplicate(true)
	print_debug("StatsManager: Recorded Pass & Play match (%s)." % norm_outcome)
	stats_updated.emit(BUCKET_PASS_AND_PLAY, snapshot)


## Returns a deep copy of the stats dictionary for the given AI difficulty bucket.
func get_ai_stats(difficulty: String) -> Dictionary:
	var norm_difficulty: String = difficulty.strip_edges().to_lower()
	if not AI_DIFFICULTIES.has(norm_difficulty):
		push_warning("StatsManager.get_ai_stats: Invalid difficulty '%s'." % difficulty)
		return _create_default_ai_bucket()
	return (_stats[norm_difficulty] as Dictionary).duplicate(true)


## Returns a deep copy of the Pass & Play stats bucket.
func get_pass_and_play_stats() -> Dictionary:
	return (_stats[BUCKET_PASS_AND_PLAY] as Dictionary).duplicate(true)


## Returns a deep copy of all segregated statistics buckets.
func get_all_stats() -> Dictionary:
	return _stats.duplicate(true)


## Resets every AI tier and Pass & Play bucket to zeroed defaults, saves, and notifies listeners.
func reset_stats() -> void:
	_stats = _create_default_stats()
	_save_stats()
	print_debug("StatsManager: Reset all statistics buckets.")
	for difficulty: String in AI_DIFFICULTIES:
		stats_updated.emit(difficulty, get_ai_stats(difficulty))
	stats_updated.emit(BUCKET_PASS_AND_PLAY, get_pass_and_play_stats())


## Formats a fastest-win duration: `"--:--"` when unset (`<= 0`), or `"MM:SS"` / `"HH:MM:SS"` otherwise.
static func format_best_time(seconds: int) -> String:
	if seconds <= 0:
		return BEST_TIME_UNSET
	return TimeManagerAutoLoad.format_time(seconds)


func _save_stats() -> bool:
	var abs_target: String = ProjectSettings.globalize_path(_stats_path)
	var abs_dir: String = abs_target.get_base_dir()
	var mkdir_err: Error = DirAccess.make_dir_recursive_absolute(abs_dir)
	if mkdir_err != OK:
		push_warning("StatsManager: Failed to create stats directory '%s' (error %d)." % [abs_dir, mkdir_err])
		return false

	var tmp_path: String = _stats_path + ".tmp"
	var abs_tmp: String = abs_target + ".tmp"
	var file: FileAccess = FileAccess.open(tmp_path, FileAccess.WRITE)
	if file == null:
		push_warning("StatsManager: Failed to open temporary stats file '%s' (error %d)." % [tmp_path, FileAccess.get_open_error()])
		return false

	var serialized: String = JSON.stringify(_stats, "\t")
	file.store_string(serialized)
	file.flush()
	var write_err: Error = file.get_error()
	file.close()

	if write_err != OK:
		push_warning("StatsManager: Failed writing temporary stats file '%s' (error %d)." % [tmp_path, write_err])
		_remove_temp_file(abs_tmp)
		return false

	if not _verify_temp_file(tmp_path):
		push_warning("StatsManager: Verification failed for temporary stats file '%s'." % tmp_path)
		_remove_temp_file(abs_tmp)
		return false

	var rename_err: Error = DirAccess.rename_absolute(abs_tmp, abs_target)
	if rename_err != OK:
		push_warning("StatsManager: Failed atomic rename from '%s' to '%s' (error %d)." % [abs_tmp, abs_target, rename_err])
		_remove_temp_file(abs_tmp)
		return false

	return true


func _verify_temp_file(tmp_path: String) -> bool:
	if not FileAccess.file_exists(tmp_path):
		return false
	var verify_file: FileAccess = FileAccess.open(tmp_path, FileAccess.READ)
	if verify_file == null:
		return false
	var has_content: bool = verify_file.get_length() > 0
	verify_file.close()
	return has_content


func _remove_temp_file(abs_tmp: String) -> void:
	if FileAccess.file_exists(abs_tmp):
		DirAccess.remove_absolute(abs_tmp)


func _create_default_stats() -> Dictionary:
	return {
		BUCKET_EASY: _create_default_ai_bucket(),
		BUCKET_MEDIUM: _create_default_ai_bucket(),
		BUCKET_HARD: _create_default_ai_bucket(),
		BUCKET_EXPERT: _create_default_ai_bucket(),
		BUCKET_PASS_AND_PLAY: _create_default_pass_and_play_bucket(),
	}


func _create_default_ai_bucket() -> Dictionary:
	return {
		"games_played": 0,
		"wins": 0,
		"losses": 0,
		"draws": 0,
		"win_rate_percent": 0,
		"current_streak": 0,
		"best_streak": 0,
		"fastest_win_seconds": 0,
	}


func _create_default_pass_and_play_bucket() -> Dictionary:
	return {
		"games_played": 0,
		"x_wins": 0,
		"o_wins": 0,
		"draws": 0,
	}


func _normalize_ai_bucket(raw: Dictionary) -> Dictionary:
	var games_played: int = maxi(_coerce_int(raw.get("games_played", 0), 0), 0)
	var wins: int = maxi(_coerce_int(raw.get("wins", 0), 0), 0)
	var losses: int = maxi(_coerce_int(raw.get("losses", 0), 0), 0)
	var draws: int = maxi(_coerce_int(raw.get("draws", 0), 0), 0)
	var current_streak: int = maxi(_coerce_int(raw.get("current_streak", 0), 0), 0)
	var best_streak: int = maxi(_coerce_int(raw.get("best_streak", 0), 0), 0)
	var fastest_win_seconds: int = maxi(_coerce_int(raw.get("fastest_win_seconds", 0), 0), 0)
	if wins == 0:
		fastest_win_seconds = 0
	return {
		"games_played": games_played,
		"wins": wins,
		"losses": losses,
		"draws": draws,
		"win_rate_percent": _calculate_win_rate(wins, games_played),
		"current_streak": current_streak,
		"best_streak": best_streak,
		"fastest_win_seconds": fastest_win_seconds,
	}


func _normalize_pass_and_play_bucket(raw: Dictionary) -> Dictionary:
	return {
		"games_played": maxi(_coerce_int(raw.get("games_played", 0), 0), 0),
		"x_wins": maxi(_coerce_int(raw.get("x_wins", 0), 0), 0),
		"o_wins": maxi(_coerce_int(raw.get("o_wins", 0), 0), 0),
		"draws": maxi(_coerce_int(raw.get("draws", 0), 0), 0),
	}


static func _calculate_win_rate(wins: int, games_played: int) -> int:
	if games_played <= 0:
		return 0
	return roundi((float(wins) / float(games_played)) * 100.0)


static func _coerce_int(value: Variant, fallback: int = 0) -> int:
	if value is int:
		return value as int
	if value is float:
		var float_val: float = value as float
		if is_finite(float_val) and float_val >= _MIN_SAFE_INT_FLOAT and float_val <= _MAX_SAFE_INT_FLOAT:
			return int(round(float_val))
		return fallback
	if value is String:
		var text: String = (value as String).strip_edges()
		if text.is_valid_int():
			return text.to_int()
		if text.is_valid_float():
			var parsed_float: float = text.to_float()
			if is_finite(parsed_float) and parsed_float >= _MIN_SAFE_INT_FLOAT and parsed_float <= _MAX_SAFE_INT_FLOAT:
				return int(round(parsed_float))
	return fallback
