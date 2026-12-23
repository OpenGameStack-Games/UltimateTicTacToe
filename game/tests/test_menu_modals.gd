extends "res://tests/test_base.gd"

## Unit tests for HowToPlayModal and CreditsModal structure, rules content,
## external link injection, dismissal behavior, and Web/HTML5 font fallbacks.

const HOW_TO_PLAY_SCENE_PATH: String = "res://scenes/how_to_play_modal.tscn"
const HOW_TO_PLAY_SCRIPT_PATH: String = "res://scripts/how_to_play_modal.gd"
const CREDITS_SCENE_PATH: String = "res://scenes/credits_modal.tscn"
const CREDITS_SCRIPT_PATH: String = "res://scripts/credits_modal.gd"

const OGS_BADGE_PATH: String = "res://assets/icons/OpenGameStackMonoChrome.png"
const AUDRAIN_BADGE_PATH: String = "res://assets/icons/AudrainEntertainment.png"
const GITHUB_BADGE_PATH: String = "res://assets/icons/github_icon.png"
const WEB_ICON_PATH: String = "res://assets/icons/web_icon.png"

const OGS_URL: String = "https://opengamestack.org/"
const AUDRAIN_URL: String = "https://audrain.games/"
const GITHUB_URL: String = "https://github.com/OpenGameStack-Games/UltimateTicTacToe"

const REQUIRED_SYMBOLS: Array[String] = ["•", "→", "✕"]

var _active_nodes: Array[Node] = []


func after_each() -> void:
	for node in _active_nodes:
		if node != null and is_instance_valid(node):
			node.free()
	_active_nodes.clear()


func _instantiate_scene(scene_path: String) -> Control:
	assert_file_exists(scene_path, "Scene file must exist: %s" % scene_path)
	var packed: PackedScene = load(scene_path) as PackedScene
	assert_not_null(packed, "PackedScene must load cleanly: %s" % scene_path)
	if packed == null:
		return null
	var modal: Control = packed.instantiate() as Control
	assert_not_null(modal, "Scene root must instantiate as Control: %s" % scene_path)
	if modal == null:
		return null
	test_root_window.add_child(modal)
	_active_nodes.append(modal)
	_call_ready_recursive(modal)
	return modal


func _call_ready_recursive(node: Node) -> void:
	# test_runner.gd executes inside _init() before SceneTree runs _ready(),
	# so invoke _ready() bottom-up on children and root deterministically.
	for child in node.get_children():
		_call_ready_recursive(child)
	if node.has_method("_ready"):
		node.call("_ready")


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
	for fb in font.fallbacks:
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

	for sym in REQUIRED_SYMBOLS:
		assert_true(
			font.has_char(ord(sym)),
			"%s must support symbol '%s' (U+%04X)." % [label, sym, ord(sym)]
		)


func _assert_font_supports_text(font: Font, text_value: String, label: String) -> void:
	if font == null:
		return
	for i in range(text_value.length()):
		var ch: String = text_value.substr(i, 1)
		if ch == " " or ch == "\n" or ch == "\t" or ch == "\r":
			continue
		var code_point: int = ord(ch)
		assert_true(
			font.has_char(code_point),
			"%s must support char '%s' (U+%04X)." % [label, ch, code_point]
		)


func _strip_bbcode_tags(raw_text: String) -> String:
	var result: String = ""
	var in_tag: bool = false
	for i in range(raw_text.length()):
		var ch: String = raw_text.substr(i, 1)
		if ch == "[":
			in_tag = true
		elif ch == "]":
			in_tag = false
		elif not in_tag:
			result += ch
	return result


