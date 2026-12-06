class_name CatHouseRoomView
extends Control

## Day 21 (design 10.2, 10.3, 10.4): interactive living procedural room renderer for the Cat House
## (Living Room and Bedroom). Draws walls, floor, time-of-day window sky, all 10 equipped furniture
## slots styled per palette, warm night lamp glow, up to 6 live album CatView companions with gentle
## wandering / night sleep / tap-to-pet heart bursts, and Photo Mode filters + Polaroid frame.

const CatalogScript = preload("res://scripts/core/cat_house_catalog.gd")
const CatHouseScript = preload("res://scripts/core/cat_house.gd")
const CatCatalogScript = preload("res://scripts/core/cat_catalog.gd")
const CatAlbumScript = preload("res://scripts/core/cat_album.gd")
const CatDataScript = preload("res://scripts/core/cat_data.gd")
const CatViewScript = preload("res://scripts/board/cat_view.gd")
const PaletteScript = preload("res://scripts/autoload/palette.gd")

signal cat_petted(cat_id: String)

const FILTER_NORMAL: StringName = &"normal"
const FILTER_WARM: StringName = &"warm"
const FILTER_POLAROID: StringName = &"polaroid"
const FILTER_BW: StringName = &"bw"
const FILTER_NIGHT: StringName = &"night"
const FILTERS: Array[StringName] = [FILTER_NORMAL, FILTER_WARM, FILTER_POLAROID, FILTER_BW, FILTER_NIGHT]

const WANDER_INTERVAL_SEC: float = 6.5
const HEART_LIFETIME_SEC: float = 1.25

var room_id: String = CatalogScript.ROOM_LIVING
var equipped: Dictionary = {}
var hosted_cats: PackedStringArray = PackedStringArray()
var filter_mode: StringName = FILTER_NORMAL:
	set(value):
		filter_mode = value
		if _overlay != null:
			_overlay.filter_mode = value
			_overlay.polaroid_frame = (value == FILTER_POLAROID)
			_overlay.queue_redraw()
var photo_caption: String = "":
	set(value):
		photo_caption = value
		if _overlay != null:
			_overlay.caption = value
			_overlay.queue_redraw()
var paused_wandering: bool = false

var _cats_layer: Control
var _overlay: _RoomOverlay
var _cat_nodes: Dictionary = {}          # cat_id -> CatView
var _cat_spots: Dictionary = {}          # cat_id -> int spot index (0..5)
var _wander_timer: Timer
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _ready() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	_rng.randomize()

	_cats_layer = Control.new()
	_cats_layer.name = "CatsLayer"
	_cats_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_cats_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_cats_layer)

	_overlay = _RoomOverlay.new()
	_overlay.name = "RoomOverlay"
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.filter_mode = filter_mode
	_overlay.polaroid_frame = (filter_mode == FILTER_POLAROID)
	_overlay.caption = photo_caption
	add_child(_overlay)

	_wander_timer = Timer.new()
	_wander_timer.name = "WanderTimer"
	_wander_timer.wait_time = WANDER_INTERVAL_SEC
	_wander_timer.one_shot = false
	_wander_timer.timeout.connect(_on_wander_tick)
	add_child(_wander_timer)
	_wander_timer.start()

	resized.connect(_layout_cats)
	var pal: Node = _get_autoload("Palette")
	if pal != null:
		if pal.has_signal("theme_changed") and not pal.is_connected("theme_changed", _on_theme_changed):
			pal.connect("theme_changed", _on_theme_changed)
		if pal.has_signal("phase_changed") and not pal.is_connected("phase_changed", _on_phase_changed):
			pal.connect("phase_changed", _on_phase_changed)

	refresh_room(room_id)


func _exit_tree() -> void:
	var pal: Node = _get_autoload("Palette")
	if pal != null:
		if pal.has_signal("theme_changed") and pal.is_connected("theme_changed", _on_theme_changed):
			pal.disconnect("theme_changed", _on_theme_changed)
		if pal.has_signal("phase_changed") and pal.is_connected("phase_changed", _on_phase_changed):
			pal.disconnect("phase_changed", _on_phase_changed)


## Reloads furniture and hosted cats for room_id from CatHouse and redraws.
func refresh_room(target_room_id: String) -> void:
	room_id = target_room_id if CatalogScript.ROOM_ORDER.has(target_room_id) else CatalogScript.ROOM_LIVING
	equipped = CatHouseScript.equipped_for_room(room_id)
	hosted_cats = CatHouseScript.room_cats(room_id)
	_sync_cat_nodes()
	_layout_cats()
	queue_redraw()
	if _overlay != null:
		_overlay.queue_redraw()


func cat_view_count() -> int:
	return _cat_nodes.size()


func cat_view_for(cat_id: String) -> CatViewScript:
	return _cat_nodes.get(cat_id, null) as CatViewScript


## Pets a hosted cat (toggles awake/sleep, plays sound, spawns floating hearts).
func pet_cat(cat_id: String) -> bool:
	var cv: CatViewScript = cat_view_for(cat_id)
	if cv == null:
		return false
	if cv.state == CatViewScript.State.SLEEPING:
		cv.set_state(CatViewScript.State.WAITING)
		cv.look_up()
		_play_sfx(&"ui_tap")
	else:
		cv.set_state(CatViewScript.State.SLEEPING)
		_play_sfx(&"cat_sleep")
	var heart_origin: Vector2 = cv.position + Vector2(cv.size.x * 0.5, cv.size.y * 0.28)
	if _overlay != null:
		_overlay.spawn_hearts(heart_origin, 3, _reduce_motion())
	DailyQuests.record_cat_petted()
	cat_petted.emit(cat_id)
	return true


