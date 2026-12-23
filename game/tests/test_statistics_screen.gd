extends "res://tests/test_base.gd"

## Unit tests for StatisticsScreen layout, opaque backdrop, bundled Web/HTML5
## font fallbacks, 5-tab segregation, integer coercion, headless autoload lookup,
## live stats_updated updates, and dismissal flows.

const STATS_SCENE_PATH: String = "res://scenes/statistics_screen.tscn"
const STATS_SCRIPT_PATH: String = "res://scripts/statistics_screen.gd"
const REQUIRED_SYMBOLS: Array[String] = ["✕", "•", "&", "%", "-", ":"]


class MockStatsManager extends Node:
	signal stats_updated(bucket_key: String, bucket_stats: Dictionary)

	var ai_buckets: Dictionary = {}
	var pass_play_bucket: Dictionary = {
		"games_played": 0,
		"x_wins": 0,
		"o_wins": 0,
		"draws": 0,
	}
	var ai_query_count: int = 0
	var pp_query_count: int = 0

	func _init() -> void:
		for diff: String in ["easy", "medium", "hard", "expert"]:
			ai_buckets[diff] = {
				"games_played": 0,
				"wins": 0,
				"losses": 0,
				"draws": 0,
				"win_rate_percent": 0,
				"current_streak": 0,
				"best_streak": 0,
				"fastest_win_seconds": 0,
			}

	func get_ai_stats(difficulty: String) -> Dictionary:
		ai_query_count += 1
		var key: String = difficulty.strip_edges().to_lower()
		var bucket: Variant = ai_buckets.get(key, null)
		if bucket is Dictionary:
			return (bucket as Dictionary).duplicate(true)
		return {}

	func get_pass_and_play_stats() -> Dictionary:
		pp_query_count += 1
		return pass_play_bucket.duplicate(true)

	func push_update(bucket_key: String, bucket_stats: Dictionary) -> void:
		if bucket_key == "pass_and_play":
			pass_play_bucket = bucket_stats.duplicate(true)
		else:
			ai_buckets[bucket_key] = bucket_stats.duplicate(true)
		stats_updated.emit(bucket_key, bucket_stats.duplicate(true))


var _active_nodes: Array[Node] = []


func after_each() -> void:
	for node: Node in _active_nodes:
		if node != null and is_instance_valid(node):
			node.free()
	_active_nodes.clear()


func _instantiate_detached() -> StatisticsScreen:
	assert_file_exists(STATS_SCENE_PATH, "StatisticsScreen scene must exist.")
	assert_file_exists(STATS_SCRIPT_PATH, "StatisticsScreen script must exist.")
	assert_true(ResourceLoader.exists(STATS_SCENE_PATH), "ResourceLoader must locate statistics_screen.tscn.")
	var packed: PackedScene = load(STATS_SCENE_PATH) as PackedScene
	assert_not_null(packed, "StatisticsScreen PackedScene must load cleanly.")
	if packed == null:
		return null
	var screen: StatisticsScreen = packed.instantiate() as StatisticsScreen
	assert_not_null(screen, "Scene root must instantiate as StatisticsScreen.")
	if screen == null:
		return null
	_active_nodes.append(screen)
	return screen


func _mount_screen(viewport_size: Vector2 = Vector2(720.0, 1280.0)) -> StatisticsScreen:
	var host: MarginContainer = MarginContainer.new()
	host.add_theme_constant_override("margin_left", 0)
	host.add_theme_constant_override("margin_top", 0)
	host.add_theme_constant_override("margin_right", 0)
	host.add_theme_constant_override("margin_bottom", 0)
	host.size = viewport_size
	test_root_window.add_child(host)
	_active_nodes.append(host)

	var packed: PackedScene = load(STATS_SCENE_PATH) as PackedScene
	assert_not_null(packed, "StatisticsScreen PackedScene must load cleanly.")
	if packed == null:
		return null
	var screen: StatisticsScreen = packed.instantiate() as StatisticsScreen
	assert_not_null(screen, "Scene root must instantiate as StatisticsScreen.")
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

	for sym: String in REQUIRED_SYMBOLS:
		assert_true(
			font.has_char(ord(sym)),
			"%s must support symbol '%s' (U+%04X)." % [label, sym, ord(sym)]
		)


func _assert_font_supports_text(font: Font, text_value: String, label: String) -> void:
	if font == null:
		return
	for i: int in range(text_value.length()):
		var ch: String = text_value.substr(i, 1)
		if ch == " " or ch == "\n" or ch == "\t" or ch == "\r":
			continue
		var code_point: int = ord(ch)
		assert_true(
			font.has_char(code_point),
			"%s must support char '%s' (U+%04X)." % [label, ch, code_point]
		)


