extends SceneTree
## Day 19: Palette settings wiring, time-of-day phases, light tint and the DaylightLayer.
## Uses a temporary save path; never touches the player's save.
## Run: godot --headless --path . --script res://tests/test_daylight.gd

const TEST_SAVE := "user://test_daylight_save.json"

var _passed: int = 0
var _failed: int = 0
var _sm: Node
var _pal: Node
var _old_path: String
var _old_hour: int = -1
var _old_mode: int = 0
var _old_warm: bool = true
var _theme_events: Array = []
var _phase_events: Array = []
var _saves_elsewhere: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	# Let Palette's deferred startup settings apply run first.
	await process_frame
	_sm = root.get_node("SaveManager")
	_pal = root.get_node("Palette")
	_old_path = str(_sm.get("save_path"))
	_old_hour = int(_pal.get("hour_override"))
	_old_mode = int(_pal.get("night_mode"))
	_old_warm = bool(_pal.get("warm_night"))
	_sm.connect("saved", _on_saved)
	_sm.set("save_path", TEST_SAVE)
	_sm.call("load_data")

	_pal.connect("theme_changed", _on_theme)
	_pal.connect("phase_changed", _on_phase)

	_test_settings_wiring()
	_test_phases()
	_test_tints()
	_test_signals_once()
	_test_layer()
	await _test_tint_tween()
	_test_capture_headless()
	_test_contrast()

	_pal.disconnect("theme_changed", _on_theme)
	_pal.disconnect("phase_changed", _on_phase)
	_set_setting("night_mode", 0)
	_set_setting("warm_night", true)
	_pal.set("hour_override", _old_hour)
	_pal.call("set_night_mode", _old_mode)
	_pal.set("warm_night", _old_warm)
	_check(int(_pal.get("hour_override")) == _old_hour, "hour_override restored")
	_check(int(_pal.get("night_mode")) == _old_mode, "night_mode restored")

	_sm.call("flush")
	_sm.set("save_path", _old_path)
	_sm.call("load_data")
	_sm.call("flush")
	_check(_saves_elsewhere == 0, "never saved outside the temp save path")
	_sm.disconnect("saved", _on_saved)
	for p: String in [TEST_SAVE, TEST_SAVE + ".bak", TEST_SAVE + ".tmp"]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
	print("Daylight tests finished: %d passed, %d failed" % [_passed, _failed])
	quit(1 if _failed > 0 else 0)


func _on_theme(is_night: bool) -> void:
	_theme_events.append(is_night)


func _on_saved() -> void:
	if str(_sm.get("save_path")) != TEST_SAVE:
		_saves_elsewhere += 1


func _on_phase(p: int) -> void:
	_phase_events.append(p)


func _set_setting(key: String, value: Variant) -> void:
	var settings: Dictionary = (_sm.call("get_value", "settings", {}) as Dictionary).duplicate(true)
	settings[key] = value
	_sm.call("set_value", "settings", settings)


func _test_settings_wiring() -> void:
	_pal.set("hour_override", 14)
	_set_setting("night_mode", 1)
	_pal.call("apply_saved_settings")
	_check(int(_pal.get("night_mode")) == 1, "setting 1 -> NightMode.ON")
	_check(bool(_pal.call("is_night")), "ON at 14:00 is night")
	_set_setting("night_mode", 2)
	_pal.call("apply_saved_settings")
	_check(int(_pal.get("night_mode")) == 2, "setting 2 -> NightMode.OFF")
	_pal.set("hour_override", 23)
	_check(not bool(_pal.call("is_night")), "OFF at 23:00 is day")
	_set_setting("night_mode", 0)
	_pal.call("apply_saved_settings")
	_check(int(_pal.get("night_mode")) == 0, "setting 0 -> NightMode.AUTO")
	_check(bool(_pal.call("is_night")), "AUTO at 23:00 is night")
	_pal.set("hour_override", 10)
	_check(not bool(_pal.call("is_night")), "AUTO at 10:00 is day")
	_set_setting("night_mode", 7)
	_pal.call("apply_saved_settings")
	_check(int(_pal.get("night_mode")) == 0, "bad night_mode value falls back to AUTO")
	_set_setting("night_mode", 0)

	_check(bool(_pal.get("warm_night")), "warm_night defaults to true (key missing)")
	_set_setting("warm_night", false)
	_pal.call("apply_saved_settings")
	_check(not bool(_pal.get("warm_night")), "settings.warm_night false is applied")
	_set_setting("warm_night", true)
	_pal.call("apply_saved_settings")
	_check(bool(_pal.get("warm_night")), "settings.warm_night true is applied")


