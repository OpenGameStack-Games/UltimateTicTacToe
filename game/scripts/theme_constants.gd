class_name ThemeConstants
extends RefCounted

## Defines the 1930s rubber-hose monochrome palette, strictly reserved gameplay
## highlight colors, shared border/corner geometry, and bundled font helpers for
## Ultimate Tic-Tac-Toe.

# Primary 1930s monochrome palette.
const COLOR_BG_DARK: Color = Color("#121212")
const COLOR_PANEL_BG: Color = Color("#0e0e10")
const COLOR_BUTTON_NORMAL: Color = Color("#1c1c1e")
const COLOR_BUTTON_HOVER: Color = Color("#2c2c30")
const COLOR_BUTTON_PRESSED: Color = Color("#141416")
const COLOR_FOREGROUND: Color = Color("#ffffff")
const COLOR_TEXT_MUTED: Color = Color("#b3b3b3")

# Strictly reserved functional gameplay highlight colors (board cues only).
const COLOR_ACTIVE_BOARD_HIGHLIGHT: Color = Color("#f57c00")
const COLOR_LAST_MOVE_HIGHLIGHT: Color = Color("#d4a017")
const COLOR_WIN_LINE_HIGHLIGHT: Color = Color("#f57c00")
const COLOR_INACTIVE_SUBBOARD: Color = Color("#161618")
const COLOR_INACTIVE_SUBBOARD_TINT: Color = Color("#555558")

# Shared 1930s border and corner metrics matching res://resources/theme_1930s.tres.
const BORDER_WIDTH_BUTTON: int = 2
const BORDER_WIDTH_PANEL: int = 3
const CORNER_RADIUS_BUTTON: int = 8
const CORNER_RADIUS_PANEL: int = 12
const SEPARATOR_THICKNESS: int = 2

# Bundled Web/HTML5-safe font paths and faux-bold embolden weight.
const FONT_BASE_PATH: String = "res://assets/fonts/DejaVuSans.ttf"
const FONT_SYMBOLS_PATH: String = "res://assets/fonts/NotoSansSymbols-Regular.ttf"
const FAUX_BOLD_EMBOLDEN: float = 0.45

## Creates a FontVariation backed by DejaVuSans.ttf with NotoSansSymbols-Regular.ttf
## and DejaVuSans.ttf attached as explicit fallbacks (never SystemFont).
static func create_font_variation(embolden: float = 0.0) -> FontVariation:
	var font_var: FontVariation = FontVariation.new()
	var base_font: FontFile = load(FONT_BASE_PATH) as FontFile
	var symbols_font: FontFile = load(FONT_SYMBOLS_PATH) as FontFile

	if base_font == null:
		push_error("ThemeConstants: Failed to load base font: %s" % FONT_BASE_PATH)
	if symbols_font == null:
		push_error("ThemeConstants: Failed to load fallback symbols font: %s" % FONT_SYMBOLS_PATH)

	font_var.base_font = base_font
	var fallback_list: Array[Font] = []
	if symbols_font != null:
		fallback_list.append(symbols_font)
	if base_font != null:
		fallback_list.append(base_font)
	font_var.fallbacks = fallback_list

	if embolden != 0.0:
		font_var.variation_embolden = embolden

	return font_var

## Creates a normal-weight FontVariation with bundled Web/HTML5 symbol fallbacks.
static func create_normal_font() -> FontVariation:
	return create_font_variation(0.0)

## Creates a faux-bold FontVariation (variation_embolden = 0.45) with bundled
## Web/HTML5 symbol fallbacks.
static func create_bold_font() -> FontVariation:
	return create_font_variation(FAUX_BOLD_EMBOLDEN)
