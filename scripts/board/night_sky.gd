class_name NightSky
extends Control

## Day 19: a calm star sky drawn behind the board at night.
## Full-rect, mouse ignored. At night: 25-40 small stars at deterministic positions (from `seed`),
## each twinkling softly (alpha 0.35-0.9 on its own 3-6 s cycle), plus one faint large moon glow in a
## top corner. Day theme: alpha 0, nothing drawn, no processing. Fades in / out over 1 s on
## Palette.theme_changed. reduce_motion: static stars, instant fades, no processing.

const PaletteScript = preload("res://scripts/autoload/palette.gd")

const MIN_STARS: int = 25
const MAX_STARS: int = 40
const STAR_ALPHA_MIN: float = 0.35
const STAR_ALPHA_MAX: float = 0.9
const STAR_ALPHA_STATIC: float = 0.62
const TWINKLE_MIN_SEC: float = 3.0
const TWINKLE_MAX_SEC: float = 6.0
const FADE_SEC: float = 1.0
const STAR_RADIUS_MIN: float = 1.1
const STAR_RADIUS_MAX: float = 2.4
## Stars keep to the upper part of the sky a little more than the lower part.
const STAR_HEIGHT_BIAS: float = 1.35
const MOON_GLOW_RADIUS_FRAC: float = 0.30
const MOON_GLOW_MAX_ALPHA: float = 0.07
const MOON_DISC_ALPHA: float = 0.22
## Art pack: stars at least this big use the painted star_glow pictures, drawn this many radii across.
const SPRITE_STAR_MIN_RADIUS: float = 2.1
const SPRITE_STAR_SIZE: float = 7.0
## Alpha of the painted lamp_halo used as the moon glow (it carries its own bright core).
const MOON_HALO_ALPHA: float = 0.18

const FNV_OFFSET_BASIS: int = 2166136261
const FNV_PRIME: int = 16777619
const MASK_32: int = 0xFFFFFFFF


class _Star:
	extends RefCounted

	var norm: Vector2 = Vector2.ZERO   # position as a fraction of the control size
	var radius: float = 1.5
	var period: float = 4.0            # seconds per twinkle cycle
	var phase: float = 0.0
	var warmth: float = 0.0            # 0 = pale cream, 1 = lamp gold


## Deterministic star field seed (GameScreen passes the level id hash).
@warning_ignore("shadowed_global_identifier")
var seed: int = 0:
	set(value):
		if seed != value:
			seed = value
			_build_stars()
			queue_redraw()

const TWINKLE_REDRAW_STEP_SEC: float = 1.0 / 20.0
var _stars: Array[_Star] = []
var _moon_on_right: bool = true
var _time: float = 0.0
var _redraw_accum: float = 0.0
var _fade: float = 0.0:
	set(value):
		var clamped: float = clampf(value, 0.0, 1.0)
		if not is_equal_approx(_fade, clamped):
			_fade = clamped
			queue_redraw()
var _target_night: bool = false
var _fade_tween: Tween = null


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	clip_contents = false
	set_process(false)
	_build_stars()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _notification(what: int) -> void:
	if what == NOTIFICATION_ENTER_TREE:
		# Connect here (not in _ready) so a node that leaves and re-enters the tree reconnects.
		_connect_palette()
		_kill_fade_tween()
		_target_night = _is_night_mode()
		_fade = 1.0 if _target_night else 0.0
		_sync_processing()
		queue_redraw()
	elif what == NOTIFICATION_VISIBILITY_CHANGED:
		_sync_processing()
	elif what == NOTIFICATION_EXIT_TREE:
		_kill_fade_tween()
		set_process(false)
		_disconnect_palette()


func _process(delta: float) -> void:
	if not _should_twinkle():
		_sync_processing()
		queue_redraw()
		return
	var dt: float = clampf(delta, 0.0, 0.1)
	_time += dt
	_redraw_accum += dt
	if _redraw_accum >= TWINKLE_REDRAW_STEP_SEC:
		_redraw_accum = 0.0
		queue_redraw()


# --- Public API ---------------------------------------------------------------------------------

func star_count() -> int:
	return _stars.size()


## Current overall sky alpha (0 = day / hidden, 1 = full night sky).
func sky_alpha() -> float:
	return _fade


## True while the night sky is shown or fading in (false while fading out and in the day).
func is_night_sky() -> bool:
	return _target_night


func is_fading() -> bool:
	return _fade_tween != null and _fade_tween.is_valid() and _fade_tween.is_running()


