class_name LevelEndScene
extends Control

## Cozy, calm level-end sequence drawn purely with CanvasItem draw_* calls (Day 10).
## Sits full-rect above the board and below LevelCompleteOverlay (mouse_filter IGNORE).
##
## Normal timeline (1.8 s):
##   0.0-0.5 s : soft dim layer fades to ~35% (Palette night bg) + gentle sky dusk tint.
##   0.2-0.9 s : warm bedside lamp glow in the top-right of sky_rect switches off.
##   0.6-1.4 s : 12-18 small 4-point stars twinkle into sky_rect (shimmer while playing).
##   0.3-1.8 s : staggered "z" letters rise from cat points (strictly bounded <= 20 alive).
##   1.8 s     : emits finished; z particles finish cleanly, dim and calm stars stay until
##               clear(), and _process stops (set_process(false)) for zero idle CPU usage.
##
## Art pack: the lamp glow is the painted vfx lamp_halo, the stars are vfx star_glow_1 / star_glow_2 and the rising
## letters are vfx zzz_1 / zzz_2; the motion (timeline, twinkle, rise, sway, growth, fades) is unchanged. Each
## falls back to the code drawing above when its picture is missing.
##
## reduce_motion timeline (0.4 s):
##   Soft dim + static stars only (no lamp animation, no rising z particles), emits finished
##   at 0.4 s, keeps dim and static stars until clear(), and stops _process.

signal finished

const PaletteScript = preload("res://scripts/autoload/palette.gd")

const DURATION_SEC: float = 1.8
const REDUCE_MOTION_DURATION_SEC: float = 0.4
const DIM_START_SEC: float = 0.0
const DIM_END_SEC: float = 0.5
const DIM_MAX_ALPHA: float = 0.35
const LAMP_BLOOM_END_SEC: float = 0.2
const LAMP_OFF_START_SEC: float = 0.2
const LAMP_OFF_END_SEC: float = 0.9
const STARS_START_SEC: float = 0.6
const STARS_END_SEC: float = 1.4
const STAR_FADE_SEC: float = 0.25
const Z_START_SEC: float = 0.3
const Z_SPAWN_END_SEC: float = 1.05
const Z_END_SEC: float = 1.8
const MAX_Z_PARTICLES: int = 20


class _Star:
	extends RefCounted

	var pos: Vector2 = Vector2.ZERO
	var radius: float = 6.0
	var appear_at: float = 0.6
	var fade_dur: float = 0.25
	var twinkle_speed: float = 4.2
	var phase: float = 0.0
	var base_alpha: float = 0.9
	var tint_index: int = 0
	var alpha: float = 0.0
	var star_scale: float = 1.0


class _PendingZ:
	extends RefCounted

	var spawn_at: float = 0.3
	var origin: Vector2 = Vector2.ZERO
	var life: float = 0.8
	var rise_dist: float = 64.0
	var sway_amp: float = 10.0
	var sway_phase: float = 0.0
	var drift_x: float = 10.0
	var size_start: float = 14.0
	var size_end: float = 22.0
	var glyph: String = "z"


class _ZParticle:
	extends RefCounted

	var origin: Vector2 = Vector2.ZERO
	var age: float = 0.0
	var life: float = 0.8
	var rise_dist: float = 64.0
	var sway_amp: float = 10.0
	var sway_phase: float = 0.0
	var drift_x: float = 10.0
	var size_start: float = 14.0
	var size_end: float = 22.0
	var glyph: String = "z"


var _playing: bool = false
var _active: bool = false
var _reduce_motion: bool = false
var _elapsed: float = 0.0
var _duration: float = DURATION_SEC
var _speed: float = 1.0
var _sky_rect: Rect2 = Rect2()
var _dim_alpha: float = 0.0
var _lamp_alpha: float = 0.0
var _lamp_radius_scale: float = 1.0
var _stars: Array[_Star] = []
var _z_queue: Array[_PendingZ] = []
var _z_queue_index: int = 0
var _z_particles: Array[_ZParticle] = []
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _art_loaded: bool = false
var _halo_tex: Texture2D = null
var _star_texs: Array[Texture2D] = []
var _zzz_texs: Array[Texture2D] = []


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false
	set_process(false)
	_rng.randomize()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var palette_node: Node = _get_palette()
	if palette_node != null and palette_node.has_signal("theme_changed"):
		if not palette_node.is_connected("theme_changed", _on_theme_changed):
			palette_node.connect("theme_changed", _on_theme_changed)
	set_process(_playing)


