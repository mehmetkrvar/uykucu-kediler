class_name RoomEffects
extends Control

## Day 16: subtle ambient room effects drawn over the board floor (below cats).
## Supports dust, pollen, light_beam, snow, wave_light, gull_shadow, sakura.
## &"" / &"steam" / unknown effects draw nothing and do not run _process.
## Pure draw_* rendering kept strictly inside board_rect, alpha <= 0.35, <= 14 particles,
## deterministic per setup, softer at night, and static faint frame under reduce_motion.

const RoomThemeScript = preload("res://scripts/core/room_theme.gd")
const PaletteScript = preload("res://scripts/autoload/palette.gd")

const MAX_ALPHA: float = 0.35
const MAX_PARTICLES: int = 14
const NIGHT_ALPHA_SCALE: float = 0.68
const REDUCE_MOTION_ALPHA_SCALE: float = 0.68

const FNV_OFFSET_BASIS: int = 2166136261
const FNV_PRIME: int = 16777619
const MASK_32: int = 0xFFFFFFFF

const GULL_PERIOD_MIN: float = 9.0
const GULL_PERIOD_MAX: float = 14.0
const GULL_PASS_DURATION: float = 2.8

const _KIND_DEFAULT: int = 0
const _KIND_BUTTERFLY: int = 1
const _KIND_SNOW_STAR: int = 2
const _KIND_GLINT: int = 3


class _Particle:
	extends RefCounted

	var pos: Vector2 = Vector2.ZERO
	var base_pos: Vector2 = Vector2.ZERO
	var vel: Vector2 = Vector2.ZERO
	var aux: Vector2 = Vector2.ZERO
	var radius: float = 4.0
	var phase: float = 0.0
	var freq: float = 1.0
	var amp: float = 0.0
	var angle: float = 0.0
	var rot_speed: float = 0.0
	var alpha_scale: float = 1.0
	var tint_mix: float = 0.0
	var kind: int = 0


const REDRAW_STEP_SEC: float = 1.0 / 30.0
var _effect: StringName = RoomThemeScript.EFFECT_NONE
var _board_rect: Rect2 = Rect2()
var _cell_size: float = 0.0
var _time: float = 0.0
var _redraw_accum: float = 0.0
var _particles: Array[_Particle] = []

var _gull_period: float = 11.2
var _gull_active: bool = false
var _gull_pos: Vector2 = Vector2.ZERO
var _gull_angle: float = 0.0
var _gull_u: float = 0.0
var _gull_alpha_env: float = 0.0
var _gull_scale: float = 1.0
var _gull_flap_phase: float = 0.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	clip_contents = false
	set_process(false)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sync_processing()
	queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_ENTER_TREE:
		# Connect here (not in _ready) so a node that leaves and re-enters the tree reconnects.
		_connect_palette()
		_sync_processing()
		queue_redraw()
	elif what == NOTIFICATION_VISIBILITY_CHANGED:
		_sync_processing()
		if _effect != RoomThemeScript.EFFECT_NONE and is_visible_in_tree():
			queue_redraw()
	elif what == NOTIFICATION_EXIT_TREE:
		set_process(false)
		_disconnect_palette()


func setup(effect: StringName, board_rect: Rect2, cell_size: float) -> void:
	_time = 0.0
	_particles.clear()
	_gull_active = false
	_gull_alpha_env = 0.0

	if not _is_supported_effect(effect):
		_effect = RoomThemeScript.EFFECT_NONE
		_board_rect = Rect2()
		_cell_size = 0.0
		_sync_processing()
		queue_redraw()
		return

	_effect = effect
	_board_rect = board_rect
	_cell_size = maxf(cell_size, 0.0)
	if _has_valid_bounds():
		_seed_and_spawn()
	_sync_processing()
	queue_redraw()


func current_effect() -> StringName:
	return _effect


func is_running() -> bool:
	return _should_animate() and is_processing()


func debug_particle_positions() -> PackedVector2Array:
	var out: PackedVector2Array = PackedVector2Array()
	if _effect == RoomThemeScript.EFFECT_NONE or not _has_valid_bounds():
		return out
	for p: _Particle in _particles:
		out.append(p.pos)
	if _effect == RoomThemeScript.EFFECT_GULL_SHADOW:
		if _should_reduce_motion():
			out.append(_static_gull_pos())
		elif _gull_active:
			out.append(_gull_pos)
	return out


func _process(delta: float) -> void:
	if not _should_animate():
		_sync_processing()
		if _effect != RoomThemeScript.EFFECT_NONE and _has_valid_bounds():
			queue_redraw()
		return
	var dt: float = clampf(delta, 0.0, 0.1)
	if dt <= 0.0:
		return
	_time += dt
	_advance(dt)
	_redraw_accum += dt
	if _redraw_accum >= REDRAW_STEP_SEC:
		_redraw_accum = 0.0
		queue_redraw()


# --- Lifecycle & Helpers ----------------------------------------------------------------------

func _is_supported_effect(effect: StringName) -> bool:
	match effect:
		RoomThemeScript.EFFECT_DUST, \
		RoomThemeScript.EFFECT_POLLEN, \
		RoomThemeScript.EFFECT_LIGHT_BEAM, \
		RoomThemeScript.EFFECT_SNOW, \
		RoomThemeScript.EFFECT_WAVE_LIGHT, \
		RoomThemeScript.EFFECT_GULL_SHADOW, \
		RoomThemeScript.EFFECT_SAKURA:
			return true
	return false


func _has_valid_bounds() -> bool:
	return _board_rect.size.x > 0.0 and _board_rect.size.y > 0.0 and _cell_size > 0.0


func _should_animate() -> bool:
	if _effect == RoomThemeScript.EFFECT_NONE:
		return false
	if not _has_valid_bounds():
		return false
	if not is_inside_tree() or not is_visible_in_tree():
		return false
	if _should_reduce_motion():
		return false
	return true


func _sync_processing() -> void:
	set_process(_should_animate())


func _unit() -> float:
	return clampf(_cell_size, 28.0, 140.0)


func _rect_insets() -> Vector2:
	var ix: float = minf(maxf(_cell_size * 0.06, 1.5), _board_rect.size.x * 0.12)
	var iy: float = minf(maxf(_cell_size * 0.06, 1.5), _board_rect.size.y * 0.12)
	return Vector2(ix, iy)


func _wrap_in_rect(pt: Vector2) -> Vector2:
	var inset: Vector2 = _rect_insets()
	var min_x: float = _board_rect.position.x + inset.x
	var min_y: float = _board_rect.position.y + inset.y
	var max_x: float = _board_rect.end.x - inset.x
	var max_y: float = _board_rect.end.y - inset.y
	var span_x: float = maxf(max_x - min_x, 0.001)
	var span_y: float = maxf(max_y - min_y, 0.001)
	var wx: float = min_x + fposmod(pt.x - min_x, span_x)
	var wy: float = min_y + fposmod(pt.y - min_y, span_y)
	return Vector2(
		clampf(wx, min_x, max_x),
		clampf(wy, min_y, max_y)
	)


func _clamp_in_rect(pt: Vector2) -> Vector2:
	var inset: Vector2 = _rect_insets()
	var min_x: float = _board_rect.position.x + inset.x
	var min_y: float = _board_rect.position.y + inset.y
	var max_x: float = _board_rect.end.x - inset.x
	var max_y: float = _board_rect.end.y - inset.y
	if max_x < min_x:
		max_x = min_x
	if max_y < min_y:
		max_y = min_y
	return Vector2(clampf(pt.x, min_x, max_x), clampf(pt.y, min_y, max_y))