func _assert_no_raw_urls_or_dashes_recursive(node: Node, label: String) -> void:
	if node is Label:
		var lbl: Label = node as Label
		var path_label: String = "%s/%s" % [label, lbl.name]
		assert_false("http://" in lbl.text.to_lower(), "%s text must not contain http://." % path_label)
		assert_false("https://" in lbl.text.to_lower(), "%s text must not contain https://." % path_label)
		assert_false("\u2014" in lbl.text, "%s text must not contain em-dash." % path_label)
		assert_false("\u2013" in lbl.text, "%s text must not contain en-dash." % path_label)
		assert_false("http://" in lbl.tooltip_text.to_lower(), "%s tooltip must not contain http://." % path_label)
		assert_false("https://" in lbl.tooltip_text.to_lower(), "%s tooltip must not contain https://." % path_label)
		assert_false("\u2014" in lbl.tooltip_text, "%s tooltip must not contain em-dash." % path_label)
		assert_false("\u2013" in lbl.tooltip_text, "%s tooltip must not contain en-dash." % path_label)
	elif node is Button:
		var btn: Button = node as Button
		var path_btn: String = "%s/%s" % [label, btn.name]
		assert_false("http://" in btn.text.to_lower(), "%s text must not contain http://." % path_btn)
		assert_false("https://" in btn.text.to_lower(), "%s text must not contain https://." % path_btn)
		assert_false("\u2014" in btn.text, "%s text must not contain em-dash." % path_btn)
		assert_false("\u2013" in btn.text, "%s text must not contain en-dash." % path_btn)
		assert_false("http://" in btn.tooltip_text.to_lower(), "%s tooltip must not contain http://." % path_btn)
		assert_false("https://" in btn.tooltip_text.to_lower(), "%s tooltip must not contain https://." % path_btn)
		assert_false("\u2014" in btn.tooltip_text, "%s tooltip must not contain em-dash." % path_btn)
		assert_false("\u2013" in btn.tooltip_text, "%s tooltip must not contain en-dash." % path_btn)
	elif node is RichTextLabel:
		var rtl: RichTextLabel = node as RichTextLabel
		var path_rtl: String = "%s/%s" % [label, rtl.name]
		assert_false("http://" in rtl.text.to_lower(), "%s text must not contain http://." % path_rtl)
		assert_false("https://" in rtl.text.to_lower(), "%s text must not contain https://." % path_rtl)
		assert_false("\u2014" in rtl.text, "%s text must not contain em-dash." % path_rtl)
		assert_false("\u2013" in rtl.text, "%s text must not contain en-dash." % path_rtl)

	for child in node.get_children():
		_assert_no_raw_urls_or_dashes_recursive(child, "%s/%s" % [label, node.name])


