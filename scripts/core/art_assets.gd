class_name ArtAssets
extends RefCounted

## Centralized cached texture & 9-slice StyleBox loader for Uykucu Kediler's art pack.
## Zero autoload dependencies (safe in headless SceneTree tests).

const ART_ROOT: String = "res://assets/art/"

static var _tex_cache: Dictionary = {}
static var _style_cache: Dictionary = {}
static var _sized_cache: Dictionary = {}


static func tex(rel_path: String) -> Texture2D:
	if _tex_cache.has(rel_path):
		return _tex_cache[rel_path] as Texture2D
	var full: String = ART_ROOT + rel_path
	if not ResourceLoader.exists(full):
		_tex_cache[rel_path] = null
		return null
	var res: Texture2D = ResourceLoader.load(full) as Texture2D
	_tex_cache[rel_path] = res
	return res


static func logo(locale: String, night: bool = false) -> Texture2D:
	var lang: String = "tr" if locale.to_lower().begins_with("tr") else "en"
	var suffix: String = "_night" if night else ""
	return tex("logos/logo_%s%s.png" % [lang, suffix])


static func room(room_index: int, night: bool = false) -> Texture2D:
	var idx: int = clampi(posmod(room_index, 9), 0, 8)
	var tod: String = "night" if night else "day"
	return tex("rooms/room_%02d_%s.jpg" % [idx + 1, tod])


static func floor_tex(room_index: int) -> Texture2D:
	var idx: int = clampi(posmod(room_index, 9), 0, 8)
	return tex("floors/floor_%02d.png" % (idx + 1))


static func floor_for_style(style: StringName, room_index: int = -1) -> Texture2D:
	if room_index >= 0 and room_index < 9:
		return floor_tex(room_index)
	match style:
		&"parquet":
			return tex("floors/floor_01.png")
		&"checker":
			return tex("floors/floor_02.png")
		&"carpet":
			return tex("floors/floor_03.png")
		&"grass":
			return tex("floors/floor_04.png")
		&"knit":
			return tex("floors/floor_06.png")
		&"straw":
			return tex("floors/floor_07.png")
		&"tile":
			return tex("floors/floor_08.png")
		&"tatami":
			return tex("floors/floor_09.png")
		_:
			return tex("floors/floor_01.png")


static func blanket(color_index: int) -> Texture2D:
	var idx: int = posmod(color_index, 6)
	return tex("blankets/blanket_%d.png" % idx)


static func blanket_state(state_name: String) -> Texture2D:
	return tex("blankets/blanket_%s.png" % state_name)


static func poof(frame_idx: int) -> Texture2D:
	var idx: int = clampi(frame_idx, 0, 2) + 1
	return tex("blankets/poof_%d.png" % idx)


static func badge(kind: String) -> Texture2D:
	return tex("board/badge_%s.png" % kind)


static func special_icon(kind: String) -> Texture2D:
	return tex("board/special_%s.png" % kind)


static func board_tex(name: String) -> Texture2D:
	return tex("board/%s.png" % name)


static func vfx(name: String) -> Texture2D:
	return tex("vfx/%s.png" % name)


static func tabby(state_name: String) -> Texture2D:
	return tex("cats/tabby/%s.png" % state_name)


static func pamuk(pose_name: String) -> Texture2D:
	return tex("cats/pamuk/%s.png" % pose_name)


static func special_cat(name: String) -> Texture2D:
	return tex("cats/special/%s.png" % name)


static func intro_art(kind: String) -> Texture2D:
	return tex("cats/intro/intro_%s.png" % kind)


static func album_cat(cat_id: String) -> Texture2D:
	return tex("cats/album/%s.png" % cat_id)


