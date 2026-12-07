class_name SplashScreen
extends Control

## Bilingual animated launch / loading screen for Uykucu Kediler (Sleepy Cats).
## Automatically selects the Turkish or English illustrated loading screen based on
## the player's saved language (or system locale), animates the cozy hand-drawn
## loading bar + yarn-rolling kitten while prebuilding the next level, then
## transitions smoothly into MainMenu.

const ArtAssetsScript = preload("res://scripts/core/art_assets.gd")
const AppSettingsScript = preload("res://scripts/core/app_settings.gd")

const NORMAL_DURATION_SEC: float = 1.55
const REDUCED_DURATION_SEC: float = 0.30
const SKIP_GUARD_SEC: float = 0.35

# Normalized loading bar box on the 768x1376 artwork (exact match to original art)
const BAR_X0: float = 0.176
const BAR_X1: float = 0.824
const BAR_Y0: float = 0.862
const BAR_Y1: float = 0.916

## Optional locale override for previews / tests ("tr" or "en").
var locale_override: String = ""
## Set false in previews/tests to keep the splash screen open without auto-routing.
var auto_advance: bool = true

var progress: float = 0.0:
	set(value):
		progress = clampf(value, 0.0, 1.0)
		if _bar_layer != null:
			_bar_layer.progress = progress
			_bar_layer.queue_redraw()

var _bg_rect: ColorRect
var _art_rect: TextureRect
var _bar_layer: _LoadingBarOverlay
var _elapsed: float = 0.0
var _duration: float = NORMAL_DURATION_SEC
var _finished: bool = false
var _reduced: bool = false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_reduced = _is_reduce_motion()
	_duration = REDUCED_DURATION_SEC if _reduced else NORMAL_DURATION_SEC

	var active_locale: String = _resolve_locale()
	if TranslationServer.get_locale() != active_locale and locale_override.is_empty():
		TranslationServer.set_locale(active_locale)

	_build_ui(active_locale)
	_warmup()
	set_process(auto_advance)


func _build_ui(active_locale: String) -> void:
	_bg_rect = ColorRect.new()
	_bg_rect.name = "CreamFill"
	_bg_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_bg_rect.color = Color("#FAF2E0")
	_bg_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_bg_rect)

	_art_rect = TextureRect.new()
	_art_rect.name = "LoadingArtwork"
	_art_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_art_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_art_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_art_rect.texture = ArtAssetsScript.loading_bg(active_locale)
	_art_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_art_rect)

	_bar_layer = _LoadingBarOverlay.new()
	_bar_layer.name = "LoadingBarOverlay"
	_bar_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_bar_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bar_layer.art_texture = _art_rect.texture
	_bar_layer.reduced = _reduced
	add_child(_bar_layer)


func _warmup() -> void:
	var gs: Node = get_node_or_null(^"/root/GameState")
	if gs != null:
		var lvl: int = int(gs.get("current_level"))
		LevelRepository.prebuild(lvl, InvisibleHelp.help_level())
	# Warm up core logo & room texture into ArtAssets cache so MainMenu opens instantaneously.
	var pal: Node = get_node_or_null(^"/root/Palette")
	var night: bool = bool(pal.call("is_night")) if (pal != null and pal.has_method("is_night")) else false
	ArtAssetsScript.logo(_resolve_locale(), night)
	if gs != null:
		ArtAssetsScript.room(Rooms.display_index(int(gs.get("current_level"))), night)


func _process(delta: float) -> void:
	if _finished or not auto_advance:
		return
	_elapsed += maxf(delta, 0.0)
	var t: float = clampf(_elapsed / maxf(_duration, 0.05), 0.0, 1.0)
	# Smooth organic ease-out with slight cozy pause at the very end.
	var eased: float = 1.0 - pow(1.0 - t, 2.2)
	progress = eased
	if _bar_layer != null:
		_bar_layer.anim_time = _elapsed
	if t >= 1.0:
		_finish()


func _gui_input(event: InputEvent) -> void:
	if _finished or not auto_advance or _elapsed < SKIP_GUARD_SEC:
		return
	var tap: bool = (event is InputEventScreenTouch and not (event as InputEventScreenTouch).pressed) \
		or (event is InputEventMouseButton and not (event as InputEventMouseButton).pressed \
			and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT)
	if tap:
		accept_event()
		progress = 1.0
		_finish()


func _finish() -> void:
	if _finished:
		return
	_finished = true
	set_process(false)
	var router: Node = get_node_or_null(^"/root/Router")
	if router != null and router.has_method("go_to"):
		router.call("go_to", "main_menu")


