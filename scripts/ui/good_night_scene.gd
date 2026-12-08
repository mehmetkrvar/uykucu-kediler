class_name GoodNightScene
extends Control

## Day 19 (design 11.6, 17.5, 19.1, EK F): the good-night scene after the third Bedtime Routine board.
## Full-rect overlay that stops input. Timeline (normal):
##   0.0-1.5 s  the screen dims to a deep warm night ("dim")
##   1.0-2.6 s  the room lamp (a drawn soft glow) goes out ("lamp_off")
##   2.0-3.6 s  stars and a small moon appear ("stars")
##   2.8-5.8 s  Pamuk yawns, then curls up on a cushion ("pamuk")
##   6.2 s ...  breathing: a soft circle grows for 4 s ("breathe_in") and shrinks for 6 s ("breathe_out"), 3 times
##   then       tr(ROUTINE_GOOD_NIGHT) as a calm large line for 3 s ("good_night"), then `finished` ("done").
## A small Skip button (min height 96) is always visible until the good-night line; Skip and Android back jump to
## the good-night line. reduce_motion: short plain fade, no lamp animation, no yawn, static stars, no growing circle
## (the breathing text alternates only). Very quiet: one soft cat_sleep at the start (safe without Audio).
## Drawn in code with Palette night colours only; the art contains no text.

signal finished

const PaletteScript = preload("res://scripts/autoload/palette.gd")
const THEME_PATH: String = "res://ui/theme/main_theme.tres"

const BREATHE_IN_SEC: float = 4.0
const BREATHE_OUT_SEC: float = 6.0
const BREATH_CYCLE_SEC: float = BREATHE_IN_SEC + BREATHE_OUT_SEC
const BREATH_CYCLES: int = 3
const GOOD_NIGHT_SEC: float = 3.0
const GOOD_NIGHT_FADE_SEC: float = 0.8
const BREATH_FADE_SEC: float = 0.6
const SKIP_FADE_SEC: float = 0.5

const DIM_END_SEC: float = 1.5
const LAMP_OFF_START_SEC: float = 1.0
const LAMP_OFF_END_SEC: float = 2.6
const STARS_START_SEC: float = 2.0
const STARS_END_SEC: float = 3.6
const STAR_FADE_SEC: float = 0.8
const PAMUK_IN_START_SEC: float = 0.3
const PAMUK_IN_END_SEC: float = 1.3
const YAWN_START_SEC: float = 2.8
const YAWN_END_SEC: float = 4.4
const CURL_START_SEC: float = 4.4
const CURL_END_SEC: float = 5.8
const INTRO_SEC: float = 6.2
const REDUCED_FADE_SEC: float = 0.4
const REDUCED_INTRO_SEC: float = 1.0

const DIM_ALPHA: float = 0.94
const STAR_COUNT: int = 22
const BREATHE_FONT_SIZE: int = 36
const GOOD_NIGHT_FONT_SIZE: int = 46
const SKIP_FONT_SIZE: int = 28
const SKIP_HEIGHT: float = 96.0
const SKIP_MIN_WIDTH: float = 200.0
const SKIP_BOTTOM_GAP: float = 32.0
const SIDE_MARGIN: float = 48.0
const STEP_SEC: float = 0.05

## Room of the finished routine (tints Pamuk's cushion).
var room_index: int = 0
## Speed of the timeline (tests may fast forward).
var time_scale: float = 1.0

var breathe_label: Label = null
var good_night_label: Label = null
var skip_button: Button = null

var _art: _Art = null
var _open: bool = false
var _reduce: bool = false
var _elapsed: float = 0.0
var _skipped: bool = false
var _gn_start: float = 0.0
var _finished_emitted: bool = false
var _finish_count: int = 0
var _stars: Array[Vector4] = []   # x, y (0..1 of the sky), radius, twinkle phase


func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	set_process(false)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if theme == null and ResourceLoader.exists(THEME_PATH):
		theme = load(THEME_PATH) as Theme
	_ensure_ui()
	set_process(_open and not _finished_emitted)


func _exit_tree() -> void:
	set_process(false)


# --- Public API ---------------------------------------------------------------------------------

func open(index: int) -> void:
	room_index = index
	_ensure_ui()
	_reduce = _reduce_motion()
	_elapsed = 0.0
	_skipped = false
	_finished_emitted = false
	_finish_count = 0
	_gn_start = _intro_sec() + BREATH_CYCLE_SEC * float(BREATH_CYCLES)
	_build_stars()
	_open = true
	visible = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	_refresh_texts()
	_apply_palette()
	_layout()
	_update_visuals()
	set_process(is_inside_tree())
	_play_sfx(&"cat_sleep")


func close() -> void:
	_open = false
	visible = false
	set_process(false)


func is_open() -> bool:
	return _open


## "closed", "dim", "lamp_off", "stars", "pamuk", "breathe_in", "breathe_out", "good_night" or "done".
func phase_name() -> String:
	if not _open:
		return "closed"
	if _finished_emitted:
		return "done"
	if _elapsed >= _gn_start:
		return "good_night"
	var intro: float = _intro_sec()
	if _elapsed >= intro:
		var t: float = fmod(_elapsed - intro, BREATH_CYCLE_SEC)
		return "breathe_in" if t < BREATHE_IN_SEC else "breathe_out"
	if _reduce or _elapsed < LAMP_OFF_START_SEC:
		return "dim"
	if _elapsed < STARS_START_SEC:
		return "lamp_off"
	if _elapsed < YAWN_START_SEC:
		return "stars"
	return "pamuk"


## Breath number 0..2 while breathing (3 when the breathing is over or skipped, -1 before it).
func breath_cycle() -> int:
	var intro: float = _intro_sec()
	if not _open or _elapsed < intro:
		return -1
	if _elapsed >= _gn_start:
		return BREATH_CYCLES
	return mini(int((_elapsed - intro) / BREATH_CYCLE_SEC), BREATH_CYCLES - 1)


func elapsed() -> float:
	return _elapsed


func is_finished() -> bool:
	return _finished_emitted


## How many times `finished` was emitted since the last open() (tests: always 0 or 1).
func finish_count() -> int:
	return _finish_count


func is_skipped() -> bool:
	return _skipped


func is_reduced_motion() -> bool:
	return _reduce


## Total length of the scene from open() without Skip.
func total_sec() -> float:
	return _intro_sec() + BREATH_CYCLE_SEC * float(BREATH_CYCLES) + GOOD_NIGHT_SEC