func _gui_input(event: InputEvent) -> void:
	var tap_pos: Vector2 = Vector2(-1.0, -1.0)
	if event is InputEventScreenTouch and (event as InputEventScreenTouch).pressed:
		tap_pos = (event as InputEventScreenTouch).position
	elif event is InputEventMouseButton and (event as InputEventMouseButton).pressed \
			and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		tap_pos = (event as InputEventMouseButton).position
	if tap_pos.x < 0.0:
		return
	var best_id: String = ""
	var best_dist: float = 72.0
	for cid_v: Variant in _cat_nodes.keys():
		var cid: String = str(cid_v)
		var cv: CatViewScript = _cat_nodes[cid] as CatViewScript
		if cv == null:
			continue
		var center: Vector2 = cv.position + cv.size * 0.55
		var d: float = center.distance_to(tap_pos)
		if d < best_dist:
			best_dist = d
			best_id = cid
	if not best_id.is_empty():
		accept_event()
		pet_cat(best_id)


# ---------------------------------------------------------------------------
# Hosted cats positioning, bonding & gentle life
# ---------------------------------------------------------------------------

func _sync_cat_nodes() -> void:
	if _cats_layer == null:
		return
	# Remove cats no longer in this room.
	var to_remove: Array[String] = []
	for cid_v: Variant in _cat_nodes.keys():
		var cid: String = str(cid_v)
		if not hosted_cats.has(cid):
			to_remove.append(cid)
	for cid: String in to_remove:
		var node: CatViewScript = _cat_nodes[cid] as CatViewScript
		if node != null:
			node.queue_free()
		_cat_nodes.erase(cid)
		_cat_spots.erase(cid)

	var night: bool = _is_night_mode()
	# Place any bonded pair at adjacent sofa/bed spots 0 and 1 when possible.
	var bonded_pair: Array[String] = _find_bonded_pair()
	if bonded_pair.size() == 2:
		_cat_spots[bonded_pair[0]] = 0
		_cat_spots[bonded_pair[1]] = 1

	var used_spots: Dictionary = {}
	for cid_v: Variant in _cat_spots.keys():
		used_spots[int(_cat_spots[cid_v])] = true

	for cid: String in hosted_cats:
		var golden: bool = CatAlbumScript.is_golden_fur(cid)
		if not _cat_nodes.has(cid):
			var dummy: CatDataScript = CatDataScript.new()
			dummy.kind = CatDataScript.Kind.NORMAL
			dummy.number = 1
			var cv: CatViewScript = CatViewScript.new()
			cv.name = "HouseCat_" + cid
			cv.show_badge = false
			cv.mouse_filter = Control.MOUSE_FILTER_IGNORE
			cv.setup(dummy)
			_cats_layer.add_child(cv)
			_cat_nodes[cid] = cv
			if not _cat_spots.has(cid):
				var spot: int = _pick_free_spot(used_spots)
				_cat_spots[cid] = spot
				used_spots[spot] = true
			if night or int(_cat_spots[cid]) in [0, 2]:
				cv.set_state(CatViewScript.State.SLEEPING)
			else:
				cv.set_state(CatViewScript.State.WAITING)
		var existing: CatViewScript = _cat_nodes[cid] as CatViewScript
		existing.custom_look = CatCatalogScript.look(cid, golden)
		existing.golden_aura = golden
		if night:
			existing.set_state(CatViewScript.State.SLEEPING)


func _find_bonded_pair() -> Array[String]:
	for i: int in range(hosted_cats.size()):
		for j: int in range(i + 1, hosted_cats.size()):
			if CatHouseScript.are_bonded(hosted_cats[i], hosted_cats[j]):
				return [hosted_cats[i], hosted_cats[j]]
	return []


func _pick_free_spot(used: Dictionary) -> int:
	for s: int in range(6):
		if not used.has(s):
			return s
	return 0


func _spot_anchor(spot_idx: int) -> Vector2:
	var w: float = maxf(size.x, 300.0)
	var h: float = maxf(size.y, 260.0)
	var has_scratcher: bool = equipped.has("scratcher")
	var has_cat_bed: bool = equipped.has("cat_bed")
	match spot_idx:
		0:
			return Vector2(w * 0.34, h * (0.56 if room_id == CatalogScript.ROOM_LIVING else 0.55))
		1:
			return Vector2(w * 0.49, h * (0.56 if room_id == CatalogScript.ROOM_LIVING else 0.55))
		2:
			return Vector2(w * 0.56, h * (0.78 if has_cat_bed else 0.80))
		3:
			return Vector2(w * 0.85, h * 0.45) if has_scratcher else Vector2(w * 0.78, h * 0.79)
		4:
			return Vector2(w * 0.28, h * 0.81)
		_:
			return Vector2(w * 0.34, h * 0.38)


func _layout_cats() -> void:
	var side: float = clampf(minf(size.x, size.y) * 0.24, 72.0, 126.0)
	for cid_v: Variant in _cat_nodes.keys():
		var cid: String = str(cid_v)
		var cv: CatViewScript = _cat_nodes[cid] as CatViewScript
		if cv == null:
			continue
		var spot: int = int(_cat_spots.get(cid, 0))
		var anchor: Vector2 = _spot_anchor(spot)
		cv.size = Vector2(side, side)
		cv.position = anchor - Vector2(side * 0.5, side * 0.72)


