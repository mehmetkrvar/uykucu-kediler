class_name BootIntro
extends Control

## Animated code-drawn boot opening scene for Uykucu Kediler (Sleepy Cats).
## Blooms seamlessly from the boot splash color into the Stage 1 storybook backdrop,
## pops in a 4-patch quilt cushion with three sleeping cats (ginger tabby, Pamuk,
## grey tuxedo), wakes them for day (or only Pamuk for night), reveals LogoView,
## and routes once to the main menu.

const _PaletteScript = preload("res://scripts/autoload/palette.gd")

signal finished

## Total animated opening duration in seconds when motion is enabled.
const DURATION: float = 3.2
## Settled hold duration in seconds when reduce_motion is active.
const REDUCE_MOTION_DURATION: float = 0.6
## Minimum elapsed time before user tap or Android back skips the opening.
const SKIP_GUARD_SEC: float = 0.25

const _THEME_PATH: String = "res://ui/theme/main_theme.tres"
const _BACKDROP_BLOOM_SEC: float = 0.40
const _CUSHION_START_SEC: float = 0.30
const _CUSHION_POP_SEC: float = 0.42
const _CAT_FIRST_POP_SEC: float = 0.44
const _CAT_POP_STAGGER_SEC: float = 0.08
const _CAT_POP_DUR_SEC: float = 0.34
const _WAKE_START_SEC: float = 1.00
const _WAKE_STAGGER_SEC: float = 0.25
const _NIGHT_BLINK_SEC: float = 2.45
const _LOGO_REVEAL_SEC: float = 1.30
const _LEFT_CAT_ID: String = "common_02"
const _RIGHT_CAT_ID: String = "common_13"

## When true, routes once to "main_menu" via Router on finish. Set false in tests.
@export var auto_route: bool = true

## Storybook title lockup positioned near 22 % viewport height.
var logo: LogoView
## Three cat puppets seated on the quilt cushion: [left, pamuk, right].
var cats: Array[CatPuppet] = []

var _backdrop: ColorRect
var _plain_bg: ColorRect
var _sky_layer: _SkyLayer
var _cushion: _QuiltCushion
var _cats_layer: Control
var _tweens: Array[Tween] = []

var _is_night: bool = false
var _motion_on: bool = true
var _elapsed: float = 0.0
var _done: bool = false
var _routed: bool = false
var _mrr_played: bool = false
var _cushion_started: bool = false
var _cats_shown: int = 0
var _wake_stage: int = 0
var _logo_started: bool = false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	if theme == null and ResourceLoader.exists(_THEME_PATH):
		theme = load(_THEME_PATH) as Theme

	_is_night = UiTokens.is_night()
	_motion_on = UiTokens.motion_enabled()

	_build_ui()
	_layout_children()
	_connect_palette()
	if not resized.is_connected(_layout_children):
		resized.connect(_layout_children)

	if _motion_on:
		_start_animated_sequence()
	else:
		_apply_settled_frame()
	set_process(true)


func _exit_tree() -> void:
	_disconnect_palette()
	if resized.is_connected(_layout_children):
		resized.disconnect(_layout_children)
	_kill_tweens()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and is_node_ready():
		if _elapsed >= SKIP_GUARD_SEC:
			skip()


func _gui_input(event: InputEvent) -> void:
	if _done or _elapsed < SKIP_GUARD_SEC:
		return
	if event is InputEventScreenTouch and (event as InputEventScreenTouch).pressed:
		if is_inside_tree():
			accept_event()
		skip()
	elif event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			if is_inside_tree():
				accept_event()
			skip()


func _unhandled_input(event: InputEvent) -> void:
	if _done or _elapsed < SKIP_GUARD_SEC:
		return
	if event.is_action_pressed(&"ui_cancel"):
		var vp: Viewport = get_viewport()
		if vp != null:
			vp.set_input_as_handled()
		skip()


