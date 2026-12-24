class_name GameplayScreen
extends Control

## Root 1930s monochrome portrait Gameplay Screen controller for Ultimate Tic-Tac-Toe.
##
## Unites the HeaderRow (back, mode label, fixed-width live timer, pause, and
## session Reset/New menu), TurnRoutingBanner, responsive 9x9 BoardUI,
## BottomControlsRow (mode-aware Undo, Stats, Rules), and pre-instanced modal
## overlays (PauseOverlay, VictoryOverlay, StatisticsScreen, HowToPlayModal)
## inside a safe-area-aware 720x1280 portrait layout. Supports explicit
## dependency injection via `set_managers()` and 3-step headless-safe lookup.

## Emitted when returning to the Main Menu from the header or an overlay.
signal back_requested

const MAIN_MENU_SCENE_PATH: String = "res://scenes/main_menu.tscn"
const DEFAULT_STANDALONE_DIFFICULTY: String = SaveManagerAutoLoad.SLOT_EASY
const DEFAULT_STANDALONE_SIDE: String = SaveManagerAutoLoad.SIDE_X

const MENU_ID_RESET_MATCH: int = 1
const MENU_ID_NEW_MATCH: int = 2

const SUB_BOARD_NAMES: Array[String] = [
	"TOP-LEFT",
	"TOP",
	"TOP-RIGHT",
	"LEFT",
	"CENTER",
	"RIGHT",
	"BOTTOM-LEFT",
	"BOTTOM",
	"BOTTOM-RIGHT",
]

const MODE_LABELS: Dictionary = {
	SaveManagerAutoLoad.SLOT_EASY: "VS. AI • EASY",
	SaveManagerAutoLoad.SLOT_MEDIUM: "VS. AI • MEDIUM",
	SaveManagerAutoLoad.SLOT_HARD: "VS. AI • HARD",
	SaveManagerAutoLoad.SLOT_EXPERT: "VS. AI • EXPERT",
	SaveManagerAutoLoad.SLOT_PASS_AND_PLAY: "PASS & PLAY",
}

const FREE_MOVE_TEXT: String = "FREE MOVE - PLAY ANY OPEN BOARD"
const MATCH_COMPLETE_TEXT: String = "MATCH COMPLETE"
const DEFAULT_MATCH_END_REVEAL_DELAY_SECONDS: float = 1.20
const _MENU_FONT_SIZE: int = 26
const _MENU_V_SEPARATION: int = 16
const _MENU_PAD_H: float = 20.0
const _MENU_PAD_V: float = 14.0

## Delay before opening VictoryOverlay on match completion so final mark pop,
## sub-board stamp, and winning macro line animations play unobstructed.
@export var match_end_reveal_delay_seconds: float = DEFAULT_MATCH_END_REVEAL_DELAY_SECONDS

var _game_manager: Node = null
var _time_manager: Node = null
var _save_manager: Node = null
var _stats_manager: Node = null

var _connected_game_manager: Node = null
var _connected_time_manager: Node = null

var _scene_changer: Callable = Callable()
var _nodes_ready: bool = false
var _paused_for_utility_modal: bool = false
var _bottom_controls_concealed: bool = false

var _match_end_reveal_pending: bool = false
var _match_end_reveal_remaining: float = 0.0
var _pending_victory_payload: Dictionary = {}
var _enforce_reveal_delay_in_headless: bool = false

var _background: ColorRect = null
var _safe_area_layout: SafeAreaLayout = null
var _header_row: HBoxContainer = null
var _back_button: Button = null
var _mode_label: Label = null
var _timer_label: Label = null
var _pause_button: Button = null
var _session_menu_button: MenuButton = null

var _turn_routing_banner: PanelContainer = null
var _turn_label: Label = null
var _routing_label: Label = null
var _board_ui: BoardUI = null

var _bottom_controls_row: HBoxContainer = null
var _undo_button: Button = null
var _stats_button: Button = null
var _rules_button: Button = null

var _pause_overlay: PauseOverlay = null
var _victory_overlay: VictoryOverlay = null
var _statistics_screen: StatisticsScreen = null
var _how_to_play_modal: HowToPlayModal = null

var _menu_font: FontVariation = null


func _ready() -> void:
	_ensure_initialized()
	_sync_overlay_managers()
	_connect_managers()
	_ensure_standalone_match_if_needed()
	refresh_ui()


func _process(delta: float) -> void:
	if _match_end_reveal_pending:
		step_match_end_reveal(delta)


func _exit_tree() -> void:
	cancel_match_end_reveal()
	_disconnect_game_manager()
	_disconnect_time_manager()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if _is_any_modal_open():
			return
		if not _is_match_active(_resolve_game_manager("is_match_active")):
			return
		if _open_pause_overlay():
			_mark_input_handled()


func _unhandled_input(event: InputEvent) -> void:
	if _is_any_modal_open():
		return
	if not _is_match_active(_resolve_game_manager("is_match_active")):
		return

	if event.is_action_pressed("ui_cancel"):
		if _open_pause_overlay():
			_mark_input_handled()
		return

	if event is InputEventKey:
		var key_event: InputEventKey = event as InputEventKey
		if key_event.pressed and not key_event.echo:
			var key_code: Key = key_event.keycode if key_event.keycode != KEY_NONE else key_event.physical_keycode
			var is_ctrl_z: bool = key_code == KEY_Z and (key_event.ctrl_pressed or key_event.meta_pressed)
			var is_plain_u: bool = (
				key_code == KEY_U
				and not key_event.ctrl_pressed
				and not key_event.alt_pressed
				and not key_event.meta_pressed
			)
			if is_ctrl_z or is_plain_u:
				if _try_undo():
					_mark_input_handled()


