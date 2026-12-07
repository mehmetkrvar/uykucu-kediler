extends SceneTree
## Rasterises the icon SVGs written by scripts/tools/make_icon_svgs.py into the PNGs used by the export
## presets (Day 26). Output in res://assets/icon/:
##   icon_192.png            Android legacy launcher icon (rounded icon.svg)
##   icon_512.png            Play Store icon (square, full bleed)
##   adaptive_fg_432.png     Android adaptive foreground
##   adaptive_bg_432.png     Android adaptive background
##   adaptive_mono_432.png   Android 13 themed (monochrome) icon
##   icon_256.png            desktop / Windows icon source
## Run: godot --headless --path . --script res://scripts/tools/render_icons.gd

const DIR: String = "res://assets/icon/"
const JOBS: Array = [
	["icon.svg", "icon_192.png", 192],
	["icon.svg", "icon_256.png", 256],
	["icon_store.svg", "icon_512.png", 512],
	["adaptive_fg.svg", "adaptive_fg_432.png", 432],
	["adaptive_bg.svg", "adaptive_bg_432.png", 432],
	["adaptive_mono.svg", "adaptive_mono_432.png", 432],
]


func _initialize() -> void:
	var failed: int = 0
	for job: Array in JOBS:
		var src: String = DIR + str(job[0])
		var out: String = DIR + str(job[1])
		var px: int = int(job[2])
		var text: String = FileAccess.get_file_as_string(src)
		if text.is_empty():
			push_error("render_icons: cannot read " + src)
			failed += 1
			continue
		var img: Image = Image.new()
		if img.load_svg_from_string(text, float(px) / 512.0) != OK:
			push_error("render_icons: cannot rasterise " + src)
			failed += 1
			continue
		if img.get_width() != px:
			img.resize(px, px, Image.INTERPOLATE_LANCZOS)
		if img.save_png(ProjectSettings.globalize_path(out)) != OK:
			failed += 1
			continue
		print("render_icons: %s (%d px)" % [out, px])
	quit(1 if failed > 0 else 0)