func _exit_tree() -> void:
	_playing = false
	set_process(false)
	var palette_node: Node = _get_palette()
	if palette_node != null and palette_node.has_signal("theme_changed"):
		if palette_node.is_connected("theme_changed", _on_theme_changed):
			palette_node.disconnect("theme_changed", _on_theme_changed)


func play(sky_rect: Rect2, cat_points: Array[Vector2], speed: float = 1.0) -> void:
	_reset_state()
	_reduce_motion = _should_reduce_motion()
	_duration = REDUCE_MOTION_DURATION_SEC if _reduce_motion else DURATION_SEC
	_speed = maxf(speed, 0.1)
	_sky_rect = _resolve_sky_rect(sky_rect)
	_build_stars(_sky_rect)
	if not _reduce_motion:
		_build_z_queue(cat_points)

	_active = true
	_playing = true
	_elapsed = 0.0
	visible = true
	_update_visuals(0.0)
	set_process(true)
	queue_redraw()


func clear() -> void:
	_reset_state()
	visible = false
	set_process(false)
	queue_redraw()


func is_playing() -> bool:
	return _playing


func _process(delta: float) -> void:
	if not _playing:
		set_process(false)
		return
	if delta < 0.0:
		return

	var scaled_delta: float = delta * _speed
	_elapsed += scaled_delta
	if _elapsed >= _duration:
		_finish_playback()
		return

	_update_visuals(scaled_delta)
	queue_redraw()


func _reset_state() -> void:
	_playing = false
	_active = false
	_reduce_motion = false
	_elapsed = 0.0
	_duration = DURATION_SEC
	_speed = 1.0
	_sky_rect = Rect2()
	_dim_alpha = 0.0
	_lamp_alpha = 0.0
	_lamp_radius_scale = 1.0
	_stars.clear()
	_z_queue.clear()
	_z_queue_index = 0
	_z_particles.clear()


func _finish_playback() -> void:
	_elapsed = _duration
	_dim_alpha = DIM_MAX_ALPHA
	_lamp_alpha = 0.0
	_lamp_radius_scale = 0.62
	for star: _Star in _stars:
		star.alpha = star.base_alpha
		star.star_scale = 1.0
	_z_particles.clear()
	_z_queue.clear()
	_z_queue_index = 0
	_playing = false
	set_process(false)
	queue_redraw()
	finished.emit()


func _update_visuals(delta: float) -> void:
	if _reduce_motion:
		_dim_alpha = DIM_MAX_ALPHA
		_lamp_alpha = 0.0
		_lamp_radius_scale = 1.0
		for star: _Star in _stars:
			star.alpha = star.base_alpha
			star.star_scale = 1.0
		return

	# 1) Dim layer: 0.0-0.5 s fades smoothly to ~35%.
	var dim_t: float = clampf((_elapsed - DIM_START_SEC) / (DIM_END_SEC - DIM_START_SEC), 0.0, 1.0)
	_dim_alpha = DIM_MAX_ALPHA * (1.0 - pow(1.0 - dim_t, 2.2))

	# 2) Bedside lamp glow: softly blooms 0.0-0.2 s, then switches off 0.2-0.9 s.
	if _elapsed < LAMP_BLOOM_END_SEC:
		var bloom: float = clampf(_elapsed / LAMP_BLOOM_END_SEC, 0.0, 1.0)
		_lamp_alpha = 1.0 - pow(1.0 - bloom, 2.0)
		_lamp_radius_scale = lerpf(0.92, 1.0, bloom)
	elif _elapsed < LAMP_OFF_END_SEC:
		var off_t: float = clampf(
			(_elapsed - LAMP_OFF_START_SEC) / (LAMP_OFF_END_SEC - LAMP_OFF_START_SEC),
			0.0,
			1.0
		)
		_lamp_alpha = pow(1.0 - off_t, 1.75)
		_lamp_radius_scale = lerpf(1.0, 0.62, off_t * off_t)
	else:
		_lamp_alpha = 0.0
		_lamp_radius_scale = 0.62

	# 3) Twinkling 4-point stars: staggered fade-in over 0.6-1.4 s with gentle shimmer.
	for star: _Star in _stars:
		if _elapsed < star.appear_at:
			star.alpha = 0.0
			star.star_scale = 0.45
			continue
		var since: float = _elapsed - star.appear_at
		var fade_p: float = clampf(since / star.fade_dur, 0.0, 1.0)
		var ease_p: float = 1.0 - pow(1.0 - fade_p, 2.0)
		var wave: float = sin(since * star.twinkle_speed + star.phase)
		var twinkle: float = 0.78 + 0.22 * wave
		star.alpha = star.base_alpha * ease_p * twinkle
		star.star_scale = lerpf(0.45, 1.0, ease_p) * (0.94 + 0.08 * wave)

	# 4) Rising "z" letters: 0.3-1.8 s, staggered and strictly bounded by MAX_Z_PARTICLES.
	_step_z_particles(delta)