func _get_card_value(screen: StatisticsScreen, card_path: String) -> String:
	var lbl: Label = screen.get_node_or_null(card_path + "/CardVBox/MetricValue") as Label
	assert_not_null(lbl, "Missing MetricValue label at %s." % card_path)
	return lbl.text if lbl != null else ""


func _get_card_title(screen: StatisticsScreen, card_path: String) -> String:
	var lbl: Label = screen.get_node_or_null(card_path + "/CardVBox/MetricLabel") as Label
	assert_not_null(lbl, "Missing MetricLabel at %s." % card_path)
	return lbl.text if lbl != null else ""


func test_scene_layout_opaque_backdrop_and_safe_area() -> void:
	var screen: StatisticsScreen = _mount_screen(Vector2(720.0, 1280.0))
	if screen == null:
		return

	assert_false(screen.visible, "StatisticsScreen must start hidden when instanced.")
	_assert_full_rect(screen, "StatisticsScreen")
	assert_eq(screen.mouse_filter, Control.MOUSE_FILTER_STOP, "Root must stop mouse input.")

	var backdrop: ColorRect = screen.get_node_or_null("Backdrop") as ColorRect
	assert_not_null(backdrop, "Backdrop ColorRect must exist.")
	if backdrop != null:
		_assert_full_rect(backdrop, "Backdrop")
		assert_eq(backdrop.mouse_filter, Control.MOUSE_FILTER_STOP, "Backdrop must stop mouse input.")
		assert_eq(backdrop.color, ThemeConstants.COLOR_BG_DARK, "Backdrop must match COLOR_BG_DARK (#121212).")
		assert_approx(backdrop.color.a, 1.0, 0.0001, "Backdrop must be 100% opaque.")

	var safe_area: SafeAreaLayout = screen.get_node_or_null("SafeAreaLayout") as SafeAreaLayout
	assert_not_null(safe_area, "SafeAreaLayout must exist.")
	if safe_area != null:
		assert_eq(safe_area.base_margin_left, 24, "SafeAreaLayout base_margin_left must be 24.")
		assert_eq(safe_area.base_margin_right, 24, "SafeAreaLayout base_margin_right must be 24.")
		assert_eq(safe_area.base_margin_top, 36, "SafeAreaLayout base_margin_top must be 36.")
		assert_eq(safe_area.base_margin_bottom, 36, "SafeAreaLayout base_margin_bottom must be 36.")

	var base: String = "SafeAreaLayout/ContentVBox"
	var spacer: Control = screen.get_node_or_null(base + "/HeaderRow/HeaderSpacer") as Control
	var title_label: Label = screen.get_node_or_null(base + "/HeaderRow/TitleLabel") as Label
	var close_btn: Button = screen.get_node_or_null(base + "/HeaderRow/CloseButton") as Button
	var sep: HSeparator = screen.get_node_or_null(base + "/HeaderSeparator") as HSeparator
	var bottom_close: Button = screen.get_node_or_null(base + "/BottomCloseButton") as Button

	assert_not_null(spacer, "HeaderSpacer must exist.")
	if spacer != null:
		assert_approx(spacer.custom_minimum_size.x, 64.0, 0.1, "HeaderSpacer width must be 64.")
		assert_approx(spacer.custom_minimum_size.y, 64.0, 0.1, "HeaderSpacer height must be 64.")

	assert_not_null(title_label, "TitleLabel must exist.")
	if title_label != null:
		assert_eq(title_label.text, "STATISTICS", "TitleLabel text must be STATISTICS.")
		assert_eq(title_label.horizontal_alignment, HORIZONTAL_ALIGNMENT_CENTER, "TitleLabel must be centered.")
		assert_eq(title_label.get_theme_font_size("font_size"), 48, "TitleLabel font size must be 48.")

	assert_not_null(close_btn, "CloseButton must exist.")
	if close_btn != null:
		assert_eq(close_btn.text, "✕", "CloseButton must display U+2715 close glyph.")
		assert_approx(close_btn.custom_minimum_size.x, 64.0, 0.1, "CloseButton min width must be 64.")
		assert_approx(close_btn.custom_minimum_size.y, 64.0, 0.1, "CloseButton min height must be 64.")
		assert_eq(close_btn.size_flags_vertical, Control.SIZE_SHRINK_CENTER, "CloseButton must stay vertically centered as a 64x64 square.")

	assert_not_null(sep, "HeaderSeparator must exist.")
	if sep != null:
		var sep_style: StyleBoxLine = sep.get_theme_stylebox("separator") as StyleBoxLine
		assert_not_null(sep_style, "HeaderSeparator must use StyleBoxLine.")
		if sep_style != null:
			_assert_color_approx(sep_style.color, ThemeConstants.COLOR_FOREGROUND, "HeaderSeparator color")
			assert_eq(sep_style.thickness, 2, "HeaderSeparator thickness must be 2.")

	assert_not_null(bottom_close, "BottomCloseButton must exist.")
	if bottom_close != null:
		assert_eq(bottom_close.text, "Close", "BottomCloseButton text must be Close.")
		assert_approx(bottom_close.custom_minimum_size.y, 76.0, 0.1, "BottomCloseButton height must be 76.")


