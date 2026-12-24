extends "res://tests/test_base.gd"

## Unit tests for PauseOverlay and VictoryOverlay layout, concealment,
## Admire Board mode, bundled Web/HTML5 font fallbacks, headless autoload lookup,
## Statistics tab pre-selection, Escape/Back handling, and 720x1280 bounds.

const PAUSE_SCENE_PATH: String = "res://scenes/pause_overlay.tscn"
const PAUSE_SCRIPT_PATH: String = "res://scripts/pause_overlay.gd"
const VICTORY_SCENE_PATH: String = "res://scenes/victory_overlay.tscn"
const VICTORY_SCRIPT_PATH: String = "res://scripts/victory_overlay.gd"
const BOARD_SCENE_PATH: String = "res://scenes/board.tscn"
const MASCOT_ICON_PATH: String = "res://assets/icons/icon.png"


class MockTimeManager extends Node:
	var pause_calls: int = 0
	var resume_calls: int = 0
	var paused: bool = false
	var elapsed_seconds: int = 42

	func pause() -> void:
		pause_calls += 1
		paused = true

	func resume() -> void:
		resume_calls += 1
		paused = false

	func get_elapsed_seconds() -> int:
		return elapsed_seconds

	func is_manually_paused() -> bool:
		return paused


class MockSaveManager extends Node:
	var flush_calls: int = 0

	func flush_save() -> bool:
		flush_calls += 1
		return true


class MockStatsManager extends Node:
	signal stats_updated(bucket_key: String, bucket_stats: Dictionary)

	func get_ai_stats(_difficulty: String) -> Dictionary:
		return {
			"games_played": 3,
			"wins": 2,
			"losses": 1,
			"draws": 0,
			"win_rate_percent": 67,
			"current_streak": 1,
			"best_streak": 2,
			"fastest_win_seconds": 95,
		}

	func get_pass_and_play_stats() -> Dictionary:
		return {
			"games_played": 4,
			"x_wins": 2,
			"o_wins": 1,
			"draws": 1,
		}


class MockStatisticsScreen extends Control:
	signal closed

	var open_calls: int = 0
	var last_tab: String = ""

	func open_modal(initial_tab: String = "") -> void:
		open_calls += 1
		last_tab = initial_tab
		visible = true

	func close_modal() -> void:
		visible = false
		closed.emit()


var _active_nodes: Array[Node] = []


func after_each() -> void:
	for node: Node in _active_nodes:
		if node != null and is_instance_valid(node):
			node.free()
	_active_nodes.clear()


func _create_host(viewport_size: Vector2 = Vector2(720.0, 1280.0)) -> MarginContainer:
	var host: MarginContainer = MarginContainer.new()
	host.add_theme_constant_override("margin_left", 0)
	host.add_theme_constant_override("margin_top", 0)
	host.add_theme_constant_override("margin_right", 0)
	host.add_theme_constant_override("margin_bottom", 0)
	host.size = viewport_size
	test_root_window.add_child(host)
	_active_nodes.append(host)
	return host


func _mount_scene(scene_path: String, viewport_size: Vector2 = Vector2(720.0, 1280.0)) -> Control:
	assert_file_exists(scene_path, "Scene must exist: %s" % scene_path)
	assert_true(ResourceLoader.exists(scene_path), "ResourceLoader must locate: %s" % scene_path)
	var host: MarginContainer = _create_host(viewport_size)
	var packed: PackedScene = load(scene_path) as PackedScene
	assert_not_null(packed, "PackedScene must load cleanly: %s" % scene_path)
	if packed == null:
		return null
	var overlay: Control = packed.instantiate() as Control
	assert_not_null(overlay, "Scene root must instantiate as Control: %s" % scene_path)
	if overlay == null:
		return null
	host.add_child(overlay)
	_call_ready_recursive(overlay)
	_force_layout_sort(host)
	return overlay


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


func _assert_full_rect(ctrl: Control, label: String) -> void:
	assert_approx(ctrl.anchor_left, 0.0, 0.001, "%s anchor_left must be 0." % label)
	assert_approx(ctrl.anchor_top, 0.0, 0.001, "%s anchor_top must be 0." % label)
	assert_approx(ctrl.anchor_right, 1.0, 0.001, "%s anchor_right must be 1." % label)
	assert_approx(ctrl.anchor_bottom, 1.0, 0.001, "%s anchor_bottom must be 1." % label)


func _assert_color_approx(actual: Color, expected: Color, msg: String) -> void:
	assert_approx(actual.r, expected.r, 0.005, "%s (red)" % msg)
	assert_approx(actual.g, expected.g, 0.005, "%s (green)" % msg)
	assert_approx(actual.b, expected.b, 0.005, "%s (blue)" % msg)
	assert_approx(actual.a, expected.a, 0.005, "%s (alpha)" % msg)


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
			assert_eq(
				fv.base_font.resource_path,
				"res://assets/fonts/DejaVuSans.ttf",
				"%s base_font must be DejaVuSans.ttf." % label
			)

	var fallback_paths: Array[String] = []
	for fb: Font in font.fallbacks:
		if fb != null:
			fallback_paths.append(fb.resource_path)
	assert_true(
		fallback_paths.has("res://assets/fonts/NotoSansSymbols-Regular.ttf"),
		"%s fallbacks must include NotoSansSymbols-Regular.ttf." % label
	)
	assert_true(
		fallback_paths.has("res://assets/fonts/DejaVuSans.ttf"),
		"%s fallbacks must include DejaVuSans.ttf." % label
	)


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


func _assert_rect_inside(inner: Rect2, outer: Rect2, label: String) -> void:
	assert_gte(inner.position.x, outer.position.x - 1.0, "%s left edge clipped." % label)
	assert_gte(inner.position.y, outer.position.y - 1.0, "%s top edge clipped." % label)
	assert_lte(inner.end.x, outer.end.x + 1.0, "%s right edge clipped." % label)
	assert_lte(inner.end.y, outer.end.y + 1.0, "%s bottom edge clipped." % label)