static func obstacle(style: StringName, variant: int = 0) -> Texture2D:
	var v: int = absi(variant)
	match style:
		&"plant":
			return tex("props/obs_plant_%d.png" % (v % 3))
		&"teapot":
			return tex("props/obs_teapot_%d.png" % (v % 2))
		&"cup":
			return tex("props/obs_cup_0.png")
		&"books":
			return tex("props/obs_books_%d.png" % (v % 2))
		&"flower_pot":
			return tex("props/obs_flower_pot_0.png")
		&"watering_can":
			return tex("props/obs_watering_can_0.png")
		&"box":
			return tex("props/obs_box_0.png")
		&"chest":
			return tex("props/obs_chest_0.png")
		&"woodpile":
			return tex("props/obs_woodpile_%d.png" % (v % 2))
		&"sandcastle":
			return tex("props/obs_sandcastle_0.png")
		&"shell":
			return tex("props/obs_shell_0.png")
		&"geranium":
			return tex("props/obs_geranium_0.png")
		&"simit_tray":
			return tex("props/obs_simit_tray_0.png")
		&"bonsai":
			return tex("props/obs_bonsai_0.png")
		&"stone_lantern":
			return tex("props/obs_stone_lantern_0.png")
		_:
			return tex("props/obs_plant_0.png")


static func thanks_prop(room_index: int) -> Texture2D:
	var idx: int = clampi(posmod(room_index, 9), 0, 8)
	return tex("props/thanks_%02d.png" % (idx + 1))


static func icon(name: String) -> Texture2D:
	return tex("ui/icons/%s.png" % name)


static func slot_icon(slot: String) -> Texture2D:
	return tex("ui/icons/slot_%s.png" % slot)


static func kit(name: String) -> Texture2D:
	return tex("ui/kit/%s.png" % name)


static func cat_house_room(room_id: String, dominant_style: int = 0) -> Texture2D:
	if room_id == "bedroom":
		if dominant_style >= 3:
			return tex("cat_house/bedroom_starry_velvet_night.jpg")
		return tex("cat_house/bedroom_scandinavian_wood.jpg")
	if dominant_style == 1:
		return tex("cat_house/living_pastel_meadow.jpg")
	if dominant_style == 3:
		return tex("cat_house/bedroom_starry_velvet_night.jpg")
	return tex("cat_house/living_warm_classic.jpg")


static func polaroid_frame() -> Texture2D:
	return tex("cat_house/polaroid_frame.png")


static func pajama_stage(stage_idx: int) -> Texture2D:
	var idx: int = clampi(stage_idx, 0, 6)
	return tex("pajama/stage_%d.png" % idx)


static func pajama_grand() -> Texture2D:
	return tex("pajama/grand_reward_cat.png")


static func zen_header() -> Texture2D:
	return tex("zen/zen_header_cat.png")


static func zen_shape(shape_name: String) -> Texture2D:
	var key: String = "rect" if shape_name.is_empty() else shape_name
	return tex("zen/shape_%s.png" % key)


static func good_night_bg() -> Texture2D:
	return tex("screens/good_night_bg.jpg")


static func loading_bg(locale: String) -> Texture2D:
	var lang: String = "tr" if locale.to_lower().begins_with("tr") else "en"
	return tex("screens/loading_bg_%s.jpg" % lang)


static func loading_kitten() -> Texture2D:
	return tex("screens/loading_kitten.png")


## Draws a texture centered inside `rect` preserving its aspect ratio. Returns the destination rect.
static func draw_contain(
	canvas: CanvasItem,
	texture: Texture2D,
	rect: Rect2,
	modulate: Color = Color.WHITE,
	flip_h: bool = false
) -> Rect2:
	if canvas == null or texture == null or rect.size.x <= 0.5 or rect.size.y <= 0.5:
		return Rect2()
	var tsz: Vector2 = texture.get_size()
	if tsz.x <= 0.0 or tsz.y <= 0.0:
		return Rect2()
	var scale: float = minf(rect.size.x / tsz.x, rect.size.y / tsz.y)
	var dst_sz: Vector2 = tsz * scale
	var dst_pos: Vector2 = rect.position + (rect.size - dst_sz) * 0.5
	var dst: Rect2 = Rect2(dst_pos, dst_sz)
	if flip_h:
		canvas.draw_texture_rect(texture, Rect2(dst_pos, Vector2(-dst_sz.x, dst_sz.y)), false, modulate)
	else:
		canvas.draw_texture_rect(texture, dst, false, modulate)
	return dst


