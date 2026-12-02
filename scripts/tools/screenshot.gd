extends SceneTree
## Captures a PNG of a scene. Usage:
## godot --path . --script res://scripts/tools/screenshot.gd -- <scene_path> <out_png> [night|day] [hour=H] [wait=S]
## night / day force the night theme on / off; hour=H (0-23) sets Palette.hour_override before the scene loads
## (time-of-day light, and the night theme in Auto). The room light is snapped, so the shot shows the final tint.

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var scene_path: String = args[0] if args.size() > 0 else "res://scenes/main_menu.tscn"
	var out_path: String = args[1] if args.size() > 1 else "user://screenshot.png"
	var palette: Node = root.get_node("Palette")
	for a: String in args:
		if a.begins_with("hour="):
			palette.set("hour_override", clampi(int(a.substr(5)), 0, 23))
	if args.has("night"):
		palette.call("set_night_mode", 1)   # Palette.NightMode.ON
	elif args.has("day"):
		palette.call("set_night_mode", 2)   # Palette.NightMode.OFF
	var daylight: Node = palette.get_node_or_null("DaylightLayer")
	if daylight != null and daylight.has_method("snap"):
		daylight.call("snap")
	change_scene_to_file(scene_path)
	var wait_sec: float = 1.0
	for a: String in args:
		if a.begins_with("wait="):
			wait_sec = float(a.substr(5))
	await create_timer(wait_sec).timeout
	await RenderingServer.frame_post_draw
	var img: Image = root.get_texture().get_image()
	img.save_png(out_path)
	print("Saved ", out_path)
	quit()
