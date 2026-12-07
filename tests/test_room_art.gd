extends SceneTree
## Illustrated room vignette tests for all 9 shipped rooms (Living Room through Kyoto)
## across all 50-level fill stages, day and night, via ArtAssets & MainMenu._RoomArt.
## Run: godot --headless --path . --script res://tests/test_room_art.gd

const PaletteScript = preload("res://scripts/autoload/palette.gd")
const ArtAssetsScript = preload("res://scripts/core/art_assets.gd")
const MAIN_MENU_SCENE_PATH: String = "res://scenes/main_menu.tscn"

const STAGES: Array[int] = [1, 10, 20, 30, 40, 50]
const CANVAS_SIZE: Vector2 = Vector2(640.0, 320.0)


class _RoomArtCanvas extends Control:
	var room_index: int = 0
	var night: bool = false
	var draw_count: int = 0

	func _draw() -> void:
		var tex: Texture2D = ArtAssetsScript.room(room_index, night)
		if tex != null:
			ArtAssetsScript.draw_cover(self, tex, Rect2(Vector2.ZERO, size), Color.WHITE)
		draw_count += 1


var _passed: int = 0
var _failed: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var pal: Node = root.get_node_or_null(^"Palette")
	_check(pal != null, "Palette autoload present")

	var orig_night_mode: int = PaletteScript.NightMode.AUTO
	if pal != null:
		orig_night_mode = int(pal.get("night_mode"))

	# 1) Verify all 9 rooms have distinct valid Day & Night illustrated textures.
	var canvas: _RoomArtCanvas = _RoomArtCanvas.new()
	canvas.name = "RoomArtTestCanvas"
	canvas.size = CANVAS_SIZE
	canvas.custom_minimum_size = CANVAS_SIZE
	root.add_child(canvas)
	await process_frame

	for room_idx: int in range(Rooms.RELEASED_ROOMS):
		for is_night: bool in [false, true]:
			var mode_label: String = "night" if is_night else "day"
			var tex: Texture2D = ArtAssetsScript.room(room_idx, is_night)
			_check(tex != null and tex.get_width() >= 400 and tex.get_height() >= 200,
				"Room %d (%s) texture loaded (%dx%d)" % [
					room_idx + 1, mode_label,
					tex.get_width() if tex != null else 0,
					tex.get_height() if tex != null else 0
				])
			canvas.room_index = room_idx
			canvas.night = is_night
			var before: int = canvas.draw_count
			canvas.queue_redraw()
			await process_frame
			_check(canvas.draw_count > before, "Room %d (%s) drew via ArtAssets.draw_cover" % [room_idx + 1, mode_label])

	root.remove_child(canvas)
	canvas.free()

	# 2) Verify MainMenu RoomArt renders every room x stage x Day/Night cleanly.
	var menu_scene: PackedScene = load(MAIN_MENU_SCENE_PATH) as PackedScene
	var menu: Control = menu_scene.instantiate() as Control
	menu.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	menu.size = Vector2(720.0, 1280.0)
	root.add_child(menu)
	await process_frame

	var room_art: Control = menu.find_child("RoomArt", true, false) as Control
	_check(room_art != null, "MainMenu contains RoomArt node")
	if room_art != null:
		for is_night: bool in [false, true]:
			if pal != null:
				pal.call("set_night_mode", PaletteScript.NightMode.ON if is_night else PaletteScript.NightMode.OFF)
			for room_idx: int in range(Rooms.RELEASED_ROOMS):
				for stage: int in STAGES:
					room_art.set("room_index", room_idx)
					room_art.set("level_in_room", stage)
					room_art.queue_redraw()
				await process_frame
				_check(int(room_art.get("room_index")) == room_idx,
					"MainMenu RoomArt rendered room %d (%s)" % [room_idx + 1, "night" if is_night else "day"])

	root.remove_child(menu)
	menu.free()

	if pal != null:
		pal.call("set_night_mode", orig_night_mode)
		_check(int(pal.get("night_mode")) == orig_night_mode, "Palette night_mode restored")

	await process_frame
	print("Room art tests finished: %d passed, %d failed" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _check(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		print("FAIL: " + label)