## Draws a texture covering `rect` completely via center-crop (never stretches/distorts).
static func draw_cover(
	canvas: CanvasItem,
	texture: Texture2D,
	rect: Rect2,
	modulate: Color = Color.WHITE
) -> void:
	if canvas == null or texture == null or rect.size.x <= 0.5 or rect.size.y <= 0.5:
		return
	var tsz: Vector2 = texture.get_size()
	if tsz.x <= 0.0 or tsz.y <= 0.0:
		return
	var target_aspect: float = rect.size.x / rect.size.y
	var src_aspect: float = tsz.x / tsz.y
	var src: Rect2 = Rect2(Vector2.ZERO, tsz)
	if src_aspect > target_aspect:
		var new_w: float = tsz.y * target_aspect
		src.position.x = (tsz.x - new_w) * 0.5
		src.size.x = new_w
	else:
		var new_h: float = tsz.x / target_aspect
		src.position.y = (tsz.y - new_h) * 0.5
		src.size.y = new_h
	canvas.draw_texture_rect_region(texture, rect, src, modulate)


## Builds or retrieves a cached 9-slice StyleBoxTexture (great for blankets, panels, pills).
static func nine_patch_style(
	texture: Texture2D,
	margin_l: float,
	margin_t: float,
	margin_r: float,
	margin_b: float,
	tile_center: bool = true,
	modulate: Color = Color.WHITE
) -> StyleBoxTexture:
	if texture == null:
		return null
	var key: String = "%d|%.1f|%.1f|%.1f|%.1f|%s|%s" % [
		texture.get_instance_id(), margin_l, margin_t, margin_r, margin_b,
		"T" if tile_center else "S", modulate.to_html(true)
	]
	if _style_cache.has(key):
		return _style_cache[key] as StyleBoxTexture
	var sb: StyleBoxTexture = StyleBoxTexture.new()
	sb.texture = texture
	sb.texture_margin_left = margin_l
	sb.texture_margin_top = margin_t
	sb.texture_margin_right = margin_r
	sb.texture_margin_bottom = margin_b
	var mode: StyleBoxTexture.AxisStretchMode = StyleBoxTexture.AXIS_STRETCH_MODE_TILE if tile_center \
			else StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
	sb.axis_stretch_horizontal = mode
	sb.axis_stretch_vertical = mode
	sb.modulate_color = modulate
	_style_cache[key] = sb
	return sb


## Draws a crisp 9-slice texture directly inside a Control's _draw() call.
static func draw_nine_patch(
	canvas: CanvasItem,
	texture: Texture2D,
	rect: Rect2,
	margin: float = 28.0,
	modulate: Color = Color.WHITE,
	tile_center: bool = true
) -> void:
	if canvas == null or texture == null or rect.size.x <= 1.0 or rect.size.y <= 1.0:
		return
	var tsz: Vector2 = texture.get_size()
	var mx: float = minf(margin, minf(tsz.x * 0.42, rect.size.x * 0.45))
	var my: float = minf(margin, minf(tsz.y * 0.42, rect.size.y * 0.45))
	var sb: StyleBoxTexture = nine_patch_style(texture, mx, my, mx, my, tile_center, modulate)
	if sb != null:
		canvas.draw_style_box(sb, rect)


## Returns a cached aspect-preserved ImageTexture fitted inside max_px x max_px (or exact height if fit_height).
static func sized_texture(texture: Texture2D, max_px: int, fit_height: bool = false) -> Texture2D:
	if texture == null or max_px <= 0:
		return texture
	var key: String = "%d|%d|%s" % [texture.get_instance_id(), max_px, "H" if fit_height else "M"]
	if _sized_cache.has(key):
		return _sized_cache[key] as Texture2D
	var img: Image = texture.get_image()
	if img == null or img.is_empty():
		return texture
	var w: int = img.get_width()
	var h: int = img.get_height()
	if w <= 0 or h <= 0:
		return texture
	var sc: float = float(max_px) / float(h if fit_height else maxi(w, h))
	var nw: int = maxi(1, roundi(float(w) * sc))
	var nh: int = maxi(1, roundi(float(h) * sc))
	img.resize(nw, nh, Image.INTERPOLATE_LANCZOS)
	var out: ImageTexture = ImageTexture.create_from_image(img)
	_sized_cache[key] = out
	return out