func _process(delta: float) -> void:
	if _done:
		set_process(false)
		return
	_elapsed += delta

	if not _motion_on:
		if _elapsed >= REDUCE_MOTION_DURATION:
			_complete()
		return

	_step_animated_timeline()
	if _elapsed >= DURATION:
		_complete()


## Skips immediately to completion (emits finished once and routes if auto_route is true).
func skip() -> void:
	_complete()


## Returns true once the boot intro has completed or been skipped.
func is_done() -> bool:
	return _done


func _build_ui() -> void:
	# Stage 1 shader backdrop sits underneath a plain bg veil that fades out from frame 0,
	# ensuring a zero-flash handoff from the native OS boot splash.
	_backdrop = ColorRect.new()
	_backdrop.name = "Backdrop"
	_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_backdrop.color = UiTokens.color("bg")
	_backdrop.material = UiDraw.backdrop_material(_is_night)
	add_child(_backdrop)

	_plain_bg = ColorRect.new()
	_plain_bg.name = "SplashVeil"
	_plain_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_plain_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_plain_bg.color = UiTokens.color("bg")
	add_child(_plain_bg)

	_sky_layer = _SkyLayer.new()
	_sky_layer.name = "SkyLayer"
	_sky_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_sky_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sky_layer.is_night = _is_night
	add_child(_sky_layer)

	_cushion = _QuiltCushion.new()
	_cushion.name = "QuiltCushion"
	_cushion.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_cushion)

	_cats_layer = Control.new()
	_cats_layer.name = "CatsLayer"
	_cats_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_cats_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_cats_layer)

	var left_cat: CatPuppet = _create_cat_puppet("LeftCat", CatCatalog.look(_LEFT_CAT_ID))
	var pamuk_cat: CatPuppet = _create_cat_puppet("PamukCat", CatPainter.pamuk_look())
	var right_cat: CatPuppet = _create_cat_puppet("RightCat", CatCatalog.look(_RIGHT_CAT_ID))

	# Draw side cats slightly behind Pamuk while preserving [left, pamuk, right] order in cats.
	_cats_layer.add_child(left_cat)
	_cats_layer.add_child(right_cat)
	_cats_layer.add_child(pamuk_cat)
	cats.clear()
	cats.append(left_cat)
	cats.append(pamuk_cat)
	cats.append(right_cat)

	logo = LogoView.new()
	logo.name = "LogoView"
	logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(logo)


func _create_cat_puppet(node_name: String, cat_look: Dictionary) -> CatPuppet:
	var puppet: CatPuppet = CatPuppet.new()
	puppet.name = node_name
	puppet.mouse_filter = Control.MOUSE_FILTER_IGNORE
	puppet.look = cat_look
	puppet.pose = CatPainter.Pose.CURL
	puppet.show_zzz = true
	return puppet


func _layout_children() -> void:
	var vp_size: Vector2 = size
	if vp_size.x <= 1.0 or vp_size.y <= 1.0:
		if is_inside_tree():
			vp_size = get_viewport_rect().size
		if vp_size.x <= 1.0 or vp_size.y <= 1.0:
			vp_size = Vector2(720.0, 1280.0)

	var w: float = vp_size.x
	var h: float = vp_size.y
	var safe_top: float = _safe_top_inset(vp_size)

	if logo != null:
		var logo_w: float = clampf(w - 48.0, 240.0, 660.0)
		var logo_h: float = clampf(h * 0.22, 150.0, 300.0)
		var logo_y: float = maxf(safe_top + 24.0, h * 0.27 - logo_h * 0.5)
		logo.size = Vector2(logo_w, logo_h)
		logo.position = Vector2((w - logo_w) * 0.5, logo_y)
		logo.pivot_offset = logo.size * 0.5

	var cushion_w: float = clampf(minf(w * 0.92, h * 0.56), 260.0, 660.0)
	var cushion_h: float = cushion_w * 0.66
	var cx: float = w * 0.5
	var cy: float = h * 0.60

	if _cushion != null:
		_cushion.size = Vector2(cushion_w, cushion_h)
		_cushion.position = Vector2(cx - cushion_w * 0.5, cy - cushion_h * 0.5)
		_cushion.pivot_offset = _cushion.size * 0.5

	if cats.size() == 3:
		var pamuk_h: float = clampf(cushion_w * 0.40, 96.0, 260.0)
		var pamuk_sz: Vector2 = Vector2(pamuk_h * 1.3, pamuk_h)
		var side_h: float = pamuk_h * 0.80
		var side_sz: Vector2 = Vector2(side_h * 1.3, side_h)

		var left_center: Vector2 = Vector2(cx - cushion_w * 0.25, cy - cushion_h * 0.10)
		var pamuk_center: Vector2 = Vector2(cx, cy + cushion_h * 0.03)
		var right_center: Vector2 = Vector2(cx + cushion_w * 0.25, cy - cushion_h * 0.10)

		_place_cat(cats[0], left_center, side_sz)
		_place_cat(cats[1], pamuk_center, pamuk_sz)
		_place_cat(cats[2], right_center, side_sz)