func _step_z_particles(delta: float) -> void:
	if delta > 0.0 and not _z_particles.is_empty():
		var kept: Array[_ZParticle] = []
		for zp: _ZParticle in _z_particles:
			zp.age += delta
			if zp.age < zp.life:
				kept.append(zp)
		_z_particles = kept

	var queue_len: int = _z_queue.size()
	while _z_queue_index < queue_len:
		var pending: _PendingZ = _z_queue[_z_queue_index]
		if pending.spawn_at > _elapsed:
			break
		_z_queue_index += 1
		var initial_age: float = _elapsed - pending.spawn_at
		if initial_age >= pending.life:
			continue
		if _z_particles.size() >= MAX_Z_PARTICLES:
			continue
		var zp: _ZParticle = _ZParticle.new()
		zp.origin = pending.origin
		zp.age = maxf(initial_age, 0.0)
		zp.life = pending.life
		zp.rise_dist = pending.rise_dist
		zp.sway_amp = pending.sway_amp
		zp.sway_phase = pending.sway_phase
		zp.drift_x = pending.drift_x
		zp.size_start = pending.size_start
		zp.size_end = pending.size_end
		zp.glyph = pending.glyph
		_z_particles.append(zp)


func _resolve_sky_rect(raw: Rect2) -> Rect2:
	if raw.size.x > 0.0 and raw.size.y > 0.0:
		return raw
	var fallback_w: float = size.x if size.x > 0.0 else 720.0
	var fallback_h: float = maxf(size.y * 0.22, 120.0) if size.y > 0.0 else 220.0
	return Rect2(Vector2.ZERO, Vector2(fallback_w, fallback_h))


