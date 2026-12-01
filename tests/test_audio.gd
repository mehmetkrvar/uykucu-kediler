extends SceneTree

const AudioScript = preload("res://scripts/autoload/audio.gd")
const SaveManagerScript = preload("res://scripts/autoload/save_manager.gd")
const PaletteScript = preload("res://scripts/autoload/palette.gd")

const TEST_SAVE_PATH: String = "user://test_audio_save.json"

var _passed: int = 0
var _failed: int = 0
var _ran: bool = false
var _temp_sm: SaveManagerScript = null
var _palette: PaletteScript = null
var _orig_night_mode: PaletteScript.NightMode = PaletteScript.NightMode.AUTO


func _process(_delta: float) -> bool:
	if _ran:
		return false
	_ran = true
	_run_tests()
	return false


func _run_tests() -> void:
	var audio: AudioScript = root.get_node_or_null("Audio") as AudioScript
	_check(audio != null and audio.is_inside_tree(), "Audio autoload is present and ready at /root/Audio")
	if audio == null:
		_finish()
		return

	_palette = root.get_node_or_null("Palette") as PaletteScript
	if _palette != null:
		_orig_night_mode = _palette.night_mode

	_test_buses_exist()
	_setup_temp_save_manager()
	_test_apply_settings(audio)
	_test_sfx_playback_and_pool(audio)
	_test_music_scheduler(audio)
	_test_ambience(audio)
	_finish()


func _setup_temp_save_manager() -> void:
	_delete_test_files()
	var existing: Node = root.get_node_or_null("SaveManager")
	if existing != null:
		root.remove_child(existing)
		existing.free()

	_temp_sm = SaveManagerScript.new()
	_temp_sm.name = "SaveManager"
	_temp_sm.save_path = TEST_SAVE_PATH
	root.add_child(_temp_sm)
	_check(_temp_sm.is_inside_tree() and _temp_sm.save_path == TEST_SAVE_PATH, "Temp SaveManager installed on test save path")


func _test_buses_exist() -> void:
	var expected_buses: Array[StringName] = [&"Music", &"SFX", &"Ambient"]
	for bus_name: StringName in expected_buses:
		var idx: int = AudioServer.get_bus_index(bus_name)
		_check(idx != -1, "Bus '%s' exists after Audio is ready" % String(bus_name))
		if idx != -1:
			_check(AudioServer.get_bus_send(idx) == &"Master", "Bus '%s' sends to Master" % String(bus_name))


func _test_apply_settings(audio: AudioScript) -> void:
	if _temp_sm == null:
		_check(false, "Temp SaveManager available for apply_settings tests")
		return

	if _palette != null:
		_palette.set_night_mode(PaletteScript.NightMode.OFF)

	# Missing settings keys must never crash and fall back to unmuted defaults.
	_temp_sm.set_value("settings", {})
	audio.apply_settings()
	var music_idx: int = AudioServer.get_bus_index(&"Music")
	var sfx_idx: int = AudioServer.get_bus_index(&"SFX")
	var ambient_idx: int = AudioServer.get_bus_index(&"Ambient")
	_check(
		not AudioServer.is_bus_mute(music_idx)
		and not AudioServer.is_bus_mute(sfx_idx)
		and not AudioServer.is_bus_mute(ambient_idx),
		"apply_settings handles missing settings keys without crashing"
	)

	var bus_specs: Array[Dictionary] = [
		{"key": "music", "bus": &"Music"},
		{"key": "sfx", "bus": &"SFX"},
		{"key": "ambient", "bus": &"Ambient"},
	]

	# 0.0 -> mute for each bus.
	for spec: Dictionary in bus_specs:
		_temp_sm.set_value("settings." + str(spec["key"]), 0.0)
	audio.apply_settings()
	for spec: Dictionary in bus_specs:
		var bname: StringName = spec["bus"] as StringName
		var idx: int = AudioServer.get_bus_index(bname)
		_check(AudioServer.is_bus_mute(idx), "apply_settings maps 0.0 -> mute for %s bus" % String(bname))

	# 1.0 -> 0 dB (unmuted) for each bus during daytime.
	for spec: Dictionary in bus_specs:
		_temp_sm.set_value("settings." + str(spec["key"]), 1.0)
	audio.apply_settings()
	for spec: Dictionary in bus_specs:
		var bname: StringName = spec["bus"] as StringName
		var idx: int = AudioServer.get_bus_index(bname)
		var db: float = AudioServer.get_bus_volume_db(idx)
		_check(
			not AudioServer.is_bus_mute(idx) and absf(db - 0.0) < 0.05,
			"apply_settings maps 1.0 -> 0 dB for %s bus (got %.2f dB)" % [String(bname), db]
		)

	# 0.5 -> about -6 dB (unmuted) for each bus during daytime.
	for spec: Dictionary in bus_specs:
		_temp_sm.set_value("settings." + str(spec["key"]), 0.5)
	audio.apply_settings()
	for spec: Dictionary in bus_specs:
		var bname: StringName = spec["bus"] as StringName
		var idx: int = AudioServer.get_bus_index(bname)
		var db: float = AudioServer.get_bus_volume_db(idx)
		_check(
			not AudioServer.is_bus_mute(idx) and absf(db - (-6.0206)) < 0.15,
			"apply_settings maps 0.5 -> about -6 dB for %s bus (got %.2f dB)" % [String(bname), db]
		)

	# Night mode lowers SFX by 3 dB without altering Music or Ambient.
	if _palette != null:
		for spec: Dictionary in bus_specs:
			_temp_sm.set_value("settings." + str(spec["key"]), 1.0)
		_palette.set_night_mode(PaletteScript.NightMode.ON)
		audio.apply_settings()
		var sfx_night_db: float = AudioServer.get_bus_volume_db(sfx_idx)
		var music_night_db: float = AudioServer.get_bus_volume_db(music_idx)
		var ambient_night_db: float = AudioServer.get_bus_volume_db(ambient_idx)
		_check(
			not AudioServer.is_bus_mute(sfx_idx) and absf(sfx_night_db - (-3.0)) < 0.05,
			"Night mode lowers SFX bus by 3 dB (got %.2f dB)" % sfx_night_db
		)
		_check(
			absf(music_night_db - 0.0) < 0.05 and absf(ambient_night_db - 0.0) < 0.05,
			"Night mode keeps Music and Ambient bus volumes unchanged"
		)

		_temp_sm.set_value("settings.sfx", 0.0)
		audio.apply_settings()
		_check(AudioServer.is_bus_mute(sfx_idx), "SFX stays muted at 0.0 even in night mode")

		_temp_sm.set_value("settings.sfx", 1.0)
		_palette.set_night_mode(PaletteScript.NightMode.OFF)
		audio.apply_settings()