func _place_cat(puppet: CatPuppet, center: Vector2, sz: Vector2) -> void:
	if puppet == null:
		return
	puppet.size = sz
	puppet.position = center - sz * 0.5
	puppet.pivot_offset = sz * 0.5


func _start_animated_sequence() -> void:
	_plain_bg.visible = true
	_plain_bg.modulate.a = 1.0

	_sky_layer.modulate.a = 0.0
	_sky_layer.set_animating(true)

	_cushion.scale = Vector2(0.45, 0.45)
	_cushion.modulate.a = 0.0

	for puppet: CatPuppet in cats:
		puppet.set_awake_now(false)
		puppet.show_zzz = true
		puppet.scale = Vector2(0.55, 0.55)
		puppet.modulate.a = 0.0

	logo.visible = false

	# 0.00 - 0.40 s: bloom from solid splash background into Stage 1 backdrop + sky layer.
	var bloom_tw: Tween = _make_tween()
	bloom_tw.set_parallel(true)
	bloom_tw.tween_property(_plain_bg, "modulate:a", 0.0, _BACKDROP_BLOOM_SEC) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	bloom_tw.tween_property(_sky_layer, "modulate:a", 1.0, _BACKDROP_BLOOM_SEC) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	bloom_tw.chain().tween_callback(func() -> void:
		if is_instance_valid(_plain_bg):
			_plain_bg.visible = false
	)


func _apply_settled_frame() -> void:
	_plain_bg.visible = false
	_plain_bg.modulate.a = 0.0

	_sky_layer.modulate.a = 1.0
	_sky_layer.set_animating(false)
	_sky_layer.queue_redraw()

	_cushion.scale = Vector2.ONE
	_cushion.modulate.a = 1.0

	for i: int in range(cats.size()):
		var puppet: CatPuppet = cats[i]
		puppet.scale = Vector2.ONE
		puppet.modulate.a = 1.0
		var awake: bool = true if not _is_night else (i == 1)
		puppet.set_awake_now(awake)

	logo.visible = true
	logo.show_settled()