func _build_stars(sky: Rect2) -> void:
	_stars.clear()
	if sky.size.x <= 4.0 or sky.size.y <= 4.0:
		return

	# Stratified grid: 5x3 (15 stars) for normal sky height, 8x2 (16 stars) for compact sky.
	# Always within the 12-18 range with balanced spacing across sky_rect.
	var cols: int = 5 if sky.size.y >= 110.0 else 8
	var rows: int = 3 if sky.size.y >= 110.0 else 2
	var total: int = cols * rows

	var pad_x: float = minf(clampf(sky.size.x * 0.06, 10.0, 32.0), sky.size.x * 0.25)
	var pad_y: float = minf(clampf(sky.size.y * 0.14, 8.0, 24.0), sky.size.y * 0.25)
	var inner_w: float = maxf(sky.size.x - pad_x * 2.0, 1.0)
	var inner_h: float = maxf(sky.size.y - pad_y * 2.0, 1.0)
	var cell_w: float = inner_w / float(cols)
	var cell_h: float = inner_h / float(rows)

	# Shuffled order indices so stars appear organically across the sky during 0.6-1.4 s.
	var order: Array[int] = []
	order.resize(total)
	for i: int in range(total):
		order[i] = i
	for i: int in range(total - 1, 0, -1):
		var j: int = _rng.randi_range(0, i)
		var tmp: int = order[i]
		order[i] = order[j]
		order[j] = tmp

	var max_appear: float = STARS_END_SEC - STAR_FADE_SEC
	var min_x: float = sky.position.x + pad_x * 0.5
	var max_x: float = sky.end.x - pad_x * 0.5
	var min_y: float = sky.position.y + pad_y * 0.5
	var max_y: float = sky.end.y - pad_y * 0.5

	for idx: int in range(total):
		var slot: int = order[idx]
		var col: int = slot % cols
		var row: int = floori(float(slot) / float(cols))
		var cx: float = sky.position.x + pad_x + (float(col) + 0.5) * cell_w
		var cy: float = sky.position.y + pad_y + (float(row) + 0.5) * cell_h
		var jx: float = _rng.randf_range(-0.28, 0.28) * cell_w
		var jy: float = _rng.randf_range(-0.28, 0.28) * cell_h

		var star: _Star = _Star.new()
		star.pos = Vector2(clampf(cx + jx, min_x, max_x), clampf(cy + jy, min_y, max_y))
		var is_hero: bool = (idx % 4 == 0)
		star.radius = _rng.randf_range(7.8, 10.6) if is_hero else _rng.randf_range(4.4, 7.0)
		var frac: float = float(idx) / float(maxi(total - 1, 1)) if total > 1 else 0.0
		star.appear_at = clampf(
			lerpf(STARS_START_SEC, max_appear, frac) + _rng.randf_range(-0.03, 0.03),
			STARS_START_SEC,
			max_appear
		)
		star.fade_dur = STAR_FADE_SEC
		star.twinkle_speed = _rng.randf_range(3.6, 5.8)
		star.phase = _rng.randf_range(0.0, TAU)
		star.base_alpha = _rng.randf_range(0.84, 0.96)
		star.tint_index = idx % 4
		star.alpha = 0.0
		star.star_scale = 1.0 if _reduce_motion else 0.45
		_stars.append(star)


func _build_z_queue(cat_points: Array[Vector2]) -> void:
	_z_queue.clear()
	_z_queue_index = 0
	var count: int = cat_points.size()
	if count == 0:
		return

	var waves: int = 3 if count <= 2 else (2 if count <= 10 else 1)
	var total_planned: int = mini(count * waves, MAX_Z_PARTICLES * 2)

	for idx: int in range(total_planned):
		var cat_idx: int
		if count <= total_planned:
			cat_idx = idx % count
		else:
			cat_idx = mini(floori(float(idx) * float(count) / float(total_planned)), count - 1)

		var base_pt: Vector2 = cat_points[cat_idx]
		var frac: float = float(idx) / float(maxi(total_planned - 1, 1)) if total_planned > 1 else 0.0
		var spawn_at: float = clampf(
			lerpf(Z_START_SEC, Z_SPAWN_END_SEC, frac) + _rng.randf_range(-0.025, 0.025),
			Z_START_SEC,
			Z_SPAWN_END_SEC
		)
		var remaining: float = maxf(Z_END_SEC - spawn_at, 0.45)
		var life: float = minf(_rng.randf_range(0.72, 0.92), remaining)

		var item: _PendingZ = _PendingZ.new()
		item.spawn_at = spawn_at
		item.origin = base_pt + Vector2(_rng.randf_range(4.0, 14.0), _rng.randf_range(-24.0, -12.0))
		item.life = life
		item.rise_dist = _rng.randf_range(54.0, 82.0)
		item.sway_amp = _rng.randf_range(7.0, 14.0)
		item.sway_phase = _rng.randf_range(0.0, TAU)
		item.drift_x = _rng.randf_range(6.0, 18.0)
		item.size_start = _rng.randf_range(13.0, 16.0)
		item.size_end = _rng.randf_range(21.0, 26.0)
		item.glyph = "Z" if (idx % 3 == 2) else "z"
		_z_queue.append(item)

	_z_queue.sort_custom(func(a: _PendingZ, b: _PendingZ) -> bool: return a.spawn_at < b.spawn_at)


