class_name StatisticsScreen
extends Control

## Full-screen opaque 1930s monochrome Statistics screen controller.
##
## Conceals underlying MainMenu, GameplayScreen, or VictoryOverlay views under a
## 100% opaque `#121212` backdrop and displays segregated lifetime metrics for
## the four AI difficulty tiers ("easy", "medium", "hard", "expert") and local
## 2-player "pass_and_play" mode. Supports explicit dependency injection via
## `set_managers()` alongside an ancestor-aware 3-step `_lookup_autoload()`
## helper so overlays resolve cleanly during headless SceneTree._init() tests.

## Emitted when the Statistics screen transitions from visible to hidden.
signal closed

const TAB_EASY: String = "easy"
const TAB_MEDIUM: String = "medium"
const TAB_HARD: String = "hard"
const TAB_EXPERT: String = "expert"
const TAB_PASS_AND_PLAY: String = "pass_and_play"

const VALID_TABS: Array[String] = [
	TAB_EASY,
	TAB_MEDIUM,
	TAB_HARD,
	TAB_EXPERT,
	TAB_PASS_AND_PLAY,
]

const TAB_HEADERS: Dictionary = {
	TAB_EASY: "VS. AI • EASY",
	TAB_MEDIUM: "VS. AI • MEDIUM",
	TAB_HARD: "VS. AI • HARD",
	TAB_EXPERT: "VS. AI • EXPERT",
	TAB_PASS_AND_PLAY: "PASS & PLAY • LOCAL",
}

const TAB_NODE_NAMES: Dictionary = {
	TAB_EASY: "EasyTabButton",
	TAB_MEDIUM: "MediumTabButton",
	TAB_HARD: "HardTabButton",
	TAB_EXPERT: "ExpertTabButton",
	TAB_PASS_AND_PLAY: "PassAndPlayTabButton",
}

const _TAB_CORNER_RADIUS: int = 8
const _TAB_BORDER_WIDTH: int = 2
const _TAB_PAD_H: float = 8.0
const _TAB_PAD_V: float = 8.0

const _MIN_SAFE_INT_FLOAT: float = -2147483648.0
const _MAX_SAFE_INT_FLOAT: float = 2147483647.0

var _stats_manager: Node = null
var _connected_stats_manager: Node = null
var _active_tab: String = TAB_EASY
var _nodes_ready: bool = false

var _backdrop: ColorRect = null
var _safe_area_layout: SafeAreaLayout = null
var _close_button: Button = null
var _bottom_close_button: Button = null
var _bucket_title_label: Label = null
var _ai_metrics_grid: GridContainer = null
var _pass_play_metrics_grid: GridContainer = null

var _tab_buttons: Dictionary = {}
var _ai_labels: Dictionary = {}
var _pass_play_labels: Dictionary = {}

var _normal_font: FontVariation = null
var _bold_font: FontVariation = null
var _tab_active_style: StyleBoxFlat = null
var _tab_inactive_style: StyleBoxFlat = null
var _tab_hover_style: StyleBoxFlat = null
var _tab_pressed_style: StyleBoxFlat = null


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	_ensure_initialized()
	_connect_stats_manager()
	_apply_tab_state()
	refresh_stats()


func _exit_tree() -> void:
	_disconnect_stats_manager()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and visible:
		close_modal()
		_mark_input_handled()


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("ui_cancel"):
		close_modal()
		_mark_input_handled()


## Injects or clears the StatsManager dependency for deterministic headless tests.
## Passing `null` falls back to ancestor-aware dynamic `/root/StatsManager` lookup.
func set_managers(stats_manager: Node) -> void:
	_disconnect_stats_manager()
	_stats_manager = stats_manager
	if _nodes_ready or get_child_count() > 0:
		_ensure_initialized()
		_connect_stats_manager()
		refresh_stats()


## Opens the Statistics screen, optionally selecting `initial_tab`, refreshing
## metrics, and moving focus cleanly when inside a SceneTree.
func open_modal(initial_tab: String = "") -> void:
	_ensure_initialized()
	var trimmed_tab: String = initial_tab.strip_edges().to_lower()
	if not trimmed_tab.is_empty():
		if VALID_TABS.has(trimmed_tab):
			_active_tab = trimmed_tab
		else:
			push_warning("StatisticsScreen.open_modal: Unknown tab key '%s', keeping '%s'." % [initial_tab, _active_tab])
	if not VALID_TABS.has(_active_tab):
		_active_tab = TAB_EASY
	_connect_stats_manager()
	_apply_tab_state()
	refresh_stats()
	visible = true
	if _safe_area_layout != null and is_instance_valid(_safe_area_layout):
		_safe_area_layout.apply_safe_area_margins()
	if is_inside_tree():
		var active_button: Button = _tab_buttons.get(_active_tab, null) as Button
		if active_button != null and is_instance_valid(active_button):
			active_button.grab_focus()
	print_debug("StatisticsScreen: Opened (tab='%s')." % _active_tab)


