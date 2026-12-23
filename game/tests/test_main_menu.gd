extends "res://tests/test_base.gd"

## Unit tests for MainMenu and PlayAsModal covering main.tscn entry instancing,
## 720x1280 portrait layout and bounds, dynamic per-slot Resume labels, AI and
## Pass & Play launch flows, PlayAsModal dismissal paths, sibling modal
## coordination, headless 3-step autoload lookup, and Web/HTML5 font fallbacks.

const MAIN_SCENE_PATH: String = "res://scenes/main.tscn"
const MAIN_MENU_SCENE_PATH: String = "res://scenes/main_menu.tscn"
const MAIN_MENU_SCRIPT_PATH: String = "res://scripts/main_menu.gd"
const PLAY_AS_SCENE_PATH: String = "res://scenes/play_as_modal.tscn"
const PLAY_AS_SCRIPT_PATH: String = "res://scripts/play_as_modal.gd"
const MASCOT_ICON_PATH: String = "res://assets/icons/icon.png"
const GAMEPLAY_SCENE_PATH: String = "res://scenes/gameplay_screen.tscn"
const DEJAVU_PATH: String = "res://assets/fonts/DejaVuSans.ttf"
const SYMBOLS_PATH: String = "res://assets/fonts/NotoSansSymbols-Regular.ttf"


class SpyGameManager extends Node:
	var resume_calls: Array[String] = []
	var start_ai_calls: Array[Dictionary] = []
	var start_pp_calls: int = 0
	var resume_return_value: bool = true

	func resume_slot(slot_key: String) -> bool:
		resume_calls.append(slot_key)
		return resume_return_value

	func start_ai_match(difficulty: String, side_choice: String) -> void:
		start_ai_calls.append({
			"difficulty": difficulty,
			"side_choice": side_choice,
		})

	func start_pass_and_play_match() -> void:
		start_pp_calls += 1


class SpyTimeManager extends Node:
	var start_calls: Array[int] = []

	func start(initial_seconds: int = 0) -> void:
		start_calls.append(initial_seconds)


class SpySaveManager extends Node:
	var saved_slots: Dictionary = {}
	var has_save_calls: Array[String] = []

	func has_save(slot_key: String) -> bool:
		has_save_calls.append(slot_key)
		return bool(saved_slots.get(slot_key, false))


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


func _make_temp_save_dir() -> String:
	_temp_counter += 1
	var dir_path: String = "user://test_main_menu_saves_%d_%d" % [Time.get_ticks_usec(), _temp_counter]
	var abs_dir: String = ProjectSettings.globalize_path(dir_path)
	DirAccess.make_dir_recursive_absolute(abs_dir)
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


func _mount_scene(scene_path: String, viewport_size: Vector2 = Vector2(720.0, 1280.0)) -> Node:
	var host: MarginContainer = MarginContainer.new()
	host.add_theme_constant_override("margin_left", 0)
	host.add_theme_constant_override("margin_top", 0)
	host.add_theme_constant_override("margin_right", 0)
	host.add_theme_constant_override("margin_bottom", 0)
	host.size = viewport_size
	test_root_window.add_child(host)
	_active_nodes.append(host)

	var packed: PackedScene = load(scene_path) as PackedScene
	assert_not_null(packed, "PackedScene must load cleanly: %s" % scene_path)
	if packed == null:
		return null
	var inst: Node = packed.instantiate()
	assert_not_null(inst, "Scene must instantiate cleanly: %s" % scene_path)
	if inst == null:
		return null
	host.add_child(inst)
	_call_ready_recursive(inst)
	_force_layout_sort(host)
	return inst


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