func test_bundled_fonts_embolden_and_symbol_coverage() -> void:
	var screen: StatisticsScreen = _mount_screen(Vector2(720.0, 1280.0))
	if screen == null:
		return

	var base: String = "SafeAreaLayout/ContentVBox"
	var title_label: Label = screen.get_node_or_null(base + "/HeaderRow/TitleLabel") as Label
	var close_btn: Button = screen.get_node_or_null(base + "/HeaderRow/CloseButton") as Button
	var bottom_close: Button = screen.get_node_or_null(base + "/BottomCloseButton") as Button
	var bucket_title: Label = screen.get_node_or_null(base + "/MetricsArea/BucketTitleLabel") as Label

	if title_label != null:
		var tf: Font = title_label.get_theme_font("font")
		_assert_font_fallbacks(tf, "TitleLabel font")
		assert_approx((tf as FontVariation).variation_embolden, 0.45, 0.001, "TitleLabel embolden must be 0.45.")
		_assert_font_supports_text(tf, title_label.text, "TitleLabel")

	if close_btn != null:
		var cf: Font = close_btn.get_theme_font("font")
		_assert_font_fallbacks(cf, "CloseButton font")
		assert_true(cf.has_char(ord("✕")), "CloseButton font must support '✕'.")

	if bottom_close != null:
		var bf: Font = bottom_close.get_theme_font("font")
		_assert_font_fallbacks(bf, "BottomCloseButton font")
		_assert_font_supports_text(bf, bottom_close.text, "BottomCloseButton")

	if bucket_title != null:
		var btf: Font = bucket_title.get_theme_font("font")
		_assert_font_fallbacks(btf, "BucketTitleLabel font")
		assert_approx((btf as FontVariation).variation_embolden, 0.45, 0.001, "BucketTitleLabel embolden must be 0.45.")
		_assert_font_supports_text(btf, bucket_title.text, "BucketTitleLabel")

	for btn_name: String in ["EasyTabButton", "MediumTabButton", "HardTabButton", "ExpertTabButton", "PassAndPlayTabButton"]:
		var tab_btn: Button = screen.get_node_or_null(base + "/ModeTabBar/" + btn_name) as Button
		assert_not_null(tab_btn, "Tab button '%s' must exist." % btn_name)
		if tab_btn != null:
			var tab_font: Font = tab_btn.get_theme_font("font")
			_assert_font_fallbacks(tab_font, btn_name + " font")
			_assert_font_supports_text(tab_font, tab_btn.text, btn_name)

	var ai_grid: GridContainer = screen.get_node_or_null(base + "/MetricsArea/AIMetricsGrid") as GridContainer
	var pp_grid: GridContainer = screen.get_node_or_null(base + "/MetricsArea/PassPlayMetricsGrid") as GridContainer
	for grid: GridContainer in [ai_grid, pp_grid]:
		assert_not_null(grid, "Metric grid must exist.")
		if grid == null:
			continue
		for card_node: Node in grid.get_children():
			var card: PanelContainer = card_node as PanelContainer
			assert_not_null(card, "Grid child must be PanelContainer.")
			if card == null:
				continue
			var panel_sb: StyleBoxFlat = card.get_theme_stylebox("panel") as StyleBoxFlat
			assert_not_null(panel_sb, "%s panel must be StyleBoxFlat." % card.name)
			if panel_sb != null:
				_assert_color_approx(panel_sb.bg_color, ThemeConstants.COLOR_PANEL_BG, "%s bg_color" % card.name)
				_assert_color_approx(panel_sb.border_color, ThemeConstants.COLOR_FOREGROUND, "%s border_color" % card.name)
			var m_label: Label = card.get_node_or_null("CardVBox/MetricLabel") as Label
			var m_value: Label = card.get_node_or_null("CardVBox/MetricValue") as Label
			assert_not_null(m_label, "%s MetricLabel must exist." % card.name)
			assert_not_null(m_value, "%s MetricValue must exist." % card.name)
			if m_label != null:
				var lf: Font = m_label.get_theme_font("font")
				_assert_font_fallbacks(lf, "%s MetricLabel font" % card.name)
				_assert_font_supports_text(lf, m_label.text, "%s MetricLabel" % card.name)
				_assert_color_approx(m_label.get_theme_color("font_color"), ThemeConstants.COLOR_TEXT_MUTED, "%s MetricLabel color" % card.name)
			if m_value != null:
				var vf: Font = m_value.get_theme_font("font")
				_assert_font_fallbacks(vf, "%s MetricValue font" % card.name)
				assert_approx((vf as FontVariation).variation_embolden, 0.45, 0.001, "%s MetricValue embolden must be 0.45." % card.name)
				_assert_font_supports_text(vf, m_value.text, "%s MetricValue" % card.name)
				_assert_color_approx(m_value.get_theme_color("font_color"), ThemeConstants.COLOR_FOREGROUND, "%s MetricValue color" % card.name)