func _test_phases() -> void:
	_pal.call("set_night_mode", 0)
	var expect: Dictionary = {5: 3, 6: 0, 10: 0, 11: 1, 16: 1, 17: 2, 20: 2, 21: 3, 23: 3, 0: 3}
	for h: int in expect.keys():
		_pal.set("hour_override", h)
		_check(int(_pal.call("current_hour")) == h, "current_hour follows override %d" % h)
		_check(int(_pal.call("phase")) == int(expect[h]), "phase at %d:00 is %d (got %d)" % [h, expect[h], _pal.call("phase")])
	_pal.set("hour_override", 21)
	_check(bool(_pal.call("is_night")), "AUTO night starts at 21")
	_pal.set("hour_override", 6)
	_check(not bool(_pal.call("is_night")), "AUTO night ends at 6")
	_pal.set("hour_override", -1)
	var clock_hour: int = int(Time.get_datetime_dict_from_system().get("hour", -1))
	_check(int(_pal.call("current_hour")) == clock_hour, "no override -> clock hour")


func _test_tints() -> void:
	var morning: Color = _pal.get("MORNING_TINT")
	var evening: Color = _pal.get("EVENING_TINT")
	var warm: Color = _pal.get("WARM_NIGHT_TINT")
	_pal.call("set_night_mode", 0)
	_pal.set("warm_night", true)
	_pal.set("hour_override", 8)
	_check(_tint() == morning, "morning tint at 08:00")
	_check(morning.b > morning.r, "morning tint is cool")
	_pal.set("hour_override", 13)
	_check(_tint() == Color.WHITE, "noon tint is white")
	_pal.set("hour_override", 19)
	_check(_tint() == evening, "evening tint at 19:00")
	_check(evening.r > evening.b, "evening tint is warm")
	_pal.set("hour_override", 22)
	_check(_tint() == warm, "night theme -> warm night tint")
	_check(warm.b < warm.g and warm.g < warm.r, "warm night tint filters blue the most")
	_pal.set("warm_night", false)
	_check(_tint() == Color.WHITE, "warm_night off -> white at night")
	_pal.set("warm_night", true)
	_pal.call("set_night_mode", 2)
	_check(_tint() == evening, "night hours with night theme Off -> evening tint")
	_pal.set("hour_override", 13)
	_pal.call("set_night_mode", 1)
	_check(_tint() == warm, "night theme On at noon -> warm night tint")
	_pal.call("set_night_mode", 0)
	for c: Color in [morning, evening, warm]:
		_check(minf(c.r, minf(c.g, c.b)) >= 0.8 and c.a == 1.0, "tint %s stays subtle" % str(c))


func _tint() -> Color:
	return _pal.call("light_tint") as Color


func _test_signals_once() -> void:
	_pal.call("set_night_mode", 0)
	_pal.set("hour_override", 12)
	_theme_events.clear()
	_phase_events.clear()
	_pal.set("hour_override", 18)
	_check(_theme_events.is_empty(), "noon -> evening: no theme change")
	_check(_phase_events == [2], "noon -> evening: phase_changed once %s" % str(_phase_events))
	_theme_events.clear()
	_phase_events.clear()
	_pal.set("hour_override", 22)
	_check(_theme_events == [true], "evening -> night: theme_changed(true) once %s" % str(_theme_events))
	_check(_phase_events == [3], "evening -> night: phase_changed(NIGHT) once")
	_theme_events.clear()
	_phase_events.clear()
	_pal.set("hour_override", 23)
	_pal.call("_on_check_timer_timeout")
	_check(_theme_events.is_empty() and _phase_events.is_empty(), "no change -> no signal")
	_pal.call("set_night_mode", 2)
	_check(_theme_events == [false] and _phase_events.is_empty(), "turning the theme Off: one theme_changed only")
	_theme_events.clear()
	_pal.call("set_night_mode", 0)
	_pal.set("hour_override", 7)
	_check(_theme_events == [true, false], "Auto at night then morning: one flip each %s" % str(_theme_events))


func _layer() -> Node:
	return _pal.get_node_or_null("DaylightLayer")


func _test_layer() -> void:
	var layer: Node = _layer()
	_check(layer != null, "DaylightLayer exists under Palette")
	if layer == null:
		return
	_check(layer is CanvasLayer and int(layer.get("layer")) == 90, "layer 90 (below Router fade 100)")
	_check(layer.process_mode == Node.PROCESS_MODE_ALWAYS, "layer processes always")
	_check(_pal.get("daylight") == layer, "Palette.daylight points at the layer")
	var rect: ColorRect = layer.get("tint_rect") as ColorRect
	_check(rect != null, "tint_rect exists")
	if rect == null:
		return
	_check(rect.mouse_filter == Control.MOUSE_FILTER_IGNORE, "tint rect ignores the mouse")
	var mat: CanvasItemMaterial = rect.material as CanvasItemMaterial
	_check(mat != null and mat.blend_mode == CanvasItemMaterial.BLEND_MODE_MUL, "tint rect uses MUL blend")
	_check(rect.anchor_right == 1.0 and rect.anchor_bottom == 1.0, "tint rect is full rect")


