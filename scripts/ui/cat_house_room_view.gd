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
const ArtAssetsScript = preload("res://scripts/core/art_assets.gd")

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
		existing.album_cat_id = cid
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
# Illustrated Cat House room background & ambiance
# ---------------------------------------------------------------------------

func _dominant_style() -> int:
	var counts: Array[int] = [0, 0, 0, 0]
	for slot: Variant in equipped.keys():
		var item: Dictionary = CatalogScript.get_item(str(equipped[slot]))
		if item.is_empty():
			continue
		var st: int = clampi(int(item.get("style", 0)), 0, 3)
		counts[st] += 2 if (str(slot) == "sofa" or str(slot) == "rug") else 1
	var best_style: int = 0
	var best_cnt: int = -1
	for i: int in range(4):
		if counts[i] > best_cnt:
			best_cnt = counts[i]
			best_style = i
	return best_style


func _draw() -> void:
	var w: float = size.x
	var h: float = size.y
	if w < 16.0 or h < 16.0:
		return
	var night: bool = _is_night_mode()
	var phase: int = _current_phase()
	var full: Rect2 = Rect2(Vector2.ZERO, size)
	var style_idx: int = _dominant_style()
	var bg_tex: Texture2D = ArtAssetsScript.cat_house_room(room_id, style_idx)
	if bg_tex != null:
		var mod: Color = Color(0.76, 0.75, 0.90, 1.0) if night else (
			Color(1.0, 0.93, 0.85, 1.0) if phase == PaletteScript.Phase.EVENING else Color.WHITE
		)
		ArtAssetsScript.draw_cover(self, bg_tex, full, mod)
	else:
		draw_rect(full, Color("#2C2544") if night else Color("#FFF4E4"), true)

	# Warm cozy lamp halo glow at night when a lamp is equipped.
	if night and equipped.has("lamp"):
		var halo: Texture2D = ArtAssetsScript.vfx("lamp_halo")
		if halo != null:
			var hr: float = minf(w, h) * 0.48
			var lc: Vector2 = Vector2(w * 0.16, h * 0.36)
			ArtAssetsScript.draw_contain(
				self, halo, Rect2(lc - Vector2(hr, hr), Vector2(hr * 2.0, hr * 2.0)),
				Color(1.0, 0.92, 0.72, 0.52)
			)

	# Subtle accent tint bar along bottom edge reflecting the equipped rug/sofa palette.
	if equipped.has("sofa"):
		var sofa_item: Dictionary = CatalogScript.get_item(str(equipped["sofa"]))
		if sofa_item.has("accent"):
			var acc: Color = sofa_item["accent"] as Color
			draw_rect(Rect2(0.0, h - 5.0, w, 5.0), Color(acc.r, acc.g, acc.b, 0.45), true)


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
		# Floating illustrated petting hearts.
		var heart_tex: Texture2D = ArtAssetsScript.icon("heart")
		for h: Dictionary in _hearts:
			var t: float = clampf(float(h["age"]) / maxf(float(h["life"]), 0.01), 0.0, 1.0)
			var pos: Vector2 = (h["pos"] as Vector2) + Vector2(sin(t * 5.0) * 6.0, -float(h["drift"]) * t)
			var alpha: float = clampf(sin(t * PI) if t < 0.85 else (1.0 - t) / 0.15, 0.0, 1.0)
			var sz: float = float(h["r"]) * 2.6
			if heart_tex != null:
				ArtAssetsScript.draw_contain(
					self, heart_tex, Rect2(pos - Vector2(sz * 0.5, sz * 0.5), Vector2(sz, sz)),
					Color(1.0, 1.0, 1.0, alpha)
				)

		# Photo Mode color wash.
		var full: Rect2 = Rect2(Vector2.ZERO, size)
		if filter_mode == &"warm":
			draw_rect(full, Color(1.0, 0.72, 0.36, 0.18))
		elif filter_mode == &"polaroid":
			draw_rect(full, Color(1.0, 0.90, 0.72, 0.12))
		elif filter_mode == &"bw":
			draw_rect(full, Color(0.28, 0.28, 0.30, 0.36))
		elif filter_mode == &"night":
			draw_rect(full, Color(0.14, 0.12, 0.36, 0.30))

		if polaroid_frame and size.x > 60.0 and size.y > 80.0:
			var ptex: Texture2D = ArtAssetsScript.polaroid_frame()
			if ptex != null:
				draw_texture_rect(ptex, full, false, Color.WHITE)
			else:
				var border: float = 16.0
				var bottom_h: float = 54.0
				var paper: Color = Color("#FFFDF8")
				draw_rect(Rect2(0.0, 0.0, size.x, border), paper)
				draw_rect(Rect2(0.0, 0.0, border, size.y), paper)
				draw_rect(Rect2(size.x - border, 0.0, border, size.y), paper)
				draw_rect(Rect2(0.0, size.y - bottom_h, size.x, bottom_h), paper)
			if not caption.is_empty():
				var font: Font = ArtAssetsScript.ui_font("bold")
				var fsize: int = 20
				var ts: Vector2 = font.get_string_size(caption, HORIZONTAL_ALIGNMENT_CENTER, -1, fsize)
				draw_string(font, Vector2((size.x - ts.x) * 0.5, size.y - 20.0), caption, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, Color("#4A3B32"))
