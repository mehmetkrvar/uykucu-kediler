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
const ArtAssetsScript = preload("res://scripts/core/art_assets.gd")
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
	add_child(_art)

	breathe_label = Label.new()
	breathe_label.name = "BreatheLabel"
	breathe_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	breathe_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	breathe_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	breathe_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	breathe_label.add_theme_font_size_override("font_size", BREATHE_FONT_SIZE)
	breathe_label.visible = false
	add_child(breathe_label)

	good_night_label = Label.new()
	good_night_label.name = "GoodNightLabel"
	good_night_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	good_night_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	good_night_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	good_night_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	good_night_label.add_theme_font_size_override("font_size", GOOD_NIGHT_FONT_SIZE)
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
	breathe_label.add_theme_color_override("font_color", text_col)
	good_night_label.add_theme_color_override("font_color", text_col.lerp(lamp_col, 0.18))
	good_night_label.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.0))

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
	var geo: Dictionary = _Art.geometry(avail)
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


## Illustrated good-night scene: full-bleed cozy room artwork, fading lamp halo,
## twinkling glow stars, Pamuk's gentle breathing glow, and calm breathing circle.
class _Art:
	extends Control

	var dim: float = 0.0
	var lamp: float = 0.0
	var yawn: float = 0.0
	var curl: float = 0.0
	var pamuk_alpha: float = 0.0
	var circle_alpha: float = 0.0
	var circle_k: float = 0.0
	var time: float = 0.0
	var animate: bool = true
	var cushion: Color = Color("#CDB4F6")
	var stars: Array[Vector4] = []
	var star_alphas: PackedFloat32Array = PackedFloat32Array()

	## Shared layout so the labels line up with the drawing.
	static func geometry(avail: Vector2) -> Dictionary:
		var w: float = avail.x
		var h: float = avail.y
		var s: float = clampf(minf(w * 0.32, h * 0.19), 110.0, 240.0)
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
		var geo: Dictionary = geometry(size)
		var full: Rect2 = Rect2(Vector2.ZERO, size)
		var night_bg: Color = PaletteScript.NIGHT["bg"]
		var lamp_col: Color = PaletteScript.NIGHT["lamp"]
		var deep: Color = night_bg.darkened(0.42).lerp(lamp_col, 0.035)
		if dim > 0.002:
			draw_rect(full, Color(deep.r, deep.g, deep.b, dim), true)
		var view: float = clampf(dim / DIM_ALPHA, 0.0, 1.0)
		var bg_tex: Texture2D = ArtAssetsScript.good_night_bg()
		if bg_tex != null and view > 0.005:
			var warm_tint: Color = Color(1.0, 0.96, 0.88).lerp(Color(0.82, 0.80, 0.92), 1.0 - lamp * 0.5)
			warm_tint.a = view * 0.94
			ArtAssetsScript.draw_cover(self, bg_tex, full, warm_tint)
			# Soft lower scrim so breathing & good-night text stay effortlessly legible.
			draw_rect(
				Rect2(Vector2(0.0, size.y * 0.56), Vector2(size.x, size.y * 0.44)),
				Color(deep.r, deep.g, deep.b, 0.38 * view),
				true
			)
		_draw_sky(geo, view)
		_draw_lamp(geo, lamp_col)
		_draw_pamuk_accents(geo, view)
		_draw_breath(geo, lamp_col)

	func _draw_sky(geo: Dictionary, view: float) -> void:
		var sky: Rect2 = geo["sky"] as Rect2
		var star_1: Texture2D = ArtAssetsScript.vfx("star_glow_1")
		var star_2: Texture2D = ArtAssetsScript.vfx("star_glow_2")
		for i: int in range(stars.size()):
			var a: float = star_alphas[i] if i < star_alphas.size() else 0.0
			if a <= 0.01:
				continue
			var st: Vector4 = stars[i]
			var p: Vector2 = sky.position + Vector2(st.x * sky.size.x, st.y * sky.size.y)
			var tw: float = 1.0
			if animate:
				tw = 0.72 + 0.28 * sin(time * 0.9 + st.w)
			var alpha: float = a * tw * 0.78 * view
			var tex: Texture2D = star_1 if (i % 2 == 0) else star_2
			if tex != null:
				var d: float = st.z * 3.0
				ArtAssetsScript.draw_contain(
					self, tex, Rect2(p - Vector2(d * 0.5, d * 0.5), Vector2(d, d)),
					Color(1.0, 0.97, 0.88, alpha)
				)

	func _draw_lamp(geo: Dictionary, _lamp_col: Color) -> void:
		if lamp <= 0.004:
			return
		var x: float = geo["lamp_x"] as float
		var shade_y: float = geo["shade_y"] as float
		var halo: Texture2D = ArtAssetsScript.vfx("lamp_halo")
		if halo != null:
			var rad: float = clampf(size.x * 0.38, 150.0, 320.0) * lerpf(0.75, 1.0, lamp)
			var c: Vector2 = Vector2(x, shade_y + 40.0)
			ArtAssetsScript.draw_contain(
				self, halo, Rect2(c - Vector2(rad, rad), Vector2(rad * 2.0, rad * 2.0)),
				Color(1.0, 0.94, 0.78, 0.82 * lamp)
			)

	func _draw_pamuk_accents(geo: Dictionary, view: float) -> void:
		if pamuk_alpha <= 0.01 or view <= 0.01:
			return
		var g: Vector2 = geo["pamuk_ground"] as Vector2
		var s: float = geo["pamuk_size"] as float
		# During the yawn beat before Pamuk curls up, softly show Pamuk yawning above the vignette center.
		if yawn > 0.05 and curl < 0.65:
			var ytex: Texture2D = ArtAssetsScript.pamuk("yawn")
			if ytex != null:
				var ya: float = clampf(yawn * 1.15, 0.0, 1.0) * pamuk_alpha * (1.0 - curl * 0.8)
				var dst: Rect2 = Rect2(g - Vector2(s * 0.65, s * 0.95), Vector2(s * 1.30, s * 1.10))
				ArtAssetsScript.draw_contain(self, ytex, dst, Color(1.0, 0.96, 0.90, ya))
		# Soft rising illustrated Zzz once curled up.
		if curl > 0.80:
			var za: float = clampf((curl - 0.80) / 0.20, 0.0, 1.0) * pamuk_alpha
			var z1: Texture2D = ArtAssetsScript.vfx("zzz_1")
			var z2: Texture2D = ArtAssetsScript.vfx("zzz_2")
			var origin: Vector2 = g + Vector2(s * 0.24, -s * 0.52)
			for k: int in range(3):
				var t: float = fmod(time * 0.20 + float(k) / 3.0, 1.0) if animate else float(k) / 3.0 + 0.15
				var zp: Vector2 = origin + Vector2(s * 0.16 * t + sin(t * TAU) * s * 0.03, -s * 0.46 * t)
				var sz: float = s * lerpf(0.14, 0.24, t)
				var fade: float = sin(t * PI)
				var ztex: Texture2D = z2 if (k % 2 == 1) else z1
				if ztex != null:
					ArtAssetsScript.draw_contain(
						self, ztex, Rect2(zp - Vector2(sz * 0.5, sz * 0.5), Vector2(sz, sz)),
						Color(1.0, 0.97, 0.90, 0.72 * za * fade)
					)

	func _draw_breath(geo: Dictionary, lamp_col: Color) -> void:
		if circle_alpha <= 0.005:
			return
		var c: Vector2 = geo["circle_c"] as Vector2
		var r_min: float = geo["r_min"] as float
		var r_max: float = geo["r_max"] as float
		var r: float = lerpf(r_min, r_max, circle_k)
		var a: float = circle_alpha
		var ivory: Color = PaletteScript.NIGHT["text"]
		var halo: Texture2D = ArtAssetsScript.vfx("lamp_halo")
		if halo != null:
			var hr: float = r * 1.45
			ArtAssetsScript.draw_contain(
				self, halo, Rect2(c - Vector2(hr, hr), Vector2(hr * 2.0, hr * 2.0)),
				Color(1.0, 0.94, 0.78, 0.45 * a)
			)
		draw_arc(c, r_max, 0.0, TAU, 72, Color(ivory.r, ivory.g, ivory.b, 0.14 * a), 2.0, true)
		draw_circle(c, r, Color(lamp_col.r, lamp_col.g, lamp_col.b, 0.14 * a))
		draw_arc(c, r, 0.0, TAU, 72, Color(lamp_col.r, lamp_col.g, lamp_col.b, 0.48 * a), 3.0, true)
