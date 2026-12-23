extends "res://tests/test_base.gd"

## Unit tests for 1930s monochrome theme resources, ThemeConstants, adaptive
## mascot icons, studio attribution badge, SafeAreaLayout, and RulesTextScaler.

const ThemeConstantsScript = preload("res://scripts/theme_constants.gd")
const SafeAreaLayoutScript = preload("res://scripts/safe_area_layout.gd")
const RulesTextScalerScript = preload("res://scripts/rules_text_scaler.gd")

const REQUIRED_SYMBOLS: Array[String] = [
	"<", "|", "☰", "✕", "▸", "▾", "★", "↺", "↻", "⌫", "▶", "→", "•",
]

func _assert_color_approx(actual: Color, expected_hex: String, msg: String) -> void:
	var expected: Color = Color(expected_hex)
	assert_approx(actual.r, expected.r, 0.005, "%s (red)" % msg)
	assert_approx(actual.g, expected.g, 0.005, "%s (green)" % msg)
	assert_approx(actual.b, expected.b, 0.005, "%s (blue)" % msg)
	assert_approx(actual.a, expected.a, 0.005, "%s (alpha)" % msg)

func _assert_font_variation_has_fallbacks_and_symbols(font: Font, label: String) -> void:
	assert_not_null(font, "%s must not be null." % label)
	assert_false(font is SystemFont, "%s must not be a SystemFont." % label)
	if font == null:
		return

	assert_true(font is FontVariation, "%s must be a FontVariation." % label)
	if font is FontVariation:
		var fv: FontVariation = font as FontVariation
		assert_not_null(fv.base_font, "%s must explicitly bind base_font." % label)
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

	for ch in REQUIRED_SYMBOLS:
		assert_true(
			font.has_char(ord(ch)),
			"%s must support symbol '%s' (U+%04X)." % [label, ch, ord(ch)]
		)

func _assert_png_integrity(res_path: String, label: String) -> void:
	assert_file_exists(res_path, "%s must exist." % label)
	var file: FileAccess = FileAccess.open(res_path, FileAccess.READ)
	assert_not_null(file, "%s must be readable via FileAccess." % label)
	if file != null:
		var length: int = int(file.get_length())
		assert_gt(float(length), 1024.0, "%s must be larger than 1 KB (not an LFS pointer)." % label)
		var header: PackedByteArray = file.get_buffer(8)
		var expected_header: PackedByteArray = PackedByteArray([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])
		assert_eq(header, expected_header, "%s must start with valid PNG magic bytes." % label)
	var tex: Texture2D = load(res_path) as Texture2D
	assert_not_null(tex, "%s must load as a valid Texture2D." % label)

func test_theme_constants_colors_and_font_helpers() -> void:
	_assert_color_approx(ThemeConstantsScript.COLOR_BG_DARK, "#121212", "COLOR_BG_DARK")
	_assert_color_approx(ThemeConstantsScript.COLOR_PANEL_BG, "#0e0e10", "COLOR_PANEL_BG")
	_assert_color_approx(ThemeConstantsScript.COLOR_BUTTON_NORMAL, "#1c1c1e", "COLOR_BUTTON_NORMAL")
	_assert_color_approx(ThemeConstantsScript.COLOR_BUTTON_HOVER, "#2c2c30", "COLOR_BUTTON_HOVER")
	_assert_color_approx(ThemeConstantsScript.COLOR_BUTTON_PRESSED, "#141416", "COLOR_BUTTON_PRESSED")
	_assert_color_approx(ThemeConstantsScript.COLOR_FOREGROUND, "#ffffff", "COLOR_FOREGROUND")
	_assert_color_approx(ThemeConstantsScript.COLOR_TEXT_MUTED, "#b3b3b3", "COLOR_TEXT_MUTED")

	_assert_color_approx(ThemeConstantsScript.COLOR_ACTIVE_BOARD_HIGHLIGHT, "#f57c00", "COLOR_ACTIVE_BOARD_HIGHLIGHT")
	_assert_color_approx(ThemeConstantsScript.COLOR_LAST_MOVE_HIGHLIGHT, "#d4a017", "COLOR_LAST_MOVE_HIGHLIGHT")
	_assert_color_approx(ThemeConstantsScript.COLOR_WIN_LINE_HIGHLIGHT, "#f57c00", "COLOR_WIN_LINE_HIGHLIGHT")
	_assert_color_approx(ThemeConstantsScript.COLOR_INACTIVE_SUBBOARD, "#161618", "COLOR_INACTIVE_SUBBOARD")
	_assert_color_approx(ThemeConstantsScript.COLOR_INACTIVE_SUBBOARD_TINT, "#555558", "COLOR_INACTIVE_SUBBOARD_TINT")

	var normal_font: FontVariation = ThemeConstantsScript.create_normal_font()
	var bold_font: FontVariation = ThemeConstantsScript.create_bold_font()
	_assert_font_variation_has_fallbacks_and_symbols(normal_font, "ThemeConstants normal font")
	_assert_font_variation_has_fallbacks_and_symbols(bold_font, "ThemeConstants bold font")
	assert_approx(normal_font.variation_embolden, 0.0, 0.001, "Normal font variation_embolden should be 0.0.")
	assert_approx(bold_font.variation_embolden, 0.45, 0.001, "Bold font variation_embolden should be 0.45.")

