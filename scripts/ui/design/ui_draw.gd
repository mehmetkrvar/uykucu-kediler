class_name UiDraw
extends RefCounted

## Shared code-drawn CanvasItem primitives for the Stage 1 storybook design system.
## All helpers are static and allocate zero StyleBoxFlat objects during _draw().

const PaletteScript = preload("res://scripts/autoload/palette.gd")

const _BACKDROP_SHADER_CODE: String = """shader_type canvas_item;

uniform vec4 top_col : source_color = vec4(1.0, 0.965, 0.925, 1.0);
uniform vec4 bot_col : source_color = vec4(0.961, 0.898, 0.820, 1.0);
uniform vec4 glow_col : source_color = vec4(1.0, 0.851, 0.557, 0.09);
uniform float grain_amp = 0.016;

void fragment() {
	vec3 col = mix(top_col.rgb, bot_col.rgb, clamp(UV.y, 0.0, 1.0));
	vec2 d = (UV - vec2(0.5, 0.14)) * vec2(1.0, 1.45);
	float glow = exp(-dot(d, d) * 3.8) * glow_col.a;
	col = mix(col, glow_col.rgb, clamp(glow, 0.0, 1.0));
	float n = fract(sin(dot(floor(FRAGCOORD.xy), vec2(12.9898, 78.233))) * 43758.5453);
	col += (n - 0.5) * grain_amp;
	COLOR = vec4(clamp(col, vec3(0.0), vec3(1.0)), 1.0);
}
"""

static var _backdrop_shader: Shader = null
static var _backdrop_day: ShaderMaterial = null
static var _backdrop_night: ShaderMaterial = null


## Builds a closed clockwise contour for a rounded rectangle (last point equals first point).
## Returns an empty array for zero or negative rect sizes.
static func rounded_rect_points(rect: Rect2, radius: float, segments: int = 6) -> PackedVector2Array:
	var pts: PackedVector2Array = PackedVector2Array()
	if rect.size.x <= 0.0 or rect.size.y <= 0.0:
		return pts
	var x0: float = rect.position.x
	var y0: float = rect.position.y
	var x1: float = rect.end.x
	var y1: float = rect.end.y
	var r: float = clampf(radius, 0.0, minf(rect.size.x, rect.size.y) * 0.5)
	if r <= 0.001:
		pts.append(Vector2(x0, y0))
		pts.append(Vector2(x1, y0))
		pts.append(Vector2(x1, y1))
		pts.append(Vector2(x0, y1))
		pts.append(Vector2(x0, y0))
		return pts
	var segs: int = maxi(segments, 1)
	var centers: Array[Vector2] = [
		Vector2(x0 + r, y0 + r),
		Vector2(x1 - r, y0 + r),
		Vector2(x1 - r, y1 - r),
		Vector2(x0 + r, y1 - r),
	]
	var starts: Array[float] = [PI, PI * 1.5, 0.0, PI * 0.5]
	for corner: int in 4:
		var cc: Vector2 = centers[corner]
		var a0: float = starts[corner]
		for step: int in range(segs + 1):
			var a: float = a0 + (PI * 0.5) * (float(step) / float(segs))
			var pt: Vector2 = Vector2(cc.x + cos(a) * r, cc.y + sin(a) * r)
			if pts.is_empty() or pt.distance_squared_to(pts[pts.size() - 1]) > 0.0001:
				pts.append(pt)
	if not pts.is_empty():
		if pts[pts.size() - 1].distance_squared_to(pts[0]) <= 0.0001:
			pts[pts.size() - 1] = pts[0]
		else:
			pts.append(pts[0])
	return pts


## Draws a solid filled rounded rectangle polygon.
static func draw_rounded_rect(ci: CanvasItem, rect: Rect2, radius: float, color: Color) -> void:
	if ci == null or rect.size.x <= 0.0 or rect.size.y <= 0.0 or color.a <= 0.0:
		return
	var poly: PackedVector2Array = _open_polygon(rounded_rect_points(rect, radius, 8))
	if poly.size() >= 3:
		ci.draw_colored_polygon(poly, color)


## Draws a 3-layer soft concentric rounded-rect shadow shifted by offset.
static func draw_soft_shadow(ci: CanvasItem, rect: Rect2, radius: float, color: Color, offset: Vector2 = Vector2(0.0, 4.0)) -> void:
	if ci == null or rect.size.x <= 0.0 or rect.size.y <= 0.0 or color.a <= 0.0:
		return
	var base: Rect2 = Rect2(rect.position + offset, rect.size)
	var spreads: Array[float] = [9.0, 5.0, 2.0]
	var alphas: Array[float] = [0.12, 0.25, 0.45]
	for i: int in 3:
		var spread: float = spreads[i]
		var layer_col: Color = Color(color.r, color.g, color.b, color.a * alphas[i])
		draw_rounded_rect(ci, base.grow(spread), radius + spread, layer_col)