func _edge_fade(pt: Vector2) -> float:
	var inset: Vector2 = _rect_insets()
	var band_x: float = minf(maxf(_unit() * 0.42, 14.0), _board_rect.size.x * 0.16)
	var band_y: float = minf(maxf(_unit() * 0.42, 14.0), _board_rect.size.y * 0.16)
	var dx: float = minf(
		pt.x - (_board_rect.position.x + inset.x),
		(_board_rect.end.x - inset.x) - pt.x
	)
	var dy: float = minf(
		pt.y - (_board_rect.position.y + inset.y),
		(_board_rect.end.y - inset.y) - pt.y
	)
	var fx: float = smoothstep(0.0, maxf(band_x, 0.001), dx)
	var fy: float = smoothstep(0.0, maxf(band_y, 0.001), dy)
	return fx * fy


func _with_alpha(col: Color, alpha: float) -> Color:
	return Color(col.r, col.g, col.b, clampf(alpha, 0.0, MAX_ALPHA))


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


func _on_theme_changed(_is_night: bool) -> void:
	queue_redraw()


func _is_night_mode() -> bool:
	var palette_node: Node = _get_palette()
	if palette_node != null and palette_node.has_method("is_night"):
		return bool(palette_node.call("is_night"))
	return false


func _palette_color(key: String, fallback: Color) -> Color:
	var palette_node: Node = _get_palette()
	if palette_node != null and palette_node.has_method("color"):
		return palette_node.call("color", key) as Color
	return fallback


func _lamp_color() -> Color:
	return PaletteScript.NIGHT["lamp"]


func _outline_color() -> Color:
	return PaletteScript.DAY["text"]


func _should_reduce_motion() -> bool:
	if not is_inside_tree():
		return false
	var sm: Node = get_node_or_null("/root/SaveManager")
	if sm != null and sm.has_method("get_value"):
		return bool(sm.call("get_value", "settings.reduce_motion", false))
	return false


# --- Deterministic Spawning -------------------------------------------------------------------

func _seed_and_spawn() -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = _fnv1a_32("room_effects|" + String(_effect))
	var u: float = _unit()
	var speed_scale: float = u / 80.0

	match _effect:
		RoomThemeScript.EFFECT_DUST:
			_spawn_dust(rng, u, speed_scale)
		RoomThemeScript.EFFECT_POLLEN:
			_spawn_pollen(rng, u, speed_scale)
		RoomThemeScript.EFFECT_LIGHT_BEAM:
			_spawn_light_beam(rng, u)
		RoomThemeScript.EFFECT_SNOW:
			_spawn_snow(rng, u, speed_scale)
		RoomThemeScript.EFFECT_WAVE_LIGHT:
			_spawn_wave_light(rng, u, speed_scale)
		RoomThemeScript.EFFECT_GULL_SHADOW:
			_spawn_gull_shadow(rng, u, speed_scale)
		RoomThemeScript.EFFECT_SAKURA:
			_spawn_sakura(rng, u, speed_scale)

	if _particles.size() > MAX_PARTICLES:
		_particles.resize(MAX_PARTICLES)


func _spawn_dust(rng: RandomNumberGenerator, u: float, speed_scale: float) -> void:
	var count: int = 10
	for i: int in range(count):
		var p: _Particle = _Particle.new()
		var t: float = (float(i) + rng.randf_range(0.15, 0.85)) / float(count)
		var ny: float = clampf(t, 0.08, 0.92)
		var band_cx: float = lerpf(0.28, 0.74, ny)
		var nx: float
		if i < 7:
			nx = clampf(band_cx + rng.randf_range(-0.18, 0.18), 0.08, 0.92)
		else:
			nx = rng.randf_range(0.10, 0.90)
		p.pos = _clamp_in_rect(Vector2(
			_board_rect.position.x + nx * _board_rect.size.x,
			_board_rect.position.y + ny * _board_rect.size.y
		))
		p.vel = Vector2(
			rng.randf_range(3.5, 8.5) * speed_scale,
			rng.randf_range(-5.5, -2.0) * speed_scale
		)
		p.radius = clampf(u * rng.randf_range(0.024, 0.048), 1.5, 5.2)
		p.phase = rng.randf_range(0.0, TAU)
		p.freq = rng.randf_range(0.7, 1.5)
		p.amp = rng.randf_range(2.5, 6.0) * speed_scale
		p.alpha_scale = rng.randf_range(0.72, 1.0)
		p.tint_mix = rng.randf_range(0.0, 1.0)
		_particles.append(p)


func _spawn_pollen(rng: RandomNumberGenerator, u: float, speed_scale: float) -> void:
	# 2 small butterflies on gentle Lissajous curves strictly inside board_rect.
	var centers: Array[Vector2] = [Vector2(0.34, 0.34), Vector2(0.66, 0.64)]
	var radii: Array[Vector2] = [Vector2(0.16, 0.13), Vector2(0.15, 0.12)]
	for i: int in range(2):
		var bf: _Particle = _Particle.new()
		bf.kind = _KIND_BUTTERFLY
		bf.base_pos = Vector2(
			_board_rect.position.x + centers[i].x * _board_rect.size.x,
			_board_rect.position.y + centers[i].y * _board_rect.size.y
		)
		bf.aux = Vector2(
			_board_rect.size.x * radii[i].x,
			_board_rect.size.y * radii[i].y
		)
		bf.radius = clampf(u * rng.randf_range(0.145, 0.185), 7.5, 20.0)
		bf.phase = rng.randf_range(0.0, TAU)
		bf.freq = rng.randf_range(0.34, 0.48)
		bf.rot_speed = rng.randf_range(6.0, 8.2) # wing flap rate
		bf.alpha_scale = rng.randf_range(0.88, 1.0)
		bf.tint_mix = float(i)
		_update_butterfly(bf)
		_particles.append(bf)

	# 8 floating golden pollen specks.
	var dot_count: int = 8
	for i: int in range(dot_count):
		var p: _Particle = _Particle.new()
		p.kind = _KIND_DEFAULT
		var nx: float = rng.randf_range(0.09, 0.91)
		var ny: float = (float(i) + rng.randf_range(0.2, 0.8)) / float(dot_count)
		ny = clampf(ny, 0.09, 0.91)
		p.pos = _clamp_in_rect(Vector2(
			_board_rect.position.x + nx * _board_rect.size.x,
			_board_rect.position.y + ny * _board_rect.size.y
		))
		p.vel = Vector2(
			rng.randf_range(6.0, 12.5) * speed_scale,
			rng.randf_range(-4.5, 3.0) * speed_scale
		)
		p.radius = clampf(u * rng.randf_range(0.024, 0.042), 1.4, 4.5)
		p.phase = rng.randf_range(0.0, TAU)
		p.freq = rng.randf_range(0.9, 1.8)
		p.amp = rng.randf_range(4.0, 8.5) * speed_scale
		p.alpha_scale = rng.randf_range(0.70, 1.0)
		p.tint_mix = rng.randf_range(0.0, 1.0)
		_particles.append(p)