func test_default_font_and_theme_1930s_resources() -> void:
	var default_font_path: String = "res://resources/default_font.tres"
	var theme_path: String = "res://resources/theme_1930s.tres"
	assert_file_exists(default_font_path, "default_font.tres must exist.")
	assert_file_exists(theme_path, "theme_1930s.tres must exist.")

	assert_eq(
		str(ProjectSettings.get_setting("gui/theme/custom", "")),
		theme_path,
		"project.godot gui/theme/custom must point to theme_1930s.tres."
	)
	assert_eq(
		str(ProjectSettings.get_setting("gui/theme/custom_font", "")),
		default_font_path,
		"project.godot gui/theme/custom_font must remain default_font.tres."
	)

	var default_font_file: FileAccess = FileAccess.open(default_font_path, FileAccess.READ)
	assert_not_null(default_font_file, "default_font.tres must be readable.")
	if default_font_file != null:
		var df_text: String = default_font_file.get_as_text()
		assert_contains(df_text, "\n\n[resource]", "default_font.tres must preserve a blank line before [resource].")
		assert_false("SystemFont" in df_text, "default_font.tres must not reference SystemFont.")

	var theme_file: FileAccess = FileAccess.open(theme_path, FileAccess.READ)
	assert_not_null(theme_file, "theme_1930s.tres must be readable.")
	if theme_file != null:
		var theme_text: String = theme_file.get_as_text()
		assert_contains(theme_text, "\n\n[resource]", "theme_1930s.tres must preserve a blank line before [resource].")
		assert_false("SystemFont" in theme_text, "theme_1930s.tres must not reference SystemFont.")

	var default_font: Font = load(default_font_path) as Font
	_assert_font_variation_has_fallbacks_and_symbols(default_font, "default_font.tres")

	var theme_res: Theme = load(theme_path) as Theme
	assert_not_null(theme_res, "theme_1930s.tres must load cleanly as a Theme.")
	if theme_res == null:
		return

	_assert_font_variation_has_fallbacks_and_symbols(theme_res.default_font, "theme_1930s default_font")
	_assert_font_variation_has_fallbacks_and_symbols(theme_res.get_font("font", "Button"), "theme_1930s Button/fonts/font")
	_assert_font_variation_has_fallbacks_and_symbols(theme_res.get_font("font", "Label"), "theme_1930s Label/fonts/font")

	var expected_button_colors: Dictionary = {
		"normal": "#1c1c1e",
		"hover": "#2c2c30",
		"focus": "#2c2c30",
		"pressed": "#141416",
		"disabled": "#141416",
	}
	for state_name in expected_button_colors.keys():
		var state_key: String = str(state_name)
		var expected_hex: String = str(expected_button_colors[state_key])
		var sb: StyleBoxFlat = theme_res.get_stylebox(state_key, "Button") as StyleBoxFlat
		assert_not_null(sb, "Button stylebox '%s' must be StyleBoxFlat." % state_key)
		if sb != null:
			_assert_color_approx(sb.bg_color, expected_hex, "Button/%s bg_color" % state_key)
			_assert_color_approx(sb.border_color, "#ffffff", "Button/%s border_color" % state_key)
			assert_eq(sb.border_width_left, 2, "Button/%s left border width must be 2." % state_key)
			assert_eq(sb.border_width_top, 2, "Button/%s top border width must be 2." % state_key)
			assert_eq(sb.border_width_right, 2, "Button/%s right border width must be 2." % state_key)
			assert_eq(sb.border_width_bottom, 2, "Button/%s bottom border width must be 2." % state_key)
			assert_eq(sb.corner_radius_top_left, 8, "Button/%s corner radius must be 8." % state_key)
			assert_eq(sb.corner_radius_bottom_right, 8, "Button/%s corner radius must be 8." % state_key)

	_assert_color_approx(theme_res.get_color("font_color", "Button"), "#ffffff", "Button font_color")
	_assert_color_approx(theme_res.get_color("font_disabled_color", "Button"), "#b3b3b3", "Button font_disabled_color")
	_assert_color_approx(theme_res.get_color("font_color", "Label"), "#ffffff", "Label font_color")

	for control_type in ["Panel", "PanelContainer"]:
		var panel_sb: StyleBoxFlat = theme_res.get_stylebox("panel", control_type) as StyleBoxFlat
		assert_not_null(panel_sb, "%s stylebox 'panel' must be StyleBoxFlat." % control_type)
		if panel_sb != null:
			_assert_color_approx(panel_sb.bg_color, "#0e0e10", "%s bg_color" % control_type)
			_assert_color_approx(panel_sb.border_color, "#ffffff", "%s border_color" % control_type)
			assert_eq(panel_sb.border_width_left, 3, "%s border width must be 3." % control_type)
			assert_eq(panel_sb.border_width_top, 3, "%s border width must be 3." % control_type)
			assert_eq(panel_sb.border_width_right, 3, "%s border width must be 3." % control_type)
			assert_eq(panel_sb.border_width_bottom, 3, "%s border width must be 3." % control_type)
			assert_eq(panel_sb.corner_radius_top_left, 12, "%s corner radius must be 12." % control_type)
			assert_eq(panel_sb.corner_radius_bottom_right, 12, "%s corner radius must be 12." % control_type)

	var sep_sb: StyleBoxLine = theme_res.get_stylebox("separator", "HSeparator") as StyleBoxLine
	assert_not_null(sep_sb, "HSeparator stylebox 'separator' must be StyleBoxLine.")
	if sep_sb != null:
		_assert_color_approx(sep_sb.color, "#ffffff", "HSeparator color")
		assert_eq(sep_sb.thickness, 2, "HSeparator thickness must be 2.")

