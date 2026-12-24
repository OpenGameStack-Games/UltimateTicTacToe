extends "res://tests/test_base.gd"

## Unit tests for GameplayScreen covering portrait layout across aspect ratios,
## bundled Web/HTML5 font fallbacks and glyph checks, standalone fallback start,
## header controls and SessionMenu Reset/New actions, TurnRoutingBanner text for
## all modes and 9 routing targets, AI turn locking, utility modal timer pause/
## resume gating, mode-specific Undo and shortcuts, and VictoryOverlay/Admire Mode.

const GAMEPLAY_SCENE_PATH: String = "res://scenes/gameplay_screen.tscn"
const GAMEPLAY_SCRIPT_PATH: String = "res://scripts/gameplay_screen.gd"
const MAIN_MENU_SCENE_PATH: String = "res://scenes/main_menu.tscn"
const DEJAVU_PATH: String = "res://assets/fonts/DejaVuSans.ttf"
const SYMBOLS_PATH: String = "res://assets/fonts/NotoSansSymbols-Regular.ttf"


class SpyGameManager extends Node:
	signal match_started
	signal match_state_changed
	signal move_committed(sub_board: int, cell: int, mark: int)
	signal ai_thinking_changed(is_thinking: bool)
	signal match_completed(summary: Dictionary)

	var board: UltimateBoard = UltimateBoard.new()
	var mode: String = SaveManagerAutoLoad.MODE_VS_AI
	var difficulty: String = SaveManagerAutoLoad.SLOT_EASY
	var slot_key: String = SaveManagerAutoLoad.SLOT_EASY
	var human_mark: int = UltimateBoard.PLAYER_X
	var thinking: bool = false
	var loaded: bool = true
	var completed: bool = false
	var can_undo_flag: bool = false

	var restart_calls: Array[bool] = []
	var submit_calls: Array[Vector2i] = []
	var undo_calls: int = 0
	var start_ai_calls: Array[Dictionary] = []

	func start_ai_match(diff: String, side_choice: String) -> void:
		start_ai_calls.append({"difficulty": diff, "side_choice": side_choice})
		mode = SaveManagerAutoLoad.MODE_VS_AI
		difficulty = diff
		slot_key = diff
		human_mark = UltimateBoard.PLAYER_O if side_choice == "o" else UltimateBoard.PLAYER_X
		board.reset()
		loaded = true
		completed = false
		match_started.emit()
		match_state_changed.emit()

	func restart_current_match(reset_same_side: bool = false) -> void:
		restart_calls.append(reset_same_side)
		board.reset()
		completed = false
		loaded = true
		match_started.emit()
		match_state_changed.emit()

	func submit_human_move(sub_board: int, cell: int) -> bool:
		submit_calls.append(Vector2i(sub_board, cell))
		return true

	func undo_move() -> bool:
		if not can_undo_flag:
			return false
		undo_calls += 1
		match_state_changed.emit()
		return true

	func can_undo() -> bool:
		return can_undo_flag and is_match_active()

	func is_ai_thinking() -> bool:
		return thinking

	func is_match_active() -> bool:
		return loaded and not completed and not board.is_match_over()

	func has_match_loaded() -> bool:
		return loaded

	func is_match_completed() -> bool:
		return completed or (loaded and board.is_match_over())

	func get_active_board() -> UltimateBoard:
		return board

	func get_active_slot_key() -> String:
		return slot_key

	func get_mode() -> String:
		return mode

	func get_ai_difficulty() -> String:
		return difficulty

	func get_human_mark() -> int:
		return human_mark


class SpyTimeManager extends Node:
	signal time_updated(seconds: int, formatted_str: String)

	var pause_calls: int = 0
	var resume_calls: int = 0
	var start_calls: Array[int] = []
	var paused: bool = false
	var elapsed_seconds: int = 0

	func start(initial_seconds: int = 0) -> void:
		start_calls.append(initial_seconds)
		elapsed_seconds = initial_seconds
		paused = false
		time_updated.emit(elapsed_seconds, get_formatted_time())

	func pause() -> void:
		pause_calls += 1
		paused = true

	func resume() -> void:
		resume_calls += 1
		paused = false

	func is_manually_paused() -> bool:
		return paused

	func get_elapsed_seconds() -> int:
		return elapsed_seconds

	func get_formatted_time() -> String:
		return TimeManagerAutoLoad.format_time(elapsed_seconds)


class SpySaveManager extends Node:
	var flush_calls: int = 0

	func flush_save() -> bool:
		flush_calls += 1
		return true


class SpyStatsManager extends Node:
	signal stats_updated(bucket_key: String, bucket_stats: Dictionary)

	func get_ai_stats(_difficulty: String) -> Dictionary:
		return {
			"games_played": 2,
			"wins": 1,
			"losses": 1,
			"draws": 0,
			"win_rate_percent": 50,
			"current_streak": 1,
			"best_streak": 1,
			"fastest_win_seconds": 75,
		}

	func get_pass_and_play_stats() -> Dictionary:
		return {
			"games_played": 3,
			"x_wins": 2,
			"o_wins": 1,
			"draws": 0,
		}


var _active_nodes: Array[Node] = []
var _temp_dirs: Array[String] = []
var _temp_counter: int = 0


func after_each() -> void:
	for node: Node in _active_nodes:
		if node != null and is_instance_valid(node):
			node.free()
	_active_nodes.clear()

	for dir_path: String in _temp_dirs:
		_remove_dir_recursive(dir_path)
	_temp_dirs.clear()


func _make_temp_dir(prefix: String) -> String:
	_temp_counter += 1
	var dir_path: String = "user://%s_%d_%d" % [prefix, Time.get_ticks_usec(), _temp_counter]
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir_path))
	_temp_dirs.append(dir_path)
	return dir_path


func _remove_dir_recursive(dir_path: String) -> void:
	var abs_dir: String = ProjectSettings.globalize_path(dir_path)
	var dir: DirAccess = DirAccess.open(abs_dir)
	if dir == null:
		return
	dir.list_dir_begin()
	var entry: String = dir.get_next()
	while entry != "":
		if entry != "." and entry != "..":
			var full_path: String = abs_dir.path_join(entry)
			if dir.current_is_dir():
				_remove_dir_recursive(full_path)
			else:
				DirAccess.remove_absolute(full_path)
		entry = dir.get_next()
	dir.list_dir_end()
	DirAccess.remove_absolute(abs_dir)


func _create_isolated_stack() -> Dictionary:
	var save_dir: String = _make_temp_dir("test_gameplay_saves")
	var stats_path: String = _make_temp_dir("test_gameplay_stats").path_join("stats.json")

	var tm: TimeManagerAutoLoad = TimeManagerAutoLoad.new()
	tm.name = "TimeManager"
	var stats_mgr: StatsManagerAutoLoad = StatsManagerAutoLoad.new()
	stats_mgr.name = "StatsManager"
	stats_mgr.set_stats_path(stats_path)
	var sm: SaveManagerAutoLoad = SaveManagerAutoLoad.new()
	sm.name = "SaveManager"
	sm.set_save_dir(save_dir)
	var gm: GameManagerAutoLoad = GameManagerAutoLoad.new()
	gm.name = "GameManager"
	gm.ai_turn_delay_seconds = 0.0
	gm.set_time_manager(tm)
	gm.set_stats_manager(stats_mgr)
	gm.set_save_manager(sm)
	sm.set_game_manager(gm)

	for mgr: Node in [tm, stats_mgr, sm, gm]:
		test_root_window.add_child(mgr)
		_active_nodes.append(mgr)

	return {
		"tm": tm,
		"stats": stats_mgr,
		"sm": sm,
		"gm": gm,
	}