## Draws a vertically shaded rounded rectangle using per-vertex colours (no shader required).
static func draw_gradient_rounded_rect(ci: CanvasItem, rect: Rect2, radius: float, top: Color, bottom: Color) -> void:
	if ci == null or rect.size.x <= 0.0 or rect.size.y <= 0.0:
		return
	if top.a <= 0.0 and bottom.a <= 0.0:
		return
	var poly: PackedVector2Array = _open_polygon(rounded_rect_points(rect, radius, 8))
	if poly.size() < 3:
		return
	var colors: PackedColorArray = PackedColorArray()
	colors.resize(poly.size())
	var inv_h: float = 1.0 / maxf(rect.size.y, 0.0001)
	for i: int in poly.size():
		var t: float = clampf((poly[i].y - rect.position.y) * inv_h, 0.0, 1.0)
		colors[i] = top.lerp(bottom, t)
	ci.draw_polygon(poly, colors)


## Draws a warm top-bevel highlight rim inset softly along the upper edge and corners.
static func draw_inner_rim(ci: CanvasItem, rect: Rect2, radius: float, color: Color, width: float = 1.5) -> void:
	if ci == null or rect.size.x <= 4.0 or rect.size.y <= 4.0 or color.a <= 0.0 or width <= 0.0:
		return
	var inset: float = maxf(1.5, width)
	var inner: Rect2 = rect.grow(-inset)
	if inner.size.x <= 2.0 or inner.size.y <= 2.0:
		return
	var r: float = clampf(radius - inset, 0.0, minf(inner.size.x, inner.size.y) * 0.5)
	if r <= 0.5:
		ci.draw_line(Vector2(inner.position.x + 1.0, inner.position.y),
			Vector2(inner.end.x - 1.0, inner.position.y), color, width, true)
		return
	var pts: PackedVector2Array = PackedVector2Array()
	var tl_c: Vector2 = Vector2(inner.position.x + r, inner.position.y + r)
	var tr_c: Vector2 = Vector2(inner.end.x - r, inner.position.y + r)
	var arc_segs: int = 6
	for i: int in range(arc_segs + 1):
		var a: float = lerpf(PI * 1.14, PI * 1.5, float(i) / float(arc_segs))
		pts.append(tl_c + Vector2(cos(a) * r, sin(a) * r))
	for i: int in range(arc_segs + 1):
		var a: float = lerpf(PI * 1.5, PI * 1.86, float(i) / float(arc_segs))
		var pt: Vector2 = tr_c + Vector2(cos(a) * r, sin(a) * r)
		if pt.distance_squared_to(pts[pts.size() - 1]) > 0.0001:
			pts.append(pt)
	if pts.size() >= 2:
		ci.draw_polyline(pts, color, width, true)


## Draws a quilt-like dashed stitched border inset inside rect via a single batched draw_multiline call.
static func draw_stitched_border(ci: CanvasItem, rect: Rect2, radius: float, color: Color, inset: float = 7.0,
		dash: float = 9.0, gap: float = 6.0, width: float = 2.0) -> void:
	if ci == null or color.a <= 0.0 or width <= 0.0 or dash <= 0.0:
		return
	var inner: Rect2 = rect.grow(-inset)
	if inner.size.x <= 2.0 or inner.size.y <= 2.0:
		return
	var r: float = maxf(0.0, radius - inset)
	var contour: PackedVector2Array = rounded_rect_points(inner, r, 8)
	if contour.size() < 2:
		return
	var lines: PackedVector2Array = PackedVector2Array()
	var period: float = dash + maxf(gap, 0.5)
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
				if step > 0.2:
					lines.append(a.lerp(b, local_pos / seg_len))
					lines.append(a.lerp(b, (local_pos + step) / seg_len))
				local_pos += maxf(step, 0.01)
			else:
				var skip: float = minf(period - phase, seg_len - local_pos)
				local_pos += maxf(skip, 0.01)
		dist += seg_len
	if lines.size() >= 2:
		ci.draw_multiline(lines, color, width, true)