## Attaches a crisp full-color pre-scaled icon to any Button without theme dark-tint or squishing.
static func apply_button_icon(btn: Button, texture: Texture2D, max_px: int = 28, sep: int = 8) -> void:
	if btn == null or texture == null:
		return
	btn.icon = sized_texture(texture, max_px)
	btn.expand_icon = false
	btn.add_theme_constant_override("h_separation", sep)
	btn.add_theme_color_override("icon_normal_color", Color.WHITE)
	btn.add_theme_color_override("icon_hover_color", Color.WHITE)
	btn.add_theme_color_override("icon_pressed_color", Color(0.95, 0.95, 0.95, 1.0))
	btn.add_theme_color_override("icon_hover_pressed_color", Color(0.95, 0.95, 0.95, 1.0))
	btn.add_theme_color_override("icon_focus_color", Color.WHITE)
	btn.add_theme_color_override("icon_disabled_color", Color(1.0, 1.0, 1.0, 0.45))


## Storybook outline color matching the illustrated UI kit (espresso in Day, deep indigo or cream in Night).
static func outline_color(is_night: bool, light_rim: bool = false) -> Color:
	if is_night:
		return Color("#E9DEC9") if light_rim else Color("#19132B")
	return Color("#4A3B32")


## Builds a hand-drawn storybook rounded StyleBoxFlat with crisp bold outline and warm drop bevel.
static func make_storybook_box(
	fill: Color,
	border: Color,
	radius: int = 28,
	border_w: int = 3,
	shadow_col: Color = Color(0.29, 0.23, 0.20, 0.22),
	shadow_sz: int = 6,
	shadow_off: Vector2 = Vector2(0.0, 4.0),
	mx: float = 20.0,
	my: float = 16.0
) -> StyleBoxFlat:
	var box: StyleBoxFlat = StyleBoxFlat.new()
	box.bg_color = fill
	box.set_corner_radius_all(radius)
	box.corner_detail = 12
	box.anti_aliasing = true
	box.anti_aliasing_size = 1.0
	box.set_border_width_all(border_w)
	box.border_color = border
	box.shadow_color = shadow_col
	box.shadow_size = shadow_sz
	box.shadow_offset = shadow_off
	box.content_margin_left = mx
	box.content_margin_right = mx
	box.content_margin_top = my
	box.content_margin_bottom = my
	return box


## Applies the warm peach-coral primary button style (matching main_menu_day & result_card mockups).
static func style_primary_button(
	btn: Button,
	is_night: bool,
	margin_x: float = 26.0,
	margin_y: float = 18.0,
	radius: int = 36
) -> void:
	if btn == null:
		return
	var fill: Color = Color("#D68E6F") if is_night else Color("#F5A582")
	var border: Color = outline_color(is_night, false)
	var text_col: Color = Color("#231B36") if is_night else Color("#4A3B32")
	var sh: Color = Color(0.06, 0.04, 0.14, 0.42) if is_night else Color(0.29, 0.23, 0.20, 0.26)
	var nbox: StyleBoxFlat = make_storybook_box(fill, border, radius, 3, sh, 6, Vector2(0.0, 5.0), margin_x, margin_y)
	var hbox: StyleBoxFlat = make_storybook_box(fill.lightened(0.05), border, radius, 3, sh, 7, Vector2(0.0, 5.0), margin_x, margin_y)
	var pbox: StyleBoxFlat = make_storybook_box(fill.darkened(0.08), border, radius, 3, sh, 2, Vector2(0.0, 2.0), margin_x, margin_y)
	var dbox: StyleBoxFlat = make_storybook_box(Color(fill.r, fill.g, fill.b, 0.50), Color(border.r, border.g, border.b, 0.45), radius, 3, Color(0, 0, 0, 0), 0, Vector2.ZERO, margin_x, margin_y)
	btn.add_theme_stylebox_override("normal", nbox)
	btn.add_theme_stylebox_override("hover", hbox)
	btn.add_theme_stylebox_override("pressed", pbox)
	btn.add_theme_stylebox_override("hover_pressed", pbox.duplicate() as StyleBoxFlat)
	btn.add_theme_stylebox_override("disabled", dbox)
	btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	btn.add_theme_color_override("font_color", text_col)
	btn.add_theme_color_override("font_hover_color", text_col)
	btn.add_theme_color_override("font_pressed_color", text_col.darkened(0.10))
	btn.add_theme_color_override("font_hover_pressed_color", text_col.darkened(0.10))
	btn.add_theme_color_override("font_focus_color", text_col)
	btn.add_theme_color_override("font_disabled_color", Color(text_col.r, text_col.g, text_col.b, 0.48))