func _step_animated_timeline() -> void:
	# 0.30 s: round patchwork quilt cushion pops in.
	if not _cushion_started and _elapsed >= _CUSHION_START_SEC:
		_cushion_started = true
		_pop_control(_cushion, Vector2(0.45, 0.45), _CUSHION_POP_SEC)

	# 0.44 s + 0.08 s stagger: three sleeping cats pop onto the cushion.
	while _cats_shown < cats.size():
		var trigger_t: float = _CAT_FIRST_POP_SEC + float(_cats_shown) * _CAT_POP_STAGGER_SEC
		if _elapsed < trigger_t:
			break
		_pop_control(cats[_cats_shown], Vector2(0.55, 0.55), _CAT_POP_DUR_SEC)
		_cats_shown += 1

	# 1.00 - 2.20 s: day wakes cats one by one (Pamuk last); night wakes only Pamuk + blinks.
	if _is_night:
		if _wake_stage == 0 and _elapsed >= _WAKE_START_SEC:
			_wake_stage = 1
			cats[1].wake_up(0.0)
			_play_mrr()
		elif _wake_stage == 1 and _elapsed >= _NIGHT_BLINK_SEC:
			_wake_stage = 2
			cats[1].blink()
	else:
		if _wake_stage == 0 and _elapsed >= _WAKE_START_SEC:
			_wake_stage = 1
			cats[0].wake_up(0.0)
		if _wake_stage == 1 and _elapsed >= _WAKE_START_SEC + _WAKE_STAGGER_SEC:
			_wake_stage = 2
			cats[2].wake_up(0.0)
		if _wake_stage == 2 and _elapsed >= _WAKE_START_SEC + _WAKE_STAGGER_SEC * 2.0:
			_wake_stage = 3
			cats[1].wake_up(0.0)
			_play_mrr()

	# 1.30 - 2.40 s: storybook title reveal.
	if not _logo_started and _elapsed >= _LOGO_REVEAL_SEC:
		_logo_started = true
		logo.visible = true
		logo.play_reveal(0.0)


func _pop_control(ctrl: Control, from_scale: Vector2, duration: float) -> void:
	if ctrl == null or not is_inside_tree():
		return
	ctrl.pivot_offset = ctrl.size * 0.5
	ctrl.scale = from_scale
	ctrl.modulate.a = 0.0
	var tw: Tween = _make_tween()
	tw.set_parallel(true)
	tw.tween_property(ctrl, "scale", Vector2.ONE, duration) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(ctrl, "modulate:a", 1.0, minf(duration * 0.65, 0.24)) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


func _complete() -> void:
	if _done:
		return
	_done = true
	set_process(false)
	_kill_tweens()
	if _sky_layer != null:
		_sky_layer.set_animating(false)
	finished.emit()
	if auto_route and not _routed:
		_routed = true
		var router: Node = _get_autoload(^"Router")
		if router != null and router.has_method("go_to"):
			router.call("go_to", "main_menu")


func _play_mrr() -> void:
	if _mrr_played or _done:
		return
	_mrr_played = true
	var audio: Node = _get_autoload(^"Audio")
	if audio != null and audio.has_method("play_sfx"):
		audio.call("play_sfx", &"mrr")


func _make_tween() -> Tween:
	var tw: Tween = create_tween()
	_tweens.append(tw)
	return tw


func _kill_tweens() -> void:
	for tw: Tween in _tweens:
		if tw != null and tw.is_valid():
			tw.kill()
	_tweens.clear()


func _on_theme_changed(night: bool) -> void:
	_is_night = night
	if _backdrop != null:
		_backdrop.color = UiTokens.color("bg")
		_backdrop.material = UiDraw.backdrop_material(_is_night)
	if _plain_bg != null:
		_plain_bg.color = UiTokens.color("bg")
	if _sky_layer != null:
		_sky_layer.is_night = _is_night
		_sky_layer.queue_redraw()
	if _cushion != null:
		_cushion.queue_redraw()
	if not _motion_on and cats.size() == 3:
		cats[0].set_awake_now(not _is_night)
		cats[1].set_awake_now(true)
		cats[2].set_awake_now(not _is_night)


func _connect_palette() -> void:
	var pal: Node = _get_autoload(^"Palette")
	if pal != null and pal.has_signal("theme_changed"):
		if not pal.is_connected("theme_changed", _on_theme_changed):
			pal.connect("theme_changed", _on_theme_changed)


func _disconnect_palette() -> void:
	var pal: Node = _get_autoload(^"Palette")
	if pal != null and pal.has_signal("theme_changed"):
		if pal.is_connected("theme_changed", _on_theme_changed):
			pal.disconnect("theme_changed", _on_theme_changed)