func test_mascot_icons_and_studio_badge_integrity() -> void:
	var icon_path: String = "res://assets/icons/icon.png"
	var fg_path: String = "res://assets/icons/icon_foreground.png"
	var bg_path: String = "res://assets/icons/icon_background.png"
	var badge_path: String = "res://assets/icons/AudrainEntertainment.png"

	_assert_png_integrity(icon_path, "icon.png")
	_assert_png_integrity(fg_path, "icon_foreground.png")
	_assert_png_integrity(badge_path, "AudrainEntertainment.png")

	# Solid 432x432 PNGs compress well below 1 KB, so verify magic bytes and dimensions directly.
	assert_file_exists(bg_path, "icon_background.png must exist.")
	var bg_file: FileAccess = FileAccess.open(bg_path, FileAccess.READ)
	assert_not_null(bg_file, "icon_background.png must be readable.")
	if bg_file != null:
		var bg_header: PackedByteArray = bg_file.get_buffer(8)
		var expected_header: PackedByteArray = PackedByteArray([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])
		assert_eq(bg_header, expected_header, "icon_background.png must start with PNG magic bytes.")
	var bg_tex: Texture2D = load(bg_path) as Texture2D
	assert_not_null(bg_tex, "icon_background.png must load as a valid Texture2D.")

	# Check raw pixel dimensions, monochrome invariant, transparency, and safe zone.
	var icon_img: Image = Image.load_from_file(ProjectSettings.globalize_path(icon_path))
	assert_not_null(icon_img, "icon.png image must load from disk.")
	if icon_img != null:
		assert_eq(icon_img.get_width(), 512, "icon.png width must be 512.")
		assert_eq(icon_img.get_height(), 512, "icon.png height must be 512.")
		assert_eq(icon_img.get_pixel(0, 0).a, 0.0, "icon.png top-left corner must be transparent.")
		assert_eq(icon_img.get_pixel(511, 0).a, 0.0, "icon.png top-right corner must be transparent.")
		assert_eq(icon_img.get_pixel(0, 511).a, 0.0, "icon.png bottom-left corner must be transparent.")
		assert_eq(icon_img.get_pixel(511, 511).a, 0.0, "icon.png bottom-right corner must be transparent.")
		var chromatic_icon: int = 0
		for y in range(icon_img.get_height()):
			for x in range(icon_img.get_width()):
				var p: Color = icon_img.get_pixel(x, y)
				if absf(p.r - p.g) > 0.004 or absf(p.g - p.b) > 0.004:
					chromatic_icon += 1
		assert_eq(chromatic_icon, 0, "icon.png must be strictly monochrome (R == G == B).")

	var fg_img: Image = Image.load_from_file(ProjectSettings.globalize_path(fg_path))
	assert_not_null(fg_img, "icon_foreground.png image must load from disk.")
	if fg_img != null:
		assert_eq(fg_img.get_width(), 432, "icon_foreground.png width must be 432.")
		assert_eq(fg_img.get_height(), 432, "icon_foreground.png height must be 432.")
		assert_eq(fg_img.get_pixel(0, 0).a, 0.0, "icon_foreground.png top-left corner must be transparent.")
		assert_eq(fg_img.get_pixel(431, 0).a, 0.0, "icon_foreground.png top-right corner must be transparent.")
		assert_eq(fg_img.get_pixel(0, 431).a, 0.0, "icon_foreground.png bottom-left corner must be transparent.")
		assert_eq(fg_img.get_pixel(431, 431).a, 0.0, "icon_foreground.png bottom-right corner must be transparent.")
		var chromatic_fg: int = 0
		var max_dist_216: float = 0.0
		var max_dist_215: float = 0.0
		var visible_pixels: int = 0
		for y in range(fg_img.get_height()):
			for x in range(fg_img.get_width()):
				var p: Color = fg_img.get_pixel(x, y)
				if absf(p.r - p.g) > 0.004 or absf(p.g - p.b) > 0.004:
					chromatic_fg += 1
				if p.a > 0.0:
					visible_pixels += 1
					var d216: float = Vector2(float(x), float(y)).distance_to(Vector2(216.0, 216.0))
					var d215: float = Vector2(float(x), float(y)).distance_to(Vector2(215.5, 215.5))
					if d216 > max_dist_216:
						max_dist_216 = d216
					if d215 > max_dist_215:
						max_dist_215 = d215
		assert_eq(chromatic_fg, 0, "icon_foreground.png must be strictly monochrome (R == G == B).")
		assert_gt(float(visible_pixels), 1000.0, "icon_foreground.png must contain visible emblem artwork.")
		assert_lte(max_dist_216, 142.0, "All non-transparent pixels in icon_foreground.png must lie within r <= 142.0 of (216, 216).")
		assert_lte(max_dist_215, 142.0, "All non-transparent pixels in icon_foreground.png must lie within r <= 142.0 of (215.5, 215.5).")

	var bg_img: Image = Image.load_from_file(ProjectSettings.globalize_path(bg_path))
	assert_not_null(bg_img, "icon_background.png image must load from disk.")
	if bg_img != null:
		assert_eq(bg_img.get_width(), 432, "icon_background.png width must be 432.")
		assert_eq(bg_img.get_height(), 432, "icon_background.png height must be 432.")
		var expected_bg: Color = Color("#121212")
		for sample_pos in [Vector2i(0, 0), Vector2i(216, 216), Vector2i(431, 0), Vector2i(0, 431), Vector2i(431, 431)]:
			var sp: Color = bg_img.get_pixelv(sample_pos)
			assert_approx(sp.r, expected_bg.r, 0.005, "icon_background.png pixel must match #121212 red.")
			assert_approx(sp.g, expected_bg.g, 0.005, "icon_background.png pixel must match #121212 green.")
			assert_approx(sp.b, expected_bg.b, 0.005, "icon_background.png pixel must match #121212 blue.")
			assert_approx(sp.a, 1.0, 0.005, "icon_background.png pixel must be opaque.")