func _spawn_light_beam(rng: RandomNumberGenerator, u: float) -> void:
	# 4 dust motes drifting inside the slanted attic roof-window light shaft.
	var count: int = 4
	for i: int in range(count):
		var p: _Particle = _Particle.new()
		var t_along: float = clampf((float(i) + rng.randf_range(0.2, 0.8)) / float(count), 0.12, 0.88)
		var lat: float = rng.randf_range(-0.65, 0.65)
		p.base_pos = Vector2(lat, t_along)
		p.vel = Vector2(0.0, rng.randf_range(0.022, 0.042)) # normalized progress/sec down beam
		p.radius = clampf(u * rng.randf_range(0.030, 0.052), 1.8, 5.6)
		p.phase = rng.randf_range(0.0, TAU)
		p.freq = rng.randf_range(0.6, 1.2)
		p.amp = rng.randf_range(0.10, 0.22)
		p.alpha_scale = rng.randf_range(0.78, 1.0)
		p.tint_mix = rng.randf_range(0.0, 1.0)
		_update_beam_mote(p)
		_particles.append(p)


func _spawn_snow(rng: RandomNumberGenerator, u: float, speed_scale: float) -> void:
	var count: int = 10
	for i: int in range(count):
		var p: _Particle = _Particle.new()
		p.kind = _KIND_SNOW_STAR if (i < 6) else _KIND_DEFAULT
		var nx: float = (float(i) + rng.randf_range(0.15, 0.85)) / float(count)
		var ny: float = rng.randf_range(0.09, 0.91)
		p.pos = _clamp_in_rect(Vector2(
			_board_rect.position.x + clampf(nx, 0.08, 0.92) * _board_rect.size.x,
			_board_rect.position.y + ny * _board_rect.size.y
		))
		p.vel = Vector2(
			rng.randf_range(-4.0, 5.5) * speed_scale,
			rng.randf_range(10.0, 19.0) * speed_scale
		)
		if p.kind == _KIND_SNOW_STAR:
			p.radius = clampf(u * rng.randf_range(0.058, 0.088), 3.0, 9.6)
		else:
			p.radius = clampf(u * rng.randf_range(0.032, 0.050), 1.8, 5.2)
		p.phase = rng.randf_range(0.0, TAU)
		p.freq = rng.randf_range(0.8, 1.5)
		p.amp = rng.randf_range(7.0, 14.0) * speed_scale
		p.angle = rng.randf_range(0.0, TAU)
		p.rot_speed = rng.randf_range(-0.65, 0.65)
		p.alpha_scale = rng.randf_range(0.75, 1.0)
		_particles.append(p)


func _spawn_wave_light(rng: RandomNumberGenerator, u: float, speed_scale: float) -> void:
	var count: int = 6
	for i: int in range(count):
		var p: _Particle = _Particle.new()
		var ny: float = (float(i) + rng.randf_range(0.22, 0.78)) / float(count)
		var nx: float = rng.randf_range(0.14, 0.86)
		p.pos = _clamp_in_rect(Vector2(
			_board_rect.position.x + nx * _board_rect.size.x,
			_board_rect.position.y + clampf(ny, 0.12, 0.88) * _board_rect.size.y
		))
		p.vel = Vector2(
			rng.randf_range(13.0, 22.0) * speed_scale,
			rng.randf_range(-2.5, 2.5) * speed_scale
		)
		var rip_len: float = clampf(u * rng.randf_range(0.95, 1.45), 42.0, minf(175.0, _board_rect.size.x * 0.44))
		var rip_thick: float = clampf(u * rng.randf_range(0.042, 0.068), 2.2, 7.6)
		p.aux = Vector2(rip_len, rip_thick)
		p.radius = rip_thick
		p.angle = rng.randf_range(-0.22, -0.08)
		p.phase = rng.randf_range(0.0, TAU)
		p.freq = rng.randf_range(0.9, 1.5)
		p.amp = rng.randf_range(3.5, 7.0) * speed_scale
		p.alpha_scale = rng.randf_range(0.76, 1.0)
		p.tint_mix = rng.randf_range(0.0, 1.0)
		_particles.append(p)


func _spawn_gull_shadow(rng: RandomNumberGenerator, u: float, speed_scale: float) -> void:
	_gull_period = rng.randf_range(GULL_PERIOD_MIN, GULL_PERIOD_MAX)
	_gull_scale = rng.randf_range(0.92, 1.08)
	_gull_flap_phase = rng.randf_range(0.0, TAU)
	_update_gull()

	# 4 subtle Bosphorus light glints so Istanbul Balcony breathes softly between gull passes.
	var glint_count: int = 4
	for i: int in range(glint_count):
		var p: _Particle = _Particle.new()
		p.kind = _KIND_GLINT
		var nx: float = (float(i) + rng.randf_range(0.2, 0.8)) / float(glint_count)
		var ny: float = rng.randf_range(0.14, 0.86)
		p.pos = _clamp_in_rect(Vector2(
			_board_rect.position.x + clampf(nx, 0.10, 0.90) * _board_rect.size.x,
			_board_rect.position.y + ny * _board_rect.size.y
		))
		p.vel = Vector2(
			rng.randf_range(3.5, 7.5) * speed_scale,
			rng.randf_range(-2.0, 2.0) * speed_scale
		)
		p.radius = clampf(u * rng.randf_range(0.032, 0.052), 1.8, 5.6)
		p.phase = rng.randf_range(0.0, TAU)
		p.freq = rng.randf_range(1.1, 2.0)
		p.amp = rng.randf_range(2.0, 4.5) * speed_scale
		p.alpha_scale = rng.randf_range(0.70, 1.0)
		_particles.append(p)


func _spawn_sakura(rng: RandomNumberGenerator, u: float, speed_scale: float) -> void:
	# 7 pink cherry blossom petals (contract: 5-8 falling and swaying).
	var count: int = 7
	for i: int in range(count):
		var p: _Particle = _Particle.new()
		var nx: float = (float(i) + rng.randf_range(0.18, 0.82)) / float(count)
		var ny: float = rng.randf_range(0.10, 0.90)
		p.pos = _clamp_in_rect(Vector2(
			_board_rect.position.x + clampf(nx, 0.09, 0.91) * _board_rect.size.x,
			_board_rect.position.y + ny * _board_rect.size.y
		))
		p.vel = Vector2(
			rng.randf_range(5.5, 11.5) * speed_scale,
			rng.randf_range(12.0, 21.0) * speed_scale
		)
		p.radius = clampf(u * rng.randf_range(0.115, 0.165), 5.6, 17.5)
		p.phase = rng.randf_range(0.0, TAU)
		p.freq = rng.randf_range(1.0, 1.8)
		p.amp = rng.randf_range(10.0, 19.0) * speed_scale
		p.angle = rng.randf_range(0.0, TAU)
		p.rot_speed = rng.randf_range(-1.3, 1.3)
		p.alpha_scale = rng.randf_range(0.78, 1.0)
		p.tint_mix = rng.randf_range(0.0, 1.0)
		_particles.append(p)


# --- Simulation -------------------------------------------------------------------------------

