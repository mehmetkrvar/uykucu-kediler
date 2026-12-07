extends SceneTree
## Day 26: release settings stay consistent — version, icon files, boot splash, the mobile renderer and the
## Android / Windows export presets (package name, version, launcher icons, permissions, no secrets).
## Never touches the player's save.
## Run: godot --headless --path . --script res://tests/test_day26_export.gd

const PRESETS: String = "res://export_presets.cfg"
const ICONS: Array[String] = [
	"res://assets/icon/icon_192.png",
	"res://assets/icon/icon_512.png",
	"res://assets/icon/icon_1024.png",
	"res://assets/icon/adaptive_fg_432.png",
	"res://assets/icon/adaptive_bg_432.png",
	"res://assets/icon/adaptive_mono_432.png",
	"res://assets/art/screens/loading_bg_tr.jpg",
	"res://assets/art/screens/loading_bg_en.jpg",
	"res://assets/art/screens/loading_kitten.png",
]

var _passed: int = 0
var _failed: int = 0


func _initialize() -> void:
	_test_project_settings()
	_test_icon_files()
	_test_presets()
	print("Day 26 export tests finished: %d passed, %d failed" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _test_project_settings() -> void:
	_check(str(ProjectSettings.get_setting("application/config/version")) == "1.0.0", "version 1.0.0")
	_check(str(ProjectSettings.get_setting("application/config/icon")) == "res://assets/icon/icon_512.png",
		"project icon is the sleepy cat")
	_check(not bool(ProjectSettings.get_setting("application/boot_splash/show_image", true)),
		"duplicate static boot splash image disabled")
	_check(str(ProjectSettings.get_setting("application/run/main_scene")) == "res://scenes/splash_screen.tscn",
		"main scene launches bilingual animated SplashScreen")
	_check(str(ProjectSettings.get_setting("rendering/renderer/rendering_method.mobile")) == "gl_compatibility",
		"phones use the Compatibility renderer (widest device support)")
	_check(int(ProjectSettings.get_setting("display/window/handheld/orientation")) == 1, "portrait only")
	_check(bool(ProjectSettings.get_setting("rendering/textures/vram_compression/import_etc2_astc")),
		"ETC2/ASTC textures for Android")


func _test_icon_files() -> void:
	for path: String in ICONS:
		_check(FileAccess.file_exists(path), "icon file exists: " + path)
	var sizes: Dictionary = {
		"res://assets/icon/icon_192.png": 192, "res://assets/icon/icon_512.png": 512,
		"res://assets/icon/adaptive_fg_432.png": 432, "res://assets/icon/adaptive_bg_432.png": 432,
		"res://assets/icon/adaptive_mono_432.png": 432,
	}
	for path: String in sizes.keys():
		var img: Image = Image.load_from_file(ProjectSettings.globalize_path(path))
		_check(img != null and img.get_width() == int(sizes[path]) and img.get_height() == int(sizes[path]),
			"%s is %d px" % [path, int(sizes[path])])
	var fg: Image = Image.load_from_file(ProjectSettings.globalize_path("res://assets/icon/adaptive_fg_432.png"))
	_check(fg != null and fg.detect_alpha() != Image.ALPHA_NONE and fg.get_pixel(4, 4).a < 0.05,
		"adaptive foreground is transparent outside the cat")
	var bg: Image = Image.load_from_file(ProjectSettings.globalize_path("res://assets/icon/adaptive_bg_432.png"))
	_check(bg != null and bg.get_pixel(4, 4).a > 0.99 and bg.get_pixel(427, 427).a > 0.99, "adaptive background is full bleed")


func _test_presets() -> void:
	var cfg: ConfigFile = ConfigFile.new()
	_check(cfg.load(PRESETS) == OK, "export_presets.cfg loads")
	_check(str(cfg.get_value("preset.0", "platform", "")) == "Android", "preset 0 is Android")
	_check(str(cfg.get_value("preset.0.options", "package/unique_name", "")) == "com.sleepycats.game", "package name")
	_check(int(cfg.get_value("preset.0.options", "version/code", 0)) == 1, "version code 1")
	_check(str(cfg.get_value("preset.0.options", "version/name", "")) == str(ProjectSettings.get_setting("application/config/version")),
		"Android version name matches the project version")
	_check(bool(cfg.get_value("preset.0.options", "architectures/arm64-v8a", false)), "arm64 included (Play requirement)")
	_check(bool(cfg.get_value("preset.0.options", "permissions/vibrate", false)), "VIBRATE permission for haptics")
	for key: String in ["main_192x192", "adaptive_foreground_432x432", "adaptive_background_432x432",
			"adaptive_monochrome_432x432"]:
		var p: String = str(cfg.get_value("preset.0.options", "launcher_icons/" + key, ""))
		_check(not p.is_empty() and FileAccess.file_exists(p), "launcher icon %s -> %s" % [key, p])
	# Only VIBRATE: no internet, no location, no storage (design: no tracking before Day 25 decisions).
	var perms: Array = []
	for k: String in cfg.get_section_keys("preset.0.options"):
		if k.begins_with("permissions/") and k != "permissions/custom_permissions" and bool(cfg.get_value("preset.0.options", k, false)):
			perms.append(k)
	_check(perms == ["permissions/vibrate"], "only the VIBRATE permission is requested %s" % str(perms))
	var text: String = FileAccess.get_file_as_string(PRESETS)
	_check(not text.contains("keystore/release_password=\"") or text.contains("keystore/release_password=\"\""),
		"no release keystore password stored in the repo")
	var exclude: String = str(cfg.get_value("preset.0", "exclude_filter", ""))
	_check(exclude.contains("tests/*") and exclude.contains("docs/*") and exclude.contains("scripts/tools/*"),
		"tests, docs and tools stay out of the package")
	_check(str(cfg.get_value("preset.1", "platform", "")) == "Windows Desktop", "preset 1 is a Windows test build")


func _check(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		print("FAIL: " + label)
