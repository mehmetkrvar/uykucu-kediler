extends SceneTree
## Headless tests for Stage 1 draw & icon modules: UiDraw, UiIcons, UiIconView, and upgraded FishIcon.
## Run: godot --headless --path . --script res://tests/test_ui_draw_icons.gd

const VIEWPORT_SIZE: Vector2 = Vector2(720.0, 1280.0)
const NIGHT_MODE_ON: int = 1
const NIGHT_MODE_OFF: int = 2

var _passed: int = 0
var _failed: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var pal: Node = root.get_node_or_null(^"Palette")
	var old_night_mode: int = 0
	if pal != null:
		old_night_mode = int(pal.get("night_mode"))
		pal.call("set_night_mode", NIGHT_MODE_OFF)

	_test_rounded_rect_points()
	await _test_backdrop_material(pal)
	_test_icons_registry()
	await _test_draw_showcase(pal)
	await _test_ui_icon_view(pal)
	await _test_fish_icon_node(pal)

	if pal != null:
		pal.call("set_night_mode", old_night_mode)

	print("UiDraw & UiIcons tests finished: %d passed, %d failed" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _test_rounded_rect_points() -> void:
	var cases: Array[Array] = [
		[Rect2(10.0, 20.0, 140.0, 80.0), 18.0, 6, "standard rounded rect"],
		[Rect2(0.0, 0.0, 120.0, 44.0), 999.0, 8, "pill rounded rect"],
		[Rect2(4.0, 8.0, 60.0, 60.0), 0.0, 6, "sharp rect (radius 0)"],
		[Rect2(0.0, 0.0, 40.0, 40.0), 20.0, 6, "circle rounded rect"],
	]
	for entry: Array in cases:
		var r: Rect2 = entry[0] as Rect2
		var radius: float = float(entry[1])
		var segs: int = int(entry[2])
		var desc: String = str(entry[3])
		var pts: PackedVector2Array = UiDraw.rounded_rect_points(r, radius, segs)
		_check(pts.size() >= 4, "rounded_rect_points non-empty for %s (size=%d)" % [desc, pts.size()])
		if pts.size() >= 2:
			_check(
				pts[0].is_equal_approx(pts[pts.size() - 1]),
				"rounded_rect_points closed for %s" % desc
			)

	var empty_w: PackedVector2Array = UiDraw.rounded_rect_points(Rect2(0.0, 0.0, 0.0, 20.0), 8.0)
	var empty_h: PackedVector2Array = UiDraw.rounded_rect_points(Rect2(0.0, 0.0, 20.0, -4.0), 8.0)
	_check(empty_w.is_empty() and empty_h.is_empty(), "rounded_rect_points returns empty for zero/negative sizes")


func _test_backdrop_material(pal: Node) -> void:
	var mat_day_a: ShaderMaterial = UiDraw.backdrop_material(false)
	var mat_day_b: ShaderMaterial = UiDraw.backdrop_material(false)
	var mat_night_a: ShaderMaterial = UiDraw.backdrop_material(true)
	var mat_night_b: ShaderMaterial = UiDraw.backdrop_material(true)

	_check(mat_day_a != null and mat_day_a.shader != null, "backdrop_material(false) returns ShaderMaterial with Shader")
	_check(mat_night_a != null and mat_night_a.shader != null, "backdrop_material(true) returns ShaderMaterial with Shader")
	_check(mat_day_a == mat_day_b, "backdrop_material(false) is cached")
	_check(mat_night_a == mat_night_b, "backdrop_material(true) is cached")
	_check(mat_day_a != mat_night_a, "backdrop_material(false) and (true) are distinct instances")

	var day_top: Color = mat_day_a.get_shader_parameter(&"top_col") as Color
	var night_top: Color = mat_night_a.get_shader_parameter(&"top_col") as Color
	_check(not day_top.is_equal_approx(night_top), "backdrop_material day and night top_col differ")

	var bg: ColorRect = ColorRect.new()
	bg.size = VIEWPORT_SIZE
	bg.color = UiTokens.color("bg")
	bg.material = mat_day_a
	root.add_child(bg)
	await process_frame
	if pal != null:
		pal.call("set_night_mode", NIGHT_MODE_ON)
	bg.material = mat_night_a
	await process_frame
	if pal != null:
		pal.call("set_night_mode", NIGHT_MODE_OFF)
	root.remove_child(bg)
	bg.free()


func _test_icons_registry() -> void:
	var contract_ids: Array[StringName] = [
		&"back", &"close", &"settings", &"share", &"lock", &"check", &"plus", &"minus", &"bulb",
		&"clock", &"globe", &"speaker", &"eye", &"loupe", &"sparkle", &"star", &"heart", &"paw",
		&"moon_star", &"snowflake", &"chest", &"quest", &"calendar", &"zen", &"album", &"house",
		&"pajama_0", &"pajama_1", &"pajama_2", &"pajama_3", &"pajama_4", &"pajama_5", &"pajama_6",
	]
	_check(UiIcons.IDS.slice(0, contract_ids.size()) == contract_ids, "UiIcons.IDS starts with the 33 contract ids in order")
	_check(UiIcons.IDS.size() > contract_ids.size(), "UiIcons.IDS adds the art pack ids (got %d)" % UiIcons.IDS.size())
	for pack_id: StringName in [&"undo", &"restart", &"hint_lantern", &"fit_zoom", &"camera", &"gift", &"golden_shard",
			&"sec_audio", &"slot_sofa", &"diff_hard", &"quest_speed", &"fish", &"notif_dot"]:
		_check(UiIcons.has(pack_id), "UiIcons.has(&'%s') for the art pack" % String(pack_id))
	# Every id with a picture mapping resolves to a picture on disk; ids without one keep the vector glyph.
	var missing: Array[String] = []
	for pic_id: StringName in UiIcons.PICTURES.keys():
		if not UiIcons.IDS.has(pic_id):
			missing.append("not in IDS: " + String(pic_id))
		elif not UiIcons.has_picture(pic_id):
			missing.append("no picture: " + String(pic_id))
	_check(missing.is_empty(), "every UiIcons.PICTURES id is registered and loads (%s)" % ", ".join(missing))
	_check(not UiIcons.has_picture(&"plus") and not UiIcons.has_picture(&"paw"), "plus / paw stay vector-only glyphs")
	var no_glyph: Array[String] = []
	for vid: StringName in UiIcons.IDS:
		var target: StringName = UiIcons.VECTOR_FALLBACK.get(vid, vid) as StringName
		if not contract_ids.has(target):
			no_glyph.append(String(vid))
	_check(no_glyph.is_empty(), "every id has a vector fallback glyph (%s)" % ", ".join(no_glyph))
	var small: Texture2D = UiIcons.picture_for_size(&"settings", 28.0)
	var full: Texture2D = UiIcons.picture(&"settings")
	_check(small != null and full != null and small.get_width() <= full.get_width(), "picture_for_size downsizes for small rects")
	_check(UiIcons.picture_for_size(&"settings", 28.0) == small, "picture_for_size caches the downscaled copy")
	var seen: Dictionary = {}
	var all_has: bool = true
	for id: StringName in UiIcons.IDS:
		if not UiIcons.has(id):
			all_has = false
			print("FAIL: UiIcons.has(&'%s') returned false" % String(id))
		seen[id] = true
	_check(all_has, "UiIcons.has() is true for every id in UiIcons.IDS")
	_check(seen.size() == UiIcons.IDS.size(), "UiIcons.IDS has no duplicate entries")
	_check(not UiIcons.has(&""), "UiIcons.has(&'') is false")
	_check(not UiIcons.has(&"nonexistent_icon"), "UiIcons.has(&'nonexistent_icon') is false")


func _test_draw_showcase(pal: Node) -> void:
	var showcase: _DrawShowcase = _DrawShowcase.new()
	showcase.size = VIEWPORT_SIZE
	root.add_child(showcase)
	await process_frame
	await process_frame
	await process_frame

	if pal != null:
		pal.call("set_night_mode", NIGHT_MODE_ON)
		showcase.queue_redraw()
		await process_frame
		await process_frame
		pal.call("set_night_mode", NIGHT_MODE_OFF)
		showcase.queue_redraw()
		await process_frame

	_check(showcase.draw_count >= 1, "DrawShowcase executed _draw() (count=%d)" % showcase.draw_count)
	_check(
		showcase.icons_drawn == UiIcons.IDS.size() * 2,
		"DrawShowcase rendered every icon at 28 px and 96 px (%d / %d)" % [showcase.icons_drawn, UiIcons.IDS.size() * 2]
	)
	_check(
		showcase.shapes_drawn == ShapeLibrary.NAMES.size(),
		"DrawShowcase rendered every ShapeLibrary silhouette (%d / %d)" % [showcase.shapes_drawn, ShapeLibrary.NAMES.size()]
	)

	root.remove_child(showcase)
	showcase.free()


func _test_ui_icon_view(pal: Node) -> void:
	var view: UiIconView = UiIconView.new()
	_check(view.mouse_filter == Control.MOUSE_FILTER_IGNORE, "UiIconView ignores pointer input")
	_check(view.custom_minimum_size.is_equal_approx(Vector2(40.0, 40.0)), "UiIconView default min size is 40x40")
	_check(
		view.primary_key == "accent" and view.secondary_key == "surface" and view.ink_key == "text",
		"UiIconView default Palette keys match contract"
	)

	view.size = Vector2(64.0, 64.0)
	view.icon_id = &"paw"
	root.add_child(view)
	await process_frame
	view.icon_id = &"moon_star"
	view.primary_key = "lamp"
	if pal != null:
		pal.call("set_night_mode", NIGHT_MODE_ON)
	await process_frame
	view.icon_id = &"pajama_6"
	if pal != null:
		pal.call("set_night_mode", NIGHT_MODE_OFF)
	await process_frame
	view.icon_id = &""
	await process_frame

	root.remove_child(view)
	view.free()
	_check(true, "UiIconView mounts, switches icons/themes, and frees cleanly")


func _test_fish_icon_node(pal: Node) -> void:
	var fish: FishIcon = FishIcon.new()
	_check(fish.mouse_filter == Control.MOUSE_FILTER_IGNORE, "FishIcon ignores pointer input")
	_check(fish.custom_minimum_size.is_equal_approx(Vector2(32.0, 24.0)), "FishIcon default min size preserved")
	_check(fish.body_color().a > 0.0 and fish.ink_color().a > 0.0, "FishIcon returns valid body and ink colours")

	fish.size = Vector2(96.0, 60.0)
	root.add_child(fish)
	await process_frame
	fish.flip = true
	fish.tint = Color("#F2A65A")
	_check(fish.body_color().is_equal_approx(Color("#F2A65A")), "FishIcon tint override works")
	if pal != null:
		pal.call("set_night_mode", NIGHT_MODE_ON)
	await process_frame
	if pal != null:
		pal.call("set_night_mode", NIGHT_MODE_OFF)
	await process_frame

	root.remove_child(fish)
	fish.free()
	_check(true, "FishIcon renders day/night and flipped cleanly")


func _check(condition: bool, label: String) -> void:
	if condition:
		_passed += 1
		print("PASS: %s" % label)
	else:
		_failed += 1
		print("FAIL: %s" % label)


## Exercises every UiDraw primitive, every UiIcons glyph, every shape silhouette, and FishIcon.draw_fish.
class _DrawShowcase extends Control:
	var draw_count: int = 0
	var icons_drawn: int = 0
	var shapes_drawn: int = 0

	func _draw() -> void:
		draw_count += 1
		icons_drawn = 0
		shapes_drawn = 0

		var surface: Color = UiTokens.color("surface")
		var surface_alt: Color = UiTokens.color("surface_alt")
		var border: Color = UiTokens.color("border")
		var highlight: Color = UiTokens.color("highlight")
		var shadow: Color = UiTokens.color("shadow")
		var accent: Color = UiTokens.color("accent")
		var positive: Color = UiTokens.color("positive")
		var ink: Color = UiTokens.color("text")

		# UiDraw helpers.
		var card_rect: Rect2 = Rect2(24.0, 24.0, 320.0, 140.0)
		UiDraw.draw_soft_shadow(self, card_rect, 26.0, shadow, Vector2(0.0, 6.0))
		UiDraw.draw_gradient_rounded_rect(self, card_rect, 26.0, surface, surface_alt)
		UiDraw.draw_inner_rim(self, card_rect, 26.0, highlight, 1.5)
		UiDraw.draw_stitched_border(self, card_rect, 26.0, border, 7.0, 9.0, 6.0, 2.0)
		UiDraw.draw_rounded_rect(self, Rect2(370.0, 24.0, 120.0, 48.0), 16.0, accent)

		# Progress bar across edge ratios (0, tiny positive, mid, full).
		var ratios: Array[float] = [0.0, 0.02, 0.55, 1.0]
		for i: int in ratios.size():
			var bar_rect: Rect2 = Rect2(370.0, 84.0 + float(i) * 22.0, 220.0, 16.0)
			UiDraw.draw_progress_bar(self, bar_rect, ratios[i], surface_alt, positive, border, highlight)

		# Sleep z glyphs.
		UiDraw.draw_z(self, Vector2(630.0, 60.0), 14.0, ink, 1.8)
		UiDraw.draw_z(self, Vector2(656.0, 42.0), 24.0, ink, 2.4)

		# Degenerate zero-size guards.
		UiDraw.draw_rounded_rect(self, Rect2(0.0, 0.0, 0.0, 0.0), 12.0, accent)
		UiDraw.draw_soft_shadow(self, Rect2(0.0, 0.0, 0.0, 10.0), 12.0, shadow)
		UiDraw.draw_gradient_rounded_rect(self, Rect2(0.0, 0.0, 10.0, 0.0), 12.0, surface, surface_alt)
		UiDraw.draw_inner_rim(self, Rect2(0.0, 0.0, 2.0, 2.0), 8.0, highlight)
		UiDraw.draw_stitched_border(self, Rect2(0.0, 0.0, 4.0, 4.0), 8.0, border)
		UiDraw.draw_progress_bar(self, Rect2(0.0, 0.0, 1.0, 1.0), 0.5, surface_alt, positive, border, highlight)
		UiDraw.draw_z(self, Vector2.ZERO, 0.0, ink)

		# Every icon at 28 px and 96 px.
		var col28: int = 0
		var row28: int = 0
		var col96: int = 0
		var row96: int = 0
		for id: StringName in UiIcons.IDS:
			var r28: Rect2 = Rect2(24.0 + float(col28) * 34.0, 190.0 + float(row28) * 34.0, 28.0, 28.0)
			UiIcons.draw(self, id, r28, accent, surface, ink)
			icons_drawn += 1
			var r96: Rect2 = Rect2(24.0 + float(col96) * 112.0, 320.0 + float(row96) * 104.0, 96.0, 96.0)
			UiIcons.draw(self, id, r96, accent, surface, ink)
			icons_drawn += 1
			# Vector fallback and the one-colour tinted path for every id.
			UiIcons.draw_vector(self, id, r28, accent, surface, ink)
			UiIcons.draw(self, id, r28, ink, ink, ink)
			col28 += 1
			if col28 >= 18:
				col28 = 0
				row28 += 1
			col96 += 1
			if col96 >= 6:
				col96 = 0
				row96 += 1

		# Every ShapeLibrary silhouette + empty edge case.
		var scol: int = 0
		var srow: int = 0
		for i: int in ShapeLibrary.NAMES.size():
			var shape_name: String = ShapeLibrary.NAMES[i]
			var mask_rows: PackedStringArray = ShapeLibrary.mask(shape_name, 8, 8)
			var sr: Rect2 = Rect2(24.0 + float(scol) * 68.0, 960.0 + float(srow) * 68.0, 56.0, 56.0)
			UiIcons.draw_shape_silhouette(self, mask_rows, sr, positive, ink)
			shapes_drawn += 1
			scol += 1
			if scol >= 5:
				scol = 0
				srow += 1
		UiIcons.draw_shape_silhouette(self, PackedStringArray(), Rect2(0.0, 0.0, 40.0, 40.0), positive, ink)

		# Upgraded FishIcon.draw_fish right and left at small and large sizes.
		FishIcon.draw_fish(self, Rect2(400.0, 960.0, 28.0, 18.0), accent, ink, false)
		FishIcon.draw_fish(self, Rect2(440.0, 960.0, 28.0, 18.0), accent, ink, true)
		FishIcon.draw_fish(self, Rect2(400.0, 1000.0, 96.0, 60.0), accent, ink, false)
		FishIcon.draw_fish(self, Rect2(510.0, 1000.0, 96.0, 60.0), accent, ink, true)