func _build_sample_save(
	slot_key: String,
	status: String = SaveManagerAutoLoad.STATUS_IN_PROGRESS,
	elapsed_seconds: int = 42,
	human_mark: int = UltimateBoard.PLAYER_X
) -> Dictionary:
	var board: UltimateBoard = UltimateBoard.new()
	var undo_mgr: UndoManager = UndoManager.new()
	var mode: String = SaveManagerAutoLoad.MODE_PASS_AND_PLAY if slot_key == SaveManagerAutoLoad.SLOT_PASS_AND_PLAY else SaveManagerAutoLoad.MODE_VS_AI
	var diff: String = "" if mode == SaveManagerAutoLoad.MODE_PASS_AND_PLAY else slot_key
	var side_choice: String = "" if mode == SaveManagerAutoLoad.MODE_PASS_AND_PLAY else (
		SaveManagerAutoLoad.SIDE_X if human_mark == UltimateBoard.PLAYER_X else SaveManagerAutoLoad.SIDE_O
	)
	var stored_human_mark: int = 0 if mode == SaveManagerAutoLoad.MODE_PASS_AND_PLAY else human_mark
	undo_mgr.configure(mode, diff, stored_human_mark)

	if status == SaveManagerAutoLoad.STATUS_IN_PROGRESS:
		undo_mgr.record_snapshot(board)
		board.make_move(4, 4)

	return {
		"schema_version": SaveManagerAutoLoad.SCHEMA_VERSION,
		"slot_key": slot_key,
		"mode": mode,
		"ai_difficulty": diff,
		"human_side_choice": side_choice,
		"human_mark": stored_human_mark,
		"cells": board.cells.duplicate(),
		"sub_board_states": board.sub_board_states.duplicate(),
		"active_target_board": board.active_target_board,
		"current_player": board.current_player,
		"last_move": {
			"sub_board": int(board.last_move.get("sub_board", UltimateBoard.UNSET_INDEX)),
			"cell": int(board.last_move.get("cell", UltimateBoard.UNSET_INDEX)),
		},
		"undo_history": undo_mgr.export_history(),
		"elapsed_seconds": elapsed_seconds,
		"status": status,
	}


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
		assert_true(
			font.has_char(code_point),
			"%s font must support glyph '%s' (U+%04X)." % [label, ch, code_point]
		)


func _create_isolated_save_manager() -> SaveManagerAutoLoad:
	var sm: SaveManagerAutoLoad = SaveManagerAutoLoad.new()
	sm.set_save_dir(_make_temp_save_dir())
	_active_nodes.append(sm)
	return sm


func test_main_scene_instances_main_menu() -> void:
	assert_file_exists(MAIN_SCENE_PATH, "main.tscn must exist.")
	assert_file_exists(MAIN_MENU_SCENE_PATH, "main_menu.tscn must exist.")
	assert_file_exists(MAIN_MENU_SCRIPT_PATH, "main_menu.gd must exist.")
	assert_file_exists(PLAY_AS_SCENE_PATH, "play_as_modal.tscn must exist.")
	assert_file_exists(PLAY_AS_SCRIPT_PATH, "play_as_modal.gd must exist.")
	assert_file_exists(MASCOT_ICON_PATH, "Mascot icon.png must exist.")

	var root_node: Node = _mount_scene(MAIN_SCENE_PATH)
	assert_not_null(root_node, "main.tscn must instantiate.")
	assert_true(root_node is MainMenu, "main.tscn root must be an instance of MainMenu.")
	var menu: MainMenu = root_node as MainMenu
	if menu != null:
		_assert_full_rect(menu, "MainMenu")


