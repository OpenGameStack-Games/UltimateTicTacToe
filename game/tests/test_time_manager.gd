extends "res://tests/test_base.gd"

## Unit tests for TimeManagerAutoLoad timing, focus-aware pausing, formatting, and teardown.

var _time_manager: TimeManagerAutoLoad = null


func before_each() -> void:
	_time_manager = TimeManagerAutoLoad.new()
	if test_root_window != null:
		test_root_window.add_child(_time_manager)


func after_each() -> void:
	if _time_manager != null and is_instance_valid(_time_manager):
		_time_manager.free()
	_time_manager = null


func test_autoload_file_and_project_registration() -> void:
	assert_file_exists("res://autoloads/time_manager.gd", "time_manager.gd must exist in res://autoloads/.")
	var proj_file: FileAccess = FileAccess.open("res://project.godot", FileAccess.READ)
	assert_not_null(proj_file, "project.godot must be readable.")
	if proj_file != null:
		var content: String = proj_file.get_as_text()
		proj_file.close()
		assert_contains(
			content,
			"TimeManager=\"*res://autoloads/time_manager.gd\"",
			"TimeManager autoload must be registered in project.godot."
		)


func test_initial_state_and_process_mode() -> void:
	assert_eq(_time_manager.process_mode, Node.PROCESS_MODE_ALWAYS, "TimeManager must use PROCESS_MODE_ALWAYS.")
	assert_eq(_time_manager.get_elapsed_seconds(), 0, "Initial elapsed seconds must be 0.")
	assert_eq(_time_manager.get_formatted_time(), "00:00", "Initial formatted time must be '00:00'.")
	assert_false(_time_manager.is_running(), "Timer must not be running initially.")
	assert_false(_time_manager.is_manually_paused(), "Timer must not be manually paused initially.")
	assert_true(_time_manager.is_focused(), "Timer must default to focused.")


func test_format_time_edge_cases() -> void:
	assert_eq(TimeManagerAutoLoad.format_time(-5), "00:00", "Negative seconds must clamp to '00:00'.")
	assert_eq(TimeManagerAutoLoad.format_time(0), "00:00", "0 seconds must format as '00:00'.")
	assert_eq(TimeManagerAutoLoad.format_time(59), "00:59", "59 seconds must format as '00:59'.")
	assert_eq(TimeManagerAutoLoad.format_time(65), "01:05", "65 seconds must format as '01:05'.")
	assert_eq(TimeManagerAutoLoad.format_time(3599), "59:59", "3599 seconds must format as '59:59'.")
	assert_eq(TimeManagerAutoLoad.format_time(3600), "01:00:00", "3600 seconds must format as '01:00:00'.")
	assert_eq(TimeManagerAutoLoad.format_time(3661), "01:01:01", "3661 seconds must format as '01:01:01'.")


func test_whole_second_accumulation_and_signals() -> void:
	var emitted_seconds: Array[int] = []
	var emitted_formatted: Array[String] = []
	_time_manager.time_updated.connect(func(secs: int, formatted: String) -> void:
		emitted_seconds.append(secs)
		emitted_formatted.append(formatted)
	)

	_time_manager.start()
	assert_true(_time_manager.is_running(), "Timer must be running after start().")
	assert_eq(emitted_seconds, [0], "start() must emit initial 0s update.")
	assert_eq(emitted_formatted, ["00:00"], "start() must emit '00:00'.")

	_time_manager._process(0.6)
	assert_eq(_time_manager.get_elapsed_seconds(), 0, "Sub-second delta must not increment elapsed seconds.")
	assert_eq(emitted_seconds.size(), 1, "Sub-second delta must not emit time_updated.")

	_time_manager._process(0.6)
	assert_eq(_time_manager.get_elapsed_seconds(), 1, "Crossing 1.0s must increment elapsed seconds to 1.")
	assert_eq(emitted_seconds, [0, 1], "First whole second must emit time_updated(1, '00:01').")
	assert_eq(emitted_formatted, ["00:00", "00:01"], "Formatted tick must match '00:01'.")

	_time_manager._process(0.8)
	assert_eq(_time_manager.get_elapsed_seconds(), 2, "Preserved 0.2s remainder + 0.8s must reach 2s.")
	assert_eq(emitted_seconds, [0, 1, 2], "Second tick must emit time_updated(2, '00:02').")

	_time_manager.reset()
	assert_false(_time_manager.is_running(), "reset() must stop running state.")
	assert_eq(_time_manager.get_elapsed_seconds(), 0, "reset() must clear elapsed seconds.")
	assert_eq(emitted_seconds, [0, 1, 2, 0], "reset() must emit time_updated(0, '00:00').")
	assert_eq(emitted_formatted[3], "00:00", "reset() formatted string must be '00:00'.")


