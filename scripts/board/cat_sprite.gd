class_name CatSpriteView
extends Control

## One painted cat picture (assets/art/cats/tabby or cats/special) recoloured into a coat by
## res://shaders/cat_recolor.gdshader, set as this node's own material so nothing else drawn by the
## parent is recoloured. The picture keeps its aspect ratio, bottom-centred in the rect.
## Life is applied as transforms: breathing (scale from the bottom centre), hop, shake, cross-fades
## between state pictures. Reduce motion: settled frames, instant swaps.
## Returns quietly (draws nothing, has_picture() false) when the picture is missing, so callers can
## keep a procedural fallback.

const SHADER: Shader = preload("res://shaders/cat_recolor.gdshader")

const STATES: Array[StringName] = [&"waiting", &"looking", &"uneasy", &"uncertain", &"wrong_shape", &"sleeping"]

## kind -> picture names in assets/art/cats/special ("awake" / "sleep"; long also "awake_v" / "sleep_v").
const KIND_PICTURES: Dictionary = {
	&"mystery": {"awake": "mystery_awake", "sleep": "mystery_sleep"},
	&"box": {"awake": "box_awake", "sleep": "box_sleep"},
	&"long": {"awake": "long_h", "sleep": "long_h", "awake_v": "long_v", "sleep_v": "long_v"},
}

## UV y (0 top .. 1 bottom) where each picture's painted ground shadow starts. Below it, light
## low-saturation pixels that are not paws keep their painted beige so the shadow never takes the coat.
const GROUND_UV_Y: Dictionary = {
	"waiting": 0.86,
	"looking": 0.88,
	"uneasy": 0.82,
	"uncertain": 0.86,
	"wrong_shape": 0.84,
	"sleeping": 0.80,
	"mystery_awake": 0.84,
	"mystery_sleep": 0.80,
	"box_awake": 0.80,
	"box_sleep": 0.78,
	"long_h": 0.70,
	"long_v": 0.92,
}

## UV y below which saturated cardboard keeps its painted colour (box pictures only).
const BOX_KEEP_UV_Y: Dictionary = {
	"box_awake": 0.30,
	"box_sleep": 0.20,
}

const FADE_SEC: float = 0.15
const BREATH_AMOUNT: float = 0.025
const BREATH_ASLEEP_SEC: float = 3.2
const BREATH_AWAKE_SEC: float = 2.4
const HOP_SEC: float = 0.34
const SHAKE_SEC: float = 0.42
const REDRAW_INTERVAL_SEC: float = 1.0 / 30.0
const MOTION_RECHECK_SEC: float = 0.5

## The 12 board coats (coat_for_index wraps).
const COAT_NAMES: Array[StringName] = [
	&"ginger_tabby", &"grey_tabby", &"brown_tabby", &"cream", &"black_tuxedo", &"snow_white",
	&"blue_grey", &"chocolate", &"lilac", &"silver_tabby", &"caramel", &"smoke",
]