func _advance(dt: float) -> void:
	match _effect:
		RoomThemeScript.EFFECT_DUST:
			for p: _Particle in _particles:
				var sx: float = cos(_time * p.freq + p.phase) * p.amp
				var sy: float = sin(_time * p.freq * 0.75 + p.phase) * p.amp * 0.45
				p.pos = _wrap_in_rect(p.pos + Vector2(p.vel.x + sx, p.vel.y + sy) * dt)
		RoomThemeScript.EFFECT_POLLEN:
			for p: _Particle in _particles:
				if p.kind == _KIND_BUTTERFLY:
					_update_butterfly(p)
				else:
					var sx: float = sin(_time * p.freq * 0.8 + p.phase) * p.amp * 0.55
					var sy: float = cos(_time * p.freq + p.phase) * p.amp
					p.pos = _wrap_in_rect(p.pos + Vector2(p.vel.x + sx, p.vel.y + sy) * dt)
		RoomThemeScript.EFFECT_LIGHT_BEAM:
			for p: _Particle in _particles:
				p.base_pos.y = fposmod(p.base_pos.y + p.vel.y * dt, 1.0)
				_update_beam_mote(p)
		RoomThemeScript.EFFECT_SNOW:
			for p: _Particle in _particles:
				var sway_vx: float = cos(_time * p.freq + p.phase) * p.amp
				p.pos = _wrap_in_rect(p.pos + Vector2(p.vel.x + sway_vx, p.vel.y) * dt)
				p.angle = wrapf(p.angle + p.rot_speed * dt, 0.0, TAU)
		RoomThemeScript.EFFECT_WAVE_LIGHT:
			for p: _Particle in _particles:
				var bob_vy: float = cos(_time * p.freq + p.phase) * p.amp
				p.pos = _wrap_in_rect(p.pos + Vector2(p.vel.x, p.vel.y + bob_vy) * dt)
		RoomThemeScript.EFFECT_GULL_SHADOW:
			_update_gull()
			for p: _Particle in _particles:
				var sy: float = cos(_time * p.freq + p.phase) * p.amp
				p.pos = _wrap_in_rect(p.pos + Vector2(p.vel.x, p.vel.y + sy) * dt)
		RoomThemeScript.EFFECT_SAKURA:
			for p: _Particle in _particles:
				var sway_vx: float = cos(_time * p.freq + p.phase) * p.amp
				var lift_vy: float = sin(_time * p.freq * 1.4 + p.phase) * p.amp * 0.22
				p.pos = _wrap_in_rect(p.pos + Vector2(p.vel.x + sway_vx, p.vel.y + lift_vy) * dt)
				p.angle = wrapf(p.angle + p.rot_speed * dt, 0.0, TAU)


func _update_butterfly(p: _Particle) -> void:
	var t_ang: float = _time * p.freq + p.phase
	var bx: float = p.base_pos.x + sin(t_ang) * p.aux.x
	var by: float = p.base_pos.y + sin(t_ang * 2.0 + 0.6) * p.aux.y
	var dx: float = cos(t_ang) * p.aux.x * p.freq
	var dy: float = cos(t_ang * 2.0 + 0.6) * p.aux.y * p.freq * 2.0
	p.pos = _clamp_in_rect(Vector2(bx, by))
	if dx * dx + dy * dy > 0.0001:
		p.angle = atan2(dy, dx)


func _update_beam_mote(p: _Particle) -> void:
	var t_along: float = clampf(p.base_pos.y, 0.0, 1.0)
	var lat: float = clampf(p.base_pos.x + sin(_time * p.freq + p.phase) * p.amp, -0.88, 0.88)
	var left_nx: float = lerpf(0.56, 0.08, t_along)
	var right_nx: float = lerpf(0.86, 0.56, t_along)
	var nx: float = lerpf(left_nx, right_nx, 0.5 + lat * 0.46)
	var pt: Vector2 = Vector2(
		_board_rect.position.x + nx * _board_rect.size.x,
		_board_rect.position.y + t_along * _board_rect.size.y
	)
	p.pos = _clamp_in_rect(pt)


func _static_gull_pos() -> Vector2:
	return _clamp_in_rect(Vector2(
		_board_rect.position.x + _board_rect.size.x * 0.56,
		_board_rect.position.y + _board_rect.size.y * 0.34
	))


func _update_gull() -> void:
	if not _has_valid_bounds():
		_gull_active = false
		return
	var cycle_t: float = fposmod(_time, _gull_period)
	if cycle_t > GULL_PASS_DURATION:
		_gull_active = false
		_gull_alpha_env = 0.0
		return
	var pass_idx: int = int(floorf(_time / _gull_period))
	var u: float = clampf(cycle_t / GULL_PASS_DURATION, 0.0, 1.0)
	_gull_u = u

	var inset: Vector2 = _rect_insets()
	var left_x: float = _board_rect.position.x + inset.x
	var right_x: float = _board_rect.end.x - inset.x
	var top_y: float = _board_rect.position.y + inset.y
	var span_y: float = maxf(_board_rect.size.y - inset.y * 2.0, 1.0)

	var start_pt: Vector2
	var end_pt: Vector2
	match posmod(pass_idx, 3):
		0:
			start_pt = Vector2(left_x, top_y + span_y * 0.62)
			end_pt = Vector2(right_x, top_y + span_y * 0.18)
		1:
			start_pt = Vector2(right_x, top_y + span_y * 0.24)
			end_pt = Vector2(left_x, top_y + span_y * 0.70)
		_:
			start_pt = Vector2(left_x, top_y + span_y * 0.22)
			end_pt = Vector2(right_x, top_y + span_y * 0.56)

	var arc_lift: float = sin(u * PI) * minf(_board_rect.size.y * 0.06, _unit() * 0.35)
	_gull_pos = _clamp_in_rect(start_pt.lerp(end_pt, u) + Vector2(0.0, -arc_lift))
	var dir_vec: Vector2 = end_pt - start_pt
	_gull_angle = atan2(dir_vec.y, dir_vec.x)
	var fade_in: float = smoothstep(0.0, 0.18, u)
	var fade_out: float = 1.0 - smoothstep(0.82, 1.0, u)
	_gull_alpha_env = fade_in * fade_out
	_gull_active = true


# --- Rendering --------------------------------------------------------------------------------

func _draw() -> void:
	if _effect == RoomThemeScript.EFFECT_NONE or not _has_valid_bounds():
		return

	var is_night: bool = _is_night_mode()
	var reduced: bool = _should_reduce_motion()

	match _effect:
		RoomThemeScript.EFFECT_DUST:
			_draw_dust(is_night, reduced)
		RoomThemeScript.EFFECT_POLLEN:
			_draw_pollen(is_night, reduced)
		RoomThemeScript.EFFECT_LIGHT_BEAM:
			_draw_light_beam(is_night, reduced)
		RoomThemeScript.EFFECT_SNOW:
			_draw_snow(is_night, reduced)
		RoomThemeScript.EFFECT_WAVE_LIGHT:
			_draw_wave_light(is_night, reduced)
		RoomThemeScript.EFFECT_GULL_SHADOW:
			_draw_gull_shadow(is_night, reduced)
		RoomThemeScript.EFFECT_SAKURA:
			_draw_sakura(is_night, reduced)