## Hides the Statistics screen and emits `closed` when transitioning from visible.
func close_modal() -> void:
	if not visible:
		return
	visible = false
	print_debug("StatisticsScreen: Closed.")
	closed.emit()


## Switches the active stats bucket among "easy", "medium", "hard", "expert",
## and "pass_and_play", updates tab styling, and refreshes displayed metrics.
## Unknown keys log a warning and leave the active tab unchanged.
func select_tab(tab_key: String) -> void:
	_ensure_initialized()
	var normalized_key: String = tab_key.strip_edges().to_lower()
	if not VALID_TABS.has(normalized_key):
		push_warning("StatisticsScreen.select_tab: Unknown tab key '%s'." % tab_key)
		return
	_active_tab = normalized_key
	_apply_tab_state()
	_sync_tab_focus()
	refresh_stats()


## Returns the active bucket key ("easy", "medium", "hard", "expert", or "pass_and_play").
func get_active_tab() -> String:
	return _active_tab


## Refreshes displayed metric cards from the resolved StatsManager for the active tab.
func refresh_stats() -> void:
	_ensure_initialized()
	var stats_manager: Node = _resolve_stats_manager()
	if _active_tab == TAB_PASS_AND_PLAY:
		_apply_pass_and_play_stats(_fetch_pass_and_play_stats(stats_manager))
	else:
		_apply_ai_stats(_fetch_ai_stats(stats_manager, _active_tab))


func _ensure_initialized() -> void:
	if _nodes_ready:
		return
	_ensure_style_resources()
	_cache_nodes()
	_connect_controls()
	_nodes_ready = true
	_apply_tab_state()


func _ensure_style_resources() -> void:
	if _normal_font == null:
		_normal_font = ThemeConstants.create_normal_font()
	if _bold_font == null:
		_bold_font = ThemeConstants.create_bold_font()
	if _tab_active_style == null:
		_tab_active_style = _build_tab_style(
			ThemeConstants.COLOR_BUTTON_HOVER,
			ThemeConstants.COLOR_FOREGROUND
		)
	if _tab_inactive_style == null:
		_tab_inactive_style = _build_tab_style(
			ThemeConstants.COLOR_BUTTON_NORMAL,
			ThemeConstants.COLOR_TEXT_MUTED
		)
	if _tab_hover_style == null:
		_tab_hover_style = _build_tab_style(
			ThemeConstants.COLOR_BUTTON_HOVER,
			ThemeConstants.COLOR_FOREGROUND
		)
	if _tab_pressed_style == null:
		_tab_pressed_style = _build_tab_style(
			ThemeConstants.COLOR_BUTTON_PRESSED,
			ThemeConstants.COLOR_FOREGROUND
		)


func _build_tab_style(bg_color: Color, border_color: Color) -> StyleBoxFlat:
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = bg_color
	style.border_color = border_color
	style.border_width_left = _TAB_BORDER_WIDTH
	style.border_width_top = _TAB_BORDER_WIDTH
	style.border_width_right = _TAB_BORDER_WIDTH
	style.border_width_bottom = _TAB_BORDER_WIDTH
	style.corner_radius_top_left = _TAB_CORNER_RADIUS
	style.corner_radius_top_right = _TAB_CORNER_RADIUS
	style.corner_radius_bottom_right = _TAB_CORNER_RADIUS
	style.corner_radius_bottom_left = _TAB_CORNER_RADIUS
	style.content_margin_left = _TAB_PAD_H
	style.content_margin_top = _TAB_PAD_V
	style.content_margin_right = _TAB_PAD_H
	style.content_margin_bottom = _TAB_PAD_V
	return style