func test_main_menu_layout_ordering_and_bounds() -> void:
	var menu: MainMenu = _mount_scene(MAIN_MENU_SCENE_PATH) as MainMenu
	assert_not_null(menu, "MainMenu must mount.")
	if menu == null:
		return

	var bg: ColorRect = menu.get_node_or_null("Background") as ColorRect
	assert_not_null(bg, "Background ColorRect must exist.")
	if bg != null:
		_assert_full_rect(bg, "Background")
		_assert_color_approx(bg.color, ThemeConstants.COLOR_BG_DARK, "Background color must be #121212.")

	var safe_area: SafeAreaLayout = menu.get_node_or_null("SafeAreaLayout") as SafeAreaLayout
	assert_not_null(safe_area, "SafeAreaLayout must exist.")
	if safe_area != null:
		_assert_full_rect(safe_area, "SafeAreaLayout")
		assert_eq(safe_area.base_margin_left, 32, "SafeAreaLayout left margin must be 32.")
		assert_eq(safe_area.base_margin_right, 32, "SafeAreaLayout right margin must be 32.")
		assert_eq(safe_area.base_margin_top, 48, "SafeAreaLayout top margin must be 48.")
		assert_eq(safe_area.base_margin_bottom, 48, "SafeAreaLayout bottom margin must be 48.")

	var content_base: String = "SafeAreaLayout/ContentVBox"
	var mascot: TextureRect = menu.get_node_or_null(content_base + "/MascotTexture") as TextureRect
	assert_not_null(mascot, "MascotTexture must exist.")
	if mascot != null:
		assert_not_null(mascot.texture, "MascotTexture must bind a texture.")
		if mascot.texture != null:
			assert_eq(mascot.texture.resource_path, MASCOT_ICON_PATH, "Mascot must use res://assets/icons/icon.png.")
		assert_eq(mascot.expand_mode, TextureRect.EXPAND_IGNORE_SIZE, "Mascot expand must be enabled.")
		assert_eq(mascot.stretch_mode, TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "Mascot stretch_mode must keep aspect centered.")
		_assert_color_approx(mascot.modulate, Color.WHITE, "Mascot must not apply chromatic tint.")

	var title_label: Label = menu.get_node_or_null(content_base + "/TitleVBox/TitleLabel") as Label
	var subtitle_label: Label = menu.get_node_or_null(content_base + "/TitleVBox/SubtitleLabel") as Label
	assert_not_null(title_label, "TitleLabel must exist.")
	assert_not_null(subtitle_label, "SubtitleLabel must exist.")
	if title_label != null:
		assert_eq(title_label.text, "ULTIMATE TIC-TAC-TOE", "Title text must match spec.")
		var title_font: Font = title_label.get_theme_font("font")
		_assert_font_fallbacks(title_font, "TitleLabel font")
		if title_font is FontVariation:
			assert_approx((title_font as FontVariation).variation_embolden, 0.45, 0.001, "Title must use faux-bold 0.45.")
		var title_font_size: int = title_label.get_theme_font_size("font_size")
		var measured_width: float = title_font.get_string_size(
			title_label.text,
			HORIZONTAL_ALIGNMENT_CENTER,
			-1,
			title_font_size
		).x
		assert_lte(measured_width, 656.0, "Title text width (%.1fpx) must fit inside 656px safe width." % measured_width)

	if subtitle_label != null:
		assert_gt(subtitle_label.text.length(), 0, "Subtitle text must be non-empty.")
		_assert_color_approx(
			subtitle_label.get_theme_color("font_color"),
			ThemeConstants.COLOR_TEXT_MUTED,
			"Subtitle must use COLOR_TEXT_MUTED."
		)

	var buttons_base: String = content_base + "/MenuButtonsVBox"
	var easy_btn: Button = menu.get_node_or_null(buttons_base + "/EasyButton") as Button
	var medium_btn: Button = menu.get_node_or_null(buttons_base + "/MediumButton") as Button
	var hard_btn: Button = menu.get_node_or_null(buttons_base + "/HardButton") as Button
	var expert_btn: Button = menu.get_node_or_null(buttons_base + "/ExpertButton") as Button
	var pass_play_btn: Button = menu.get_node_or_null(buttons_base + "/PassPlayButton") as Button
	var separator: HSeparator = menu.get_node_or_null(buttons_base + "/MenuSeparator") as HSeparator
	var stats_btn: Button = menu.get_node_or_null(buttons_base + "/StatsButton") as Button
	var how_to_play_btn: Button = menu.get_node_or_null(buttons_base + "/HowToPlayButton") as Button
	var credits_btn: Button = menu.get_node_or_null(buttons_base + "/CreditsButton") as Button

	var ordered_controls: Array[Control] = [
		easy_btn,
		medium_btn,
		hard_btn,
		expert_btn,
		pass_play_btn,
		separator,
		stats_btn,
		how_to_play_btn,
		credits_btn,
	]
	for ctrl: Control in ordered_controls:
		assert_not_null(ctrl, "Every primary/secondary menu control and MenuSeparator must exist.")
	if pass_play_btn == null or separator == null or stats_btn == null:
		return

	assert_gt(separator.get_index(), pass_play_btn.get_index(), "MenuSeparator must follow PassPlayButton.")
	assert_lt(separator.get_index(), stats_btn.get_index(), "MenuSeparator must precede StatsButton.")

	var prev_bottom: float = -1.0
	for ctrl: Control in ordered_controls:
		var top_y: float = ctrl.position.y
		var bottom_y: float = ctrl.position.y + ctrl.size.y
		assert_gte(top_y, prev_bottom - 0.5, "%s must not overlap previous control." % ctrl.name)
		prev_bottom = bottom_y

	var content_vbox: VBoxContainer = menu.get_node_or_null(content_base) as VBoxContainer
	assert_not_null(content_vbox, "ContentVBox must exist.")
	if content_vbox != null:
		var min_sz: Vector2 = content_vbox.get_combined_minimum_size()
		assert_lte(min_sz.x, 656.0, "ContentVBox minimum width (%.1fpx) must fit 656px safe width." % min_sz.x)
		assert_lte(min_sz.y, 1184.0, "ContentVBox minimum height (%.1fpx) must fit 1184px safe height." % min_sz.y)

	for modal_name: String in ["PlayAsModal", "StatisticsScreen", "HowToPlayModal", "CreditsModal"]:
		var modal: Control = menu.get_node_or_null(modal_name) as Control
		assert_not_null(modal, "Pre-instanced modal '%s' must exist." % modal_name)
		if modal != null:
			assert_false(modal.visible, "Modal '%s' must start hidden." % modal_name)
			_assert_full_rect(modal, modal_name)