## Injects or clears manager dependencies for deterministic headless tests.
## Passing `null` falls back to 3-step ancestor-aware autoload lookup.
func set_managers(
	game_manager: Node,
	time_manager: Node = null,
	save_manager: Node = null,
	stats_manager: Node = null
) -> void:
	_disconnect_game_manager()
	_disconnect_time_manager()
	_game_manager = game_manager
	_time_manager = time_manager
	_save_manager = save_manager
	_stats_manager = stats_manager
	_paused_for_utility_modal = false
	if _nodes_ready or get_child_count() > 0:
		_ensure_initialized()
		_sync_overlay_managers()
		_connect_managers()
		refresh_ui()


## Overrides scene transitions with a custom Callable `(scene_path: String)` for tests.
## Pass `Callable()` to restore default `ResourceLoader.exists()` + `change_scene_to_file()`.
func set_scene_changer(changer: Callable) -> void:
	_scene_changer = changer


## Allows deterministic headless unit tests (where `is_inside_tree()` is false)
## to arm the match-end reveal delay and advance it via `step_match_end_reveal()`.
func set_enforce_reveal_delay_in_headless(enabled: bool) -> void:
	_enforce_reveal_delay_in_headless = enabled


## Returns true while waiting for the choreographed match-end reveal delay.
func is_match_end_reveal_pending() -> bool:
	return _match_end_reveal_pending


## Returns the remaining match-end reveal countdown time in seconds.
func get_match_end_reveal_remaining() -> float:
	return _match_end_reveal_remaining


## Advances a pending match-end reveal countdown by `delta` seconds.
## Opens VictoryOverlay and returns true once the countdown completes.
func step_match_end_reveal(delta: float) -> bool:
	if not _match_end_reveal_pending:
		return false
	if delta > 0.0:
		_match_end_reveal_remaining -= delta
	# Small epsilon avoids IEEE-754 drift (e.g. 1.20 - 0.60 - 0.59 - 0.01 > 0.0).
	if _match_end_reveal_remaining <= 0.0001:
		_open_pending_victory_overlay()
		return true
	return false


## Cancels any pending match-end reveal countdown and clears queued summary data.
func cancel_match_end_reveal() -> void:
	_match_end_reveal_pending = false
	_match_end_reveal_remaining = 0.0
	_pending_victory_payload.clear()


## Synchronizes header labels, timer text, turn/routing banner, BoardUI state
## and interactivity, bottom control states, and Admire Board visibility.
func refresh_ui() -> void:
	_ensure_initialized()
	_connect_managers()

	var gm: Node = _resolve_game_manager("get_active_board")
	var tm: Node = _resolve_time_manager("get_formatted_time")
	var board: UltimateBoard = _get_active_board(gm)

	if _board_ui != null and _board_ui.get_bound_board() != board:
		_board_ui.bind_board(board)
	elif _board_ui != null:
		_board_ui.refresh_from_board()

	var mode_text: String = _get_mode_display_text(gm)
	if _mode_label != null:
		_mode_label.text = mode_text

	if _timer_label != null:
		_timer_label.text = _get_formatted_timer_text(tm)

	_update_turn_routing_banner(gm, board)

	var is_admiring: bool = _victory_overlay != null and _victory_overlay.visible and _victory_overlay.is_admiring_board()
	_apply_bottom_controls_concealed(is_admiring)

	var match_active: bool = _is_match_active(gm)
	var modal_open: bool = _is_any_modal_open()
	var can_undo_now: bool = _can_undo(gm)
	var reveal_pending: bool = _match_end_reveal_pending

	if _pause_button != null:
		_pause_button.disabled = (not match_active) or modal_open or reveal_pending

	if _undo_button != null:
		_undo_button.disabled = is_admiring or modal_open or reveal_pending or (not can_undo_now)

	if _stats_button != null:
		_stats_button.disabled = is_admiring or modal_open or reveal_pending

	if _rules_button != null:
		_rules_button.disabled = is_admiring or modal_open or reveal_pending

	_sync_board_interactivity(gm, board)


func _ensure_initialized() -> void:
	if _nodes_ready:
		return
	_cache_nodes()
	_configure_session_menu()
	_configure_disabled_undo_style()
	_connect_controls()
	_nodes_ready = true


