class_name VictoryOverlay
extends Control

## Responsive 1930s monochrome Victory/Draw Overlay with "Admire Board" mode.
##
## Displays the match outcome title ("VICTORY!", "DEFEAT", "PLAYER X WINS!",
## "PLAYER O WINS!", or "DRAW!"), mascot vignette, mode/difficulty subtitle,
## formatted elapsed time (`MM:SS` or `HH:MM:SS`), and four actions: Play Again,
## Admire Board, Statistics (pre-selected to the completed match's tab), and
## Main Menu (without resurrecting cleared completed saves).

## Emitted when the player presses Play Again.
signal play_again_requested

## Emitted when the player enters Admire Board mode to inspect the final grid.
signal admire_board_requested

## Emitted when the player exits Admire Board mode back to the modal card or closes it.
signal admire_mode_exited

## Emitted when the player opens Statistics for the completed match's bucket.
signal statistics_requested(tab_key: String)

## Emitted when the player chooses to return to the Main Menu.
signal main_menu_requested

const MAIN_MENU_SCENE_PATH: String = "res://scenes/main_menu.tscn"
const STATISTICS_SCENE_PATH: String = "res://scenes/statistics_screen.tscn"

const BACKDROP_ALPHA: float = 0.92
const CARD_MIN_WIDTH: float = 600.0
const RESTORE_BUTTON_MIN_SIZE: Vector2 = Vector2(440.0, 84.0)
const ENTRANCE_DURATION: float = 0.20
const CARD_ENTRANCE_START_SCALE: float = 0.92

const OUTCOME_VICTORY: String = "VICTORY!"
const OUTCOME_DEFEAT: String = "DEFEAT"
const OUTCOME_PLAYER_X_WINS: String = "PLAYER X WINS!"
const OUTCOME_PLAYER_O_WINS: String = "PLAYER O WINS!"
const OUTCOME_DRAW: String = "DRAW!"

const DEFAULT_STATS_TAB: String = "easy"
const VALID_STATS_TABS: Array[String] = [
	"easy",
	"medium",
	"hard",
	"expert",
	"pass_and_play",
]

var _time_manager: Node = null
var _statistics_screen: Node = null
var _connected_stats_screen: Node = null
var _owned_stats_screen: Node = null
var _stats_tab_key: String = DEFAULT_STATS_TAB
var _admiring_board: bool = false
var _nodes_ready: bool = false
var _entrance_tween: Tween = null
var _is_entrance_animating: bool = false

var _backdrop: ColorRect = null
var _safe_area_layout: SafeAreaLayout = null
var _card_center: CenterContainer = null
var _card_panel: PanelContainer = null
var _outcome_title_label: Label = null
var _mascot_texture: TextureRect = null
var _mode_subtitle_label: Label = null
var _time_label: Label = null
var _play_again_button: Button = null
var _admire_board_button: Button = null
var _statistics_button: Button = null
var _main_menu_button: Button = null
var _admire_strip: VBoxContainer = null
var _restore_button: Button = null


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_STOP
	_ensure_initialized()


func _exit_tree() -> void:
	_stop_entrance_animation(false)
	_disconnect_statistics_screen()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and visible:
		if _is_statistics_screen_open():
			return
		if _admiring_board:
			exit_admire_mode()
			_mark_input_handled()


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if _is_statistics_screen_open():
		return
	if _admiring_board and event.is_action_pressed("ui_cancel"):
		exit_admire_mode()
		_mark_input_handled()


## Injects or clears optional `TimeManager` and `StatisticsScreen` references
## for deterministic headless tests and shared screen ownership in `GameplayScreen`.
func set_managers(time_manager: Node = null, statistics_screen: Node = null) -> void:
	_disconnect_statistics_screen()
	_time_manager = time_manager
	_statistics_screen = statistics_screen
	if _statistics_screen != null and is_instance_valid(_statistics_screen):
		_connect_statistics_screen(_statistics_screen)


