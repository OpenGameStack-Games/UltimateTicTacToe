class_name HowToPlayModal
extends Control

## 1930s portrait How to Play modal overlay for Ultimate Tic-Tac-Toe.
##
## Presents concise gameplay rules inside a full-viewport, non-scrolling card
## backed by RulesTextScaler so content fits cleanly on 720x1280 and shorter
## portrait viewports. Supports dismissal via the Got It button, Escape
## (ui_cancel), and Android hardware Back (NOTIFICATION_WM_GO_BACK_REQUEST).

signal closed

var _safe_area_layout: SafeAreaLayout = null
var _rules_text: RulesTextScaler = null
var _close_button: Button = null


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	_cache_nodes()
	_connect_controls()
	if is_visible_in_tree():
		refresh_layout()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and visible:
		close_modal()


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("ui_cancel"):
		close_modal()
		var viewport: Viewport = get_viewport()
		if viewport != null:
			viewport.set_input_as_handled()


## Shows the modal overlay and recalculates safe-area insets and rules text scaling.
func open_modal() -> void:
	if _safe_area_layout == null or _rules_text == null or _close_button == null:
		_cache_nodes()
	_connect_controls()
	visible = true
	refresh_layout()
	if is_inside_tree():
		call_deferred("_scale_rules_text")
	print_debug("HowToPlayModal: Opened.")


## Hides the modal overlay and emits closed when transitioning from visible.
func close_modal() -> void:
	if not visible:
		return
	visible = false
	print_debug("HowToPlayModal: Closed.")
	closed.emit()


## Reapplies safe-area margins and runs RulesTextScaler to fit current bounds.
func refresh_layout() -> void:
	if _safe_area_layout == null or _rules_text == null:
		_cache_nodes()
	if _safe_area_layout != null and is_instance_valid(_safe_area_layout):
		_safe_area_layout.apply_safe_area_margins()
	_scale_rules_text()


func _cache_nodes() -> void:
	_safe_area_layout = get_node_or_null("SafeAreaLayout") as SafeAreaLayout
	_rules_text = get_node_or_null("SafeAreaLayout/CardPanel/ContentVBox/RulesText") as RulesTextScaler
	_close_button = get_node_or_null("SafeAreaLayout/CardPanel/ContentVBox/CloseButton") as Button

	if _safe_area_layout == null:
		push_error("HowToPlayModal: Missing SafeAreaLayout node.")
	if _rules_text == null:
		push_error("HowToPlayModal: Missing RulesText node.")
	if _close_button == null:
		push_error("HowToPlayModal: Missing CloseButton node.")


func _connect_controls() -> void:
	if _close_button != null and not _close_button.pressed.is_connected(_on_close_button_pressed):
		_close_button.pressed.connect(_on_close_button_pressed)


func _on_close_button_pressed() -> void:
	close_modal()


func _scale_rules_text() -> void:
	if _rules_text == null or not is_instance_valid(_rules_text):
		return
	_rules_text.scale_text_to_fit()