func _make_ui_cancel_event() -> InputEventAction:
	var ev: InputEventAction = InputEventAction.new()
	ev.action = "ui_cancel"
	ev.pressed = true
	return ev


func test_pause_overlay_layout_concealment_and_fonts() -> void:
	assert_file_exists(PAUSE_SCRIPT_PATH, "PauseOverlay script must exist.")
	var overlay: PauseOverlay = _mount_scene(PAUSE_SCENE_PATH) as PauseOverlay
	assert_not_null(overlay, "PauseOverlay root must cast cleanly.")
	if overlay == null:
		return

	assert_false(overlay.visible, "PauseOverlay must start hidden.")
	_assert_full_rect(overlay, "PauseOverlay")
	assert_eq(overlay.mouse_filter, Control.MOUSE_FILTER_STOP, "PauseOverlay root must stop mouse input.")

	var backdrop: ColorRect = overlay.get_node_or_null("Backdrop") as ColorRect
	assert_not_null(backdrop, "PauseOverlay Backdrop must exist.")
	if backdrop != null:
		assert_eq(backdrop.get_index(), 0, "Backdrop must be the first child.")
		_assert_full_rect(backdrop, "PauseOverlay.Backdrop")
		assert_eq(backdrop.mouse_filter, Control.MOUSE_FILTER_STOP, "Backdrop must stop mouse input.")
		_assert_color_approx(backdrop.color, ThemeConstants.COLOR_BG_DARK, "Backdrop must be #121212.")
		assert_approx(backdrop.color.a, 1.0, 0.0001, "Backdrop must be 100% opaque.")

	var safe_area: SafeAreaLayout = overlay.get_node_or_null("SafeAreaLayout") as SafeAreaLayout
	assert_not_null(safe_area, "PauseOverlay SafeAreaLayout must exist.")
	if safe_area != null:
		assert_eq(safe_area.base_margin_left, 32, "PauseOverlay base_margin_left must be 32.")
		assert_eq(safe_area.base_margin_right, 32, "PauseOverlay base_margin_right must be 32.")
		assert_eq(safe_area.base_margin_top, 48, "PauseOverlay base_margin_top must be 48.")
		assert_eq(safe_area.base_margin_bottom, 48, "PauseOverlay base_margin_bottom must be 48.")

	var card_base: String = "SafeAreaLayout/CardCenter/CardPanel"
	var card_panel: PanelContainer = overlay.get_node_or_null(card_base) as PanelContainer
	assert_not_null(card_panel, "PauseOverlay CardPanel must exist.")
	if card_panel != null:
		assert_gte(card_panel.custom_minimum_size.x, 580.0, "PauseOverlay CardPanel min width must be >= 580.")
		var card_style: StyleBoxFlat = card_panel.get_theme_stylebox("panel") as StyleBoxFlat
		assert_not_null(card_style, "CardPanel must use StyleBoxFlat.")
		if card_style != null:
			_assert_color_approx(card_style.bg_color, ThemeConstants.COLOR_PANEL_BG, "CardPanel fill must be #0e0e10.")
			_assert_color_approx(card_style.border_color, ThemeConstants.COLOR_FOREGROUND, "CardPanel border must be #ffffff.")
			assert_eq(card_style.border_width_left, 3, "CardPanel border width must be 3px.")
			assert_eq(card_style.corner_radius_top_left, 12, "CardPanel corner radius must be 12px.")

	var content_base: String = card_base + "/ContentVBox"
	var mascot: TextureRect = overlay.get_node_or_null(content_base + "/MascotTexture") as TextureRect
	assert_not_null(mascot, "PauseOverlay MascotTexture must exist.")
	if mascot != null:
		assert_not_null(mascot.texture, "PauseOverlay mascot texture must be assigned.")
		assert_eq(mascot.texture.resource_path, MASCOT_ICON_PATH, "Mascot must use res://assets/icons/icon.png.")

	var title_label: Label = overlay.get_node_or_null(content_base + "/TitleLabel") as Label
	var subtitle_label: Label = overlay.get_node_or_null(content_base + "/ModeSubtitleLabel") as Label
	var sep: HSeparator = overlay.get_node_or_null(content_base + "/HeaderSeparator") as HSeparator
	var resume_btn: Button = overlay.get_node_or_null(content_base + "/ButtonsVBox/ResumeButton") as Button
	var main_menu_btn: Button = overlay.get_node_or_null(content_base + "/ButtonsVBox/MainMenuButton") as Button

	assert_not_null(sep, "PauseOverlay HSeparator must exist.")
	assert_not_null(title_label, "PauseOverlay TitleLabel must exist.")
	if title_label != null:
		assert_eq(title_label.text, "PAUSED", "PauseOverlay header must be PAUSED.")
		var title_font: FontVariation = title_label.get_theme_font("font") as FontVariation
		_assert_font_fallbacks(title_font, "PauseOverlay.TitleLabel font")
		if title_font != null:
			assert_approx(title_font.variation_embolden, 0.45, 0.001, "TitleLabel embolden must be 0.45.")

	assert_not_null(subtitle_label, "PauseOverlay ModeSubtitleLabel must exist.")
	if subtitle_label != null:
		_assert_font_fallbacks(subtitle_label.get_theme_font("font"), "PauseOverlay.ModeSubtitleLabel font")

	assert_not_null(resume_btn, "PauseOverlay ResumeButton must exist.")
	if resume_btn != null:
		assert_eq(resume_btn.text, "▶ Resume", "ResumeButton must display '▶ Resume'.")
		var resume_font: Font = resume_btn.get_theme_font("font")
		_assert_font_fallbacks(resume_font, "PauseOverlay.ResumeButton font")
		if resume_font != null:
			assert_true(resume_font.has_char(ord("▶")), "ResumeButton font must support U+25B6 '▶'.")
		var resume_style: StyleBoxFlat = resume_btn.get_theme_stylebox("normal") as StyleBoxFlat
		assert_not_null(resume_style, "ResumeButton normal style must be StyleBoxFlat.")
		if resume_style != null:
			_assert_color_approx(resume_style.bg_color, ThemeConstants.COLOR_FOREGROUND, "ResumeButton must be inverted #ffffff fill.")
		_assert_color_approx(resume_btn.get_theme_color("font_color"), ThemeConstants.COLOR_BG_DARK, "ResumeButton ink must be #121212.")

	assert_not_null(main_menu_btn, "PauseOverlay MainMenuButton must exist.")
	if main_menu_btn != null:
		assert_eq(main_menu_btn.text, "Main Menu", "MainMenuButton text must be 'Main Menu'.")
		_assert_font_fallbacks(main_menu_btn.get_theme_font("font"), "PauseOverlay.MainMenuButton font")

	_assert_no_forbidden_dashes_recursive(overlay, "PauseOverlay")

	overlay.open_pause("VS. AI - HARD")
	var inner_width: float = 720.0 - float(safe_area.base_margin_left + safe_area.base_margin_right)
	var inner_height: float = 1280.0 - float(safe_area.base_margin_top + safe_area.base_margin_bottom)
	if card_panel != null:
		var card_min: Vector2 = card_panel.get_combined_minimum_size()
		assert_lte(card_min.x, inner_width, "PauseOverlay CardPanel min width must fit within 656px safe width.")
		assert_lte(card_min.y, inner_height, "PauseOverlay CardPanel min height must fit within 1184px safe height.")
	if resume_btn != null and main_menu_btn != null:
		var resume_font: Font = resume_btn.get_theme_font("font")
		var resume_fs: int = resume_btn.get_theme_font_size("font_size")
		var resume_sb: StyleBox = resume_btn.get_theme_stylebox("normal")
		var resume_text_w: float = resume_font.get_string_size(resume_btn.text, HORIZONTAL_ALIGNMENT_LEFT, -1, resume_fs).x
		var card_sb: StyleBox = card_panel.get_theme_stylebox("panel")
		var btn_budget: float = card_panel.custom_minimum_size.x - card_sb.get_margin(SIDE_LEFT) - card_sb.get_margin(SIDE_RIGHT) - resume_sb.get_margin(SIDE_LEFT) - resume_sb.get_margin(SIDE_RIGHT)
		assert_lte(resume_text_w, btn_budget, "PauseOverlay ResumeButton text must fit without clipping.")
		assert_gte(resume_btn.custom_minimum_size.y, 76.0, "ResumeButton must be thumb-friendly height.")
		assert_gte(main_menu_btn.custom_minimum_size.y, 72.0, "MainMenuButton must be thumb-friendly height.")


