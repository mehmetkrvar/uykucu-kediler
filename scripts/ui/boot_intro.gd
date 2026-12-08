class_name BootIntro
extends Control

## Animated boot opening scene for Uykucu Kediler (Sleepy Cats).
## Art pack: the painted loading screen (ArtAssets.loading_bg(locale), Turkish or English) fills the screen
## and is brought to life in code: the string lights twinkle one by one, the zzz above the two sleeping cats
## float up and fade in a loop, the moon and stars glow, a soft warm glow rises from the quilt, and a pack
## style progress bar fills over the intro while the loading kitten hops along it. Night: the same picture
## with a night tint and extra twinkling stars.
## Fallback (picture missing): the code-drawn opening (quilt cushion with three CatPuppets, LogoView).
## The logo / cats members always exist (hidden in picture mode) and follow the same timeline, so the
## public state (logo revealed, which cats are awake) is the same in both modes.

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
## Art pack mode: the painted loading screen with live overlays (null layer = code-drawn fallback).
var _picture_layer: _PictureLayer = null
var _redraw_accum: float = 0.0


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
	elif what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready() and _picture_layer != null:
		var picture: Texture2D = ArtAssets.loading_bg(TranslationServer.get_locale())
		if picture != null:
			_picture_layer.picture = picture
			_picture_layer.queue_redraw()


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

	_build_picture_layer()


## Art pack: the painted loading screen replaces the code-drawn quilt, cats and logo (kept hidden: they
## still carry the public state and are the fallback when the picture is missing).
func _build_picture_layer() -> void:
	var picture: Texture2D = ArtAssets.loading_bg(TranslationServer.get_locale())
	if picture == null:
		return
	_picture_layer = _PictureLayer.new()
	_picture_layer.name = "LoadingPicture"
	_picture_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_picture_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_picture_layer.picture = picture
	_picture_layer.night = _is_night
	_picture_layer.motion = _motion_on
	add_child(_picture_layer)
	# Under the splash veil so the first frame still matches the boot splash colour.
	move_child(_picture_layer, _plain_bg.get_index())
	_sky_layer.visible = false
	_cushion.visible = false
	_cats_layer.visible = false
	logo.visible = false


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

	logo.visible = _picture_layer == null
	logo.show_settled()
	if _picture_layer != null:
		_picture_layer.set_time(DURATION, 1.0)


func _step_animated_timeline() -> void:
	if _picture_layer != null:
		_step_picture_timeline()
		return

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

	# 1.30 - 2.40 s: storybook title reveal (the painted title is already on the picture).
	if not _logo_started and _elapsed >= _LOGO_REVEAL_SEC:
		_logo_started = true
		if _picture_layer != null:
			logo.show_settled()
		else:
			logo.visible = true
			logo.play_reveal(0.0)


## Picture mode: the hidden puppets and logo follow the same timeline as the code-drawn opening (day: the
## cats wake one by one, Pamuk last; night: only Pamuk), the painted picture animates every frame.
func _step_picture_timeline() -> void:
	var ratio: float = clampf(_elapsed / (DURATION - 0.15), 0.0, 1.0)
	_redraw_accum += get_process_delta_time()
	if _redraw_accum >= 1.0 / 30.0:
		_redraw_accum = fposmod(_redraw_accum, 1.0 / 30.0)
		_picture_layer.set_time(_elapsed, ratio)
	if _is_night:
		if _wake_stage == 0 and _elapsed >= _WAKE_START_SEC:
			_wake_stage = 1
			cats[1].set_awake_now(true)
			_play_mrr()
	else:
		var wake_order: Array[int] = [0, 2, 1]
		while _wake_stage < 3 and _elapsed >= _WAKE_START_SEC + _WAKE_STAGGER_SEC * float(_wake_stage):
			var idx: int = wake_order[_wake_stage]
			cats[idx].set_awake_now(true)
			if idx == 1:
				_play_mrr()
			_wake_stage += 1
	if not _logo_started and _elapsed >= _LOGO_REVEAL_SEC:
		_logo_started = true
		logo.show_settled()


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
	if _picture_layer != null:
		_picture_layer.set_time(_elapsed, 1.0)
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
	if _picture_layer != null:
		_picture_layer.night = _is_night
		_picture_layer.queue_redraw()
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