func _draw_dust(is_night: bool, reduced: bool) -> void:
	var lamp: Color = _lamp_color()
	var warm_cream: Color = _palette_color("bg", PaletteScript.DAY["bg"]).lerp(lamp, 0.42)
	var band_col: Color = lamp if is_night else warm_cream
	var mote_col: Color = lamp.lightened(0.18) if is_night else Color("#FFF8E3").lerp(lamp, 0.25)
	var mult: float = (NIGHT_ALPHA_SCALE if is_night else 1.0) * (REDUCE_MOTION_ALPHA_SCALE if reduced else 1.0)

	# Faint diagonal light band from upper-left toward lower-right.
	var r: Rect2 = _board_rect
	var outer_band: PackedVector2Array = PackedVector2Array([
		Vector2(r.position.x + r.size.x * 0.08, r.position.y),
		Vector2(r.position.x + r.size.x * 0.48, r.position.y),
		Vector2(r.position.x + r.size.x * 0.94, r.end.y),
		Vector2(r.position.x + r.size.x * 0.54, r.end.y),
	])
	var inner_band: PackedVector2Array = PackedVector2Array([
		Vector2(r.position.x + r.size.x * 0.18, r.position.y),
		Vector2(r.position.x + r.size.x * 0.38, r.position.y),
		Vector2(r.position.x + r.size.x * 0.84, r.end.y),
		Vector2(r.position.x + r.size.x * 0.64, r.end.y),
	])
	_draw_clipped_polygon(outer_band, _with_alpha(band_col, 0.065 * mult))
	_draw_clipped_polygon(inner_band, _with_alpha(band_col, 0.055 * mult))

	var limit: int = mini(_particles.size(), 6) if reduced else _particles.size()
	for i: int in range(limit):
		var p: _Particle = _particles[i]
		var ny: float = clampf((p.pos.y - r.position.y) / maxf(r.size.y, 1.0), 0.0, 1.0)
		var nx: float = clampf((p.pos.x - r.position.x) / maxf(r.size.x, 1.0), 0.0, 1.0)
		var band_cx: float = lerpf(0.28, 0.74, ny)
		var dist_band: float = absf(nx - band_cx)
		var band_lit: float = lerpf(1.0, 0.38, smoothstep(0.10, 0.32, dist_band))
		var twinkle: float = 0.82 if reduced else (0.66 + 0.34 * sin(_time * (p.freq * 1.6) + p.phase))
		var ef: float = _edge_fade(p.pos)
		var core_a: float = 0.25 * mult * p.alpha_scale * band_lit * twinkle * ef
		var halo_a: float = core_a * 0.36
		if core_a <= 0.004:
			continue
		var col: Color = mote_col.lerp(lamp, p.tint_mix * 0.35)
		_draw_clipped_disc(p.pos, p.radius * 2.1, _with_alpha(col, halo_a), 12)
		_draw_clipped_disc(p.pos, p.radius, _with_alpha(col, core_a), 10)


func _draw_pollen(is_night: bool, reduced: bool) -> void:
	var lamp: Color = _lamp_color()
	var outline: Color = _outline_color()
	var mult: float = (NIGHT_ALPHA_SCALE if is_night else 1.0) * (REDUCE_MOTION_ALPHA_SCALE if reduced else 1.0)

	var butter: Color = PaletteScript.BLANKETS[4]
	var peach: Color = PaletteScript.BLANKETS[0]
	var pollen_col: Color = Color("#FFEBA8").lerp(lamp, 0.35 if is_night else 0.15)
	if is_night:
		butter = butter.lerp(lamp, 0.28).darkened(0.12)
		peach = peach.lerp(lamp, 0.24).darkened(0.14)

	var bf_drawn: int = 0
	var dot_drawn: int = 0
	for p: _Particle in _particles:
		if p.kind == _KIND_BUTTERFLY:
			if reduced and bf_drawn >= 1:
				continue
			bf_drawn += 1
			var flap: float = 0.85 if reduced else (0.34 + 0.66 * absf(sin(_time * p.rot_speed + p.phase)))
			var wing_col: Color = butter if p.tint_mix < 0.5 else peach
			var wing_a: float = 0.28 * mult * p.alpha_scale
			var body_a: float = 0.24 * mult * p.alpha_scale
			_draw_butterfly(p.pos, p.angle, p.radius, flap, _with_alpha(wing_col, wing_a), _with_alpha(outline, body_a))
		else:
			if reduced and dot_drawn >= 5:
				continue
			dot_drawn += 1
			var ef: float = _edge_fade(p.pos)
			var shimmer: float = 0.85 if reduced else (0.72 + 0.28 * sin(_time * 2.2 + p.phase))
			var core_a: float = 0.23 * mult * p.alpha_scale * shimmer * ef
			if core_a <= 0.004:
				continue
			_draw_clipped_disc(p.pos, p.radius * 2.0, _with_alpha(pollen_col, core_a * 0.36), 10)
			_draw_clipped_disc(p.pos, p.radius, _with_alpha(pollen_col, core_a), 10)


func _draw_butterfly(
	center: Vector2,
	ang: float,
	ws: float,
	flap: float,
	wing_col: Color,
	body_col: Color
) -> void:
	if wing_col.a <= 0.003 or ws <= 1.0:
		return
	var ca: float = cos(ang)
	var sa: float = sin(ang)
	var fy: float = clampf(flap, 0.25, 1.0)

	# 4 separate convex wing lobes (forewings + hindwings) for clean clipping and zero overlap.
	var fore_local: PackedVector2Array = PackedVector2Array([
		Vector2(0.10, 0.0),
		Vector2(0.50, -0.58 * fy),
		Vector2(0.36, -1.04 * fy),
		Vector2(-0.08, -0.96 * fy),
		Vector2(-0.22, -0.48 * fy),
		Vector2(-0.10, 0.0),
	])
	var hind_local: PackedVector2Array = PackedVector2Array([
		Vector2(-0.10, 0.0),
		Vector2(-0.22, -0.48 * fy),
		Vector2(-0.56, -0.60 * fy),
		Vector2(-0.68, -0.32 * fy),
		Vector2(-0.42, 0.0),
	])

	for side_idx: int in range(2):
		var side: float = -1.0 if side_idx == 0 else 1.0
		_draw_transformed_local_poly(center, ca, sa, ws, side, fore_local, wing_col)
		_draw_transformed_local_poly(center, ca, sa, ws, side, hind_local, _with_alpha(wing_col, wing_col.a * 0.88))

	var b0: Vector2 = center + Vector2(-0.42 * ws * ca, -0.42 * ws * sa)
	var b1: Vector2 = center + Vector2(0.38 * ws * ca, 0.38 * ws * sa)
	_draw_clipped_line(b0, b1, body_col, clampf(ws * 0.14, 1.2, 2.4))