## Applies the cozy cream / twilight-indigo storybook secondary button style with crisp 3px outline.
static func style_secondary_button(
	btn: Button,
	is_night: bool,
	fill_override: Color = Color(0, 0, 0, 0),
	margin_x: float = 18.0,
	margin_y: float = 14.0,
	radius: int = 30,
	light_rim_night: bool = false
) -> void:
	if btn == null:
		return
	var fill: Color = fill_override if fill_override.a > 0.01 else (Color("#423964") if is_night else Color("#FFF9EE"))
	var border: Color = outline_color(is_night, light_rim_night)
	var text_col: Color = (Color("#F3E8D8") if fill.get_luminance() < 0.48 else Color("#2A223D")) if is_night else Color("#4A3B32")
	var sh: Color = Color(0.06, 0.04, 0.14, 0.36) if is_night else Color(0.29, 0.23, 0.20, 0.20)
	var nbox: StyleBoxFlat = make_storybook_box(fill, border, radius, 3, sh, 5, Vector2(0.0, 4.0), margin_x, margin_y)
	var hbox: StyleBoxFlat = make_storybook_box(fill.lightened(0.05), border, radius, 3, sh, 6, Vector2(0.0, 4.0), margin_x, margin_y)
	var pbox: StyleBoxFlat = make_storybook_box(fill.darkened(0.07), border, radius, 3, sh, 2, Vector2(0.0, 1.0), margin_x, margin_y)
	var dbox: StyleBoxFlat = make_storybook_box(Color(fill.r, fill.g, fill.b, 0.55), Color(border.r, border.g, border.b, 0.42), radius, 3, Color(0, 0, 0, 0), 0, Vector2.ZERO, margin_x, margin_y)
	btn.add_theme_stylebox_override("normal", nbox)
	btn.add_theme_stylebox_override("hover", hbox)
	btn.add_theme_stylebox_override("pressed", pbox)
	btn.add_theme_stylebox_override("hover_pressed", pbox.duplicate() as StyleBoxFlat)
	btn.add_theme_stylebox_override("disabled", dbox)
	btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	btn.add_theme_color_override("font_color", text_col)
	btn.add_theme_color_override("font_hover_color", text_col)
	btn.add_theme_color_override("font_pressed_color", text_col.darkened(0.10))
	btn.add_theme_color_override("font_hover_pressed_color", text_col.darkened(0.10))
	btn.add_theme_color_override("font_focus_color", text_col)
	btn.add_theme_color_override("font_disabled_color", Color(text_col.r, text_col.g, text_col.b, 0.45))


## Applies the cozy storybook card/panel style with crisp 3px outline & soft bevel shadow.
static func style_card_panel(
	panel: Control,
	is_night: bool,
	fill_override: Color = Color(0, 0, 0, 0),
	mx: float = 20.0,
	my: float = 18.0,
	radius: int = 30,
	light_rim_night: bool = false
) -> void:
	if panel == null:
		return
	var fill: Color = fill_override if fill_override.a > 0.01 else (Color("#3C335C") if is_night else Color("#FFF9EE"))
	var border: Color = outline_color(is_night, light_rim_night)
	var sh: Color = Color(0.06, 0.04, 0.14, 0.38) if is_night else Color(0.29, 0.23, 0.20, 0.18)
	var box: StyleBoxFlat = make_storybook_box(fill, border, radius, 3, sh, 8, Vector2(0.0, 5.0), mx, my)
	panel.add_theme_stylebox_override("panel", box)


## Helper to create an aspect-fitted TextureRect for UI buttons, headers, and cards.
static func make_icon_rect(
	texture: Texture2D,
	sz: Vector2,
	node_name: String = "Icon"
) -> TextureRect:
	var tr_node: TextureRect = TextureRect.new()
	tr_node.name = node_name
	tr_node.texture = texture
	tr_node.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr_node.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr_node.custom_minimum_size = sz
	tr_node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return tr_node