func _assert_common_modal_chrome(modal: Control, expected_title: String, label: String) -> void:
	_assert_full_rect(modal, label)
	assert_eq(modal.mouse_filter, Control.MOUSE_FILTER_STOP, "%s root must stop mouse input." % label)

	var backdrop: ColorRect = modal.get_node_or_null("Backdrop") as ColorRect
	assert_not_null(backdrop, "%s must contain Backdrop ColorRect." % label)
	if backdrop != null:
		_assert_full_rect(backdrop, "%s/Backdrop" % label)
		assert_eq(backdrop.mouse_filter, Control.MOUSE_FILTER_STOP, "%s/Backdrop must stop mouse input." % label)
		_assert_color_approx(
			backdrop.color,
			Color(0.0705882, 0.0705882, 0.0705882, 0.94),
			"%s/Backdrop must use 0.94-alpha #121212" % label
		)

	var safe_area: SafeAreaLayout = modal.get_node_or_null("SafeAreaLayout") as SafeAreaLayout
	assert_not_null(safe_area, "%s must contain SafeAreaLayout." % label)
	if safe_area != null:
		assert_eq(safe_area.base_margin_left, 24, "%s base_margin_left must be 24." % label)
		assert_eq(safe_area.base_margin_right, 24, "%s base_margin_right must be 24." % label)
		assert_eq(safe_area.base_margin_top, 48, "%s base_margin_top must be 48." % label)
		assert_eq(safe_area.base_margin_bottom, 48, "%s base_margin_bottom must be 48." % label)

	var card_panel: PanelContainer = modal.get_node_or_null("SafeAreaLayout/CardPanel") as PanelContainer
	assert_not_null(card_panel, "%s must contain CardPanel PanelContainer." % label)
	if card_panel != null:
		var panel_style: StyleBoxFlat = card_panel.get_theme_stylebox("panel") as StyleBoxFlat
		assert_not_null(panel_style, "%s/CardPanel must use a StyleBoxFlat." % label)
		if panel_style != null:
			_assert_color_approx(panel_style.bg_color, Color("#0e0e10"), "%s/CardPanel bg_color" % label)
			_assert_color_approx(panel_style.border_color, Color("#ffffff"), "%s/CardPanel border_color" % label)
			assert_eq(panel_style.border_width_left, 3, "%s/CardPanel left border must be 3." % label)
			assert_eq(panel_style.border_width_top, 3, "%s/CardPanel top border must be 3." % label)
			assert_eq(panel_style.border_width_right, 3, "%s/CardPanel right border must be 3." % label)
			assert_eq(panel_style.border_width_bottom, 3, "%s/CardPanel bottom border must be 3." % label)
			assert_eq(panel_style.corner_radius_top_left, 12, "%s/CardPanel corner radius must be 12." % label)
			assert_eq(panel_style.corner_radius_bottom_right, 12, "%s/CardPanel corner radius must be 12." % label)
			assert_approx(panel_style.content_margin_left, 24.0, 0.1, "%s/CardPanel left inset must be 24." % label)
			assert_approx(panel_style.content_margin_top, 24.0, 0.1, "%s/CardPanel top inset must be 24." % label)
			assert_approx(panel_style.content_margin_right, 24.0, 0.1, "%s/CardPanel right inset must be 24." % label)
			assert_approx(panel_style.content_margin_bottom, 24.0, 0.1, "%s/CardPanel bottom inset must be 24." % label)

	var title_label: Label = modal.get_node_or_null("SafeAreaLayout/CardPanel/ContentVBox/TitleLabel") as Label
	assert_not_null(title_label, "%s must contain TitleLabel." % label)
	if title_label != null:
		assert_eq(title_label.text, expected_title, "%s TitleLabel text mismatch." % label)
		assert_eq(title_label.horizontal_alignment, HORIZONTAL_ALIGNMENT_CENTER, "%s TitleLabel must be centered." % label)
		assert_eq(title_label.get_theme_font_size("font_size"), 64, "%s TitleLabel font size must be 64." % label)
		var title_font: Font = title_label.get_theme_font("font")
		_assert_font_fallbacks(title_font, "%s TitleLabel font" % label)
		if title_font is FontVariation:
			assert_approx((title_font as FontVariation).variation_embolden, 0.45, 0.001, "%s TitleLabel embolden must be 0.45." % label)
		_assert_font_supports_text(title_font, title_label.text, "%s TitleLabel" % label)

	var sep: HSeparator = modal.get_node_or_null("SafeAreaLayout/CardPanel/ContentVBox/TitleSeparator") as HSeparator
	assert_not_null(sep, "%s must contain TitleSeparator HSeparator." % label)
	if sep != null:
		var sep_style: StyleBoxLine = sep.get_theme_stylebox("separator") as StyleBoxLine
		assert_not_null(sep_style, "%s TitleSeparator must use StyleBoxLine." % label)
		if sep_style != null:
			_assert_color_approx(sep_style.color, Color("#ffffff"), "%s TitleSeparator color" % label)
			assert_eq(sep_style.thickness, 2, "%s TitleSeparator thickness must be 2." % label)

	var close_btn: Button = modal.get_node_or_null("SafeAreaLayout/CardPanel/ContentVBox/CloseButton") as Button
	assert_not_null(close_btn, "%s must contain CloseButton." % label)
	if close_btn != null:
		assert_eq(close_btn.text, "Got It!", "%s CloseButton text must be 'Got It!'." % label)
		assert_approx(close_btn.custom_minimum_size.y, 80.0, 0.1, "%s CloseButton min height must be 80." % label)
		assert_eq(close_btn.get_theme_font_size("font_size"), 36, "%s CloseButton font size must be 36." % label)
		var btn_font: Font = close_btn.get_theme_font("font")
		_assert_font_fallbacks(btn_font, "%s CloseButton font" % label)
		_assert_font_supports_text(btn_font, close_btn.text, "%s CloseButton" % label)