func test_dynamic_resume_labels_and_triggers() -> void:
	var sm: SaveManagerAutoLoad = _create_isolated_save_manager()
	var gm: SpyGameManager = SpyGameManager.new()
	_active_nodes.append(gm)

	assert_true(sm.save_match("easy", _build_sample_save("easy", SaveManagerAutoLoad.STATUS_IN_PROGRESS)))
	assert_true(sm.save_match("pass_and_play", _build_sample_save("pass_and_play", SaveManagerAutoLoad.STATUS_IN_PROGRESS)))
	assert_true(sm.save_match("hard", _build_sample_save("hard", SaveManagerAutoLoad.STATUS_COMPLETED)))

	var menu: MainMenu = _mount_scene(MAIN_MENU_SCENE_PATH) as MainMenu
	menu.set_managers(sm, gm)

	var base: String = "SafeAreaLayout/ContentVBox/MenuButtonsVBox"
	var easy_btn: Button = menu.get_node_or_null(base + "/EasyButton") as Button
	var medium_btn: Button = menu.get_node_or_null(base + "/MediumButton") as Button
	var hard_btn: Button = menu.get_node_or_null(base + "/HardButton") as Button
	var expert_btn: Button = menu.get_node_or_null(base + "/ExpertButton") as Button
	var pp_btn: Button = menu.get_node_or_null(base + "/PassPlayButton") as Button

	assert_eq(easy_btn.text, "Resume Easy", "Easy slot with IN_PROGRESS save must show Resume Easy.")
	assert_eq(medium_btn.text, "Medium", "Medium slot without save must show Medium.")
	assert_eq(hard_btn.text, "Hard", "Hard slot with COMPLETED save must show Hard.")
	assert_eq(expert_btn.text, "Expert", "Expert slot without save must show Expert.")
	assert_eq(pp_btn.text, "Resume Pass & Play", "Pass & Play slot with IN_PROGRESS save must show Resume Pass & Play.")

	assert_true(sm.save_match("medium", _build_sample_save("medium", SaveManagerAutoLoad.STATUS_IN_PROGRESS)))
	menu.notification(Control.NOTIFICATION_APPLICATION_FOCUS_IN)
	assert_eq(medium_btn.text, "Resume Medium", "Focus-in must refresh Medium resume label.")

	assert_true(sm.save_match("expert", _build_sample_save("expert", SaveManagerAutoLoad.STATUS_IN_PROGRESS)))
	menu.visible = false
	menu.visible = true
	menu.notification(CanvasItem.NOTIFICATION_VISIBILITY_CHANGED)
	assert_eq(expert_btn.text, "Resume Expert", "Visibility change must refresh Expert resume label.")

	sm.clear_save("easy")
	menu.refresh_resume_buttons()
	assert_eq(easy_btn.text, "Easy", "Cleared Easy save must revert to Easy label.")