## Normalized (0..1) star positions, for tests.
func star_positions() -> PackedVector2Array:
	var out: PackedVector2Array = PackedVector2Array()
	for st: _Star in _stars:
		out.append(st.norm)
	return out


## Alpha of star `index` at the current twinkle time (before the sky fade), for tests.
func star_alpha(index: int) -> float:
	if index < 0 or index >= _stars.size():
		return 0.0
	return _star_twinkle_alpha(_stars[index])


# --- Stars --------------------------------------------------------------------------------------

func _build_stars() -> void:
	_stars.clear()
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = _fnv1a_32("night_sky|%d" % seed)
	var count: int = rng.randi_range(MIN_STARS, MAX_STARS)
	_moon_on_right = rng.randf() < 0.5
	for i: int in range(count):
		var st: _Star = _Star.new()
		# Stratified columns keep the field calm and evenly spread (no clumps).
		var nx: float = (float(i) + rng.randf_range(0.1, 0.9)) / float(count)
		var ny: float = pow(rng.randf(), STAR_HEIGHT_BIAS)
		st.norm = Vector2(clampf(nx, 0.02, 0.98), clampf(0.02 + ny * 0.96, 0.02, 0.98))
		st.radius = rng.randf_range(STAR_RADIUS_MIN, STAR_RADIUS_MAX)
		st.period = rng.randf_range(TWINKLE_MIN_SEC, TWINKLE_MAX_SEC)
		st.phase = rng.randf_range(0.0, TAU)
		st.warmth = rng.randf()
		_stars.append(st)
	# Shuffle the column order deterministically so neighbouring stars do not share a height trend.
	for i: int in range(_stars.size() - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var tmp: _Star = _stars[i]
		_stars[i] = _stars[j]
		_stars[j] = tmp


func _star_twinkle_alpha(st: _Star) -> float:
	if _should_reduce_motion():
		return STAR_ALPHA_STATIC
	var wave: float = 0.5 + 0.5 * sin(TAU * _time / maxf(st.period, 0.1) + st.phase)
	return lerpf(STAR_ALPHA_MIN, STAR_ALPHA_MAX, wave)


# --- Theme / fades ------------------------------------------------------------------------------

func _on_theme_changed(is_night: bool) -> void:
	_target_night = is_night
	_kill_fade_tween()
	var target: float = 1.0 if is_night else 0.0
	if not is_inside_tree() or _should_reduce_motion():
		_fade = target
		_sync_processing()
		return
	# Twinkle while fading in or out; processing stops once the sky is fully hidden.
	_sync_processing()
	_fade_tween = create_tween()
	_fade_tween.tween_property(self, "_fade", target, FADE_SEC * absf(target - _fade)) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_fade_tween.tween_callback(_on_fade_finished)


func _on_fade_finished() -> void:
	_fade_tween = null
	_sync_processing()
	queue_redraw()


func _kill_fade_tween() -> void:
	if _fade_tween != null and _fade_tween.is_valid():
		_fade_tween.kill()
	_fade_tween = null


func _should_twinkle() -> bool:
	if not is_inside_tree() or not is_visible_in_tree():
		return false
	if _should_reduce_motion():
		return false
	if _stars.is_empty():
		return false
	return _target_night or _fade > 0.001 or is_fading()


func _sync_processing() -> void:
	set_process(_should_twinkle())


# --- Drawing ------------------------------------------------------------------------------------

func _draw() -> void:
	if _fade <= 0.001 or size.x <= 1.0 or size.y <= 1.0:
		return
	var lamp: Color = PaletteScript.NIGHT["lamp"]
	var cream: Color = PaletteScript.NIGHT["text"]
	_draw_moon_glow(lamp, cream)

	var star_tex_1: Texture2D = ArtAssets.vfx("star_glow_1")
	var star_tex_2: Texture2D = ArtAssets.vfx("star_glow_2")
	var glow1_rects: Array[Rect2] = []
	var glow1_alphas: PackedFloat32Array = PackedFloat32Array()
	var glow2_rects: Array[Rect2] = []
	var glow2_alphas: PackedFloat32Array = PackedFloat32Array()

	# Pass 1: all circle stars together (1 batched draw call instead of alternating with sprites!).
	for st: _Star in _stars:
		var a: float = _star_twinkle_alpha(st) * _fade
		if a <= 0.003:
			continue
		var pos: Vector2 = Vector2(st.norm.x * size.x, st.norm.y * size.y)
		if st.radius >= SPRITE_STAR_MIN_RADIUS:
			var sz: float = st.radius * SPRITE_STAR_SIZE
			var r: Rect2 = Rect2(pos - Vector2(sz, sz) * 0.5, Vector2(sz, sz))
			if st.warmth < 0.5 and star_tex_1 != null:
				glow1_rects.append(r)
				glow1_alphas.append(a)
				continue
			elif st.warmth >= 0.5 and star_tex_2 != null:
				glow2_rects.append(r)
				glow2_alphas.append(a)
				continue
		var col: Color = cream.lerp(lamp, 0.25 + 0.45 * st.warmth)
		draw_circle(pos, st.radius * 2.6, Color(col.r, col.g, col.b, a * 0.16))
		draw_circle(pos, st.radius, Color(col.r, col.g, col.b, a))

	# Pass 2 & 3: sprite stars grouped by texture (2 batched draw calls total).
	if star_tex_1 != null:
		for i: int in range(glow1_rects.size()):
			draw_texture_rect(star_tex_1, glow1_rects[i], false, Color(1.0, 1.0, 1.0, glow1_alphas[i]))
	if star_tex_2 != null:
		for i: int in range(glow2_rects.size()):
			draw_texture_rect(star_tex_2, glow2_rects[i], false, Color(1.0, 1.0, 1.0, glow2_alphas[i]))


func _draw_moon_glow(lamp: Color, cream: Color) -> void:
	var short_side: float = minf(size.x, size.y)
	var glow_r: float = short_side * MOON_GLOW_RADIUS_FRAC
	var inset: float = short_side * 0.14
	var center: Vector2 = Vector2(size.x - inset if _moon_on_right else inset, inset)
	var glow_col: Color = lamp.lerp(cream, 0.35)
	# Art pack: the painted lamp halo as the moon glow (same placement and fade).
	var halo: Texture2D = ArtAssets.vfx("lamp_halo")
	if halo != null:
		var hs: float = glow_r * 1.4
		draw_texture_rect(halo, Rect2(center - Vector2(hs, hs) * 0.5, Vector2(hs, hs)), false,
			Color(1.0, 1.0, 1.0, MOON_HALO_ALPHA * _fade))
		return
	# Soft radial glow from stacked faint discs (outer to inner).
	var rings: int = 6
	for i: int in range(rings):
		var frac: float = 1.0 - float(i) / float(rings)
		var a: float = MOON_GLOW_MAX_ALPHA / float(rings) * 1.6 * _fade
		draw_circle(center, glow_r * frac, Color(glow_col.r, glow_col.g, glow_col.b, a))
	# A faint pale moon disc at the heart of the glow.
	var moon_r: float = glow_r * 0.16
	var moon_col: Color = cream.lerp(lamp, 0.2)
	draw_circle(center, moon_r, Color(moon_col.r, moon_col.g, moon_col.b, MOON_DISC_ALPHA * _fade))


# --- Helpers ------------------------------------------------------------------------------------

static func _fnv1a_32(text: String) -> int:
	var h: int = FNV_OFFSET_BASIS
	var bytes: PackedByteArray = text.to_utf8_buffer()
	for b: int in bytes:
		h = h ^ b
		h = (h * FNV_PRIME) & MASK_32
	return h


func _get_palette() -> Node:
	if not is_inside_tree():
		return null
	return get_node_or_null("/root/Palette")


func _connect_palette() -> void:
	var palette_node: Node = _get_palette()
	if palette_node != null and palette_node.has_signal("theme_changed"):
		if not palette_node.is_connected("theme_changed", _on_theme_changed):
			palette_node.connect("theme_changed", _on_theme_changed)


func _disconnect_palette() -> void:
	var palette_node: Node = _get_palette()
	if palette_node != null and palette_node.has_signal("theme_changed"):
		if palette_node.is_connected("theme_changed", _on_theme_changed):
			palette_node.disconnect("theme_changed", _on_theme_changed)


func _is_night_mode() -> bool:
	var palette_node: Node = _get_palette()
	if palette_node != null and palette_node.has_method("is_night"):
		return bool(palette_node.call("is_night"))
	return false


func _should_reduce_motion() -> bool:
	if not is_inside_tree():
		return false
	var sm: Node = get_node_or_null("/root/SaveManager")
	if sm != null and sm.has_method("get_value"):
		return bool(sm.call("get_value", "settings.reduce_motion", false))
	return false