func _cache_nodes() -> void:
	_backdrop = get_node_or_null("Backdrop") as ColorRect
	if _backdrop != null:
		_backdrop.color = ThemeConstants.COLOR_BG_DARK
		_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	else:
		push_error("StatisticsScreen: Missing Backdrop ColorRect node.")

	_safe_area_layout = get_node_or_null("SafeAreaLayout") as SafeAreaLayout
	if _safe_area_layout == null:
		push_error("StatisticsScreen: Missing SafeAreaLayout node.")

	var base: String = "SafeAreaLayout/ContentVBox"
	_close_button = get_node_or_null(base + "/HeaderRow/CloseButton") as Button
	_bottom_close_button = get_node_or_null(base + "/BottomCloseButton") as Button
	_bucket_title_label = get_node_or_null(base + "/MetricsArea/BucketTitleLabel") as Label
	_ai_metrics_grid = get_node_or_null(base + "/MetricsArea/AIMetricsGrid") as GridContainer
	_pass_play_metrics_grid = get_node_or_null(base + "/MetricsArea/PassPlayMetricsGrid") as GridContainer

	if _close_button == null:
		push_error("StatisticsScreen: Missing HeaderRow/CloseButton node.")
	if _bottom_close_button == null:
		push_error("StatisticsScreen: Missing BottomCloseButton node.")
	if _ai_metrics_grid == null:
		push_error("StatisticsScreen: Missing MetricsArea/AIMetricsGrid node.")
	if _pass_play_metrics_grid == null:
		push_error("StatisticsScreen: Missing MetricsArea/PassPlayMetricsGrid node.")

	_tab_buttons.clear()
	for tab_key: String in VALID_TABS:
		var node_name: String = str(TAB_NODE_NAMES.get(tab_key, ""))
		var btn: Button = get_node_or_null(base + "/ModeTabBar/" + node_name) as Button
		if btn != null:
			_tab_buttons[tab_key] = btn
		else:
			push_error("StatisticsScreen: Missing tab button '%s'." % node_name)

	var ai_base: String = base + "/MetricsArea/AIMetricsGrid"
	_ai_labels = {
		"games_played": get_node_or_null(ai_base + "/GamesPlayedCard/CardVBox/MetricValue") as Label,
		"wins": get_node_or_null(ai_base + "/WinsCard/CardVBox/MetricValue") as Label,
		"losses": get_node_or_null(ai_base + "/LossesCard/CardVBox/MetricValue") as Label,
		"draws": get_node_or_null(ai_base + "/DrawsCard/CardVBox/MetricValue") as Label,
		"win_rate_percent": get_node_or_null(ai_base + "/WinRateCard/CardVBox/MetricValue") as Label,
		"current_streak": get_node_or_null(ai_base + "/CurrentStreakCard/CardVBox/MetricValue") as Label,
		"best_streak": get_node_or_null(ai_base + "/BestStreakCard/CardVBox/MetricValue") as Label,
		"fastest_win_seconds": get_node_or_null(ai_base + "/FastestWinCard/CardVBox/MetricValue") as Label,
	}

	var pp_base: String = base + "/MetricsArea/PassPlayMetricsGrid"
	_pass_play_labels = {
		"games_played": get_node_or_null(pp_base + "/PPGamesPlayedCard/CardVBox/MetricValue") as Label,
		"x_wins": get_node_or_null(pp_base + "/XWinsCard/CardVBox/MetricValue") as Label,
		"o_wins": get_node_or_null(pp_base + "/OWinsCard/CardVBox/MetricValue") as Label,
		"draws": get_node_or_null(pp_base + "/PPDrawsCard/CardVBox/MetricValue") as Label,
	}


func _connect_controls() -> void:
	if _close_button != null and not _close_button.pressed.is_connected(_on_close_button_pressed):
		_close_button.pressed.connect(_on_close_button_pressed)
	if _bottom_close_button != null and not _bottom_close_button.pressed.is_connected(_on_close_button_pressed):
		_bottom_close_button.pressed.connect(_on_close_button_pressed)

	for tab_key: String in VALID_TABS:
		var btn: Button = _tab_buttons.get(tab_key, null) as Button
		if btn == null:
			continue
		var callback: Callable = _on_tab_button_pressed.bind(tab_key)
		if not btn.pressed.is_connected(callback):
			btn.pressed.connect(callback)


func _connect_stats_manager() -> void:
	var target: Node = _resolve_stats_manager()
	if target == _connected_stats_manager:
		return
	_disconnect_stats_manager()
	if target != null and target.has_signal("stats_updated"):
		if not target.is_connected("stats_updated", _on_stats_updated):
			target.connect("stats_updated", _on_stats_updated)
		_connected_stats_manager = target


func _disconnect_stats_manager() -> void:
	if _connected_stats_manager != null and is_instance_valid(_connected_stats_manager):
		if _connected_stats_manager.has_signal("stats_updated") and _connected_stats_manager.is_connected("stats_updated", _on_stats_updated):
			_connected_stats_manager.disconnect("stats_updated", _on_stats_updated)
	_connected_stats_manager = null