func _cache_nodes() -> void:
	_background = get_node_or_null("Background") as ColorRect
	if _background != null:
		_background.color = ThemeConstants.COLOR_BG_DARK
		_background.mouse_filter = Control.MOUSE_FILTER_STOP
	else:
		push_error("GameplayScreen: Missing Background ColorRect node.")

	_safe_area_layout = get_node_or_null("SafeAreaLayout") as SafeAreaLayout
	if _safe_area_layout == null:
		push_error("GameplayScreen: Missing SafeAreaLayout node.")

	var content_base: String = "SafeAreaLayout/ContentVBox"
	_header_row = get_node_or_null(content_base + "/HeaderRow") as HBoxContainer
	_back_button = get_node_or_null(content_base + "/HeaderRow/BackButton") as Button
	_mode_label = get_node_or_null(content_base + "/HeaderRow/ModeLabel") as Label
	_timer_label = get_node_or_null(content_base + "/HeaderRow/TimerLabel") as Label
	_pause_button = get_node_or_null(content_base + "/HeaderRow/PauseButton") as Button
	_session_menu_button = get_node_or_null(content_base + "/HeaderRow/SessionMenuButton") as MenuButton

	_turn_routing_banner = get_node_or_null(content_base + "/TurnRoutingBanner") as PanelContainer
	_turn_label = get_node_or_null(content_base + "/TurnRoutingBanner/BannerVBox/TurnLabel") as Label
	_routing_label = get_node_or_null(content_base + "/TurnRoutingBanner/BannerVBox/RoutingLabel") as Label

	_board_ui = get_node_or_null(content_base + "/BoardUI") as BoardUI

	_bottom_controls_row = get_node_or_null(content_base + "/BottomControlsRow") as HBoxContainer
	_undo_button = get_node_or_null(content_base + "/BottomControlsRow/UndoButton") as Button
	_stats_button = get_node_or_null(content_base + "/BottomControlsRow/StatsButton") as Button
	_rules_button = get_node_or_null(content_base + "/BottomControlsRow/RulesButton") as Button

	_pause_overlay = get_node_or_null("PauseOverlay") as PauseOverlay
	_victory_overlay = get_node_or_null("VictoryOverlay") as VictoryOverlay
	_statistics_screen = get_node_or_null("StatisticsScreen") as StatisticsScreen
	_how_to_play_modal = get_node_or_null("HowToPlayModal") as HowToPlayModal

	if _header_row == null:
		push_error("GameplayScreen: Missing HeaderRow node.")
	if _back_button == null:
		push_error("GameplayScreen: Missing BackButton node.")
	if _mode_label == null:
		push_error("GameplayScreen: Missing ModeLabel node.")
	if _timer_label == null:
		push_error("GameplayScreen: Missing TimerLabel node.")
	if _pause_button == null:
		push_error("GameplayScreen: Missing PauseButton node.")
	if _session_menu_button == null:
		push_error("GameplayScreen: Missing SessionMenuButton node.")
	if _turn_routing_banner == null:
		push_error("GameplayScreen: Missing TurnRoutingBanner node.")
	if _turn_label == null:
		push_error("GameplayScreen: Missing TurnLabel node.")
	if _routing_label == null:
		push_error("GameplayScreen: Missing RoutingLabel node.")
	if _board_ui == null:
		push_error("GameplayScreen: Missing BoardUI node.")
	if _bottom_controls_row == null:
		push_error("GameplayScreen: Missing BottomControlsRow node.")
	if _undo_button == null:
		push_error("GameplayScreen: Missing UndoButton node.")
	if _stats_button == null:
		push_error("GameplayScreen: Missing StatsButton node.")
	if _rules_button == null:
		push_error("GameplayScreen: Missing RulesButton node.")
	if _pause_overlay == null:
		push_error("GameplayScreen: Missing PauseOverlay node.")
	if _victory_overlay == null:
		push_error("GameplayScreen: Missing VictoryOverlay node.")
	if _statistics_screen == null:
		push_error("GameplayScreen: Missing StatisticsScreen node.")
	if _how_to_play_modal == null:
		push_error("GameplayScreen: Missing HowToPlayModal node.")


func _configure_session_menu() -> void:
	if _session_menu_button == null:
		return

	_session_menu_button.flat = false
	var popup: PopupMenu = _session_menu_button.get_popup()
	if popup == null:
		push_error("GameplayScreen: SessionMenuButton popup is null.")
		return

	popup.clear()
	popup.add_item("Reset Match", MENU_ID_RESET_MATCH)
	popup.add_item("New Match", MENU_ID_NEW_MATCH)

	if _menu_font == null:
		_menu_font = ThemeConstants.create_normal_font()

	var panel_style: StyleBoxFlat = StyleBoxFlat.new()
	panel_style.bg_color = ThemeConstants.COLOR_PANEL_BG
	panel_style.border_color = ThemeConstants.COLOR_FOREGROUND
	panel_style.border_width_left = ThemeConstants.BORDER_WIDTH_BUTTON
	panel_style.border_width_top = ThemeConstants.BORDER_WIDTH_BUTTON
	panel_style.border_width_right = ThemeConstants.BORDER_WIDTH_BUTTON
	panel_style.border_width_bottom = ThemeConstants.BORDER_WIDTH_BUTTON
	panel_style.corner_radius_top_left = ThemeConstants.CORNER_RADIUS_BUTTON
	panel_style.corner_radius_top_right = ThemeConstants.CORNER_RADIUS_BUTTON
	panel_style.corner_radius_bottom_right = ThemeConstants.CORNER_RADIUS_BUTTON
	panel_style.corner_radius_bottom_left = ThemeConstants.CORNER_RADIUS_BUTTON
	panel_style.content_margin_left = _MENU_PAD_H
	panel_style.content_margin_top = _MENU_PAD_V
	panel_style.content_margin_right = _MENU_PAD_H
	panel_style.content_margin_bottom = _MENU_PAD_V

	var hover_style: StyleBoxFlat = StyleBoxFlat.new()
	hover_style.bg_color = ThemeConstants.COLOR_BUTTON_HOVER
	hover_style.corner_radius_top_left = 4
	hover_style.corner_radius_top_right = 4
	hover_style.corner_radius_bottom_right = 4
	hover_style.corner_radius_bottom_left = 4

	popup.add_theme_stylebox_override("panel", panel_style)
	popup.add_theme_stylebox_override("hover", hover_style)
	popup.add_theme_font_override("font", _menu_font)
	popup.add_theme_font_size_override("font_size", _MENU_FONT_SIZE)
	popup.add_theme_color_override("font_color", ThemeConstants.COLOR_FOREGROUND)
	popup.add_theme_color_override("font_hover_color", ThemeConstants.COLOR_FOREGROUND)
	popup.add_theme_constant_override("v_separation", _MENU_V_SEPARATION)

	if not popup.id_pressed.is_connected(_on_session_menu_id_pressed):
		popup.id_pressed.connect(_on_session_menu_id_pressed)


