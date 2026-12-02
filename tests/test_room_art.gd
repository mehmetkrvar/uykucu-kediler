extends SceneTree
## Day 16: Main menu room vignette tests for rooms 2..8 (Library, Garden, Attic,
## Winter Cabin, Beach, Istanbul, Kyoto) across all 50-level fill stages, day and night.
## Run: godot --headless --path . --script res://tests/test_room_art.gd

const PaletteScript = preload("res://scripts/autoload/palette.gd")
const RoomArtLibraryScript = preload("res://scripts/ui/room_art/room_art_library.gd")
const RoomArtGardenScript = preload("res://scripts/ui/room_art/room_art_garden.gd")
const RoomArtAtticScript = preload("res://scripts/ui/room_art/room_art_attic.gd")
const RoomArtWinterCabinScript = preload("res://scripts/ui/room_art/room_art_winter_cabin.gd")

const BEACH_PATH: String = "res://scripts/ui/room_art/room_art_beach.gd"
const ISTANBUL_PATH: String = "res://scripts/ui/room_art/room_art_istanbul.gd"
const KYOTO_PATH: String = "res://scripts/ui/room_art/room_art_kyoto.gd"

const STAGES: Array[int] = [1, 10, 20, 30, 40, 50]
const CANVAS_SIZE: Vector2 = Vector2(640.0, 320.0)


class _ArtCanvas extends Control:
	var art_script: GDScript = null
	var stage: int = 1
	var night: bool = false
	var draw_count: int = 0

	func _draw() -> void:
		if art_script == null:
			return
		art_script.call("draw", self, size.x, size.y, stage, night)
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

	# Build ordered list of all 7 room art classes.
	# The 3 sibling-worker scripts are loaded at run time with load() so this test
	# compiles before they exist and reports a clear FAIL if any script is missing.
	var names: Array[String] = [
		"RoomArtLibrary",
		"RoomArtGarden",
		"RoomArtAttic",
		"RoomArtWinterCabin",
		"RoomArtBeach",
		"RoomArtIstanbul",
		"RoomArtKyoto",
	]
	var scripts: Array[GDScript] = [
		RoomArtLibraryScript,
		RoomArtGardenScript,
		RoomArtAtticScript,
		RoomArtWinterCabinScript,
		_load_optional_script("RoomArtBeach", BEACH_PATH),
		_load_optional_script("RoomArtIstanbul", ISTANBUL_PATH),
		_load_optional_script("RoomArtKyoto", KYOTO_PATH),
	]

	var canvas: _ArtCanvas = _ArtCanvas.new()
	canvas.name = "RoomArtTestCanvas"
	canvas.position = Vector2.ZERO
	canvas.size = CANVAS_SIZE
	canvas.custom_minimum_size = CANVAS_SIZE
	root.add_child(canvas)
	await process_frame

	_check(
		is_equal_approx(canvas.size.x, CANVAS_SIZE.x) and is_equal_approx(canvas.size.y, CANVAS_SIZE.y),
		"test Control size is 640x320 (got %.0fx%.0f)" % [canvas.size.x, canvas.size.y]
	)

	var modes: Array[bool] = [false, true]
	for idx: int in names.size():
		var class_label: String = names[idx]
		var scr: GDScript = scripts[idx]
		if scr == null:
			continue
		var has_draw: bool = _has_draw_method(scr)
		_check(has_draw, "%s exposes draw()" % class_label)
		if not has_draw:
			continue

		canvas.art_script = scr
		for is_night: bool in modes:
			var mode_label: String = "night" if is_night else "day"
			if pal != null:
				pal.call("set_night_mode", PaletteScript.NightMode.ON if is_night else PaletteScript.NightMode.OFF)
				_check(bool(pal.call("is_night")) == is_night, "Palette switched to %s for %s" % [mode_label, class_label])
			canvas.night = is_night
			for stage: int in STAGES:
				canvas.stage = stage
				var before: int = canvas.draw_count
				canvas.queue_redraw()
				await process_frame
				await process_frame
				_check(
					canvas.draw_count > before,
					"%s drew stage %d (%s)" % [class_label, stage, mode_label]
				)

		# Also check compact (640x260) and tall (640x420) aspect bounds at stage 50, plus tiny no-op size.
		var extra_sizes: Array[Vector2] = [Vector2(640.0, 260.0), Vector2(640.0, 420.0), Vector2(4.0, 4.0)]
		for sz: Vector2 in extra_sizes:
			canvas.size = sz
			canvas.custom_minimum_size = sz
			canvas.stage = 50
			canvas.night = true
			if pal != null:
				pal.call("set_night_mode", PaletteScript.NightMode.ON)
			var before_sz: int = canvas.draw_count
			canvas.queue_redraw()
			await process_frame
			await process_frame
			_check(
				canvas.draw_count > before_sz,
				"%s drew cleanly at %.0fx%.0f" % [class_label, sz.x, sz.y]
			)

		# Restore standard test size before the next class.
		canvas.size = CANVAS_SIZE
		canvas.custom_minimum_size = CANVAS_SIZE

	root.remove_child(canvas)
	canvas.free()

	if pal != null:
		pal.call("set_night_mode", orig_night_mode)
		_check(int(pal.get("night_mode")) == orig_night_mode, "Palette night_mode restored")

	await process_frame
	print("Room art tests finished: %d passed, %d failed" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _load_optional_script(label: String, path: String) -> GDScript:
	if not ResourceLoader.exists(path):
		_check(false, "missing script %s (%s)" % [label, path])
		return null
	var res: Resource = load(path)
	var scr: GDScript = res as GDScript
	_check(scr != null, "loaded script %s (%s)" % [label, path])
	return scr


func _has_draw_method(scr: GDScript) -> bool:
	if scr == null:
		return false
	var methods: Array[Dictionary] = scr.get_script_method_list()
	for m: Dictionary in methods:
		if str(m.get("name", "")) == "draw":
			return true
	return false


func _check(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		print("FAIL: " + label)