func _on_wander_tick() -> void:
	if paused_wandering or _reduce_motion() or _is_night_mode() or hosted_cats.is_empty():
		return
	var pick_cid: String = hosted_cats[_rng.randi_range(0, hosted_cats.size() - 1)]
	var cv: CatViewScript = cat_view_for(pick_cid)
	if cv == null:
		return
	# Bonded pair occasionally shares a little heart together.
	var pair: Array[String] = _find_bonded_pair()
	if pair.size() == 2 and _overlay != null and _rng.randf() < 0.35:
		var a: CatViewScript = cat_view_for(pair[0])
		var b: CatViewScript = cat_view_for(pair[1])
		if a != null and b != null:
			var mid: Vector2 = (a.position + b.position) * 0.5 + Vector2(a.size.x * 0.5, a.size.y * 0.25)
			_overlay.spawn_hearts(mid, 1, false)
	# Look for a free spot to hop to, or gently toggle a cozy nap.
	var occupied: Dictionary = {}
	for cid_v: Variant in _cat_spots.keys():
		occupied[int(_cat_spots[cid_v])] = true
	var free_spots: Array[int] = []
	for s: int in range(6):
		if not occupied.has(s):
			free_spots.append(s)
	if not free_spots.is_empty() and _rng.randf() < 0.55 and not pair.has(pick_cid):
		var next_spot: int = free_spots[_rng.randi_range(0, free_spots.size() - 1)]
		_cat_spots[pick_cid] = next_spot
		cv.set_state(CatViewScript.State.WAITING)
		var target_pos: Vector2 = _spot_anchor(next_spot) - Vector2(cv.size.x * 0.5, cv.size.y * 0.72)
		var tw: Tween = create_tween()
		tw.tween_property(cv, "position", target_pos, 0.55).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	else:
		var next_state: CatViewScript.State = CatViewScript.State.WAITING if cv.state == CatViewScript.State.SLEEPING \
				else CatViewScript.State.SLEEPING
		cv.set_state(next_state)


func _on_theme_changed(is_night: bool) -> void:
	if is_night:
		for cid_v: Variant in _cat_nodes.keys():
			var cv: CatViewScript = _cat_nodes[cid_v] as CatViewScript
			if cv != null:
				cv.set_state(CatViewScript.State.SLEEPING)
	queue_redraw()
	if _overlay != null:
		_overlay.queue_redraw()


func _on_phase_changed(_phase: int) -> void:
	queue_redraw()


# ---------------------------------------------------------------------------
# Procedural room & furniture drawing
# ---------------------------------------------------------------------------

func _draw() -> void:
	var w: float = size.x
	var h: float = size.y
	if w < 16.0 or h < 16.0:
		return
	var u: float = minf(w, h * 1.45) / 100.0
	var night: bool = _is_night_mode()
	var phase: int = _current_phase()
	var floor_y: float = h * 0.62
	var ink: Color = Color("#F1E4D3") if night else Color("#4A3B32")
	var line_col: Color = Color(0.12, 0.09, 0.18, 0.72) if night else Color(ink.r, ink.g, ink.b, 0.55)
	var lw: float = maxf(u * 0.42, 1.4)

	_draw_wall_and_floor(w, h, floor_y, u, night, line_col, lw)
	_draw_window(w, h, floor_y, u, night, phase, line_col, lw)
	if equipped.has("curtain"):
		_draw_curtains(w, h, u, night, line_col, lw, _item("curtain"))
	if equipped.has("painting"):
		_draw_painting(w, h, u, night, line_col, lw, _item("painting"))
	if equipped.has("shelf"):
		_draw_shelf(w, h, u, night, line_col, lw, _item("shelf"))
	if equipped.has("rug"):
		_draw_rug(w, h, floor_y, u, night, line_col, lw, _item("rug"))
	if equipped.has("scratcher"):
		_draw_scratcher(w, h, floor_y, u, night, line_col, lw, _item("scratcher"))
	if equipped.has("sofa"):
		if room_id == CatalogScript.ROOM_BEDROOM:
			_draw_bed(w, h, floor_y, u, night, line_col, lw, _item("sofa"))
		else:
			_draw_sofa(w, h, floor_y, u, night, line_col, lw, _item("sofa"))
	if equipped.has("plant"):
		_draw_plant(w, h, floor_y, u, night, line_col, lw, _item("plant"))
	if equipped.has("lamp"):
		_draw_lamp(w, h, floor_y, u, night, line_col, lw, _item("lamp"))
	if equipped.has("cat_bed"):
		_draw_cat_bed(w, h, u, night, line_col, lw, _item("cat_bed"))
	if equipped.has("toy"):
		_draw_toy(w, h, u, night, line_col, lw, _item("toy"))


func _item(slot: String) -> Dictionary:
	return CatalogScript.get_item(str(equipped.get(slot, "")))


func _tint(col: Color, night: bool) -> Color:
	if not night:
		return col
	return Color.from_hsv(col.h, col.s * 0.80, col.v * 0.62, col.a).lerp(Color("#2D2448"), 0.22)


func _draw_wall_and_floor(w: float, h: float, floor_y: float, u: float, night: bool, line_col: Color, lw: float) -> void:
	var is_bed: bool = (room_id == CatalogScript.ROOM_BEDROOM)
	var wall: Color = Color("#2C2544") if night else (Color("#FCEFE8") if is_bed else Color("#FFF4E4"))
	var stripe: Color = Color("#342C4F") if night else (Color("#F7E4DB") if is_bed else Color("#F8E8D4"))
	var floor_c: Color = Color("#241E38") if night else (Color("#E4C7A6") if is_bed else Color("#DCBA94"))
	var plank_c: Color = Color("#1C172D") if night else floor_c.darkened(0.08)

	draw_rect(Rect2(0.0, 0.0, w, floor_y), wall)
	# Subtle wallpaper bands.
	var band_w: float = maxf(w / 10.0, 32.0)
	for i: int in range(0, 11, 2):
		draw_rect(Rect2(float(i) * band_w, 0.0, band_w, floor_y), Color(stripe.r, stripe.g, stripe.b, 0.45))
	# Wainscot trim in Bedroom.
	if is_bed:
		var wain_y: float = floor_y - h * 0.14
		draw_rect(Rect2(0.0, wain_y, w, floor_y - wain_y), stripe)
		draw_line(Vector2(0.0, wain_y), Vector2(w, wain_y), Color(line_col.r, line_col.g, line_col.b, 0.35), lw)

	# Baseboard & floor planks.
	draw_rect(Rect2(0.0, floor_y - u * 2.2, w, u * 2.2), wall.darkened(0.10))
	draw_rect(Rect2(0.0, floor_y, w, h - floor_y), floor_c)
	for row: int in range(1, 6):
		var py: float = floor_y + (h - floor_y) * float(row) / 6.0
		draw_line(Vector2(0.0, py), Vector2(w, py), Color(plank_c.r, plank_c.g, plank_c.b, 0.42), maxf(lw * 0.65, 1.0))
	draw_line(Vector2(0.0, floor_y), Vector2(w, floor_y), line_col, lw)