func test_how_to_play_modal_structure_and_rules_copy() -> void:
	assert_file_exists(HOW_TO_PLAY_SCRIPT_PATH, "HowToPlayModal script must exist.")
	var modal: HowToPlayModal = _instantiate_scene(HOW_TO_PLAY_SCENE_PATH) as HowToPlayModal
	assert_not_null(modal, "HowToPlayModal root must have class_name HowToPlayModal.")
	if modal == null:
		return

	_assert_common_modal_chrome(modal, "HOW TO PLAY", "HowToPlayModal")
	_assert_no_raw_urls_or_dashes_recursive(modal, "HowToPlayModal")

	var rules_text: RulesTextScaler = modal.get_node_or_null("SafeAreaLayout/CardPanel/ContentVBox/RulesText") as RulesTextScaler
	assert_not_null(rules_text, "HowToPlayModal must contain RulesText RulesTextScaler.")
	if rules_text == null:
		return

	assert_false(rules_text.scroll_active, "RulesText scroll_active must be false.")
	assert_true(rules_text.bbcode_enabled, "RulesText bbcode_enabled must be true.")
	assert_eq(rules_text.size_flags_vertical & Control.SIZE_EXPAND, Control.SIZE_EXPAND, "RulesText must expand vertically.")

	var copy: String = rules_text.text
	assert_gt(float(copy.length()), 100.0, "RulesText copy must be substantive.")
	assert_contains(copy, "81", "Rules must cover nested 3x3 board (81 cells).")
	assert_contains(copy, "Sub-Board Routing", "Rules must cover Sub-Board Routing.")
	assert_contains(copy, "row, col", "Rules must explain (row, col) routing.")
	assert_contains(copy, "Capturing & Closing", "Rules must cover Capturing & Closing Sub-Boards.")
	assert_contains(copy, "Draw", "Rules must explain drawn sub-boards and match draws.")
	assert_contains(copy, "Free Move", "Rules must cover the Free Move Rule.")
	assert_contains(copy, "no sub-board count tie-breaker", "Rules must specify no sub-board count tie-breaker.")
	assert_contains(copy, "Easy", "Rules must list Easy under Undo Policy.")
	assert_contains(copy, "Medium", "Rules must list Medium under Undo Policy.")
	assert_contains(copy, "Hard", "Rules must list Hard under Undo Policy.")
	assert_contains(copy, "Pass & Play", "Rules must list Pass & Play under Undo Policy.")
	assert_contains(copy, "Expert", "Rules must state Undo is disabled on Expert.")

	var normal_font: Font = rules_text.get_theme_font("normal_font")
	var bold_font: Font = rules_text.get_theme_font("bold_font")
	_assert_font_fallbacks(normal_font, "RulesText normal_font")
	_assert_font_fallbacks(bold_font, "RulesText bold_font")
	if bold_font is FontVariation:
		assert_approx((bold_font as FontVariation).variation_embolden, 0.45, 0.001, "RulesText bold_font embolden must be 0.45.")

	var plain_rules: String = _strip_bbcode_tags(copy)
	_assert_font_supports_text(normal_font, plain_rules, "RulesText normal_font")
	_assert_font_supports_text(bold_font, plain_rules, "RulesText bold_font")

	# Verify RulesText scaling fits inside the 720x1280 portrait inner content rect
	# (measured live via MCP: 624w x 882h after safe area, card inset, 110h title, 4h sep, 60h gaps, 80h button).
	rules_text.size = Vector2(624.0, 882.0)
	modal.refresh_layout()
	var chosen_size: int = rules_text.get_theme_font_size("normal_font_size")
	assert_gte(float(chosen_size), float(rules_text.min_font_size), "Scaled font size must be >= min_font_size.")
	assert_lte(float(chosen_size), float(rules_text.max_font_size), "Scaled font size must be <= max_font_size.")
	assert_eq(chosen_size, rules_text.get_theme_font_size("bold_font_size"), "Bold and normal font sizes must stay synchronized.")
	assert_false(rules_text.scroll_active, "scroll_active must stay false after refresh_layout().")
	assert_lte(float(rules_text.get_content_height()), rules_text.size.y, "RulesText content height must fit inside 720x1280 card without clipping.")