func test_safe_area_layout_inset_calculations_and_margins() -> void:
	var headless_insets: Dictionary = SafeAreaLayoutScript.calculate_safe_insets(
		Rect2i(0, 120, 1080, 2160),
		Vector2i(1080, 2400),
		Vector2(720.0, 1280.0),
		true
	)
	assert_eq(int(headless_insets.get("top", -1)), 0, "Headless top inset must be 0.")
	assert_eq(int(headless_insets.get("bottom", -1)), 0, "Headless bottom inset must be 0.")
	assert_eq(int(headless_insets.get("left", -1)), 0, "Headless left inset must be 0.")
	assert_eq(int(headless_insets.get("right", -1)), 0, "Headless right inset must be 0.")

	var invalid_insets: Dictionary = SafeAreaLayoutScript.calculate_safe_insets(
		Rect2i(0, 0, 0, 0),
		Vector2i(0, 0),
		Vector2(720.0, 1280.0),
		false
	)
	assert_eq(int(invalid_insets.get("top", -1)), 0, "Invalid screen_size top inset must be 0.")
	assert_eq(int(invalid_insets.get("bottom", -1)), 0, "Invalid screen_size bottom inset must be 0.")

	# Physical 1080x2400 with 120px top notch, 90px bottom gesture bar, 30px side cutouts.
	# Scaled to 720x1280: top = round(120 * 1280 / 2400) = 64, bottom = 48, left = 20, right = 20.
	var scaled_insets: Dictionary = SafeAreaLayoutScript.calculate_safe_insets(
		Rect2i(30, 120, 1020, 2190),
		Vector2i(1080, 2400),
		Vector2(720.0, 1280.0),
		false
	)
	assert_eq(int(scaled_insets.get("top", -1)), 64, "Top notch inset should scale to 64.")
	assert_eq(int(scaled_insets.get("bottom", -1)), 48, "Bottom gesture-bar inset should scale to 48.")
	assert_eq(int(scaled_insets.get("left", -1)), 20, "Left cutout inset should scale to 20.")
	assert_eq(int(scaled_insets.get("right", -1)), 20, "Right cutout inset should scale to 20.")

	# Desktop windowed mode offset from screen origin must clamp cleanly to 0.
	var windowed_insets: Dictionary = SafeAreaLayoutScript.calculate_safe_insets(
		Rect2i(0, 0, 1920, 1040),
		Vector2i(405, 720),
		Vector2(720.0, 1280.0),
		false,
		Vector2i(500, 150)
	)
	assert_eq(int(windowed_insets.get("left", -1)), 0, "Windowed left inset must clamp to 0.")
	assert_eq(int(windowed_insets.get("top", -1)), 0, "Windowed top inset must clamp to 0.")
	assert_eq(int(windowed_insets.get("right", -1)), 0, "Windowed right inset must clamp to 0.")
	assert_eq(int(windowed_insets.get("bottom", -1)), 0, "Windowed bottom inset must clamp to 0.")

	# Live node check inside test_root_window.
	# Note: test_runner.gd executes inside _init() before SceneTree runs frames,
	# so invoke _ready() explicitly to exercise lifecycle margin setup.
	var layout: MarginContainer = SafeAreaLayoutScript.new()
	layout.set("base_margin_left", 24)
	layout.set("base_margin_top", 36)
	layout.set("base_margin_right", 24)
	layout.set("base_margin_bottom", 48)
	test_root_window.add_child(layout)
	layout.call("_ready")

	if DisplayServer.get_name() == "headless":
		assert_eq(layout.get_theme_constant("margin_left"), 24, "Headless _ready margin_left must match base.")
		assert_eq(layout.get_theme_constant("margin_top"), 36, "Headless _ready margin_top must match base.")
		assert_eq(layout.get_theme_constant("margin_right"), 24, "Headless _ready margin_right must match base.")
		assert_eq(layout.get_theme_constant("margin_bottom"), 48, "Headless _ready margin_bottom must match base.")

	layout.call("apply_insets", scaled_insets)
	assert_eq(layout.get_theme_constant("margin_left"), 44, "margin_left should combine base + inset.")
	assert_eq(layout.get_theme_constant("margin_top"), 100, "margin_top should combine base + inset.")
	assert_eq(layout.get_theme_constant("margin_right"), 44, "margin_right should combine base + inset.")
	assert_eq(layout.get_theme_constant("margin_bottom"), 96, "margin_bottom should combine base + inset.")

	layout.free()