func _draw_window(w: float, h: float, floor_y: float, u: float, night: bool, phase: int, line_col: Color, lw: float) -> void:
	var wr: Rect2 = Rect2(w * 0.21, h * 0.10, w * 0.26, h * 0.31)
	var sky: Color
	if night or phase == PaletteScript.Phase.NIGHT:
		sky = Color("#201B3C")
	elif phase == PaletteScript.Phase.EVENING:
		sky = Color("#F5B688")
	elif phase == PaletteScript.Phase.MORNING:
		sky = Color("#CBE8FA")
	else:
		sky = Color("#A8DDF9")

	draw_rect(wr, sky)
	if night or phase == PaletteScript.Phase.NIGHT:
		# Crescent moon and quiet stars.
		var mc: Vector2 = wr.position + Vector2(wr.size.x * 0.72, wr.size.y * 0.28)
		draw_circle(mc, u * 3.6, Color("#FFE294"))
		draw_circle(mc + Vector2(u * 1.4, -u * 0.6), u * 3.0, sky)
		for sp: Vector2 in [
			Vector2(0.22, 0.22), Vector2(0.42, 0.35), Vector2(0.18, 0.62),
			Vector2(0.55, 0.65), Vector2(0.80, 0.72), Vector2(0.32, 0.78),
		]:
			draw_circle(wr.position + Vector2(wr.size.x * sp.x, wr.size.y * sp.y), maxf(u * 0.55, 1.4), Color("#FFF3C4", 0.85))
	else:
		# Soft daylight clouds + warm sunbeam slanted onto the floor.
		var c1: Vector2 = wr.position + Vector2(wr.size.x * 0.32, wr.size.y * 0.34)
		var c2: Vector2 = wr.position + Vector2(wr.size.x * 0.68, wr.size.y * 0.52)
		for cc: Vector2 in [c1, c2]:
			draw_circle(cc, u * 3.2, Color(1.0, 0.99, 0.96, 0.72))
			draw_circle(cc + Vector2(-u * 2.4, u * 0.6), u * 2.2, Color(1.0, 0.99, 0.96, 0.68))
			draw_circle(cc + Vector2(u * 2.4, u * 0.6), u * 2.3, Color(1.0, 0.99, 0.96, 0.68))
		var beam_col: Color = Color(1.0, 0.88, 0.68, 0.14) if phase == PaletteScript.Phase.EVENING else Color(1.0, 0.98, 0.86, 0.14)
		var beam: PackedVector2Array = PackedVector2Array([
			Vector2(wr.position.x, wr.end.y),
			Vector2(wr.end.x, wr.end.y),
			Vector2(wr.end.x + w * 0.14, floor_y + h * 0.18),
			Vector2(wr.position.x + w * 0.04, floor_y + h * 0.18),
		])
		draw_colored_polygon(beam, beam_col)

	# Window mullions & sill.
	var frame_c: Color = Color("#463C64") if night else Color("#FBF2E6")
	draw_rect(wr, frame_c, false, maxf(u * 1.4, 4.0))
	draw_line(Vector2(wr.position.x + wr.size.x * 0.5, wr.position.y), Vector2(wr.position.x + wr.size.x * 0.5, wr.end.y), frame_c, maxf(u * 0.9, 2.5))
	draw_line(Vector2(wr.position.x, wr.position.y + wr.size.y * 0.52), Vector2(wr.end.x, wr.position.y + wr.size.y * 0.52), frame_c, maxf(u * 0.9, 2.5))
	draw_rect(wr, line_col, false, lw)
	var sill: Rect2 = Rect2(wr.position.x - u * 2.2, wr.end.y - u * 0.4, wr.size.x + u * 4.4, u * 2.4)
	draw_rect(sill, frame_c)
	draw_rect(sill, line_col, false, lw)


func _draw_curtains(w: float, h: float, u: float, night: bool, line_col: Color, lw: float, item: Dictionary) -> void:
	var pri: Color = _tint(item["primary"] as Color, night)
	var sec: Color = _tint(item["secondary"] as Color, night)
	var acc: Color = _tint(item["accent"] as Color, night)
	var style: int = int(item["style"])
	var wx: float = w * 0.21
	var wy: float = h * 0.10
	var ww: float = w * 0.26
	var wh: float = h * 0.34
	# Rod.
	draw_line(Vector2(wx - u * 4.5, wy - u * 1.4), Vector2(wx + ww + u * 4.5, wy - u * 1.4), acc, maxf(u * 1.1, 3.0), true)
	draw_circle(Vector2(wx - u * 4.5, wy - u * 1.4), u * 1.2, acc)
	draw_circle(Vector2(wx + ww + u * 4.5, wy - u * 1.4), u * 1.2, acc)
	# Left & right draped panels.
	for side: int in [-1, 1]:
		var x_outer: float = (wx - u * 3.0) if side < 0 else (wx + ww + u * 3.0)
		var x_inner: float = (wx + ww * 0.24) if side < 0 else (wx + ww * 0.76)
		var x_tie: float = (wx + ww * 0.08) if side < 0 else (wx + ww * 0.92)
		var pts: PackedVector2Array = PackedVector2Array([
			Vector2(x_outer, wy - u * 0.8),
			Vector2(x_inner, wy - u * 0.8),
			Vector2(x_tie, wy + wh * 0.62),
			Vector2(x_inner, wy + wh),
			Vector2(x_outer, wy + wh),
		])
		draw_colored_polygon(pts, pri)
		var closed: PackedVector2Array = pts.duplicate()
		closed.append(pts[0])
		draw_polyline(closed, line_col, lw * 0.85, true)
		# Tie-back band.
		draw_line(Vector2(x_outer, wy + wh * 0.62), Vector2(x_tie, wy + wh * 0.62), sec, maxf(u * 0.9, 2.5), true)
		if style == 3:
			draw_circle(Vector2((x_outer + x_inner) * 0.5, wy + wh * 0.30), u * 0.9, sec)