func _apply_tab_state() -> void:
	var is_pass_and_play: bool = _active_tab == TAB_PASS_AND_PLAY
	if _ai_metrics_grid != null:
		_ai_metrics_grid.visible = not is_pass_and_play
	if _pass_play_metrics_grid != null:
		_pass_play_metrics_grid.visible = is_pass_and_play
	if _bucket_title_label != null:
		_bucket_title_label.text = str(TAB_HEADERS.get(_active_tab, "VS. AI • EASY"))

	for tab_key: String in VALID_TABS:
		var btn: Button = _tab_buttons.get(tab_key, null) as Button
		if btn == null:
			continue
		var is_active: bool = tab_key == _active_tab
		btn.button_pressed = is_active
		if is_active:
			btn.add_theme_stylebox_override("normal", _tab_active_style)
			btn.add_theme_stylebox_override("hover", _tab_active_style)
			btn.add_theme_stylebox_override("pressed", _tab_active_style)
			btn.add_theme_stylebox_override("focus", _tab_active_style)
			btn.add_theme_color_override("font_color", ThemeConstants.COLOR_FOREGROUND)
			btn.add_theme_color_override("font_hover_color", ThemeConstants.COLOR_FOREGROUND)
			btn.add_theme_color_override("font_pressed_color", ThemeConstants.COLOR_FOREGROUND)
			btn.add_theme_color_override("font_focus_color", ThemeConstants.COLOR_FOREGROUND)
			if _bold_font != null:
				btn.add_theme_font_override("font", _bold_font)
		else:
			btn.add_theme_stylebox_override("normal", _tab_inactive_style)
			btn.add_theme_stylebox_override("hover", _tab_hover_style)
			btn.add_theme_stylebox_override("pressed", _tab_pressed_style)
			btn.add_theme_stylebox_override("focus", _tab_hover_style)
			btn.add_theme_color_override("font_color", ThemeConstants.COLOR_TEXT_MUTED)
			btn.add_theme_color_override("font_hover_color", ThemeConstants.COLOR_FOREGROUND)
			btn.add_theme_color_override("font_pressed_color", ThemeConstants.COLOR_FOREGROUND)
			btn.add_theme_color_override("font_focus_color", ThemeConstants.COLOR_FOREGROUND)
			if _normal_font != null:
				btn.add_theme_font_override("font", _normal_font)


func _sync_tab_focus() -> void:
	if not is_inside_tree() or not visible:
		return
	var viewport: Viewport = get_viewport()
	if viewport == null:
		return
	var focus_owner: Control = viewport.gui_get_focus_owner()
	if focus_owner == null:
		return
	var focus_on_tab: bool = false
	for tab_key: String in VALID_TABS:
		var candidate: Button = _tab_buttons.get(tab_key, null) as Button
		if candidate == focus_owner:
			focus_on_tab = true
			break
	if focus_on_tab:
		var active_button: Button = _tab_buttons.get(_active_tab, null) as Button
		if active_button != null and active_button != focus_owner and is_instance_valid(active_button):
			active_button.grab_focus()


func _on_close_button_pressed() -> void:
	close_modal()


func _on_tab_button_pressed(tab_key: String) -> void:
	select_tab(tab_key)


func _on_stats_updated(bucket_key: String, bucket_stats: Dictionary) -> void:
	var norm_key: String = bucket_key.strip_edges().to_lower()
	if norm_key != _active_tab:
		return
	if not bucket_stats.is_empty():
		if norm_key == TAB_PASS_AND_PLAY:
			_apply_pass_and_play_stats(bucket_stats)
		else:
			_apply_ai_stats(bucket_stats)
		return
	refresh_stats()


func _fetch_ai_stats(stats_manager: Node, difficulty: String) -> Dictionary:
	if stats_manager == null or not stats_manager.has_method("get_ai_stats"):
		return {}
	var raw_stats: Variant = stats_manager.call("get_ai_stats", difficulty)
	if raw_stats is Dictionary:
		return raw_stats as Dictionary
	return {}


func _fetch_pass_and_play_stats(stats_manager: Node) -> Dictionary:
	if stats_manager == null or not stats_manager.has_method("get_pass_and_play_stats"):
		return {}
	var raw_stats: Variant = stats_manager.call("get_pass_and_play_stats")
	if raw_stats is Dictionary:
		return raw_stats as Dictionary
	return {}