func _configure_disabled_undo_style() -> void:
	if _undo_button == null:
		return
	# Distinct muted border makes disabled Undo unmistakable on Expert and move 0.
	var disabled_style: StyleBoxFlat = StyleBoxFlat.new()
	disabled_style.bg_color = ThemeConstants.COLOR_BUTTON_PRESSED
	disabled_style.border_color = ThemeConstants.COLOR_INACTIVE_SUBBOARD_TINT
	disabled_style.border_width_left = ThemeConstants.BORDER_WIDTH_BUTTON
	disabled_style.border_width_top = ThemeConstants.BORDER_WIDTH_BUTTON
	disabled_style.border_width_right = ThemeConstants.BORDER_WIDTH_BUTTON
	disabled_style.border_width_bottom = ThemeConstants.BORDER_WIDTH_BUTTON
	disabled_style.corner_radius_top_left = ThemeConstants.CORNER_RADIUS_BUTTON
	disabled_style.corner_radius_top_right = ThemeConstants.CORNER_RADIUS_BUTTON
	disabled_style.corner_radius_bottom_right = ThemeConstants.CORNER_RADIUS_BUTTON
	disabled_style.corner_radius_bottom_left = ThemeConstants.CORNER_RADIUS_BUTTON
	disabled_style.content_margin_left = 12.0
	disabled_style.content_margin_top = 8.0
	disabled_style.content_margin_right = 12.0
	disabled_style.content_margin_bottom = 8.0
	_undo_button.add_theme_stylebox_override("disabled", disabled_style)
	_undo_button.add_theme_color_override("font_disabled_color", ThemeConstants.COLOR_INACTIVE_SUBBOARD_TINT)


func _connect_controls() -> void:
	if _back_button != null and not _back_button.pressed.is_connected(_on_back_button_pressed):
		_back_button.pressed.connect(_on_back_button_pressed)
	if _pause_button != null and not _pause_button.pressed.is_connected(_on_pause_button_pressed):
		_pause_button.pressed.connect(_on_pause_button_pressed)
	if _undo_button != null and not _undo_button.pressed.is_connected(_on_undo_button_pressed):
		_undo_button.pressed.connect(_on_undo_button_pressed)
	if _stats_button != null and not _stats_button.pressed.is_connected(_on_stats_button_pressed):
		_stats_button.pressed.connect(_on_stats_button_pressed)
	if _rules_button != null and not _rules_button.pressed.is_connected(_on_rules_button_pressed):
		_rules_button.pressed.connect(_on_rules_button_pressed)

	if _board_ui != null and not _board_ui.cell_pressed.is_connected(_on_board_cell_pressed):
		_board_ui.cell_pressed.connect(_on_board_cell_pressed)

	if _pause_overlay != null:
		if not _pause_overlay.resumed.is_connected(_on_pause_overlay_resumed):
			_pause_overlay.resumed.connect(_on_pause_overlay_resumed)
		if not _pause_overlay.main_menu_requested.is_connected(_on_overlay_main_menu_requested):
			_pause_overlay.main_menu_requested.connect(_on_overlay_main_menu_requested)

	if _victory_overlay != null:
		if not _victory_overlay.play_again_requested.is_connected(_on_victory_play_again_requested):
			_victory_overlay.play_again_requested.connect(_on_victory_play_again_requested)
		if not _victory_overlay.admire_board_requested.is_connected(_on_victory_admire_board_requested):
			_victory_overlay.admire_board_requested.connect(_on_victory_admire_board_requested)
		if not _victory_overlay.admire_mode_exited.is_connected(_on_victory_admire_mode_exited):
			_victory_overlay.admire_mode_exited.connect(_on_victory_admire_mode_exited)
		if not _victory_overlay.statistics_requested.is_connected(_on_victory_statistics_requested):
			_victory_overlay.statistics_requested.connect(_on_victory_statistics_requested)
		if not _victory_overlay.main_menu_requested.is_connected(_on_overlay_main_menu_requested):
			_victory_overlay.main_menu_requested.connect(_on_overlay_main_menu_requested)

	if _statistics_screen != null and not _statistics_screen.closed.is_connected(_on_utility_modal_closed):
		_statistics_screen.closed.connect(_on_utility_modal_closed)

	if _how_to_play_modal != null and not _how_to_play_modal.closed.is_connected(_on_utility_modal_closed):
		_how_to_play_modal.closed.connect(_on_utility_modal_closed)


func _sync_overlay_managers() -> void:
	var tm: Node = _resolve_time_manager()
	var sm: Node = _resolve_save_manager()
	var stats_mgr: Node = _resolve_stats_manager()
	if _pause_overlay != null:
		_pause_overlay.set_managers(tm, sm)
	if _statistics_screen != null:
		_statistics_screen.set_managers(stats_mgr)
	if _victory_overlay != null:
		_victory_overlay.set_managers(tm, _statistics_screen)


func _connect_managers() -> void:
	var gm: Node = _resolve_game_manager()
	if gm != _connected_game_manager:
		_disconnect_game_manager()
		if gm != null:
			_connect_signal_if_present(gm, "match_started", _on_match_started)
			_connect_signal_if_present(gm, "match_state_changed", _on_match_state_changed)
			_connect_signal_if_present(gm, "move_committed", _on_move_committed)
			_connect_signal_if_present(gm, "ai_thinking_changed", _on_ai_thinking_changed)
			_connect_signal_if_present(gm, "match_completed", _on_match_completed)
			_connected_game_manager = gm

	var tm: Node = _resolve_time_manager()
	if tm != _connected_time_manager:
		_disconnect_time_manager()
		if tm != null:
			_connect_signal_if_present(tm, "time_updated", _on_time_updated)
			_connected_time_manager = tm