func test_tab_switching_visibility_styles_and_headless_detached() -> void:
	# Verify tab switching works cleanly before entering tree as well.
	var detached: StatisticsScreen = _instantiate_detached()
	if detached != null:
		detached.select_tab("expert")
		assert_eq(detached.get_active_tab(), "expert", "Detached select_tab('expert') must update active tab.")
		detached.select_tab("pass_and_play")
		assert_eq(detached.get_active_tab(), "pass_and_play", "Detached select_tab('pass_and_play') must update active tab.")
		detached.select_tab("unknown_bucket")
		assert_eq(detached.get_active_tab(), "pass_and_play", "Unknown tab key must preserve current tab.")

	var screen: StatisticsScreen = _mount_screen(Vector2(720.0, 1280.0))
	if screen == null:
		return

	var base: String = "SafeAreaLayout/ContentVBox"
	var ai_grid: GridContainer = screen.get_node_or_null(base + "/MetricsArea/AIMetricsGrid") as GridContainer
	var pp_grid: GridContainer = screen.get_node_or_null(base + "/MetricsArea/PassPlayMetricsGrid") as GridContainer
	var bucket_title: Label = screen.get_node_or_null(base + "/MetricsArea/BucketTitleLabel") as Label

	assert_eq(ai_grid.columns, 2, "AIMetricsGrid must use 2 columns.")
	assert_eq(ai_grid.get_child_count(), 8, "AIMetricsGrid must contain 8 metric cards.")
	assert_eq(pp_grid.columns, 2, "PassPlayMetricsGrid must use 2 columns.")
	assert_eq(pp_grid.get_child_count(), 4, "PassPlayMetricsGrid must contain 4 metric cards.")

	var expected_ai_titles: Array[String] = [
		"Games Played",
		"Wins",
		"Losses",
		"Draws",
		"Win Rate",
		"Current Streak",
		"Best Streak",
		"Fastest Win",
	]
	for i: int in range(expected_ai_titles.size()):
		var card: Node = ai_grid.get_child(i)
		var lbl: Label = card.get_node_or_null("CardVBox/MetricLabel") as Label
		assert_eq(lbl.text, expected_ai_titles[i], "AI metric card %d title mismatch." % i)

	var expected_pp_titles: Array[String] = [
		"Games Played",
		"X Wins",
		"O Wins",
		"Draws",
	]
	for i: int in range(expected_pp_titles.size()):
		var card: Node = pp_grid.get_child(i)
		var lbl: Label = card.get_node_or_null("CardVBox/MetricLabel") as Label
		assert_eq(lbl.text, expected_pp_titles[i], "Pass & Play metric card %d title mismatch." % i)

	var tab_specs: Array[Dictionary] = [
		{"key": "easy", "btn": "EasyTabButton", "header": "VS. AI • EASY", "is_pp": false},
		{"key": "medium", "btn": "MediumTabButton", "header": "VS. AI • MEDIUM", "is_pp": false},
		{"key": "hard", "btn": "HardTabButton", "header": "VS. AI • HARD", "is_pp": false},
		{"key": "expert", "btn": "ExpertTabButton", "header": "VS. AI • EXPERT", "is_pp": false},
		{"key": "pass_and_play", "btn": "PassAndPlayTabButton", "header": "PASS & PLAY • LOCAL", "is_pp": true},
	]

	for spec: Dictionary in tab_specs:
		var key: String = str(spec["key"])
		var btn: Button = screen.get_node_or_null(base + "/ModeTabBar/" + str(spec["btn"])) as Button
		btn.pressed.emit()
		assert_eq(screen.get_active_tab(), key, "Tab button press must activate '%s'." % key)
		assert_eq(bucket_title.text, str(spec["header"]), "Bucket title mismatch for '%s'." % key)
		var is_pp: bool = bool(spec["is_pp"])
		assert_eq(ai_grid.visible, not is_pp, "AIMetricsGrid visibility mismatch on '%s'." % key)
		assert_eq(pp_grid.visible, is_pp, "PassPlayMetricsGrid visibility mismatch on '%s'." % key)

		var active_sb: StyleBoxFlat = btn.get_theme_stylebox("normal") as StyleBoxFlat
		_assert_color_approx(active_sb.bg_color, ThemeConstants.COLOR_BUTTON_HOVER, "Active tab '%s' bg" % key)
		_assert_color_approx(active_sb.border_color, ThemeConstants.COLOR_FOREGROUND, "Active tab '%s' border" % key)
		_assert_color_approx(btn.get_theme_color("font_color"), ThemeConstants.COLOR_FOREGROUND, "Active tab '%s' font" % key)

		for other_spec: Dictionary in tab_specs:
			var other_key: String = str(other_spec["key"])
			if other_key == key:
				continue
			var other_btn: Button = screen.get_node_or_null(base + "/ModeTabBar/" + str(other_spec["btn"])) as Button
			var inactive_sb: StyleBoxFlat = other_btn.get_theme_stylebox("normal") as StyleBoxFlat
			_assert_color_approx(inactive_sb.bg_color, ThemeConstants.COLOR_BUTTON_NORMAL, "Inactive tab '%s' bg" % other_key)
			_assert_color_approx(inactive_sb.border_color, ThemeConstants.COLOR_TEXT_MUTED, "Inactive tab '%s' border" % other_key)
			_assert_color_approx(other_btn.get_theme_color("font_color"), ThemeConstants.COLOR_TEXT_MUTED, "Inactive tab '%s' font" % other_key)