const _BOARD_COATS: Array[Dictionary] = [
	{"fur": Color("#EDA35E"), "stripe": Color("#B4592A"), "belly": Color("#FFF0DA"), "eye": Color("#D9A63A"), "stripe_strength": 1.0},
	{"fur": Color("#ABA8A6"), "stripe": Color("#57524F"), "belly": Color("#F2EFEB"), "eye": Color("#93B653"), "stripe_strength": 1.0},
	{"fur": Color("#BE8D5E"), "stripe": Color("#5A3920"), "belly": Color("#F4E2C8"), "eye": Color("#8FA647"), "stripe_strength": 1.0},
	{"fur": Color("#F6E1BE"), "stripe": Color("#DDB98A"), "belly": Color("#FFF9EE"), "eye": Color("#6FA8D2"), "stripe_strength": 0.45},
	{"fur": Color("#3B3637"), "stripe": Color("#221D1E"), "belly": Color("#FBF8F3"), "eye": Color("#E6BA3C"), "stripe_strength": 0.2},
	{"fur": Color("#FCF9F4"), "stripe": Color("#E6DFD6"), "belly": Color("#FFFFFF"), "eye": Color("#6AAAE2"), "stripe_strength": 0.15},
	{"fur": Color("#8F9BAE"), "stripe": Color("#687488"), "belly": Color("#DCE1EA"), "eye": Color("#E3A53A"), "stripe_strength": 0.3},
	{"fur": Color("#7D5039"), "stripe": Color("#4C2E1E"), "belly": Color("#CDA98C"), "eye": Color("#DDA43A"), "stripe_strength": 0.35},
	{"fur": Color("#CBB8C6"), "stripe": Color("#A28FA0"), "belly": Color("#F3EAF0"), "eye": Color("#E2B24C"), "stripe_strength": 0.3},
	{"fur": Color("#DADCDF"), "stripe": Color("#4B4E55"), "belly": Color("#F8F8F8"), "eye": Color("#7BB55A"), "stripe_strength": 1.0},
	{"fur": Color("#C9A27E"), "stripe": Color("#9C7656"), "belly": Color("#F6E8D8"), "eye": Color("#7FA9C8"), "stripe_strength": 0.3},
	{"fur": Color("#5F6168"), "stripe": Color("#393A40"), "belly": Color("#AEB0B6"), "eye": Color("#E5B547"), "stripe_strength": 0.25},
]

const _GOLDEN_COAT: Dictionary = {
	"fur": Color("#F6CC62"), "stripe": Color("#C98A22"), "belly": Color("#FFF4D2"), "eye": Color("#C97B18"),
	"stripe_strength": 0.7, "golden": true,
}

## Head anchors per picture in picture UV: Vector4(centre x, centre y, radius x, radius y). Used by
## CatView to place small accessories on the painted head.
const HEAD_UV: Dictionary = {
	"waiting": Vector4(0.44, 0.33, 0.33, 0.24),
	"looking": Vector4(0.42, 0.28, 0.33, 0.22),
	"uneasy": Vector4(0.33, 0.33, 0.26, 0.27),
	"uncertain": Vector4(0.50, 0.37, 0.36, 0.26),
	"wrong_shape": Vector4(0.49, 0.33, 0.33, 0.25),
	"sleeping": Vector4(0.29, 0.36, 0.24, 0.27),
	"mystery_awake": Vector4(0.37, 0.33, 0.30, 0.22),
	"mystery_sleep": Vector4(0.30, 0.38, 0.24, 0.27),
	"box_awake": Vector4(0.40, 0.30, 0.26, 0.24),
	"box_sleep": Vector4(0.33, 0.26, 0.21, 0.20),
	"long_h": Vector4(0.13, 0.48, 0.08, 0.36),
	"long_v": Vector4(0.52, 0.11, 0.30, 0.08),
}

## Board state picture; setter cross-fades to the new picture (instant when motion is off).
var state: StringName = &"waiting":
	set(value):
		var v: StringName = value if STATES.has(value) else &"waiting"
		if state == v:
			return
		state = v
		_refresh_picture(true)

## "" = tabby pictures; &"mystery", &"box", &"long" use the special pictures.
var kind: StringName = &"":
	set(value):
		if kind == value:
			return
		kind = value
		_refresh_picture(false)

var long_vertical: bool = false:
	set(value):
		if long_vertical == value:
			return
		long_vertical = value
		_refresh_picture(false)

## From coat_for_look / coat_for_index; setter updates the shader uniforms.
var coat: Dictionary = {}:
	set(value):
		coat = value
		_apply_coat()

## Gentle scale 1 +/- 0.025 from the bottom centre (3.2 s asleep, 2.4 s awake).
var breathing: bool = true:
	set(value):
		if breathing == value:
			return
		breathing = value
		_sync_process()
		_sync_canvas_transform()

## Flat muted silhouette (locked portraits).
var silhouette: bool = false:
	set(value):
		if silhouette == value:
			return
		silhouette = value
		_apply_coat()