func _disconnect_game_manager() -> void:
	if _connected_game_manager != null and is_instance_valid(_connected_game_manager):
		_disconnect_signal_if_present(_connected_game_manager, "match_started", _on_match_started)
		_disconnect_signal_if_present(_connected_game_manager, "match_state_changed", _on_match_state_changed)
		_disconnect_signal_if_present(_connected_game_manager, "move_committed", _on_move_committed)
		_disconnect_signal_if_present(_connected_game_manager, "ai_thinking_changed", _on_ai_thinking_changed)
		_disconnect_signal_if_present(_connected_game_manager, "match_completed", _on_match_completed)
	_connected_game_manager = null


func _disconnect_time_manager() -> void:
	if _connected_time_manager != null and is_instance_valid(_connected_time_manager):
		_disconnect_signal_if_present(_connected_time_manager, "time_updated", _on_time_updated)
	_connected_time_manager = null


func _connect_signal_if_present(node: Node, signal_name: String, target: Callable) -> void:
	if node.has_signal(signal_name) and not node.is_connected(signal_name, target):
		node.connect(signal_name, target)


func _disconnect_signal_if_present(node: Node, signal_name: String, target: Callable) -> void:
	if node.has_signal(signal_name) and node.is_connected(signal_name, target):
		node.disconnect(signal_name, target)


func _ensure_standalone_match_if_needed() -> void:
	var gm: Node = _resolve_game_manager("is_match_active")
	if gm == null:
		return
	if _is_match_active(gm) or _is_match_loaded(gm):
		return
	if gm.has_method("start_ai_match"):
		print_debug("GameplayScreen: No active match found on launch; starting standalone Easy (X) match.")
		gm.call("start_ai_match", DEFAULT_STANDALONE_DIFFICULTY, DEFAULT_STANDALONE_SIDE)


func _on_back_button_pressed() -> void:
	cancel_match_end_reveal()
	var gm: Node = _resolve_game_manager()
	if _is_match_active(gm):
		var sm: Node = _resolve_save_manager("flush_save")
		if sm != null:
			sm.call("flush_save")

	var tm: Node = _resolve_time_manager("pause")
	if tm != null:
		tm.call("pause")

	print_debug("GameplayScreen: Back requested, returning to Main Menu.")
	back_requested.emit()
	_transition_to_main_menu()


func _on_pause_button_pressed() -> void:
	_open_pause_overlay()


func _open_pause_overlay() -> bool:
	var gm: Node = _resolve_game_manager()
	if not _is_match_active(gm) or _is_any_modal_open():
		return false
	if _pause_overlay == null:
		return false
	_pause_overlay.open_pause(_get_mode_display_text(gm))
	_sync_board_interactivity(gm, _get_active_board(gm))
	if _pause_button != null:
		_pause_button.disabled = true
	if _undo_button != null:
		_undo_button.disabled = true
	return true


func _on_session_menu_id_pressed(menu_id: int) -> void:
	cancel_match_end_reveal()
	var gm: Node = _resolve_game_manager("restart_current_match")
	if gm == null:
		push_warning("GameplayScreen: GameManager unavailable for session menu action %d." % menu_id)
		return

	_paused_for_utility_modal = false
	_close_overlays_for_restart()

	if menu_id == MENU_ID_RESET_MATCH:
		print_debug("GameplayScreen: Session menu 'Reset Match' selected.")
		gm.call("restart_current_match", true)
	elif menu_id == MENU_ID_NEW_MATCH:
		print_debug("GameplayScreen: Session menu 'New Match' selected.")
		gm.call("restart_current_match", false)
	else:
		push_warning("GameplayScreen: Unknown session menu ID %d." % menu_id)
		return

	refresh_ui()


func _on_undo_button_pressed() -> void:
	_try_undo()


func _try_undo() -> bool:
	var gm: Node = _resolve_game_manager("undo_move")
	if gm == null or not _can_undo(gm):
		return false
	var undone: bool = bool(gm.call("undo_move"))
	if undone:
		refresh_ui()
	return undone


func _on_stats_button_pressed() -> void:
	if _statistics_screen == null or _is_any_modal_open() or _match_end_reveal_pending:
		return
	var gm: Node = _resolve_game_manager()
	_pause_timer_for_utility_modal(gm)
	var tab_key: String = _get_active_slot_key(gm)
	if tab_key.is_empty():
		tab_key = StatisticsScreen.TAB_EASY
	_statistics_screen.open_modal(tab_key)
	refresh_ui()


func _on_rules_button_pressed() -> void:
	if _how_to_play_modal == null or _is_any_modal_open() or _match_end_reveal_pending:
		return
	var gm: Node = _resolve_game_manager()
	_pause_timer_for_utility_modal(gm)
	_how_to_play_modal.open_modal()
	refresh_ui()


func _pause_timer_for_utility_modal(gm: Node) -> void:
	if not _is_match_active(gm):
		return
	if _is_pause_or_victory_open():
		return
	var tm: Node = _resolve_time_manager("pause")
	if tm == null:
		return
	if not _is_time_manager_manually_paused(tm):
		tm.call("pause")
		_paused_for_utility_modal = true


func _on_utility_modal_closed() -> void:
	var should_resume: bool = (
		_paused_for_utility_modal
		and not _is_any_modal_open()
		and _is_match_active(_resolve_game_manager())
	)
	if not _is_utility_modal_open():
		_paused_for_utility_modal = false
	if should_resume:
		var tm: Node = _resolve_time_manager("resume")
		if tm != null:
			tm.call("resume")
	refresh_ui()


func _on_board_cell_pressed(sub_board_index: int, cell_index: int) -> void:
	var gm: Node = _resolve_game_manager("submit_human_move")
	if gm == null:
		return
	if _is_any_modal_open() or not _is_match_active(gm) or _is_ai_thinking(gm):
		return
	gm.call("submit_human_move", sub_board_index, cell_index)