func _draw_light_beam(is_night: bool, reduced: bool) -> void:
	var lamp: Color = _lamp_color()
	var beam_col: Color = lamp.lerp(Color("#D8E2FF"), 0.42) if is_night else Color("#FFF3CF").lerp(lamp, 0.30)
	var mote_col: Color = lamp.lightened(0.24) if is_night else Color("#FFFBEF")
	var mult: float = (NIGHT_ALPHA_SCALE if is_night else 1.0) * (REDUCE_MOTION_ALPHA_SCALE if reduced else 1.0)
	var breath: float = 0.78 if reduced else (0.76 + 0.24 * sin(_time * 0.72))

	var r: Rect2 = _board_rect
	# Wide soft outer shaft from roof skylight (upper-right to lower-left).
	var outer_shaft: PackedVector2Array = PackedVector2Array([
		Vector2(r.position.x + r.size.x * 0.54, r.position.y),
		Vector2(r.position.x + r.size.x * 0.88, r.position.y),
		Vector2(r.position.x + r.size.x * 0.60, r.end.y),
		Vector2(r.position.x + r.size.x * 0.04, r.end.y),
	])
	# Twin skylight window panes separated by a soft mullion shadow.
	var pane_left: PackedVector2Array = PackedVector2Array([
		Vector2(r.position.x + r.size.x * 0.58, r.position.y),
		Vector2(r.position.x + r.size.x * 0.70, r.position.y),
		Vector2(r.position.x + r.size.x * 0.34, r.end.y),
		Vector2(r.position.x + r.size.x * 0.12, r.end.y),
	])
	var pane_right: PackedVector2Array = PackedVector2Array([
		Vector2(r.position.x + r.size.x * 0.73, r.position.y),
		Vector2(r.position.x + r.size.x * 0.85, r.position.y),
		Vector2(r.position.x + r.size.x * 0.54, r.end.y),
		Vector2(r.position.x + r.size.x * 0.38, r.end.y),
	])

	_draw_clipped_polygon(outer_shaft, _with_alpha(beam_col, 0.065 * mult * breath))
	_draw_clipped_polygon(pane_left, _with_alpha(beam_col, 0.075 * mult * breath))
	_draw_clipped_polygon(pane_right, _with_alpha(beam_col, 0.065 * mult * breath))

	for p: _Particle in _particles:
		var env: float = sin(clampf(p.base_pos.y, 0.0, 1.0) * PI)
		var twinkle: float = 0.82 if reduced else (0.68 + 0.32 * sin(_time * 1.9 + p.phase))
		var core_a: float = 0.27 * mult * p.alpha_scale * env * twinkle * breath
		if core_a <= 0.004:
			continue
		_draw_clipped_disc(p.pos, p.radius * 2.1, _with_alpha(mote_col, core_a * 0.35), 12)
		_draw_clipped_disc(p.pos, p.radius, _with_alpha(mote_col, core_a), 10)


func _draw_snow(is_night: bool, reduced: bool) -> void:
	var lamp: Color = _lamp_color()
	var mult: float = (NIGHT_ALPHA_SCALE if is_night else 1.0) * (REDUCE_MOTION_ALPHA_SCALE if reduced else 1.0)

	# Faint warm fireplace glow from the lower-left edge of the board.
	var hearth_col: Color = Color("#FFB668").lerp(lamp, 0.42)
	var flicker: float = 0.85 if reduced else (0.85 + 0.15 * sin(_time * 1.9) * cos(_time * 1.15))
	var glow_center: Vector2 = Vector2(
		_board_rect.position.x + _board_rect.size.x * 0.04,
		_board_rect.end.y - _board_rect.size.y * 0.18
	)
	var rx: float = _board_rect.size.x * 0.50
	var ry: float = _board_rect.size.y * 0.42
	_draw_clipped_ellipse(glow_center, rx, ry, _with_alpha(hearth_col, 0.055 * mult * flicker), 22)
	_draw_clipped_ellipse(glow_center, rx * 0.66, ry * 0.66, _with_alpha(hearth_col, 0.052 * mult * flicker), 20)
	_draw_clipped_ellipse(glow_center, rx * 0.36, ry * 0.36, _with_alpha(hearth_col, 0.045 * mult * flicker), 16)

	# Slow snowflakes drifting softly across the board.
	var flake_col: Color = Color("#E6ECFF").lerp(lamp, 0.16) if is_night else Color("#FFFDF9")
	var spoke_w: float = clampf(_unit() * 0.020, 1.1, 2.3)
	var limit: int = mini(_particles.size(), 7) if reduced else _particles.size()
	for i: int in range(limit):
		var p: _Particle = _particles[i]
		var ef: float = _edge_fade(p.pos)
		var base_a: float = 0.28 * mult * p.alpha_scale * ef
		if base_a <= 0.004:
			continue
		if p.kind == _KIND_SNOW_STAR:
			_draw_clipped_disc(p.pos, p.radius * 1.35, _with_alpha(flake_col, base_a * 0.25), 12)
			var line_col: Color = _with_alpha(flake_col, base_a)
			for k: int in range(3):
				var ang: float = p.angle + float(k) * (PI / 3.0)
				var dv: Vector2 = Vector2(cos(ang), sin(ang)) * p.radius
				_draw_clipped_line(p.pos - dv, p.pos + dv, line_col, spoke_w)
			_draw_clipped_disc(p.pos, maxf(p.radius * 0.24, 1.0), line_col, 8)
		else:
			_draw_clipped_disc(p.pos, p.radius * 1.7, _with_alpha(flake_col, base_a * 0.30), 10)
			_draw_clipped_disc(p.pos, p.radius, _with_alpha(flake_col, base_a * 0.88), 10)


func _draw_wave_light(is_night: bool, reduced: bool) -> void:
	var lamp: Color = _lamp_color()
	var sky: Color = PaletteScript.BLANKETS[3]
	var ripple_col: Color = sky.lerp(lamp, 0.26) if is_night else Color("#FFF9E4").lerp(sky, 0.28)
	var mult: float = (NIGHT_ALPHA_SCALE if is_night else 1.0) * (REDUCE_MOTION_ALPHA_SCALE if reduced else 1.0)

	var limit: int = mini(_particles.size(), 4) if reduced else _particles.size()
	for i: int in range(limit):
		var p: _Particle = _particles[i]
		var ef: float = _edge_fade(p.pos)
		var shimmer: float = 0.82 if reduced else (0.72 + 0.28 * sin(_time * 1.8 + p.phase))
		var base_a: float = 0.20 * mult * p.alpha_scale * shimmer * ef
		if base_a <= 0.004:
			continue
		var wave_phase: float = p.phase if reduced else (p.phase + _time * 1.7)
		var r_len: float = p.aux.x
		var r_thick: float = p.aux.y
		_draw_caustic_ribbon(p.pos, p.angle, r_len, r_thick * 2.0, wave_phase, _with_alpha(ripple_col, base_a * 0.42))
		_draw_caustic_ribbon(p.pos, p.angle, r_len * 0.86, r_thick * 0.85, wave_phase + 0.35, _with_alpha(ripple_col, base_a * 0.85))


func _draw_caustic_ribbon(
	center: Vector2,
	ang: float,
	length: float,
	half_width: float,
	wave_phase: float,
	col: Color
) -> void:
	if col.a <= 0.003 or length <= 4.0 or half_width <= 0.4:
		return
	var dir: Vector2 = Vector2(cos(ang), sin(ang))
	var perp: Vector2 = Vector2(-dir.y, dir.x)
	var wave_amp: float = clampf(half_width * 1.4, 2.0, 10.0)
	var segs: int = 8

	var upper: PackedVector2Array = PackedVector2Array()
	var lower: PackedVector2Array = PackedVector2Array()
	upper.resize(segs + 1)
	lower.resize(segs + 1)
	for i: int in range(segs + 1):
		var frac: float = float(i) / float(segs)
		var along: float = (frac - 0.5) * length
		var bend: float = sin(frac * TAU * 1.15 + wave_phase) * wave_amp
		var spine: Vector2 = center + dir * along + perp * bend
		var taper: float = lerpf(0.22, 1.0, sin(frac * PI))
		var hw: float = half_width * taper
		upper[i] = spine - perp * hw
		lower[i] = spine + perp * hw

	for i: int in range(segs):
		var quad: PackedVector2Array = PackedVector2Array([
			upper[i],
			upper[i + 1],
			lower[i + 1],
			lower[i],
		])
		_draw_clipped_polygon(quad, col)