func test_pause_overlay_interactions_and_escape_back() -> void:
	var overlay: PauseOverlay = _mount_scene(PAUSE_SCENE_PATH) as PauseOverlay
	if overlay == null:
		return

	var mock_tm: MockTimeManager = MockTimeManager.new()
	var mock_sm: MockSaveManager = MockSaveManager.new()
	_active_nodes.append(mock_tm)
	_active_nodes.append(mock_sm)
	overlay.set_managers(mock_tm, mock_sm)

	var resumed_count: Array[int] = [0]
	var main_menu_count: Array[int] = [0]
	overlay.resumed.connect(func() -> void: resumed_count[0] += 1)
	overlay.main_menu_requested.connect(func() -> void: main_menu_count[0] += 1)

	var subtitle_label: Label = overlay.get_node_or_null("SafeAreaLayout/CardCenter/CardPanel/ContentVBox/ModeSubtitleLabel") as Label
	var resume_btn: Button = overlay.get_node_or_null("SafeAreaLayout/CardCenter/CardPanel/ContentVBox/ButtonsVBox/ResumeButton") as Button
	var main_menu_btn: Button = overlay.get_node_or_null("SafeAreaLayout/CardCenter/CardPanel/ContentVBox/ButtonsVBox/MainMenuButton") as Button

	overlay.open_pause("VS. AI - HARD")
	assert_true(overlay.visible, "open_pause must make overlay visible.")
	assert_eq(mock_tm.pause_calls, 1, "open_pause must pause TimeManager once.")
	assert_true(mock_tm.paused, "TimeManager must be paused.")
	assert_eq(subtitle_label.text, "VS. AI - HARD", "open_pause must apply non-empty subtitle.")

	resume_btn.pressed.emit()
	assert_false(overlay.visible, "ResumeButton must hide PauseOverlay.")
	assert_eq(mock_tm.resume_calls, 1, "ResumeButton must resume TimeManager.")
	assert_false(mock_tm.paused, "TimeManager must no longer be paused.")
	assert_eq(resumed_count[0], 1, "resumed signal must emit once.")

	overlay.close_pause()
	assert_eq(mock_tm.resume_calls, 1, "Calling close_pause while hidden must be a no-op.")
	assert_eq(resumed_count[0], 1, "resumed must not re-emit when already hidden.")

	overlay.open_pause("")
	assert_eq(subtitle_label.text, "VS. AI - HARD", "Empty subtitle must preserve previous subtitle.")
	overlay._unhandled_input(_make_ui_cancel_event())
	assert_false(overlay.visible, "ui_cancel must resume and hide PauseOverlay.")
	assert_eq(mock_tm.resume_calls, 2, "ui_cancel must resume TimeManager.")
	assert_eq(resumed_count[0], 2, "ui_cancel must emit resumed.")

	overlay.open_pause("PASS & PLAY")
	assert_eq(subtitle_label.text, "PASS & PLAY", "Subtitle must update to PASS & PLAY.")
	overlay._notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	assert_false(overlay.visible, "Android Back must resume and hide PauseOverlay.")
	assert_eq(mock_tm.resume_calls, 3, "Android Back must resume TimeManager.")
	assert_eq(resumed_count[0], 3, "Android Back must emit resumed.")

	overlay.open_pause("VS. AI - EXPERT")
	var pauses_before_menu: int = mock_tm.pause_calls
	var resumes_before_menu: int = mock_tm.resume_calls
	main_menu_btn.pressed.emit()
	assert_eq(mock_sm.flush_calls, 1, "MainMenuButton must flush active save via SaveManager.")
	assert_eq(main_menu_count[0], 1, "MainMenuButton must emit main_menu_requested.")
	assert_eq(mock_tm.pause_calls, pauses_before_menu, "MainMenuButton must not double-pause TimeManager.")
	assert_eq(mock_tm.resume_calls, resumes_before_menu, "MainMenuButton must keep TimeManager paused.")
	assert_true(mock_tm.paused, "TimeManager must remain paused when returning to Main Menu.")