func _on_match_started() -> void:
	cancel_match_end_reveal()
	_paused_for_utility_modal = false
	_close_overlays_for_restart()
	refresh_ui()


func _on_match_state_changed() -> void:
	refresh_ui()


func _on_move_committed(_sub_board: int, _cell: int, _mark: int) -> void:
	refresh_ui()


func _on_ai_thinking_changed(_is_thinking: bool) -> void:
	refresh_ui()


func _on_match_completed(summary: Dictionary) -> void:
	_paused_for_utility_modal = false
	if _pause_overlay != null and _pause_overlay.visible:
		_pause_overlay.visible = false
	if _how_to_play_modal != null and _how_to_play_modal.visible:
		_how_to_play_modal.close_modal()
	_apply_bottom_controls_concealed(false)

	var gm: Node = _resolve_game_manager()
	var tm: Node = _resolve_time_manager()
	var board: UltimateBoard = _get_active_board(gm)
	var outcome_title: String = _compute_outcome_title_from_summary(summary, gm, board)
	var mode_subtitle: String = _get_mode_display_text(gm)

	var elapsed_seconds: int = 0
	if summary.has("elapsed_seconds"):
		elapsed_seconds = maxi(int(summary.get("elapsed_seconds", 0)), 0)
	elif tm != null and tm.has_method("get_elapsed_seconds"):
		elapsed_seconds = maxi(int(tm.call("get_elapsed_seconds")), 0)

	var stats_tab_key: String = str(summary.get("slot_key", "")).strip_edges().to_lower()
	if stats_tab_key.is_empty():
		stats_tab_key = _get_active_slot_key(gm)
	if stats_tab_key.is_empty():
		stats_tab_key = VictoryOverlay.DEFAULT_STATS_TAB

	_pending_victory_payload = {
		"outcome_title": outcome_title,
		"mode_subtitle": mode_subtitle,
		"elapsed_seconds": elapsed_seconds,
		"stats_tab_key": stats_tab_key,
	}

	var should_delay: bool = (
		match_end_reveal_delay_seconds > 0.0
		and (is_inside_tree() or _enforce_reveal_delay_in_headless)
	)

	if should_delay:
		_match_end_reveal_pending = true
		_match_end_reveal_remaining = match_end_reveal_delay_seconds
		refresh_ui()
		_lock_controls_for_match_end()
		print_debug("GameplayScreen: Delaying VictoryOverlay reveal by %.2fs." % match_end_reveal_delay_seconds)
		return

	cancel_match_end_reveal()
	refresh_ui()
	if _victory_overlay != null:
		_victory_overlay.open_victory(outcome_title, mode_subtitle, elapsed_seconds, stats_tab_key)
	_lock_controls_for_match_end()


func _open_pending_victory_overlay() -> void:
	var payload: Dictionary = _pending_victory_payload.duplicate()
	cancel_match_end_reveal()
	refresh_ui()
	if _victory_overlay != null and not payload.is_empty():
		_victory_overlay.open_victory(
			str(payload.get("outcome_title", VictoryOverlay.OUTCOME_VICTORY)),
			str(payload.get("mode_subtitle", "")),
			int(payload.get("elapsed_seconds", 0)),
			str(payload.get("stats_tab_key", VictoryOverlay.DEFAULT_STATS_TAB))
		)
	_lock_controls_for_match_end()


func _lock_controls_for_match_end() -> void:
	if _board_ui != null:
		_board_ui.set_interactive(false)
	if _undo_button != null:
		_undo_button.disabled = true
	if _pause_button != null:
		_pause_button.disabled = true
	if _match_end_reveal_pending:
		if _stats_button != null:
			_stats_button.disabled = true
		if _rules_button != null:
			_rules_button.disabled = true


func _on_time_updated(_seconds: int, formatted_str: String) -> void:
	if _timer_label != null:
		_timer_label.text = formatted_str


func _on_pause_overlay_resumed() -> void:
	refresh_ui()


func _on_victory_play_again_requested() -> void:
	_paused_for_utility_modal = false
	_apply_bottom_controls_concealed(false)
	var gm: Node = _resolve_game_manager("restart_current_match")
	if gm != null:
		gm.call("restart_current_match", false)
	refresh_ui()


func _on_victory_admire_board_requested() -> void:
	_apply_bottom_controls_concealed(true)
	refresh_ui()


func _on_victory_admire_mode_exited() -> void:
	_apply_bottom_controls_concealed(false)
	refresh_ui()


func _on_victory_statistics_requested(_tab_key: String) -> void:
	# VictoryOverlay already opens the shared StatisticsScreen instance.
	_paused_for_utility_modal = false
	if _board_ui != null:
		_board_ui.set_interactive(false)


func _on_overlay_main_menu_requested() -> void:
	back_requested.emit()


func _close_overlays_for_restart() -> void:
	if _pause_overlay != null and _pause_overlay.visible:
		_pause_overlay.visible = false
	if _victory_overlay != null and _victory_overlay.visible:
		_victory_overlay.close_overlay()
	if _statistics_screen != null and _statistics_screen.visible:
		_statistics_screen.close_modal()
	if _how_to_play_modal != null and _how_to_play_modal.visible:
		_how_to_play_modal.close_modal()
	_apply_bottom_controls_concealed(false)