func _draw_painting(w: float, h: float, u: float, night: bool, line_col: Color, lw: float, item: Dictionary) -> void:
	var pri: Color = _tint(item["primary"] as Color, night)
	var sec: Color = _tint(item["secondary"] as Color, night)
	var acc: Color = _tint(item["accent"] as Color, night)
	var style: int = int(item["style"])
	var r: Rect2 = Rect2(w * 0.54, h * 0.13, w * 0.17, h * 0.18)
	draw_rect(r, acc)
	var inner: Rect2 = r.grow(-u * 1.4)
	draw_rect(inner, sec)
	if style == 0:
		# Warm rolling hill + sun.
		draw_circle(inner.position + Vector2(inner.size.x * 0.72, inner.size.y * 0.30), u * 2.2, pri)
		var hill: PackedVector2Array = PackedVector2Array([
			Vector2(inner.position.x, inner.end.y),
			Vector2(inner.position.x + inner.size.x * 0.45, inner.position.y + inner.size.y * 0.55),
			Vector2(inner.end.x, inner.end.y),
		])
		draw_colored_polygon(hill, pri.darkened(0.15))
	elif style == 1:
		# Pastel floral bloom.
		var fc: Vector2 = inner.get_center()
		for i: int in range(5):
			var ang: float = float(i) * TAU / 5.0
			draw_circle(fc + Vector2(cos(ang), sin(ang)) * u * 2.2, u * 1.6, pri)
		draw_circle(fc, u * 1.4, acc)
	elif style == 2:
		# Minimalist Nordic peaks.
		var p1: PackedVector2Array = PackedVector2Array([
			Vector2(inner.position.x, inner.end.y),
			Vector2(inner.position.x + inner.size.x * 0.38, inner.position.y + inner.size.y * 0.30),
			Vector2(inner.position.x + inner.size.x * 0.75, inner.end.y),
		])
		draw_colored_polygon(p1, pri)
	else:
		# Starry night canvas.
		draw_rect(inner, pri.darkened(0.25))
		draw_circle(inner.position + Vector2(inner.size.x * 0.35, inner.size.y * 0.38), u * 2.4, sec)
		draw_circle(inner.position + Vector2(inner.size.x * 0.72, inner.size.y * 0.62), u * 0.9, sec)
	draw_rect(r, line_col, false, lw)


func _draw_shelf(w: float, h: float, u: float, night: bool, line_col: Color, lw: float, item: Dictionary) -> void:
	var pri: Color = _tint(item["primary"] as Color, night)
	var sec: Color = _tint(item["secondary"] as Color, night)
	var acc: Color = _tint(item["accent"] as Color, night)
	var sx: float = w * 0.75
	var sy: float = h * 0.25
	var sw: float = w * 0.19
	var plank: Rect2 = Rect2(sx, sy, sw, u * 2.2)
	draw_rect(plank, acc)
	draw_rect(plank, line_col, false, lw * 0.85)
	# Mini books & mug on shelf.
	var colors: Array[Color] = [pri, sec, pri.lightened(0.15), acc.lightened(0.2)]
	for i: int in range(4):
		var bx: float = sx + u * (1.8 + float(i) * 2.4)
		var bh: float = u * (5.2 if i % 2 == 0 else 4.2)
		var br: Rect2 = Rect2(bx, sy - bh, u * 2.0, bh)
		draw_rect(br, colors[i])
		draw_rect(br, line_col, false, lw * 0.65)
	# Tiny rounded ceramic vase on right side of shelf.
	var vc: Vector2 = Vector2(sx + sw - u * 4.2, sy - u * 2.4)
	draw_circle(vc, u * 2.2, sec)
	draw_arc(vc, u * 2.2, 0.0, TAU, 16, line_col, lw * 0.7, true)


func _draw_rug(w: float, h: float, _floor_y: float, u: float, night: bool, line_col: Color, lw: float, item: Dictionary) -> void:
	var pri: Color = _tint(item["primary"] as Color, night)
	var sec: Color = _tint(item["secondary"] as Color, night)
	var acc: Color = _tint(item["accent"] as Color, night)
	var style: int = int(item["style"])
	var c: Vector2 = Vector2(w * 0.50, h * 0.81)
	var rx: float = w * 0.34
	var ry: float = h * 0.12
	var outer: PackedVector2Array = _ellipse_pts(c, rx, ry, 32)
	draw_colored_polygon(outer, pri)
	var inner: PackedVector2Array = _ellipse_pts(c, rx * 0.78, ry * 0.72, 28)
	draw_colored_polygon(inner, sec)
	if style == 2 or style == 3:
		var center_pts: PackedVector2Array = _ellipse_pts(c, rx * 0.42, ry * 0.42, 20)
		draw_colored_polygon(center_pts, acc)
	var closed: PackedVector2Array = outer.duplicate()
	closed.append(outer[0])
	draw_polyline(closed, line_col, lw * 0.85, true)


