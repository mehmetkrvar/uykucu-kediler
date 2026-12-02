extends SceneTree

## Day 19 night ambience tests (headless):
## CatView night look (sleepier blink, drooping lids, relaxed tail) and night yawn scheduling
## (night only, seeded per cat, never under reduce_motion); NightSky star field (25-40 deterministic
## stars, day = invisible and not processing, 1 s fades on theme flips, reduce_motion static);
## Audio soft mode (Music / SFX / Ambient about 6 dB quieter with a smooth ramp, back again).
## Uses a temp SaveManager (never the player's save). Restores Palette night mode at the end.
## Run: godot --headless --path . --script res://tests/test_night_ambience.gd

const TEST_SAVE_PATH: String = "user://test_night_ambience_save.json"

# Loaded at run time (these scripts look up autoloads by node path).
var CatViewScript: GDScript = null
var CatDataScript: GDScript = null
var NightSkyScript: GDScript = null
var SaveManagerScript: GDScript = null

var _passed: int = 0
var _failed: int = 0
var _sm: Node = null
var _palette: Node = null
var _audio: Node = null
var _host: Control = null
var _orig_night_mode: int = 0
var _orig_hour_override: Variant = null


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	# Let the project autoloads finish entering root (and any deferred setup) first.
	await process_frame
	await process_frame

	CatViewScript = load("res://scripts/board/cat_view.gd") as GDScript
	CatDataScript = load("res://scripts/core/cat_data.gd") as GDScript
	NightSkyScript = load("res://scripts/board/night_sky.gd") as GDScript
	SaveManagerScript = load("res://scripts/autoload/save_manager.gd") as GDScript

	_palette = root.get_node_or_null("Palette")
	_audio = root.get_node_or_null("Audio")
	_check(_palette != null, "Palette autoload present")
	_check(_audio != null, "Audio autoload present")
	if _palette == null:
		_finish()
		return
	_orig_night_mode = int(_palette.get("night_mode"))
	if "hour_override" in _palette:
		_orig_hour_override = _palette.get("hour_override")

	_install_temp_save_manager()
	_palette.call("set_night_mode", 2) # OFF: start in the day theme

	_host = Control.new()
	_host.name = "NightAmbienceHost"
	root.add_child(_host)
	_host.size = Vector2(720.0, 1280.0)

	await _test_cat_day_look()
	await _test_cat_night_look()
	await _test_cat_night_yawn()
	await _test_cat_yawn_states_and_reduce_motion()
	await _test_night_sky_stars()
	await _test_night_sky_day_and_fades()
	await _test_night_sky_reduce_motion()
	await _test_audio_soft_mode()

	_finish()


# ---------------------------------------------------------------------------
# CatView
# ---------------------------------------------------------------------------

func _test_cat_day_look() -> void:
	_set_night(false)
	var cv: Control = _make_cat(Vector2i(0, 0), 4)
	await process_frame

	var yawn_timer: Timer = cv.get("_yawn_timer") as Timer
	_check(yawn_timer != null and yawn_timer.is_stopped(), "Day: no night yawn timer running")
	_check(not bool(cv.call("is_night_yawn_scheduled")), "Day: is_night_yawn_scheduled() is false")
	_check(not bool(cv.call("_night_rest_droop", 0.0, 0.0)), "Day: resting eyes are fully open (no droop)")
	_check(is_zero_approx(float(cv.call("_night_tail_relax", false, 0.0, 0.0))), "Day: tail keeps its day pose")

	cv.call("_schedule_next_blink", false)
	var blink_timer: Timer = cv.get("_blink_timer") as Timer
	_check(
		blink_timer.wait_time >= 3.0 - 0.001 and blink_timer.wait_time <= 6.0 + 0.001,
		"Day: blink rhythm stays 3-6 s (%.2f s)" % blink_timer.wait_time
	)
	cv.set("_is_blinking", false)
	cv.call("_on_blink_timeout")
	_check(bool(cv.get("_is_blinking")), "Day: blink starts")
	_check(is_equal_approx(blink_timer.wait_time, 0.14), "Day: blink lasts 0.14 s (%.2f s)" % blink_timer.wait_time)
	cv.queue_redraw()
	await process_frame
	_check(not cv.is_processing(), "Day: waiting cat does not process while idle")

	await _free_node(cv)


