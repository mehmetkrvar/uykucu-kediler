extends SceneTree
## Headless unit tests for Day 14 Kitchen audio (Synth mrr/clink/guitar, new SFX ids,
## per-room guitar music + spoon percussion, and Living Room piano preservation).
## Run: godot --headless --path . --script res://tests/test_kitchen_audio.gd

const SynthScript = preload("res://scripts/audio/synth.gd")
const AudioScript = preload("res://scripts/autoload/audio.gd")
const RoomThemeScript = preload("res://scripts/core/room_theme.gd")

const MIN_PEAK_LINEAR: float = 0.05
const EDGE_ENDPOINT_MAX_S16: int = 16

var _passed: int = 0
var _failed: int = 0
var _ran: bool = false


func _process(_delta: float) -> bool:
	if _ran:
		return false
	_ran = true
	_run_tests()
	return false


func _run_tests() -> void:
	_test_synth_streams()

	var audio: AudioScript = root.get_node_or_null("Audio") as AudioScript
	_check(audio != null and audio.is_inside_tree(), "Audio autoload is present at /root/Audio")
	if audio != null:
		_test_new_sfx_ids(audio)
		_test_kitchen_music(audio)
		_test_living_room_music(audio)
		audio.stop_music(0.0)
		_check(not audio.is_music_playing(), "Music stopped cleanly at end of test")

	print("Kitchen audio tests finished: %d passed, %d failed" % [_passed, _failed])
	quit(1 if _failed > 0 else 0)


func _test_synth_streams() -> void:
	var mrr_streams: Array[AudioStreamWAV] = []
	for variant: int in range(3):
		var s: AudioStreamWAV = SynthScript.mrr(variant)
		mrr_streams.append(s)
		_check_wav(s, 0.22, 0.40, "Synth.mrr(%d)" % variant)

	_check(
		mrr_streams[0].data != mrr_streams[1].data
		and mrr_streams[1].data != mrr_streams[2].data
		and mrr_streams[0].data != mrr_streams[2].data,
		"Synth.mrr(0..2) variants produce distinct waveforms"
	)

	var early_hz: float = _estimate_zcr_hz(mrr_streams[0], 0.15, 0.40)
	var late_hz: float = _estimate_zcr_hz(mrr_streams[0], 0.65, 0.90)
	_check(
		late_hz > early_hz and early_hz > 150.0,
		"Synth.mrr(0) rises in pitch toward the end (early=%.1f Hz, late=%.1f Hz)" % [early_hz, late_hz]
	)

	var clink_wav: AudioStreamWAV = SynthScript.clink(2400.0)
	_check_wav(clink_wav, 0.14, 0.22, "Synth.clink(2400.0)")

	var guitar_a: AudioStreamWAV = SynthScript.guitar(196.0, 1.0)
	var guitar_b: AudioStreamWAV = SynthScript.guitar(196.0, 1.0)
	_check_wav(guitar_a, 0.98, 1.02, "Synth.guitar(196.0, 1.0)")
	_check(
		guitar_a != null and guitar_b != null and guitar_a.data == guitar_b.data,
		"Synth.guitar(196.0, 1.0) is bit-exact deterministic"
	)


func _test_new_sfx_ids(audio: AudioScript) -> void:
	var new_ids: Array[StringName] = [&"mrr", &"obstacle_clink", &"obstacle_leaf"]
	for id: StringName in new_ids:
		_check(AudioScript.SFX_IDS.has(id), "Audio.SFX_IDS contains &'%s'" % String(id))
		audio.play_sfx(id)
		var count: int = audio.sfx_variant_count(id)
		_check(count > 0, "Audio.sfx_variant_count(&'%s') > 0 (got %d)" % [String(id), count])

	_check(audio.sfx_variant_count(&"mrr") >= 3, "mrr builds 3 variants")
	_check(audio.sfx_variant_count(&"obstacle_clink") >= 3, "obstacle_clink builds 3 variants")
	_check(audio.sfx_variant_count(&"obstacle_leaf") >= 2, "obstacle_leaf builds 2+ variants")

	var sfx_nodes: int = 0
	for child: Node in audio.get_children():
		if child is AudioStreamPlayer:
			var p: AudioStreamPlayer = child as AudioStreamPlayer
			if p.bus == &"SFX":
				sfx_nodes += 1
	_check(sfx_nodes <= 8, "SFX voice pool stays within 8 players (nodes=%d)" % sfx_nodes)