func _apply_bottom_controls_concealed(concealed: bool) -> void:
	if _bottom_controls_concealed == concealed and _bottom_controls_row != null:
		if not concealed:
			return
	_bottom_controls_concealed = concealed
	# Keep BottomControlsRow visible with alpha 0 so ContentVBox height stays fixed
	# and BoardUI does not jump vertically during Admire Board mode.
	if _bottom_controls_row != null:
		_bottom_controls_row.visible = true
		_bottom_controls_row.modulate.a = 0.0 if concealed else 1.0
		_bottom_controls_row.mouse_filter = Control.MOUSE_FILTER_IGNORE if concealed else Control.MOUSE_FILTER_PASS

	var btn_filter: Control.MouseFilter = Control.MOUSE_FILTER_IGNORE if concealed else Control.MOUSE_FILTER_STOP
	for btn: Button in [_undo_button, _stats_button, _rules_button]:
		if btn != null:
			btn.mouse_filter = btn_filter
			if concealed:
				btn.disabled = true
				btn.focus_mode = Control.FOCUS_NONE
			else:
				btn.focus_mode = Control.FOCUS_ALL


func _update_turn_routing_banner(gm: Node, board: UltimateBoard) -> void:
	if _turn_label == null or _routing_label == null:
		return

	if board == null:
		_turn_label.text = "READY"
		_routing_label.text = FREE_MOVE_TEXT
		return

	if _match_end_reveal_pending:
		_turn_label.text = str(_pending_victory_payload.get("outcome_title", _compute_outcome_title_from_board(gm, board)))
		_routing_label.text = MATCH_COMPLETE_TEXT
		return

	if board.is_match_over() or _is_match_completed(gm):
		_turn_label.text = _compute_outcome_title_from_board(gm, board)
		_routing_label.text = MATCH_COMPLETE_TEXT
		return

	var mode: String = _get_mode(gm)
	var active_mark: int = board.current_player
	var mark_str: String = "X" if active_mark == UltimateBoard.PLAYER_X else "O"

	if mode == SaveManagerAutoLoad.MODE_PASS_AND_PLAY:
		_turn_label.text = "PLAYER %s'S TURN" % mark_str
	else:
		var human_mark: int = _get_human_mark(gm)
		if _is_ai_thinking(gm) or (human_mark != 0 and active_mark != human_mark):
			_turn_label.text = "AI THINKING... (%s)" % mark_str
		else:
			_turn_label.text = "YOUR TURN (%s)" % mark_str

	var target: int = board.active_target_board
	if target == UltimateBoard.FREE_MOVE:
		_routing_label.text = FREE_MOVE_TEXT
	elif target >= 0 and target < SUB_BOARD_NAMES.size():
		_routing_label.text = "PLAY IN %s BOARD" % SUB_BOARD_NAMES[target]
	else:
		_routing_label.text = FREE_MOVE_TEXT


func _sync_board_interactivity(gm: Node, board: UltimateBoard) -> void:
	if _board_ui == null:
		return
	var allow_input: bool = false
	if (
		not _match_end_reveal_pending
		and gm != null
		and board != null
		and _is_match_active(gm)
		and board.match_status == UltimateBoard.MatchStatus.IN_PROGRESS
	):
		if not _is_ai_thinking(gm) and not _is_any_modal_open():
			var mode: String = _get_mode(gm)
			if mode == SaveManagerAutoLoad.MODE_PASS_AND_PLAY:
				allow_input = true
			else:
				var human_mark: int = _get_human_mark(gm)
				allow_input = (human_mark == 0 or board.current_player == human_mark)
	_board_ui.set_interactive(allow_input)


func _compute_outcome_title_from_summary(summary: Dictionary, gm: Node, board: UltimateBoard) -> String:
	var outcome: String = str(summary.get("outcome", "")).strip_edges().to_lower()
	var mode: String = str(summary.get("mode", _get_mode(gm))).strip_edges().to_lower()
	var human_mark: int = int(summary.get("human_mark", _get_human_mark(gm)))
	var winner_mark: int = int(summary.get("winner_mark", board.get_winner() if board != null else UltimateBoard.EMPTY))
	var match_status: int = int(summary.get("match_status", int(board.match_status) if board != null else 0))

	if match_status == int(UltimateBoard.MatchStatus.MATCH_DRAW) or outcome == StatsManagerAutoLoad.OUTCOME_DRAW:
		return VictoryOverlay.OUTCOME_DRAW
	if mode == SaveManagerAutoLoad.MODE_VS_AI:
		if outcome == StatsManagerAutoLoad.OUTCOME_WIN or (winner_mark != UltimateBoard.EMPTY and winner_mark == human_mark):
			return VictoryOverlay.OUTCOME_VICTORY
		return VictoryOverlay.OUTCOME_DEFEAT
	if outcome == StatsManagerAutoLoad.OUTCOME_X_WIN or winner_mark == UltimateBoard.PLAYER_X:
		return VictoryOverlay.OUTCOME_PLAYER_X_WINS
	return VictoryOverlay.OUTCOME_PLAYER_O_WINS


func _compute_outcome_title_from_board(gm: Node, board: UltimateBoard) -> String:
	if board == null or board.match_status == UltimateBoard.MatchStatus.MATCH_DRAW:
		return VictoryOverlay.OUTCOME_DRAW
	var winner_mark: int = board.get_winner()
	var mode: String = _get_mode(gm)
	if mode == SaveManagerAutoLoad.MODE_VS_AI:
		var human_mark: int = _get_human_mark(gm)
		if winner_mark != UltimateBoard.EMPTY and winner_mark == human_mark:
			return VictoryOverlay.OUTCOME_VICTORY
		return VictoryOverlay.OUTCOME_DEFEAT
	if winner_mark == UltimateBoard.PLAYER_X:
		return VictoryOverlay.OUTCOME_PLAYER_X_WINS
	return VictoryOverlay.OUTCOME_PLAYER_O_WINS


