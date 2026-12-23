class_name PlayAsModal
extends Control

## Compact 1930s monochrome "PLAY AS" side-selection popup for Ultimate Tic-Tac-Toe.
##
## Presented over the Main Menu when starting a fresh Single Player vs. AI match
## so the player can choose X (First), O (Second), or Random. Supports clean
## dismissal via Cancel, the top-right close button, Escape (ui_cancel), and
## Android hardware Back (NOTIFICATION_WM_GO_BACK_REQUEST).

## Emitted when the player picks a starting side for the selected AI difficulty.
signal side_selected(difficulty: String, side_choice: String)

## Emitted when the popup transitions from visible to hidden without choosing a side.
signal cancelled

const VALID_DIFFICULTIES: Array[String] = [
	SaveManagerAutoLoad.SLOT_EASY,
	SaveManagerAutoLoad.SLOT_MEDIUM,
	SaveManagerAutoLoad.SLOT_HARD,
	SaveManagerAutoLoad.SLOT_EXPERT,
]

const DIFFICULTY_LABELS: Dictionary = {
	SaveManagerAutoLoad.SLOT_EASY: "Easy",
	SaveManagerAutoLoad.SLOT_MEDIUM: "Medium",
	SaveManagerAutoLoad.SLOT_HARD: "Hard",
	SaveManagerAutoLoad.SLOT_EXPERT: "Expert",
}

var _selected_difficulty: String = SaveManagerAutoLoad.SLOT_EASY
var _nodes_ready: bool = false

var _backdrop: ColorRect = null
var _safe_area_layout: SafeAreaLayout = null
var _card_panel: PanelContainer = null
var _title_label: Label = null
var _difficulty_label: Label = null
var _close_button: Button = null
var _play_as_x_button: Button = null
var _play_as_o_button: Button = null
var _play_as_random_button: Button = null
var _cancel_button: Button = null


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	_ensure_initialized()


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


## Opens the popup configured for `difficulty` ("easy", "medium", "hard", or "expert").
## Unknown values log a warning and default to "easy".
func open_for_difficulty(difficulty: String) -> void:
	_ensure_initialized()
	var normalized: String = difficulty.strip_edges().to_lower()
	if not VALID_DIFFICULTIES.has(normalized):
		push_warning("PlayAsModal.open_for_difficulty: Unknown difficulty '%s', defaulting to 'easy'." % difficulty)
		normalized = SaveManagerAutoLoad.SLOT_EASY

	_selected_difficulty = normalized
	if _difficulty_label != null:
		_difficulty_label.text = str(DIFFICULTY_LABELS.get(_selected_difficulty, "Easy"))

	visible = true
	if _safe_area_layout != null and is_instance_valid(_safe_area_layout):
		_safe_area_layout.apply_safe_area_margins()
	if is_inside_tree() and _play_as_x_button != null and is_instance_valid(_play_as_x_button):
		_play_as_x_button.grab_focus()
	print_debug("PlayAsModal: Opened for difficulty '%s'." % _selected_difficulty)


## Hides the popup and emits `cancelled` when transitioning from visible.
func close_modal() -> void:
	if not visible:
		return
	visible = false
	print_debug("PlayAsModal: Cancelled for difficulty '%s'." % _selected_difficulty)
	cancelled.emit()


## Returns the currently selected AI difficulty key ("easy", "medium", "hard", or "expert").
func get_selected_difficulty() -> String:
	return _selected_difficulty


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
			0.94
		)
		_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	else:
		push_error("PlayAsModal: Missing Backdrop ColorRect node.")

	_safe_area_layout = get_node_or_null("SafeAreaLayout") as SafeAreaLayout
	if _safe_area_layout == null:
		push_error("PlayAsModal: Missing SafeAreaLayout node.")

	var card_base: String = "SafeAreaLayout/CardCenter/CardPanel"
	_card_panel = get_node_or_null(card_base) as PanelContainer
	if _card_panel == null:
		push_error("PlayAsModal: Missing CardPanel node.")

	var content_base: String = card_base + "/ContentVBox"
	_title_label = get_node_or_null(content_base + "/HeaderRow/TitleLabel") as Label
	_close_button = get_node_or_null(content_base + "/HeaderRow/CloseButton") as Button
	_difficulty_label = get_node_or_null(content_base + "/DifficultyLabel") as Label
	_play_as_x_button = get_node_or_null(content_base + "/ChoicesVBox/PlayAsXButton") as Button
	_play_as_o_button = get_node_or_null(content_base + "/ChoicesVBox/PlayAsOButton") as Button
	_play_as_random_button = get_node_or_null(content_base + "/ChoicesVBox/PlayAsRandomButton") as Button
	_cancel_button = get_node_or_null(content_base + "/CancelButton") as Button

	if _title_label == null:
		push_error("PlayAsModal: Missing TitleLabel node.")
	if _close_button == null:
		push_error("PlayAsModal: Missing CloseButton node.")
	if _difficulty_label == null:
		push_error("PlayAsModal: Missing DifficultyLabel node.")
	if _play_as_x_button == null:
		push_error("PlayAsModal: Missing PlayAsXButton node.")
	if _play_as_o_button == null:
		push_error("PlayAsModal: Missing PlayAsOButton node.")
	if _play_as_random_button == null:
		push_error("PlayAsModal: Missing PlayAsRandomButton node.")
	if _cancel_button == null:
		push_error("PlayAsModal: Missing CancelButton node.")


func _connect_controls() -> void:
	if _close_button != null and not _close_button.pressed.is_connected(_on_cancel_pressed):
		_close_button.pressed.connect(_on_cancel_pressed)
	if _cancel_button != null and not _cancel_button.pressed.is_connected(_on_cancel_pressed):
		_cancel_button.pressed.connect(_on_cancel_pressed)
	if _play_as_x_button != null and not _play_as_x_button.pressed.is_connected(_on_side_x_pressed):
		_play_as_x_button.pressed.connect(_on_side_x_pressed)
	if _play_as_o_button != null and not _play_as_o_button.pressed.is_connected(_on_side_o_pressed):
		_play_as_o_button.pressed.connect(_on_side_o_pressed)
	if _play_as_random_button != null and not _play_as_random_button.pressed.is_connected(_on_side_random_pressed):
		_play_as_random_button.pressed.connect(_on_side_random_pressed)


func _on_side_x_pressed() -> void:
	_select_side(SaveManagerAutoLoad.SIDE_X)


func _on_side_o_pressed() -> void:
	_select_side(SaveManagerAutoLoad.SIDE_O)


func _on_side_random_pressed() -> void:
	_select_side(SaveManagerAutoLoad.SIDE_RANDOM)


func _on_cancel_pressed() -> void:
	close_modal()


func _select_side(side_choice: String) -> void:
	visible = false
	print_debug("PlayAsModal: Selected side '%s' for difficulty '%s'." % [side_choice, _selected_difficulty])
	side_selected.emit(_selected_difficulty, side_choice)


func _mark_input_handled() -> void:
	if is_inside_tree():
		var viewport: Viewport = get_viewport()
		if viewport != null:
			viewport.set_input_as_handled()