func test_zeroed_defaults_populated_formatting_and_float_coercion() -> void:
	var screen: StatisticsScreen = _mount_screen(Vector2(720.0, 1280.0))
	if screen == null:
		return

	var mock: MockStatsManager = MockStatsManager.new()
	_active_nodes.append(mock)
	screen.set_managers(mock)

	var ai_base: String = "SafeAreaLayout/ContentVBox/MetricsArea/AIMetricsGrid"
	var pp_base: String = "SafeAreaLayout/ContentVBox/MetricsArea/PassPlayMetricsGrid"

	# Zeroed defaults on Easy.
	screen.select_tab("easy")
	assert_eq(_get_card_value(screen, ai_base + "/GamesPlayedCard"), "0", "Default games played must be '0'.")
	assert_eq(_get_card_value(screen, ai_base + "/WinsCard"), "0", "Default wins must be '0'.")
	assert_eq(_get_card_value(screen, ai_base + "/LossesCard"), "0", "Default losses must be '0'.")
	assert_eq(_get_card_value(screen, ai_base + "/DrawsCard"), "0", "Default draws must be '0'.")
	assert_eq(_get_card_value(screen, ai_base + "/WinRateCard"), "0%", "Default win rate must be '0%'.")
	assert_eq(_get_card_value(screen, ai_base + "/CurrentStreakCard"), "0", "Default current streak must be '0'.")
	assert_eq(_get_card_value(screen, ai_base + "/BestStreakCard"), "0", "Default best streak must be '0'.")
	assert_eq(_get_card_value(screen, ai_base + "/FastestWinCard"), "--:--", "Default fastest win must be '--:--'.")

	# Float-typed dictionary values (simulating raw JSON.parse_string output) with MM:SS time.
	mock.ai_buckets["hard"] = {
		"games_played": 5.0,
		"wins": 3.0,
		"losses": 1.0,
		"draws": 1.0,
		"win_rate_percent": 60.0,
		"current_streak": 2.0,
		"best_streak": 3.0,
		"fastest_win_seconds": 125.0,
	}
	screen.select_tab("hard")
	assert_eq(_get_card_value(screen, ai_base + "/GamesPlayedCard"), "5", "Float 5.0 must render as '5'.")
	assert_eq(_get_card_value(screen, ai_base + "/WinsCard"), "3", "Float 3.0 must render as '3'.")
	assert_eq(_get_card_value(screen, ai_base + "/LossesCard"), "1", "Float 1.0 must render as '1'.")
	assert_eq(_get_card_value(screen, ai_base + "/DrawsCard"), "1", "Float 1.0 must render as '1'.")
	assert_eq(_get_card_value(screen, ai_base + "/WinRateCard"), "60%", "Float 60.0 must render as '60%'.")
	assert_eq(_get_card_value(screen, ai_base + "/CurrentStreakCard"), "2", "Float 2.0 must render as '2'.")
	assert_eq(_get_card_value(screen, ai_base + "/BestStreakCard"), "3", "Float 3.0 must render as '3'.")
	assert_eq(_get_card_value(screen, ai_base + "/FastestWinCard"), "02:05", "125s must format as '02:05'.")

	# Hour+ fastest win formatting on Expert.
	mock.ai_buckets["expert"] = {
		"games_played": 2,
		"wins": 1,
		"losses": 1,
		"draws": 0,
		"win_rate_percent": 50,
		"current_streak": 1,
		"best_streak": 1,
		"fastest_win_seconds": 3661,
	}
	screen.select_tab("expert")
	assert_eq(_get_card_value(screen, ai_base + "/FastestWinCard"), "01:01:01", "3661s must format as '01:01:01'.")

	# Zero wins with stray positive fastest_win_seconds must still display '--:--'.
	mock.ai_buckets["medium"] = {
		"games_played": 2,
		"wins": 0,
		"losses": 2,
		"draws": 0,
		"win_rate_percent": 0,
		"current_streak": 0,
		"best_streak": 0,
		"fastest_win_seconds": 45,
	}
	screen.select_tab("medium")
	assert_eq(_get_card_value(screen, ai_base + "/FastestWinCard"), "--:--", "0 wins must display '--:--'.")

	# Pass & Play with float-typed counts.
	mock.pass_play_bucket = {
		"games_played": 10.0,
		"x_wins": 4.0,
		"o_wins": 3.0,
		"draws": 3.0,
	}
	screen.select_tab("pass_and_play")
	assert_eq(_get_card_value(screen, pp_base + "/PPGamesPlayedCard"), "10", "PP games must render as '10'.")
	assert_eq(_get_card_value(screen, pp_base + "/XWinsCard"), "4", "PP X wins must render as '4'.")
	assert_eq(_get_card_value(screen, pp_base + "/OWinsCard"), "3", "PP O wins must render as '3'.")
	assert_eq(_get_card_value(screen, pp_base + "/PPDrawsCard"), "3", "PP draws must render as '3'.")