func _test_kitchen_music(audio: AudioScript) -> void:
	audio.stop_music(0.0)
	audio.start_music(1)
	_check(
		audio.is_music_playing()
		and audio.current_music_room() == 1
		and audio.current_instrument() == RoomThemeScript.INSTRUMENT_GUITAR,
		"Room 1 starts with instrument guitar"
	)

	var events: Array[Dictionary] = []
	for _i: int in range(64):
		events.append(audio.step_music_beat())

	var history: Array[Dictionary] = audio.get_music_history()
	_check(history.size() == 65, "Kitchen music history records beat 0 + 64 stepped beats (got %d)" % history.size())

	var all_guitar: bool = true
	var all_keys_ok: bool = true
	var chords_ok: bool = true
	var perc_beats_ok: bool = true
	var perc_count: int = 0
	var melody_count: int = 0

	for idx: int in range(history.size()):
		var ev: Dictionary = history[idx]
		if not _has_required_event_keys(ev):
			all_keys_ok = false
			continue
		var inst_raw: Variant = ev["instrument"]
		if not (inst_raw is StringName) or (inst_raw as StringName) != RoomThemeScript.INSTRUMENT_GUITAR:
			all_guitar = false
		var beat_in_bar: int = int(ev["beat_in_bar"])
		var chord_val: int = int(ev["chord"])
		if beat_in_bar == 0:
			if chord_val < 0:
				chords_ok = false
		elif chord_val != -1:
			chords_ok = false
		var perc_raw: Variant = ev["perc"]
		if not (perc_raw is bool):
			all_keys_ok = false
		elif bool(perc_raw):
			perc_count += 1
			if beat_in_bar != 0 and beat_in_bar != 2:
				perc_beats_ok = false
		if int(ev["melody"]) >= 0:
			melody_count += 1

	var step_events_guitar: bool = true
	for ev: Dictionary in events:
		var ev_inst: Variant = ev.get("instrument", null)
		if not (ev_inst is StringName) or (ev_inst as StringName) != RoomThemeScript.INSTRUMENT_GUITAR:
			step_events_guitar = false

	_check(all_keys_ok, "Kitchen events contain all existing keys plus instrument and bool perc")
	_check(all_guitar and step_events_guitar, "Every Kitchen beat event reports instrument guitar")
	_check(perc_count > 0, "Kitchen produces at least one spoon percussion event over 64 beats (count=%d)" % perc_count)
	_check(perc_beats_ok, "Spoon percussion triggers only on beat_in_bar 0 or 2")
	_check(chords_ok, "Kitchen chords still trigger on beat_in_bar 0 only")
	_check(melody_count > 0 and melody_count < history.size(), "Kitchen plays sparse melody notes (%d / %d)" % [melody_count, history.size()])

	# Determinism check for Room 1 (including percussion).
	audio.stop_music(0.0)
	audio.start_music(1)
	for _i: int in range(16):
		audio.step_music_beat()
	var repeat_hist: Array[Dictionary] = audio.get_music_history()
	var deterministic: bool = repeat_hist.size() == 17
	if deterministic:
		for i: int in range(repeat_hist.size()):
			var a: Dictionary = history[i]
			var b: Dictionary = repeat_hist[i]
			if int(a["beat"]) != int(b["beat"]) \
					or int(a["chord"]) != int(b["chord"]) \
					or int(a["harmony"]) != int(b["harmony"]) \
					or int(a["melody"]) != int(b["melody"]) \
					or (a["instrument"] as StringName) != (b["instrument"] as StringName) \
					or bool(a["perc"]) != bool(b["perc"]):
				deterministic = false
				break
	_check(deterministic, "Kitchen music sequence (melody, chords, percussion) is deterministic")

	if DisplayServer.get_name() == "headless":
		_check(not _any_player_active(audio), "Headless Kitchen music does not start AudioStreamPlayers")


