extends SceneTree
## Captures a PNG of a scene. Usage:
## godot --path . --script res://scripts/tools/screenshot.gd -- <scene_path> <out_png>

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var scene_path: String = args[0] if args.size() > 0 else "res://scenes/main_menu.tscn"
	var out_path: String = args[1] if args.size() > 1 else "user://screenshot.png"
	change_scene_to_file(scene_path)
	await create_timer(1.0).timeout
	await RenderingServer.frame_post_draw
	var img: Image = root.get_texture().get_image()
	img.save_png(out_path)
	print("Saved ", out_path)
	quit()
