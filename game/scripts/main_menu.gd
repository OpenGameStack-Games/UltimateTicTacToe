class_name MainMenu
extends Control

## Root 1930s monochrome portrait Main Menu controller for Ultimate Tic-Tac-Toe.
##
## Hosts the mascot centerpiece, faux-bold title and subtitle, five direct
## primary mode buttons (Easy, Medium, Hard, Expert, Pass & Play) that dynamically
## switch to "Resume <Mode>" when an active save exists in SaveManager, an
## HSeparator, and three secondary utility buttons (Statistics, How to Play,
## Credits). Coordinates PlayAsModal, StatisticsScreen, HowToPlayModal, and
## CreditsModal so only one menu overlay is visible at a time.

const GAMEPLAY_SCENE_PATH: String = "res://scenes/gameplay_screen.tscn"

const MODE_LABELS: Dictionary = {
	SaveManagerAutoLoad.SLOT_EASY: "Easy",
	SaveManagerAutoLoad.SLOT_MEDIUM: "Medium",
	SaveManagerAutoLoad.SLOT_HARD: "Hard",
	SaveManagerAutoLoad.SLOT_EXPERT: "Expert",
	SaveManagerAutoLoad.SLOT_PASS_AND_PLAY: "Pass & Play",
}

const RESUME_LABELS: Dictionary = {
	SaveManagerAutoLoad.SLOT_EASY: "Resume Easy",
	SaveManagerAutoLoad.SLOT_MEDIUM: "Resume Medium",
	SaveManagerAutoLoad.SLOT_HARD: "Resume Hard",
	SaveManagerAutoLoad.SLOT_EXPERT: "Resume Expert",
	SaveManagerAutoLoad.SLOT_PASS_AND_PLAY: "Resume Pass & Play",
}

const PRIMARY_BUTTON_NAMES: Dictionary = {
	SaveManagerAutoLoad.SLOT_EASY: "EasyButton",
	SaveManagerAutoLoad.SLOT_MEDIUM: "MediumButton",
	SaveManagerAutoLoad.SLOT_HARD: "HardButton",
	SaveManagerAutoLoad.SLOT_EXPERT: "ExpertButton",
	SaveManagerAutoLoad.SLOT_PASS_AND_PLAY: "PassPlayButton",
}

var _save_manager: Node = null
var _game_manager: Node = null
var _time_manager: Node = null
var _scene_changer: Callable = Callable()
var _nodes_ready: bool = false

var _background: ColorRect = null
var _safe_area_layout: SafeAreaLayout = null
var _mascot_texture: TextureRect = null
var _title_label: Label = null
var _subtitle_label: Label = null
var _menu_separator: HSeparator = null
var _primary_buttons: Dictionary = {}
var _stats_button: Button = null
var _how_to_play_button: Button = null
var _credits_button: Button = null

var _play_as_modal: PlayAsModal = null
var _statistics_screen: StatisticsScreen = null
var _how_to_play_modal: HowToPlayModal = null
var _credits_modal: CreditsModal = null


func _ready() -> void:
	_ensure_initialized()
	refresh_resume_buttons()


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_VISIBILITY_CHANGED:
			if visible and _nodes_ready:
				refresh_resume_buttons()
		NOTIFICATION_APPLICATION_FOCUS_IN:
			if _nodes_ready:
				refresh_resume_buttons()


## Injects or clears manager dependencies for deterministic headless testing.
## Passing `null` falls back to 3-step ancestor-aware autoload lookup.
func set_managers(save_manager: Node, game_manager: Node, time_manager: Node = null) -> void:
	_save_manager = save_manager
	_game_manager = game_manager
	_time_manager = time_manager
	if _nodes_ready or get_child_count() > 0:
		_ensure_initialized()
		refresh_resume_buttons()


## Overrides scene transitions with a custom Callable `(scene_path: String)` for tests.
## Pass `Callable()` to restore default `ResourceLoader.exists()` + `change_scene_to_file()`.
func set_scene_changer(changer: Callable) -> void:
	_scene_changer = changer


## Queries SaveManager across all five mode slots and updates primary button labels
## between "<Mode>" and "Resume <Mode>".
func refresh_resume_buttons() -> void:
	_ensure_initialized()
	var sm: Node = _resolve_save_manager()
	for slot_key: String in SaveManagerAutoLoad.VALID_SLOTS:
		var btn: Button = _primary_buttons.get(slot_key, null) as Button
		if btn == null:
			continue
		var has_saved_match: bool = false
		if sm != null and sm.has_method("has_save"):
			has_saved_match = bool(sm.call("has_save", slot_key))
		if has_saved_match:
			btn.text = str(RESUME_LABELS.get(slot_key, MODE_LABELS.get(slot_key, "")))
		else:
			btn.text = str(MODE_LABELS.get(slot_key, ""))


func _ensure_initialized() -> void:
	if _nodes_ready:
		return
	_cache_nodes()
	_connect_controls()
	_nodes_ready = true