## Mirror the picture left / right.
var flip_h: bool = false:
	set(value):
		if flip_h == value:
			return
		flip_h = value
		_redraw_canvas()

## Extra pose driven by the owner (squash / stretch / tilt / bob), around the bottom centre.
var pose_scale: Vector2 = Vector2.ONE:
	set(value):
		if pose_scale.is_equal_approx(value):
			return
		pose_scale = value
		_sync_canvas_transform()
var pose_rotation: float = 0.0:
	set(value):
		if is_equal_approx(pose_rotation, value):
			return
		pose_rotation = value
		_sync_canvas_transform()
var pose_offset: Vector2 = Vector2.ZERO:
	set(value):
		if pose_offset.is_equal_approx(value):
			return
		pose_offset = value
		_sync_canvas_transform()

static var _shared_mat_cache: Dictionary = {}
const _SHARED_MAT_MAX: int = 128

var _material: ShaderMaterial = null
var _use_shared_mat: bool = false
var _canvas: Control = null
var _tex: Texture2D = null
var _tex_name: String = ""
var _prev_tex: Texture2D = null
var _prev_name: String = ""
var _fade: float = 1.0
var _breath_time: float = 0.0
var _redraw_accum: float = 0.0
var _motion_check_accum: float = 0.0
var _motion_off_cached: bool = false
var _hop_tween: Tween = null
var _shake_tween: Tween = null
var _hop_amount: float = 0.0:
	set(value):
		_hop_amount = value
		_sync_canvas_transform()
var _shake_amount: float = 0.0:
	set(value):
		_shake_amount = value
		_sync_canvas_transform()


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_material = ShaderMaterial.new()
	_material.shader = SHADER
	material = _material
	# Child Control renders the static texture once and inherits the recolour material, while
	# breathing / hop / shake / pose update only its GPU transform (0 _draw() rebuilds per frame!).
	_canvas = Control.new()
	_canvas.name = "SpriteCanvas"
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.use_parent_material = true
	_canvas.draw.connect(_on_canvas_draw)
	add_child(_canvas)
	resized.connect(_on_resized)
	if coat.is_empty():
		coat = coat_for_index(0)
	_refresh_picture(false)
	set_process(false)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if not visibility_changed.is_connected(_sync_process):
		visibility_changed.connect(_sync_process)
	_motion_off_cached = _motion_off()
	_on_resized()
	_sync_process()
	_redraw_canvas()


func _exit_tree() -> void:
	_kill_tween(_hop_tween)
	_kill_tween(_shake_tween)
	_hop_tween = null
	_shake_tween = null
	_hop_amount = 0.0
	_shake_amount = 0.0
	set_process(false)


# --- Public API -------------------------------------------------------------------------------

## Small happy hop (placement / wake).
func hop() -> void:
	_kill_tween(_hop_tween)
	_hop_tween = null
	if not is_inside_tree() or _motion_off():
		_hop_amount = 0.0
		return
	_hop_amount = 0.0
	_hop_tween = create_tween()
	_hop_tween.tween_property(self, "_hop_amount", 1.0, HOP_SEC * 0.42) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_hop_tween.tween_property(self, "_hop_amount", 0.0, HOP_SEC * 0.58) \
		.set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)


## Restless shake (uneasy / wrong shape).
func shake() -> void:
	_kill_tween(_shake_tween)
	_shake_tween = null
	_shake_amount = 0.0
	if not is_inside_tree() or _motion_off():
		return
	_shake_tween = create_tween()
	_shake_tween.tween_property(self, "_shake_amount", 1.0, SHAKE_SEC).from(0.0) \
		.set_trans(Tween.TRANS_LINEAR)
	_shake_tween.tween_callback(_on_shake_done)


func is_hopping() -> bool:
	return _hop_tween != null and _hop_tween.is_valid() and _hop_tween.is_running()


func is_shaking() -> bool:
	return _shake_tween != null and _shake_tween.is_valid() and _shake_tween.is_running()


func is_fading() -> bool:
	return _prev_tex != null and _fade < 1.0