func test_pause_overlay_three_step_autoload_lookup() -> void:
	var mock_tm: MockTimeManager = MockTimeManager.new()
	mock_tm.name = "TimeManager"
	var mock_sm: MockSaveManager = MockSaveManager.new()
	mock_sm.name = "SaveManager"
	test_root_window.add_child(mock_tm)
	test_root_window.add_child(mock_sm)
	_active_nodes.append(mock_tm)
	_active_nodes.append(mock_sm)

	var overlay: PauseOverlay = _mount_scene(PAUSE_SCENE_PATH) as PauseOverlay
	if overlay == null:
		return

	overlay.open_pause("VS. AI - MEDIUM")
	assert_eq(mock_tm.pause_calls, 1, "3-step lookup must resolve sibling TimeManager and call pause().")
	var main_menu_btn: Button = overlay.get_node_or_null("SafeAreaLayout/CardCenter/CardPanel/ContentVBox/ButtonsVBox/MainMenuButton") as Button
	main_menu_btn.pressed.emit()
	assert_eq(mock_sm.flush_calls, 1, "3-step lookup must resolve sibling SaveManager and call flush_save().")
	overlay.close_pause()
	assert_eq(mock_tm.resume_calls, 1, "3-step lookup must resolve sibling TimeManager and call resume().")