func _cache_nodes() -> void:
	_background = get_node_or_null("Background") as ColorRect
	if _background != null:
		_background.color = ThemeConstants.COLOR_BG_DARK
		_background.mouse_filter = Control.MOUSE_FILTER_STOP
	else:
		push_error("MainMenu: Missing Background ColorRect node.")

	_safe_area_layout = get_node_or_null("SafeAreaLayout") as SafeAreaLayout
	if _safe_area_layout == null:
		push_error("MainMenu: Missing SafeAreaLayout node.")

	var content_base: String = "SafeAreaLayout/ContentVBox"
	_mascot_texture = get_node_or_null(content_base + "/MascotTexture") as TextureRect
	_title_label = get_node_or_null(content_base + "/TitleVBox/TitleLabel") as Label
	_subtitle_label = get_node_or_null(content_base + "/TitleVBox/SubtitleLabel") as Label

	var buttons_base: String = content_base + "/MenuButtonsVBox"
	_primary_buttons.clear()
	for slot_key: String in SaveManagerAutoLoad.VALID_SLOTS:
		var node_name: String = str(PRIMARY_BUTTON_NAMES.get(slot_key, ""))
		var btn: Button = get_node_or_null(buttons_base + "/" + node_name) as Button
		if btn != null:
			_primary_buttons[slot_key] = btn
		else:
			push_error("MainMenu: Missing primary mode button '%s'." % node_name)

	_menu_separator = get_node_or_null(buttons_base + "/MenuSeparator") as HSeparator
	_stats_button = get_node_or_null(buttons_base + "/StatsButton") as Button
	_how_to_play_button = get_node_or_null(buttons_base + "/HowToPlayButton") as Button
	_credits_button = get_node_or_null(buttons_base + "/CreditsButton") as Button

	if _mascot_texture == null:
		push_error("MainMenu: Missing MascotTexture node.")
	if _title_label == null:
		push_error("MainMenu: Missing TitleLabel node.")
	if _subtitle_label == null:
		push_error("MainMenu: Missing SubtitleLabel node.")
	if _menu_separator == null:
		push_error("MainMenu: Missing MenuSeparator node.")
	if _stats_button == null:
		push_error("MainMenu: Missing StatsButton node.")
	if _how_to_play_button == null:
		push_error("MainMenu: Missing HowToPlayButton node.")
	if _credits_button == null:
		push_error("MainMenu: Missing CreditsButton node.")

	_play_as_modal = get_node_or_null("PlayAsModal") as PlayAsModal
	_statistics_screen = get_node_or_null("StatisticsScreen") as StatisticsScreen
	_how_to_play_modal = get_node_or_null("HowToPlayModal") as HowToPlayModal
	_credits_modal = get_node_or_null("CreditsModal") as CreditsModal

	if _play_as_modal == null:
		push_error("MainMenu: Missing PlayAsModal node.")
	if _statistics_screen == null:
		push_error("MainMenu: Missing StatisticsScreen node.")
	if _how_to_play_modal == null:
		push_error("MainMenu: Missing HowToPlayModal node.")
	if _credits_modal == null:
		push_error("MainMenu: Missing CreditsModal node.")


func _connect_controls() -> void:
	if not visibility_changed.is_connected(_on_visibility_changed):
		visibility_changed.connect(_on_visibility_changed)

	for slot_key: String in SaveManagerAutoLoad.VALID_SLOTS:
		var btn: Button = _primary_buttons.get(slot_key, null) as Button
		if btn == null:
			continue
		var callback: Callable = _on_primary_mode_button_pressed.bind(slot_key)
		if not btn.pressed.is_connected(callback):
			btn.pressed.connect(callback)

	if _stats_button != null and not _stats_button.pressed.is_connected(_on_stats_button_pressed):
		_stats_button.pressed.connect(_on_stats_button_pressed)
	if _how_to_play_button != null and not _how_to_play_button.pressed.is_connected(_on_how_to_play_button_pressed):
		_how_to_play_button.pressed.connect(_on_how_to_play_button_pressed)
	if _credits_button != null and not _credits_button.pressed.is_connected(_on_credits_button_pressed):
		_credits_button.pressed.connect(_on_credits_button_pressed)

	if _play_as_modal != null:
		if not _play_as_modal.side_selected.is_connected(_on_play_as_side_selected):
			_play_as_modal.side_selected.connect(_on_play_as_side_selected)
		if not _play_as_modal.cancelled.is_connected(_on_modal_closed):
			_play_as_modal.cancelled.connect(_on_modal_closed)

	if _statistics_screen != null and not _statistics_screen.closed.is_connected(_on_modal_closed):
		_statistics_screen.closed.connect(_on_modal_closed)
	if _how_to_play_modal != null and not _how_to_play_modal.closed.is_connected(_on_modal_closed):
		_how_to_play_modal.closed.connect(_on_modal_closed)
	if _credits_modal != null and not _credits_modal.closed.is_connected(_on_modal_closed):
		_credits_modal.closed.connect(_on_modal_closed)


func _on_visibility_changed() -> void:
	if visible and _nodes_ready:
		refresh_resume_buttons()