func _mount_gameplay(viewport_size: Vector2 = Vector2(720.0, 1280.0)) -> GameplayScreen:
	var host: MarginContainer = MarginContainer.new()
	host.add_theme_constant_override("margin_left", 0)
	host.add_theme_constant_override("margin_top", 0)
	host.add_theme_constant_override("margin_right", 0)
	host.add_theme_constant_override("margin_bottom", 0)
	host.size = viewport_size
	test_root_window.add_child(host)
	_active_nodes.append(host)

	var packed: PackedScene = load(GAMEPLAY_SCENE_PATH) as PackedScene
	assert_not_null(packed, "gameplay_screen.tscn must load cleanly.")
	if packed == null:
		return null
	var screen: GameplayScreen = packed.instantiate() as GameplayScreen
	assert_not_null(screen, "gameplay_screen.tscn root must be GameplayScreen.")
	if screen == null:
		return null
	host.add_child(screen)
	_call_ready_recursive(screen)
	_force_layout_sort(host)
	return screen


func _call_ready_recursive(node: Node) -> void:
	for child: Node in node.get_children():
		_call_ready_recursive(child)
	if node.has_method("_ready"):
		node.call("_ready")


func _force_layout_sort(node: Node) -> void:
	if node is Control:
		var ctrl: Control = node as Control
		var parent_ctrl: Control = ctrl.get_parent() as Control
		if parent_ctrl != null and not (parent_ctrl is Container):
			if ctrl.anchor_left == 0.0 and ctrl.anchor_top == 0.0 and ctrl.anchor_right == 1.0 and ctrl.anchor_bottom == 1.0:
				ctrl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if node is Container:
		(node as Container).notification(Container.NOTIFICATION_SORT_CHILDREN)
	for child: Node in node.get_children():
		_force_layout_sort(child)


func _assert_color_approx(actual: Color, expected: Color, msg: String) -> void:
	assert_approx(actual.r, expected.r, 0.005, "%s (red)" % msg)
	assert_approx(actual.g, expected.g, 0.005, "%s (green)" % msg)
	assert_approx(actual.b, expected.b, 0.005, "%s (blue)" % msg)
	assert_approx(actual.a, expected.a, 0.005, "%s (alpha)" % msg)


func _assert_full_rect(ctrl: Control, label: String) -> void:
	assert_approx(ctrl.anchor_left, 0.0, 0.001, "%s anchor_left must be 0." % label)
	assert_approx(ctrl.anchor_top, 0.0, 0.001, "%s anchor_top must be 0." % label)
	assert_approx(ctrl.anchor_right, 1.0, 0.001, "%s anchor_right must be 1." % label)
	assert_approx(ctrl.anchor_bottom, 1.0, 0.001, "%s anchor_bottom must be 1." % label)


func _assert_font_fallbacks(font: Font, label: String) -> void:
	assert_not_null(font, "%s must not be null." % label)
	assert_false(font is SystemFont, "%s must never be a SystemFont." % label)
	if font == null:
		return
	assert_true(font is FontVariation, "%s must be a FontVariation." % label)
	if font is FontVariation:
		var fv: FontVariation = font as FontVariation
		assert_not_null(fv.base_font, "%s must bind base_font." % label)
		if fv.base_font != null:
			assert_eq(fv.base_font.resource_path, DEJAVU_PATH, "%s base_font must be DejaVuSans.ttf." % label)
	var fallback_paths: Array[String] = []
	for fb: Font in font.fallbacks:
		if fb != null:
			fallback_paths.append(fb.resource_path)
	assert_contains(fallback_paths, SYMBOLS_PATH, "%s must include NotoSansSymbols-Regular.ttf fallback." % label)
	assert_contains(fallback_paths, DEJAVU_PATH, "%s must include DejaVuSans.ttf fallback." % label)


func _assert_font_covers_text(font: Font, text_value: String, label: String) -> void:
	assert_not_null(font, "%s font must exist for glyph check." % label)
	if font == null:
		return
	for i: int in range(text_value.length()):
		var ch: String = text_value.substr(i, 1)
		var code_point: int = ch.unicode_at(0)
		assert_true(font.has_char(code_point), "%s font must support glyph '%s' (U+%04X)." % [label, ch, code_point])


func _assert_no_forbidden_dashes_recursive(node: Node, label: String) -> void:
	if node is Label:
		var lbl: Label = node as Label
		assert_false("\u2014" in lbl.text, "%s/%s must not contain em-dash." % [label, lbl.name])
		assert_false("\u2013" in lbl.text, "%s/%s must not contain en-dash." % [label, lbl.name])
	elif node is Button:
		var btn: Button = node as Button
		assert_false("\u2014" in btn.text, "%s/%s must not contain em-dash." % [label, btn.name])
		assert_false("\u2013" in btn.text, "%s/%s must not contain en-dash." % [label, btn.name])
	for child: Node in node.get_children():
		_assert_no_forbidden_dashes_recursive(child, label)


func _make_key_event(code: Key, with_ctrl: bool = false) -> InputEventKey:
	var ev: InputEventKey = InputEventKey.new()
	ev.keycode = code
	ev.pressed = true
	ev.echo = false
	ev.ctrl_pressed = with_ctrl
	return ev


func _make_ui_cancel_event() -> InputEventAction:
	var ev: InputEventAction = InputEventAction.new()
	ev.action = "ui_cancel"
	ev.pressed = true
	return ev