func _draw_sofa(w: float, h: float, floor_y: float, u: float, night: bool, line_col: Color, lw: float, item: Dictionary) -> void:
	var pri: Color = _tint(item["primary"] as Color, night)
	var sec: Color = _tint(item["secondary"] as Color, night)
	var acc: Color = _tint(item["accent"] as Color, night)
	var sx: float = w * 0.21
	var sw: float = w * 0.42
	var base_y: float = floor_y + h * 0.09
	# Legs.
	for lx: float in [sx + u * 3.0, sx + sw - u * 4.5]:
		draw_rect(Rect2(lx, base_y - u * 1.2, u * 1.8, u * 3.4), acc)
	# Backrest.
	var back_r: Rect2 = Rect2(sx + u * 2.0, base_y - h * 0.22, sw - u * 4.0, h * 0.14)
	_draw_rounded_rect(back_r, pri, line_col, lw, u * 2.8)
	# Seat cushion.
	var seat_r: Rect2 = Rect2(sx + u * 1.5, base_y - h * 0.10, sw - u * 3.0, h * 0.095)
	_draw_rounded_rect(seat_r, pri.lightened(0.08), line_col, lw, u * 2.0)
	# Armrests.
	_draw_rounded_rect(Rect2(sx, base_y - h * 0.15, u * 4.4, h * 0.14), pri.darkened(0.06), line_col, lw, u * 1.8)
	_draw_rounded_rect(Rect2(sx + sw - u * 4.4, base_y - h * 0.15, u * 4.4, h * 0.14), pri.darkened(0.06), line_col, lw, u * 1.8)
	# Two cozy throw pillows.
	_draw_rounded_rect(Rect2(sx + u * 5.2, base_y - h * 0.17, u * 7.2, u * 6.2), sec, line_col, lw * 0.8, u * 1.8)
	_draw_rounded_rect(Rect2(sx + sw - u * 12.4, base_y - h * 0.17, u * 7.2, u * 6.2), acc.lightened(0.25), line_col, lw * 0.8, u * 1.8)


func _draw_bed(w: float, h: float, floor_y: float, u: float, night: bool, line_col: Color, lw: float, item: Dictionary) -> void:
	var pri: Color = _tint(item["primary"] as Color, night)
	var sec: Color = _tint(item["secondary"] as Color, night)
	var acc: Color = _tint(item["accent"] as Color, night)
	var bx: float = w * 0.19
	var bw: float = w * 0.46
	var base_y: float = floor_y + h * 0.10
	# Wooden/velvet headboard.
	_draw_rounded_rect(Rect2(bx + u * 1.0, base_y - h * 0.25, bw - u * 2.0, h * 0.14), acc, line_col, lw, u * 3.0)
	# Fluffy pillows.
	_draw_rounded_rect(Rect2(bx + u * 4.0, base_y - h * 0.18, bw * 0.40, u * 6.2), sec, line_col, lw * 0.85, u * 2.4)
	_draw_rounded_rect(Rect2(bx + bw * 0.52, base_y - h * 0.18, bw * 0.40, u * 6.2), sec, line_col, lw * 0.85, u * 2.4)
	# Mattress + folded cozy duvet.
	_draw_rounded_rect(Rect2(bx, base_y - h * 0.11, bw, h * 0.11), pri, line_col, lw, u * 2.4)
	_draw_rounded_rect(Rect2(bx + u * 1.0, base_y - h * 0.115, bw - u * 2.0, h * 0.042), sec, line_col, lw * 0.8, u * 1.6)
	# Foot legs.
	for lx: float in [bx + u * 2.4, bx + bw - u * 4.4]:
		draw_rect(Rect2(lx, base_y - u * 0.5, u * 2.0, u * 2.8), acc)


func _draw_lamp(w: float, h: float, floor_y: float, u: float, night: bool, line_col: Color, lw: float, item: Dictionary) -> void:
	var pri: Color = _tint(item["primary"] as Color, night)
	var sec: Color = _tint(item["secondary"] as Color, night)
	var acc: Color = _tint(item["accent"] as Color, night)
	var lx: float = w * 0.11
	var shade_y: float = h * (0.44 if room_id == CatalogScript.ROOM_BEDROOM else 0.34)
	var base_y: float = floor_y + h * 0.08
	# Warm night glow behind the lamp.
	if night:
		var glow_c: Vector2 = Vector2(lx, shade_y + u * 2.0)
		draw_circle(glow_c, u * 22.0, Color(1.0, 0.85, 0.52, 0.10))
		draw_circle(glow_c, u * 12.0, Color(1.0, 0.87, 0.58, 0.18))
	if room_id == CatalogScript.ROOM_BEDROOM:
		# Cozy bedside table under table lamp.
		_draw_rounded_rect(Rect2(lx - u * 5.8, floor_y - h * 0.05, u * 11.6, h * 0.13), acc, line_col, lw, u * 1.6)
		draw_line(Vector2(lx, shade_y + u * 4.0), Vector2(lx, floor_y - h * 0.05), pri, maxf(u * 1.2, 3.0))
	else:
		# Standing floor lamp pole + circular base.
		draw_line(Vector2(lx, shade_y + u * 4.0), Vector2(lx, base_y), acc, maxf(u * 1.0, 2.5))
		draw_colored_polygon(_ellipse_pts(Vector2(lx, base_y), u * 4.4, u * 1.4, 16), acc)
	# Lamp shade trapezoid.
	var shade: PackedVector2Array = PackedVector2Array([
		Vector2(lx - u * 3.8, shade_y - u * 3.4),
		Vector2(lx + u * 3.8, shade_y - u * 3.4),
		Vector2(lx + u * 6.0, shade_y + u * 4.0),
		Vector2(lx - u * 6.0, shade_y + u * 4.0),
	])
	var shade_fill: Color = Color("#FFE39F") if night else sec
	draw_colored_polygon(shade, shade_fill)
	var closed: PackedVector2Array = shade.duplicate()
	closed.append(shade[0])
	draw_polyline(closed, line_col, lw, true)