# --- Drawing ---------------------------------------------------------------------------------

func _draw() -> void:
	if not _active:
		return

	_ensure_art()
	var is_night: bool = _is_night_mode()
	_draw_dim(is_night)
	if _lamp_alpha > 0.004:
		_draw_lamp_glow(is_night)
	_draw_stars(is_night)
	if not _z_particles.is_empty():
		_draw_z_particles(is_night)


## Pictures are cached once here (ArtAssets caches too); never loaded per frame.
func _ensure_art() -> void:
	if _art_loaded:
		return
	_art_loaded = true
	_halo_tex = ArtAssets.vfx("lamp_halo")
	for star_name: String in ["star_glow_1", "star_glow_2"]:
		var st: Texture2D = ArtAssets.vfx(star_name)
		if st != null:
			_star_texs.append(st)
	for z_name: String in ["zzz_1", "zzz_2"]:
		var zt: Texture2D = ArtAssets.vfx(z_name)
		if zt != null:
			_zzz_texs.append(zt)


func _draw_dim(is_night: bool) -> void:
	if _dim_alpha <= 0.002:
		return
	var night_bg: Color = PaletteScript.NIGHT["bg"]
	var dim_col: Color = night_bg.darkened(0.28) if is_night else night_bg
	var target_rect: Rect2 = Rect2(Vector2.ZERO, size)
	if target_rect.size.x > 0.0 and target_rect.size.y > 0.0:
		draw_rect(target_rect, Color(dim_col.r, dim_col.g, dim_col.b, _dim_alpha), true)

	# Gentle twilight band across sky_rect so stars sparkle softly in both day and night themes.
	if _sky_rect.size.x > 0.0 and _sky_rect.size.y > 0.0:
		var dim_ratio: float = clampf(_dim_alpha / DIM_MAX_ALPHA, 0.0, 1.0)
		var sky_tint: Color = night_bg.darkened(0.22)
		var bands: int = 5
		var band_h: float = _sky_rect.size.y / float(bands)
		for i: int in range(bands):
			var frac: float = 1.0 - float(i) / float(bands)
			var band_alpha: float = 0.10 * frac * frac * dim_ratio
			var band_rect: Rect2 = Rect2(
				Vector2(_sky_rect.position.x, _sky_rect.position.y + float(i) * band_h),
				Vector2(_sky_rect.size.x, band_h + 1.0)
			)
			draw_rect(band_rect, Color(sky_tint.r, sky_tint.g, sky_tint.b, band_alpha), true)


func _draw_lamp_glow(is_night: bool) -> void:
	if _sky_rect.size.x <= 4.0 or _sky_rect.size.y <= 4.0:
		return

	var center: Vector2 = Vector2(
		_sky_rect.position.x + _sky_rect.size.x * 0.84,
		_sky_rect.position.y + _sky_rect.size.y * 0.34
	)
	var base_r: float = clampf(minf(_sky_rect.size.x * 0.30, _sky_rect.size.y * 0.92), 48.0, 185.0)
	var max_r: float = base_r * _lamp_radius_scale

	var lamp_col: Color = PaletteScript.NIGHT["lamp"]
	var pos_col: Color = _palette_color("positive")
	var cream_col: Color = PaletteScript.DAY["bg"]
	var strength: float = _lamp_alpha * (1.12 if is_night else 0.95)

	if _halo_tex != null:
		# The painted halo's soft core and rays fill about 40% of the picture: scale it so the glow matches
		# the old ring stack, and let it shrink and fade exactly like before.
		var hs: float = max_r * 2.4
		var halo_a: float = clampf(strength * (0.85 if is_night else 0.62), 0.0, 1.0)
		var halo_tint: Color = Color(1.0, 0.97, 0.90, halo_a) if is_night else Color(1.0, 0.92, 0.78, halo_a)
		draw_texture_rect(_halo_tex, Rect2(center - Vector2(hs, hs) * 0.5, Vector2(hs, hs)), false, halo_tint)
		return

	var ring_radii: Array[float] = [1.0, 0.76, 0.54, 0.35, 0.20, 0.09]
	var ring_alphas: Array[float] = [0.09, 0.13, 0.18, 0.24, 0.34, 0.48]
	var ring_colors: Array[Color] = [
		lamp_col.lerp(pos_col, 0.24),
		lamp_col.lerp(pos_col, 0.12),
		lamp_col,
		lamp_col.lerp(cream_col, 0.22),
		lamp_col.lerp(cream_col, 0.48),
		cream_col,
	]

	for i: int in range(ring_radii.size()):
		var col: Color = ring_colors[i]
		var a: float = clampf(ring_alphas[i] * strength, 0.0, 0.85)
		if a > 0.003:
			draw_circle(center, max_r * ring_radii[i], Color(col.r, col.g, col.b, a))