func test_resume_buttons_restore_slot_and_skip_play_as_modal() -> void:
	var sm: SaveManagerAutoLoad = _create_isolated_save_manager()
	var tm: TimeManagerAutoLoad = TimeManagerAutoLoad.new()
	var gm: GameManagerAutoLoad = GameManagerAutoLoad.new()
	gm.ai_turn_delay_seconds = 0.0
	gm.set_save_manager(sm)
	gm.set_time_manager(tm)
	_active_nodes.append(tm)
	_active_nodes.append(gm)

	var saved_payload: Dictionary = _build_sample_save("medium", SaveManagerAutoLoad.STATUS_IN_PROGRESS, 77, UltimateBoard.PLAYER_O)
	assert_true(sm.save_match("medium", saved_payload))

	var menu: MainMenu = _mount_scene(MAIN_MENU_SCENE_PATH) as MainMenu
	menu.set_managers(sm, gm, tm)
	var transitions: Array[String] = []
	menu.set_scene_changer(func(path: String) -> void:
		transitions.append(path)
	)

	var medium_btn: Button = menu.get_node_or_null("SafeAreaLayout/ContentVBox/MenuButtonsVBox/MediumButton") as Button
	var play_as: PlayAsModal = menu.get_node_or_null("PlayAsModal") as PlayAsModal
	assert_eq(medium_btn.text, "Resume Medium")

	medium_btn.pressed.emit()
	assert_false(play_as.visible, "Resume button must skip PlayAsModal.")
	assert_true(gm.is_match_active(), "GameManager must restore active match.")
	assert_eq(gm.get_active_slot_key(), "medium", "Active slot must be medium.")
	assert_eq(gm.get_human_mark(), UltimateBoard.PLAYER_O, "Restored human_mark must match saved state.")
	assert_eq(gm.get_active_board().move_count, 1, "Restored board must preserve saved moves.")
	assert_eq(tm.get_elapsed_seconds(), 77, "Restored timer must preserve saved elapsed seconds.")
	assert_eq(transitions.size(), 1, "Resume must trigger one gameplay transition.")
	if transitions.size() == 1:
		assert_eq(transitions[0], GAMEPLAY_SCENE_PATH, "Resume must transition to gameplay_screen.tscn.")


func test_resume_failure_refreshes_labels_without_transition() -> void:
	var sm: SpySaveManager = SpySaveManager.new()
	sm.saved_slots["hard"] = true
	var gm: SpyGameManager = SpyGameManager.new()
	gm.resume_return_value = false
	_active_nodes.append(sm)
	_active_nodes.append(gm)

	var menu: MainMenu = _mount_scene(MAIN_MENU_SCENE_PATH) as MainMenu
	menu.set_managers(sm, gm)
	var transitions: Array[String] = []
	menu.set_scene_changer(func(path: String) -> void:
		transitions.append(path)
	)

	var hard_btn: Button = menu.get_node_or_null("SafeAreaLayout/ContentVBox/MenuButtonsVBox/HardButton") as Button
	assert_eq(hard_btn.text, "Resume Hard")

	hard_btn.pressed.emit()
	assert_eq(gm.resume_calls.size(), 1, "Should attempt resume_slot('hard').")
	assert_eq(transitions.size(), 0, "Failed resume must not transition to gameplay.")


func test_fresh_ai_flow_opens_play_as_and_launches_each_side() -> void:
	var sm: SpySaveManager = SpySaveManager.new()
	var gm: SpyGameManager = SpyGameManager.new()
	var tm: SpyTimeManager = SpyTimeManager.new()
	_active_nodes.append(sm)
	_active_nodes.append(gm)
	_active_nodes.append(tm)

	var menu: MainMenu = _mount_scene(MAIN_MENU_SCENE_PATH) as MainMenu
	menu.set_managers(sm, gm, tm)
	var transitions: Array[String] = []
	menu.set_scene_changer(func(path: String) -> void:
		transitions.append(path)
	)

	var play_as: PlayAsModal = menu.get_node_or_null("PlayAsModal") as PlayAsModal
	var diff_label: Label = play_as.get_node_or_null("SafeAreaLayout/CardCenter/CardPanel/ContentVBox/DifficultyLabel") as Label
	var x_btn: Button = play_as.get_node_or_null("SafeAreaLayout/CardCenter/CardPanel/ContentVBox/ChoicesVBox/PlayAsXButton") as Button
	var o_btn: Button = play_as.get_node_or_null("SafeAreaLayout/CardCenter/CardPanel/ContentVBox/ChoicesVBox/PlayAsOButton") as Button
	var rand_btn: Button = play_as.get_node_or_null("SafeAreaLayout/CardCenter/CardPanel/ContentVBox/ChoicesVBox/PlayAsRandomButton") as Button

	var cases: Array[Dictionary] = [
		{"button": "EasyButton", "difficulty": "easy", "label": "Easy", "choice_btn": x_btn, "side": "x"},
		{"button": "MediumButton", "difficulty": "medium", "label": "Medium", "choice_btn": o_btn, "side": "o"},
		{"button": "HardButton", "difficulty": "hard", "label": "Hard", "choice_btn": rand_btn, "side": "random"},
		{"button": "ExpertButton", "difficulty": "expert", "label": "Expert", "choice_btn": x_btn, "side": "x"},
	]

	for idx: int in range(cases.size()):
		var entry: Dictionary = cases[idx]
		var mode_btn: Button = menu.get_node_or_null("SafeAreaLayout/ContentVBox/MenuButtonsVBox/" + str(entry["button"])) as Button
		mode_btn.pressed.emit()

		assert_true(play_as.visible, "Fresh %s press must open PlayAsModal." % str(entry["difficulty"]))
		assert_eq(play_as.get_selected_difficulty(), str(entry["difficulty"]))
		assert_eq(diff_label.text, str(entry["label"]))

		var choice_btn: Button = entry["choice_btn"] as Button
		choice_btn.pressed.emit()

		assert_false(play_as.visible, "Selecting side must hide PlayAsModal.")
		assert_eq(gm.start_ai_calls.size(), idx + 1)
		assert_eq(str(gm.start_ai_calls[idx]["difficulty"]), str(entry["difficulty"]))
		assert_eq(str(gm.start_ai_calls[idx]["side_choice"]), str(entry["side"]))
		assert_eq(tm.start_calls.size(), idx + 1)
		assert_eq(tm.start_calls[idx], 0, "TimeManager.start(0) must be called on fresh AI start.")
		assert_eq(transitions.size(), idx + 1)
		assert_eq(transitions[idx], GAMEPLAY_SCENE_PATH)