func test_victory_overlay_layout_outcomes_and_fonts() -> void:
	assert_file_exists(VICTORY_SCRIPT_PATH, "VictoryOverlay script must exist.")
	var overlay: VictoryOverlay = _mount_scene(VICTORY_SCENE_PATH) as VictoryOverlay
	assert_not_null(overlay, "VictoryOverlay root must cast cleanly.")
	if overlay == null:
		return

	assert_false(overlay.visible, "VictoryOverlay must start hidden.")
	assert_false(overlay.is_admiring_board(), "VictoryOverlay must not start in Admire Mode.")
	_assert_full_rect(overlay, "VictoryOverlay")
	assert_eq(overlay.mouse_filter, Control.MOUSE_FILTER_STOP, "VictoryOverlay root must stop mouse input initially.")

	var backdrop: ColorRect = overlay.get_node_or_null("Backdrop") as ColorRect
	assert_not_null(backdrop, "VictoryOverlay Backdrop must exist.")
	if backdrop != null:
		assert_eq(backdrop.get_index(), 0, "Backdrop must be the first child.")
		_assert_full_rect(backdrop, "VictoryOverlay.Backdrop")
		assert_eq(backdrop.mouse_filter, Control.MOUSE_FILTER_STOP, "Backdrop must stop mouse input.")
		assert_approx(backdrop.color.r, ThemeConstants.COLOR_BG_DARK.r, 0.005, "Backdrop red must match #121212.")
		assert_approx(backdrop.color.g, ThemeConstants.COLOR_BG_DARK.g, 0.005, "Backdrop green must match #121212.")
		assert_approx(backdrop.color.b, ThemeConstants.COLOR_BG_DARK.b, 0.005, "Backdrop blue must match #121212.")
		assert_gte(backdrop.color.a, 0.88, "VictoryOverlay Backdrop alpha must be >= 0.88.")
		assert_lte(backdrop.color.a, 0.95, "VictoryOverlay Backdrop alpha must be <= 0.95.")

	var safe_area: SafeAreaLayout = overlay.get_node_or_null("SafeAreaLayout") as SafeAreaLayout
	assert_not_null(safe_area, "VictoryOverlay SafeAreaLayout must exist.")
	if safe_area != null:
		assert_eq(safe_area.base_margin_left, 24, "VictoryOverlay base_margin_left must be 24.")
		assert_eq(safe_area.base_margin_right, 24, "VictoryOverlay base_margin_right must be 24.")
		assert_eq(safe_area.base_margin_top, 36, "VictoryOverlay base_margin_top must be 36.")
		assert_eq(safe_area.base_margin_bottom, 36, "VictoryOverlay base_margin_bottom must be 36.")

	var card_base: String = "SafeAreaLayout/CardCenter/CardPanel"
	var card_panel: PanelContainer = overlay.get_node_or_null(card_base) as PanelContainer
	assert_not_null(card_panel, "VictoryOverlay CardPanel must exist.")
	if card_panel != null:
		assert_gte(card_panel.custom_minimum_size.x, 600.0, "VictoryOverlay CardPanel min width must be >= 600.")
		var card_style: StyleBoxFlat = card_panel.get_theme_stylebox("panel") as StyleBoxFlat
		assert_not_null(card_style, "VictoryOverlay CardPanel must use StyleBoxFlat.")
		if card_style != null:
			_assert_color_approx(card_style.bg_color, ThemeConstants.COLOR_PANEL_BG, "CardPanel fill must be #0e0e10.")
			_assert_color_approx(card_style.border_color, ThemeConstants.COLOR_FOREGROUND, "CardPanel border must be #ffffff.")
			assert_eq(card_style.border_width_left, 3, "CardPanel border width must be 3px.")
			assert_eq(card_style.corner_radius_top_left, 12, "CardPanel corner radius must be 12px.")

	var content_base: String = card_base + "/ContentVBox"
	var title_label: Label = overlay.get_node_or_null(content_base + "/OutcomeTitleLabel") as Label
	var mascot: TextureRect = overlay.get_node_or_null(content_base + "/MascotTexture") as TextureRect
	var subtitle_label: Label = overlay.get_node_or_null(content_base + "/ModeSubtitleLabel") as Label
	var sep: HSeparator = overlay.get_node_or_null(content_base + "/HeaderSeparator") as HSeparator
	var time_label: Label = overlay.get_node_or_null(content_base + "/TimeLabel") as Label
	var play_again_btn: Button = overlay.get_node_or_null(content_base + "/ButtonsVBox/PlayAgainButton") as Button
	var admire_btn: Button = overlay.get_node_or_null(content_base + "/ButtonsVBox/AdmireBoardButton") as Button
	var stats_btn: Button = overlay.get_node_or_null(content_base + "/ButtonsVBox/StatisticsButton") as Button
	var menu_btn: Button = overlay.get_node_or_null(content_base + "/ButtonsVBox/MainMenuButton") as Button
	var restore_btn: Button = overlay.get_node_or_null("SafeAreaLayout/AdmireStrip/RestoreButton") as Button

	assert_not_null(sep, "VictoryOverlay HSeparator must exist.")
	assert_not_null(mascot, "VictoryOverlay MascotTexture must exist.")
	if mascot != null:
		assert_not_null(mascot.texture, "VictoryOverlay mascot texture must be assigned.")
		assert_eq(mascot.texture.resource_path, MASCOT_ICON_PATH, "Mascot must use res://assets/icons/icon.png.")

	if title_label != null:
		var title_font: FontVariation = title_label.get_theme_font("font") as FontVariation
		_assert_font_fallbacks(title_font, "VictoryOverlay.OutcomeTitleLabel font")
		if title_font != null:
			assert_approx(title_font.variation_embolden, 0.45, 0.001, "OutcomeTitleLabel embolden must be 0.45.")
	if subtitle_label != null:
		_assert_font_fallbacks(subtitle_label.get_theme_font("font"), "VictoryOverlay.ModeSubtitleLabel font")
	if time_label != null:
		_assert_font_fallbacks(time_label.get_theme_font("font"), "VictoryOverlay.TimeLabel font")
	if play_again_btn != null:
		_assert_font_fallbacks(play_again_btn.get_theme_font("font"), "VictoryOverlay.PlayAgainButton font")
		var pa_style: StyleBoxFlat = play_again_btn.get_theme_stylebox("normal") as StyleBoxFlat
		if pa_style != null:
			_assert_color_approx(pa_style.bg_color, ThemeConstants.COLOR_FOREGROUND, "PlayAgainButton must be inverted #ffffff fill.")
		_assert_color_approx(play_again_btn.get_theme_color("font_color"), ThemeConstants.COLOR_BG_DARK, "PlayAgainButton ink must be #121212.")
	if admire_btn != null:
		_assert_font_fallbacks(admire_btn.get_theme_font("font"), "VictoryOverlay.AdmireBoardButton font")
	if stats_btn != null:
		_assert_font_fallbacks(stats_btn.get_theme_font("font"), "VictoryOverlay.StatisticsButton font")
	if menu_btn != null:
		_assert_font_fallbacks(menu_btn.get_theme_font("font"), "VictoryOverlay.MainMenuButton font")
	if restore_btn != null:
		_assert_font_fallbacks(restore_btn.get_theme_font("font"), "VictoryOverlay.RestoreButton font")
		assert_gte(restore_btn.custom_minimum_size.x, 440.0, "RestoreButton min width must be >= 440.")
		assert_gte(restore_btn.custom_minimum_size.y, 84.0, "RestoreButton min height must be >= 84.")
		assert_false(restore_btn.visible, "RestoreButton must start hidden.")

	var outcomes: Array[Dictionary] = [
		{"title": "VICTORY!", "subtitle": "VS. AI - EASY", "seconds": 0, "expected_time": "00:00", "tab": "easy"},
		{"title": "DEFEAT", "subtitle": "VS. AI - MEDIUM", "seconds": -5, "expected_time": "00:00", "tab": "medium"},
		{"title": "PLAYER X WINS!", "subtitle": "PASS & PLAY", "seconds": 125, "expected_time": "02:05", "tab": "pass_and_play"},
		{"title": "PLAYER O WINS!", "subtitle": "PASS & PLAY", "seconds": 3661, "expected_time": "01:01:01", "tab": "pass_and_play"},
		{"title": "DRAW!", "subtitle": "VS. AI - EXPERT", "seconds": 540, "expected_time": "09:00", "tab": "expert"},
	]

	var inner_width: float = 720.0 - float(safe_area.base_margin_left + safe_area.base_margin_right)
	var inner_height: float = 1280.0 - float(safe_area.base_margin_top + safe_area.base_margin_bottom)
	var card_sb: StyleBox = card_panel.get_theme_stylebox("panel")
	var card_inner_w: float = card_panel.custom_minimum_size.x - card_sb.get_margin(SIDE_LEFT) - card_sb.get_margin(SIDE_RIGHT)
	var title_font_check: Font = title_label.get_theme_font("font")
	var title_fs: int = title_label.get_theme_font_size("font_size")
	var time_font_check: Font = time_label.get_theme_font("font")
	var time_fs: int = time_label.get_theme_font_size("font_size")

	for case_data: Dictionary in outcomes:
		overlay.open_victory(
			str(case_data["title"]),
			str(case_data["subtitle"]),
			int(case_data["seconds"]),
			str(case_data["tab"])
		)
		assert_true(overlay.visible, "open_victory must show VictoryOverlay.")
		assert_eq(title_label.text, str(case_data["title"]), "Outcome title mismatch.")
		assert_eq(subtitle_label.text, str(case_data["subtitle"]), "Mode subtitle mismatch.")
		assert_eq(time_label.text, str(case_data["expected_time"]), "Formatted duration mismatch.")
		var card_min: Vector2 = card_panel.get_combined_minimum_size()
		assert_lte(card_min.x, inner_width, "VictoryOverlay CardPanel min width must fit within 672px (%s)." % str(case_data["title"]))
		assert_lte(card_min.y, inner_height, "VictoryOverlay CardPanel min height must fit within 1208px (%s)." % str(case_data["title"]))
		var title_w: float = title_font_check.get_string_size(title_label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, title_fs).x
		assert_lte(title_w, card_inner_w, "Outcome title '%s' must fit cleanly without wrapping/clipping." % title_label.text)
		var time_w: float = time_font_check.get_string_size(time_label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, time_fs).x
		assert_lte(time_w, card_inner_w, "Time label '%s' must fit cleanly without clipping." % time_label.text)

	var buttons_vbox: VBoxContainer = overlay.get_node_or_null(content_base + "/ButtonsVBox") as VBoxContainer
	var buttons: Array[Button] = [play_again_btn, admire_btn, stats_btn, menu_btn]
	assert_not_null(buttons_vbox, "ButtonsVBox must exist to stack buttons without overlap.")
	if buttons_vbox != null:
		assert_gte(buttons_vbox.get_theme_constant("separation"), 12, "ButtonsVBox must separate buttons cleanly.")
	var sum_btn_heights: float = 0.0
	for btn: Button in buttons:
		sum_btn_heights += btn.get_combined_minimum_size().y
	assert_lte(sum_btn_heights, inner_height, "Stacked action buttons must fit cleanly inside safe area.")

	_assert_no_forbidden_dashes_recursive(overlay, "VictoryOverlay")