## True when the current picture loaded (false = caller should draw its fallback).
func has_picture() -> bool:
	return _tex != null


## Picture file name of the current state ("waiting", "box_sleep", "long_v", ...).
func picture_name() -> String:
	return _tex_name


func current_texture() -> Texture2D:
	return _tex


## Where the current picture sits (no motion applied), in local coordinates.
func picture_rect() -> Rect2:
	return _fit_rect(_tex)


## Current motion transform (breathing, hop, shake, pose) in local coordinates.
func picture_transform() -> Transform2D:
	return _motion_xform()


## Head anchor of the current picture in local coordinates (x, y = centre; z, w = radii).
func head_anchor() -> Vector4:
	var r: Rect2 = picture_rect()
	var a: Vector4 = HEAD_UV.get(_tex_name, Vector4(0.5, 0.33, 0.3, 0.24)) as Vector4
	var ax: float = (1.0 - a.x) if flip_h else a.x
	return Vector4(r.position.x + r.size.x * ax, r.position.y + r.size.y * a.y, r.size.x * a.z, r.size.y * a.w)


## Re-reads the reduce-motion setting (settled frames when on).
func refresh_motion() -> void:
	_motion_off_cached = _motion_off()
	if _motion_off_cached:
		_fade = 1.0
		_prev_tex = null
		_kill_tween(_hop_tween)
		_kill_tween(_shake_tween)
		_hop_amount = 0.0
		_shake_amount = 0.0
	_sync_process()
	_sync_canvas_transform()
	_redraw_canvas()


static func coat_count() -> int:
	return _BOARD_COATS.size()


## 12 board coats, i wraps: ginger tabby, grey tabby, brown tabby, cream, black tuxedo (white belly),
## snow white, blue-grey, chocolate, lilac, silver tabby, caramel, smoke.
static func coat_for_index(i: int) -> Dictionary:
	var src: Dictionary = _BOARD_COATS[posmod(i, _BOARD_COATS.size())]
	var out: Dictionary = src.duplicate()
	out["name"] = COAT_NAMES[posmod(i, COAT_NAMES.size())]
	return out


static func golden_coat() -> Dictionary:
	var out: Dictionary = _GOLDEN_COAT.duplicate()
	out["name"] = &"golden"
	return out


## CatCatalog.look(id) / SignatureCats.look(room) colours -> coat (fur, pattern_color, eyes; golden).
static func coat_for_look(look: Dictionary) -> Dictionary:
	if look.is_empty():
		return coat_for_index(0)
	var fur: Color = look.get("fur", Color("#F2D6B3")) as Color
	var eye: Color = Color("#8FA647")
	var raw_eyes: Variant = look.get("eyes", null)
	if raw_eyes is Array and (raw_eyes as Array).size() > 0 and (raw_eyes as Array)[0] is Color:
		eye = (raw_eyes as Array)[0] as Color
	var is_golden: bool = bool(look.get("golden", false)) or fur.is_equal_approx(Color("#F8D476"))
	if is_golden:
		var g: Dictionary = golden_coat()
		g["eye"] = eye
		return g
	var pattern: String = String(look.get("pattern", &""))
	var pc: Color = look.get("pattern_color", fur.darkened(0.3)) as Color
	var strength: float = 0.15
	match pattern:
		"tabby":
			strength = 1.0
		"mane":
			strength = 0.6
		"spots":
			strength = 0.75
		"calico":
			strength = 0.65
		"points", "van":
			strength = 0.55
		"plush":
			strength = 0.3
		"tuxedo", "boots":
			strength = 0.25
		"stars":
			strength = 0.3
		_:
			strength = 0.15
	var stripe: Color = pc
	# A pattern lighter than the fur (stars, cream points) cannot be stripes: shade the fur instead.
	if pc.get_luminance() > fur.get_luminance() - 0.06:
		stripe = fur.darkened(0.22)
		strength = minf(strength, 0.4)
	var belly: Color = fur.lerp(Color("#FFF9F0"), 0.6)
	if pattern in ["tuxedo", "boots", "van", "calico", "points"]:
		belly = Color("#FBF8F3")
	elif fur.get_luminance() < 0.35:
		belly = fur.lerp(Color("#FFF9F0"), 0.45)
	return {
		"fur": fur,
		"stripe": stripe,
		"belly": belly,
		"eye": eye,
		"stripe_strength": strength,
		"golden": false,
		"name": StringName("look_" + pattern),
	}