func test_play_as_modal_dismissal_paths() -> void:
	var sm: SpySaveManager = SpySaveManager.new()
	var gm: SpyGameManager = SpyGameManager.new()
	_active_nodes.append(sm)
	_active_nodes.append(gm)

	var menu: MainMenu = _mount_scene(MAIN_MENU_SCENE_PATH) as MainMenu
	menu.set_managers(sm, gm)
	var transitions: Array[String] = []
	menu.set_scene_changer(func(path: String) -> void:
		transitions.append(path)
	)

	var play_as: PlayAsModal = menu.get_node_or_null("PlayAsModal") as PlayAsModal
	var cancel_btn: Button = play_as.get_node_or_null("SafeAreaLayout/CardCenter/CardPanel/ContentVBox/CancelButton") as Button
	var close_btn: Button = play_as.get_node_or_null("SafeAreaLayout/CardCenter/CardPanel/ContentVBox/HeaderRow/CloseButton") as Button

	var cancelled_count: Array[int] = [0]
	play_as.cancelled.connect(func() -> void:
		cancelled_count[0] += 1
	)

	# 1. Cancel button
	play_as.open_for_difficulty("easy")
	assert_true(play_as.visible)
	cancel_btn.pressed.emit()
	assert_false(play_as.visible, "Cancel button must hide PlayAsModal.")
	assert_eq(cancelled_count[0], 1)

	# 2. Top-right close button
	play_as.open_for_difficulty("medium")
	close_btn.pressed.emit()
	assert_false(play_as.visible, "Close button must hide PlayAsModal.")
	assert_eq(cancelled_count[0], 2)

	# 3. ui_cancel (Escape)
	play_as.open_for_difficulty("hard")
	var esc_event: InputEventAction = InputEventAction.new()
	esc_event.action = "ui_cancel"
	esc_event.pressed = true
	play_as._unhandled_input(esc_event)
	assert_false(play_as.visible, "ui_cancel must hide PlayAsModal.")
	assert_eq(cancelled_count[0], 3)

	# 4. Android Back notification
	play_as.open_for_difficulty("expert")
	play_as.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	assert_false(play_as.visible, "Android Back must hide PlayAsModal.")
	assert_eq(cancelled_count[0], 4)

	# 5. Repeated close while hidden is a safe no-op
	play_as.close_modal()
	assert_eq(cancelled_count[0], 4, "Closing already-hidden PlayAsModal must not emit cancelled.")

	# 6. Unknown difficulty defaults cleanly to easy
	play_as.open_for_difficulty("impossible_tier")
	assert_eq(play_as.get_selected_difficulty(), "easy", "Unknown difficulty must fall back to easy.")
	play_as.close_modal()

	assert_eq(gm.start_ai_calls.size(), 0, "Dismissing PlayAsModal must not start a match.")
	assert_eq(transitions.size(), 0, "Dismissing PlayAsModal must not transition to gameplay.")


