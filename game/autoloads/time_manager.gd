class_name TimeManagerAutoLoad
extends Node

## Focus-aware match timer and mobile screen wake-lock autoload service.
## Tracks only active, focused, unpaused gameplay seconds, emits `time_updated`
## on start, whole-second ticks, and reset, and keeps the display awake strictly
## while active play is running.

## Emitted when the match timer starts, ticks one or more whole seconds, or resets.
signal time_updated(seconds: int, formatted_str: String)

var _elapsed_seconds: int = 0
var _accumulator: float = 0.0
var _running: bool = false
var _manually_paused: bool = false
var _focused: bool = true
var _keep_screen_on: bool = false


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_update_wake_lock(true)


func _process(delta: float) -> void:
	if not _is_counting() or delta <= 0.0:
		return

	_accumulator += delta
	if _accumulator >= 1.0:
		var whole_seconds: int = int(floor(_accumulator))
		_accumulator -= float(whole_seconds)
		_elapsed_seconds += whole_seconds
		time_updated.emit(_elapsed_seconds, format_time(_elapsed_seconds))


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_WM_WINDOW_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED:
			_focused = false
			_update_wake_lock()
		NOTIFICATION_APPLICATION_FOCUS_IN, NOTIFICATION_WM_WINDOW_FOCUS_IN, NOTIFICATION_APPLICATION_RESUMED:
			_focused = true
			_update_wake_lock()
		NOTIFICATION_EXIT_TREE:
			_set_keep_screen_on(false, true)


## Starts or restarts the match timer from `initial_seconds` (clamped to `>= 0`).
func start(initial_seconds: int = 0) -> void:
	_elapsed_seconds = maxi(initial_seconds, 0)
	_accumulator = 0.0
	_running = true
	_manually_paused = false
	_update_wake_lock()
	var formatted: String = format_time(_elapsed_seconds)
	print_debug("TimeManager: Started at %s (%d s)." % [formatted, _elapsed_seconds])
	time_updated.emit(_elapsed_seconds, formatted)


## Manually pauses active time accumulation and releases the screen wake lock.
func pause() -> void:
	_manually_paused = true
	_update_wake_lock()
	print_debug("TimeManager: Paused at %s." % format_time(_elapsed_seconds))


## Clears manual pause. Counting and wake lock resume only if running and focused.
func resume() -> void:
	_manually_paused = false
	_update_wake_lock()
	print_debug("TimeManager: Resumed (counting=%s)." % str(_is_counting()))


## Stops active counting and releases the wake lock while preserving elapsed seconds.
func stop() -> void:
	_running = false
	_manually_paused = false
	_accumulator = 0.0
	_update_wake_lock(true)
	print_debug("TimeManager: Stopped at %s." % format_time(_elapsed_seconds))


## Stops counting, clears elapsed time back to 0, releases wake lock, and emits `time_updated`.
func reset() -> void:
	_elapsed_seconds = 0
	_accumulator = 0.0
	_running = false
	_manually_paused = false
	_update_wake_lock(true)
	time_updated.emit(0, format_time(0))


## Returns the total elapsed whole seconds counted for the current match.
func get_elapsed_seconds() -> int:
	return _elapsed_seconds


## Returns the current elapsed time formatted as `"MM:SS"` or `"HH:MM:SS"`.
func get_formatted_time() -> String:
	return format_time(_elapsed_seconds)


## Returns `true` when the timer has been started and not stopped or reset.
func is_running() -> bool:
	return _running


## Returns `true` when paused explicitly via `pause()` (unaffected by focus loss).
func is_manually_paused() -> bool:
	return _manually_paused


## Returns `true` when the application/window currently holds focus.
func is_focused() -> bool:
	return _focused


## Formats `total_seconds` as `"MM:SS"` below 3600s and `"HH:MM:SS"` at 3600s+.
## Negative inputs are clamped to `0` (`"00:00"`).
static func format_time(total_seconds: int) -> String:
	var clamped: int = maxi(total_seconds, 0)
	@warning_ignore("integer_division")
	var hours: int = clamped / 3600
	@warning_ignore("integer_division")
	var minutes: int = (clamped % 3600) / 60
	var seconds: int = clamped % 60
	if hours > 0:
		return "%02d:%02d:%02d" % [hours, minutes, seconds]
	return "%02d:%02d" % [minutes, seconds]


func _is_counting() -> bool:
	return _running and _focused and not _manually_paused


func _update_wake_lock(force: bool = false) -> void:
	_set_keep_screen_on(_is_counting(), force)


func _set_keep_screen_on(enabled: bool, force: bool = false) -> void:
	if not force and _keep_screen_on == enabled:
		return
	_keep_screen_on = enabled
	if DisplayServer.get_name() != "headless":
		DisplayServer.screen_set_keep_on(enabled)
