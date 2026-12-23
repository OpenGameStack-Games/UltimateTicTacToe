class_name PauseOverlay
extends Control

## Full-screen opaque 1930s monochrome Pause Overlay for Ultimate Tic-Tac-Toe.
##
## Conceals the active 9x9 board behind a 100% opaque `#121212` backdrop while
## paused, halts `TimeManager`, supports resuming via the inverted "Resume"
## button, `Escape` (`ui_cancel`), or Android Back (`NOTIFICATION_WM_GO_BACK_REQUEST`),
## and flushes active mid-match saves via `SaveManager.flush_save()` before
## transitioning to Main Menu while keeping `TimeManager` paused.

## Emitted when the player resumes play from the pause overlay.
signal resumed

## Emitted when the player chooses to return to the Main Menu from pause.
signal main_menu_requested

const MAIN_MENU_SCENE_PATH: String = "res://scenes/main_menu.tscn"
const DEFAULT_MODE_SUBTITLE: String = "VS. AI - EASY"
const CARD_MIN_WIDTH: float = 580.0

var _time_manager: Node = null
var _save_manager: Node = null
var _nodes_ready: bool = false

var _backdrop: ColorRect = null
var _safe_area_layout: SafeAreaLayout = null
var _card_panel: PanelContainer = null
var _mascot_texture: TextureRect = null
var _title_label: Label = null
var _mode_subtitle_label: Label = null
var _resume_button: Button = null
var _main_menu_button: Button = null


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_STOP
	_ensure_initialized()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and visible:
		close_pause()
		_mark_input_handled()


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("ui_cancel"):
		close_pause()
		_mark_input_handled()


## Injects or clears `TimeManager` and optional `SaveManager` dependencies for
## deterministic headless tests. Passing `null` falls back to 3-step autoload lookup.
func set_managers(time_manager: Node, save_manager: Node = null) -> void:
	_time_manager = time_manager
	_save_manager = save_manager


## Pauses `TimeManager`, updates the mode subtitle when non-empty, displays the
## opaque pause card, refreshes safe-area margins, and focuses `ResumeButton`.
func open_pause(mode_subtitle: String = "") -> void:
	_ensure_initialized()
	var tm: Node = _resolve_time_manager()
	if tm != null and tm.has_method("pause"):
		tm.call("pause")

	var trimmed_subtitle: String = mode_subtitle.strip_edges()
	if not trimmed_subtitle.is_empty() and _mode_subtitle_label != null:
		_mode_subtitle_label.text = trimmed_subtitle

	visible = true
	if _safe_area_layout != null and is_instance_valid(_safe_area_layout):
		_safe_area_layout.apply_safe_area_margins()
	if is_inside_tree() and _resume_button != null and is_instance_valid(_resume_button):
		_resume_button.grab_focus()
	print_debug("PauseOverlay: Opened (subtitle='%s')." % (_mode_subtitle_label.text if _mode_subtitle_label != null else ""))


## Resumes `TimeManager`, hides the overlay, and emits `resumed`.
## Safe no-op when the overlay is already hidden.
func close_pause() -> void:
	if not visible:
		return
	_ensure_initialized()
	var tm: Node = _resolve_time_manager()
	if tm != null and tm.has_method("resume"):
		tm.call("resume")

	visible = false
	print_debug("PauseOverlay: Resumed play.")
	resumed.emit()


func _ensure_initialized() -> void:
	if _nodes_ready:
		return
	_cache_nodes()
	_connect_controls()
	_nodes_ready = true


func _cache_nodes() -> void:
	_backdrop = get_node_or_null("Backdrop") as ColorRect
	if _backdrop != null:
		_backdrop.color = ThemeConstants.COLOR_BG_DARK
		_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	else:
		push_error("PauseOverlay: Missing Backdrop ColorRect node.")

	_safe_area_layout = get_node_or_null("SafeAreaLayout") as SafeAreaLayout
	if _safe_area_layout == null:
		push_error("PauseOverlay: Missing SafeAreaLayout node.")

	var card_base: String = "SafeAreaLayout/CardCenter/CardPanel"
	_card_panel = get_node_or_null(card_base) as PanelContainer
	if _card_panel == null:
		push_error("PauseOverlay: Missing SafeAreaLayout/CardCenter/CardPanel node.")

	var content_base: String = card_base + "/ContentVBox"
	_mascot_texture = get_node_or_null(content_base + "/MascotTexture") as TextureRect
	_title_label = get_node_or_null(content_base + "/TitleLabel") as Label
	_mode_subtitle_label = get_node_or_null(content_base + "/ModeSubtitleLabel") as Label
	_resume_button = get_node_or_null(content_base + "/ButtonsVBox/ResumeButton") as Button
	_main_menu_button = get_node_or_null(content_base + "/ButtonsVBox/MainMenuButton") as Button

	if _mascot_texture == null:
		push_error("PauseOverlay: Missing MascotTexture node.")
	if _title_label == null:
		push_error("PauseOverlay: Missing TitleLabel node.")
	if _mode_subtitle_label == null:
		push_error("PauseOverlay: Missing ModeSubtitleLabel node.")
	if _resume_button == null:
		push_error("PauseOverlay: Missing ResumeButton node.")
	if _main_menu_button == null:
		push_error("PauseOverlay: Missing MainMenuButton node.")


func _connect_controls() -> void:
	if _resume_button != null and not _resume_button.pressed.is_connected(_on_resume_button_pressed):
		_resume_button.pressed.connect(_on_resume_button_pressed)
	if _main_menu_button != null and not _main_menu_button.pressed.is_connected(_on_main_menu_button_pressed):
		_main_menu_button.pressed.connect(_on_main_menu_button_pressed)


func _on_resume_button_pressed() -> void:
	close_pause()


func _on_main_menu_button_pressed() -> void:
	var sm: Node = _resolve_save_manager()
	if sm != null and sm.has_method("flush_save"):
		sm.call("flush_save")

	print_debug("PauseOverlay: Main Menu requested (keeping TimeManager paused).")
	main_menu_requested.emit()

	if ResourceLoader.exists(MAIN_MENU_SCENE_PATH) and is_inside_tree():
		var tree: SceneTree = get_tree()
		if tree != null:
			var err: Error = tree.change_scene_to_file(MAIN_MENU_SCENE_PATH)
			if err != OK:
				push_warning("PauseOverlay: Failed to transition to Main Menu (error %d)." % err)


func _mark_input_handled() -> void:
	if is_inside_tree():
		var viewport: Viewport = get_viewport()
		if viewport != null:
			viewport.set_input_as_handled()


func _resolve_time_manager() -> Node:
	if _node_satisfies_lookup(_time_manager, "pause"):
		return _time_manager
	return _lookup_autoload("TimeManager", "pause")


func _resolve_save_manager() -> Node:
	if _node_satisfies_lookup(_save_manager, "flush_save"):
		return _save_manager
	return _lookup_autoload("SaveManager", "flush_save")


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