func _draw_gull_shadow(is_night: bool, reduced: bool) -> void:
	var lamp: Color = _lamp_color()
	var outline: Color = _outline_color()
	var mult: float = (NIGHT_ALPHA_SCALE if is_night else 1.0) * (REDUCE_MOTION_ALPHA_SCALE if reduced else 1.0)

	# Subtle Bosphorus light glints.
	var glint_col: Color = lamp if is_night else Color("#FFF4D4").lerp(lamp, 0.30)
	var glint_limit: int = mini(_particles.size(), 3) if reduced else _particles.size()
	for i: int in range(glint_limit):
		var p: _Particle = _particles[i]
		var ef: float = _edge_fade(p.pos)
		var twinkle: float = 0.78 if reduced else (0.55 + 0.45 * sin(_time * p.freq + p.phase))
		var ga: float = 0.16 * mult * p.alpha_scale * twinkle * ef
		if ga <= 0.004:
			continue
		_draw_clipped_disc(p.pos, p.radius * 1.9, _with_alpha(glint_col, ga * 0.34), 10)
		_draw_clipped_disc(p.pos, p.radius * 0.85, _with_alpha(glint_col, ga), 8)

	# Soft gull-shaped shadow crossing the board every 9-14 s.
	var shadow_col: Color = Color("#1B1730") if is_night else outline.lerp(Color("#495566"), 0.32)
	var span: float = clampf(_unit() * 1.05 * _gull_scale, 38.0, minf(130.0, _board_rect.size.x * 0.36))
	if reduced:
		var static_pos: Vector2 = _static_gull_pos()
		var static_ang: float = -0.32
		_draw_gull_silhouette(static_pos, static_ang, span * 1.08, 0.0, _with_alpha(shadow_col, 0.055 * mult))
		_draw_gull_silhouette(static_pos, static_ang, span, 0.0, _with_alpha(shadow_col, 0.095 * mult))
		return

	if not _gull_active or _gull_alpha_env <= 0.004:
		return

	var wing_beat: float = sin(_gull_u * TAU * 1.5 + _gull_flap_phase) * 0.12
	var penumbra_a: float = 0.068 * mult * _gull_alpha_env
	var core_a: float = 0.115 * mult * _gull_alpha_env
	_draw_gull_silhouette(_gull_pos, _gull_angle, span * 1.08, wing_beat, _with_alpha(shadow_col, penumbra_a))
	_draw_gull_silhouette(_gull_pos, _gull_angle, span, wing_beat, _with_alpha(shadow_col, core_a))


func _draw_gull_silhouette(
	center: Vector2,
	ang: float,
	span: float,
	wing_beat: float,
	col: Color
) -> void:
	if col.a <= 0.003 or span <= 4.0:
		return
	var ca: float = cos(ang)
	var sa: float = sin(ang)
	var half_s: float = span * 0.5
	var tip_sweep: float = -0.34 - wing_beat * 0.45
	var elbow_x: float = 0.10 - wing_beat * 0.15

	# Slim bird fuselage + fanned tail split into two strictly convex, non-overlapping polygons.
	var fuselage_local: PackedVector2Array = PackedVector2Array([
		Vector2(0.42, 0.0),
		Vector2(0.14, -0.065),
		Vector2(-0.16, -0.045),
		Vector2(-0.16, 0.045),
		Vector2(0.14, 0.065),
	])
	var tail_local: PackedVector2Array = PackedVector2Array([
		Vector2(-0.16, -0.045),
		Vector2(-0.42, -0.11),
		Vector2(-0.46, 0.0),
		Vector2(-0.42, 0.11),
		Vector2(-0.16, 0.045),
	])
	_draw_transformed_local_poly(center, ca, sa, half_s, 1.0, fuselage_local, col)
	_draw_transformed_local_poly(center, ca, sa, half_s, 1.0, tail_local, col)

	# Swept-back gull wings split into non-overlapping convex inner + outer parts per side.
	var inner_wing: PackedVector2Array = PackedVector2Array([
		Vector2(0.14, -0.065),
		Vector2(elbow_x + 0.06, -0.52),
		Vector2(elbow_x - 0.14, -0.46),
		Vector2(-0.16, -0.045),
	])
	var outer_wing: PackedVector2Array = PackedVector2Array([
		Vector2(elbow_x + 0.06, -0.52),
		Vector2(tip_sweep, -1.00),
		Vector2(elbow_x - 0.14, -0.46),
	])
	for side_idx: int in range(2):
		var side: float = -1.0 if side_idx == 0 else 1.0
		_draw_transformed_local_poly(center, ca, sa, half_s, side, inner_wing, col)
		_draw_transformed_local_poly(center, ca, sa, half_s, side, outer_wing, col)


func _draw_transformed_local_poly(
	center: Vector2,
	ca: float,
	sa: float,
	scale_len: float,
	y_sign: float,
	local_pts: PackedVector2Array,
	col: Color
) -> void:
	var pts: PackedVector2Array = PackedVector2Array()
	pts.resize(local_pts.size())
	for i: int in range(local_pts.size()):
		var lp: Vector2 = local_pts[i]
		var vx: float = lp.x * scale_len
		var vy: float = lp.y * y_sign * scale_len
		pts[i] = center + Vector2(vx * ca - vy * sa, vx * sa + vy * ca)
	_draw_clipped_polygon(pts, col)


func _draw_sakura(is_night: bool, reduced: bool) -> void:
	var lamp: Color = _lamp_color()
	var rose: Color = PaletteScript.BLANKETS[5]
	var pale_pink: Color = Color("#FCD6E3")
	var petal_a_col: Color = rose.lerp(pale_pink, 0.32)
	var petal_b_col: Color = pale_pink
	if is_night:
		petal_a_col = petal_a_col.lerp(lamp, 0.18).darkened(0.10)
		petal_b_col = petal_b_col.lerp(lamp, 0.22).darkened(0.12)
	var mult: float = (NIGHT_ALPHA_SCALE if is_night else 1.0) * (REDUCE_MOTION_ALPHA_SCALE if reduced else 1.0)

	var limit: int = mini(_particles.size(), 5) if reduced else _particles.size()
	for i: int in range(limit):
		var p: _Particle = _particles[i]
		var ef: float = _edge_fade(p.pos)
		var alpha: float = 0.29 * mult * p.alpha_scale * ef
		if alpha <= 0.004:
			continue
		var col: Color = petal_a_col.lerp(petal_b_col, p.tint_mix)
		var tumble: float = 0.85 if reduced else (0.58 + 0.42 * absf(cos(_time * 1.45 + p.phase)))
		_draw_sakura_petal(p.pos, p.angle, p.radius, tumble, _with_alpha(col, alpha))