## Jumps to the good-night line (Skip button, Android back). Nothing happens once it is showing.
func skip() -> void:
	if not _open or _finished_emitted or _elapsed >= _gn_start:
		return
	_skipped = true
	_gn_start = _elapsed
	_update_visuals()


## Moves the timeline forward by `seconds` in small steps (tests).
func advance(seconds: float) -> void:
	var left: float = maxf(seconds, 0.0)
	while left > 0.0 and _open and not _finished_emitted:
		var dt: float = minf(STEP_SEC, left)
		_step(dt)
		left -= dt


# --- Values for tests and drawing ------------------------------------------------------------------

func dim_alpha() -> float:
	if _skipped:
		return DIM_ALPHA
	var fade: float = REDUCED_FADE_SEC if _reduce else DIM_END_SEC
	var t: float = clampf(_elapsed / fade, 0.0, 1.0)
	return DIM_ALPHA * _smooth(t)


## 1 = the lamp glows, 0 = the lamp is out. reduce_motion: out from the start.
func lamp_alpha() -> float:
	if _reduce or _skipped:
		return 0.0
	if _elapsed < LAMP_OFF_START_SEC:
		return _smooth(clampf(_elapsed / 0.8, 0.0, 1.0))
	var t: float = clampf((_elapsed - LAMP_OFF_START_SEC) / (LAMP_OFF_END_SEC - LAMP_OFF_START_SEC), 0.0, 1.0)
	return 1.0 - _smooth(t)


## Breathing circle size 0 (small) .. 1 (full) at the current time.
func breath_amount() -> float:
	return _breath_k(minf(_elapsed, _gn_start))


## Visibility of the breathing circle (always 0 with reduce_motion).
func circle_alpha() -> float:
	if _reduce or _skipped:
		return 0.0
	var intro: float = _intro_sec()
	if _elapsed < intro:
		return 0.0
	var a: float = clampf((_elapsed - intro) / BREATH_FADE_SEC, 0.0, 1.0)
	if _elapsed >= _gn_start:
		a *= 1.0 - clampf((_elapsed - _gn_start) / BREATH_FADE_SEC, 0.0, 1.0)
	return a


func good_night_alpha() -> float:
	if not _open or _elapsed < _gn_start:
		return 0.0
	if _reduce:
		return 1.0
	return _smooth(clampf((_elapsed - _gn_start) / GOOD_NIGHT_FADE_SEC, 0.0, 1.0))


# --- Timeline -------------------------------------------------------------------------------------

func _process(delta: float) -> void:
	if not _open or _finished_emitted:
		set_process(false)
		return
	_step(maxf(delta, 0.0) * maxf(time_scale, 0.0))


func _step(dt: float) -> void:
	if not _open or _finished_emitted:
		return
	_elapsed += dt
	if _elapsed >= _gn_start + GOOD_NIGHT_SEC:
		_elapsed = _gn_start + GOOD_NIGHT_SEC
		_finished_emitted = true
		_finish_count += 1
		set_process(false)
		_update_visuals()
		finished.emit()
		return
	_update_visuals()


func _intro_sec() -> float:
	return REDUCED_INTRO_SEC if _reduce else INTRO_SEC


func _breath_k(t: float) -> float:
	var intro: float = _intro_sec()
	if t < intro:
		return 0.0
	var c: float = fmod(t - intro, BREATH_CYCLE_SEC)
	if t - intro >= BREATH_CYCLE_SEC * float(BREATH_CYCLES):
		return 0.0
	if c < BREATHE_IN_SEC:
		return _smooth(c / BREATHE_IN_SEC)
	return 1.0 - _smooth((c - BREATHE_IN_SEC) / BREATHE_OUT_SEC)


func _yawn() -> float:
	if _reduce or _skipped:
		return 0.0
	if _elapsed < YAWN_START_SEC or _elapsed >= YAWN_END_SEC:
		return 0.0
	return sin((_elapsed - YAWN_START_SEC) / (YAWN_END_SEC - YAWN_START_SEC) * PI)


func _curl() -> float:
	if _reduce or _skipped:
		return 1.0
	return _smooth(clampf((_elapsed - CURL_START_SEC) / (CURL_END_SEC - CURL_START_SEC), 0.0, 1.0))


func _pamuk_alpha() -> float:
	if _skipped:
		return 1.0
	if _reduce:
		return clampf(_elapsed / REDUCED_FADE_SEC, 0.0, 1.0)
	return _smooth(clampf((_elapsed - PAMUK_IN_START_SEC) / (PAMUK_IN_END_SEC - PAMUK_IN_START_SEC), 0.0, 1.0))


func _star_alpha(i: int) -> float:
	if _skipped:
		return 1.0
	if _reduce:
		return clampf(_elapsed / REDUCED_FADE_SEC, 0.0, 1.0)
	var count: int = maxi(_stars.size() - 1, 1)
	var appear: float = lerpf(STARS_START_SEC, STARS_END_SEC - STAR_FADE_SEC, float(i) / float(count))
	return _smooth(clampf((_elapsed - appear) / STAR_FADE_SEC, 0.0, 1.0))


func _update_visuals() -> void:
	if breathe_label == null:
		return
	var phase: String = phase_name()
	# Breathing text: soft fades at the start / end of each half; reduce_motion simply alternates.
	var text_a: float = 0.0
	if phase == "breathe_in" or phase == "breathe_out":
		var t: float = fmod(_elapsed - _intro_sec(), BREATH_CYCLE_SEC)
		var half_t: float = t if phase == "breathe_in" else t - BREATHE_IN_SEC
		var half_len: float = BREATHE_IN_SEC if phase == "breathe_in" else BREATHE_OUT_SEC
		breathe_label.text = tr("ROUTINE_BREATHE_IN" if phase == "breathe_in" else "ROUTINE_BREATHE_OUT")
		if _reduce:
			text_a = 1.0
		else:
			text_a = minf(clampf(half_t / 0.5, 0.0, 1.0), clampf((half_len - half_t) / 0.5, 0.0, 1.0))
			text_a = maxf(text_a, 0.25)
	breathe_label.visible = text_a > 0.0
	breathe_label.modulate.a = text_a

	var gn_a: float = good_night_alpha()
	good_night_label.visible = gn_a > 0.0
	good_night_label.modulate.a = gn_a

	var skip_a: float = 1.0
	if _open and _elapsed >= _gn_start:
		skip_a = 0.0 if _reduce else 1.0 - clampf((_elapsed - _gn_start) / SKIP_FADE_SEC, 0.0, 1.0)
	skip_button.disabled = not _open or _elapsed >= _gn_start
	skip_button.visible = skip_a > 0.0
	skip_button.modulate.a = skip_a
	skip_button.mouse_filter = Control.MOUSE_FILTER_IGNORE if skip_button.disabled else Control.MOUSE_FILTER_STOP

	if _art != null:
		_art.dim = dim_alpha()
		_art.lamp = lamp_alpha()
		_art.yawn = _yawn()
		_art.curl = _curl()
		_art.pamuk_alpha = _pamuk_alpha()
		_art.circle_alpha = circle_alpha()
		_art.circle_k = breath_amount()
		_art.gn_alpha = gn_a
		_art.time = _elapsed
		_art.animate = not _reduce
		var alphas: PackedFloat32Array = PackedFloat32Array()
		alphas.resize(_stars.size())
		for i: int in range(_stars.size()):
			alphas[i] = _star_alpha(i)
		_art.stars = _stars
		_art.star_alphas = alphas
		_art.queue_redraw()