func test_gameplay_screen_layout_aspect_ratios_and_safe_area() -> void:
	assert_file_exists(GAMEPLAY_SCENE_PATH, "gameplay_screen.tscn must exist.")
	assert_file_exists(GAMEPLAY_SCRIPT_PATH, "gameplay_screen.gd must exist.")
	assert_true(ResourceLoader.exists(GAMEPLAY_SCENE_PATH), "ResourceLoader must find gameplay_screen.tscn.")

	var aspect_sizes: Array[Vector2] = [
		Vector2(720.0, 1280.0), # 9:16 base portrait
		Vector2(720.0, 1680.0), # 9:21 tall portrait phone
		Vector2(960.0, 1280.0), # 3:4 portrait tablet
		Vector2(720.0, 960.0),  # shorter 4:3 width-height viewport
	]

	for vp_size: Vector2 in aspect_sizes:
		var screen: GameplayScreen = _mount_gameplay(vp_size)
		assert_not_null(screen, "GameplayScreen must mount at %s." % str(vp_size))
		if screen == null:
			continue

		_assert_full_rect(screen, "GameplayScreen")
		var bg: ColorRect = screen.get_node_or_null("Background") as ColorRect
		assert_not_null(bg, "Background ColorRect must exist.")
		if bg != null:
			_assert_full_rect(bg, "Background")
			_assert_color_approx(bg.color, ThemeConstants.COLOR_BG_DARK, "Background must be #121212.")

		var safe_area: SafeAreaLayout = screen.get_node_or_null("SafeAreaLayout") as SafeAreaLayout
		assert_not_null(safe_area, "SafeAreaLayout must exist.")
		if safe_area != null:
			assert_eq(safe_area.base_margin_left, 24, "base_margin_left must be 24.")
			assert_eq(safe_area.base_margin_top, 24, "base_margin_top must be 24.")
			assert_eq(safe_area.base_margin_right, 24, "base_margin_right must be 24.")
			assert_eq(safe_area.base_margin_bottom, 24, "base_margin_bottom must be 24.")

		var base: String = "SafeAreaLayout/ContentVBox"
		var content_vbox: VBoxContainer = screen.get_node_or_null(base) as VBoxContainer
		var header_row: HBoxContainer = screen.get_node_or_null(base + "/HeaderRow") as HBoxContainer
		var banner: PanelContainer = screen.get_node_or_null(base + "/TurnRoutingBanner") as PanelContainer
		var board_ui: BoardUI = screen.get_node_or_null(base + "/BoardUI") as BoardUI
		var bottom_row: HBoxContainer = screen.get_node_or_null(base + "/BottomControlsRow") as HBoxContainer

		assert_not_null(content_vbox)
		assert_not_null(header_row)
		assert_not_null(banner)
		assert_not_null(board_ui)
		assert_not_null(bottom_row)

		# Verify strict top-to-bottom child order and zero overlap.
		assert_lt(header_row.get_index(), banner.get_index())
		assert_lt(banner.get_index(), board_ui.get_index())
		assert_lt(board_ui.get_index(), bottom_row.get_index())

		var ordered: Array[Control] = [header_row, banner, board_ui, bottom_row]
		var prev_bottom: float = -1.0
		for ctrl: Control in ordered:
			assert_gte(ctrl.position.y, prev_bottom - 0.5, "%s must not overlap previous row at %s." % [ctrl.name, str(vp_size)])
			prev_bottom = ctrl.position.y + ctrl.size.y
		var vbox_sep: float = float(content_vbox.get_theme_constant("separation"))
		var header_h: float = maxf(header_row.get_combined_minimum_size().y, header_row.custom_minimum_size.y)
		var banner_h: float = maxf(banner.get_combined_minimum_size().y, banner.custom_minimum_size.y)
		var bottom_h: float = maxf(bottom_row.get_combined_minimum_size().y, bottom_row.custom_minimum_size.y)
		var inner_w: float = vp_size.x - 48.0
		var inner_h: float = vp_size.y - 48.0
		var content_min: Vector2 = content_vbox.get_combined_minimum_size()
		assert_lte(content_min.x, inner_w + 1.0, "ContentVBox min width (%.1f) must fit %.1f at %s." % [content_min.x, inner_w, str(vp_size)])
		assert_lte(content_min.y, inner_h + 1.0, "ContentVBox min height (%.1f) must fit %.1f at %s." % [content_min.y, inner_h, str(vp_size)])

		# Verify touch-target sizes and HUD banner style on base portrait.
		var back_btn: Button = header_row.get_node_or_null("BackButton") as Button
		var pause_btn: Button = header_row.get_node_or_null("PauseButton") as Button
		var menu_btn: MenuButton = header_row.get_node_or_null("SessionMenuButton") as MenuButton
		var mode_lbl: Label = header_row.get_node_or_null("ModeLabel") as Label
		var timer_lbl: Label = header_row.get_node_or_null("TimerLabel") as Label
		for icon_btn: Control in [back_btn, pause_btn, menu_btn]:
			assert_not_null(icon_btn)
			assert_gte(icon_btn.custom_minimum_size.x, 64.0)
			assert_lte(icon_btn.custom_minimum_size.x, 80.0)
			assert_gte(icon_btn.custom_minimum_size.y, 64.0)
			assert_lte(icon_btn.custom_minimum_size.y, 80.0)

		var banner_style: StyleBoxFlat = banner.get_theme_stylebox("panel") as StyleBoxFlat
		assert_not_null(banner_style)
		if banner_style != null:
			_assert_color_approx(banner_style.bg_color, ThemeConstants.COLOR_PANEL_BG, "Banner bg must be #0e0e10.")
			_assert_color_approx(banner_style.border_color, ThemeConstants.COLOR_FOREGROUND, "Banner border must be #ffffff.")
			assert_eq(banner_style.border_width_left, 3, "Banner border width must be 3px.")
			assert_eq(banner_style.corner_radius_top_left, 12, "Banner corner radius must be 12px.")

		# Verify computed BoardUI slot allocation keeps VictoryOverlay RestoreButton strictly below BoardUI.
		var board_slot_h: float = inner_h - header_h - banner_h - bottom_h - (vbox_sep * 3.0)
		assert_gt(board_slot_h, 0.0, "BoardUI vertical slot must be positive at %s." % str(vp_size))
		var board_layout: Dictionary = BoardUI.calculate_board_layout(Vector2(inner_w, board_slot_h))
		var board_side: float = float(board_layout["board_side"])
		assert_gt(board_side, 500.0, "BoardUI square side (%.1f) must be generously playable at %s." % [board_side, str(vp_size)])
		var board_slot_top_global: float = 24.0 + header_h + vbox_sep + banner_h + vbox_sep
		var board_bottom_global: float = board_slot_top_global + (board_slot_h + board_side) * 0.5
		var restore_top_global: float = vp_size.y - 36.0 - VictoryOverlay.RESTORE_BUTTON_MIN_SIZE.y
		assert_lt(board_bottom_global, restore_top_global, "BoardUI square bottom (%.1f) must stay strictly above RestoreButton (%.1f) at %s." % [board_bottom_global, restore_top_global, str(vp_size)])

		# Verify longest mode and timer strings fit their allocated HeaderRow widths.
		var header_sep: float = float(header_row.get_theme_constant("separation"))
		var mode_budget: float = inner_w - back_btn.custom_minimum_size.x - timer_lbl.custom_minimum_size.x - pause_btn.custom_minimum_size.x - menu_btn.custom_minimum_size.x - (header_sep * 4.0)
		var mode_font: Font = mode_lbl.get_theme_font("font")
		var mode_w: float = mode_font.get_string_size("VS. AI • MEDIUM", HORIZONTAL_ALIGNMENT_LEFT, -1, mode_lbl.get_theme_font_size("font_size")).x
		assert_lte(mode_w, mode_budget, "ModeLabel budget (%.1f) must fit 'VS. AI • MEDIUM' (%.1f) at %s." % [mode_budget, mode_w, str(vp_size)])
		var timer_font: Font = timer_lbl.get_theme_font("font")
		var timer_w: float = timer_font.get_string_size("88:59:59", HORIZONTAL_ALIGNMENT_LEFT, -1, timer_lbl.get_theme_font_size("font_size")).x
		assert_lte(timer_w, timer_lbl.custom_minimum_size.x, "TimerLabel fixed width must fit HH:MM:SS without jitter.")

		# All 4 pre-instanced overlays (including HowToPlayModal) must start hidden.
		for overlay_name: String in ["PauseOverlay", "VictoryOverlay", "StatisticsScreen", "HowToPlayModal"]:
			var overlay: Control = screen.get_node_or_null(overlay_name) as Control
			assert_not_null(overlay, "Overlay '%s' must exist." % overlay_name)
			if overlay != null:
				assert_false(overlay.visible, "Overlay '%s' must start hidden." % overlay_name)
				_assert_full_rect(overlay, overlay_name)