func _resolve_locale() -> String:
	if not locale_override.is_empty():
		return "tr" if locale_override.to_lower().begins_with("tr") else "en"
	var sm: Node = get_node_or_null(^"/root/SaveManager")
	if sm != null and sm.has_method("get_value"):
		var saved_lang: String = str(sm.call("get_value", "settings.language", ""))
		if not saved_lang.is_empty():
			return "tr" if saved_lang.to_lower().begins_with("tr") else "en"
	var ts_loc: String = TranslationServer.get_locale()
	if not ts_loc.is_empty():
		return "tr" if ts_loc.to_lower().begins_with("tr") else "en"
	return "tr" if OS.get_locale().to_lower().begins_with("tr") else "en"


func _is_reduce_motion() -> bool:
	var sm: Node = get_node_or_null(^"/root/SaveManager")
	if sm != null and sm.has_method("get_value"):
		return bool(sm.call("get_value", "settings.reduce_motion", false))
	return false


## Draws the hand-drawn capsule loading bar + sliding yarn-ball kitten aligned to the artwork rect.
class _LoadingBarOverlay extends Control:
	var art_texture: Texture2D = null
	var progress: float = 0.0
	var anim_time: float = 0.0
	var reduced: bool = false

	func _draw() -> void:
		if size.x < 16.0 or size.y < 16.0:
			return
		var img_rect: Rect2 = _fitted_art_rect()
		var bx: float = img_rect.position.x + img_rect.size.x * BAR_X0
		var bw: float = img_rect.size.x * (BAR_X1 - BAR_X0)
		var by: float = img_rect.position.y + img_rect.size.y * BAR_Y0
		var bh: float = img_rect.size.y * (BAR_Y1 - BAR_Y0)
		var bar_rect: Rect2 = Rect2(Vector2(bx, by), Vector2(bw, bh))
		var rad: int = int(roundf(bh * 0.5))

		# Outer cream rim + espresso storybook border (exact match to original loading bar).
		var outer_box: StyleBoxFlat = StyleBoxFlat.new()
		outer_box.bg_color = Color("#F8E5C5")
		outer_box.set_corner_radius_all(rad)
		outer_box.corner_detail = 12
		outer_box.anti_aliasing = true
		outer_box.set_border_width_all(4)
		outer_box.border_color = Color("#4A3B32")
		draw_style_box(outer_box, bar_rect)

		var inner_pad: float = maxf(6.0, bh * 0.13)
		var inner_r: Rect2 = bar_rect.grow(-inner_pad)
		var irad: int = int(roundf(inner_r.size.y * 0.5))
		var track_box: StyleBoxFlat = StyleBoxFlat.new()
		track_box.bg_color = Color("#FFF9EE")
		track_box.set_corner_radius_all(irad)
		track_box.corner_detail = 12
		track_box.anti_aliasing = true
		track_box.set_border_width_all(3)
		track_box.border_color = Color("#4A3B32")
		draw_style_box(track_box, inner_r)

		# Animated green fill.
		var fill_ratio: float = clampf(progress, 0.0, 1.0)
		if fill_ratio > 0.01:
			var fw: float = maxf(inner_r.size.y, inner_r.size.x * fill_ratio)
			fw = minf(fw, inner_r.size.x)
			var fill_r: Rect2 = Rect2(inner_r.position, Vector2(fw, inner_r.size.y))
			var fill_box: StyleBoxFlat = StyleBoxFlat.new()
			fill_box.bg_color = Color("#7BC47F")
			fill_box.set_corner_radius_all(irad)
			fill_box.corner_detail = 12
			fill_box.anti_aliasing = true
			fill_box.set_border_width_all(3)
			fill_box.border_color = Color("#4A3B32")
			draw_style_box(fill_box, fill_r)

		# Cute tabby kitten pushing the green yarn ball perched on top of the bar, gliding with progress!
		var ktex: Texture2D = ArtAssetsScript.loading_kitten()
		if ktex != null:
			var kh: float = img_rect.size.y * 0.068
			var ksz: Vector2 = ktex.get_size()
			var kw: float = kh * (ksz.x / maxf(ksz.y, 1.0))
			var travel_min: float = bx + bw * 0.05
			var travel_max: float = bx + bw * 0.96 - kw
			var kx: float = lerpf(travel_min, travel_max, clampf(fill_ratio * 0.92 + 0.08, 0.0, 1.0))
			var bob: float = 0.0 if reduced else -absf(sin(anim_time * 9.0)) * 4.5
			var ky: float = by - kh + 6.0 + bob
			draw_texture_rect(ktex, Rect2(Vector2(kx, ky), Vector2(kw, kh)), false, Color.WHITE)

	func _fitted_art_rect() -> Rect2:
		var aspect: float = 768.0 / 1376.0
		if art_texture != null and art_texture.get_height() > 0:
			aspect = float(art_texture.get_width()) / float(art_texture.get_height())
		var cur_aspect: float = size.x / maxf(size.y, 1.0)
		var rw: float = size.x
		var rh: float = size.y
		if cur_aspect > aspect:
			rw = size.y * aspect
		else:
			rh = size.x / aspect
		return Rect2((size - Vector2(rw, rh)) * 0.5, Vector2(rw, rh))