func _draw_plant(w: float, h: float, floor_y: float, u: float, night: bool, line_col: Color, lw: float, item: Dictionary) -> void:
	var pri: Color = _tint(item["primary"] as Color, night)
	var acc: Color = _tint(item["accent"] as Color, night)
	var px: float = w * 0.71
	var py: float = floor_y + h * 0.06
	# Leaves.
	var leaf_c: Color = Color("#4B7C54") if night else Color("#6FB26C")
	for ang_deg: float in [-42.0, -16.0, 14.0, 40.0]:
		var dir: Vector2 = Vector2(0.0, -1.0).rotated(deg_to_rad(ang_deg))
		var tip: Vector2 = Vector2(px, py - u * 6.0) + dir * u * 8.5
		draw_line(Vector2(px, py - u * 5.0), tip, leaf_c.darkened(0.2), maxf(u * 0.8, 2.0), true)
		draw_circle(tip, u * 3.0, leaf_c)
	# Pot.
	var pot: PackedVector2Array = PackedVector2Array([
		Vector2(px - u * 4.6, py - u * 6.0),
		Vector2(px + u * 4.6, py - u * 6.0),
		Vector2(px + u * 3.4, py + u * 1.0),
		Vector2(px - u * 3.4, py + u * 1.0),
	])
	draw_colored_polygon(pot, pri)
	draw_rect(Rect2(px - u * 5.0, py - u * 7.2, u * 10.0, u * 1.8), acc)
	var closed: PackedVector2Array = pot.duplicate()
	closed.append(pot[0])
	draw_polyline(closed, line_col, lw * 0.85, true)


func _draw_scratcher(w: float, h: float, floor_y: float, u: float, night: bool, line_col: Color, lw: float, item: Dictionary) -> void:
	var pri: Color = _tint(item["primary"] as Color, night)
	var sec: Color = _tint(item["secondary"] as Color, night)
	var acc: Color = _tint(item["accent"] as Color, night)
	var cx: float = w * 0.86
	var base_y: float = floor_y + h * 0.14
	var top_y: float = floor_y - h * 0.15
	# Base platform.
	_draw_rounded_rect(Rect2(cx - u * 8.0, base_y - u * 2.4, u * 16.0, u * 2.8), pri, line_col, lw, u * 1.2)
	# Sisal scratching post.
	var post: Rect2 = Rect2(cx - u * 2.2, top_y + u * 2.0, u * 4.4, base_y - top_y - u * 4.2)
	draw_rect(post, sec)
	for ry: int in range(5):
		var y_line: float = post.position.y + post.size.y * float(ry + 1) / 6.0
		draw_line(Vector2(post.position.x, y_line), Vector2(post.end.x, y_line), acc, maxf(lw * 0.6, 1.0))
	draw_rect(post, line_col, false, lw * 0.85)
	# Top perch bed + hanging pom-pom toy.
	_draw_rounded_rect(Rect2(cx - u * 7.8, top_y - u * 1.0, u * 15.6, u * 3.4), pri, line_col, lw, u * 1.4)
	draw_line(Vector2(cx - u * 5.2, top_y + u * 2.4), Vector2(cx - u * 5.2, top_y + u * 8.0), line_col, maxf(lw * 0.6, 1.2))
	draw_circle(Vector2(cx - u * 5.2, top_y + u * 8.6), u * 1.5, acc)


func _draw_cat_bed(w: float, h: float, u: float, night: bool, line_col: Color, lw: float, item: Dictionary) -> void:
	var pri: Color = _tint(item["primary"] as Color, night)
	var sec: Color = _tint(item["secondary"] as Color, night)
	var c: Vector2 = Vector2(w * 0.56, h * 0.82)
	var outer: PackedVector2Array = _ellipse_pts(c, u * 11.5, u * 5.4, 24)
	var inner: PackedVector2Array = _ellipse_pts(c + Vector2(0.0, -u * 0.6), u * 8.6, u * 3.6, 20)
	draw_colored_polygon(outer, pri)
	draw_colored_polygon(inner, sec)
	var closed: PackedVector2Array = outer.duplicate()
	closed.append(outer[0])
	draw_polyline(closed, line_col, lw * 0.85, true)


func _draw_toy(w: float, h: float, u: float, night: bool, line_col: Color, lw: float, item: Dictionary) -> void:
	var pri: Color = _tint(item["primary"] as Color, night)
	var acc: Color = _tint(item["accent"] as Color, night)
	var c: Vector2 = Vector2(w * 0.24, h * 0.86)
	# Yarn ball with playful curved thread.
	draw_circle(c, u * 3.2, pri)
	draw_arc(c, u * 3.2, 0.0, TAU, 18, line_col, lw * 0.8, true)
	draw_arc(c, u * 1.9, 0.4, 2.7, 10, acc, lw * 0.7, true)
	var tail_pts: PackedVector2Array = PackedVector2Array([
		c + Vector2(u * 3.0, u * 1.4),
		c + Vector2(u * 6.8, u * 2.4),
		c + Vector2(u * 9.6, u * 0.6),
	])
	draw_polyline(tail_pts, pri, maxf(lw * 0.9, 1.8), true)