## Draws a pill progress bar using pure polygons and a top sheen stroke (no StyleBoxFlat allocations).
static func draw_progress_bar(ci: CanvasItem, rect: Rect2, ratio: float, track: Color, fill: Color,
		border: Color, sheen: Color) -> void:
	if ci == null or rect.size.x <= 2.0 or rect.size.y <= 2.0:
		return
	var r: float = rect.size.y * 0.5
	var clamped: float = clampf(ratio, 0.0, 1.0)
	draw_rounded_rect(ci, rect, r, track)
	if clamped > 0.0 and fill.a > 0.0:
		var pad: float = clampf(rect.size.y * 0.08, 1.0, 2.5)
		var inner: Rect2 = rect.grow(-pad)
		if inner.size.x > 1.0 and inner.size.y > 1.0:
			var min_w: float = minf(inner.size.x, inner.size.y * 0.5)
			var fw: float = clampf(inner.size.x * clamped, min_w, inner.size.x)
			# Keep tiny fills strictly inside the left semicircular cap.
			var fh: float = minf(inner.size.y, fw)
			var fy: float = inner.position.y + (inner.size.y - fh) * 0.5
			var fill_rect: Rect2 = Rect2(Vector2(inner.position.x, fy), Vector2(fw, fh))
			var fill_r: float = fh * 0.5
			draw_gradient_rounded_rect(ci, fill_rect, fill_r, fill.lightened(0.06), fill.darkened(0.06))
			if sheen.a > 0.0 and fw > fh * 0.85:
				var sheen_inset: float = minf(fh * 0.42, fw * 0.25)
				var sheen_y: float = fill_rect.position.y + fh * 0.26
				var sx0: float = fill_rect.position.x + sheen_inset
				var sx1: float = fill_rect.end.x - sheen_inset
				if sx1 > sx0 + 1.0:
					var sheen_w: float = clampf(fh * 0.14, 1.4, 3.0)
					ci.draw_line(Vector2(sx0, sheen_y), Vector2(sx1, sheen_y), sheen, sheen_w, true)
	if border.a > 0.0:
		var border_pts: PackedVector2Array = rounded_rect_points(rect.grow(-0.75), maxf(0.0, r - 0.75), 8)
		if border_pts.size() >= 2:
			ci.draw_polyline(border_pts, border, 1.5, true)


## Draws a rounded storybook sleep "z" glyph centred at center with the given height.
static func draw_z(ci: CanvasItem, center: Vector2, height: float, color: Color, width: float = 2.0) -> void:
	if ci == null or height <= 1.0 or color.a <= 0.0 or width <= 0.0:
		return
	var hh: float = height * 0.5
	var hw: float = height * 0.42
	var tl: Vector2 = center + Vector2(-hw, -hh)
	var tr: Vector2 = center + Vector2(hw, -hh)
	var bl: Vector2 = center + Vector2(-hw, hh)
	var br: Vector2 = center + Vector2(hw, hh)
	var pts: PackedVector2Array = PackedVector2Array([tl, tr, bl, br])
	ci.draw_polyline(pts, color, width, true)
	var cap_r: float = width * 0.5
	for p: Vector2 in pts:
		ci.draw_circle(p, cap_r, color)


## Returns a cached GL-Compatibility canvas_item ShaderMaterial for the warm paper/night backdrop.
static func backdrop_material(night: bool) -> ShaderMaterial:
	if night and _backdrop_night != null:
		return _backdrop_night
	if not night and _backdrop_day != null:
		return _backdrop_day
	if _backdrop_shader == null:
		_backdrop_shader = Shader.new()
		_backdrop_shader.code = _BACKDROP_SHADER_CODE
	var mat: ShaderMaterial = ShaderMaterial.new()
	mat.shader = _backdrop_shader
	var top: Color = _theme_color("bg", night, Color("#2B2440") if night else Color("#FFF6EC"))
	var bot: Color = _theme_color("bg_bottom", night, Color("#1E1830") if night else Color("#F5E5D1"))
	var lamp: Color = _theme_color("lamp", night, Color("#FFD98E"))
	var glow: Color = Color(lamp.r, lamp.g, lamp.b, 0.15 if night else 0.09)
	mat.set_shader_parameter(&"top_col", top)
	mat.set_shader_parameter(&"bot_col", bot)
	mat.set_shader_parameter(&"glow_col", glow)
	mat.set_shader_parameter(&"grain_amp", 0.016)
	if night:
		_backdrop_night = mat
	else:
		_backdrop_day = mat
	return mat


## Strips the closing duplicate vertex from a closed contour for polygon triangulation.
static func _open_polygon(closed_pts: PackedVector2Array) -> PackedVector2Array:
	if closed_pts.size() >= 2 and closed_pts[0].is_equal_approx(closed_pts[closed_pts.size() - 1]):
		return closed_pts.slice(0, closed_pts.size() - 1)
	return closed_pts


## Resolves a Palette key for the requested day/night theme via UiTokens when active, else Palette consts.
static func _theme_color(key: String, night: bool, fallback: Color) -> Color:
	if UiTokens.is_night() == night:
		return UiTokens.color(key)
	var table: Dictionary = PaletteScript.NIGHT if night else PaletteScript.DAY
	if table.has(key):
		return table[key] as Color
	return fallback