func test_victory_overlay_actions_statistics_and_no_save_resurrection() -> void:
	var mock_save: MockSaveManager = MockSaveManager.new()
	mock_save.name = "SaveManager"
	test_root_window.add_child(mock_save)
	_active_nodes.append(mock_save)

	var overlay: VictoryOverlay = _mount_scene(VICTORY_SCENE_PATH) as VictoryOverlay
	if overlay == null:
		return

	var mock_tm: MockTimeManager = MockTimeManager.new()
	var mock_stats_screen: MockStatisticsScreen = MockStatisticsScreen.new()
	_active_nodes.append(mock_tm)
	_active_nodes.append(mock_stats_screen)
	test_root_window.add_child(mock_stats_screen)
	overlay.set_managers(mock_tm, mock_stats_screen)

	var play_again_count: Array[int] = [0]
	var menu_count: Array[int] = [0]
	var stats_tabs: Array[String] = []
	overlay.play_again_requested.connect(func() -> void: play_again_count[0] += 1)
	overlay.main_menu_requested.connect(func() -> void: menu_count[0] += 1)
	overlay.statistics_requested.connect(func(tab_key: String) -> void: stats_tabs.append(tab_key))

	var content_base: String = "SafeAreaLayout/CardCenter/CardPanel/ContentVBox/ButtonsVBox"
	var play_again_btn: Button = overlay.get_node_or_null(content_base + "/PlayAgainButton") as Button
	var stats_btn: Button = overlay.get_node_or_null(content_base + "/StatisticsButton") as Button
	var menu_btn: Button = overlay.get_node_or_null(content_base + "/MainMenuButton") as Button

	for tab_key: String in ["easy", "medium", "hard", "expert", "pass_and_play"]:
		overlay.open_victory("VICTORY!", "MODE", 65, tab_key)
		stats_btn.pressed.emit()
		assert_eq(mock_stats_screen.last_tab, tab_key, "StatisticsScreen must open on tab '%s'." % tab_key)
		assert_true(mock_stats_screen.visible, "StatisticsScreen must become visible.")
		mock_stats_screen.close_modal()

	assert_eq(stats_tabs.size(), 5, "statistics_requested must emit for all 5 tabs.")
	assert_eq(stats_tabs[0], "easy", "First tab must be easy.")
	assert_eq(stats_tabs[4], "pass_and_play", "Last tab must be pass_and_play.")

	# Unknown stats tab key must fall back cleanly to 'easy'.
	overlay.open_victory("VICTORY!", "VS. AI", 12, "not_a_real_tab")
	stats_btn.pressed.emit()
	assert_eq(mock_stats_screen.last_tab, "easy", "Unknown tab key must default to 'easy'.")
	mock_stats_screen.close_modal()

	# Escape on modal card (not admiring) must not close VictoryOverlay.
	overlay.open_victory("VICTORY!", "VS. AI - HARD", 90, "hard")
	overlay._unhandled_input(_make_ui_cancel_event())
	assert_true(overlay.visible, "Escape must not dismiss VictoryOverlay card view.")

	# Main Menu emits main_menu_requested without flushing SaveManager.
	menu_btn.pressed.emit()
	assert_eq(menu_count[0], 1, "MainMenuButton must emit main_menu_requested.")
	assert_eq(mock_save.flush_calls, 0, "VictoryOverlay MainMenuButton must never flush or resurrect cleared saves.")

	# Play Again hides overlay and emits play_again_requested.
	play_again_btn.pressed.emit()
	assert_false(overlay.visible, "PlayAgainButton must close VictoryOverlay.")
	assert_eq(play_again_count[0], 1, "PlayAgainButton must emit play_again_requested.")
	assert_eq(mock_tm.resume_calls, 0, "VictoryOverlay must never resume TimeManager.")