func _draw_rounded_rect(r: Rect2, fill: Color, border: Color, lw: float, radius: float) -> void:
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = fill
	sb.set_corner_radius_all(int(radius))
	sb.set_border_width_all(maxi(int(roundf(lw)), 1))
	sb.border_color = border
	sb.anti_aliasing = true
	draw_style_box(sb, r)


func _ellipse_pts(center: Vector2, rx: float, ry: float, segs: int) -> PackedVector2Array:
	var pts: PackedVector2Array = PackedVector2Array()
	pts.resize(segs)
	for i: int in range(segs):
		var ang: float = TAU * float(i) / float(segs)
		pts[i] = center + Vector2(cos(ang) * rx, sin(ang) * ry)
	return pts


# ---------------------------------------------------------------------------
# Autoload helpers
# ---------------------------------------------------------------------------

func _get_autoload(node_name: String) -> Node:
	if is_inside_tree():
		return get_node_or_null("/root/" + node_name)
	return null


func _is_night_mode() -> bool:
	var pal: Node = _get_autoload("Palette")
	if pal != null and pal.has_method("is_night"):
		return bool(pal.call("is_night"))
	return false


func _current_phase() -> int:
	var pal: Node = _get_autoload("Palette")
	if pal != null and pal.has_method("phase"):
		return int(pal.call("phase"))
	return PaletteScript.Phase.NOON


func _reduce_motion() -> bool:
	var sm: Node = _get_autoload("SaveManager")
	if sm != null and sm.has_method("get_value"):
		return bool(sm.call("get_value", "settings.reduce_motion", false))
	return false


func _play_sfx(id: StringName) -> void:
	var audio: Node = _get_autoload("Audio")
	if audio != null and audio.has_method("play_sfx"):
		audio.call("play_sfx", id)


# ---------------------------------------------------------------------------
# Top overlay: floating petting hearts + Photo Mode filter & Polaroid frame
# ---------------------------------------------------------------------------

class _RoomOverlay extends Control:
	var filter_mode: StringName = &"normal"
	var polaroid_frame: bool = false
	var caption: String = ""
	var _hearts: Array[Dictionary] = []

	func _ready() -> void:
		set_process(false)

	func spawn_hearts(origin: Vector2, count: int, reduce_motion: bool) -> void:
		for i: int in range(count):
			var spread: float = (float(i) - float(count - 1) * 0.5) * 20.0
			_hearts.append({
				"pos": origin + Vector2(spread, -float(i % 2) * 8.0),
				"age": 0.0,
				"life": 0.55 if reduce_motion else 1.25,
				"drift": 0.0 if reduce_motion else (38.0 + float(i) * 10.0),
				"r": 7.5 + float(i % 2) * 2.0,
			})
		set_process(true)
		queue_redraw()

	func _process(delta: float) -> void:
		var write_i: int = 0
		for i: int in range(_hearts.size()):
			var h: Dictionary = _hearts[i]
			h["age"] = float(h["age"]) + delta
			if float(h["age"]) < float(h["life"]):
				_hearts[write_i] = h
				write_i += 1
		if write_i < _hearts.size():
			_hearts.resize(write_i)
		if _hearts.is_empty():
			set_process(false)
		queue_redraw()

	func _draw() -> void:
		# Floating hearts.
		for h: Dictionary in _hearts:
			var t: float = clampf(float(h["age"]) / maxf(float(h["life"]), 0.01), 0.0, 1.0)
			var pos: Vector2 = (h["pos"] as Vector2) + Vector2(sin(t * 5.0) * 6.0, -float(h["drift"]) * t)
			var alpha: float = sin(t * PI) if t < 0.85 else (1.0 - t) / 0.15
			var col: Color = Color(0.95, 0.48, 0.62, clampf(alpha, 0.0, 1.0))
			var r: float = float(h["r"])
			draw_circle(pos + Vector2(-r * 0.45, -r * 0.22), r * 0.52, col)
			draw_circle(pos + Vector2(r * 0.45, -r * 0.22), r * 0.52, col)
			draw_colored_polygon(PackedVector2Array([
				pos + Vector2(-r * 0.94, -r * 0.04),
				pos + Vector2(r * 0.94, -r * 0.04),
				pos + Vector2(0.0, r * 0.92),
			]), col)

		# Photo Mode color wash.
		var full: Rect2 = Rect2(Vector2.ZERO, size)
		if filter_mode == &"warm":
			draw_rect(full, Color(1.0, 0.72, 0.36, 0.18))
		elif filter_mode == &"polaroid":
			draw_rect(full, Color(1.0, 0.90, 0.72, 0.14))
		elif filter_mode == &"bw":
			draw_rect(full, Color(0.28, 0.28, 0.30, 0.36))
		elif filter_mode == &"night":
			draw_rect(full, Color(0.14, 0.12, 0.36, 0.30))

		if polaroid_frame and size.x > 60.0 and size.y > 80.0:
			var border: float = 16.0
			var bottom_h: float = 54.0
			var paper: Color = Color("#FFFDF8")
			draw_rect(Rect2(0.0, 0.0, size.x, border), paper)
			draw_rect(Rect2(0.0, 0.0, border, size.y), paper)
			draw_rect(Rect2(size.x - border, 0.0, border, size.y), paper)
			draw_rect(Rect2(0.0, size.y - bottom_h, size.x, bottom_h), paper)
			draw_rect(Rect2(border, border, size.x - border * 2.0, size.y - border - bottom_h), Color(0.28, 0.22, 0.18, 0.28), false, 1.5)
			if not caption.is_empty():
				var font: Font = ThemeDB.fallback_font
				var fsize: int = 20
				var ts: Vector2 = font.get_string_size(caption, HORIZONTAL_ALIGNMENT_CENTER, -1, fsize)
				draw_string(font, Vector2((size.x - ts.x) * 0.5, size.y - 20.0), caption, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, Color("#4A3B32"))