static func _smooth(t: float) -> float:
	var x: float = clampf(t, 0.0, 1.0)
	return x * x * (3.0 - 2.0 * x)


# --- UI -------------------------------------------------------------------------------------------

func _ensure_ui() -> void:
	if _art != null:
		return
	_art = _Art.new()
	_art.name = "Art"
	_art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_art.load_art()
	add_child(_art)

	breathe_label = Label.new()
	breathe_label.name = "BreatheLabel"
	breathe_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	breathe_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	breathe_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	breathe_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	breathe_label.add_theme_font_size_override("font_size", BREATHE_FONT_SIZE)
	breathe_label.add_theme_constant_override("outline_size", 4)
	breathe_label.visible = false
	add_child(breathe_label)

	good_night_label = Label.new()
	good_night_label.name = "GoodNightLabel"
	good_night_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	good_night_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	good_night_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	good_night_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	good_night_label.add_theme_font_size_override("font_size", GOOD_NIGHT_FONT_SIZE)
	good_night_label.add_theme_constant_override("outline_size", 5)
	good_night_label.visible = false
	add_child(good_night_label)

	skip_button = Button.new()
	skip_button.name = "SkipButton"
	skip_button.custom_minimum_size = Vector2(SKIP_MIN_WIDTH, SKIP_HEIGHT)
	skip_button.add_theme_font_size_override("font_size", SKIP_FONT_SIZE)
	skip_button.focus_mode = Control.FOCUS_NONE
	skip_button.pressed.connect(_on_skip_pressed)
	add_child(skip_button)


func _refresh_texts() -> void:
	if skip_button == null:
		return
	skip_button.text = tr("ROUTINE_SKIP")
	good_night_label.text = tr("ROUTINE_GOOD_NIGHT")
	var phase: String = phase_name()
	breathe_label.text = tr("ROUTINE_BREATHE_OUT" if phase == "breathe_out" else "ROUTINE_BREATHE_IN")
	_layout()


func _apply_palette() -> void:
	if skip_button == null:
		return
	# The scene is always a deep warm night, whatever the theme setting is.
	var text_col: Color = PaletteScript.NIGHT["text"]
	var grid_col: Color = PaletteScript.NIGHT["grid"]
	var lamp_col: Color = PaletteScript.NIGHT["lamp"]
	var outline_scrim: Color = Color(0.08, 0.06, 0.16, 0.72)
	breathe_label.add_theme_color_override("font_color", text_col)
	breathe_label.add_theme_color_override("font_outline_color", outline_scrim)
	good_night_label.add_theme_color_override("font_color", text_col.lerp(lamp_col, 0.18))
	good_night_label.add_theme_color_override("font_outline_color", outline_scrim)

	var soft: Color = Color(text_col.r, text_col.g, text_col.b, 0.82)
	var normal_box: StyleBoxFlat = _make_box(Color(grid_col.r, grid_col.g, grid_col.b, 0.62),
		Color(text_col.r, text_col.g, text_col.b, 0.22))
	var pressed_box: StyleBoxFlat = _make_box(Color(grid_col.r, grid_col.g, grid_col.b, 0.85),
		Color(text_col.r, text_col.g, text_col.b, 0.30))
	skip_button.add_theme_stylebox_override("normal", normal_box)
	skip_button.add_theme_stylebox_override("hover", normal_box)
	skip_button.add_theme_stylebox_override("pressed", pressed_box)
	skip_button.add_theme_stylebox_override("hover_pressed", pressed_box)
	skip_button.add_theme_stylebox_override("disabled", normal_box)
	skip_button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	for key: String in ["font_color", "font_hover_color", "font_focus_color", "font_disabled_color"]:
		skip_button.add_theme_color_override(key, soft)
	skip_button.add_theme_color_override("font_pressed_color", text_col)
	skip_button.add_theme_color_override("font_hover_pressed_color", text_col)
	if _art != null:
		_art.cushion = _blanket_color(room_index)
		_art.queue_redraw()


func _make_box(fill: Color, border: Color) -> StyleBoxFlat:
	var box: StyleBoxFlat = StyleBoxFlat.new()
	box.bg_color = fill
	box.set_corner_radius_all(28)
	box.corner_detail = 12
	box.anti_aliasing = true
	box.set_border_width_all(2)
	box.border_color = border
	box.content_margin_left = 32.0
	box.content_margin_right = 32.0
	box.content_margin_top = 16.0
	box.content_margin_bottom = 16.0
	return box


func _layout() -> void:
	if skip_button == null:
		return
	var avail: Vector2 = size if (size.x > 0.0 and size.y > 0.0) else Vector2(720.0, 1280.0)
	var has_bg: bool = _art != null and _art.bg_tex != null
	var geo: Dictionary = _Art.geometry(avail, has_bg)
	var circle_c: Vector2 = geo["circle_c"] as Vector2
	var text_w: float = maxf(avail.x - SIDE_MARGIN * 2.0, 120.0)
	breathe_label.size = Vector2(text_w, 160.0)
	breathe_label.position = Vector2((avail.x - text_w) * 0.5, circle_c.y - 80.0)
	good_night_label.size = Vector2(text_w, 220.0)
	good_night_label.position = Vector2((avail.x - text_w) * 0.5, circle_c.y - 110.0)
	skip_button.reset_size()
	var bsize: Vector2 = skip_button.get_combined_minimum_size()
	bsize.x = maxf(bsize.x, SKIP_MIN_WIDTH)
	bsize.y = maxf(bsize.y, SKIP_HEIGHT)
	skip_button.size = bsize
	skip_button.position = Vector2((avail.x - bsize.x) * 0.5, avail.y - _safe_bottom() - SKIP_BOTTOM_GAP - bsize.y)


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED and skip_button != null:
		_layout()
	elif what == NOTIFICATION_TRANSLATION_CHANGED and skip_button != null:
		_refresh_texts()
	elif what == NOTIFICATION_WM_GO_BACK_REQUEST and _open:
		skip()