func test_victory_overlay_lazy_statistics_screen_real_scene() -> void:
	var mock_stats_mgr: MockStatsManager = MockStatsManager.new()
	mock_stats_mgr.name = "StatsManager"
	test_root_window.add_child(mock_stats_mgr)
	_active_nodes.append(mock_stats_mgr)

	var overlay: VictoryOverlay = _mount_scene(VICTORY_SCENE_PATH) as VictoryOverlay
	if overlay == null:
		return

	overlay.open_victory("DRAW!", "VS. AI - EXPERT", 180, "expert")
	var stats_btn: Button = overlay.get_node_or_null("SafeAreaLayout/CardCenter/CardPanel/ContentVBox/ButtonsVBox/StatisticsButton") as Button
	stats_btn.pressed.emit()

	var stats_child: StatisticsScreen = null
	for child: Node in overlay.get_children():
		if child is StatisticsScreen:
			stats_child = child as StatisticsScreen
			break
	assert_not_null(stats_child, "VictoryOverlay must lazily instantiate StatisticsScreen when uninjected.")
	if stats_child != null:
		assert_true(stats_child.visible, "Lazy StatisticsScreen must open visibly.")
		assert_eq(stats_child.get_active_tab(), "expert", "Lazy StatisticsScreen must pre-select 'expert'.")
		stats_child.close_modal()
		assert_false(stats_child.visible, "Closing StatisticsScreen must hide it cleanly.")
		assert_true(overlay.visible, "Closing StatisticsScreen must leave VictoryOverlay visible.")


func test_victory_overlay_admire_mode_round_trip_and_board_clearance() -> void:
	var host: MarginContainer = _create_host(Vector2(720.0, 1280.0))

	var board_packed: PackedScene = load(BOARD_SCENE_PATH) as PackedScene
	assert_not_null(board_packed, "Board scene must load for clearance verification.")
	var board_center: CenterContainer = CenterContainer.new()
	board_center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	board_center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	host.add_child(board_center)
	var board_ui: BoardUI = board_packed.instantiate() as BoardUI
	board_ui.custom_minimum_size = Vector2(672.0, 672.0)
	board_center.add_child(board_ui)

	var victory_packed: PackedScene = load(VICTORY_SCENE_PATH) as PackedScene
	var overlay: VictoryOverlay = victory_packed.instantiate() as VictoryOverlay
	host.add_child(overlay)

	var mock_stats_screen: MockStatisticsScreen = MockStatisticsScreen.new()
	test_root_window.add_child(mock_stats_screen)
	_active_nodes.append(mock_stats_screen)
	overlay.set_managers(null, mock_stats_screen)

	_call_ready_recursive(host)
	_force_layout_sort(host)

	var admire_emits: Array[int] = [0]
	overlay.admire_board_requested.connect(func() -> void: admire_emits[0] += 1)

	var backdrop: ColorRect = overlay.get_node_or_null("Backdrop") as ColorRect
	var safe_area: SafeAreaLayout = overlay.get_node_or_null("SafeAreaLayout") as SafeAreaLayout
	var card_center: CenterContainer = overlay.get_node_or_null("SafeAreaLayout/CardCenter") as CenterContainer
	var card_panel: PanelContainer = overlay.get_node_or_null("SafeAreaLayout/CardCenter/CardPanel") as PanelContainer
	var admire_strip: VBoxContainer = overlay.get_node_or_null("SafeAreaLayout/AdmireStrip") as VBoxContainer
	var admire_btn: Button = overlay.get_node_or_null("SafeAreaLayout/CardCenter/CardPanel/ContentVBox/ButtonsVBox/AdmireBoardButton") as Button
	var restore_btn: Button = overlay.get_node_or_null("SafeAreaLayout/AdmireStrip/RestoreButton") as Button

	overlay.open_victory("VICTORY!", "VS. AI - HARD", 245, "hard")
	admire_btn.pressed.emit()
	_force_layout_sort(host)

	assert_eq(admire_emits[0], 1, "AdmireBoardButton must emit admire_board_requested once.")
	assert_true(overlay.is_admiring_board(), "Overlay must report admiring board state.")
	assert_false(backdrop.visible, "Backdrop must hide in Admire Mode.")
	assert_false(card_center.visible, "CardCenter must hide in Admire Mode.")
	assert_false(card_panel.visible, "CardPanel must hide in Admire Mode.")
	assert_true(admire_strip.visible, "AdmireStrip must show in Admire Mode.")
	assert_true(restore_btn.visible, "RestoreButton must show in Admire Mode.")
	assert_eq(overlay.mouse_filter, Control.MOUSE_FILTER_IGNORE, "Root must ignore mouse input in Admire Mode.")
	assert_eq(safe_area.mouse_filter, Control.MOUSE_FILTER_IGNORE, "SafeAreaLayout must ignore mouse input.")
	assert_eq(card_center.mouse_filter, Control.MOUSE_FILTER_IGNORE, "CardCenter must ignore mouse input.")
	assert_eq(admire_strip.mouse_filter, Control.MOUSE_FILTER_IGNORE, "AdmireStrip must ignore mouse input.")

	assert_eq(admire_strip.alignment, BoxContainer.ALIGNMENT_END, "AdmireStrip must align RestoreButton to the bottom.")
	assert_eq(restore_btn.size_flags_horizontal, Control.SIZE_SHRINK_CENTER, "RestoreButton must center horizontally.")
	var restore_min: Vector2 = restore_btn.get_combined_minimum_size()
	assert_gte(restore_min.x, 440.0, "RestoreButton width must be >= 440.")
	assert_gte(restore_min.y, 84.0, "RestoreButton height must be >= 84.")

	var viewport_size: Vector2 = Vector2(720.0, 1280.0)
	var board_metrics: Dictionary = BoardUI.calculate_board_layout(Vector2(672.0, 1232.0))
	var board_side: float = float(board_metrics["board_side"])
	var board_bottom_y: float = (viewport_size.y + board_side) * 0.5
	var restore_rect: Rect2 = Rect2(
		Vector2(
			(viewport_size.x - restore_min.x) * 0.5,
			viewport_size.y - float(safe_area.base_margin_bottom) - restore_min.y
		),
		restore_min
	)
	var board_rect: Rect2 = Rect2(Vector2((viewport_size.x - board_side) * 0.5, (viewport_size.y - board_side) * 0.5), Vector2(board_side, board_side))
	assert_approx(restore_rect.get_center().x, 360.0, 2.0, "RestoreButton must be horizontally centered at 720px.")
	assert_gt(restore_rect.position.y, board_bottom_y, "RestoreButton must sit strictly below the centered 9x9 BoardUI.")
	assert_false(restore_rect.intersects(board_rect), "RestoreButton must not overlap BoardUI.")
	_assert_rect_inside(restore_rect, Rect2(Vector2.ZERO, viewport_size), "RestoreButton")

	# Pressing Escape while StatisticsScreen is open on top must delegate cleanly.
	mock_stats_screen.open_modal("hard")
	overlay._unhandled_input(_make_ui_cancel_event())
	assert_true(overlay.is_admiring_board(), "Escape must delegate while StatisticsScreen is open.")
	overlay._notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	assert_true(overlay.is_admiring_board(), "Android Back must delegate while StatisticsScreen is open.")
	mock_stats_screen.close_modal()

	# Pressing RestoreButton restores the modal card.
	restore_btn.pressed.emit()
	assert_false(overlay.is_admiring_board(), "RestoreButton must exit Admire Mode.")
	assert_true(backdrop.visible, "Backdrop must restore.")
	assert_true(card_center.visible, "CardCenter must restore.")
	assert_true(card_panel.visible, "CardPanel must restore.")
	assert_false(restore_btn.visible, "RestoreButton must hide after restore.")
	assert_eq(overlay.mouse_filter, Control.MOUSE_FILTER_STOP, "Root must stop mouse input again.")

	# Pressing Escape while in Admire Mode also restores the modal card.
	overlay.enter_admire_mode()
	overlay.enter_admire_mode()
	assert_eq(admire_emits[0], 2, "Re-entering Admire Mode while already active must not double-emit.")
	overlay._unhandled_input(_make_ui_cancel_event())
	assert_false(overlay.is_admiring_board(), "Escape in Admire Mode must restore modal card.")
	assert_true(card_panel.visible, "CardPanel must be visible after Escape restore.")

	# Pressing Android Back while in Admire Mode also restores the modal card.
	overlay.enter_admire_mode()
	overlay._notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	assert_false(overlay.is_admiring_board(), "Android Back in Admire Mode must restore modal card.")


