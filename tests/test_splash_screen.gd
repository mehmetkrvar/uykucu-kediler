extends SceneTree
## Headless tests for bilingual animated SplashScreen (TR & EN launch flow).
## Run: godot --headless --path . --script res://tests/test_splash_screen.gd

const SplashScene: PackedScene = preload("res://scenes/splash_screen.tscn")
const ArtAssetsScript = preload("res://scripts/core/art_assets.gd")

var _passed: int = 0
var _failed: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await _test_loading_assets()
	await _test_splash_tr_and_en()
	await _test_splash_progress_and_reduce_motion()

	print("SplashScreen tests finished: %d passed, %d failed" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _test_loading_assets() -> void:
	var tr_tex: Texture2D = ArtAssetsScript.loading_bg("tr")
	var en_tex: Texture2D = ArtAssetsScript.loading_bg("en")
	var en_us_tex: Texture2D = ArtAssetsScript.loading_bg("en_US")
	var tr_tr_tex: Texture2D = ArtAssetsScript.loading_bg("tr_TR")
	var kitten_tex: Texture2D = ArtAssetsScript.loading_kitten()

	_check(tr_tex != null, "ArtAssets.loading_bg('tr') loads Turkish splash background")
	_check(en_tex != null, "ArtAssets.loading_bg('en') loads English splash background")
	_check(tr_tex != en_tex, "TR and EN loading backgrounds are distinct textures")
	_check(tr_tr_tex == tr_tex, "Locale 'tr_TR' maps to TR loading background")
	_check(en_us_tex == en_tex, "Locale 'en_US' maps to EN loading background")
	_check(kitten_tex != null, "ArtAssets.loading_kitten() loads yarn-rolling kitten sprite")


func _test_splash_tr_and_en() -> void:
	var sp_tr: Control = SplashScene.instantiate() as Control
	sp_tr.set("auto_advance", false)
	sp_tr.set("locale_override", "tr")
	root.add_child(sp_tr)
	await process_frame

	var art_tr: TextureRect = sp_tr.get_node_or_null(^"LoadingArtwork") as TextureRect
	_check(art_tr != null and art_tr.texture == ArtAssetsScript.loading_bg("tr"), "SplashScreen selects TR artwork for locale 'tr'")
	root.remove_child(sp_tr)
	sp_tr.free()

	var sp_en: Control = SplashScene.instantiate() as Control
	sp_en.set("auto_advance", false)
	sp_en.set("locale_override", "en")
	root.add_child(sp_en)
	await process_frame

	var art_en: TextureRect = sp_en.get_node_or_null(^"LoadingArtwork") as TextureRect
	_check(art_en != null and art_en.texture == ArtAssetsScript.loading_bg("en"), "SplashScreen selects EN artwork for locale 'en'")
	root.remove_child(sp_en)
	sp_en.free()


func _test_splash_progress_and_reduce_motion() -> void:
	var sp: Control = SplashScene.instantiate() as Control
	sp.set("auto_advance", false)
	sp.set("locale_override", "tr")
	root.add_child(sp)
	await process_frame

	sp.set("progress", 0.65)
	_check(is_equal_approx(float(sp.get("progress")), 0.65), "SplashScreen progress accepts 0.65")
	sp.set("progress", 1.8)
	_check(is_equal_approx(float(sp.get("progress")), 1.0), "SplashScreen progress clamps above 1.0")
	sp.set("progress", -0.4)
	_check(is_equal_approx(float(sp.get("progress")), 0.0), "SplashScreen progress clamps below 0.0")

	var main_scene: String = str(ProjectSettings.get_setting("application/run/main_scene", ""))
	_check(main_scene == "res://scenes/splash_screen.tscn", "project.godot main_scene points to splash_screen.tscn")

	root.remove_child(sp)
	sp.free()


func _check(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		push_error("FAIL: " + label)