func _draw_stars(is_night: bool) -> void:
	if _stars.is_empty():
		return

	var lamp_col: Color = PaletteScript.NIGHT["lamp"]
	var cream_col: Color = PaletteScript.DAY["bg"]
	var ivory_col: Color = PaletteScript.NIGHT["text"]
	var sky_tint_col: Color = lamp_col.lerp(PaletteScript.BLANKETS[3], 0.22)
	var star_palette: Array[Color] = [lamp_col, cream_col, ivory_col, sky_tint_col]
	var night_bg: Color = PaletteScript.NIGHT["bg"]

	for star: _Star in _stars:
		if star.alpha <= 0.01:
			continue
		var r_outer: float = star.radius * star.star_scale
		if r_outer < 1.2:
			continue
		var r_inner: float = r_outer * 0.27
		var base_col: Color = star_palette[star.tint_index % star_palette.size()]
		var halo_alpha: float = star.alpha * (0.24 if is_night else 0.18)

		if not is_night:
			# Subtle dusk backing keeps bright stars crisp against warm cream day skies.
			draw_circle(star.pos, r_outer * 1.05, Color(night_bg.r, night_bg.g, night_bg.b, star.alpha * 0.10))
		if not _star_texs.is_empty():
			# Painted glowing star (its star body is ~55% of the picture, so 3.6 r matches the old 2 r star).
			var tex: Texture2D = _star_texs[(star.tint_index + (1 if star.radius >= 7.8 else 0)) % _star_texs.size()]
			var ss: float = r_outer * 3.6
			var tint: Color = base_col.lerp(Color.WHITE, 0.55)
			draw_texture_rect(tex, Rect2(star.pos - Vector2(ss, ss) * 0.5, Vector2(ss, ss)), false,
				Color(tint.r, tint.g, tint.b, star.alpha))
			continue
		draw_circle(star.pos, r_outer * 1.15, Color(lamp_col.r, lamp_col.g, lamp_col.b, halo_alpha))
		var pts: PackedVector2Array = _four_point_star(star.pos, r_outer, r_inner)
		draw_colored_polygon(pts, Color(base_col.r, base_col.g, base_col.b, star.alpha))