func test_start_initial_seconds_restoration_and_stop() -> void:
	var emitted: Array[String] = []
	_time_manager.time_updated.connect(func(_secs: int, formatted: String) -> void:
		emitted.append(formatted)
	)

	_time_manager.start(3599)
	assert_eq(_time_manager.get_elapsed_seconds(), 3599, "start(3599) must restore 3599s.")
	assert_eq(_time_manager.get_formatted_time(), "59:59", "Formatted time must be '59:59'.")
	assert_eq(emitted, ["59:59"], "start(3599) must emit '59:59'.")

	_time_manager._process(1.0)
	assert_eq(_time_manager.get_elapsed_seconds(), 3600, "Tick from 3599 must advance to 3600.")
	assert_eq(_time_manager.get_formatted_time(), "01:00:00", "3600s must format as '01:00:00'.")

	_time_manager.stop()
	assert_false(_time_manager.is_running(), "stop() must clear running state.")
	_time_manager._process(5.0)
	assert_eq(_time_manager.get_elapsed_seconds(), 3600, "stop() must halt counting while preserving elapsed seconds.")
	assert_eq(emitted.size(), 2, "stop() must not emit an extra time_updated.")

	_time_manager.start(-12)
	assert_eq(_time_manager.get_elapsed_seconds(), 0, "Negative initial_seconds must clamp to 0.")
	assert_eq(_time_manager.get_formatted_time(), "00:00", "Clamped start must format as '00:00'.")


func test_focus_notifications_pause_and_resume_automatically() -> void:
	var focus_pairs: Array[Array] = [
		[Node.NOTIFICATION_APPLICATION_FOCUS_OUT, Node.NOTIFICATION_APPLICATION_FOCUS_IN],
		[Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT, Node.NOTIFICATION_WM_WINDOW_FOCUS_IN],
		[Node.NOTIFICATION_APPLICATION_PAUSED, Node.NOTIFICATION_APPLICATION_RESUMED],
	]

	for pair: Array in focus_pairs:
		var out_note: int = int(pair[0])
		var in_note: int = int(pair[1])
		_time_manager.start(10)

		_time_manager.notification(out_note)
		assert_false(_time_manager.is_focused(), "Focus-out notification %d must mark unfocused." % out_note)
		assert_false(_time_manager.is_manually_paused(), "Focus-out notification %d must not set manual pause." % out_note)
		_time_manager._process(3.0)
		assert_eq(_time_manager.get_elapsed_seconds(), 10, "Time must not accumulate while unfocused (%d)." % out_note)

		_time_manager.notification(in_note)
		assert_true(_time_manager.is_focused(), "Focus-in notification %d must restore focused." % in_note)
		_time_manager._process(1.0)
		assert_eq(_time_manager.get_elapsed_seconds(), 11, "Time must resume accumulating after focus return (%d)." % in_note)


func test_manual_pause_preserved_across_focus_round_trip() -> void:
	_time_manager.start(25)
	_time_manager.pause()
	assert_true(_time_manager.is_manually_paused(), "pause() must set manual pause flag.")

	_time_manager._process(4.0)
	assert_eq(_time_manager.get_elapsed_seconds(), 25, "Manually paused timer must not advance.")

	_time_manager.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	assert_false(_time_manager.is_focused(), "Focus loss must clear focused flag.")
	assert_true(_time_manager.is_manually_paused(), "Focus loss must preserve manual pause flag.")

	_time_manager.notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	assert_true(_time_manager.is_focused(), "Focus return must restore focused flag.")
	assert_true(_time_manager.is_manually_paused(), "Focus return must preserve manual pause flag.")

	_time_manager._process(5.0)
	assert_eq(_time_manager.get_elapsed_seconds(), 25, "Timer must remain paused after focus return while manually paused.")

	_time_manager.resume()
	assert_false(_time_manager.is_manually_paused(), "resume() must clear manual pause flag.")
	_time_manager._process(2.0)
	assert_eq(_time_manager.get_elapsed_seconds(), 27, "Timer must accumulate again after resume() when focused.")


func test_resume_while_unfocused_waits_for_focus_return() -> void:
	_time_manager.start(5)
	_time_manager.pause()
	_time_manager.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	_time_manager.resume()
	assert_false(_time_manager.is_manually_paused(), "resume() clears manual pause flag.")
	assert_false(_time_manager.is_focused(), "Unfocused state must remain until focus returns.")
	_time_manager._process(3.0)
	assert_eq(_time_manager.get_elapsed_seconds(), 5, "Must not count while still unfocused.")

	_time_manager.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_IN)
	_time_manager._process(1.0)
	assert_eq(_time_manager.get_elapsed_seconds(), 6, "Must resume counting once focus returns.")


func test_wake_lock_state_on_non_headless_display() -> void:
	if DisplayServer.get_name() == "headless":
		assert_true(true, "Skipping DisplayServer.screen_is_kept_on() assertion in headless mode.")
		return

	_time_manager.start()
	assert_true(DisplayServer.screen_is_kept_on(), "Wake lock must enable during active focused play.")
	_time_manager.pause()
	assert_false(DisplayServer.screen_is_kept_on(), "Wake lock must release when manually paused.")
	_time_manager.resume()
	assert_true(DisplayServer.screen_is_kept_on(), "Wake lock must re-enable after resume.")
	_time_manager.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	assert_false(DisplayServer.screen_is_kept_on(), "Wake lock must release on focus loss.")
	_time_manager.notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	assert_true(DisplayServer.screen_is_kept_on(), "Wake lock must re-enable on focus return.")
	_time_manager.stop()
	assert_false(DisplayServer.screen_is_kept_on(), "Wake lock must release on stop().")
	_time_manager.start()
	_time_manager.reset()
	assert_false(DisplayServer.screen_is_kept_on(), "Wake lock must release on reset().")