func test_live_stats_updated_and_three_step_autoload_lookup() -> void:
	var screen: StatisticsScreen = _mount_screen(Vector2(720.0, 1280.0))
	if screen == null:
		return

	var mock: MockStatsManager = MockStatsManager.new()
	_active_nodes.append(mock)
	screen.set_managers(mock)
	screen.open_modal("hard")

	var ai_base: String = "SafeAreaLayout/ContentVBox/MetricsArea/AIMetricsGrid"
	var pp_base: String = "SafeAreaLayout/ContentVBox/MetricsArea/PassPlayMetricsGrid"

	mock.push_update("hard", {
		"games_played": 7,
		"wins": 5,
		"losses": 1,
		"draws": 1,
		"win_rate_percent": 71,
		"current_streak": 4,
		"best_streak": 4,
		"fastest_win_seconds": 89,
	})
	assert_eq(_get_card_value(screen, ai_base + "/GamesPlayedCard"), "7", "stats_updated must refresh active AI tab.")
	assert_eq(_get_card_value(screen, ai_base + "/WinRateCard"), "71%", "stats_updated must refresh Win Rate.")
	assert_eq(_get_card_value(screen, ai_base + "/FastestWinCard"), "01:29", "stats_updated must refresh Fastest Win.")

	# Switch to Pass & Play and push live update.
	screen.select_tab("pass_and_play")
	mock.push_update("pass_and_play", {
		"games_played": 3,
		"x_wins": 2,
		"o_wins": 0,
		"draws": 1,
	})
	assert_eq(_get_card_value(screen, pp_base + "/PPGamesPlayedCard"), "3", "stats_updated must refresh Pass & Play.")
	assert_eq(_get_card_value(screen, pp_base + "/XWinsCard"), "2", "stats_updated must refresh X Wins.")

	# Verify ancestor Window walk lookup when StatsManager is a sibling on test_root_window.
	var sibling_stats: MockStatsManager = MockStatsManager.new()
	sibling_stats.name = "StatsManager"
	sibling_stats.ai_buckets["easy"] = {
		"games_played": 9,
		"wins": 8,
		"losses": 0,
		"draws": 1,
		"win_rate_percent": 89,
		"current_streak": 5,
		"best_streak": 5,
		"fastest_win_seconds": 62,
	}
	test_root_window.add_child(sibling_stats)
	_active_nodes.append(sibling_stats)

	screen.set_managers(null)
	screen.select_tab("easy")
	assert_eq(_get_card_value(screen, ai_base + "/GamesPlayedCard"), "9", "3-step lookup must resolve sibling StatsManager.")
	assert_eq(_get_card_value(screen, ai_base + "/FastestWinCard"), "01:02", "3-step lookup must format Fastest Win.")

	# Verify duplicate connect guard: calling open_modal repeatedly must still work cleanly.
	screen.open_modal("easy")
	screen.open_modal("easy")
	sibling_stats.push_update("easy", {
		"games_played": 10,
		"wins": 9,
		"losses": 0,
		"draws": 1,
		"win_rate_percent": 90,
		"current_streak": 6,
		"best_streak": 6,
		"fastest_win_seconds": 55,
	})
	assert_eq(_get_card_value(screen, ai_base + "/GamesPlayedCard"), "10", "Repeated open_modal must stay cleanly connected.")
	assert_eq(_get_card_value(screen, ai_base + "/FastestWinCard"), "00:55", "Updated fastest win must render cleanly.")