func _test_cat_night_look() -> void:
	_set_night(false)
	var cv: Control = _make_cat(Vector2i(1, 0), 3)
	await process_frame

	_set_night(true)
	_check(bool(_palette.call("is_night")), "Palette night mode ON is night")
	_check(bool(cv.call("_night_rest_droop", 0.0, 0.0)), "Night: waiting cat rests with drooping lids")
	_check(not bool(cv.call("_night_rest_droop", 0.6, 0.0)), "Night: look_up opens the eyes wide again")
	var relax: float = float(cv.call("_night_tail_relax", false, 0.0, 0.0))
	_check(relax > 0.1 and relax < 0.6, "Night: tail relaxes partway toward the curl (%.2f)" % relax)
	_check(is_zero_approx(float(cv.call("_night_tail_relax", true, 0.0, 0.0))), "Night: restless tail unchanged")

	cv.call("_schedule_next_blink", false)
	var blink_timer: Timer = cv.get("_blink_timer") as Timer
	_check(
		blink_timer.wait_time >= 5.0 - 0.001 and blink_timer.wait_time <= 9.0 + 0.001,
		"Night: slower blink rhythm 5-9 s (%.2f s)" % blink_timer.wait_time
	)
	cv.set("_is_blinking", false)
	cv.call("_on_blink_timeout")
	_check(bool(cv.get("_is_blinking")), "Night: blink starts")
	_check(
		is_equal_approx(blink_timer.wait_time, 0.55),
		"Night: longer half-closed blink 0.55 s (%.2f s)" % blink_timer.wait_time
	)
	# Exercise every night draw path: blink, resting droop, restless, grumpy, sleeping.
	cv.queue_redraw()
	await process_frame
	cv.set("_is_blinking", false)
	cv.queue_redraw()
	await process_frame
	var grumpy: Control = _make_cat(Vector2i(3, 0), 2, "grumpy")
	var box: Control = _make_cat(Vector2i(4, 0), 6, "box")
	var long_cat: Control = _make_cat(Vector2i(5, 0), 5, "long")
	await process_frame
	_check(not bool(grumpy.call("_night_rest_droop", 0.0, 0.0)), "Night: grumpy cat keeps its open frown eyes")
	cv.call("set_state", 1) # RESTLESS
	await process_frame
	_check(not bool(cv.call("_night_rest_droop", 0.0, 0.0)), "Night: restless cat keeps open eyes")
	cv.call("set_state", 2) # SLEEPING
	await process_frame
	_check(not cv.is_processing() or bool(cv.call("is_curling")), "Night: sleeping cat processes only while curling")

	await _free_node(cv)
	await _free_node(grumpy)
	await _free_node(box)
	await _free_node(long_cat)
	_set_night(false)