class MockRulesTextScaler extends "res://scripts/rules_text_scaler.gd":
	var height_per_font_px: int = 10

	func _get_current_content_height() -> int:
		return get_theme_font_size("normal_font_size") * height_per_font_px

func test_rules_text_scaler_fonts_and_dynamic_scaling() -> void:
	var scaler: RichTextLabel = RulesTextScalerScript.new()
	assert_false(scaler.scroll_active, "RulesTextScaler scroll_active must be false in _init.")
	assert_true(scaler.bbcode_enabled, "RulesTextScaler bbcode_enabled must be true in _init.")
	scaler.size = Vector2(600.0, 420.0)
	scaler.scroll_active = true
	test_root_window.add_child(scaler)
	scaler.call("_ready")

	assert_false(scaler.scroll_active, "RulesTextScaler scroll_active must be forced false in _ready.")
	assert_true(scaler.bbcode_enabled, "RulesTextScaler bbcode_enabled must be true in _ready.")
	assert_eq(int(scaler.get("max_font_size")), 30, "RulesTextScaler default max_font_size must be 30.")
	assert_eq(int(scaler.get("min_font_size")), 14, "RulesTextScaler default min_font_size must be 14.")

	var normal_font: Font = scaler.get_theme_font("normal_font")
	var bold_font: Font = scaler.get_theme_font("bold_font")
	_assert_font_variation_has_fallbacks_and_symbols(normal_font, "RulesTextScaler normal_font")
	_assert_font_variation_has_fallbacks_and_symbols(bold_font, "RulesTextScaler bold_font")
	if bold_font is FontVariation:
		assert_approx((bold_font as FontVariation).variation_embolden, 0.45, 0.001, "RulesTextScaler bold_font must use embolden 0.45.")

	var long_text: String = "[b]1. Nested 3x3 Board[/b]\n• Play across nine interconnected 3x3 boards.\n\n[b]2. Sub-Board Routing[/b]\n• Your cell position routes your opponent to the matching sub-board."
	var live_size: int = int(scaler.call("set_rules_text", long_text))
	assert_gte(float(live_size), 14.0, "Live scaled font size must not drop below min_font_size (14).")
	assert_lte(float(live_size), 30.0, "Live scaled font size must not exceed max_font_size (30).")
	assert_false(scaler.scroll_active, "scroll_active must stay false after set_rules_text.")
	scaler.free()

	# Deterministic step-down and clamping tests (avoids async headless RichTextLabel layout timing).
	var mock_scaler: MockRulesTextScaler = MockRulesTextScaler.new()
	mock_scaler.size = Vector2(460.0, 220.0)
	test_root_window.add_child(mock_scaler)
	mock_scaler.call("_ready")

	# Short text fits at max_font_size (30 * 5 = 150 <= 220).
	mock_scaler.height_per_font_px = 5
	var short_size: int = mock_scaler.scale_text_to_fit()
	assert_eq(short_size, 30, "Short rules text should stay at max_font_size (30).")
	assert_eq(mock_scaler.get_theme_font_size("normal_font_size"), 30, "normal_font_size must match 30.")
	assert_eq(mock_scaler.get_theme_font_size("bold_font_size"), 30, "bold_font_size must match 30.")

	# Medium text shrinks to exact fitting size (220 / 10 = 22).
	mock_scaler.height_per_font_px = 10
	var medium_size: int = mock_scaler.scale_text_to_fit()
	assert_eq(medium_size, 22, "Medium BBCode rules text must scale to exact fitting size 22.")
	assert_lt(float(medium_size), 30.0, "Medium rules text must scale below max_font_size (30).")
	assert_gte(float(medium_size), 14.0, "Scaled font size must not drop below min_font_size (14).")
	assert_eq(mock_scaler.get_theme_font_size("normal_font_size"), 22, "normal_font_size override must match 22.")
	assert_eq(mock_scaler.get_theme_font_size("bold_font_size"), 22, "bold_font_size override must match 22.")

	# Overflowing text clamps cleanly at min_font_size (14 * 30 = 420 > 220).
	mock_scaler.height_per_font_px = 30
	var min_size: int = mock_scaler.scale_text_to_fit()
	assert_eq(min_size, 14, "Overflowing BBCode rules text must clamp at min_font_size (14).")
	assert_eq(mock_scaler.get_theme_font_size("normal_font_size"), 14, "normal_font_size override must clamp at 14.")
	assert_eq(mock_scaler.get_theme_font_size("bold_font_size"), 14, "bold_font_size override must clamp at 14.")
	assert_false(mock_scaler.scroll_active, "scroll_active must stay false after scaling.")

	mock_scaler.free()