func _get_autoload(node_path: NodePath) -> Node:
	if is_inside_tree():
		var root_node: Window = get_tree().root
		if root_node != null:
			return root_node.get_node_or_null(node_path)
	var loop: MainLoop = Engine.get_main_loop()
	if loop is SceneTree:
		var tree: SceneTree = loop as SceneTree
		if tree.root != null:
			return tree.root.get_node_or_null(node_path)
	return null


func _safe_top_inset(viewport_size: Vector2) -> float:
	var is_mobile: bool = OS.has_feature("ios") or OS.has_feature("android") or OS.has_feature("mobile")
	if not is_mobile:
		return 0.0
	var safe_area: Rect2i = DisplayServer.get_display_safe_area()
	var screen_size: Vector2i = DisplayServer.screen_get_size()
	if not safe_area.has_area() or screen_size.y <= 0:
		return 0.0
	return float(maxi(0, safe_area.position.y)) * (viewport_size.y / float(screen_size.y))


## Atmospheric backdrop overlay: 18 twinkling stars + warm lamp glow at night,
## gentle warm sunlight bloom + 6 softly drifting dust motes by day.
class _SkyLayer extends Control:
	const STAR_COUNT: int = 18
	const MOTE_COUNT: int = 6
	const REDRAW_STEP: float = 1.0 / 30.0

	var is_night: bool = false

	var _star_uvs: PackedVector2Array = PackedVector2Array()
	var _star_radii: PackedFloat32Array = PackedFloat32Array()
	var _star_phases: PackedFloat32Array = PackedFloat32Array()
	var _star_kinds: PackedInt32Array = PackedInt32Array()

	var _mote_uvs: PackedVector2Array = PackedVector2Array()
	var _mote_radii: PackedFloat32Array = PackedFloat32Array()
	var _mote_phases: PackedFloat32Array = PackedFloat32Array()

	var _animating: bool = false
	var _time: float = 0.0
	var _redraw_accum: float = 0.0

	func _init() -> void:
		var rng: RandomNumberGenerator = RandomNumberGenerator.new()
		rng.seed = 20261207

		# 6x3 stratified grid across upper 58 % of the screen for 18 natural stars.
		var cols: int = 6
		var rows: int = 3
		for r: int in range(rows):
			for c: int in range(cols):
				var u: float = (float(c) + rng.randf_range(0.18, 0.82)) / float(cols)
				var v: float = 0.04 + (float(r) + rng.randf_range(0.16, 0.84)) * (0.52 / float(rows))
				_star_uvs.append(Vector2(clampf(u, 0.05, 0.95), clampf(v, 0.04, 0.58)))
				_star_radii.append(rng.randf_range(2.2, 5.2))
				_star_phases.append(rng.randf_range(0.0, TAU))
				_star_kinds.append(1 if (r * cols + c) % 3 == 0 else 0)

		for i: int in range(MOTE_COUNT):
			var mu: float = (float(i) + rng.randf_range(0.2, 0.8)) / float(MOTE_COUNT)
			var mv: float = rng.randf_range(0.12, 0.82)
			_mote_uvs.append(Vector2(mu, mv))
			_mote_radii.append(rng.randf_range(3.2, 6.4))
			_mote_phases.append(rng.randf_range(0.0, TAU))

		set_process(false)

	func set_animating(on: bool) -> void:
		_animating = on and UiTokens.motion_enabled()
		set_process(_animating)

	func _process(delta: float) -> void:
		if not _animating or not visible:
			set_process(false)
			return
		_time += delta
		_redraw_accum += delta
		if _redraw_accum >= REDRAW_STEP:
			_redraw_accum = fposmod(_redraw_accum, REDRAW_STEP)
			queue_redraw()

	func _draw() -> void:
		if size.x <= 4.0 or size.y <= 4.0:
			return
		var lamp: Color = UiTokens.color("lamp")
		var w: float = size.x
		var h: float = size.y

		if is_night:
			# Soft warm lamp glow halos behind logo and cushion.
			_draw_soft_glow(Vector2(w * 0.5, h * 0.24), minf(w, h) * 0.44, lamp, 0.13)
			_draw_soft_glow(Vector2(w * 0.5, h * 0.56), minf(w, h) * 0.36, lamp, 0.08)

			var star_base: Color = lamp.lerp(UiTokens.color("text"), 0.28)
			var motion: bool = UiTokens.motion_enabled()
			for i: int in range(STAR_COUNT):
				var pos: Vector2 = Vector2(_star_uvs[i].x * w, _star_uvs[i].y * h)
				var rad: float = _star_radii[i]
				var twinkle: float = 0.55 if not motion else (0.35 + 0.65 * (0.5 + 0.5 * sin(_time * 2.3 + _star_phases[i])))
				var a: float = clampf(0.16 + 0.34 * twinkle, 0.0, 1.0)
				var col: Color = Color(star_base.r, star_base.g, star_base.b, a)
				if _star_kinds[i] == 1:
					_draw_star4(pos, rad * 1.45, col)
				else:
					draw_circle(pos, rad * 1.65, Color(lamp.r, lamp.g, lamp.b, a * 0.22))
					draw_circle(pos, rad * 0.58, col)
		else:
			# Gentle sunlit morning glow and rising warm dust motes.
			_draw_soft_glow(Vector2(w * 0.5, h * 0.20), minf(w, h) * 0.46, lamp, 0.09)
			var mote_base: Color = UiTokens.color("surface").lerp(lamp, 0.35)
			var motion: bool = UiTokens.motion_enabled()
			for i: int in range(MOTE_COUNT):
				var uv: Vector2 = _mote_uvs[i]
				var y_frac: float = uv.y if not motion else fposmod(uv.y - _time * 0.022, 0.86) + 0.05
				var sway: float = 0.0 if not motion else sin(_time * 1.2 + _mote_phases[i]) * 10.0
				var pos: Vector2 = Vector2(uv.x * w + sway, y_frac * h)
				var pulse: float = 0.22 if not motion else (0.16 + 0.12 * (0.5 + 0.5 * sin(_time * 1.8 + _mote_phases[i])))
				draw_circle(pos, _mote_radii[i], Color(mote_base.r, mote_base.g, mote_base.b, pulse))

	func _draw_soft_glow(center: Vector2, radius: float, col: Color, peak_alpha: float) -> void:
		var steps: int = 5
		for i: int in range(steps):
			var t: float = float(i + 1) / float(steps)
			var r: float = radius * t
			var a: float = peak_alpha * (1.0 - t * 0.72) / float(steps) * 1.65
			draw_circle(center, r, Color(col.r, col.g, col.b, a))

	func _draw_star4(center: Vector2, radius: float, col: Color) -> void:
		var inner: float = radius * 0.28
		var pts: PackedVector2Array = PackedVector2Array()
		for i: int in range(8):
			var ang: float = float(i) * PI * 0.25 - PI * 0.5
			var r: float = radius if i % 2 == 0 else inner
			pts.append(center + Vector2(cos(ang) * r, sin(ang) * r))
		draw_colored_polygon(pts, col)