## Displays the Victory/Draw modal summary with the given outcome title, mode
## subtitle, elapsed seconds formatted via `TimeManagerAutoLoad.format_time()`,
## and Statistics tab key ("easy", "medium", "hard", "expert", "pass_and_play").
func open_victory(
	outcome_title: String,
	mode_subtitle: String,
	elapsed_seconds: int,
	stats_tab_key: String = DEFAULT_STATS_TAB
) -> void:
	_ensure_initialized()

	var trimmed_title: String = outcome_title.strip_edges()
	if _outcome_title_label != null:
		_outcome_title_label.text = trimmed_title if not trimmed_title.is_empty() else OUTCOME_VICTORY

	if _mode_subtitle_label != null:
		_mode_subtitle_label.text = mode_subtitle.strip_edges()

	if _time_label != null:
		_time_label.text = TimeManagerAutoLoad.format_time(elapsed_seconds)

	var norm_tab: String = stats_tab_key.strip_edges().to_lower()
	if VALID_STATS_TABS.has(norm_tab):
		_stats_tab_key = norm_tab
	else:
		push_warning("VictoryOverlay.open_victory: Unknown stats_tab_key '%s', defaulting to '%s'." % [stats_tab_key, DEFAULT_STATS_TAB])
		_stats_tab_key = DEFAULT_STATS_TAB

	_apply_card_view()
	visible = true

	if _safe_area_layout != null and is_instance_valid(_safe_area_layout):
		_safe_area_layout.apply_safe_area_margins()
	_play_entrance_animation()
	if is_inside_tree() and _play_again_button != null and is_instance_valid(_play_again_button):
		_play_again_button.grab_focus()
	print_debug("VictoryOverlay: Opened (outcome='%s', tab='%s', time='%s')." % [
		_outcome_title_label.text if _outcome_title_label != null else "",
		_stats_tab_key,
		_time_label.text if _time_label != null else "",
	])


## Hides the modal backdrop and card, lets input pass through to the 9x9 board,
## reveals the bottom-centered "Match Summary" restore button, and emits
## `admire_board_requested` when transitioning into Admire Mode.
func enter_admire_mode() -> void:
	_ensure_initialized()
	if _admiring_board:
		return
	_stop_entrance_animation(true)
	_admiring_board = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if _backdrop != null:
		_backdrop.visible = false
	if _card_center != null:
		_card_center.visible = false
	if _card_panel != null:
		_card_panel.visible = false
	if _admire_strip != null:
		_admire_strip.visible = true
	if _restore_button != null:
		_restore_button.visible = true
	if _safe_area_layout != null and is_instance_valid(_safe_area_layout):
		_safe_area_layout.apply_safe_area_margins()
	if is_inside_tree() and _restore_button != null and is_instance_valid(_restore_button):
		_restore_button.grab_focus()
	print_debug("VictoryOverlay: Entered Admire Board mode.")
	admire_board_requested.emit()


## Restores the modal backdrop and summary card from Admire Board mode.
func exit_admire_mode() -> void:
	_ensure_initialized()
	if not _admiring_board:
		return
	_apply_card_view()
	if _safe_area_layout != null and is_instance_valid(_safe_area_layout):
		_safe_area_layout.apply_safe_area_margins()
	if is_inside_tree() and _admire_board_button != null and is_instance_valid(_admire_board_button):
		_admire_board_button.grab_focus()
	print_debug("VictoryOverlay: Exited Admire Board mode.")
	admire_mode_exited.emit()


## Returns `true` when the overlay is currently in Admire Board inspection mode.
func is_admiring_board() -> bool:
	return _admiring_board


## Hides the overlay completely and resets Admire Board state back to card mode.
func close_overlay() -> void:
	_ensure_initialized()
	_stop_entrance_animation(true)
	var was_admiring: bool = _admiring_board
	_apply_card_view()
	visible = false
	print_debug("VictoryOverlay: Closed.")
	if was_admiring:
		admire_mode_exited.emit()