func test_how_to_play_modal_lifecycle_and_dismissal() -> void:
	var modal: HowToPlayModal = _instantiate_scene(HOW_TO_PLAY_SCENE_PATH) as HowToPlayModal
	assert_not_null(modal, "HowToPlayModal must instantiate.")
	if modal == null:
		return

	var closed_count: Array[int] = [0]
	modal.closed.connect(func() -> void:
		closed_count[0] += 1
	)

	# Dismiss via Got It button.
	modal.open_modal()
	assert_true(modal.visible, "open_modal() must make HowToPlayModal visible.")
	var close_btn: Button = modal.get_node_or_null("SafeAreaLayout/CardPanel/ContentVBox/CloseButton") as Button
	assert_not_null(close_btn, "CloseButton must exist.")
	if close_btn != null:
		close_btn.pressed.emit()
	assert_false(modal.visible, "CloseButton press must hide HowToPlayModal.")
	assert_eq(closed_count[0], 1, "CloseButton press must emit closed once.")

	# Closing again while already hidden must be a no-op.
	modal.close_modal()
	assert_eq(closed_count[0], 1, "Closing hidden HowToPlayModal must not emit closed again.")

	# Dismiss via ui_cancel (Escape) while visible; ignored while hidden.
	var cancel_event: InputEventAction = InputEventAction.new()
	cancel_event.action = "ui_cancel"
	cancel_event.pressed = true
	modal.call("_unhandled_input", cancel_event)
	assert_eq(closed_count[0], 1, "ui_cancel while hidden must be ignored.")

	modal.open_modal()
	assert_true(modal.visible, "open_modal() must reopen HowToPlayModal.")
	modal.call("_unhandled_input", cancel_event)
	assert_false(modal.visible, "ui_cancel while visible must hide HowToPlayModal.")
	assert_eq(closed_count[0], 2, "ui_cancel while visible must emit closed.")

	# Dismiss via Android Back (NOTIFICATION_WM_GO_BACK_REQUEST) while visible; ignored while hidden.
	modal.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	assert_eq(closed_count[0], 2, "Back notification while hidden must be ignored.")

	modal.open_modal()
	modal.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	assert_false(modal.visible, "Back notification while visible must hide HowToPlayModal.")
	assert_eq(closed_count[0], 3, "Back notification while visible must emit closed.")