## Round 4-patch storybook quilt cushion with soft shadow, plush rim, stitched seams,
## and a cozy tufted center button.
class _QuiltCushion extends Control:
	const _ELLIPSE_SEGS: int = 48
	const _QUAD_SEGS: int = 14

	func _draw() -> void:
		if size.x <= 8.0 or size.y <= 8.0:
			return
		var c: Vector2 = size * 0.5
		var rx: float = size.x * 0.46
		var ry: float = size.y * 0.43
		var shadow_col: Color = UiTokens.color("shadow")
		var border_col: Color = UiTokens.color("border_strong")
		var highlight_col: Color = UiTokens.color("highlight")
		var surface_col: Color = UiTokens.color("surface")
		var is_night: bool = UiTokens.is_night()

		# 1. Three-layer soft elliptical drop shadow underneath the cushion.
		var shadow_c: Vector2 = c + Vector2(0.0, ry * 0.16)
		var spreads: Array[float] = [14.0, 8.0, 3.0]
		var alphas: Array[float] = [0.16, 0.28, 0.48]
		for i: int in range(3):
			var sc: Color = Color(shadow_col.r, shadow_col.g, shadow_col.b, shadow_col.a * alphas[i])
			_draw_ellipse(shadow_c, rx + spreads[i], ry + spreads[i] * 0.72, sc)

		# 2. Plush underside gusset lip for tactile pillow thickness.
		var lip_col: Color = border_col.darkened(0.22 if is_night else 0.14)
		_draw_ellipse(c + Vector2(0.0, ry * 0.09), rx * 1.005, ry * 1.005, lip_col)

		# 3. Four patchwork quilt quadrants using Palette blanket colors 0..3.
		var starts: Array[float] = [PI, PI * 1.5, 0.0, PI * 0.5]
		for q: int in range(4):
			var patch_col: Color = _blanket_color(q)
			_draw_quadrant(c, rx, ry, starts[q], starts[q] + PI * 0.5, patch_col)

		# 4. Soft shading: gentle lower warmth + upper sunlit cushion highlight.
		var lower_shade: Color = Color(shadow_col.r, shadow_col.g, shadow_col.b, 0.10 if not is_night else 0.18)
		_draw_quadrant(c, rx, ry, 0.0, PI, lower_shade)
		var rim_hi: Color = Color(highlight_col.r, highlight_col.g, highlight_col.b, 0.42 if not is_night else 0.18)
		_draw_ellipse_arc(c, rx * 0.92, ry * 0.90, PI * 1.12, PI * 1.88, rim_hi, 3.0)

		# 5. Stitched quilt seams (cross dividers + inset circular quilt stitch).
		var stitch_col: Color = Color(surface_col.r, surface_col.g, surface_col.b, 0.74 if not is_night else 0.42)
		var seam_shadow: Color = Color(border_col.r, border_col.g, border_col.b, 0.42)
		var lines: PackedVector2Array = PackedVector2Array()
		var shadow_lines: PackedVector2Array = PackedVector2Array()
		_append_dashed_segment(lines, Vector2(c.x - rx * 0.90, c.y), Vector2(c.x + rx * 0.90, c.y), 9.0, 6.0)
		_append_dashed_segment(lines, Vector2(c.x, c.y - ry * 0.90), Vector2(c.x, c.y + ry * 0.90), 9.0, 6.0)
		_append_dashed_ellipse(lines, c, rx - 10.0, ry - 9.0, 9.0, 6.0)
		for p: Vector2 in lines:
			shadow_lines.append(p + Vector2(0.0, 1.5))
		if shadow_lines.size() >= 2:
			draw_multiline(shadow_lines, seam_shadow, 2.0, true)
		if lines.size() >= 2:
			draw_multiline(lines, stitch_col, 2.0, true)

		# 6. Outer piping border.
		_draw_ellipse_outline(c, rx, ry, border_col, 2.6)

		# 7. Center tufted quilt button.
		var btn_r: float = clampf(minf(rx, ry) * 0.075, 6.0, 11.0)
		draw_circle(c + Vector2(0.0, 2.0), btn_r * 1.15, Color(shadow_col.r, shadow_col.g, shadow_col.b, 0.35))
		draw_circle(c, btn_r, surface_col)
		draw_arc(c, btn_r, 0.0, TAU, 16, border_col, 1.6, true)
		var cross: float = btn_r * 0.36
		draw_line(c + Vector2(-cross, -cross), c + Vector2(cross, cross), border_col, 1.4, true)
		draw_line(c + Vector2(cross, -cross), c + Vector2(-cross, cross), border_col, 1.4, true)

	func _draw_ellipse(center: Vector2, rx: float, ry: float, col: Color) -> void:
		var pts: PackedVector2Array = PackedVector2Array()
		for i: int in range(_ELLIPSE_SEGS):
			var ang: float = TAU * float(i) / float(_ELLIPSE_SEGS)
			pts.append(center + Vector2(cos(ang) * rx, sin(ang) * ry))
		draw_colored_polygon(pts, col)

	func _draw_ellipse_outline(center: Vector2, rx: float, ry: float, col: Color, width: float) -> void:
		var pts: PackedVector2Array = PackedVector2Array()
		for i: int in range(_ELLIPSE_SEGS + 1):
			var ang: float = TAU * float(i) / float(_ELLIPSE_SEGS)
			pts.append(center + Vector2(cos(ang) * rx, sin(ang) * ry))
		draw_polyline(pts, col, width, true)

	func _draw_ellipse_arc(center: Vector2, rx: float, ry: float, a0: float, a1: float, col: Color, width: float) -> void:
		var pts: PackedVector2Array = PackedVector2Array()
		var steps: int = 20
		for i: int in range(steps + 1):
			var ang: float = lerpf(a0, a1, float(i) / float(steps))
			pts.append(center + Vector2(cos(ang) * rx, sin(ang) * ry))
		draw_polyline(pts, col, width, true)

	func _draw_quadrant(center: Vector2, rx: float, ry: float, a0: float, a1: float, col: Color) -> void:
		var pts: PackedVector2Array = PackedVector2Array()
		pts.append(center)
		for i: int in range(_QUAD_SEGS + 1):
			var ang: float = lerpf(a0, a1, float(i) / float(_QUAD_SEGS))
			pts.append(center + Vector2(cos(ang) * rx, sin(ang) * ry))
		draw_colored_polygon(pts, col)

	func _append_dashed_segment(out: PackedVector2Array, a: Vector2, b: Vector2, dash: float, gap: float) -> void:
		var total: float = a.distance_to(b)
		if total <= 1.0:
			return
		var period: float = dash + gap
		var pos: float = 0.0
		while pos < total:
			var seg_end: float = minf(pos + dash, total)
			if seg_end - pos > 0.5:
				out.append(a.lerp(b, pos / total))
				out.append(a.lerp(b, seg_end / total))
			pos += period

	func _append_dashed_ellipse(out: PackedVector2Array, center: Vector2, rx: float, ry: float, dash: float, gap: float) -> void:
		if rx <= 2.0 or ry <= 2.0:
			return
		var contour: PackedVector2Array = PackedVector2Array()
		for i: int in range(_ELLIPSE_SEGS + 1):
			var ang: float = TAU * float(i) / float(_ELLIPSE_SEGS)
			contour.append(center + Vector2(cos(ang) * rx, sin(ang) * ry))
		var period: float = dash + gap
		var dist: float = 0.0
		for i: int in range(contour.size() - 1):
			var a: Vector2 = contour[i]
			var b: Vector2 = contour[i + 1]
			var seg_len: float = a.distance_to(b)
			if seg_len <= 0.001:
				continue
			var local_pos: float = 0.0
			while local_pos < seg_len:
				var phase: float = fposmod(dist + local_pos, period)
				if phase < dash:
					var step: float = minf(dash - phase, seg_len - local_pos)
					if step > 0.25:
						out.append(a.lerp(b, local_pos / seg_len))
						out.append(a.lerp(b, (local_pos + step) / seg_len))
					local_pos += maxf(step, 0.01)
				else:
					var skip_len: float = minf(period - phase, seg_len - local_pos)
					local_pos += maxf(skip_len, 0.01)
			dist += seg_len

	func _blanket_color(index: int) -> Color:
		var loop: MainLoop = Engine.get_main_loop()
		if loop is SceneTree:
			var tree: SceneTree = loop as SceneTree
			if tree.root != null:
				var pal: Node = tree.root.get_node_or_null(^"Palette")
				if pal != null and pal.has_method("blanket_color"):
					return pal.call("blanket_color", index) as Color
		var blankets: Array[Color] = _PaletteScript.BLANKETS
		if blankets.is_empty():
			return Color.WHITE
		return blankets[posmod(index, blankets.size())]