func _test_cat_night_yawn() -> void:
	_set_night(false)
	var cv: Control = _make_cat(Vector2i(2, 0), 4)
	var twin_a: Control = _make_cat(Vector2i(2, 3), 5)
	await process_frame
	var yawn_timer: Timer = cv.get("_yawn_timer") as Timer
	_check(yawn_timer.is_stopped(), "Yawn timer idle in the day")

	_set_night(true)
	_check(not yawn_timer.is_stopped(), "Night flip schedules a yawn")
	_check(
		yawn_timer.wait_time >= 12.0 - 0.001 and yawn_timer.wait_time <= 25.0 + 0.001,
		"Night yawn comes every 12-25 s (%.2f s)" % yawn_timer.wait_time
	)
	_check(not cv.is_processing(), "Night: scheduled yawn does not keep the cat processing")

	# Seeded per cat: an identical cat gets the identical first wait; another cat its own.
	var first_wait: float = yawn_timer.wait_time
	var same: Control = _make_cat(Vector2i(2, 0), 4)
	await process_frame
	var same_timer: Timer = same.get("_yawn_timer") as Timer
	_check(
		not same_timer.is_stopped() and is_equal_approx(same_timer.wait_time, first_wait),
		"Yawn rng is seeded per cat (same cat -> same wait %.2f / %.2f)" % [same_timer.wait_time, first_wait]
	)
	var other_timer: Timer = twin_a.get("_yawn_timer") as Timer
	_check(
		not other_timer.is_stopped() and not is_equal_approx(other_timer.wait_time, first_wait),
		"A different cat gets its own yawn rhythm (%.2f vs %.2f)" % [other_timer.wait_time, first_wait]
	)

	# Fast-forward the real timer: the cat yawns, then the next yawn is scheduled.
	yawn_timer.start(0.05)
	await _wait_until(func() -> bool: return int(cv.get("_reaction")) == 2, 800)
	_check(int(cv.get("_reaction")) == 2, "Night yawn timer makes the waiting cat yawn")
	_check(
		not yawn_timer.is_stopped() and yawn_timer.wait_time >= 12.0 - 0.001 and yawn_timer.wait_time <= 25.0 + 0.001,
		"Next night yawn rescheduled in 12-25 s (%.2f s)" % yawn_timer.wait_time
	)
	await create_timer(0.5).timeout
	_check(int(cv.get("_reaction")) == 2, "Night yawn is slow (still yawning at 0.5 s)")
	await _wait_until(func() -> bool: return int(cv.get("_reaction")) == 0, 2000)
	_check(int(cv.get("_reaction")) == 0, "Night yawn finishes")
	_check(not cv.is_processing(), "Cat idles again after the yawn")

	_set_night(false)
	_check(yawn_timer.is_stopped(), "Day flip cancels night yawns")
	# Day: a timeout that sneaks through never yawns.
	cv.call("_on_night_yawn_timeout")
	_check(int(cv.get("_reaction")) == 0, "No night yawn in the day theme")
	# The existing yawn() reaction keeps working by day.
	cv.call("yawn")
	_check(int(cv.get("_reaction")) == 2, "Day: yawn() reaction unchanged")

	await _free_node(cv)
	await _free_node(same)
	await _free_node(twin_a)


func _test_cat_yawn_states_and_reduce_motion() -> void:
	_set_night(true)
	var cv: Control = _make_cat(Vector2i(0, 1), 4)
	await process_frame
	var yawn_timer: Timer = cv.get("_yawn_timer") as Timer
	_check(not yawn_timer.is_stopped(), "Night: cat added at night schedules a yawn")

	cv.call("set_state", 2) # SLEEPING
	_check(yawn_timer.is_stopped(), "Sleeping cats do not get night yawns")
	cv.call("_on_night_yawn_timeout")
	_check(int(cv.get("_reaction")) == 0, "Sleeping cat never yawns from the night timer")
	cv.call("set_state", 1) # RESTLESS
	_check(yawn_timer.is_stopped(), "Restless cats do not get night yawns")
	cv.call("set_state", 0) # WAITING
	_check(not yawn_timer.is_stopped(), "Waiting again at night re-schedules a yawn")

	_sm.call("set_value", "settings.reduce_motion", true)
	cv.call("set_state", 1)
	cv.call("set_state", 0)
	_check(yawn_timer.is_stopped(), "reduce_motion: no night yawn scheduled")
	cv.call("_on_night_yawn_timeout")
	_check(int(cv.get("_reaction")) == 0, "reduce_motion: no extra yawns")
	var rm_cat: Control = _make_cat(Vector2i(1, 1), 3)
	await process_frame
	_check(not bool(rm_cat.call("is_night_yawn_scheduled")), "reduce_motion: new night cat schedules no yawn")
	rm_cat.queue_redraw()
	await process_frame
	_check(not rm_cat.is_processing(), "reduce_motion: night cat does not process")
	_sm.call("set_value", "settings.reduce_motion", false)

	await _free_node(cv)
	await _free_node(rm_cat)
	_set_night(false)