func _test_living_room_music(audio: AudioScript) -> void:
	audio.stop_music(0.0)
	audio.start_music(0)
	_check(
		audio.is_music_playing()
		and audio.current_music_room() == 0
		and audio.current_instrument() == RoomThemeScript.INSTRUMENT_PIANO,
		"Room 0 starts with instrument piano"
	)

	for _i: int in range(64):
		audio.step_music_beat()

	var history: Array[Dictionary] = audio.get_music_history()
	_check(history.size() == 65, "Living Room history records beat 0 + 64 stepped beats (got %d)" % history.size())

	var all_piano: bool = true
	var any_perc: bool = false
	var chords_ok: bool = true
	var beats_ok: bool = true
	var melody_count: int = 0

	for i: int in range(history.size()):
		var ev: Dictionary = history[i]
		if not _has_required_event_keys(ev):
			beats_ok = false
			continue
		if int(ev["beat"]) != i or int(ev["bar"]) != (i >> 2) or int(ev["beat_in_bar"]) != (i & 3):
			beats_ok = false
		var inst_raw: Variant = ev["instrument"]
		if not (inst_raw is StringName) or (inst_raw as StringName) != RoomThemeScript.INSTRUMENT_PIANO:
			all_piano = false
		if bool(ev["perc"]):
			any_perc = true
		var beat_in_bar: int = int(ev["beat_in_bar"])
		var chord_val: int = int(ev["chord"])
		if beat_in_bar == 0:
			if chord_val < 0:
				chords_ok = false
		elif chord_val != -1:
			chords_ok = false
		if int(ev["melody"]) >= 0:
			melody_count += 1

	_check(all_piano, "Every Room 0 beat event reports instrument piano")
	_check(not any_perc, "Room 0 produces zero percussion events")
	_check(chords_ok, "Room 0 chords trigger on beat_in_bar 0 only")
	_check(beats_ok, "Room 0 beat/bar/beat_in_bar history indices remain sequential")
	_check(melody_count > 0 and melody_count < history.size(), "Room 0 plays sparse melody notes (%d / %d)" % [melody_count, history.size()])


func _has_required_event_keys(ev: Dictionary) -> bool:
	return ev.has("beat") \
		and ev.has("bar") \
		and ev.has("beat_in_bar") \
		and ev.has("chord") \
		and ev.has("harmony") \
		and ev.has("melody") \
		and ev.has("instrument") \
		and ev.has("perc")


func _any_player_active(audio: AudioScript) -> bool:
	for child: Node in audio.get_children():
		if child is AudioStreamPlayer:
			var p: AudioStreamPlayer = child as AudioStreamPlayer
			if p.playing:
				return true
	return false


func _check_wav(wav: AudioStreamWAV, min_dur: float, max_dur: float, label: String) -> void:
	if wav == null:
		_check(false, "%s: non-null AudioStreamWAV" % label)
		return

	var data: PackedByteArray = wav.data
	var fmt_ok: bool = (
		wav.format == AudioStreamWAV.FORMAT_16_BITS
		and wav.mix_rate == SynthScript.MIX_RATE
		and not wav.stereo
		and data.size() > 0
		and (data.size() % 2) == 0
	)
	var dur: float = wav.get_length()
	_check(
		fmt_ok and dur >= min_dur and dur <= max_dur,
		"%s: non-empty 16-bit mono %d Hz WAV, dur=%.3fs in [%.2f, %.2f]" % [label, wav.mix_rate, dur, min_dur, max_dur]
	)
	if not fmt_ok:
		return

	var sample_count: int = data.size() >> 1
	var max_abs: int = 0
	var out_of_range: bool = false
	var j: int = 0
	for _i: int in range(sample_count):
		var s: int = data.decode_s16(j)
		if s < -32767 or s > 32767:
			out_of_range = true
		var a: int = absi(s)
		if a > max_abs:
			max_abs = a
		j += 2

	var peak_lin: float = float(max_abs) / 32767.0
	_check(
		not out_of_range and peak_lin > MIN_PEAK_LINEAR and peak_lin <= 1.0,
		"%s: valid amplitude (peak=%.3f, max_s16=%d)" % [label, peak_lin, max_abs]
	)

	var first_s: int = data.decode_s16(0)
	var last_s: int = data.decode_s16((sample_count - 1) << 1)
	_check(
		absi(first_s) <= EDGE_ENDPOINT_MAX_S16 and absi(last_s) <= EDGE_ENDPOINT_MAX_S16,
		"%s: click-free endpoints (first=%d, last=%d)" % [label, first_s, last_s]
	)


func _estimate_zcr_hz(wav: AudioStreamWAV, start_frac: float, end_frac: float) -> float:
	if wav == null or wav.data.size() < 8:
		return 0.0
	var data: PackedByteArray = wav.data
	var sample_count: int = data.size() >> 1
	var i0: int = clampi(roundi(float(sample_count) * start_frac), 1, sample_count - 2)
	var i1: int = clampi(roundi(float(sample_count) * end_frac), i0 + 1, sample_count - 1)
	var crossings: int = 0
	var prev: int = data.decode_s16((i0 - 1) << 1)
	for i: int in range(i0, i1):
		var cur: int = data.decode_s16(i << 1)
		if prev <= 0 and cur > 0:
			crossings += 1
		prev = cur
	var span_sec: float = float(i1 - i0) / float(wav.mix_rate)
	if span_sec <= 0.0:
		return 0.0
	return float(crossings) / span_sec


func _check(condition: bool, label: String) -> void:
	if condition:
		_passed += 1
		print("PASS: %s" % label)
	else:
		_failed += 1
		print("FAIL: %s" % label)