# --- Internals --------------------------------------------------------------------------------

func _picture_for_state() -> String:
	var sleeping: bool = state == &"sleeping"
	if KIND_PICTURES.has(kind):
		var pics: Dictionary = KIND_PICTURES[kind] as Dictionary
		var key: String = "sleep" if sleeping else "awake"
		if long_vertical and pics.has(key + "_v"):
			key += "_v"
		return str(pics.get(key, ""))
	return String(state)


func _load_picture(pic: String) -> Texture2D:
	if pic.is_empty():
		return null
	if KIND_PICTURES.has(kind):
		return ArtAssets.special_cat(pic)
	return ArtAssets.tabby(pic)


func _refresh_picture(fade: bool) -> void:
	var pic: String = _picture_for_state()
	if pic == _tex_name and _tex != null:
		return
	var tex: Texture2D = _load_picture(pic)
	var animate: bool = fade and _tex != null and tex != null and is_inside_tree() and not _motion_off()
	if animate:
		_prev_tex = _tex
		_prev_name = _tex_name
		_fade = 0.0
	else:
		_prev_tex = null
		_prev_name = ""
		_fade = 1.0
	_tex = tex
	_tex_name = pic
	_apply_picture_uniforms()
	_sync_process()
	_redraw_canvas()


## Opt-in material sharing for board cats so identical coat+picture states reuse one cached
## ShaderMaterial (reducing unique shader state switches on large mobile boards).
func enable_shared_material() -> void:
	if _use_shared_mat:
		return
	_use_shared_mat = true
	_sync_shared_material()


static func clear_shared_materials() -> void:
	_shared_mat_cache.clear()


func _sync_shared_material() -> void:
	var c: Dictionary = coat if not coat.is_empty() else coat_for_index(0)
	var fur: Color = c.get("fur", Color("#BE8D5E")) as Color
	var stripe: Color = c.get("stripe", fur.darkened(0.35)) as Color
	var belly: Color = c.get("belly", fur.lightened(0.6)) as Color
	var eye: Color = c.get("eye", Color("#8FA647")) as Color
	var str_s: float = clampf(float(c.get("stripe_strength", 1.0)), 0.0, 1.0)
	var sil_f: float = 1.0 if silhouette else 0.0
	var ground_y: float = float(GROUND_UV_Y.get(_tex_name, 2.0))
	var has_box: bool = BOX_KEEP_UV_Y.has(_tex_name)
	var keep_y: float = float(BOX_KEEP_UV_Y[_tex_name]) if has_box else 2.0
	var key: String = "%s|%s|%s|%s|%.2f|%.0f|%.2f|%.2f" % [
		fur.to_html(false), stripe.to_html(false), belly.to_html(false), eye.to_html(false),
		str_s, sil_f, ground_y, keep_y
	]
	var mat: ShaderMaterial
	if _shared_mat_cache.has(key):
		mat = _shared_mat_cache[key] as ShaderMaterial
	else:
		mat = ShaderMaterial.new()
		mat.shader = SHADER
		mat.set_shader_parameter("fur_color", Vector3(fur.r, fur.g, fur.b))
		mat.set_shader_parameter("stripe_color", Vector3(stripe.r, stripe.g, stripe.b))
		mat.set_shader_parameter("belly_color", Vector3(belly.r, belly.g, belly.b))
		mat.set_shader_parameter("eye_color", Vector3(eye.r, eye.g, eye.b))
		mat.set_shader_parameter("stripe_strength", str_s)
		mat.set_shader_parameter("silhouette", sil_f)
		mat.set_shader_parameter("ground_uv_y", ground_y)
		if has_box:
			mat.set_shader_parameter("keep_saturation", 0.49)
			mat.set_shader_parameter("keep_value", 0.68)
			mat.set_shader_parameter("keep_uv_y", keep_y)
		else:
			mat.set_shader_parameter("keep_saturation", 2.0)
			mat.set_shader_parameter("keep_uv_y", 2.0)
		if _shared_mat_cache.size() >= _SHARED_MAT_MAX:
			_shared_mat_cache.clear()
		_shared_mat_cache[key] = mat
	_material = mat
	material = mat