func test_victory_overlay_entrance_state_headless_and_admire_interrupt() -> void:
	var overlay: VictoryOverlay = _mount_scene(VICTORY_SCENE_PATH) as VictoryOverlay
	if overlay == null:
		return

	var backdrop: ColorRect = overlay.get_node_or_null("Backdrop") as ColorRect
	var card_panel: PanelContainer = overlay.get_node_or_null("SafeAreaLayout/CardCenter/CardPanel") as PanelContainer
	assert_not_null(backdrop, "Backdrop must exist.")
	assert_not_null(card_panel, "CardPanel must exist.")
	if backdrop == null or card_panel == null:
		return

	assert_approx(VictoryOverlay.ENTRANCE_DURATION, 0.20, 0.02, "Entrance duration must sit in ~0.18s-0.22s.")
	assert_approx(VictoryOverlay.CARD_ENTRANCE_START_SCALE, 0.92, 0.01, "Card entrance starts at 0.92 scale.")

	# Detached headless open_victory snaps cleanly without starting an orphan tween.
	overlay.open_victory("VICTORY!", "VS. AI - HARD", 125, "hard")
	assert_true(overlay.visible, "open_victory must show overlay.")
	assert_false(overlay.is_entrance_animating(), "Detached headless open_victory must not retain an active tween.")
	assert_approx(backdrop.modulate.a, 1.0, 0.001, "Detached Backdrop modulate.a snaps to 1.0.")
	assert_approx(backdrop.color.a, VictoryOverlay.BACKDROP_ALPHA, 0.001, "Backdrop base color alpha stays 0.92.")
	assert_eq(card_panel.scale, Vector2.ONE, "Detached CardPanel scale snaps to Vector2.ONE.")
	assert_approx(card_panel.modulate.a, 1.0, 0.001, "Detached CardPanel modulate.a snaps to 1.0.")

	# Transitioning into and out of Admire Board preserves resting entrance values.
	overlay.enter_admire_mode()
	assert_true(overlay.is_admiring_board(), "Must enter Admire Board mode cleanly.")
	assert_false(overlay.is_entrance_animating(), "Entering Admire Mode must stop any entrance animation.")
	assert_false(backdrop.visible, "Backdrop hides in Admire Mode.")
	assert_false(card_panel.visible, "CardPanel hides in Admire Mode.")
	overlay.exit_admire_mode()
	assert_false(overlay.is_admiring_board(), "Must exit Admire Board mode cleanly.")
	assert_true(backdrop.visible, "Backdrop restores after Admire Mode.")
	assert_true(card_panel.visible, "CardPanel restores after Admire Mode.")
	assert_approx(backdrop.modulate.a, 1.0, 0.001, "Backdrop modulate.a stays 1.0 on restore.")
	assert_eq(card_panel.scale, Vector2.ONE, "CardPanel scale stays Vector2.ONE on restore.")
	assert_approx(card_panel.modulate.a, 1.0, 0.001, "CardPanel modulate.a stays 1.0 on restore.")

	# close_overlay snaps resting values cleanly for subsequent re-opens.
	overlay.close_overlay()
	assert_false(overlay.visible, "close_overlay hides VictoryOverlay.")
	assert_false(overlay.is_entrance_animating(), "close_overlay stops any active entrance tween.")
	assert_eq(card_panel.scale, Vector2.ONE, "CardPanel scale stays Vector2.ONE after close.")