func test_bundled_font_fallbacks_and_glyph_coverage() -> void:
	var screen: GameplayScreen = _mount_gameplay()
	if screen == null:
		return

	var base: String = "SafeAreaLayout/ContentVBox"
	var paths: Array[String] = [
		base + "/HeaderRow/BackButton",
		base + "/HeaderRow/ModeLabel",
		base + "/HeaderRow/TimerLabel",
		base + "/HeaderRow/PauseButton",
		base + "/HeaderRow/SessionMenuButton",
		base + "/TurnRoutingBanner/BannerVBox/TurnLabel",
		base + "/TurnRoutingBanner/BannerVBox/RoutingLabel",
		base + "/BottomControlsRow/UndoButton",
		base + "/BottomControlsRow/StatsButton",
		base + "/BottomControlsRow/RulesButton",
	]

	for path: String in paths:
		var ctrl: Control = screen.get_node_or_null(path) as Control
		assert_not_null(ctrl, "Control must exist: %s" % path)
		if ctrl == null:
			continue
		var font: Font = ctrl.get_theme_font("font")
		_assert_font_fallbacks(font, path)
		if ctrl is Label:
			_assert_font_covers_text(font, (ctrl as Label).text, path)
		elif ctrl is Button:
			_assert_font_covers_text(font, (ctrl as Button).text, path)

	var mode_lbl: Label = screen.get_node_or_null(base + "/HeaderRow/ModeLabel") as Label
	var undo_btn: Button = screen.get_node_or_null(base + "/BottomControlsRow/UndoButton") as Button
	var back_btn: Button = screen.get_node_or_null(base + "/HeaderRow/BackButton") as Button
	var pause_btn: Button = screen.get_node_or_null(base + "/HeaderRow/PauseButton") as Button
	var menu_btn: MenuButton = screen.get_node_or_null(base + "/HeaderRow/SessionMenuButton") as MenuButton

	_assert_font_covers_text(back_btn.get_theme_font("font"), "<", "BackButton symbol")
	_assert_font_covers_text(pause_btn.get_theme_font("font"), "|", "PauseButton symbol")
	_assert_font_covers_text(mode_lbl.get_theme_font("font"), "•", "ModeLabel bullet symbol")
	_assert_font_covers_text(undo_btn.get_theme_font("font"), "↺", "UndoButton symbol")
	_assert_font_covers_text(menu_btn.get_theme_font("font"), "☰", "SessionMenuButton symbol")

	var popup: PopupMenu = menu_btn.get_popup()
	assert_not_null(popup, "SessionMenuButton popup must exist.")
	var popup_font: Font = popup.get_theme_font("font")
	_assert_font_fallbacks(popup_font, "SessionMenuButton popup font")
	_assert_font_covers_text(popup_font, "Reset Match New Match", "SessionMenuButton popup items")

	_assert_no_forbidden_dashes_recursive(screen, "GameplayScreen")


func test_standalone_fallback_starts_default_ai_match() -> void:
	var stack: Dictionary = _create_isolated_stack()
	var gm: GameManagerAutoLoad = stack["gm"] as GameManagerAutoLoad
	assert_false(gm.is_match_active(), "GameManager starts inactive before mounting GameplayScreen.")

	var screen: GameplayScreen = _mount_gameplay()
	if screen == null:
		return

	assert_true(gm.is_match_active(), "Standalone launch must start a default AI match.")
	assert_eq(gm.get_mode(), SaveManagerAutoLoad.MODE_VS_AI)
	assert_eq(gm.get_ai_difficulty(), SaveManagerAutoLoad.SLOT_EASY)
	assert_eq(gm.get_human_mark(), UltimateBoard.PLAYER_X)

	var board_ui: BoardUI = screen.get_node_or_null("SafeAreaLayout/ContentVBox/BoardUI") as BoardUI
	var mode_lbl: Label = screen.get_node_or_null("SafeAreaLayout/ContentVBox/HeaderRow/ModeLabel") as Label
	var turn_lbl: Label = screen.get_node_or_null("SafeAreaLayout/ContentVBox/TurnRoutingBanner/BannerVBox/TurnLabel") as Label
	var routing_lbl: Label = screen.get_node_or_null("SafeAreaLayout/ContentVBox/TurnRoutingBanner/BannerVBox/RoutingLabel") as Label

	assert_eq(board_ui.get_bound_board(), gm.get_active_board(), "BoardUI must bind GameManager's board.")
	assert_true(board_ui.is_interactive(), "BoardUI must be interactive for human opening turn.")
	assert_eq(mode_lbl.text, "VS. AI • EASY")
	assert_eq(turn_lbl.text, "YOUR TURN (X)")
	assert_eq(routing_lbl.text, "FREE MOVE - PLAY ANY OPEN BOARD")


func test_header_mode_labels_timer_pause_session_menu_and_back() -> void:
	var screen: GameplayScreen = _mount_gameplay()
	var gm: SpyGameManager = SpyGameManager.new()
	var tm: SpyTimeManager = SpyTimeManager.new()
	var sm: SpySaveManager = SpySaveManager.new()
	var stats_mgr: SpyStatsManager = SpyStatsManager.new()
	for node: Node in [gm, tm, sm, stats_mgr]:
		_active_nodes.append(node)
	screen.set_managers(gm, tm, sm, stats_mgr)

	var base: String = "SafeAreaLayout/ContentVBox"
	var mode_lbl: Label = screen.get_node_or_null(base + "/HeaderRow/ModeLabel") as Label
	var timer_lbl: Label = screen.get_node_or_null(base + "/HeaderRow/TimerLabel") as Label
	var pause_btn: Button = screen.get_node_or_null(base + "/HeaderRow/PauseButton") as Button
	var menu_btn: MenuButton = screen.get_node_or_null(base + "/HeaderRow/SessionMenuButton") as MenuButton
	var back_btn: Button = screen.get_node_or_null(base + "/HeaderRow/BackButton") as Button
	var pause_overlay: PauseOverlay = screen.get_node_or_null("PauseOverlay") as PauseOverlay

	# All 5 mode/difficulty labels.
	var expected_modes: Array[Dictionary] = [
		{"mode": SaveManagerAutoLoad.MODE_VS_AI, "diff": "easy", "slot": "easy", "label": "VS. AI • EASY"},
		{"mode": SaveManagerAutoLoad.MODE_VS_AI, "diff": "medium", "slot": "medium", "label": "VS. AI • MEDIUM"},
		{"mode": SaveManagerAutoLoad.MODE_VS_AI, "diff": "hard", "slot": "hard", "label": "VS. AI • HARD"},
		{"mode": SaveManagerAutoLoad.MODE_VS_AI, "diff": "expert", "slot": "expert", "label": "VS. AI • EXPERT"},
		{"mode": SaveManagerAutoLoad.MODE_PASS_AND_PLAY, "diff": "", "slot": "pass_and_play", "label": "PASS & PLAY"},
	]
	for entry: Dictionary in expected_modes:
		gm.mode = str(entry["mode"])
		gm.difficulty = str(entry["diff"])
		gm.slot_key = str(entry["slot"])
		screen.refresh_ui()
		assert_eq(mode_lbl.text, str(entry["label"]), "ModeLabel mismatch for slot '%s'." % gm.slot_key)

	# Live timer updates via TimeManager.time_updated.
	tm.elapsed_seconds = 65
	screen.refresh_ui()
	assert_eq(timer_lbl.text, "01:05")
	tm.time_updated.emit(3661, "01:01:01")
	assert_eq(timer_lbl.text, "01:01:01")

	# PauseButton opens PauseOverlay with subtitle and pauses TimeManager.
	gm.mode = SaveManagerAutoLoad.MODE_VS_AI
	gm.difficulty = "hard"
	gm.slot_key = "hard"
	screen.refresh_ui()
	pause_btn.pressed.emit()
	assert_true(pause_overlay.visible, "PauseButton must open PauseOverlay.")
	assert_true(tm.paused, "PauseButton must pause TimeManager.")
	var pause_sub: Label = pause_overlay.get_node_or_null("SafeAreaLayout/CardCenter/CardPanel/ContentVBox/ModeSubtitleLabel") as Label
	assert_eq(pause_sub.text, "VS. AI • HARD")
	pause_overlay.close_pause()
	assert_false(tm.paused, "Resuming PauseOverlay must resume TimeManager.")

	# SessionMenuButton Reset Match vs. New Match.
	var popup: PopupMenu = menu_btn.get_popup()
	assert_eq(popup.item_count, 2, "SessionMenuButton must have 2 items.")
	assert_eq(popup.get_item_text(0), "Reset Match")
	assert_eq(popup.get_item_text(1), "New Match")
	popup.id_pressed.emit(GameplayScreen.MENU_ID_RESET_MATCH)
	popup.id_pressed.emit(GameplayScreen.MENU_ID_NEW_MATCH)
	assert_eq(gm.restart_calls.size(), 2)
	assert_true(gm.restart_calls[0], "Reset Match must call restart_current_match(true).")
	assert_false(gm.restart_calls[1], "New Match must call restart_current_match(false).")

	# Verify Reset Match preserves human_mark & New Match re-rolls random using real GameManager.
	var stack: Dictionary = _create_isolated_stack()
	var real_gm: GameManagerAutoLoad = stack["gm"] as GameManagerAutoLoad
	var real_tm: TimeManagerAutoLoad = stack["tm"] as TimeManagerAutoLoad
	var real_sm: SaveManagerAutoLoad = stack["sm"] as SaveManagerAutoLoad
	var real_stats: StatsManagerAutoLoad = stack["stats"] as StatsManagerAutoLoad
	screen.set_managers(real_gm, real_tm, real_sm, real_stats)

	var seeded_rng: RandomNumberGenerator = RandomNumberGenerator.new()
	seeded_rng.seed = 42
	real_gm.start_ai_match("easy", "random", seeded_rng)
	var first_mark: int = real_gm.get_human_mark()
	real_tm.start(95)
	popup.id_pressed.emit(GameplayScreen.MENU_ID_RESET_MATCH)
	assert_eq(real_gm.get_human_mark(), first_mark, "Reset Match must preserve resolved human_mark.")
	assert_eq(real_tm.get_elapsed_seconds(), 0, "Reset Match must reset TimeManager to 0.")
	assert_eq(timer_lbl.text, "00:00", "TimerLabel must reset to 00:00 on Reset Match.")

	var marks_seen: Array[int] = [first_mark]
	for _i: int in range(12):
		popup.id_pressed.emit(GameplayScreen.MENU_ID_NEW_MATCH)
		assert_eq(real_tm.get_elapsed_seconds(), 0, "New Match must reset TimeManager to 0.")
		var next_mark: int = real_gm.get_human_mark()
		if not marks_seen.has(next_mark):
			marks_seen.append(next_mark)
	assert_eq(marks_seen.size(), 2, "New Match must re-roll random side selection across restarts.")

	# BackButton flushes active save, pauses TimeManager, emits back_requested, transitions to MainMenu.
	screen.set_managers(gm, tm, sm, stats_mgr)
	gm.loaded = true
	gm.completed = false
	var back_count: Array[int] = [0]
	var transitions: Array[String] = []
	screen.back_requested.connect(func() -> void: back_count[0] += 1)
	screen.set_scene_changer(func(path: String) -> void: transitions.append(path))

	back_btn.pressed.emit()
	assert_eq(sm.flush_calls, 1, "BackButton must flush active in-progress save.")
	assert_true(tm.paused, "BackButton must pause TimeManager.")
	assert_eq(back_count[0], 1, "BackButton must emit back_requested.")
	assert_eq(transitions.size(), 1)
	assert_eq(transitions[0], MAIN_MENU_SCENE_PATH)

	# BackButton on completed match must NOT flush/resurrect cleared saves.
	gm.completed = true
	back_btn.pressed.emit()
	assert_eq(sm.flush_calls, 1, "BackButton must not flush SaveManager on completed match.")