func _apply_picture_uniforms() -> void:
	if _use_shared_mat:
		_sync_shared_material()
		return
	if _material == null:
		return
	_material.set_shader_parameter("ground_uv_y", float(GROUND_UV_Y.get(_tex_name, 2.0)))
	if BOX_KEEP_UV_Y.has(_tex_name):
		_material.set_shader_parameter("keep_saturation", 0.49)
		_material.set_shader_parameter("keep_value", 0.68)
		_material.set_shader_parameter("keep_uv_y", float(BOX_KEEP_UV_Y[_tex_name]))
	else:
		_material.set_shader_parameter("keep_saturation", 2.0)
		_material.set_shader_parameter("keep_uv_y", 2.0)


func _apply_coat() -> void:
	if _use_shared_mat:
		_sync_shared_material()
		_redraw_canvas()
		return
	if _material == null:
		return
	var c: Dictionary = coat if not coat.is_empty() else coat_for_index(0)
	var fur: Color = c.get("fur", Color("#BE8D5E")) as Color
	var stripe: Color = c.get("stripe", fur.darkened(0.35)) as Color
	var belly: Color = c.get("belly", fur.lightened(0.6)) as Color
	var eye: Color = c.get("eye", Color("#8FA647")) as Color
	_material.set_shader_parameter("fur_color", Vector3(fur.r, fur.g, fur.b))
	_material.set_shader_parameter("stripe_color", Vector3(stripe.r, stripe.g, stripe.b))
	_material.set_shader_parameter("belly_color", Vector3(belly.r, belly.g, belly.b))
	_material.set_shader_parameter("eye_color", Vector3(eye.r, eye.g, eye.b))
	_material.set_shader_parameter("stripe_strength", clampf(float(c.get("stripe_strength", 1.0)), 0.0, 1.0))
	_material.set_shader_parameter("silhouette", 1.0 if silhouette else 0.0)
	_apply_picture_uniforms()
	_redraw_canvas()


func _fit_rect(tex: Texture2D) -> Rect2:
	if tex == null or size.x <= 0.0 or size.y <= 0.0:
		return Rect2(Vector2.ZERO, size)
	var ts: Vector2 = tex.get_size()
	if ts.x <= 0.0 or ts.y <= 0.0:
		return Rect2(Vector2.ZERO, size)
	var k: float = minf(size.x / ts.x, size.y / ts.y)
	var d: Vector2 = ts * k
	return Rect2(Vector2((size.x - d.x) * 0.5, size.y - d.y), d)


func _breath_value() -> float:
	if not breathing or _motion_off_cached:
		return 0.0
	var period: float = BREATH_ASLEEP_SEC if state == &"sleeping" else BREATH_AWAKE_SEC
	return sin(_breath_time * TAU / period) * BREATH_AMOUNT


func _motion_xform() -> Transform2D:
	var pivot: Vector2 = Vector2(size.x * 0.5, size.y)
	var b: float = _breath_value()
	var hop_up: float = _hop_amount * size.y * 0.10
	var squash: float = _hop_amount * 0.04
	var sc: Vector2 = Vector2(
		pose_scale.x * (1.0 + b * 0.45) * (1.0 - squash),
		pose_scale.y * (1.0 + b) * (1.0 + squash)
	)
	var rot: float = pose_rotation
	var shake_dx: float = 0.0
	if _shake_amount > 0.0 and _shake_amount < 1.0:
		var decay: float = 1.0 - _shake_amount
		var wave: float = sin(_shake_amount * TAU * 3.0)
		rot += wave * 0.07 * decay
		shake_dx = wave * size.x * 0.025 * decay
	var xf: Transform2D = Transform2D(rot, sc, 0.0, pivot + pose_offset + Vector2(shake_dx, -hop_up))
	return xf * Transform2D(0.0, -pivot)