func _draw_z_particles(is_night: bool) -> void:
	var font: Font = ThemeDB.fallback_font
	var lamp_col: Color = PaletteScript.NIGHT["lamp"]
	var night_text: Color = PaletteScript.NIGHT["text"]
	var night_bg: Color = PaletteScript.NIGHT["bg"]
	var day_bg: Color = PaletteScript.DAY["bg"]
	var day_text: Color = PaletteScript.DAY["text"]

	var fill_base: Color = lamp_col.lerp(night_text, 0.35) if is_night else day_bg
	var outline_base: Color = night_bg.darkened(0.25) if is_night else day_text

	for zp: _ZParticle in _z_particles:
		var p: float = clampf(zp.age / maxf(zp.life, 0.01), 0.0, 1.0)
		var fade_in: float = clampf(p / 0.20, 0.0, 1.0)
		var fade_out: float = clampf((1.0 - p) / 0.38, 0.0, 1.0)
		var alpha: float = minf(fade_in, fade_out) * (0.92 if is_night else 0.88)
		if alpha <= 0.01:
			continue

		var ease_rise: float = 1.0 - pow(1.0 - p, 1.4)
		var px: float = zp.origin.x + zp.drift_x * p + sin(p * TAU * 0.85 + zp.sway_phase) * zp.sway_amp
		var py: float = zp.origin.y - zp.rise_dist * ease_rise
		var draw_pos: Vector2 = Vector2(px, py)
		var fill_col: Color = Color(fill_base.r, fill_base.g, fill_base.b, alpha)
		var outline_col: Color = Color(outline_base.r, outline_base.g, outline_base.b, alpha * 0.85)

		if not _zzz_texs.is_empty():
			# Painted "zzz" (one picture stands for one letter, so it is drawn a little larger than the glyph):
			# zzz_1 for "z", zzz_2 for "Z"; same rise, sway, growth and fade.
			var ztex: Texture2D = _zzz_texs[(1 if zp.glyph == "Z" else 0) % _zzz_texs.size()]
			var zsz: Vector2 = ztex.get_size()
			var zh: float = lerpf(zp.size_start, zp.size_end, p) * 1.7
			var zw: float = zh * zsz.x / maxf(zsz.y, 1.0)
			var zrect: Rect2 = Rect2(draw_pos - Vector2(zw * 0.2, zh), Vector2(zw, zh))
			# A soft dark copy behind keeps the pale letters readable on the dimmed day room.
			var back_a: float = alpha * (0.55 if is_night else 0.45)
			draw_texture_rect(ztex, Rect2(zrect.position + Vector2(1.5, 2.0), zrect.size), false,
				Color(outline_base.r, outline_base.g, outline_base.b, back_a))
			draw_texture_rect(ztex, zrect, false, Color(1.0, 1.0, 1.0, alpha))
			continue

		if font != null:
			var font_size: int = maxi(10, roundi(lerpf(zp.size_start, zp.size_end, p)))
			draw_string_outline(font, draw_pos, zp.glyph, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size, 3, outline_col)
			draw_string(font, draw_pos, zp.glyph, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size, fill_col)
		else:
			var s: float = lerpf(zp.size_start, zp.size_end, p) * 0.45
			var z_pts: PackedVector2Array = PackedVector2Array([
				draw_pos + Vector2(-s * 0.5, -s * 0.5),
				draw_pos + Vector2(s * 0.5, -s * 0.5),
				draw_pos + Vector2(-s * 0.5, s * 0.5),
				draw_pos + Vector2(s * 0.5, s * 0.5),
			])
			draw_polyline(z_pts, fill_col, 2.0, true)


func _four_point_star(center: Vector2, outer_r: float, inner_r: float) -> PackedVector2Array:
	var pts: PackedVector2Array = PackedVector2Array()
	pts.resize(8)
	for i: int in range(8):
		var ang: float = float(i) * (PI * 0.25) - PI * 0.5
		var r: float = outer_r if (i % 2 == 0) else inner_r
		pts[i] = center + Vector2(cos(ang) * r, sin(ang) * r)
	return pts


# --- Palette / settings helpers --------------------------------------------------------------

func _on_theme_changed(_is_night: bool) -> void:
	if _active:
		queue_redraw()


func _should_reduce_motion() -> bool:
	if not is_inside_tree():
		return false
	var sm: Node = get_node_or_null("/root/SaveManager")
	if sm != null and sm.has_method("get_value"):
		return bool(sm.call("get_value", "settings.reduce_motion", false))
	return false


func _get_palette() -> Node:
	if not is_inside_tree():
		return null
	return get_node_or_null("/root/Palette")


func _is_night_mode() -> bool:
	var palette_node: Node = _get_palette()
	if palette_node != null and palette_node.has_method("is_night"):
		return bool(palette_node.call("is_night"))
	return false


func _palette_color(key: String) -> Color:
	var palette_node: Node = _get_palette()
	if palette_node != null and palette_node.has_method("color"):
		var col: Variant = palette_node.call("color", key)
		if col is Color:
			return col as Color
	if PaletteScript.DAY.has(key):
		return PaletteScript.DAY[key]
	if PaletteScript.NIGHT.has(key):
		return PaletteScript.NIGHT[key]
	return PaletteScript.DAY["bg"]