func test_turn_routing_banner_all_modes_and_nine_targets() -> void:
	var screen: GameplayScreen = _mount_gameplay()
	var gm: SpyGameManager = SpyGameManager.new()
	_active_nodes.append(gm)
	screen.set_managers(gm)

	var turn_lbl: Label = screen.get_node_or_null("SafeAreaLayout/ContentVBox/TurnRoutingBanner/BannerVBox/TurnLabel") as Label
	var routing_lbl: Label = screen.get_node_or_null("SafeAreaLayout/ContentVBox/TurnRoutingBanner/BannerVBox/RoutingLabel") as Label

	# vs_ai human and AI thinking states.
	gm.mode = SaveManagerAutoLoad.MODE_VS_AI
	gm.human_mark = UltimateBoard.PLAYER_X
	gm.board.current_player = UltimateBoard.PLAYER_X
	gm.board.active_target_board = UltimateBoard.FREE_MOVE
	gm.thinking = false
	screen.refresh_ui()
	assert_eq(turn_lbl.text, "YOUR TURN (X)")
	assert_eq(routing_lbl.text, "FREE MOVE - PLAY ANY OPEN BOARD")

	gm.board.current_player = UltimateBoard.PLAYER_O
	gm.thinking = true
	screen.refresh_ui()
	assert_eq(turn_lbl.text, "AI THINKING... (O)")

	# Pass & Play turns.
	gm.mode = SaveManagerAutoLoad.MODE_PASS_AND_PLAY
	gm.human_mark = 0
	gm.thinking = false
	gm.board.current_player = UltimateBoard.PLAYER_X
	screen.refresh_ui()
	assert_eq(turn_lbl.text, "PLAYER X'S TURN")
	gm.board.current_player = UltimateBoard.PLAYER_O
	screen.refresh_ui()
	assert_eq(turn_lbl.text, "PLAYER O'S TURN")

	# All 9 forced sub-board routing labels.
	var expected_names: Array[String] = [
		"TOP-LEFT", "TOP", "TOP-RIGHT",
		"LEFT", "CENTER", "RIGHT",
		"BOTTOM-LEFT", "BOTTOM", "BOTTOM-RIGHT",
	]
	for idx: int in range(9):
		gm.board.active_target_board = idx
		screen.refresh_ui()
		assert_eq(routing_lbl.text, "PLAY IN %s BOARD" % expected_names[idx])

	# Completed banner titles.
	gm.mode = SaveManagerAutoLoad.MODE_VS_AI
	gm.human_mark = UltimateBoard.PLAYER_X
	gm.completed = true
	gm.board.match_status = UltimateBoard.MatchStatus.MATCH_WON_X
	screen.refresh_ui()
	assert_eq(turn_lbl.text, "VICTORY!")
	assert_eq(routing_lbl.text, "MATCH COMPLETE")

	gm.board.match_status = UltimateBoard.MatchStatus.MATCH_WON_O
	screen.refresh_ui()
	assert_eq(turn_lbl.text, "DEFEAT")
	assert_eq(routing_lbl.text, "MATCH COMPLETE")

	gm.board.match_status = UltimateBoard.MatchStatus.MATCH_DRAW
	screen.refresh_ui()
	assert_eq(turn_lbl.text, "DRAW!")
	assert_eq(routing_lbl.text, "MATCH COMPLETE")

	gm.mode = SaveManagerAutoLoad.MODE_PASS_AND_PLAY
	gm.board.match_status = UltimateBoard.MatchStatus.MATCH_WON_X
	screen.refresh_ui()
	assert_eq(turn_lbl.text, "PLAYER X WINS!")
	gm.board.match_status = UltimateBoard.MatchStatus.MATCH_WON_O
	screen.refresh_ui()
	assert_eq(turn_lbl.text, "PLAYER O WINS!")