func _transition_to_main_menu() -> void:
	if _scene_changer.is_valid():
		_scene_changer.call(MAIN_MENU_SCENE_PATH)
		return
	if not ResourceLoader.exists(MAIN_MENU_SCENE_PATH):
		push_warning("GameplayScreen: Main Menu scene not found at '%s'." % MAIN_MENU_SCENE_PATH)
		return
	if not is_inside_tree():
		push_warning("GameplayScreen: Cannot transition to '%s' while detached from SceneTree." % MAIN_MENU_SCENE_PATH)
		return
	var tree: SceneTree = get_tree()
	if tree == null:
		push_warning("GameplayScreen: SceneTree unavailable for transition to '%s'." % MAIN_MENU_SCENE_PATH)
		return
	var err: Error = tree.change_scene_to_file(MAIN_MENU_SCENE_PATH)
	if err != OK:
		push_warning("GameplayScreen: Failed to transition to '%s' (error %d)." % [MAIN_MENU_SCENE_PATH, err])


func _is_pause_or_victory_open() -> bool:
	return (
		(_pause_overlay != null and _pause_overlay.visible)
		or (_victory_overlay != null and _victory_overlay.visible)
	)


func _is_utility_modal_open() -> bool:
	return (
		(_statistics_screen != null and _statistics_screen.visible)
		or (_how_to_play_modal != null and _how_to_play_modal.visible)
	)


func _is_any_modal_open() -> bool:
	return _is_pause_or_victory_open() or _is_utility_modal_open()


func _get_mode_display_text(gm: Node) -> String:
	var mode: String = _get_mode(gm)
	if mode == SaveManagerAutoLoad.MODE_PASS_AND_PLAY:
		return str(MODE_LABELS[SaveManagerAutoLoad.SLOT_PASS_AND_PLAY])
	if mode == SaveManagerAutoLoad.MODE_VS_AI:
		var diff: String = _get_ai_difficulty(gm)
		if MODE_LABELS.has(diff):
			return str(MODE_LABELS[diff])
	var slot_key: String = _get_active_slot_key(gm)
	if MODE_LABELS.has(slot_key):
		return str(MODE_LABELS[slot_key])
	return str(MODE_LABELS[SaveManagerAutoLoad.SLOT_EASY])


func _get_active_board(gm: Node) -> UltimateBoard:
	if gm != null and gm.has_method("get_active_board"):
		return gm.call("get_active_board") as UltimateBoard
	return null


func _get_mode(gm: Node) -> String:
	if gm != null and gm.has_method("get_mode"):
		return str(gm.call("get_mode")).strip_edges().to_lower()
	return ""


func _get_ai_difficulty(gm: Node) -> String:
	if gm != null and gm.has_method("get_ai_difficulty"):
		return str(gm.call("get_ai_difficulty")).strip_edges().to_lower()
	return ""


func _get_active_slot_key(gm: Node) -> String:
	if gm != null and gm.has_method("get_active_slot_key"):
		return str(gm.call("get_active_slot_key")).strip_edges().to_lower()
	return ""


func _get_human_mark(gm: Node) -> int:
	if gm != null and gm.has_method("get_human_mark"):
		return int(gm.call("get_human_mark"))
	return 0


func _is_match_active(gm: Node) -> bool:
	if gm != null and gm.has_method("is_match_active"):
		return bool(gm.call("is_match_active"))
	return false


func _is_match_loaded(gm: Node) -> bool:
	if gm != null and gm.has_method("has_match_loaded"):
		return bool(gm.call("has_match_loaded"))
	return false


func _is_match_completed(gm: Node) -> bool:
	if gm != null and gm.has_method("is_match_completed"):
		return bool(gm.call("is_match_completed"))
	return false


func _is_ai_thinking(gm: Node) -> bool:
	if gm != null and gm.has_method("is_ai_thinking"):
		return bool(gm.call("is_ai_thinking"))
	return false


func _can_undo(gm: Node) -> bool:
	if gm != null and gm.has_method("can_undo"):
		return bool(gm.call("can_undo"))
	return false


func _get_formatted_timer_text(tm: Node) -> String:
	if tm != null and tm.has_method("get_formatted_time"):
		return str(tm.call("get_formatted_time"))
	if tm != null and tm.has_method("get_elapsed_seconds"):
		return TimeManagerAutoLoad.format_time(int(tm.call("get_elapsed_seconds")))
	return TimeManagerAutoLoad.format_time(0)


func _is_time_manager_manually_paused(tm: Node) -> bool:
	if tm != null and tm.has_method("is_manually_paused"):
		return bool(tm.call("is_manually_paused"))
	return false


func _mark_input_handled() -> void:
	if is_inside_tree():
		var viewport: Viewport = get_viewport()
		if viewport != null:
			viewport.set_input_as_handled()


func _resolve_game_manager(required_method: String = "") -> Node:
	if _node_satisfies_lookup(_game_manager, required_method):
		return _game_manager
	return _lookup_autoload("GameManager", required_method)


func _resolve_time_manager(required_method: String = "") -> Node:
	if _node_satisfies_lookup(_time_manager, required_method):
		return _time_manager
	return _lookup_autoload("TimeManager", required_method)


func _resolve_save_manager(required_method: String = "") -> Node:
	if _node_satisfies_lookup(_save_manager, required_method):
		return _save_manager
	return _lookup_autoload("SaveManager", required_method)


func _resolve_stats_manager(required_method: String = "") -> Node:
	if _node_satisfies_lookup(_stats_manager, required_method):
		return _stats_manager
	return _lookup_autoload("StatsManager", required_method)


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
	# so screens resolve sibling autoload stand-ins cleanly.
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