# ---------------------------------------------------------------------------
# NightSky
# ---------------------------------------------------------------------------

func _test_night_sky_stars() -> void:
	_set_night(true)
	var sky: Control = _make_sky(1234)
	await process_frame

	_check(sky.mouse_filter == Control.MOUSE_FILTER_IGNORE, "NightSky ignores the mouse")
	_check(
		is_equal_approx(sky.anchor_right, 1.0) and is_equal_approx(sky.anchor_bottom, 1.0),
		"NightSky is full-rect"
	)
	var count: int = int(sky.call("star_count"))
	_check(count >= 25 and count <= 40, "NightSky has 25-40 stars (%d)" % count)

	var twin: Control = _make_sky(1234)
	await process_frame
	var pos_a: PackedVector2Array = sky.call("star_positions")
	var pos_b: PackedVector2Array = twin.call("star_positions")
	_check(pos_a == pos_b and pos_a.size() == count, "Same seed -> same star positions")
	var in_bounds: bool = true
	for p: Vector2 in pos_a:
		if p.x < 0.0 or p.x > 1.0 or p.y < 0.0 or p.y > 1.0:
			in_bounds = false
	_check(in_bounds, "Stars stay inside the sky rect")

	twin.set("seed", 98765)
	var pos_c: PackedVector2Array = twin.call("star_positions")
	_check(pos_c != pos_a, "Different seed -> different star field")
	var count_c: int = int(twin.call("star_count"))
	_check(count_c >= 25 and count_c <= 40, "Re-seeded sky still has 25-40 stars (%d)" % count_c)

	# Night: fully shown, twinkling softly within 0.35-0.9.
	_check(is_equal_approx(float(sky.call("sky_alpha")), 1.0), "Sky added at night is fully visible")
	_check(sky.is_processing(), "Night sky twinkles (processing)")
	var a_min: float = 1.0
	var a_max: float = 0.0
	var first: float = float(sky.call("star_alpha", 0))
	var changed: bool = false
	for _i: int in range(20):
		await process_frame
		for idx: int in range(count):
			var a: float = float(sky.call("star_alpha", idx))
			a_min = minf(a_min, a)
			a_max = maxf(a_max, a)
		if not is_equal_approx(float(sky.call("star_alpha", 0)), first):
			changed = true
	_check(a_min >= 0.35 - 0.001 and a_max <= 0.9 + 0.001, "Star alpha stays in 0.35-0.9 (%.2f..%.2f)" % [a_min, a_max])
	_check(changed, "Stars twinkle over time")

	await _free_node(sky)
	await _free_node(twin)
	_set_night(false)


func _test_night_sky_day_and_fades() -> void:
	_set_night(false)
	var sky: Control = _make_sky(77)
	await process_frame
	_check(is_zero_approx(float(sky.call("sky_alpha"))), "Day: sky alpha is 0")
	_check(not sky.is_processing(), "Day: sky does not process")
	await process_frame
	_check(not sky.is_processing(), "Day: sky stays idle")

	# Flip to night: 1 s fade in.
	_set_night(true)
	_check(bool(sky.call("is_fading")), "Night flip starts a fade in")
	_check(sky.is_processing(), "Sky processes while fading in")
	await create_timer(0.45).timeout
	var mid: float = float(sky.call("sky_alpha"))
	_check(mid > 0.1 and mid < 0.95, "Fade in is gradual (alpha %.2f at ~0.45 s)" % mid)
	await _wait_until(func() -> bool: return not bool(sky.call("is_fading")), 1500)
	_check(is_equal_approx(float(sky.call("sky_alpha")), 1.0), "Fade in reaches alpha 1 after ~1 s")
	_check(sky.is_processing(), "Night sky keeps twinkling after the fade")

	# Flip to day: 1 s fade out, then processing stops.
	_set_night(false)
	_check(bool(sky.call("is_fading")), "Day flip starts a fade out")
	await create_timer(0.45).timeout
	var mid_out: float = float(sky.call("sky_alpha"))
	_check(mid_out > 0.05 and mid_out < 0.9, "Fade out is gradual (alpha %.2f at ~0.45 s)" % mid_out)
	await _wait_until(func() -> bool: return not bool(sky.call("is_fading")), 1500)
	await process_frame
	_check(is_zero_approx(float(sky.call("sky_alpha"))), "Fade out reaches alpha 0")
	_check(not sky.is_processing(), "Day sky stops processing after the fade out")

	await _free_node(sky)