func test_board_interactivity_locks_and_utility_modal_timer_lifecycle() -> void:
	var screen: GameplayScreen = _mount_gameplay()
	var gm: SpyGameManager = SpyGameManager.new()
	var tm: SpyTimeManager = SpyTimeManager.new()
	var sm: SpySaveManager = SpySaveManager.new()
	var stats_mgr: SpyStatsManager = SpyStatsManager.new()
	for node: Node in [gm, tm, sm, stats_mgr]:
		_active_nodes.append(node)
	screen.set_managers(gm, tm, sm, stats_mgr)

	var board_ui: BoardUI = screen.get_node_or_null("SafeAreaLayout/ContentVBox/BoardUI") as BoardUI
	var stats_btn: Button = screen.get_node_or_null("SafeAreaLayout/ContentVBox/BottomControlsRow/StatsButton") as Button
	var rules_btn: Button = screen.get_node_or_null("SafeAreaLayout/ContentVBox/BottomControlsRow/RulesButton") as Button
	var pause_overlay: PauseOverlay = screen.get_node_or_null("PauseOverlay") as PauseOverlay
	var victory_overlay: VictoryOverlay = screen.get_node_or_null("VictoryOverlay") as VictoryOverlay
	var stats_screen: StatisticsScreen = screen.get_node_or_null("StatisticsScreen") as StatisticsScreen
	var how_to_modal: HowToPlayModal = screen.get_node_or_null("HowToPlayModal") as HowToPlayModal

	# Active human turn is interactive and forwards cell_pressed.
	assert_true(board_ui.is_interactive())
	board_ui.cell_pressed.emit(4, 4)
	assert_eq(gm.submit_calls.size(), 1)
	assert_eq(gm.submit_calls[0], Vector2i(4, 4))

	# AI thinking locks BoardUI.
	gm.thinking = true
	gm.ai_thinking_changed.emit(true)
	assert_false(board_ui.is_interactive(), "BoardUI must lock while AI is thinking.")
	gm.thinking = false
	gm.ai_thinking_changed.emit(false)
	assert_true(board_ui.is_interactive(), "BoardUI must unlock when AI finishes thinking.")

	# StatsButton pauses active timer, locks BoardUI, selects active slot tab, resumes on close.
	gm.slot_key = "hard"
	gm.difficulty = "hard"
	stats_btn.pressed.emit()
	assert_true(stats_screen.visible)
	assert_eq(stats_screen.get_active_tab(), "hard")
	assert_true(tm.paused, "Opening StatisticsScreen during active match must pause TimeManager.")
	assert_false(board_ui.is_interactive(), "StatisticsScreen must lock BoardUI.")
	stats_screen.close_modal()
	assert_false(tm.paused, "Closing StatisticsScreen during active match must resume TimeManager.")
	assert_true(board_ui.is_interactive())

	# RulesButton pauses active timer, locks BoardUI, resumes on close.
	rules_btn.pressed.emit()
	assert_true(how_to_modal.visible)
	assert_true(tm.paused, "Opening HowToPlayModal during active match must pause TimeManager.")
	assert_false(board_ui.is_interactive(), "HowToPlayModal must lock BoardUI.")
	how_to_modal.close_modal()
	assert_false(tm.paused, "Closing HowToPlayModal during active match must resume TimeManager.")
	assert_true(board_ui.is_interactive())

	# Closing StatisticsScreen while PauseOverlay is open must NOT resume TimeManager.
	pause_overlay.open_pause("VS. AI • HARD")
	screen.refresh_ui()
	assert_false(board_ui.is_interactive(), "PauseOverlay must lock BoardUI.")
	assert_true(tm.paused)
	var resumes_before: int = tm.resume_calls
	stats_screen.open_modal("hard")
	stats_screen.close_modal()
	assert_eq(tm.resume_calls, resumes_before, "Closing StatisticsScreen must not resume TimeManager while PauseOverlay is visible.")
	assert_true(tm.paused)
	pause_overlay.close_pause()

	# Match completion locks BoardUI and closing StatisticsScreen does NOT resume TimeManager.
	gm.completed = true
	tm.pause()
	resumes_before = tm.resume_calls
	victory_overlay.open_victory("VICTORY!", "VS. AI • HARD", 88, "hard")
	screen.refresh_ui()
	assert_false(board_ui.is_interactive(), "VictoryOverlay must lock BoardUI.")
	stats_screen.open_modal("hard")
	stats_screen.close_modal()
	assert_eq(tm.resume_calls, resumes_before, "Closing StatisticsScreen after match completion must not resume TimeManager.")
	assert_true(tm.paused)


func test_undo_policy_and_keyboard_back_shortcuts() -> void:
	var stack: Dictionary = _create_isolated_stack()
	var gm: GameManagerAutoLoad = stack["gm"] as GameManagerAutoLoad
	var tm: TimeManagerAutoLoad = stack["tm"] as TimeManagerAutoLoad
	var sm: SaveManagerAutoLoad = stack["sm"] as SaveManagerAutoLoad
	var stats_mgr: StatsManagerAutoLoad = stack["stats"] as StatsManagerAutoLoad

	var screen: GameplayScreen = _mount_gameplay()
	screen.set_managers(gm, tm, sm, stats_mgr)

	var undo_btn: Button = screen.get_node_or_null("SafeAreaLayout/ContentVBox/BottomControlsRow/UndoButton") as Button
	var pause_overlay: PauseOverlay = screen.get_node_or_null("PauseOverlay") as PauseOverlay

	# Easy/Medium/Hard vs AI as X: disabled at move 0, enabled after human move (AI responds immediately at delay 0).
	for diff: String in ["easy", "medium", "hard"]:
		gm.start_ai_match(diff, "x")
		assert_true(undo_btn.disabled, "%s Undo must be disabled before first move." % diff)
		assert_true(gm.submit_human_move(4, 4))
		assert_false(undo_btn.disabled, "%s Undo must be enabled after human decision." % diff)
		undo_btn.pressed.emit()
		assert_eq(gm.get_active_board().move_count, 0, "%s Undo must step back to human's prior decision." % diff)
		assert_true(undo_btn.disabled, "%s Undo must disable once back at move 0." % diff)

	# AI opens as X (human is O): Undo disabled until human actually moves.
	gm.start_ai_match("easy", "o")
	assert_eq(gm.get_active_board().move_count, 1, "AI opening move should already be played.")
	assert_true(undo_btn.disabled, "Undo must remain disabled on AI opening move before human play.")
	var legal_for_o: Array[Vector2i] = gm.get_active_board().get_legal_moves()
	assert_gt(legal_for_o.size(), 0)
	assert_true(gm.submit_human_move(legal_for_o[0].x, legal_for_o[0].y))
	assert_false(undo_btn.disabled, "Undo must enable after O makes a decision.")

	# Expert vs AI: strictly disabled throughout.
	gm.start_ai_match("expert", "x")
	assert_true(undo_btn.disabled)
	assert_true(gm.submit_human_move(4, 4))
	assert_true(undo_btn.disabled, "Expert Undo must stay strictly disabled after moves.")
	screen._unhandled_input(_make_key_event(KEY_Z, true))
	screen._unhandled_input(_make_key_event(KEY_U, false))
	assert_gt(gm.get_active_board().move_count, 0, "Shortcuts must not undo in Expert mode.")

	# Pass & Play: enabled when >= 1 move, reverts 1 half-move, works via Ctrl+Z and U.
	gm.start_pass_and_play_match()
	assert_true(undo_btn.disabled, "Pass & Play Undo must be disabled at move 0.")
	assert_true(gm.submit_human_move(4, 4))
	assert_false(undo_btn.disabled, "Pass & Play Undo must be enabled after 1 move.")
	screen._unhandled_input(_make_key_event(KEY_Z, true))
	assert_eq(gm.get_active_board().move_count, 0, "Ctrl+Z must undo 1 half-move in Pass & Play.")

	assert_true(gm.submit_human_move(4, 4))
	assert_true(gm.submit_human_move(4, 0))
	assert_eq(gm.get_active_board().move_count, 2)
	screen._unhandled_input(_make_key_event(KEY_U, false))
	assert_eq(gm.get_active_board().move_count, 1, "U must undo 1 half-move in Pass & Play.")

	# Escape and Android Back open PauseOverlay when active and no modal is open.
	assert_false(pause_overlay.visible)
	screen._unhandled_input(_make_ui_cancel_event())
	assert_true(pause_overlay.visible, "Escape must open PauseOverlay during active match.")
	# While PauseOverlay is visible, GameplayScreen does not fight PauseOverlay's resume handling.
	pause_overlay._unhandled_input(_make_ui_cancel_event())
	assert_false(pause_overlay.visible, "Escape on PauseOverlay must resume cleanly.")

	screen.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	assert_true(pause_overlay.visible, "Android Back must open PauseOverlay during active match.")
	pause_overlay.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	assert_false(pause_overlay.visible, "Android Back on PauseOverlay must resume cleanly.")