func _test_sfx_playback_and_pool(audio: AudioScript) -> void:
	var all_ids: Array[StringName] = [
		&"ui_tap",
		&"drag_tick",
		&"area_correct",
		&"blanket_place",
		&"blanket_remove",
		&"invalid",
		&"cat_sleep",
		&"level_complete",
		&"hint_glow",
	]

	var all_variants_ok: bool = true
	for id: StringName in all_ids:
		audio.play_sfx(id)
		var count: int = audio.sfx_variant_count(id)
		if count < 3:
			all_variants_ok = false
	_check(all_variants_ok, "Every SFX id plays lazily and caches 3+ Synth variants")

	# Exercise pentatonic drag_tick steps 0..9.
	for step: int in range(10):
		audio.play_sfx(&"drag_tick", step)
	_check(audio.sfx_variant_count(&"drag_tick") >= 3, "drag_tick plays across pentatonic steps 0..9 without error")

	# Unknown SFX id pushes a warning and does not crash.
	audio.play_sfx(&"unknown_sfx_id_for_test")
	_check(audio.sfx_variant_count(&"unknown_sfx_id_for_test") == 0, "Unknown SFX id warns safely without crashing or caching")

	# Spam SFX playback to confirm voice pool never exceeds 8.
	for i: int in range(32):
		var id: StringName = all_ids[i % all_ids.size()]
		audio.play_sfx(id, i % 10 if id == &"drag_tick" else -1)

	var sfx_node_count: int = 0
	var any_playing_headless: bool = false
	for child: Node in audio.get_children():
		if child is AudioStreamPlayer:
			var p: AudioStreamPlayer = child as AudioStreamPlayer
			if p.bus == &"SFX":
				sfx_node_count += 1
			if p.playing:
				any_playing_headless = true

	_check(
		audio.sfx_pool_size() > 0 and audio.sfx_pool_size() <= 8 and sfx_node_count <= 8,
		"SFX voice pool never exceeds 8 voices (pool=%d, nodes=%d)" % [audio.sfx_pool_size(), sfx_node_count]
	)
	if DisplayServer.get_name() == "headless":
		_check(not any_playing_headless, "Headless mode does not start AudioStreamPlayers")