## Returns true while the entrance fade/pop-in tween is actively running.
func is_entrance_animating() -> bool:
	return _is_entrance_animating


func _play_entrance_animation() -> void:
	_stop_entrance_animation(false)
	_update_card_pivot()

	if not is_inside_tree():
		if _backdrop != null:
			_backdrop.modulate.a = 1.0
		if _card_panel != null:
			_card_panel.scale = Vector2.ONE
			_card_panel.modulate.a = 1.0
		_is_entrance_animating = false
		return

	_is_entrance_animating = true
	if _backdrop != null:
		_backdrop.modulate.a = 0.0
	if _card_panel != null:
		_card_panel.scale = Vector2(CARD_ENTRANCE_START_SCALE, CARD_ENTRANCE_START_SCALE)
		_card_panel.modulate.a = 0.0

	var tween: Tween = create_tween()
	if tween == null:
		_stop_entrance_animation(true)
		return
	_entrance_tween = tween
	tween.set_parallel(true)
	if _backdrop != null:
		tween.tween_property(_backdrop, "modulate:a", 1.0, ENTRANCE_DURATION).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	if _card_panel != null:
		tween.tween_property(_card_panel, "modulate:a", 1.0, ENTRANCE_DURATION).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tween.tween_property(_card_panel, "scale", Vector2.ONE, ENTRANCE_DURATION).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.set_parallel(false)
	tween.tween_callback(_on_entrance_tween_finished)


func _stop_entrance_animation(snap_to_rest: bool = true) -> void:
	if _entrance_tween != null and is_instance_valid(_entrance_tween):
		_entrance_tween.kill()
	_entrance_tween = null
	_is_entrance_animating = false
	if snap_to_rest:
		if _backdrop != null:
			_backdrop.modulate.a = 1.0
		if _card_panel != null:
			_update_card_pivot()
			_card_panel.scale = Vector2.ONE
			_card_panel.modulate.a = 1.0


func _on_entrance_tween_finished() -> void:
	_entrance_tween = null
	_is_entrance_animating = false
	if _backdrop != null:
		_backdrop.modulate.a = 1.0
	if _card_panel != null:
		_card_panel.scale = Vector2.ONE
		_card_panel.modulate.a = 1.0


func _update_card_pivot() -> void:
	if _card_panel == null:
		return
	var target_size: Vector2 = _card_panel.size
	if target_size.x <= 0.0 or target_size.y <= 0.0:
		target_size = _card_panel.get_combined_minimum_size()
	_card_panel.pivot_offset = target_size * 0.5


func _on_card_panel_resized() -> void:
	_update_card_pivot()


func _apply_card_view() -> void:
	_admiring_board = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	if _backdrop != null:
		_backdrop.visible = true
	if _card_center != null:
		_card_center.visible = true
	if _card_panel != null:
		_card_panel.visible = true
	if _admire_strip != null:
		_admire_strip.visible = false
	if _restore_button != null:
		_restore_button.visible = false


func _ensure_initialized() -> void:
	if _nodes_ready:
		return
	_cache_nodes()
	_connect_controls()
	_nodes_ready = true