func test_credits_modal_structure_badges_and_no_raw_urls() -> void:
	assert_file_exists(CREDITS_SCRIPT_PATH, "CreditsModal script must exist.")
	assert_file_exists(OGS_BADGE_PATH, "OpenGameStackMonoChrome.png must exist.")
	assert_file_exists(AUDRAIN_BADGE_PATH, "AudrainEntertainment.png must exist.")
	assert_file_exists(GITHUB_BADGE_PATH, "github_icon.png must exist.")
	assert_file_exists(WEB_ICON_PATH, "web_icon.png must exist.")

	var modal: CreditsModal = _instantiate_scene(CREDITS_SCENE_PATH) as CreditsModal
	assert_not_null(modal, "CreditsModal root must have class_name CreditsModal.")
	if modal == null:
		return

	_assert_common_modal_chrome(modal, "CREDITS", "CreditsModal")
	_assert_no_raw_urls_or_dashes_recursive(modal, "CreditsModal")

	var rows_path: String = "SafeAreaLayout/CardPanel/ContentVBox/RowsContainer"
	var expected_rows: Array[Dictionary] = [
		{
			"row": "OpenGameStackRow",
			"badge": OGS_BADGE_PATH,
			"copy": "Developed by Open Game Stack",
			"button": "OgsLinkButton",
		},
		{
			"row": "AudrainRow",
			"badge": AUDRAIN_BADGE_PATH,
			"copy": "Published by Audrain Entertainment",
			"button": "AudrainLinkButton",
		},
		{
			"row": "GitHubRow",
			"badge": GITHUB_BADGE_PATH,
			"copy": "Ultimate Tic-Tac-Toe is an open-source game hosted on GitHub",
			"button": "GitHubLinkButton",
		},
	]

	for spec in expected_rows:
		var row_name: String = str(spec["row"])
		var row: HBoxContainer = modal.get_node_or_null("%s/%s" % [rows_path, row_name]) as HBoxContainer
		assert_not_null(row, "CreditsModal must contain HBoxContainer '%s'." % row_name)
		if row == null:
			continue

		var badge: TextureRect = row.get_node_or_null("BadgeTexture") as TextureRect
		assert_not_null(badge, "%s must contain BadgeTexture." % row_name)
		if badge != null:
			assert_approx(badge.custom_minimum_size.x, 144.0, 0.1, "%s badge width must be 144." % row_name)
			assert_approx(badge.custom_minimum_size.y, 144.0, 0.1, "%s badge height must be 144." % row_name)
			assert_eq(badge.stretch_mode, TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "%s badge must preserve aspect ratio." % row_name)
			assert_not_null(badge.texture, "%s badge texture must be assigned." % row_name)
			if badge.texture != null:
				assert_eq(badge.texture.resource_path, str(spec["badge"]), "%s badge path mismatch." % row_name)

		var copy_label: Label = row.get_node_or_null("InfoVBox/AttributionLabel") as Label
		assert_not_null(copy_label, "%s must contain AttributionLabel." % row_name)
		if copy_label != null:
			assert_eq(copy_label.text, str(spec["copy"]), "%s attribution copy mismatch." % row_name)
			assert_eq(copy_label.get_theme_font_size("font_size"), 24, "%s attribution font size must be 24." % row_name)
			assert_eq(copy_label.autowrap_mode, TextServer.AUTOWRAP_WORD_SMART, "%s attribution must use AUTOWRAP_WORD_SMART." % row_name)
			var copy_font: Font = copy_label.get_theme_font("font")
			_assert_font_fallbacks(copy_font, "%s AttributionLabel font" % row_name)
			_assert_font_supports_text(copy_font, copy_label.text, "%s AttributionLabel" % row_name)

		var btn_name: String = str(spec["button"])
		var link_btn: Button = row.get_node_or_null("InfoVBox/%s" % btn_name) as Button
		assert_not_null(link_btn, "%s must contain link Button '%s'." % [row_name, btn_name])
		if link_btn != null:
			assert_approx(link_btn.custom_minimum_size.x, 48.0, 0.1, "%s width must be 48." % btn_name)
			assert_approx(link_btn.custom_minimum_size.y, 48.0, 0.1, "%s height must be 48." % btn_name)
			assert_true(link_btn.expand_icon, "%s must enable expand_icon." % btn_name)
			assert_not_null(link_btn.icon, "%s icon must be assigned." % btn_name)
			if link_btn.icon != null:
				assert_eq(link_btn.icon.resource_path, WEB_ICON_PATH, "%s icon must be web_icon.png." % btn_name)
			var normal_sb: StyleBoxFlat = link_btn.get_theme_stylebox("normal") as StyleBoxFlat
			assert_not_null(normal_sb, "%s normal stylebox must be StyleBoxFlat." % btn_name)
			if normal_sb != null:
				_assert_color_approx(normal_sb.bg_color, Color("#ffffff"), "%s normal bg_color must be #ffffff" % btn_name)
			assert_gt(float(link_btn.tooltip_text.length()), 0.0, "%s must have a descriptive tooltip." % btn_name)