func _apply_ai_stats(stats: Dictionary) -> void:
	var games_played: int = maxi(0, _coerce_int(stats.get("games_played", 0)))
	var wins: int = maxi(0, _coerce_int(stats.get("wins", 0)))
	var losses: int = maxi(0, _coerce_int(stats.get("losses", 0)))
	var draws: int = maxi(0, _coerce_int(stats.get("draws", 0)))
	var current_streak: int = maxi(0, _coerce_int(stats.get("current_streak", 0)))
	var best_streak: int = maxi(0, _coerce_int(stats.get("best_streak", 0)))
	var fastest_win_seconds: int = maxi(0, _coerce_int(stats.get("fastest_win_seconds", 0)))

	var win_rate_percent: int = 0
	if games_played > 0:
		if stats.has("win_rate_percent"):
			win_rate_percent = clampi(_coerce_int(stats.get("win_rate_percent", 0)), 0, 100)
		else:
			win_rate_percent = roundi((float(wins) / float(games_played)) * 100.0)

	var fastest_win_text: String = StatsManagerAutoLoad.format_best_time(0)
	if wins > 0 and fastest_win_seconds > 0:
		fastest_win_text = StatsManagerAutoLoad.format_best_time(fastest_win_seconds)

	_set_label_text(_ai_labels.get("games_played") as Label, "%d" % games_played)
	_set_label_text(_ai_labels.get("wins") as Label, "%d" % wins)
	_set_label_text(_ai_labels.get("losses") as Label, "%d" % losses)
	_set_label_text(_ai_labels.get("draws") as Label, "%d" % draws)
	_set_label_text(_ai_labels.get("win_rate_percent") as Label, "%d%%" % win_rate_percent)
	_set_label_text(_ai_labels.get("current_streak") as Label, "%d" % current_streak)
	_set_label_text(_ai_labels.get("best_streak") as Label, "%d" % best_streak)
	_set_label_text(_ai_labels.get("fastest_win_seconds") as Label, fastest_win_text)


func _apply_pass_and_play_stats(stats: Dictionary) -> void:
	var games_played: int = maxi(0, _coerce_int(stats.get("games_played", 0)))
	var x_wins: int = maxi(0, _coerce_int(stats.get("x_wins", 0)))
	var o_wins: int = maxi(0, _coerce_int(stats.get("o_wins", 0)))
	var draws: int = maxi(0, _coerce_int(stats.get("draws", 0)))

	_set_label_text(_pass_play_labels.get("games_played") as Label, "%d" % games_played)
	_set_label_text(_pass_play_labels.get("x_wins") as Label, "%d" % x_wins)
	_set_label_text(_pass_play_labels.get("o_wins") as Label, "%d" % o_wins)
	_set_label_text(_pass_play_labels.get("draws") as Label, "%d" % draws)


func _set_label_text(label: Label, value_text: String) -> void:
	if label != null:
		label.text = value_text


func _mark_input_handled() -> void:
	if is_inside_tree():
		var viewport: Viewport = get_viewport()
		if viewport != null:
			viewport.set_input_as_handled()


func _resolve_stats_manager() -> Node:
	if _stats_manager != null and is_instance_valid(_stats_manager) and _has_stats_api(_stats_manager):
		return _stats_manager
	return _lookup_autoload("StatsManager", "get_ai_stats")


func _has_stats_api(node: Node) -> bool:
	return node.has_method("get_ai_stats") or node.has_method("get_pass_and_play_stats")


func _lookup_autoload(autoload_name: String, required_method: String = "") -> Node:
	if is_inside_tree():
		var direct: Node = get_node_or_null("/root/" + autoload_name)
		if _node_satisfies_lookup(direct, required_method):
			return direct

	var main_loop: MainLoop = Engine.get_main_loop()
	if main_loop is SceneTree:
		var tree: SceneTree = main_loop as SceneTree
		if tree.root != null:
			var candidate: Node = tree.root.get_node_or_null(autoload_name)
			if _node_satisfies_lookup(candidate, required_method):
				return candidate

	# During SceneTree._init() headless tests, Engine.get_main_loop() is null and
	# is_inside_tree() is false. Walk ancestors up to the unparented root Window
	# so nested overlays resolve sibling autoload stand-ins cleanly.
	var ancestor: Node = get_parent()
	while ancestor != null:
		if ancestor is Window and ancestor.get_parent() == null:
			var sibling: Node = ancestor.get_node_or_null(autoload_name)
			if _node_satisfies_lookup(sibling, required_method):
				return sibling
			break
		ancestor = ancestor.get_parent()

	return null


func _node_satisfies_lookup(node: Node, required_method: String) -> bool:
	if node == null or not is_instance_valid(node):
		return false
	if required_method.is_empty():
		return true
	return node.has_method(required_method)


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