func _test_night_sky_reduce_motion() -> void:
	_set_night(false)
	_sm.call("set_value", "settings.reduce_motion", true)
	var sky: Control = _make_sky(5)
	await process_frame
	_set_night(true)
	_check(is_equal_approx(float(sky.call("sky_alpha")), 1.0), "reduce_motion: night sky appears at once")
	_check(not bool(sky.call("is_fading")), "reduce_motion: no fade tween")
	_check(not sky.is_processing(), "reduce_motion: static stars, no processing")
	_check(is_equal_approx(float(sky.call("star_alpha", 0)), 0.62), "reduce_motion: stars hold a static alpha")
	sky.queue_redraw()
	await process_frame
	_set_night(false)
	_check(is_zero_approx(float(sky.call("sky_alpha"))), "reduce_motion: day hides the sky at once")
	_check(not sky.is_processing(), "reduce_motion: day sky idle")
	_sm.call("set_value", "settings.reduce_motion", false)
	await _free_node(sky)


# ---------------------------------------------------------------------------
# Audio soft mode
# ---------------------------------------------------------------------------

func _test_audio_soft_mode() -> void:
	if _audio == null:
		return
	_set_night(false)
	_sm.call("set_value", "settings.music", 1.0)
	_sm.call("set_value", "settings.sfx", 1.0)
	_sm.call("set_value", "settings.ambient", 1.0)
	_audio.call("apply_settings")
	var buses: Array[StringName] = [&"Music", &"SFX", &"Ambient"]

	_check(not bool(_audio.call("is_soft_mode")), "Soft mode starts off")
	_check(_all_buses_near(buses, 0.0), "Soft mode off: buses at 0 dB")

	_audio.call("set_soft_mode", true)
	_check(bool(_audio.call("is_soft_mode")), "set_soft_mode(true) -> is_soft_mode()")
	await create_timer(0.45).timeout
	var mid: float = _bus_db(&"Music")
	_check(mid < -0.5 and mid > -5.5, "Soft mode ramps smoothly (Music %.2f dB at ~0.45 s)" % mid)
	await create_timer(0.8).timeout
	_check(_all_buses_near(buses, -6.0), "Soft mode: Music, SFX and Ambient about 6 dB quieter")

	# Night SFX offset stacks with soft mode; settings re-apply keeps the soft offset.
	_set_night(true)
	_audio.call("apply_settings")
	_check(absf(_bus_db(&"SFX") - (-9.0)) < 0.1, "Soft mode + night: SFX at -9 dB (%.2f)" % _bus_db(&"SFX"))
	_check(absf(_bus_db(&"Music") - (-6.0)) < 0.1, "Soft mode + night: Music stays at -6 dB")
	_set_night(false)
	_audio.call("apply_settings")

	# A muted bus stays muted in soft mode.
	_sm.call("set_value", "settings.ambient", 0.0)
	_audio.call("apply_settings")
	_check(AudioServer.is_bus_mute(AudioServer.get_bus_index(&"Ambient")), "Soft mode keeps a muted bus muted")
	_sm.call("set_value", "settings.ambient", 1.0)
	_audio.call("apply_settings")

	_audio.call("set_soft_mode", false)
	_check(not bool(_audio.call("is_soft_mode")), "set_soft_mode(false) -> not is_soft_mode()")
	await create_timer(0.45).timeout
	var back_mid: float = _bus_db(&"Music")
	_check(back_mid < -0.5 and back_mid > -5.5, "Soft mode off ramps back smoothly (%.2f dB)" % back_mid)
	await create_timer(0.8).timeout
	_check(_all_buses_near(buses, 0.0), "Soft mode off: buses back at 0 dB")

	# Repeated calls are harmless.
	_audio.call("set_soft_mode", false)
	_check(_all_buses_near(buses, 0.0) and not bool(_audio.call("is_soft_mode")), "set_soft_mode(false) twice is safe")