func test_open_modal_and_all_dismissal_paths() -> void:
	var screen: StatisticsScreen = _mount_screen(Vector2(720.0, 1280.0))
	if screen == null:
		return

	var closed_count: Array[int] = [0]
	screen.closed.connect(func() -> void:
		closed_count[0] += 1
	)

	var base: String = "SafeAreaLayout/ContentVBox"
	var close_btn: Button = screen.get_node_or_null(base + "/HeaderRow/CloseButton") as Button
	var bottom_close: Button = screen.get_node_or_null(base + "/BottomCloseButton") as Button

	# Open with valid initial tab.
	screen.open_modal("medium")
	assert_true(screen.visible, "open_modal() must show StatisticsScreen.")
	assert_eq(screen.get_active_tab(), "medium", "open_modal('medium') must select 'medium'.")

	# Top-right X button dismissal.
	close_btn.pressed.emit()
	assert_false(screen.visible, "CloseButton press must hide StatisticsScreen.")
	assert_eq(closed_count[0], 1, "CloseButton press must emit closed once.")

	# Calling close_modal() while already hidden must be a no-op.
	screen.close_modal()
	assert_eq(closed_count[0], 1, "Closing hidden StatisticsScreen must not re-emit closed.")

	# Bottom Close button dismissal.
	screen.open_modal("")
	assert_true(screen.visible, "open_modal('') must reopen StatisticsScreen.")
	assert_eq(screen.get_active_tab(), "medium", "open_modal('') must preserve current tab.")
	bottom_close.pressed.emit()
	assert_false(screen.visible, "BottomCloseButton press must hide StatisticsScreen.")
	assert_eq(closed_count[0], 2, "BottomCloseButton press must emit closed.")

	# ui_cancel (Escape) ignored while hidden, handled while visible.
	var cancel_event: InputEventAction = InputEventAction.new()
	cancel_event.action = "ui_cancel"
	cancel_event.pressed = true
	screen.call("_unhandled_input", cancel_event)
	assert_eq(closed_count[0], 2, "ui_cancel while hidden must be ignored.")

	screen.open_modal("pass_and_play")
	assert_eq(screen.get_active_tab(), "pass_and_play", "open_modal('pass_and_play') must select 'pass_and_play'.")
	screen.call("_unhandled_input", cancel_event)
	assert_false(screen.visible, "ui_cancel while visible must hide StatisticsScreen.")
	assert_eq(closed_count[0], 3, "ui_cancel while visible must emit closed.")

	# Android Back notification ignored while hidden, handled while visible.
	screen.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	assert_eq(closed_count[0], 3, "Back notification while hidden must be ignored.")

	screen.open_modal("not_a_real_tab")
	assert_eq(screen.get_active_tab(), "pass_and_play", "Invalid initial_tab must keep active tab.")
	screen.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	assert_false(screen.visible, "Back notification while visible must hide StatisticsScreen.")
	assert_eq(closed_count[0], 4, "Back notification while visible must emit closed.")