func test_match_completion_victory_overlay_admire_mode_and_actions() -> void:
	var stack: Dictionary = _create_isolated_stack()
	var gm: GameManagerAutoLoad = stack["gm"] as GameManagerAutoLoad
	var tm: TimeManagerAutoLoad = stack["tm"] as TimeManagerAutoLoad
	var sm: SaveManagerAutoLoad = stack["sm"] as SaveManagerAutoLoad
	var stats_mgr: StatsManagerAutoLoad = stack["stats"] as StatsManagerAutoLoad

	var screen: GameplayScreen = _mount_gameplay()
	screen.set_managers(gm, tm, sm, stats_mgr)

	var board_ui: BoardUI = screen.get_node_or_null("SafeAreaLayout/ContentVBox/BoardUI") as BoardUI
	var bottom_row: HBoxContainer = screen.get_node_or_null("SafeAreaLayout/ContentVBox/BottomControlsRow") as HBoxContainer
	var undo_btn: Button = bottom_row.get_node_or_null("UndoButton") as Button
	var pause_btn: Button = screen.get_node_or_null("SafeAreaLayout/ContentVBox/HeaderRow/PauseButton") as Button
	var turn_lbl: Label = screen.get_node_or_null("SafeAreaLayout/ContentVBox/TurnRoutingBanner/BannerVBox/TurnLabel") as Label
	var routing_lbl: Label = screen.get_node_or_null("SafeAreaLayout/ContentVBox/TurnRoutingBanner/BannerVBox/RoutingLabel") as Label
	var victory_overlay: VictoryOverlay = screen.get_node_or_null("VictoryOverlay") as VictoryOverlay
	var stats_screen: StatisticsScreen = screen.get_node_or_null("StatisticsScreen") as StatisticsScreen

	# Prepare a Pass & Play board 1 move away from X winning macro top row (0, 1, 2).
	gm.start_pass_and_play_match()
	var board: UltimateBoard = gm.get_active_board()
	board.sub_board_states[0] = UltimateBoard.WON_X
	board.sub_board_states[1] = UltimateBoard.WON_X
	board.cells[2 * 9 + 0] = UltimateBoard.PLAYER_X
	board.cells[2 * 9 + 1] = UltimateBoard.PLAYER_X
	board.move_count = 2
	board.active_target_board = 2
	board.current_player = UltimateBoard.PLAYER_X
	tm.start(130)
	screen.refresh_ui()

	# Winning move at (2, 2) triggers real GameManager.match_completed().
	assert_true(gm.submit_human_move(2, 2))
	assert_true(victory_overlay.visible, "match_completed must open VictoryOverlay.")
	assert_false(board_ui.is_interactive(), "Completed match must lock BoardUI.")
	assert_true(undo_btn.disabled, "Completed match must disable UndoButton.")
	assert_true(pause_btn.disabled, "Completed match must disable PauseButton.")
	assert_eq(turn_lbl.text, "PLAYER X WINS!")
	assert_eq(routing_lbl.text, "MATCH COMPLETE")
	assert_false(sm.has_save("pass_and_play"), "Completed match must clear save slot.")

	var outcome_lbl: Label = victory_overlay.get_node_or_null("SafeAreaLayout/CardCenter/CardPanel/ContentVBox/OutcomeTitleLabel") as Label
	var time_lbl: Label = victory_overlay.get_node_or_null("SafeAreaLayout/CardCenter/CardPanel/ContentVBox/TimeLabel") as Label
	assert_eq(outcome_lbl.text, "PLAYER X WINS!")
	assert_eq(time_lbl.text, "02:10")

	# Admire Board conceals BottomControlsRow without shifting BoardUI.
	var board_pos_before: Vector2 = board_ui.position
	var board_size_before: Vector2 = board_ui.size
	var admire_btn: Button = victory_overlay.get_node_or_null("SafeAreaLayout/CardCenter/CardPanel/ContentVBox/ButtonsVBox/AdmireBoardButton") as Button
	var restore_btn: Button = victory_overlay.get_node_or_null("SafeAreaLayout/AdmireStrip/RestoreButton") as Button
	admire_btn.pressed.emit()
	_force_layout_sort(screen.get_parent())

	assert_true(victory_overlay.is_admiring_board())
	assert_true(bottom_row.visible, "BottomControlsRow must remain visible=true to preserve layout height.")
	assert_approx(bottom_row.modulate.a, 0.0, 0.001, "BottomControlsRow must conceal via alpha 0 in Admire Mode.")
	assert_eq(bottom_row.mouse_filter, Control.MOUSE_FILTER_IGNORE)
	assert_eq(board_ui.position, board_pos_before, "BoardUI position must not shift in Admire Mode.")
	assert_eq(board_ui.size, board_size_before, "BoardUI size must not shift in Admire Mode.")

	# Exiting Admire Mode via RestoreButton restores BottomControlsRow.
	restore_btn.pressed.emit()
	assert_false(victory_overlay.is_admiring_board())
	assert_approx(bottom_row.modulate.a, 1.0, 0.001, "BottomControlsRow must restore alpha 1 when exiting Admire Mode.")
	assert_eq(bottom_row.mouse_filter, Control.MOUSE_FILTER_PASS)

	# Exiting Admire Mode via Escape also restores BottomControlsRow.
	admire_btn.pressed.emit()
	assert_approx(bottom_row.modulate.a, 0.0, 0.001)
	victory_overlay._unhandled_input(_make_ui_cancel_event())
	assert_approx(bottom_row.modulate.a, 1.0, 0.001)

	# Statistics opens shared StatisticsScreen pre-selected to pass_and_play without resuming timer.
	var stats_btn_overlay: Button = victory_overlay.get_node_or_null("SafeAreaLayout/CardCenter/CardPanel/ContentVBox/ButtonsVBox/StatisticsButton") as Button
	stats_btn_overlay.pressed.emit()
	assert_true(stats_screen.visible)
	assert_eq(stats_screen.get_active_tab(), "pass_and_play")
	stats_screen.close_modal()
	assert_true(tm.is_manually_paused(), "Closing StatisticsScreen after completion must keep TimeManager paused.")

	# Main Menu emits back_requested without resurrecting cleared completed save.
	var back_count: Array[int] = [0]
	screen.back_requested.connect(func() -> void: back_count[0] += 1)
	var menu_btn_overlay: Button = victory_overlay.get_node_or_null("SafeAreaLayout/CardCenter/CardPanel/ContentVBox/ButtonsVBox/MainMenuButton") as Button
	menu_btn_overlay.pressed.emit()
	assert_eq(back_count[0], 1)
	assert_false(sm.has_save("pass_and_play"), "VictoryOverlay Main Menu must not resurrect cleared completed save.")

	# Play Again hides VictoryOverlay and starts a fresh active match.
	var play_again_btn: Button = victory_overlay.get_node_or_null("SafeAreaLayout/CardCenter/CardPanel/ContentVBox/ButtonsVBox/PlayAgainButton") as Button
	play_again_btn.pressed.emit()
	assert_false(victory_overlay.visible)
	assert_true(gm.is_match_active())
	assert_eq(gm.get_active_board().move_count, 0)
	assert_true(board_ui.is_interactive())
	assert_false(tm.is_manually_paused())
	assert_approx(bottom_row.modulate.a, 1.0, 0.001)