func test_fresh_pass_and_play_skips_play_as_modal() -> void:
	var sm: SpySaveManager = SpySaveManager.new()
	var gm: SpyGameManager = SpyGameManager.new()
	var tm: SpyTimeManager = SpyTimeManager.new()
	_active_nodes.append(sm)
	_active_nodes.append(gm)
	_active_nodes.append(tm)

	var menu: MainMenu = _mount_scene(MAIN_MENU_SCENE_PATH) as MainMenu
	menu.set_managers(sm, gm, tm)
	var transitions: Array[String] = []
	menu.set_scene_changer(func(path: String) -> void:
		transitions.append(path)
	)

	var pp_btn: Button = menu.get_node_or_null("SafeAreaLayout/ContentVBox/MenuButtonsVBox/PassPlayButton") as Button
	var play_as: PlayAsModal = menu.get_node_or_null("PlayAsModal") as PlayAsModal

	pp_btn.pressed.emit()
	assert_false(play_as.visible, "Pass & Play must skip PlayAsModal.")
	assert_eq(gm.start_pp_calls, 1, "Pass & Play must call start_pass_and_play_match().")
	assert_eq(tm.start_calls.size(), 1)
	assert_eq(tm.start_calls[0], 0, "Pass & Play must call TimeManager.start(0).")
	assert_eq(transitions.size(), 1)
	assert_eq(transitions[0], GAMEPLAY_SCENE_PATH)


func test_secondary_modal_coordination_closes_siblings() -> void:
	var menu: MainMenu = _mount_scene(MAIN_MENU_SCENE_PATH) as MainMenu
	var sm: SpySaveManager = SpySaveManager.new()
	var gm: SpyGameManager = SpyGameManager.new()
	_active_nodes.append(sm)
	_active_nodes.append(gm)
	menu.set_managers(sm, gm)

	var base: String = "SafeAreaLayout/ContentVBox/MenuButtonsVBox"
	var easy_btn: Button = menu.get_node_or_null(base + "/EasyButton") as Button
	var stats_btn: Button = menu.get_node_or_null(base + "/StatsButton") as Button
	var how_to_btn: Button = menu.get_node_or_null(base + "/HowToPlayButton") as Button
	var credits_btn: Button = menu.get_node_or_null(base + "/CreditsButton") as Button

	var play_as: PlayAsModal = menu.get_node_or_null("PlayAsModal") as PlayAsModal
	var stats: StatisticsScreen = menu.get_node_or_null("StatisticsScreen") as StatisticsScreen
	var how_to: HowToPlayModal = menu.get_node_or_null("HowToPlayModal") as HowToPlayModal
	var credits: CreditsModal = menu.get_node_or_null("CreditsModal") as CreditsModal

	easy_btn.pressed.emit()
	assert_true(play_as.visible)
	assert_false(stats.visible)
	assert_false(how_to.visible)
	assert_false(credits.visible)

	stats_btn.pressed.emit()
	assert_false(play_as.visible, "Opening Statistics must close PlayAsModal.")
	assert_true(stats.visible)
	assert_false(how_to.visible)
	assert_false(credits.visible)

	how_to_btn.pressed.emit()
	assert_false(stats.visible, "Opening How to Play must close StatisticsScreen.")
	assert_true(how_to.visible)
	assert_false(credits.visible)

	credits_btn.pressed.emit()
	assert_false(how_to.visible, "Opening Credits must close HowToPlayModal.")
	assert_true(credits.visible)

	easy_btn.pressed.emit()
	assert_false(credits.visible, "Opening PlayAsModal must close CreditsModal.")
	assert_true(play_as.visible)


func test_headless_three_step_autoload_lookup() -> void:
	var sm: SpySaveManager = SpySaveManager.new()
	sm.name = "SaveManager"
	sm.saved_slots["expert"] = true
	test_root_window.add_child(sm)
	_active_nodes.append(sm)

	var gm: SpyGameManager = SpyGameManager.new()
	gm.name = "GameManager"
	test_root_window.add_child(gm)
	_active_nodes.append(gm)

	var tm: SpyTimeManager = SpyTimeManager.new()
	tm.name = "TimeManager"
	test_root_window.add_child(tm)
	_active_nodes.append(tm)

	var menu: MainMenu = _mount_scene(MAIN_MENU_SCENE_PATH) as MainMenu
	var expert_btn: Button = menu.get_node_or_null("SafeAreaLayout/ContentVBox/MenuButtonsVBox/ExpertButton") as Button
	var pp_btn: Button = menu.get_node_or_null("SafeAreaLayout/ContentVBox/MenuButtonsVBox/PassPlayButton") as Button
	assert_eq(expert_btn.text, "Resume Expert", "Sibling SaveManager stand-in must be resolved without injection.")

	var transitions: Array[String] = []
	menu.set_scene_changer(func(path: String) -> void:
		transitions.append(path)
	)
	expert_btn.pressed.emit()
	assert_eq(gm.resume_calls.size(), 1, "Sibling GameManager stand-in must receive resume_slot.")
	assert_eq(gm.resume_calls[0], "expert")

	pp_btn.pressed.emit()
	assert_eq(gm.start_pp_calls, 1)
	assert_eq(tm.start_calls.size(), 1)
	assert_eq(tm.start_calls[0], 0, "Sibling TimeManager stand-in must receive start(0).")
	assert_eq(transitions.size(), 2)