func _bus_db(bus_name: StringName) -> float:
	return AudioServer.get_bus_volume_db(AudioServer.get_bus_index(bus_name))


func _all_buses_near(buses: Array[StringName], target_db: float) -> bool:
	for b: StringName in buses:
		var idx: int = AudioServer.get_bus_index(b)
		if idx == -1 or AudioServer.is_bus_mute(idx):
			return false
		if absf(AudioServer.get_bus_volume_db(idx) - target_db) > 0.1:
			print("  bus %s at %.2f dB, expected %.2f" % [String(b), AudioServer.get_bus_volume_db(idx), target_db])
			return false
	return true


# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------

func _install_temp_save_manager() -> void:
	_delete_test_files()
	_remove_existing_node("GameState")
	_remove_existing_node("SaveManager")
	_sm = SaveManagerScript.new() as Node
	_sm.name = "SaveManager"
	_sm.set("save_path", TEST_SAVE_PATH)
	_sm.set("persist", false)
	root.add_child(_sm)
	_sm.call("set_value", "settings.reduce_motion", false)
	_check(str(_sm.get("save_path")) == TEST_SAVE_PATH, "Temp SaveManager on a test save path")


func _set_night(on: bool) -> void:
	_palette.call("set_night_mode", 1 if on else 2)


func _make_cat(pos: Vector2i, number: int, kind_name: String = "normal") -> Control:
	var data: Object = CatDataScript.call("from_dict", {
		"x": pos.x,
		"y": pos.y,
		"n": number,
		"kind": kind_name,
	})
	var cv: Control = CatViewScript.new() as Control
	cv.size = Vector2(80.0, 80.0)
	cv.call("setup", data)
	_host.add_child(cv)
	return cv


func _make_sky(sky_seed: int) -> Control:
	var sky: Control = NightSkyScript.new() as Control
	sky.set("seed", sky_seed)
	_host.add_child(sky)
	return sky


func _free_node(n: Node) -> void:
	if n != null and is_instance_valid(n):
		if n.get_parent() != null:
			n.get_parent().remove_child(n)
		n.free()
	await process_frame


func _wait_until(cond: Callable, timeout_ms: int) -> void:
	var t0: int = Time.get_ticks_msec()
	while not bool(cond.call()) and Time.get_ticks_msec() - t0 < timeout_ms:
		await process_frame


func _remove_existing_node(node_name: String) -> void:
	var existing: Node = root.get_node_or_null(node_name)
	if existing != null:
		root.remove_child(existing)
		existing.free()


func _delete_test_files() -> void:
	for suffix: String in ["", ".tmp", ".bak"]:
		if FileAccess.file_exists(TEST_SAVE_PATH + suffix):
			DirAccess.remove_absolute(TEST_SAVE_PATH + suffix)


func _check(condition: bool, label: String) -> void:
	if condition:
		_passed += 1
		print("PASS: %s" % label)
	else:
		_failed += 1
		print("FAIL: %s" % label)


func _finish() -> void:
	if _audio != null and is_instance_valid(_audio):
		_audio.call("set_soft_mode", false)
		_audio.call("_set_soft_db", 0.0)
	if _palette != null and is_instance_valid(_palette):
		_palette.call("set_night_mode", _orig_night_mode)
		if _orig_hour_override != null:
			_palette.set("hour_override", _orig_hour_override)
	if _host != null and is_instance_valid(_host):
		_host.get_parent().remove_child(_host)
		_host.free()
		_host = null
	if _sm != null and is_instance_valid(_sm):
		_sm.get_parent().remove_child(_sm)
		_sm.free()
		_sm = null
	_delete_test_files()
	_check(not FileAccess.file_exists(TEST_SAVE_PATH), "Cleanup temp save file")
	print("Night ambience tests finished: %d passed, %d failed" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)
