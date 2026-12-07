class_name UiTokens
extends RefCounted

## Redesign Stage 1: Design tokens (spacing, radii, typography, touch targets, motion timings)
## and safe autoload accessors for day/night palette, fonts, and accessibility settings.
## All pixel tokens are in 720x1280 logical viewport units.

const _PaletteScript = preload("res://scripts/autoload/palette.gd")

# --- Spacing (8 px grid) -------------------------------------------------------------------------
const SP_XS: int = 4
const SP_SM: int = 8
const SP_MD: int = 16
const SP_LG: int = 24
const SP_XL: int = 32

# --- Corner Radii --------------------------------------------------------------------------------
const R_SM: int = 14
const R_MD: int = 20
const R_LG: int = 26
const R_XL: int = 32
const R_PILL: int = 999

# --- Type Scale (720x1280 logical px) ------------------------------------------------------------
const TYPE_HERO: int = 52
const TYPE_TITLE: int = 42
const TYPE_H1: int = 34
const TYPE_H2: int = 28
const TYPE_BODY: int = 24
const TYPE_CAPTION: int = 20
const TYPE_MICRO: int = 17

# --- Touch Targets -------------------------------------------------------------------------------
const BTN_PRIMARY_H: int = 112
const BTN_H: int = 96
const CHIP_H: int = 64

# --- Motion Timings (seconds) --------------------------------------------------------------------
const DUR_PRESS_DOWN: float = 0.07
const DUR_PRESS_UP: float = 0.16
const DUR_MICRO: float = 0.14
const DUR_PROGRESS: float = 0.30
const DUR_MODAL_IN: float = 0.24
const DUR_FADE: float = 0.18
const DUR_CARD_STAGGER: float = 0.05
const DUR_TOAST_IN: float = 0.16
const TOAST_HOLD: float = 1.2
const DUR_TOAST_OUT: float = 0.24

# --- Font Resource Paths -------------------------------------------------------------------------
const FONT_BODY: String = "res://assets/fonts/Nunito-SemiBold.ttf"
const FONT_BOLD: String = "res://assets/fonts/Nunito-Bold.ttf"
const FONT_DISPLAY: String = "res://assets/fonts/Nunito-ExtraBold.ttf"

static var _font_cache: Dictionary[StringName, Font] = {}


## Returns the cached Nunito Font for &"body", &"bold", or &"display".
## Returns AppSettings.dyslexia_variation() when dyslexia font is enabled, and falls back to
## ThemeDB.fallback_font if a font file is missing.
static func font(weight: StringName = &"body") -> Font:
	if AppSettings.is_dyslexia_font():
		return AppSettings.dyslexia_variation()
	var key: StringName = &"body"
	var path: String = FONT_BODY
	if weight == &"bold":
		key = &"bold"
		path = FONT_BOLD
	elif weight == &"display":
		key = &"display"
		path = FONT_DISPLAY
	if _font_cache.has(key):
		return _font_cache[key]
	var loaded: Font = null
	if ResourceLoader.exists(path):
		loaded = load(path) as Font
	if loaded == null:
		loaded = ThemeDB.fallback_font
	_font_cache[key] = loaded
	return loaded


## Returns a semantic color from the Palette autoload, falling back to Palette.DAY when headless
## tests run without autoloads.
static func color(key: String) -> Color:
	var pal: Node = _palette_node()
	if pal != null and pal.has_method("color"):
		return pal.call("color", key) as Color
	var day_colors: Dictionary[String, Color] = _PaletteScript.DAY
	if day_colors.has(key):
		return day_colors[key]
	push_warning("UiTokens: unknown color key '%s'" % key)
	return Color.MAGENTA


## Returns true when the Palette autoload is currently in night mode (false without autoload).
static func is_night() -> bool:
	var pal: Node = _palette_node()
	if pal != null and pal.has_method("is_night"):
		return bool(pal.call("is_night"))
	return false


## Returns false when settings.reduce_motion is active.
static func motion_enabled() -> bool:
	return not AppSettings.is_reduce_motion()


## Returns true when high-contrast mode (settings.high_contrast_grid) is enabled.
static func high_contrast() -> bool:
	return AppSettings.is_high_contrast_grid()


## Scales a logical base font size by AppSettings.font_scale(), rounded to the nearest integer.
static func scaled_font_size(base: int) -> int:
	return int(roundf(float(base) * AppSettings.font_scale()))


static func _palette_node() -> Node:
	var loop: MainLoop = Engine.get_main_loop()
	if not (loop is SceneTree):
		return null
	var tree: SceneTree = loop as SceneTree
	if tree.root == null:
		return null
	return tree.root.get_node_or_null(^"Palette")