func _prepare_one_move_win(gm: GameManagerAutoLoad, tm: TimeManagerAutoLoad, screen: GameplayScreen) -> void:
	gm.start_pass_and_play_match()
	var board: UltimateBoard = gm.get_active_board()
	board.sub_board_states[0] = UltimateBoard.WON_X
	board.sub_board_states[1] = UltimateBoard.WON_X
	board.cells[2 * 9 + 0] = UltimateBoard.PLAYER_X
	board.cells[2 * 9 + 1] = UltimateBoard.PLAYER_X
	board.move_count = 2
	board.active_target_board = 2
	board.current_player = UltimateBoard.PLAYER_X
	tm.start(90)
	screen.refresh_ui()


func test_match_end_reveal_delay_stepping_locks_and_cancellations() -> void:
	var stack: Dictionary = _create_isolated_stack()
	var gm: GameManagerAutoLoad = stack["gm"] as GameManagerAutoLoad
	var tm: TimeManagerAutoLoad = stack["tm"] as TimeManagerAutoLoad
	var sm: SaveManagerAutoLoad = stack["sm"] as SaveManagerAutoLoad
	var stats_mgr: StatsManagerAutoLoad = stack["stats"] as StatsManagerAutoLoad

	var screen: GameplayScreen = _mount_gameplay()
	screen.set_managers(gm, tm, sm, stats_mgr)
	assert_approx(screen.match_end_reveal_delay_seconds, 1.20, 0.001, "Default match-end reveal delay must be 1.20s.")
	assert_false(screen.is_match_end_reveal_pending(), "No reveal delay should be pending before match end.")

	var board_ui: BoardUI = screen.get_node_or_null("SafeAreaLayout/ContentVBox/BoardUI") as BoardUI
	var undo_btn: Button = screen.get_node_or_null("SafeAreaLayout/ContentVBox/BottomControlsRow/UndoButton") as Button
	var stats_btn: Button = screen.get_node_or_null("SafeAreaLayout/ContentVBox/BottomControlsRow/StatsButton") as Button
	var rules_btn: Button = screen.get_node_or_null("SafeAreaLayout/ContentVBox/BottomControlsRow/RulesButton") as Button
	var pause_btn: Button = screen.get_node_or_null("SafeAreaLayout/ContentVBox/HeaderRow/PauseButton") as Button
	var back_btn: Button = screen.get_node_or_null("SafeAreaLayout/ContentVBox/HeaderRow/BackButton") as Button
	var menu_btn: MenuButton = screen.get_node_or_null("SafeAreaLayout/ContentVBox/HeaderRow/SessionMenuButton") as MenuButton
	var turn_lbl: Label = screen.get_node_or_null("SafeAreaLayout/ContentVBox/TurnRoutingBanner/BannerVBox/TurnLabel") as Label
	var routing_lbl: Label = screen.get_node_or_null("SafeAreaLayout/ContentVBox/TurnRoutingBanner/BannerVBox/RoutingLabel") as Label
	var victory_overlay: VictoryOverlay = screen.get_node_or_null("VictoryOverlay") as VictoryOverlay

	screen.set_enforce_reveal_delay_in_headless(true)

	# 1. Winning move arms 1.20s countdown, locks controls, updates banner, then opens after stepping 1.20s.
	_prepare_one_move_win(gm, tm, screen)
	assert_true(gm.submit_human_move(2, 2))
	assert_true(screen.is_match_end_reveal_pending(), "Winning move must arm reveal countdown.")
	assert_approx(screen.get_match_end_reveal_remaining(), 1.20, 0.001, "Countdown must start at 1.20s.")
	assert_false(victory_overlay.visible, "VictoryOverlay must stay hidden during reveal beat.")
	assert_false(board_ui.is_interactive(), "BoardUI must lock immediately during reveal beat.")
	assert_true(undo_btn.disabled, "UndoButton must disable immediately during reveal beat.")
	assert_true(pause_btn.disabled, "PauseButton must disable immediately during reveal beat.")
	assert_true(stats_btn.disabled, "StatsButton must disable during reveal beat.")
	assert_true(rules_btn.disabled, "RulesButton must disable during reveal beat.")
	assert_eq(turn_lbl.text, "PLAYER X WINS!", "Banner must show outcome immediately.")
	assert_eq(routing_lbl.text, "MATCH COMPLETE", "Routing label must show MATCH COMPLETE immediately.")

	assert_false(screen.step_match_end_reveal(0.60), "Halfway step must not open VictoryOverlay.")
	assert_true(screen.is_match_end_reveal_pending())
	assert_false(victory_overlay.visible)
	assert_false(screen.step_match_end_reveal(0.59), "1.19s total must not open VictoryOverlay yet.")
	assert_false(victory_overlay.visible)
	assert_true(screen.step_match_end_reveal(0.01), "Reaching 1.20s must open VictoryOverlay.")
	assert_false(screen.is_match_end_reveal_pending(), "Countdown must clear after opening VictoryOverlay.")
	assert_true(victory_overlay.visible, "VictoryOverlay must open after 1.20s elapsed.")
	assert_false(board_ui.is_interactive(), "BoardUI remains locked with VictoryOverlay open.")

	# 2. Reset Match cancels pending reveal cleanly.
	var popup: PopupMenu = menu_btn.get_popup()
	_prepare_one_move_win(gm, tm, screen)
	assert_true(gm.submit_human_move(2, 2))
	assert_true(screen.is_match_end_reveal_pending())
	assert_false(victory_overlay.visible)
	popup.id_pressed.emit(GameplayScreen.MENU_ID_RESET_MATCH)
	assert_false(screen.is_match_end_reveal_pending(), "Reset Match must cancel pending reveal.")
	assert_false(screen.step_match_end_reveal(2.0), "Stepping after Reset Match must not open VictoryOverlay.")
	assert_false(victory_overlay.visible)
	assert_true(board_ui.is_interactive())

	# 3. New Match cancels pending reveal cleanly.
	_prepare_one_move_win(gm, tm, screen)
	assert_true(gm.submit_human_move(2, 2))
	assert_true(screen.is_match_end_reveal_pending())
	popup.id_pressed.emit(GameplayScreen.MENU_ID_NEW_MATCH)
	assert_false(screen.is_match_end_reveal_pending(), "New Match must cancel pending reveal.")
	assert_false(screen.step_match_end_reveal(2.0), "Stepping after New Match must not open VictoryOverlay.")
	assert_false(victory_overlay.visible)

	# 4. Back button cancels pending reveal cleanly.
	var transitions: Array[String] = []
	screen.set_scene_changer(func(path: String) -> void: transitions.append(path))
	_prepare_one_move_win(gm, tm, screen)
	assert_true(gm.submit_human_move(2, 2))
	assert_true(screen.is_match_end_reveal_pending())
	back_btn.pressed.emit()
	assert_false(screen.is_match_end_reveal_pending(), "Back button must cancel pending reveal.")
	assert_false(screen.step_match_end_reveal(2.0), "Stepping after Back must not open VictoryOverlay.")
	assert_false(victory_overlay.visible)
	assert_eq(transitions.size(), 1)
	assert_eq(transitions[0], MAIN_MENU_SCENE_PATH)

	# 5. Delay <= 0.0 opens immediately even when reveal delay is enforced.
	screen.match_end_reveal_delay_seconds = 0.0
	_prepare_one_move_win(gm, tm, screen)
	assert_true(gm.submit_human_move(2, 2))
	assert_false(screen.is_match_end_reveal_pending(), "Zero delay must not arm countdown.")
	assert_true(victory_overlay.visible, "Zero delay must open VictoryOverlay immediately.")