func _cache_nodes() -> void:
	_backdrop = get_node_or_null("Backdrop") as ColorRect
	if _backdrop != null:
		_backdrop.color = Color(
			ThemeConstants.COLOR_BG_DARK.r,
			ThemeConstants.COLOR_BG_DARK.g,
			ThemeConstants.COLOR_BG_DARK.b,
			BACKDROP_ALPHA
		)
		_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	else:
		push_error("VictoryOverlay: Missing Backdrop ColorRect node.")

	_safe_area_layout = get_node_or_null("SafeAreaLayout") as SafeAreaLayout
	if _safe_area_layout != null:
		_safe_area_layout.mouse_filter = Control.MOUSE_FILTER_IGNORE
	else:
		push_error("VictoryOverlay: Missing SafeAreaLayout node.")

	_card_center = get_node_or_null("SafeAreaLayout/CardCenter") as CenterContainer
	if _card_center != null:
		_card_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	else:
		push_error("VictoryOverlay: Missing SafeAreaLayout/CardCenter node.")

	var card_base: String = "SafeAreaLayout/CardCenter/CardPanel"
	_card_panel = get_node_or_null(card_base) as PanelContainer
	if _card_panel != null:
		_card_panel.mouse_filter = Control.MOUSE_FILTER_STOP
		if not _card_panel.resized.is_connected(_on_card_panel_resized):
			_card_panel.resized.connect(_on_card_panel_resized)
		_update_card_pivot()
	else:
		push_error("VictoryOverlay: Missing SafeAreaLayout/CardCenter/CardPanel node.")

	var content_base: String = card_base + "/ContentVBox"
	_outcome_title_label = get_node_or_null(content_base + "/OutcomeTitleLabel") as Label
	_mascot_texture = get_node_or_null(content_base + "/MascotTexture") as TextureRect
	_mode_subtitle_label = get_node_or_null(content_base + "/ModeSubtitleLabel") as Label
	_time_label = get_node_or_null(content_base + "/TimeLabel") as Label
	_play_again_button = get_node_or_null(content_base + "/ButtonsVBox/PlayAgainButton") as Button
	_admire_board_button = get_node_or_null(content_base + "/ButtonsVBox/AdmireBoardButton") as Button
	_statistics_button = get_node_or_null(content_base + "/ButtonsVBox/StatisticsButton") as Button
	_main_menu_button = get_node_or_null(content_base + "/ButtonsVBox/MainMenuButton") as Button

	_admire_strip = get_node_or_null("SafeAreaLayout/AdmireStrip") as VBoxContainer
	if _admire_strip != null:
		_admire_strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	else:
		push_error("VictoryOverlay: Missing SafeAreaLayout/AdmireStrip node.")

	_restore_button = get_node_or_null("SafeAreaLayout/AdmireStrip/RestoreButton") as Button
	if _restore_button != null:
		_restore_button.mouse_filter = Control.MOUSE_FILTER_STOP
	else:
		push_error("VictoryOverlay: Missing SafeAreaLayout/AdmireStrip/RestoreButton node.")

	if _outcome_title_label == null:
		push_error("VictoryOverlay: Missing OutcomeTitleLabel node.")
	if _mascot_texture == null:
		push_error("VictoryOverlay: Missing MascotTexture node.")
	if _mode_subtitle_label == null:
		push_error("VictoryOverlay: Missing ModeSubtitleLabel node.")
	if _time_label == null:
		push_error("VictoryOverlay: Missing TimeLabel node.")
	if _play_again_button == null:
		push_error("VictoryOverlay: Missing PlayAgainButton node.")
	if _admire_board_button == null:
		push_error("VictoryOverlay: Missing AdmireBoardButton node.")
	if _statistics_button == null:
		push_error("VictoryOverlay: Missing StatisticsButton node.")
	if _main_menu_button == null:
		push_error("VictoryOverlay: Missing MainMenuButton node.")


func _connect_controls() -> void:
	if _play_again_button != null and not _play_again_button.pressed.is_connected(_on_play_again_pressed):
		_play_again_button.pressed.connect(_on_play_again_pressed)
	if _admire_board_button != null and not _admire_board_button.pressed.is_connected(_on_admire_board_pressed):
		_admire_board_button.pressed.connect(_on_admire_board_pressed)
	if _statistics_button != null and not _statistics_button.pressed.is_connected(_on_statistics_pressed):
		_statistics_button.pressed.connect(_on_statistics_pressed)
	if _main_menu_button != null and not _main_menu_button.pressed.is_connected(_on_main_menu_pressed):
		_main_menu_button.pressed.connect(_on_main_menu_pressed)
	if _restore_button != null and not _restore_button.pressed.is_connected(_on_restore_pressed):
		_restore_button.pressed.connect(_on_restore_pressed)


func _on_play_again_pressed() -> void:
	close_overlay()
	play_again_requested.emit()