## Art pack loading screen: the painted picture (768 x 1376, cover-fitted so the title, the cats and the
## quilt stay fully visible) with live overlays drawn in picture coordinates: string lights twinkling one
## by one, the moon and stars glowing, the pack zzz (vfx zzz_1 / zzz_2) floating up from the two sleeping
## cats, a soft glow rising over the quilt and a code progress bar with the loading kitten hopping along it.
## Night: the same picture graded to a night palette (indigo paper, cream title, moonlit bed) plus extra
## twinkling stars. Driven by BootIntro (set_time), so it never runs its own _process.
## Three child canvases: art (picture, graded at night), bed (the bed area redrawn moonlit at night) and fx.
class _PictureLayer extends Control:
	const SRC_SIZE: Vector2 = Vector2(768.0, 1376.0)
	## Source x range that must stay on screen (title, pillows, quilt).
	const KEEP_X0: float = 70.0
	const KEEP_X1: float = 698.0
	const PAPER: Color = Color(0.980, 0.953, 0.882)
	const NIGHT_PAPER: Color = Color(0.170, 0.156, 0.308)
	const INK: Color = Color(0.290, 0.231, 0.196)
	const MOONLIT: Color = Color(0.76, 0.77, 0.94)
	const WARM: Color = Color(1.0, 0.84, 0.46)
	const BULBS: PackedVector2Array = [
		Vector2(27, 121), Vector2(99, 103), Vector2(160, 72), Vector2(211, 35), Vector2(300, 55),
		Vector2(385, 66), Vector2(480, 56), Vector2(557, 35), Vector2(607, 72), Vector2(668, 103),
		Vector2(740, 121),
	]
	## Painted stars and sparkles: x, y, radius (source px).
	const STARS: PackedVector3Array = [
		Vector3(436, 504, 14), Vector3(537, 539, 15), Vector3(206, 581, 15), Vector3(172, 542, 10),
		Vector3(500, 564, 10), Vector3(75, 205, 20), Vector3(45, 257, 13), Vector3(692, 195, 20),
		Vector3(722, 253, 13), Vector3(663, 225, 7), Vector3(105, 235, 7), Vector3(40, 1265, 12),
		Vector3(68, 1312, 18), Vector3(728, 1265, 12), Vector3(703, 1312, 18),
	]
	## Extra twinkling stars at night, on empty paper only.
	const NIGHT_STARS: PackedVector3Array = [
		Vector3(130, 160, 6), Vector3(640, 150, 6), Vector3(26, 340, 5), Vector3(744, 350, 5),
		Vector3(150, 455, 6), Vector3(628, 448, 7), Vector3(46, 620, 5), Vector3(730, 590, 6),
		Vector3(24, 820, 5), Vector3(746, 830, 5), Vector3(40, 1020, 6), Vector3(734, 990, 6),
		Vector3(110, 1130, 5), Vector3(662, 1120, 6), Vector3(236, 1335, 5), Vector3(540, 1338, 5),
		Vector3(300, 470, 4), Vector3(588, 470, 4), Vector3(60, 470, 4), Vector3(700, 400, 4),
	]
	const MOON: Vector3 = Vector3(398, 528, 64)
	## The painted zzz glyphs (source px): erased from the picture and replaced by floating pack zzz.
	const ZZZ_BOXES: Array[Rect2] = [
		Rect2(240, 532, 31, 29), Rect2(278, 561, 24, 20), Rect2(309, 589, 18, 15),
		Rect2(573, 564, 21, 21), Rect2(551, 583, 16, 16), Rect2(530, 598, 14, 14),
	]
	## Floating zzz streams: from (above the cat's head), to, picture name.
	const ZZZ_LEFT_FROM: Vector2 = Vector2(300, 592)
	const ZZZ_LEFT_TO: Vector2 = Vector2(244, 500)
	const ZZZ_RIGHT_FROM: Vector2 = Vector2(552, 600)
	const ZZZ_RIGHT_TO: Vector2 = Vector2(612, 512)
	const ZZZ_PERIOD: float = 2.6
	const ZZZ_WIDTH: float = 100.0
	const QUILT_GLOW: Vector2 = Vector2(392, 800)
	const BAR_SRC: Rect2 = Rect2(164, 1186, 440, 30)
	## Outline of the bed (pillows, cats and quilt) traced from the picture: redrawn moonlit at night.
	const BED_POLY: PackedVector2Array = [
		Vector2(254, 605), Vector2(264, 608), Vector2(276, 619), Vector2(303, 615), Vector2(357, 619),
		Vector2(373, 611), Vector2(388, 610), Vector2(398, 617), Vector2(401, 624), Vector2(408, 616),
		Vector2(413, 614), Vector2(423, 616), Vector2(438, 624), Vector2(470, 623), Vector2(481, 610),
		Vector2(489, 608), Vector2(503, 620), Vector2(509, 629), Vector2(525, 627), Vector2(573, 629),
		Vector2(609, 637), Vector2(647, 653), Vector2(672, 650), Vector2(685, 653), Vector2(690, 657),
		Vector2(693, 663), Vector2(693, 675), Vector2(682, 702), Vector2(683, 735), Vector2(679, 769),
		Vector2(669, 805), Vector2(656, 829), Vector2(658, 834), Vector2(672, 844), Vector2(677, 854),
		Vector2(677, 873), Vector2(668, 899), Vector2(650, 925), Vector2(612, 963), Vector2(583, 999),
		Vector2(556, 1018), Vector2(521, 1029), Vector2(463, 1037), Vector2(442, 1045), Vector2(374, 1079),
		Vector2(352, 1085), Vector2(329, 1084), Vector2(304, 1073), Vector2(289, 1063), Vector2(244, 1025),
		Vector2(203, 1006), Vector2(185, 994), Vector2(170, 978), Vector2(150, 948), Vector2(116, 916),
		Vector2(107, 904), Vector2(101, 891), Vector2(98, 874), Vector2(104, 863), Vector2(120, 850),
		Vector2(120, 845), Vector2(98, 808), Vector2(89, 782), Vector2(84, 750), Vector2(85, 709),
		Vector2(74, 681), Vector2(74, 667), Vector2(77, 661), Vector2(84, 656), Vector2(91, 654),
		Vector2(118, 656), Vector2(153, 636), Vector2(177, 628), Vector2(206, 622), Vector2(239, 622),
	]
	## Night grade: paper -> indigo, the painted title ink -> cream (like the night logo), the rest moonlit,
	## warm golds (moon, stars, bulbs) stay bright. gl_compatibility safe.
	const NIGHT_SHADER: String = """
shader_type canvas_item;
uniform vec4 title_rect = vec4(0.19, 0.095, 0.85, 0.33);
uniform vec3 indigo = vec3(0.170, 0.156, 0.308);
uniform vec3 cream = vec3(0.965, 0.925, 0.845);
uniform vec3 moonlit = vec3(0.76, 0.77, 0.94);
void fragment() {
	vec4 c = COLOR;
	float l = dot(c.rgb, vec3(0.299, 0.587, 0.114));
	float sat = max(max(c.r, c.g), c.b) - min(min(c.r, c.g), c.b);
	float paper = smoothstep(0.70, 0.86, l) * (1.0 - smoothstep(0.16, 0.26, sat));
	vec3 col = mix(c.rgb * moonlit, indigo * (0.82 + 0.22 * l), paper);
	vec2 tq = min(UV - title_rect.xy, title_rect.zw - UV);
	float title = smoothstep(0.0, 0.03, min(tq.x, tq.y));
	float ink = 1.0 - smoothstep(0.30, 0.60, l);
	col = mix(col, cream, title * ink);
	float warm = smoothstep(0.17, 0.27, c.r - c.b) * smoothstep(0.62, 0.85, l);
	col = mix(col, c.rgb, warm);
	COLOR = vec4(col, c.a);
}
"""

	static var _night_material: ShaderMaterial = null
	static var _clean_cache: Dictionary = {}

	var picture: Texture2D = null:
		set(value):
			picture = value
			_clean = _clean_picture(value)
			_queue_all()
	var night: bool = false:
		set(value):
			night = value
			_apply_night()
	var motion: bool = true

	var _clean: Texture2D = null
	var _time: float = 0.0
	var _ratio: float = 0.0
	var _glow_tex: GradientTexture2D = null
	var _kitten: Texture2D = null
	var _zzz: Array[Texture2D] = []
	var _art: Control = null
	var _bed: Control = null
	var _fx: Control = null
	# Fit of the picture in this rect: screen = _offset + source * _scale.
	var _scale: float = 1.0
	var _offset: Vector2 = Vector2.ZERO

	func _init() -> void:
		var grad: Gradient = Gradient.new()
		grad.offsets = PackedFloat32Array([0.0, 0.35, 1.0])
		grad.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.45), Color(1, 1, 1, 0)])
		_glow_tex = GradientTexture2D.new()
		_glow_tex.gradient = grad
		_glow_tex.fill = GradientTexture2D.FILL_RADIAL
		_glow_tex.fill_from = Vector2(0.5, 0.5)
		_glow_tex.fill_to = Vector2(1.0, 0.5)
		_glow_tex.width = 96
		_glow_tex.height = 96
		_kitten = _fill_holes(ArtAssets.loading_kitten())
		for zname: String in ["zzz_1", "zzz_2"]:
			var ztex: Texture2D = ArtAssets.vfx(zname)
			if ztex != null:
				_zzz.append(ArtAssets.sized_texture(ztex, 128))
		_art = _make_canvas("Art", _draw_art)
		_bed = _make_canvas("BedMoonlit", _draw_bed)
		_fx = _make_canvas("LiveFx", _draw_fx)
		_apply_night()
		resized.connect(_queue_all)

	func _make_canvas(node_name: String, painter: Callable) -> Control:
		var canvas: Control = Control.new()
		canvas.name = node_name
		canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
		canvas.draw.connect(painter)
		add_child(canvas)
		return canvas

	## time = seconds since the intro started; ratio = progress bar fill 0..1. Only the fx canvas redraws.
	func set_time(t: float, ratio: float) -> void:
		_time = t
		_ratio = clampf(ratio, 0.0, 1.0)
		if _fx != null:
			_fx.queue_redraw()

	func _queue_all() -> void:
		queue_redraw()
		for canvas: Control in [_art, _bed, _fx]:
			if canvas != null:
				canvas.queue_redraw()

	func _apply_night() -> void:
		if _art == null:
			return
		_art.material = _night_shader_material() if night else null
		_bed.visible = night
		_queue_all()

	static func _night_shader_material() -> ShaderMaterial:
		if _night_material == null:
			var shader: Shader = Shader.new()
			shader.code = NIGHT_SHADER
			_night_material = ShaderMaterial.new()
			_night_material.shader = shader
		return _night_material

	## The picture with the painted zzz erased (they float as live sprites instead). Built once per picture.
	static func _clean_picture(tex: Texture2D) -> Texture2D:
		if tex == null:
			return null
		var key: int = tex.get_instance_id()
		if _clean_cache.has(key):
			return _clean_cache[key] as Texture2D
		var img: Image = tex.get_image()
		if img == null or img.is_empty() or img.is_compressed() \
				or img.get_width() != int(SRC_SIZE.x) or img.get_height() != int(SRC_SIZE.y):
			_clean_cache[key] = tex
			return tex
		for box: Rect2 in ZZZ_BOXES:
			var r: Rect2i = Rect2i(box.grow(3.0))
			var x0: int = maxi(0, r.position.x - 1)
			var x1: int = mini(img.get_width() - 1, r.end.x)
			for y: int in range(maxi(0, r.position.y), mini(img.get_height(), r.end.y)):
				var left: Color = img.get_pixel(x0, y)
				var right: Color = img.get_pixel(x1, y)
				for x: int in range(x0 + 1, x1):
					img.set_pixel(x, y, left.lerp(right, float(x - x0) / float(x1 - x0)))
		var out: ImageTexture = ImageTexture.create_from_image(img)
		_clean_cache[key] = out
		return out

	## The cut-out kitten has see-through gaps where its white muzzle was (invisible on the day paper, dark
	## blotches at night): transparent pixels not reachable from the border are filled with cream.
	static func _fill_holes(tex: Texture2D) -> Texture2D:
		if tex == null:
			return null
		var img: Image = tex.get_image()
		if img == null or img.is_empty() or img.is_compressed():
			return tex
		img.convert(Image.FORMAT_RGBA8)
		var w: int = img.get_width()
		var h: int = img.get_height()
		var outside: PackedByteArray = PackedByteArray()
		outside.resize(w * h)
		var stack: PackedInt32Array = PackedInt32Array()
		for x: int in range(w):
			stack.append(x)
			stack.append((h - 1) * w + x)
		for y: int in range(h):
			stack.append(y * w)
			stack.append(y * w + w - 1)
		while not stack.is_empty():
			var idx: int = stack[stack.size() - 1]
			stack.resize(stack.size() - 1)
			if outside[idx] == 1:
				continue
			var px: int = idx % w
			var py: int = int(float(idx) / float(w))
			if img.get_pixel(px, py).a > 0.5:
				continue
			outside[idx] = 1
			if px > 0:
				stack.append(idx - 1)
			if px < w - 1:
				stack.append(idx + 1)
			if py > 0:
				stack.append(idx - w)
			if py < h - 1:
				stack.append(idx + w)
		var cream: Color = Color(0.99, 0.96, 0.91, 1.0)
		for py: int in range(h):
			for px: int in range(w):
				var c: Color = img.get_pixel(px, py)
				if c.a < 0.98 and outside[py * w + px] == 0:
					img.set_pixel(px, py, cream.lerp(Color(c.r, c.g, c.b, 1.0), c.a))
		return ImageTexture.create_from_image(img)

	func _fit() -> void:
		var w: float = maxf(size.x, 1.0)
		var h: float = maxf(size.y, 1.0)
		var s: float = maxf(w / SRC_SIZE.x, h / SRC_SIZE.y)
		var max_s: float = w / (KEEP_X1 - KEEP_X0)
		if s > max_s:
			# Very tall screens: keep the title, cats and quilt whole; paper fills below the picture.
			s = max_s
			var cx: float = (KEEP_X0 + KEEP_X1) * 0.5
			_offset = Vector2(w * 0.5 - cx * s, 0.0)
		else:
			_offset = (Vector2(w, h) - SRC_SIZE * s) * 0.5
		_scale = s

	func _p(src: Vector2) -> Vector2:
		return _offset + src * _scale

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), NIGHT_PAPER if night else PAPER)

	func _draw_art() -> void:
		var tex: Texture2D = _clean if _clean != null else picture
		if tex == null or size.x < 4.0 or size.y < 4.0:
			return
		_fit()
		_art.draw_texture_rect(tex, Rect2(_offset, SRC_SIZE * _scale), false)

	func _draw_bed() -> void:
		var tex: Texture2D = _clean if _clean != null else picture
		if not night or tex == null or size.x < 4.0:
			return
		_fit()
		var pts: PackedVector2Array = PackedVector2Array()
		var uvs: PackedVector2Array = PackedVector2Array()
		for src: Vector2 in BED_POLY:
			pts.append(_p(src))
			uvs.append(src / SRC_SIZE)
		_bed.draw_colored_polygon(pts, MOONLIT, uvs, tex)

	func _draw_fx() -> void:
		if picture == null or size.x < 4.0 or size.y < 4.0:
			return
		_fit()
		var t: float = _time if motion else 0.0
		_draw_quilt_glow(t)
		if night:
			_draw_night_stars(t)
		_draw_moon_and_stars(t)
		_draw_lights(t)
		_draw_zzz(t)
		_draw_progress(t)

	func _glow(center: Vector2, radius: float, col: Color) -> void:
		if radius <= 0.5 or col.a <= 0.0:
			return
		_fx.draw_texture_rect(_glow_tex, Rect2(center - Vector2(radius, radius), Vector2(radius, radius) * 2.0),
				false, col)

	func _draw_lights(t: float) -> void:
		for i: int in range(BULBS.size()):
			var p: Vector2 = _p(BULBS[i])
			# A bright pulse runs along the strand so the bulbs light up one by one, plus a tiny flicker.
			var b: float = 0.7
			if motion:
				var wave: float = 0.5 + 0.5 * sin(t * 3.4 - float(i) * 0.85)
				b = 0.30 + 0.70 * pow(wave, 4.0)
				b *= 0.93 + 0.07 * sin(t * 13.0 + float(i) * 2.1)
			var halo_a: float = (0.34 + 0.46 * b) if night else (0.14 + 0.42 * b)
			_glow(p, 30.0 * _scale * (0.80 + 0.45 * b), Color(WARM.r, WARM.g, WARM.b, halo_a))
			var core_a: float = (0.75 + 0.25 * b) if night else (0.20 + 0.50 * b)
			_glow(p, 10.0 * _scale, Color(1.0, 0.96, 0.78, core_a))
			if night:
				_fx.draw_circle(p, 4.2 * _scale, Color(1.0, 0.93, 0.66, 0.65 + 0.35 * b))

	func _draw_moon_and_stars(t: float) -> void:
		var pulse: float = 0.5 + 0.5 * sin(t * 2.0) if motion else 0.5
		var moon_c: Vector2 = _p(Vector2(MOON.x, MOON.y))
		var moon_r: float = MOON.z * _scale
		var moon_a: float = (0.30 + 0.16 * pulse) if night else (0.18 + 0.12 * pulse)
		_glow(moon_c, moon_r * (1.60 + 0.14 * pulse), Color(1.0, 0.86, 0.50, moon_a))
		for i: int in range(STARS.size()):
			var st: Vector3 = STARS[i]
			var tw: float = 0.5 + 0.5 * sin(t * 2.6 + float(i) * 1.7) if motion else 0.6
			var c: Vector2 = _p(Vector2(st.x, st.y))
			var r: float = st.z * _scale
			_glow(c, r * (1.6 + 0.6 * tw), Color(1.0, 0.85, 0.48, (0.16 + 0.30 * tw) * (1.3 if night else 1.0)))
			if night:
				_sparkle(c, r * (0.60 + 0.35 * tw), Color(1.0, 0.92, 0.70, 0.55 + 0.40 * tw))
			elif tw > 0.55:
				_sparkle(c, r * (0.55 + 0.9 * (tw - 0.55)), Color(1.0, 0.95, 0.78, (tw - 0.55) * 1.8))

	func _draw_night_stars(t: float) -> void:
		for i: int in range(NIGHT_STARS.size()):
			var st: Vector3 = NIGHT_STARS[i]
			var tw: float = 0.5 + 0.5 * sin(t * 2.2 + float(i) * 2.3) if motion else 0.6
			var c: Vector2 = _p(Vector2(st.x, st.y))
			var r: float = st.z * _scale
			_glow(c, r * 2.6, Color(1.0, 0.90, 0.62, 0.14 + 0.22 * tw))
			_sparkle(c, r * (0.70 + 0.50 * tw), Color(1.0, 0.95, 0.82, 0.40 + 0.55 * tw))

	func _sparkle(c: Vector2, r: float, col: Color) -> void:
		if r <= 0.5 or col.a <= 0.0:
			return
		var pts: PackedVector2Array = PackedVector2Array()
		for k: int in range(8):
			var ang: float = float(k) * PI * 0.25 - PI * 0.5
			var rr: float = r if k % 2 == 0 else r * 0.28
			pts.append(c + Vector2(cos(ang), sin(ang)) * rr)
		_fx.draw_colored_polygon(pts, Color(col.r, col.g, col.b, clampf(col.a, 0.0, 1.0)))

	func _draw_quilt_glow(t: float) -> void:
		# Soft warm glow breathing up over the cats and the quilt, with a few light motes rising.
		var breath: float = 0.5 + 0.5 * sin(t * TAU / 3.2) if motion else 0.5
		var c: Vector2 = _p(QUILT_GLOW + Vector2(0.0, -18.0 * breath))
		var r: float = 380.0 * _scale
		var a: float = (0.10 + 0.06 * breath) if night else (0.07 + 0.05 * breath)
		_glow(c, r, Color(1.0, 0.82, 0.50, a))
		if not motion:
			return
		for i: int in range(8):
			var period: float = 2.6 + float(i % 3) * 0.35
			var ph: float = fposmod(t / period + float(i) * 0.37, 1.0)
			var x: float = 150.0 + float(i) * 66.0 + sin(t * 1.4 + float(i)) * 10.0
			var y: float = 780.0 - ph * 230.0
			var fade: float = smoothstep(0.0, 0.2, ph) * (1.0 - smoothstep(0.6, 1.0, ph))
			var mp: Vector2 = _p(Vector2(x, y))
			_glow(mp, 9.0 * _scale, Color(1.0, 0.90, 0.60, 0.55 * fade))
			_fx.draw_circle(mp, 2.2 * _scale, Color(1.0, 0.97, 0.85, 0.75 * fade))

	func _draw_zzz(t: float) -> void:
		if _zzz.is_empty():
			return
		var left_tex: Texture2D = _zzz[0]
		var right_tex: Texture2D = _zzz[_zzz.size() - 1]
		if not motion:
			_draw_z_sprite(left_tex, ZZZ_LEFT_FROM.lerp(ZZZ_LEFT_TO, 0.45), 0.85, 1.0)
			_draw_z_sprite(right_tex, ZZZ_RIGHT_FROM.lerp(ZZZ_RIGHT_TO, 0.45), 0.85, 1.0)
			return
		_draw_z_stream(t, left_tex, ZZZ_LEFT_FROM, ZZZ_LEFT_TO, 0.0)
		_draw_z_stream(t, right_tex, ZZZ_RIGHT_FROM, ZZZ_RIGHT_TO, 0.5)

	## Two staggered zzz per cat: each rises from the cat's head, grows, sways and fades, in a loop.
	func _draw_z_stream(t: float, tex: Texture2D, from: Vector2, to: Vector2, offset: float) -> void:
		for k: int in range(2):
			var ph: float = fposmod(t / ZZZ_PERIOD + float(k) * 0.5 + offset, 1.0)
			var src: Vector2 = from.lerp(to, ph) + Vector2(sin(ph * TAU * 1.5 + offset * 4.0) * 7.0, 0.0)
			var alpha: float = smoothstep(0.0, 0.18, ph) * (1.0 - smoothstep(0.62, 1.0, ph))
			_draw_z_sprite(tex, src, lerpf(0.45, 1.0, ph), alpha)

	func _draw_z_sprite(tex: Texture2D, src_center: Vector2, scale_f: float, alpha: float) -> void:
		if tex == null or alpha <= 0.01:
			return
		var tsz: Vector2 = tex.get_size()
		var w: float = ZZZ_WIDTH * scale_f * _scale
		var sz: Vector2 = Vector2(w, w * tsz.y / maxf(1.0, tsz.x))
		var rect: Rect2 = Rect2(_p(src_center) - sz * 0.5, sz)
		if not night:
			# A soft cocoa rim so the peach zzz read on the cream paper.
			var rim: Color = Color(0.45, 0.30, 0.23, alpha * 0.55)
			var o: float = maxf(1.0, 1.4 * _scale)
			for d: Vector2 in [Vector2(o, 0.0), Vector2(-o, 0.0), Vector2(0.0, o), Vector2(0.0, -o)]:
				_fx.draw_texture_rect(tex, Rect2(rect.position + d, rect.size), false, rim)
		var col: Color = Color(1.0, 0.97, 0.92, alpha) if night else Color(0.97, 0.84, 0.76, alpha)
		_fx.draw_texture_rect(tex, rect, false, col)

	func _draw_progress(t: float) -> void:
		var rect: Rect2 = Rect2(_p(BAR_SRC.position), BAR_SRC.size * _scale)
		# Keep the bar on screen on short screens (the picture is cropped at the bottom there).
		if rect.end.y > size.y - 28.0:
			rect.position.y = size.y - 28.0 - rect.size.y
		var ratio: float = _ratio
		var track: Color = Color(0.36, 0.33, 0.55) if night else Color(1.0, 0.976, 0.933)
		var fill: Color = Color(0.58, 0.78, 0.53)
		var border: Color = Color(0.11, 0.09, 0.20) if night else INK
		UiDraw.draw_soft_shadow(_fx, rect, rect.size.y * 0.5, Color(0.20, 0.14, 0.10, 0.16))
		UiDraw.draw_progress_bar(_fx, rect, ratio, track, fill, border, Color(1.0, 1.0, 1.0, 0.45))
		if _kitten == null:
			return
		var k_h: float = rect.size.y * 2.3
		var k_size: Vector2 = Vector2(k_h * _kitten.get_width() / maxf(1.0, float(_kitten.get_height())), k_h)
		var hop: float = 0.0
		if motion and ratio < 1.0:
			hop = absf(sin(t * PI * 2.4)) * rect.size.y * 0.40
		var inner_w: float = rect.size.x - rect.size.y
		var head_x: float = rect.position.x + rect.size.y * 0.5 + inner_w * ratio
		var k_pos: Vector2 = Vector2(head_x - k_size.x * 0.62, rect.position.y - k_size.y + rect.size.y * 0.30 - hop)
		var shadow_w: float = k_size.x * (0.46 - hop / maxf(1.0, rect.size.y) * 0.12)
		var shadow_c: Vector2 = Vector2(k_pos.x + k_size.x * 0.45, rect.position.y + rect.size.y * 0.18)
		UiDraw.draw_rounded_rect(_fx, Rect2(shadow_c - Vector2(shadow_w * 0.5, 2.5), Vector2(shadow_w, 5.0)), 2.5,
				Color(INK.r, INK.g, INK.b, 0.14))
		var tint: Color = Color(0.90, 0.88, 1.0) if night else Color.WHITE
		_fx.draw_texture_rect(_kitten, Rect2(k_pos, k_size), false, tint)