func _on_resized() -> void:
	if _canvas != null:
		_canvas.size = size
		_sync_canvas_transform()
		_canvas.queue_redraw()


func _redraw_canvas() -> void:
	if _canvas != null:
		_canvas.queue_redraw()


func _sync_canvas_transform() -> void:
	if _canvas == null:
		return
	var b: float = _breath_value()
	var hop_up: float = _hop_amount * size.y * 0.10
	var squash: float = _hop_amount * 0.04
	var sc: Vector2 = Vector2(
		pose_scale.x * (1.0 + b * 0.45) * (1.0 - squash),
		pose_scale.y * (1.0 + b) * (1.0 + squash)
	)
	var rot: float = pose_rotation
	var shake_dx: float = 0.0
	if _shake_amount > 0.0 and _shake_amount < 1.0:
		var decay: float = 1.0 - _shake_amount
		var wave: float = sin(_shake_amount * TAU * 3.0)
		rot += wave * 0.07 * decay
		shake_dx = wave * size.x * 0.025 * decay
	_canvas.pivot_offset = Vector2(size.x * 0.5, size.y)
	_canvas.scale = sc
	_canvas.rotation = rot
	_canvas.position = pose_offset + Vector2(shake_dx, -hop_up)


func _on_canvas_draw() -> void:
	if _canvas == null or _tex == null:
		return
	if _prev_tex != null and _fade < 1.0:
		_draw_picture(_canvas, _prev_tex, clampf(1.0 - _fade, 0.0, 1.0))
		_draw_picture(_canvas, _tex, clampf(_fade * 1.6, 0.0, 1.0))
	else:
		_draw_picture(_canvas, _tex, 1.0)


func _draw_picture(ci: CanvasItem, tex: Texture2D, alpha: float) -> void:
	if alpha <= 0.001:
		return
	var r: Rect2 = _fit_rect(tex)
	if flip_h:
		# A negative width flips the texture in place (the rect keeps its position).
		r = Rect2(r.position, Vector2(-r.size.x, r.size.y))
	ci.draw_texture_rect(tex, r, false, Color(1.0, 1.0, 1.0, alpha))


func _process(delta: float) -> void:
	_motion_check_accum += delta
	if _motion_check_accum >= MOTION_RECHECK_SEC:
		_motion_check_accum = 0.0
		var off: bool = _motion_off()
		if off != _motion_off_cached:
			_motion_off_cached = off
			_sync_canvas_transform()
	if _prev_tex != null:
		if _motion_off_cached:
			_fade = 1.0
		else:
			_fade += delta / FADE_SEC
		if _fade >= 1.0:
			_fade = 1.0
			_prev_tex = null
			_prev_name = ""
		_redraw_canvas()
	if breathing and not _motion_off_cached:
		_breath_time += delta
		_redraw_accum += delta
		if _redraw_accum >= REDRAW_INTERVAL_SEC:
			_redraw_accum = 0.0
			_sync_canvas_transform()
	_sync_process()


func _sync_process() -> void:
	var want: bool = (
		is_inside_tree()
		and is_visible_in_tree()
		and _tex != null
		and (breathing or _prev_tex != null)
	)
	if is_processing() != want:
		set_process(want)


func _on_shake_done() -> void:
	_shake_amount = 0.0
	_shake_tween = null


func _kill_tween(t: Tween) -> void:
	if t != null and t.is_valid():
		t.kill()


func _motion_off() -> bool:
	if not is_inside_tree():
		return false
	var sm: Node = get_node_or_null("/root/SaveManager")
	if sm != null and sm.has_method("get_value"):
		return bool(sm.call("get_value", "settings.reduce_motion", false))
	return false