func test_credits_modal_url_opener_and_dismissal() -> void:
	var modal: CreditsModal = _instantiate_scene(CREDITS_SCENE_PATH) as CreditsModal
	assert_not_null(modal, "CreditsModal must instantiate.")
	if modal == null:
		return

	var opened_urls: Array[String] = []
	var emitted_urls: Array[String] = []
	var closed_count: Array[int] = [0]

	modal.set_url_opener(func(url: String) -> void:
		opened_urls.append(url)
	)
	modal.link_opened.connect(func(url: String) -> void:
		emitted_urls.append(url)
	)
	modal.closed.connect(func() -> void:
		closed_count[0] += 1
	)

	var rows_path: String = "SafeAreaLayout/CardPanel/ContentVBox/RowsContainer"
	var ogs_btn: Button = modal.get_node_or_null(rows_path + "/OpenGameStackRow/InfoVBox/OgsLinkButton") as Button
	var audrain_btn: Button = modal.get_node_or_null(rows_path + "/AudrainRow/InfoVBox/AudrainLinkButton") as Button
	var github_btn: Button = modal.get_node_or_null(rows_path + "/GitHubRow/InfoVBox/GitHubLinkButton") as Button
	assert_not_null(ogs_btn, "OgsLinkButton must exist.")
	assert_not_null(audrain_btn, "AudrainLinkButton must exist.")
	assert_not_null(github_btn, "GitHubLinkButton must exist.")

	if ogs_btn != null:
		ogs_btn.pressed.emit()
	if audrain_btn != null:
		audrain_btn.pressed.emit()
	if github_btn != null:
		github_btn.pressed.emit()

	var expected_urls: Array[String] = [OGS_URL, AUDRAIN_URL, GITHUB_URL]
	assert_eq(opened_urls, expected_urls, "Injectable URL opener must receive exact URLs in order.")
	assert_eq(emitted_urls, expected_urls, "link_opened signal must emit exact URLs in order.")

	# Clearing opener resets cleanly without error.
	modal.set_url_opener(Callable())

	# Dismiss via Got It button.
	modal.open_modal()
	modal.refresh_layout()
	assert_true(modal.visible, "open_modal() must make CreditsModal visible.")
	var close_btn: Button = modal.get_node_or_null("SafeAreaLayout/CardPanel/ContentVBox/CloseButton") as Button
	assert_not_null(close_btn, "CreditsModal CloseButton must exist.")
	if close_btn != null:
		close_btn.pressed.emit()
	assert_false(modal.visible, "CloseButton press must hide CreditsModal.")
	assert_eq(closed_count[0], 1, "CloseButton press must emit closed once.")

	modal.close_modal()
	assert_eq(closed_count[0], 1, "Closing hidden CreditsModal must not emit closed again.")

	# Dismiss via ui_cancel (Escape) while visible; ignored while hidden.
	var cancel_event: InputEventAction = InputEventAction.new()
	cancel_event.action = "ui_cancel"
	cancel_event.pressed = true
	modal.call("_unhandled_input", cancel_event)
	assert_eq(closed_count[0], 1, "ui_cancel while hidden must be ignored.")

	modal.open_modal()
	modal.call("_unhandled_input", cancel_event)
	assert_false(modal.visible, "ui_cancel while visible must hide CreditsModal.")
	assert_eq(closed_count[0], 2, "ui_cancel while visible must emit closed.")

	# Dismiss via Android Back (NOTIFICATION_WM_GO_BACK_REQUEST) while visible; ignored while hidden.
	modal.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	assert_eq(closed_count[0], 2, "Back notification while hidden must be ignored.")

	modal.open_modal()
	modal.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	assert_false(modal.visible, "Back notification while visible must hide CreditsModal.")
	assert_eq(closed_count[0], 3, "Back notification while visible must emit closed.")