func _on_admire_board_pressed() -> void:
	enter_admire_mode()


func _on_restore_pressed() -> void:
	exit_admire_mode()


func _on_statistics_pressed() -> void:
	statistics_requested.emit(_stats_tab_key)
	_open_statistics_screen(_stats_tab_key)


func _on_main_menu_pressed() -> void:
	print_debug("VictoryOverlay: Main Menu requested without save resurrection.")
	main_menu_requested.emit()

	if ResourceLoader.exists(MAIN_MENU_SCENE_PATH) and is_inside_tree():
		var tree: SceneTree = get_tree()
		if tree != null:
			var err: Error = tree.change_scene_to_file(MAIN_MENU_SCENE_PATH)
			if err != OK:
				push_warning("VictoryOverlay: Failed to transition to Main Menu (error %d)." % err)


func _open_statistics_screen(tab_key: String) -> void:
	var stats_node: Node = _resolve_statistics_screen()
	if stats_node == null:
		return
	_connect_statistics_screen(stats_node)
	if stats_node.has_method("open_modal"):
		stats_node.call("open_modal", tab_key)
	else:
		push_warning("VictoryOverlay: Resolved StatisticsScreen is missing open_modal().")


func _resolve_statistics_screen() -> Node:
	if _statistics_screen != null and is_instance_valid(_statistics_screen):
		return _statistics_screen
	if _owned_stats_screen != null and is_instance_valid(_owned_stats_screen):
		return _owned_stats_screen
	if not ResourceLoader.exists(STATISTICS_SCENE_PATH):
		push_warning("VictoryOverlay: Statistics scene missing at '%s'." % STATISTICS_SCENE_PATH)
		return null
	var packed: PackedScene = load(STATISTICS_SCENE_PATH) as PackedScene
	if packed == null:
		push_warning("VictoryOverlay: Failed to load StatisticsScreen PackedScene.")
		return null
	var instance: Node = packed.instantiate()
	if instance == null:
		push_warning("VictoryOverlay: Failed to instantiate StatisticsScreen.")
		return null
	add_child(instance)
	_owned_stats_screen = instance
	return _owned_stats_screen


func _connect_statistics_screen(stats_node: Node) -> void:
	if stats_node == _connected_stats_screen:
		return
	_disconnect_statistics_screen()
	if stats_node != null and is_instance_valid(stats_node) and stats_node.has_signal("closed"):
		if not stats_node.is_connected("closed", _on_statistics_screen_closed):
			stats_node.connect("closed", _on_statistics_screen_closed)
		_connected_stats_screen = stats_node


func _disconnect_statistics_screen() -> void:
	if _connected_stats_screen != null and is_instance_valid(_connected_stats_screen):
		if _connected_stats_screen.has_signal("closed") and _connected_stats_screen.is_connected("closed", _on_statistics_screen_closed):
			_connected_stats_screen.disconnect("closed", _on_statistics_screen_closed)
	_connected_stats_screen = null


func _on_statistics_screen_closed() -> void:
	if visible and not _admiring_board and is_inside_tree():
		if _statistics_button != null and is_instance_valid(_statistics_button):
			_statistics_button.grab_focus()


func _is_statistics_screen_open() -> bool:
	var active_stats: Node = null
	if _statistics_screen != null and is_instance_valid(_statistics_screen):
		active_stats = _statistics_screen
	elif _owned_stats_screen != null and is_instance_valid(_owned_stats_screen):
		active_stats = _owned_stats_screen
	if active_stats is CanvasItem:
		return (active_stats as CanvasItem).visible
	return false


func _mark_input_handled() -> void:
	if is_inside_tree():
		var viewport: Viewport = get_viewport()
		if viewport != null:
			viewport.set_input_as_handled()


func _resolve_time_manager() -> Node:
	if _node_satisfies_lookup(_time_manager, "get_elapsed_seconds"):
		return _time_manager
	return _lookup_autoload("TimeManager", "get_elapsed_seconds")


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