func _on_modal_closed() -> void:
	if _nodes_ready:
		refresh_resume_buttons()


func _on_primary_mode_button_pressed(slot_key: String) -> void:
	var sm: Node = _resolve_save_manager()
	var has_saved_match: bool = false
	if sm != null and sm.has_method("has_save"):
		has_saved_match = bool(sm.call("has_save", slot_key))

	if has_saved_match:
		_close_other_menu_modals()
		var gm_resume: Node = _resolve_game_manager("resume_slot")
		if gm_resume == null:
			push_warning("MainMenu: GameManager unavailable, cannot resume slot '%s'." % slot_key)
			return
		var resumed: bool = bool(gm_resume.call("resume_slot", slot_key))
		if not resumed:
			push_warning("MainMenu: Failed to resume slot '%s', refreshing resume labels." % slot_key)
			refresh_resume_buttons()
			return
		print_debug("MainMenu: Resumed slot '%s'." % slot_key)
		_transition_to_gameplay()
		return

	if slot_key == SaveManagerAutoLoad.SLOT_PASS_AND_PLAY:
		_close_other_menu_modals()
		var gm_pp: Node = _resolve_game_manager("start_pass_and_play_match")
		if gm_pp == null:
			push_warning("MainMenu: GameManager unavailable, cannot start Pass & Play match.")
			return
		gm_pp.call("start_pass_and_play_match")
		_start_match_timer()
		print_debug("MainMenu: Started fresh Pass & Play match.")
		_transition_to_gameplay()
		return

	_close_other_menu_modals(_play_as_modal)
	if _play_as_modal != null and is_instance_valid(_play_as_modal):
		_play_as_modal.open_for_difficulty(slot_key)


func _on_play_as_side_selected(difficulty: String, side_choice: String) -> void:
	var gm: Node = _resolve_game_manager("start_ai_match")
	if gm == null:
		push_warning("MainMenu: GameManager unavailable, cannot start AI match.")
		return
	gm.call("start_ai_match", difficulty, side_choice)
	_start_match_timer()
	print_debug("MainMenu: Started AI match (difficulty='%s', side='%s')." % [difficulty, side_choice])
	_transition_to_gameplay()


func _on_stats_button_pressed() -> void:
	_close_other_menu_modals(_statistics_screen)
	if _statistics_screen != null and is_instance_valid(_statistics_screen):
		_statistics_screen.open_modal()


func _on_how_to_play_button_pressed() -> void:
	_close_other_menu_modals(_how_to_play_modal)
	if _how_to_play_modal != null and is_instance_valid(_how_to_play_modal):
		_how_to_play_modal.open_modal()


func _on_credits_button_pressed() -> void:
	_close_other_menu_modals(_credits_modal)
	if _credits_modal != null and is_instance_valid(_credits_modal):
		_credits_modal.open_modal()


func _close_other_menu_modals(except_modal: Control = null) -> void:
	var modals: Array[Control] = [
		_play_as_modal,
		_statistics_screen,
		_how_to_play_modal,
		_credits_modal,
	]
	for modal: Control in modals:
		if modal == null or not is_instance_valid(modal) or modal == except_modal:
			continue
		if not modal.visible:
			continue
		if modal.has_method("close_modal"):
			modal.call("close_modal")
		else:
			modal.visible = false


func _start_match_timer() -> void:
	var tm: Node = _resolve_time_manager()
	if tm != null and tm.has_method("start"):
		tm.call("start", 0)


func _transition_to_gameplay() -> void:
	print_debug("MainMenu: Transitioning to '%s'." % GAMEPLAY_SCENE_PATH)
	if _scene_changer.is_valid():
		_scene_changer.call(GAMEPLAY_SCENE_PATH)
		return
	if not ResourceLoader.exists(GAMEPLAY_SCENE_PATH):
		push_warning("MainMenu: Gameplay scene not found at '%s'." % GAMEPLAY_SCENE_PATH)
		return
	if not is_inside_tree():
		push_warning("MainMenu: Cannot transition to '%s' while detached from SceneTree." % GAMEPLAY_SCENE_PATH)
		return
	var tree: SceneTree = get_tree()
	if tree == null:
		push_warning("MainMenu: SceneTree unavailable for transition to '%s'." % GAMEPLAY_SCENE_PATH)
		return
	var err: Error = tree.change_scene_to_file(GAMEPLAY_SCENE_PATH)
	if err != OK:
		push_warning("MainMenu: Failed to transition to '%s' (error %d)." % [GAMEPLAY_SCENE_PATH, err])


func _resolve_save_manager() -> Node:
	if _node_satisfies_lookup(_save_manager, "has_save"):
		return _save_manager
	return _lookup_autoload("SaveManager", "has_save")


func _resolve_game_manager(required_method: String = "") -> Node:
	if _node_satisfies_lookup(_game_manager, required_method):
		return _game_manager
	return _lookup_autoload("GameManager", required_method)


func _resolve_time_manager() -> Node:
	if _node_satisfies_lookup(_time_manager, "start"):
		return _time_manager
	return _lookup_autoload("TimeManager", "start")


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