func test_layout_bounds_fit_720x1280_across_tabs() -> void:
	var host_size: Vector2 = Vector2(720.0, 1280.0)
	var inner_width: float = host_size.x - 48.0
	var inner_height: float = host_size.y - 72.0
	var screen: StatisticsScreen = _mount_screen(host_size)
	if screen == null:
		return

	var base: String = "SafeAreaLayout/ContentVBox"
	var content_vbox: VBoxContainer = screen.get_node_or_null(base) as VBoxContainer
	var header_row: HBoxContainer = screen.get_node_or_null(base + "/HeaderRow") as HBoxContainer
	var sep: HSeparator = screen.get_node_or_null(base + "/HeaderSeparator") as HSeparator
	var tab_bar: HBoxContainer = screen.get_node_or_null(base + "/ModeTabBar") as HBoxContainer
	var metrics_area: VBoxContainer = screen.get_node_or_null(base + "/MetricsArea") as VBoxContainer
	var bucket_title: Label = screen.get_node_or_null(base + "/MetricsArea/BucketTitleLabel") as Label
	var ai_grid: GridContainer = screen.get_node_or_null(base + "/MetricsArea/AIMetricsGrid") as GridContainer
	var pp_grid: GridContainer = screen.get_node_or_null(base + "/MetricsArea/PassPlayMetricsGrid") as GridContainer
	var bottom_close: Button = screen.get_node_or_null(base + "/BottomCloseButton") as Button

	for tab_key: String in ["hard", "pass_and_play"]:
		screen.open_modal(tab_key)

		var min_size: Vector2 = content_vbox.get_combined_minimum_size()
		assert_lte(min_size.x, inner_width, "ContentVBox min width must fit within 672px on '%s'." % tab_key)
		assert_lte(min_size.y, inner_height, "ContentVBox min height must fit within 1208px on '%s'." % tab_key)

		var tab_sep: float = float(tab_bar.get_theme_constant("separation"))
		var tab_buttons: Array[Button] = []
		var total_ratio: float = 0.0
		for child: Node in tab_bar.get_children():
			var btn: Button = child as Button
			if btn == null:
				continue
			tab_buttons.append(btn)
			total_ratio += btn.size_flags_stretch_ratio
		assert_eq(tab_buttons.size(), 5, "ModeTabBar must contain exactly 5 tab buttons.")
		assert_lte(tab_bar.get_combined_minimum_size().x, inner_width, "ModeTabBar min width must fit within 672px on '%s'." % tab_key)

		var available_tab_width: float = inner_width - tab_sep * float(tab_buttons.size() - 1)
		var allocated_sum: float = 0.0
		for btn: Button in tab_buttons:
			var allocated_width: float = available_tab_width * (btn.size_flags_stretch_ratio / total_ratio)
			allocated_sum += allocated_width
			var btn_min: Vector2 = btn.get_combined_minimum_size()
			assert_gte(allocated_width, btn_min.x, "Tab '%s' allocated width must cover its min width on '%s'." % [btn.text, tab_key])
			var btn_font: Font = btn.get_theme_font("font")
			var btn_font_size: int = btn.get_theme_font_size("font_size")
			var text_width: float = btn_font.get_string_size(btn.text, HORIZONTAL_ALIGNMENT_LEFT, -1, btn_font_size).x
			var style_sb: StyleBox = btn.get_theme_stylebox("normal")
			var text_budget: float = allocated_width - style_sb.get_margin(SIDE_LEFT) - style_sb.get_margin(SIDE_RIGHT)
			assert_lte(text_width, text_budget, "Tab '%s' text must fit cleanly without clipping on '%s'." % [btn.text, tab_key])
		assert_approx(allocated_sum + tab_sep * float(tab_buttons.size() - 1), inner_width, 0.5, "Tab bar allocation must match 672px inner width.")

		var active_grid: GridContainer = pp_grid if tab_key == "pass_and_play" else ai_grid
		assert_lte(
			active_grid.get_combined_minimum_size().x,
			inner_width,
			"Active metric grid width must fit within 672px on '%s'." % tab_key
		)

		var vbox_sep: float = float(content_vbox.get_theme_constant("separation"))
		var metrics_sep: float = float(metrics_area.get_theme_constant("separation"))
		var total_vertical_min: float = (
			header_row.get_combined_minimum_size().y
			+ sep.get_combined_minimum_size().y
			+ tab_bar.get_combined_minimum_size().y
			+ bucket_title.get_combined_minimum_size().y
			+ metrics_sep
			+ active_grid.get_combined_minimum_size().y
			+ bottom_close.get_combined_minimum_size().y
			+ vbox_sep * 4.0
		)
		assert_lte(total_vertical_min, inner_height, "Total vertical min height must fit within 1208px on '%s'." % tab_key)

		# Verify worst-case HH:MM:SS value fits inside a 2-column card at 720px width.
		var grid_h_sep: float = float(active_grid.get_theme_constant("h_separation"))
		var card_width: float = (inner_width - grid_h_sep) * 0.5
		var sample_card: PanelContainer = active_grid.get_child(0) as PanelContainer
		var card_sb: StyleBox = sample_card.get_theme_stylebox("panel")
		var card_inner_w: float = card_width - card_sb.get_margin(SIDE_LEFT) - card_sb.get_margin(SIDE_RIGHT)
		var sample_val_lbl: Label = sample_card.get_node_or_null("CardVBox/MetricValue") as Label
		var val_font: Font = sample_val_lbl.get_theme_font("font")
		var val_font_size: int = sample_val_lbl.get_theme_font_size("font_size")
		var longest_time_w: float = val_font.get_string_size("00:00:00", HORIZONTAL_ALIGNMENT_LEFT, -1, val_font_size).x
		assert_lte(longest_time_w, card_inner_w, "Worst-case '00:00:00' metric value must fit inside card width on '%s'." % tab_key)