func test_bundled_font_fallbacks_and_glyph_coverage() -> void:
	var menu: MainMenu = _mount_scene(MAIN_MENU_SCENE_PATH) as MainMenu
	var play_as: PlayAsModal = menu.get_node_or_null("PlayAsModal") as PlayAsModal

	var menu_label_paths: Array[String] = [
		"SafeAreaLayout/ContentVBox/TitleVBox/TitleLabel",
		"SafeAreaLayout/ContentVBox/TitleVBox/SubtitleLabel",
		"SafeAreaLayout/ContentVBox/MenuButtonsVBox/EasyButton",
		"SafeAreaLayout/ContentVBox/MenuButtonsVBox/MediumButton",
		"SafeAreaLayout/ContentVBox/MenuButtonsVBox/HardButton",
		"SafeAreaLayout/ContentVBox/MenuButtonsVBox/ExpertButton",
		"SafeAreaLayout/ContentVBox/MenuButtonsVBox/PassPlayButton",
		"SafeAreaLayout/ContentVBox/MenuButtonsVBox/StatsButton",
		"SafeAreaLayout/ContentVBox/MenuButtonsVBox/HowToPlayButton",
		"SafeAreaLayout/ContentVBox/MenuButtonsVBox/CreditsButton",
	]
	for node_path: String in menu_label_paths:
		var ctrl: Control = menu.get_node_or_null(node_path) as Control
		assert_not_null(ctrl, "Control must exist: %s" % node_path)
		if ctrl == null:
			continue
		var font: Font = ctrl.get_theme_font("font")
		_assert_font_fallbacks(font, node_path)
		if ctrl is Label:
			_assert_font_covers_text(font, (ctrl as Label).text, node_path)
		elif ctrl is Button:
			_assert_font_covers_text(font, (ctrl as Button).text, node_path)

	var modal_paths: Array[String] = [
		"SafeAreaLayout/CardCenter/CardPanel/ContentVBox/HeaderRow/TitleLabel",
		"SafeAreaLayout/CardCenter/CardPanel/ContentVBox/HeaderRow/CloseButton",
		"SafeAreaLayout/CardCenter/CardPanel/ContentVBox/DifficultyLabel",
		"SafeAreaLayout/CardCenter/CardPanel/ContentVBox/ChoicesVBox/PlayAsXButton",
		"SafeAreaLayout/CardCenter/CardPanel/ContentVBox/ChoicesVBox/PlayAsOButton",
		"SafeAreaLayout/CardCenter/CardPanel/ContentVBox/ChoicesVBox/PlayAsRandomButton",
		"SafeAreaLayout/CardCenter/CardPanel/ContentVBox/CancelButton",
	]
	for node_path: String in modal_paths:
		var ctrl: Control = play_as.get_node_or_null(node_path) as Control
		assert_not_null(ctrl, "PlayAsModal control must exist: %s" % node_path)
		if ctrl == null:
			continue
		var font: Font = ctrl.get_theme_font("font")
		_assert_font_fallbacks(font, "PlayAsModal/" + node_path)
		if ctrl is Label:
			_assert_font_covers_text(font, (ctrl as Label).text, "PlayAsModal/" + node_path)
		elif ctrl is Button:
			_assert_font_covers_text(font, (ctrl as Button).text, "PlayAsModal/" + node_path)

	# Verify dynamic Resume label glyphs and close symbol explicitly.
	var easy_btn: Button = menu.get_node_or_null("SafeAreaLayout/ContentVBox/MenuButtonsVBox/EasyButton") as Button
	var close_btn: Button = play_as.get_node_or_null("SafeAreaLayout/CardCenter/CardPanel/ContentVBox/HeaderRow/CloseButton") as Button
	_assert_font_covers_text(easy_btn.get_theme_font("font"), "Resume Easy Medium Hard Expert Pass & Play", "Resume labels")
	_assert_font_covers_text(close_btn.get_theme_font("font"), "✕", "PlayAsModal close symbol")