func _test_tint_tween() -> void:
	var layer: Node = _layer()
	if layer == null:
		return
	var rect: ColorRect = layer.get("tint_rect") as ColorRect
	_pal.call("set_night_mode", 0)
	_pal.set("hour_override", 13)
	layer.call("snap")
	_check(rect.color == Color.WHITE, "snap reaches the noon tint")
	_pal.set("hour_override", 19)
	var evening: Color = _pal.get("EVENING_TINT")
	_check(layer.call("target_tint") == evening, "phase change targets the evening tint")
	_check(bool(layer.call("is_tinting")), "tint tweens (no reduce_motion)")
	var waited: float = 0.0
	while waited < 4.0 and bool(layer.call("is_tinting")):
		await create_timer(0.25).timeout
		waited += 0.25
	_check(rect.color.is_equal_approx(evening), "tween reaches the evening tint %s" % str(rect.color))
	_check(waited >= 2.5, "tween takes about 3 s (%.2f)" % waited)

	_set_setting("reduce_motion", true)
	_pal.set("hour_override", 22)
	_check(rect.color == (_pal.get("WARM_NIGHT_TINT") as Color), "reduce_motion: tint changes at once")
	_check(not bool(layer.call("is_tinting")), "reduce_motion: no tween")
	_set_setting("reduce_motion", false)
	_pal.set("warm_night", false)
	layer.call("snap")
	_check(rect.color == Color.WHITE, "warm_night off -> layer white at night")
	_pal.set("warm_night", true)
	layer.call("snap")


func _test_capture_headless() -> void:
	var layer: Node = _layer()
	if layer == null:
		return
	layer.call("capture_before_flip")
	_check(not bool(layer.call("is_fading")), "capture_before_flip is a quiet no-op headless")
	_pal.set("hour_override", 9)
	_pal.set("hour_override", 22)
	_check(not bool(layer.call("is_fading")), "theme flips headless leave no snapshot")
	var script: GDScript = load("res://scripts/ui/daylight_layer.gd") as GDScript
	var loose: Node = script.new()
	loose.call("capture_before_flip")
	loose.call("fade_to", Color(0.5, 0.5, 0.5))
	_check((loose.get("tint_rect") as ColorRect).color == Color(0.5, 0.5, 0.5), "outside the tree fade_to snaps")
	_check(not bool(loose.call("is_fading")), "capture outside the tree is safe")
	loose.free()


## WCAG contrast of the main text on the background, untinted vs tinted: must stay clearly readable.
func _test_contrast() -> void:
	var day: Dictionary = _pal.get("DAY")
	var night: Dictionary = _pal.get("NIGHT")
	var pairs: Array = [
		[day["text"], day["bg"], _pal.get("MORNING_TINT"), "morning"],
		[day["text"], day["bg"], _pal.get("EVENING_TINT"), "evening"],
		[night["text"], night["bg"], _pal.get("WARM_NIGHT_TINT"), "night"],
		[night["text"], night["grid"], _pal.get("WARM_NIGHT_TINT"), "night grid"],
	]
	for pair: Array in pairs:
		var base: float = _contrast(pair[0], pair[1])
		var tinted: float = _contrast((pair[0] as Color) * (pair[2] as Color), (pair[1] as Color) * (pair[2] as Color))
		_check(tinted >= 7.0, "%s text contrast stays >= 7 (%.1f)" % [pair[3], tinted])
		_check(tinted >= base * 0.85, "%s contrast within 15%% of untinted (%.1f -> %.1f)" % [pair[3], base, tinted])
	# Badge-style dark text on every blanket colour (day + night variants) stays readable under the tint.
	_pal.call("set_night_mode", 2)
	for i: int in 6:
		var b: Color = _pal.call("blanket_color", i)
		var t: Color = _pal.get("EVENING_TINT")
		_check(_contrast(day["text"] * t, b * t) >= 4.5, "evening: text on blanket %d >= 4.5" % i)
	_pal.call("set_night_mode", 1)
	for i: int in 6:
		var b: Color = _pal.call("blanket_color", i)
		var t: Color = _pal.get("WARM_NIGHT_TINT")
		_check(_contrast(day["text"] * t, b * t) >= 4.5, "night: text on blanket %d >= 4.5" % i)
	_pal.call("set_night_mode", 0)


func _lum(c: Color) -> float:
	var lin: Color = c.srgb_to_linear()
	return 0.2126 * lin.r + 0.7152 * lin.g + 0.0722 * lin.b


func _contrast(a: Color, b: Color) -> float:
	var la: float = _lum(a)
	var lb: float = _lum(b)
	return (maxf(la, lb) + 0.05) / (minf(la, lb) + 0.05)


func _check(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		print("FAIL: ", msg)