func _unhandled_input(event: InputEvent) -> void:
	if not _open or not visible:
		return
	if event.is_action_pressed("ui_cancel"):
		var vp: Viewport = get_viewport()
		if vp != null:
			vp.set_input_as_handled()
		skip()


func _gui_input(_event: InputEvent) -> void:
	if _open:
		accept_event()   # nothing under the night reaches the board


func _on_skip_pressed() -> void:
	skip()


func _build_stars() -> void:
	_stars.clear()
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 19019 + posmod(room_index, 97)
	var cols: int = 6
	var rows: int = 4
	var slots: Array[int] = []
	for i: int in range(cols * rows):
		slots.append(i)
	for i: int in range(slots.size() - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var tmp: int = slots[i]
		slots[i] = slots[j]
		slots[j] = tmp
	for k: int in range(STAR_COUNT):
		var slot: int = slots[k]
		var x: float = (float(slot % cols) + 0.5 + rng.randf_range(-0.32, 0.32)) / float(cols)
		var y: float = (float(floori(float(slot) / float(cols))) + 0.5 + rng.randf_range(-0.32, 0.32)) / float(rows)
		var r: float = rng.randf_range(5.5, 8.5) if k % 5 == 0 else rng.randf_range(2.6, 4.6)
		_stars.append(Vector4(x, y, r, rng.randf_range(0.0, TAU)))


# --- Helpers --------------------------------------------------------------------------------------

func _safe_bottom() -> float:
	var vp: Viewport = get_viewport() if is_inside_tree() else null
	if vp == null or DisplayServer.get_name() == "headless":
		return 24.0
	var safe: Rect2i = DisplayServer.get_display_safe_area()
	var screen: Vector2i = DisplayServer.screen_get_size()
	if screen.y <= 0 or size.y <= 0.0:
		return 24.0
	var inset: float = float(screen.y - safe.end.y) * size.y / float(screen.y)
	return maxf(inset, 0.0) + 24.0


func _reduce_motion() -> bool:
	var sm: Node = get_node_or_null(^"/root/SaveManager") if is_inside_tree() else null
	if sm != null and sm.has_method("get_value"):
		return bool(sm.call("get_value", "settings.reduce_motion", false))
	return false


func _play_sfx(id: StringName) -> void:
	if not is_inside_tree():
		return
	var audio: Node = get_node_or_null(^"/root/Audio")
	if audio != null and audio.has_method("play_sfx"):
		audio.call("play_sfx", id)


func _blanket_color(index: int) -> Color:
	var palette_node: Node = get_node_or_null(^"/root/Palette") if is_inside_tree() else null
	if palette_node != null and palette_node.has_method("blanket_color"):
		var v: Variant = palette_node.call("blanket_color", index)
		if v is Color:
			return v as Color
	return PaletteScript.BLANKETS[posmod(index, PaletteScript.BLANKETS.size())]


## Everything drawn: dim, the room lamp and its glow, moon and stars, Pamuk on a cushion, the breathing
## circle and a few drawn (not text) z marks. Night palette constants only.
class _Art:
	extends Control

	var dim: float = 0.0
	var lamp: float = 0.0
	var yawn: float = 0.0
	var curl: float = 0.0
	var pamuk_alpha: float = 0.0
	var circle_alpha: float = 0.0
	var circle_k: float = 0.0
	var gn_alpha: float = 0.0
	var time: float = 0.0
	var animate: bool = true
	var cushion: Color = Color("#CDB4F6")
	var stars: Array[Vector4] = []
	var star_alphas: PackedFloat32Array = PackedFloat32Array()

	var bg_tex: Texture2D = null
	var star_tex_1: Texture2D = null
	var star_tex_2: Texture2D = null
	var sparkle_tex: Texture2D = null
	var zzz_tex_1: Texture2D = null
	var zzz_tex_2: Texture2D = null
	var lamp_halo_tex: Texture2D = null

	func load_art() -> void:
		bg_tex = ArtAssets.good_night_bg()
		star_tex_1 = ArtAssets.vfx("star_glow_1")
		star_tex_2 = ArtAssets.vfx("star_glow_2")
		sparkle_tex = ArtAssets.vfx("sparkle")
		zzz_tex_1 = ArtAssets.vfx("zzz_1")
		zzz_tex_2 = ArtAssets.vfx("zzz_2")
		lamp_halo_tex = ArtAssets.vfx("lamp_halo")

	## Shared layout so the labels line up with the drawing.
	static func geometry(avail: Vector2, has_bg: bool = false) -> Dictionary:
		var w: float = avail.x
		var h: float = avail.y
		var s: float = clampf(minf(w * 0.32, h * 0.19), 110.0, 240.0)
		if has_bg:
			var r_bg_max: float = clampf(minf(w * 0.28, h * 0.16), 84.0, 200.0)
			return {
				"sky": Rect2(Vector2(w * 0.08, h * 0.09), Vector2(w * 0.84, h * 0.44)),
				"lamp_x": w * 0.13,
				"shade_y": h * 0.44,
				"pamuk_ground": Vector2(w * 0.5, h * 0.80),
				"pamuk_size": s,
				"circle_c": Vector2(w * 0.5, h * 0.35),
				"r_max": r_bg_max,
				"r_min": r_bg_max * 0.48,
			}
		var r_max: float = clampf(minf(w * 0.24, h * 0.13), 70.0, 180.0)
		return {
			"sky": Rect2(Vector2(w * 0.06, h * 0.05), Vector2(w * 0.88, h * 0.30)),
			"lamp_x": w * 0.78,
			"shade_y": h * 0.15,
			"pamuk_ground": Vector2(w * 0.5, h * 0.50),
			"pamuk_size": s,
			"circle_c": Vector2(w * 0.5, h * 0.70),
			"r_max": r_max,
			"r_min": r_max * 0.45,
		}

	func _draw() -> void:
		if size.x < 10.0 or size.y < 10.0:
			return
		var has_bg: bool = bg_tex != null
		var geo: Dictionary = geometry(size, has_bg)
		var night_bg: Color = PaletteScript.NIGHT["bg"]
		var lamp_col: Color = PaletteScript.NIGHT["lamp"]
		var deep: Color = night_bg.darkened(0.42).lerp(lamp_col, 0.035)
		var view: float = clampf(dim / DIM_ALPHA, 0.0, 1.0)   # the night layer's own art fades in with the dim
		if dim > 0.002:
			draw_rect(Rect2(Vector2.ZERO, size), Color(deep.r, deep.g, deep.b, dim), true)
			if has_bg:
				var bg_lit: float = lerpf(0.76, 0.96, lamp)
				ArtAssets.draw_cover(self, bg_tex, Rect2(Vector2.ZERO, size), Color(bg_lit, bg_lit, bg_lit, dim))
				var hush_a: float = (1.0 - lamp) * 0.16 * view
				if hush_a > 0.004:
					draw_rect(Rect2(Vector2.ZERO, size), Color(deep.r, deep.g, deep.b, hush_a), true)
		if has_bg:
			_draw_painted_lamp(geo, lamp_col)
			_draw_painted_stars(geo, view, lamp_col)
			_draw_painted_zzz(geo, view, lamp_col)
			_draw_breath(geo, lamp_col, deep, true)
		else:
			_draw_sky(geo, view, lamp_col)
			_draw_lamp(geo, view, lamp_col)
			_draw_pamuk(geo, lamp_col)
			_draw_breath(geo, lamp_col, deep, false)

	func _draw_painted_lamp(geo: Dictionary, lamp_col: Color) -> void:
		if lamp <= 0.004:
			return
		var glow_c: Vector2 = Vector2(geo["lamp_x"] as float, geo["shade_y"] as float)
		var base_r: float = clampf(size.x * 0.28, 120.0, 240.0) * lerpf(0.72, 1.0, lamp)
		if lamp_halo_tex != null:
			var r_rect: Rect2 = Rect2(glow_c - Vector2(base_r, base_r), Vector2(base_r * 2.0, base_r * 2.0))
			ArtAssets.draw_contain(self, lamp_halo_tex, r_rect, Color(1.0, 0.95, 0.82, 0.42 * lamp))
		else:
			draw_circle(glow_c, base_r * 0.65, Color(lamp_col.r, lamp_col.g, lamp_col.b, 0.16 * lamp))

	func _draw_painted_stars(geo: Dictionary, view: float, lamp_col: Color) -> void:
		if view <= 0.01:
			return
		var sky: Rect2 = geo["sky"] as Rect2
		var count: int = mini(stars.size(), 14)
		for i: int in range(count):
			var a: float = star_alphas[i] if i < star_alphas.size() else 0.0
			if a <= 0.01:
				continue
			var st: Vector4 = stars[i]
			var p: Vector2 = sky.position + Vector2(st.x * sky.size.x, st.y * sky.size.y)
			var tw: float = (0.60 + 0.40 * sin(time * 1.05 + st.w)) if animate else 0.85
			var alpha: float = a * tw * 0.88 * view
			var st_tex: Texture2D = _pick_star_tex(i)
			if st_tex != null:
				var px: float = st.z * 3.8 * (0.90 + 0.14 * tw if animate else 1.0)
				var dst: Rect2 = Rect2(p - Vector2(px, px) * 0.5, Vector2(px, px))
				ArtAssets.draw_contain(self, st_tex, dst, Color(1.0, 0.97, 0.88, alpha))
			else:
				_draw_four_point(p, st.z, st.z * 0.3, Color(lamp_col.r, lamp_col.g, lamp_col.b, alpha))

	func _pick_star_tex(idx: int) -> Texture2D:
		var slot: int = idx % 3
		if slot == 0 and star_tex_1 != null:
			return star_tex_1
		if slot == 1 and sparkle_tex != null:
			return sparkle_tex
		if slot == 2 and star_tex_2 != null:
			return star_tex_2
		if star_tex_1 != null:
			return star_tex_1
		if sparkle_tex != null:
			return sparkle_tex
		return star_tex_2

	func _draw_painted_zzz(geo: Dictionary, view: float, lamp_col: Color) -> void:
		var a: float = pamuk_alpha * view
		if a <= 0.005:
			return
		var g: Vector2 = geo["pamuk_ground"] as Vector2
		var s: float = geo["pamuk_size"] as float
		if animate and curl > 0.35:
			var pulse: float = 0.5 + 0.5 * sin(time * 1.2)
			draw_circle(g + Vector2(0.0, -s * 0.06), s * (0.72 + 0.06 * pulse),
				Color(lamp_col.r, lamp_col.g, lamp_col.b, 0.045 * a * curl))
		if curl <= 0.25:
			return
		var za: float = clampf((curl - 0.25) / 0.45, 0.0, 1.0) * a
		var origin: Vector2 = g + Vector2(s * 0.06, -s * 0.46)
		var ivory: Color = PaletteScript.NIGHT["text"]
		for k: int in range(3):
			var t: float = fmod(time * 0.20 + float(k) / 3.0, 1.0) if animate else float(k) / 3.0 + 0.18
			var zp: Vector2 = origin + Vector2(s * 0.16 * t + sin(t * TAU) * s * 0.04, -s * 0.52 * t)
			var fade: float = sin(t * PI)
			var z_tex: Texture2D = zzz_tex_1 if (k % 2 == 0 and zzz_tex_1 != null) else (zzz_tex_2 if zzz_tex_2 != null else zzz_tex_1)
			if z_tex != null:
				var zw: float = s * lerpf(0.22, 0.38, t)
				var zh: float = zw * 0.68
				var z_rect: Rect2 = Rect2(zp - Vector2(zw, zh) * 0.5, Vector2(zw, zh))
				ArtAssets.draw_contain(self, z_tex, z_rect, Color(1.0, 0.96, 0.86, 0.72 * za * fade))
			else:
				var zs: float = s * lerpf(0.05, 0.09, t)
				_draw_z(zp, zs, Color(ivory.r, ivory.g, ivory.b, 0.55 * za * fade), 2.5)

	func _draw_sky(geo: Dictionary, view: float, lamp_col: Color) -> void:
		var sky: Rect2 = geo["sky"] as Rect2
		var ivory: Color = PaletteScript.NIGHT["text"]
		var sky_tint: Color = lamp_col.lerp(PaletteScript.BLANKETS[3], 0.25)
		var palette: Array[Color] = [lamp_col, ivory, sky_tint]
		for i: int in range(stars.size()):
			var a: float = star_alphas[i] if i < star_alphas.size() else 0.0
			if a <= 0.01:
				continue
			var st: Vector4 = stars[i]
			var p: Vector2 = sky.position + Vector2(st.x * sky.size.x, st.y * sky.size.y)
			var tw: float = 1.0
			if animate:
				tw = 0.72 + 0.28 * sin(time * 0.9 + st.w)   # slow, calm twinkle
			var col: Color = palette[i % palette.size()]
			var alpha: float = a * tw * 0.9 * view
			draw_circle(p, st.z * 1.9, Color(lamp_col.r, lamp_col.g, lamp_col.b, alpha * 0.12))
			if st.z > 5.0:
				_draw_four_point(p, st.z, st.z * 0.3, Color(col.r, col.g, col.b, alpha))
			else:
				draw_circle(p, st.z * 0.6, Color(col.r, col.g, col.b, alpha))
		# A small crescent moon in the top-left, with the first stars.
		var moon_a: float = (star_alphas[0] if star_alphas.size() > 0 else 0.0) * view
		if moon_a > 0.01:
			var mc: Vector2 = sky.position + Vector2(sky.size.x * 0.10, sky.size.y * 0.22)
			var mr: float = clampf(sky.size.x * 0.05, 18.0, 40.0)
			draw_circle(mc, mr * 1.9, Color(lamp_col.r, lamp_col.g, lamp_col.b, 0.07 * moon_a))
			var night_bg: Color = PaletteScript.NIGHT["bg"]
			var deep: Color = night_bg.darkened(0.42).lerp(lamp_col, 0.035)
			draw_circle(mc, mr, Color(lamp_col.r, lamp_col.g, lamp_col.b, 0.9 * moon_a))
			draw_circle(mc + Vector2(mr * 0.45, -mr * 0.3), mr * 0.88, Color(deep.r, deep.g, deep.b, moon_a))

	func _draw_lamp(geo: Dictionary, view: float, lamp_col: Color) -> void:
		var x: float = geo["lamp_x"] as float
		var shade_y: float = geo["shade_y"] as float
		var unit: float = clampf(size.x * 0.06, 28.0, 60.0)
		var grid: Color = PaletteScript.NIGHT["grid"]
		var ink: Color = grid.lightened(0.18)
		# Soft glow first (behind the shade), switched off over time.
		if lamp > 0.004:
			var glow_c: Vector2 = Vector2(x, shade_y + unit * 0.7)
			var base_r: float = clampf(size.x * 0.34, 140.0, 300.0)
			var radii: Array[float] = [1.0, 0.78, 0.58, 0.40, 0.24]
			var alphas: Array[float] = [0.05, 0.07, 0.09, 0.11, 0.14]
			for i: int in range(radii.size()):
				draw_circle(glow_c, base_r * radii[i] * lerpf(0.7, 1.0, lamp),
					Color(lamp_col.r, lamp_col.g, lamp_col.b, alphas[i] * lamp))
		if view <= 0.01:
			return
		# Pendant lamp: cord from the top, a rounded dome shade, the bulb glows while the lamp is on.
		var cord: Color = Color(ink.r, ink.g, ink.b, 0.8 * view)
		draw_line(Vector2(x, 0.0), Vector2(x, shade_y - unit * 0.5), cord, 3.0, true)
		var shade: PackedVector2Array = PackedVector2Array()
		var segs: int = 14
		for i: int in range(segs + 1):
			var ang: float = PI + PI * float(i) / float(segs)
			shade.append(Vector2(x + cos(ang) * unit, shade_y + unit * 0.55 + sin(ang) * unit * 1.05))
		var shade_col: Color = grid.lerp(lamp_col, 0.35 * lamp)
		draw_colored_polygon(shade, Color(shade_col.r, shade_col.g, shade_col.b, view))
		var rim: PackedVector2Array = shade.duplicate()
		rim.append(shade[0])
		draw_polyline(rim, Color(ink.r, ink.g, ink.b, 0.9 * view), 2.5, true)
		var bulb_col: Color = grid.lightened(0.08).lerp(lamp_col, lamp)
		draw_circle(Vector2(x, shade_y + unit * 0.62), unit * 0.22, Color(bulb_col.r, bulb_col.g, bulb_col.b, view))

	func _draw_breath(geo: Dictionary, lamp_col: Color, deep: Color, has_bg: bool) -> void:
		var c: Vector2 = geo["circle_c"] as Vector2
		var r_max: float = geo["r_max"] as float
		if has_bg and gn_alpha > 0.005:
			draw_circle(c, r_max * 0.96, Color(deep.r, deep.g, deep.b, 0.44 * gn_alpha))
		if circle_alpha <= 0.005:
			return
		var r_min: float = geo["r_min"] as float
		var r: float = lerpf(r_min, r_max, circle_k)
		var a: float = circle_alpha
		var ivory: Color = PaletteScript.NIGHT["text"]
		if has_bg:
			draw_circle(c, r * 0.92, Color(deep.r, deep.g, deep.b, 0.34 * a))
			if lamp_halo_tex != null:
				var hr: float = r * 1.38
				ArtAssets.draw_contain(
					self,
					lamp_halo_tex,
					Rect2(c - Vector2(hr, hr), Vector2(hr * 2.0, hr * 2.0)),
					Color(1.0, 0.95, 0.84, 0.32 * a)
				)
		draw_arc(c, r_max, 0.0, TAU, 72, Color(ivory.r, ivory.g, ivory.b, 0.14 * a), 2.0, true)
		draw_circle(c, r * 1.12, Color(lamp_col.r, lamp_col.g, lamp_col.b, 0.06 * a))
		draw_circle(c, r, Color(lamp_col.r, lamp_col.g, lamp_col.b, 0.14 * a))
		draw_circle(c, r * 0.72, Color(lamp_col.r, lamp_col.g, lamp_col.b, 0.08 * a))
		draw_arc(c, r, 0.0, TAU, 72, Color(lamp_col.r, lamp_col.g, lamp_col.b, 0.48 * a), 3.0, true)

	# --- Pamuk ---------------------------------------------------------------------------------

	func _draw_pamuk(geo: Dictionary, lamp_col: Color) -> void:
		var a: float = pamuk_alpha
		if a <= 0.005:
			return
		var g: Vector2 = geo["pamuk_ground"] as Vector2
		var s: float = geo["pamuk_size"] as float
		var c: float = curl
		var y: float = yawn
		var night_bg: Color = PaletteScript.NIGHT["bg"]
		var outline: Color = PaletteScript.DAY["text"]
		var fur_lit: Color = (PaletteScript.DAY["bg"] as Color).lightened(0.76).lerp(lamp_col, 0.14)
		var fur_base: Color = fur_lit.lerp(night_bg, 0.30 * (1.0 - lamp))   # the lamp going out dims Pamuk a little
		var fur: Color = Color(fur_base.r, fur_base.g, fur_base.b, a)
		var shade_base: Color = fur_base.darkened(0.08)
		var shade: Color = Color(shade_base.r, shade_base.g, shade_base.b, a)
		var out: Color = Color(outline.r, outline.g, outline.b, a)
		var lw: float = clampf(s * 0.026, 2.0, 4.0)

		# Cushion (the room's blanket colour, dimmed for the night).
		var cush: Color = cushion.lerp(night_bg, 0.45)
		var cush_pts: PackedVector2Array = _ellipse(g + Vector2(0.0, -s * 0.02), s * 0.70, s * 0.15, 32)
		draw_colored_polygon(cush_pts, Color(cush.r, cush.g, cush.b, a))
		draw_polyline(_closed(cush_pts), Color(outline.r, outline.g, outline.b, 0.45 * a), lw * 0.8, true)

		# Pose: c = 0 sitting up, 1 curled up; y = yawn (head lifts, mouth opens).
		var body_c: Vector2 = g + Vector2(0.0, lerpf(-s * 0.34, -s * 0.21, c))
		var body_rx: float = lerpf(s * 0.40, s * 0.58, c)
		var body_ry: float = lerpf(s * 0.33, s * 0.22, c) + s * 0.015 * y
		var breathe: float = 0.0
		if animate and c > 0.5:
			breathe = sin(time * 1.2) * 0.012 * c
		body_rx *= 1.0 + breathe
		body_ry *= 1.0 + breathe

		var tail_sit: Array[Vector2] = [Vector2(0.30, -0.12), Vector2(0.58, -0.10), Vector2(0.62, -0.40), Vector2(0.48, -0.55)]
		var tail_curl: Array[Vector2] = [Vector2(0.50, -0.10), Vector2(0.52, 0.04), Vector2(0.0, 0.06), Vector2(-0.30, -0.02)]
		var tp: Array[Vector2] = []
		for i: int in range(4):
			tp.append(g + tail_sit[i].lerp(tail_curl[i], c) * s)
		var tail: PackedVector2Array = _bezier(tp[0], tp[1], tp[2], tp[3], 18)
		var tail_w: float = clampf(s * 0.11, 8.0, 22.0)
		if c < 0.5:
			_draw_tail(tail, tail_w, lw, fur, shade, out)

		var body: PackedVector2Array = _ellipse(body_c, body_rx, body_ry, 36)
		draw_colored_polygon(body, fur)
		draw_colored_polygon(_ellipse(body_c + Vector2(0.0, body_ry * 0.28), body_rx * 0.70, body_ry * 0.52, 24), shade)
		draw_polyline(_closed(body), out, lw, true)

		if c >= 0.5:
			_draw_tail(tail, tail_w, lw, fur, shade, out)

		# Front paws: tucked at the bottom while sitting, under the chin when curled up.
		var paw_sit: Array[Vector2] = [Vector2(-0.15, -0.05), Vector2(0.15, -0.05)]
		var paw_curl: Array[Vector2] = [Vector2(-0.48, -0.08), Vector2(-0.24, -0.06)]
		for i: int in range(2):
			var pc: Vector2 = g + paw_sit[i].lerp(paw_curl[i], c) * s
			var paw: PackedVector2Array = _ellipse(pc, s * 0.09, s * 0.06, 16)
			draw_colored_polygon(paw, fur)
			draw_polyline(_closed(paw), out, lw * 0.85, true)

		# Head: on top while sitting, resting low at the front-left when curled up.
		var head_c: Vector2 = g + Vector2(lerpf(0.0, -0.40, c), lerpf(-0.78, -0.27, c)) * s
		head_c.y -= s * 0.05 * y
		var tilt: float = lerpf(0.0, -0.22, c) - 0.10 * y
		draw_set_transform(head_c, tilt, Vector2.ONE)
		_draw_head(s, fur, shade, out, lw, c, y, a)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

		# A few drawn z marks rising slowly once Pamuk sleeps.
		if c > 0.85:
			var za: float = (c - 0.85) / 0.15 * a
			var origin: Vector2 = head_c + Vector2(s * 0.10, -s * 0.38)
			var ivory: Color = PaletteScript.NIGHT["text"]
			for k: int in range(3):
				var t: float = fmod(time * 0.22 + float(k) / 3.0, 1.0) if animate else float(k) / 3.0 + 0.15
				var zp: Vector2 = origin + Vector2(s * 0.12 * t + sin(t * TAU) * s * 0.03, -s * 0.42 * t)
				var zs: float = s * lerpf(0.05, 0.09, t)
				var fade: float = sin(t * PI)
				_draw_z(zp, zs, Color(ivory.r, ivory.g, ivory.b, 0.55 * za * fade), maxf(lw * 0.8, 2.0))

	func _draw_tail(pts: PackedVector2Array, w: float, lw: float, fur: Color, shade: Color, out: Color) -> void:
		draw_polyline(pts, out, w + lw * 2.0, true)
		draw_circle(pts[pts.size() - 1], (w + lw * 2.0) * 0.5, out)
		draw_circle(pts[0], (w + lw * 2.0) * 0.5, out)
		draw_polyline(pts, shade, w, true)
		draw_circle(pts[pts.size() - 1], w * 0.5, shade)
		draw_circle(pts[0], w * 0.5, shade)
		draw_circle(pts[pts.size() - 1], w * 0.32, fur)

	func _draw_head(s: float, fur: Color, shade: Color, out: Color, lw: float, c: float, y: float, a: float) -> void:
		var rx: float = s * 0.34
		var ry: float = s * 0.27
		# Ears (drawn first so the head covers their base).
		for side: float in [-1.0, 1.0]:
			var droop: float = 0.12 * c
			var ear: PackedVector2Array = PackedVector2Array([
				Vector2(side * rx * 0.88, -ry * 0.30),
				Vector2(side * rx * (0.86 + droop), -ry * (1.38 - droop)),
				Vector2(side * rx * 0.22, -ry * 0.86),
			])
			draw_colored_polygon(ear, fur)
			draw_polyline(_closed(ear), out, lw, true)
			var inner: PackedVector2Array = PackedVector2Array([
				ear[0].lerp(ear[2], 0.25).lerp(ear[1], 0.15),
				ear[1].lerp(ear[0].lerp(ear[2], 0.5), 0.25),
				ear[2].lerp(ear[0], 0.25).lerp(ear[1], 0.15),
			])
			draw_colored_polygon(inner, Color(0.96, 0.72, 0.77, 0.75 * a))
		var head: PackedVector2Array = _ellipse(Vector2.ZERO, rx, ry, 32)
		draw_colored_polygon(head, fur)
		draw_polyline(_closed(head), out, lw, true)

		# Cheeks.
		for side: float in [-1.0, 1.0]:
			draw_colored_polygon(_ellipse(Vector2(side * rx * 0.55, ry * 0.30), rx * 0.18, ry * 0.12, 14),
				Color(0.96, 0.60, 0.67, 0.42 * a))

		# Eyes: sleepy half-closed while sitting, closed while yawning or curled up.
		var eye_dx: float = rx * 0.40
		var eye_y: float = -ry * 0.02
		var eye_r: float = clampf(s * 0.05, 3.5, 10.0)
		var open_amt: float = 0.5 * (1.0 - c) * (1.0 - clampf(y * 2.0, 0.0, 1.0))
		for side: float in [-1.0, 1.0]:
			var ec: Vector2 = Vector2(side * eye_dx, eye_y)
			if open_amt > 0.12:
				# Lower half of a dark eye under a cream lid line.
				var lower: PackedVector2Array = PackedVector2Array()
				for i: int in range(11):
					var ang: float = PI * float(i) / 10.0
					lower.append(ec + Vector2(cos(ang) * eye_r, sin(ang) * eye_r * open_amt * 1.6))
				draw_colored_polygon(lower, out)
				draw_line(ec + Vector2(-eye_r * 1.15, 0.0), ec + Vector2(eye_r * 1.15, 0.0), out, lw * 0.95, true)
			else:
				# Closed: a soft downward arc (yawning: squeezed, a little flatter).
				var arc_h: float = eye_r * (0.35 if y > 0.3 else 0.55)
				var closed: PackedVector2Array = PackedVector2Array()
				for i: int in range(11):
					var t: float = float(i) / 10.0
					closed.append(ec + Vector2(lerpf(-eye_r * 1.1, eye_r * 1.1, t), sin(t * PI) * arc_h))
				draw_polyline(closed, out, lw * 0.95, true)

		# Nose.
		var nose_y: float = ry * 0.22
		var nw: float = maxf(rx * 0.11, 2.5)
		draw_colored_polygon(PackedVector2Array([
			Vector2(-nw, nose_y - nw * 0.4), Vector2(nw, nose_y - nw * 0.4), Vector2(0.0, nose_y + nw * 0.6),
		]), Color(0.92, 0.56, 0.63, a))

		# Mouth: a round yawn, or a tiny calm smile.
		var mouth_y: float = nose_y + nw * 0.8
		if y > 0.05:
			var mh: float = ry * 0.42 * y
			var mw: float = rx * 0.22 * (0.6 + 0.4 * y)
			var mouth: PackedVector2Array = _ellipse(Vector2(0.0, mouth_y + mh * 0.55), mw, mh * 0.55 + 1.0, 18)
			draw_colored_polygon(mouth, Color(0.55, 0.30, 0.34, a))
			draw_colored_polygon(_ellipse(Vector2(0.0, mouth_y + mh * 0.85), mw * 0.6, mh * 0.22 + 0.5, 12),
				Color(0.95, 0.62, 0.68, a))
			draw_polyline(_closed(mouth), out, lw * 0.75, true)
		else:
			var mr: float = nw * 0.95
			for side: float in [-1.0, 1.0]:
				var arc: PackedVector2Array = PackedVector2Array()
				for i: int in range(9):
					var ang: float = lerpf(0.15, PI - 0.15, float(i) / 8.0)
					arc.append(Vector2(side * mr, mouth_y) + Vector2(cos(ang) * mr, sin(ang) * mr * 0.75))
				draw_polyline(arc, out, maxf(lw * 0.7, 1.4), true)

	func _draw_z(p: Vector2, zs: float, col: Color, w: float) -> void:
		draw_polyline(PackedVector2Array([
			p + Vector2(-zs, -zs), p + Vector2(zs, -zs), p + Vector2(-zs, zs), p + Vector2(zs, zs),
		]), col, w, true)

	func _draw_four_point(c: Vector2, outer: float, inner: float, col: Color) -> void:
		var pts: PackedVector2Array = PackedVector2Array()
		for i: int in range(8):
			var ang: float = float(i) * PI * 0.25 - PI * 0.5
			var r: float = outer if i % 2 == 0 else inner
			pts.append(c + Vector2(cos(ang), sin(ang)) * r)
		draw_colored_polygon(pts, col)

	static func _ellipse(center: Vector2, rx: float, ry: float, segments: int) -> PackedVector2Array:
		var pts: PackedVector2Array = PackedVector2Array()
		for i: int in range(segments):
			var t: float = TAU * float(i) / float(segments)
			pts.append(center + Vector2(cos(t) * rx, sin(t) * ry))
		return pts

	static func _closed(pts: PackedVector2Array) -> PackedVector2Array:
		var out: PackedVector2Array = pts.duplicate()
		if not out.is_empty():
			out.append(out[0])
		return out

	static func _bezier(p0: Vector2, p1: Vector2, p2: Vector2, p3: Vector2, segs: int) -> PackedVector2Array:
		var pts: PackedVector2Array = PackedVector2Array()
		for i: int in range(segs + 1):
			var t: float = float(i) / float(segs)
			var u: float = 1.0 - t
			pts.append(u * u * u * p0 + 3.0 * u * u * t * p1 + 3.0 * u * t * t * p2 + t * t * t * p3)
		return pts