func _draw_sakura_petal(
	center: Vector2,
	ang: float,
	petal_len: float,
	width_factor: float,
	col: Color
) -> void:
	if col.a <= 0.003 or petal_len <= 1.5:
		return
	var ca: float = cos(ang)
	var sa: float = sin(ang)
	var half_w: float = petal_len * 0.42 * clampf(width_factor, 0.35, 1.0)

	# Symmetrical convex left and right lobes sharing the center axis with a classic sakura tip notch.
	var left_lobe: PackedVector2Array = PackedVector2Array([
		Vector2(0.0, -petal_len * 0.50),
		Vector2(-half_w * 0.65, -petal_len * 0.24),
		Vector2(-half_w * 1.00, petal_len * 0.08),
		Vector2(-half_w * 0.82, petal_len * 0.38),
		Vector2(-half_w * 0.36, petal_len * 0.52),
		Vector2(0.0, petal_len * 0.34),
	])
	var right_lobe: PackedVector2Array = PackedVector2Array([
		Vector2(0.0, -petal_len * 0.50),
		Vector2(0.0, petal_len * 0.34),
		Vector2(half_w * 0.36, petal_len * 0.52),
		Vector2(half_w * 0.82, petal_len * 0.38),
		Vector2(half_w * 1.00, petal_len * 0.08),
		Vector2(half_w * 0.65, -petal_len * 0.24),
	])

	var pts_l: PackedVector2Array = PackedVector2Array()
	pts_l.resize(left_lobe.size())
	for i: int in range(left_lobe.size()):
		var v: Vector2 = left_lobe[i]
		pts_l[i] = center + Vector2(v.x * ca - v.y * sa, v.x * sa + v.y * ca)
	_draw_clipped_polygon(pts_l, col)

	var pts_r: PackedVector2Array = PackedVector2Array()
	pts_r.resize(right_lobe.size())
	for i: int in range(right_lobe.size()):
		var v: Vector2 = right_lobe[i]
		pts_r[i] = center + Vector2(v.x * ca - v.y * sa, v.x * sa + v.y * ca)
	_draw_clipped_polygon(pts_r, col)

	# Delicate pale inner highlight along the petal's centerline.
	var v0: Vector2 = center + Vector2(petal_len * 0.28 * sa, -petal_len * 0.28 * ca)
	var v1: Vector2 = center + Vector2(-petal_len * 0.18 * sa, petal_len * 0.18 * ca)
	var vein_col: Color = _with_alpha(col.lightened(0.35), col.a * 0.42)
	_draw_clipped_line(v0, v1, vein_col, clampf(petal_len * 0.09, 0.9, 1.8))


# --- Geometry Clipping Primitives -------------------------------------------------------------

func _draw_clipped_disc(center: Vector2, rad: float, col: Color, segments: int) -> void:
	_draw_clipped_ellipse(center, rad, rad, col, segments)


func _draw_clipped_ellipse(center: Vector2, rx: float, ry: float, col: Color, segments: int) -> void:
	if col.a <= 0.002 or rx <= 0.3 or ry <= 0.3 or segments < 3:
		return
	var pts: PackedVector2Array = PackedVector2Array()
	pts.resize(segments)
	for i: int in range(segments):
		var ang: float = float(i) / float(segments) * TAU
		pts[i] = center + Vector2(cos(ang) * rx, sin(ang) * ry)
	_draw_clipped_polygon(pts, col)


func _draw_clipped_polygon(pts: PackedVector2Array, col: Color) -> void:
	if col.a <= 0.002:
		return
	var clipped: PackedVector2Array = _clip_polygon_to_rect(pts, _board_rect)
	if clipped.size() < 3:
		return
	var area2: float = 0.0
	var count: int = clipped.size()
	for i: int in range(count):
		var a: Vector2 = clipped[i]
		var b: Vector2 = clipped[(i + 1) % count]
		area2 += a.x * b.y - b.x * a.y
	if absf(area2) <= 0.5:
		return
	draw_colored_polygon(clipped, col)


func _draw_clipped_line(p0: Vector2, p1: Vector2, col: Color, width: float) -> void:
	if col.a <= 0.002 or width <= 0.1:
		return
	var clipped: PackedVector2Array = _clip_segment_to_rect(p0, p1, _board_rect)
	if clipped.size() == 2:
		draw_line(clipped[0], clipped[1], col, width, true)


func _point_inside_edge(pt: Vector2, edge: int, r: Rect2) -> bool:
	match edge:
		0:
			return pt.x >= r.position.x
		1:
			return pt.x <= r.end.x
		2:
			return pt.y >= r.position.y
		_:
			return pt.y <= r.end.y


func _intersect_edge(a: Vector2, b: Vector2, edge: int, r: Rect2) -> Vector2:
	var d: Vector2 = b - a
	var t: float = 0.0
	match edge:
		0:
			if absf(d.x) > 0.00001:
				t = (r.position.x - a.x) / d.x
		1:
			if absf(d.x) > 0.00001:
				t = (r.end.x - a.x) / d.x
		2:
			if absf(d.y) > 0.00001:
				t = (r.position.y - a.y) / d.y
		_:
			if absf(d.y) > 0.00001:
				t = (r.end.y - a.y) / d.y
	return a + d * clampf(t, 0.0, 1.0)


func _clip_polygon_to_rect(pts: PackedVector2Array, r: Rect2) -> PackedVector2Array:
	if pts.size() < 3 or r.size.x <= 0.0 or r.size.y <= 0.0:
		return PackedVector2Array()
	var current: PackedVector2Array = pts
	for edge: int in range(4):
		var count: int = current.size()
		if count < 3:
			return PackedVector2Array()
		var next_pts: PackedVector2Array = PackedVector2Array()
		var prev: Vector2 = current[count - 1]
		var prev_in: bool = _point_inside_edge(prev, edge, r)
		for i: int in range(count):
			var cur: Vector2 = current[i]
			var cur_in: bool = _point_inside_edge(cur, edge, r)
			if cur_in:
				if not prev_in:
					next_pts.append(_intersect_edge(prev, cur, edge, r))
				next_pts.append(cur)
			elif prev_in:
				next_pts.append(_intersect_edge(prev, cur, edge, r))
			prev = cur
			prev_in = cur_in
		current = next_pts

	var cleaned: PackedVector2Array = PackedVector2Array()
	for i: int in range(current.size()):
		var pt: Vector2 = current[i]
		if cleaned.is_empty() or cleaned[cleaned.size() - 1].distance_squared_to(pt) > 0.01:
			cleaned.append(pt)
	if cleaned.size() >= 2 and cleaned[0].distance_squared_to(cleaned[cleaned.size() - 1]) <= 0.01:
		cleaned.resize(cleaned.size() - 1)
	if cleaned.size() < 3:
		return PackedVector2Array()
	return cleaned


func _clip_segment_to_rect(p0: Vector2, p1: Vector2, r: Rect2) -> PackedVector2Array:
	var dx: float = p1.x - p0.x
	var dy: float = p1.y - p0.y
	var t0: float = 0.0
	var t1: float = 1.0

	var p_vals: Array[float] = [-dx, dx, -dy, dy]
	var q_vals: Array[float] = [
		p0.x - r.position.x,
		r.end.x - p0.x,
		p0.y - r.position.y,
		r.end.y - p0.y,
	]

	for i: int in range(4):
		var pv: float = p_vals[i]
		var qv: float = q_vals[i]
		if absf(pv) < 0.00001:
			if qv < 0.0:
				return PackedVector2Array()
		else:
			var t: float = qv / pv
			if pv < 0.0:
				if t > t1:
					return PackedVector2Array()
				if t > t0:
					t0 = t
			else:
				if t < t0:
					return PackedVector2Array()
				if t < t1:
					t1 = t

	return PackedVector2Array([
		Vector2(p0.x + t0 * dx, p0.y + t0 * dy),
		Vector2(p0.x + t1 * dx, p0.y + t1 * dy),
	])