func _test_music_scheduler(audio: AudioScript) -> void:
	var changed_count: Array[int] = [0]
	var on_changed: Callable = func() -> void: changed_count[0] += 1
	audio.music_changed.connect(on_changed)

	audio.stop_music(0.0)
	changed_count[0] = 0
	_check(not audio.is_music_playing(), "Music starts in stopped state")

	# First run for room 3.
	audio.start_music(3, false)
	_check(
		audio.is_music_playing() and audio.current_music_room() == 3 and not audio.is_music_night(),
		"start_music toggles music state to playing"
	)
	_check(changed_count[0] == 1, "start_music emits music_changed")

	for _i: int in range(15):
		audio.step_music_beat()
	var seq_first: Array[Dictionary] = audio.get_music_history()

	audio.stop_music(0.0)
	_check(not audio.is_music_playing(), "stop_music toggles music state to stopped")
	_check(changed_count[0] == 2, "stop_music emits music_changed")

	# Second run for the same room 3 must produce the identical note sequence.
	audio.start_music(3, false)
	for _i: int in range(15):
		audio.step_music_beat()
	var seq_second: Array[Dictionary] = audio.get_music_history()

	_check(seq_first.size() == 16 and seq_second.size() == 16, "Scheduler produces 16 scheduled beats")
	var identical: bool = seq_first.size() == seq_second.size()
	var melody_notes_count: int = 0
	var chord_cadence_ok: bool = true
	if identical:
		for i: int in range(seq_first.size()):
			var a: Dictionary = seq_first[i]
			var b: Dictionary = seq_second[i]
			if int(a.get("beat", -1)) != int(b.get("beat", -2)) \
					or int(a.get("chord", -9)) != int(b.get("chord", -8)) \
					or int(a.get("harmony", -9)) != int(b.get("harmony", -8)) \
					or int(a.get("melody", -9)) != int(b.get("melody", -8)):
				identical = false
			if int(a.get("melody", -1)) >= 0:
				melody_notes_count += 1
			var chord_val: int = int(a.get("chord", -1))
			if i % 4 == 0:
				if chord_val < 0:
					chord_cadence_ok = false
			elif chord_val != -1:
				chord_cadence_ok = false

	_check(identical, "Music scheduler produces the exact same note sequence for the same room twice")
	_check(chord_cadence_ok, "Music scheduler triggers pad chords every 4 beats")
	_check(melody_notes_count > 0 and melody_notes_count < 16, "Music scheduler plays sparse melody notes (%d / 16 beats)" % melody_notes_count)

	# Different room should yield a different sequence.
	audio.stop_music(0.0)
	audio.start_music(4, false)
	for _i: int in range(15):
		audio.step_music_beat()
	var seq_other: Array[Dictionary] = audio.get_music_history()
	var differs: bool = false
	for i: int in range(mini(seq_first.size(), seq_other.size())):
		if int(seq_first[i].get("melody", -1)) != int(seq_other[i].get("melody", -1)) \
				or int(seq_first[i].get("harmony", -1)) != int(seq_other[i].get("harmony", -1)):
			differs = true
			break
	_check(differs, "Different rooms produce distinct music sequences")

	# Night music is slower than day music.
	var day_beat_sec: float = audio.music_beat_seconds()
	audio.start_music(4, true)
	var night_beat_sec: float = audio.music_beat_seconds()
	_check(
		audio.is_music_night() and night_beat_sec > day_beat_sec,
		"Night music tempo is slower than day (night=%.3fs > day=%.3fs)" % [night_beat_sec, day_beat_sec]
	)

	# Default stop_music() toggles state immediately.
	audio.stop_music()
	_check(not audio.is_music_playing(), "stop_music with default fade toggles playing state to false")

	# set_music_enabled pauses/resumes active music cleanly.
	audio.start_music(0, false)
	audio.set_music_enabled(false)
	_check(not audio.is_music_enabled() and not audio.is_music_playing(), "set_music_enabled(false) stops playback")
	audio.set_music_enabled(true)
	_check(audio.is_music_enabled() and audio.is_music_playing(), "set_music_enabled(true) resumes active room music")

	audio.stop_music(0.0)
	if audio.music_changed.is_connected(on_changed):
		audio.music_changed.disconnect(on_changed)


func _test_ambience(audio: AudioScript) -> void:
	audio.start_ambience(&"")
	_check(not audio.is_ambience_playing() and audio.current_ambience() == &"", "Ambience starts stopped")

	var kinds: Array[StringName] = [&"rain", &"fire", &"wind"]
	for kind: StringName in kinds:
		audio.start_ambience(kind)
		_check(
			audio.is_ambience_playing() and audio.current_ambience() == kind,
			"start_ambience(&'%s') starts ambience loop state" % String(kind)
		)

	audio.start_ambience(&"")
	_check(not audio.is_ambience_playing() and audio.current_ambience() == &"", "start_ambience(&'') stops ambience")

	# Unknown ambience kind warns safely without crashing or starting playback.
	audio.start_ambience(&"unknown_ambience_for_test")
	_check(not audio.is_ambience_playing() and audio.current_ambience() == &"", "Unknown ambience kind warns safely without crashing")


func _delete_test_files() -> void:
	if FileAccess.file_exists(TEST_SAVE_PATH):
		DirAccess.remove_absolute(TEST_SAVE_PATH)
	if FileAccess.file_exists(TEST_SAVE_PATH + ".tmp"):
		DirAccess.remove_absolute(TEST_SAVE_PATH + ".tmp")
	if FileAccess.file_exists(TEST_SAVE_PATH + ".bak"):
		DirAccess.remove_absolute(TEST_SAVE_PATH + ".bak")


func _check(condition: bool, label: String) -> void:
	if condition:
		_passed += 1
		print("PASS: %s" % label)
	else:
		_failed += 1
		print("FAIL: %s" % label)


func _finish() -> void:
	if _palette != null:
		_palette.set_night_mode(_orig_night_mode)
	if _temp_sm != null and is_instance_valid(_temp_sm):
		_temp_sm.persist = false
	_delete_test_files()
	if FileAccess.file_exists(TEST_SAVE_PATH):
		_failed += 1
		print("FAIL: Cleanup test save file")
	else:
		_passed += 1
		print("PASS: Cleanup test save file")
	print("Audio tests finished: %d passed, %d failed" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)
