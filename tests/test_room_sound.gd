extends SceneTree
## Headless tests for Day 16 room sound: Synth.voice for every instrument, ney / chime / knock,
## the birds / waves / harbour ambiences, per-room instruments and percussion in the Audio
## scheduler, ambience following the room, the unchanged piano sequence, and the background warm-up.
## Run: godot --headless --path . --script res://tests/test_room_sound.gd

const SynthScript = preload("res://scripts/audio/synth.gd")
const AudioScript = preload("res://scripts/autoload/audio.gd")
const RoomThemeScript = preload("res://scripts/core/room_theme.gd")

const MIN_PEAK_DB: float = -9.0
const MAX_PEAK_DB: float = -3.0
const EDGE_ENDPOINT_MAX_S16: int = 16
const LOOP_WRAP_MAX_DIFF: float = 0.08
# RMS(first difference) / RMS(signal) equals 2 sin(pi f / rate) for a sine: 1.0 ~ 3.6 kHz.
# Everything stays below it, so the energy lives under ~3.5 kHz (no harsh highs, no hiss).
const MAX_HF_RATIO: float = 1.0
const BEATS: int = 128

const INSTRUMENTS: Array[StringName] = [
	&"piano", &"guitar", &"cello", &"flute", &"music_box", &"ukulele", &"oud", &"koto",
]

# Room 0 (piano) from the Day 14 scheduler: melody step (-1 = rest) and harmony for beats 0..63.
const PIANO_ROOM0_MELODY: Array[int] = [
	2, -1, 1, 3, -1, -1, 2, -1, -1, -1, -1, 0, 0, 2, -1, -1, 3, 3, 2, -1, 4, 5, -1, -1, 4, 3, 2, 4, -1, -1, 4, -1,
	-1, 6, 5, -1, -1, -1, -1, 6, 5, -1, 3, -1, 2, -1, 3, -1, 4, 5, 6, 5, 7, 6, 4, 5, 5, 6, 7, 7, -1, -1, 7, -1,
]
const PIANO_ROOM0_HARMONY: Array[int] = [
	0, 0, 0, 0, 1, 1, 1, 1, 2, 2, 2, 2, 3, 3, 3, 3, 0, 0, 0, 0, 1, 1, 1, 1, 2, 2, 2, 2, 3, 3, 3, 3,
	0, 0, 0, 0, 1, 1, 1, 1, 2, 2, 2, 2, 3, 3, 3, 3, 0, 0, 0, 0, 1, 1, 1, 1, 2, 2, 2, 2, 3, 3, 3, 3,
]


## Audio with the non-headless code path (background warm-up, players started) for the warm-up test.
class WarmAudio extends "res://scripts/autoload/audio.gd":
	func _is_headless() -> bool:
		return false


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
	_test_voices()
	_test_one_shots()
	_test_ambiences()

	var audio: AudioScript = root.get_node_or_null("Audio") as AudioScript
	_check(audio != null and audio.is_inside_tree(), "Audio autoload is present at /root/Audio")
	if audio != null:
		_test_ids_and_kinds(audio)
		_test_room_music(audio)
		_test_ambience_follows_room(audio)
		_test_piano_sequence(audio)
		audio.stop_music(0.0)
		audio.start_ambience(&"")
		_check(not audio.is_music_playing() and not audio.is_ambience_playing(), "Music and ambience stopped at the end")
	_test_warm_up()

	print("Room sound tests finished: %d passed, %d failed" % [_passed, _failed])
	quit(1 if _failed > 0 else 0)


# ---------------------------------------------------------------------------
# Synth
# ---------------------------------------------------------------------------

func _test_voices() -> void:
	var pitches: Array[float] = [130.81, 261.63, 523.25, 783.99, 1567.98]
	var at_c4: Dictionary = {}
	for inst: StringName in INSTRUMENTS:
		for hz: float in pitches:
			var dur: float = 0.9 if hz < 1000.0 else 0.6
			_check_one_shot(SynthScript.voice(inst, hz, dur), dur, "voice(&'%s', %.0f)" % [String(inst), hz])
		var a: AudioStreamWAV = SynthScript.voice(inst, 261.63, 0.9)
		var b: AudioStreamWAV = SynthScript.voice(inst, 261.63, 0.9)
		_check(a != null and b != null and a.data == b.data, "voice(&'%s') is bit-exact deterministic" % String(inst))
		at_c4[inst] = a
	_check_one_shot(SynthScript.voice(&"cello", 174.61, 3.4), 3.4, "voice(&'cello') long bowed chord note")

	var distinct: bool = true
	for i: int in range(INSTRUMENTS.size()):
		for j: int in range(i + 1, INSTRUMENTS.size()):
			var wa: AudioStreamWAV = at_c4[INSTRUMENTS[i]] as AudioStreamWAV
			var wb: AudioStreamWAV = at_c4[INSTRUMENTS[j]] as AudioStreamWAV
			if wa.data == wb.data:
				distinct = false
	_check(distinct, "Every instrument has its own waveform")

	_check(
		SynthScript.voice(&"piano", 392.0, 0.55).data == SynthScript.pluck(392.0, 0.55, 0.35).data,
		"voice(&'piano') is the existing pluck path"
	)
	_check(
		SynthScript.voice(&"guitar", 392.0, 0.9).data == SynthScript.guitar(392.0, 0.9).data,
		"voice(&'guitar') is the existing guitar"
	)
	var unknown: AudioStreamWAV = SynthScript.voice(&"theremin", 392.0, 0.5)
	_check(
		unknown != null and unknown.data == SynthScript.pluck(392.0, 0.5).data,
		"Unknown instrument falls back to pluck"
	)


func _test_one_shots() -> void:
	for hz: float in [261.63, 392.0]:
		_check_one_shot(SynthScript.ney(hz, 2.6), 2.6, "ney(%.0f, 2.6)" % hz)
	_check_one_shot(SynthScript.ney(293.66), 1.6, "ney default duration")
	for hz: float in [783.99, 1046.5]:
		_check_one_shot(SynthScript.chime(hz), 0.62, "chime(%.0f)" % hz)
	var k0: AudioStreamWAV = SynthScript.knock(0)
	var k1: AudioStreamWAV = SynthScript.knock(1)
	_check_one_shot(k0, 0.13, "knock(0)")
	_check_one_shot(k1, 0.145, "knock(1)")
	_check(k0.data != k1.data, "knock variants differ")
	_check(SynthScript.knock(2).data == k0.data, "knock variant wraps (2 == 0)")


func _test_ambiences() -> void:
	var loops: Dictionary = {&"birds": 10.0, &"waves": 8.0, &"harbour": 14.0}
	for kind: StringName in loops:
		var dur: float = float(loops[kind])
		var a: AudioStreamWAV = SynthScript.ambience(kind, dur)
		_check_loop(a, dur, "ambience(&'%s', %.0f)" % [String(kind), dur])
		var b: AudioStreamWAV = SynthScript.ambience(kind, dur)
		_check(a != null and b != null and a.data == b.data, "ambience(&'%s') is deterministic" % String(kind))
		_check_loop(SynthScript.ambience(kind), 4.0, "ambience(&'%s') default 4 s" % String(kind))
	var birds: AudioStreamWAV = SynthScript.ambience(&"birds", 4.0)
	var waves: AudioStreamWAV = SynthScript.ambience(&"waves", 4.0)
	var harbour: AudioStreamWAV = SynthScript.ambience(&"harbour", 4.0)
	var wind: AudioStreamWAV = SynthScript.ambience(&"wind", 4.0)
	_check(
		birds.data != waves.data and waves.data != harbour.data and harbour.data != wind.data and birds.data != wind.data,
		"birds, waves and harbour are their own sounds (not the wind fallback)"
	)


# ---------------------------------------------------------------------------
# Audio autoload
# ---------------------------------------------------------------------------

func _test_ids_and_kinds(audio: AudioScript) -> void:
	_check(AudioScript.SFX_IDS.has(&"obstacle_knock"), "SFX_IDS contains obstacle_knock")
	audio.play_sfx(&"obstacle_knock")
	_check(audio.sfx_variant_count(&"obstacle_knock") == 2, "obstacle_knock has 2 variants")
	var styles_ok: bool = true
	for room: int in range(RoomThemeScript.themed_room_count()):
		for style: StringName in RoomThemeScript.obstacle_styles(room):
			if not AudioScript.SFX_IDS.has(RoomThemeScript.obstacle_tap_sfx(style)):
				styles_ok = false
	_check(styles_ok, "Every obstacle style's tap sound is a known SFX id")
	_check(
		RoomThemeScript.obstacle_tap_sfx(RoomThemeScript.OBSTACLE_BOOKS) == &"obstacle_knock",
		"Books knock"
	)
	for kind: StringName in [&"rain", &"fire", &"wind", &"birds", &"waves", &"harbour"]:
		_check(AudioScript.AMBIENCE_KINDS.has(kind), "AMBIENCE_KINDS contains %s" % String(kind))


func _test_room_music(audio: AudioScript) -> void:
	for room: int in range(RoomThemeScript.themed_room_count()):
		var instrument: StringName = RoomThemeScript.instrument(room)
		var perc_kind: StringName = RoomThemeScript.percussion(room)
		audio.stop_music(0.0)
		audio.start_music(room, false)
		_check(
			audio.is_music_playing() and audio.current_instrument() == instrument,
			"Room %d plays instrument %s" % [room, String(instrument)]
		)
		for _i: int in range(BEATS - 1):
			audio.step_music_beat()
		var history: Array[Dictionary] = audio.get_music_history()
		_check(history.size() == BEATS, "Room %d history has %d beats (got %d)" % [room, BEATS, history.size()])

		var inst_ok: bool = true
		var chords_ok: bool = true
		var perc_beats_ok: bool = true
		var perc_kind_ok: bool = true
		var perc_count: int = 0
		var melody_count: int = 0
		for ev: Dictionary in history:
			if not (ev.get("instrument", null) is StringName) or (ev["instrument"] as StringName) != instrument:
				inst_ok = false
			var beat_in_bar: int = int(ev["beat_in_bar"])
			var chord_val: int = int(ev["chord"])
			if (beat_in_bar == 0) != (chord_val >= 0):
				chords_ok = false
			if int(ev["melody"]) >= 0:
				melody_count += 1
			if not (ev.get("perc", null) is bool):
				perc_kind_ok = false
				continue
			if bool(ev["perc"]):
				perc_count += 1
				if StringName(ev.get("perc_kind", &"")) != perc_kind:
					perc_kind_ok = false
				var allowed: bool = beat_in_bar == 0 if perc_kind == RoomThemeScript.PERCUSSION_NEY \
					else (beat_in_bar == 0 or beat_in_bar == 2)
				if not allowed:
					perc_beats_ok = false
		_check(inst_ok, "Room %d: every beat reports %s" % [room, String(instrument)])
		_check(chords_ok, "Room %d: chords on beat_in_bar 0 only" % room)
		_check(melody_count > 0 and melody_count < history.size(), "Room %d: sparse melody (%d / %d)" % [room, melody_count, history.size()])
		if perc_kind == RoomThemeScript.PERCUSSION_NONE:
			_check(perc_count == 0, "Room %d has no percussion (got %d)" % [room, perc_count])
		else:
			_check(perc_count > 0, "Room %d plays %s percussion (%d events)" % [room, String(perc_kind), perc_count])
			_check(perc_beats_ok, "Room %d: %s only on its beats" % [room, String(perc_kind)])
			_check(perc_kind_ok, "Room %d: perc events name %s" % [room, String(perc_kind)])
			_check(perc_count < history.size() / 4, "Room %d: %s stays occasional (%d)" % [room, String(perc_kind), perc_count])

		# Same room again -> identical sequence, percussion included.
		audio.stop_music(0.0)
		audio.start_music(room, false)
		for _i: int in range(BEATS - 1):
			audio.step_music_beat()
		var again: Array[Dictionary] = audio.get_music_history()
		var same: bool = again.size() == history.size()
		if same:
			for i: int in range(again.size()):
				if int(again[i]["melody"]) != int(history[i]["melody"]) \
						or int(again[i]["harmony"]) != int(history[i]["harmony"]) \
						or bool(again[i]["perc"]) != bool(history[i]["perc"]):
					same = false
					break
		_check(same, "Room %d sequence is deterministic" % room)
	audio.stop_music(0.0)

	# Night: same instrument, still deterministic and playing.
	audio.start_music(7, true)
	_check(audio.is_music_night() and audio.current_instrument() == RoomThemeScript.INSTRUMENT_OUD, "Room 7 at night keeps the oud")
	for _i: int in range(16):
		audio.step_music_beat()
	_check(audio.get_music_history().size() == 17, "Night music steps normally")
	audio.stop_music(0.0)


func _test_ambience_follows_room(audio: AudioScript) -> void:
	audio.start_ambience(&"")
	for room: int in range(RoomThemeScript.themed_room_count()):
		var expected: StringName = RoomThemeScript.ambience(room)
		audio.start_music(room, false)
		_check(
			audio.current_ambience() == expected and audio.is_ambience_playing() == (expected != &""),
			"start_music(%d) sets ambience '%s' (got '%s', playing=%s)"
			% [room, String(expected), String(audio.current_ambience()), str(audio.is_ambience_playing())]
		)
	# Same room again keeps the ambience; a room without one stops it.
	audio.start_music(6, false)
	audio.start_music(6, false)
	_check(audio.current_ambience() == &"waves" and audio.is_ambience_playing(), "Same room keeps its ambience")
	audio.start_music(0, false)
	_check(audio.current_ambience() == &"" and not audio.is_ambience_playing(), "Living Room stops the ambience")
	# Ambience follows the room even with music turned off.
	audio.set_music_enabled(false)
	audio.start_music(3, false)
	_check(audio.current_ambience() == &"birds" and audio.is_ambience_playing(), "Ambience starts while music is off")
	audio.set_music_enabled(true)
	audio.stop_music(0.0)
	for kind: StringName in [&"birds", &"waves", &"harbour"]:
		audio.start_ambience(kind)
		_check(audio.is_ambience_playing() and audio.current_ambience() == kind, "start_ambience(&'%s') plays" % String(kind))
	audio.start_ambience(&"")


func _test_piano_sequence(audio: AudioScript) -> void:
	audio.stop_music(0.0)
	audio.start_music(0, false)
	for _i: int in range(PIANO_ROOM0_MELODY.size() - 1):
		audio.step_music_beat()
	var history: Array[Dictionary] = audio.get_music_history()
	var same: bool = history.size() == PIANO_ROOM0_MELODY.size()
	if same:
		for i: int in range(history.size()):
			if int(history[i]["melody"]) != PIANO_ROOM0_MELODY[i] \
					or int(history[i]["harmony"]) != PIANO_ROOM0_HARMONY[i] \
					or bool(history[i]["perc"]):
				same = false
				break
	_check(same, "Piano room 0 sequence is unchanged from Day 14 (64 beats)")
	audio.stop_music(0.0)


func _test_warm_up() -> void:
	var warm: AudioScript = WarmAudio.new()
	warm.name = "WarmAudioForTest"
	root.add_child(warm)
	for room: int in [2, 7, 8]:
		warm.start_music(room, false)
		warm._finish_warm_tasks()
		var keys: Array[String] = []
		for job: Dictionary in warm._room_jobs(room):
			keys.append(String(job["key"]))
		var all_cached: bool = true
		for key: String in keys:
			if not warm._music_cache.has(key):
				all_cached = false
		_check(all_cached, "Warm-up renders every stream room %d needs (%d)" % [room, keys.size()])
		_check(warm._music_cache.size() == keys.size(), "Cache holds only room %d streams (%d / %d)" % [room, warm._music_cache.size(), keys.size()])
		var t0: int = Time.get_ticks_usec()
		for _i: int in range(16):
			warm.step_music_beat()
		var ms: float = float(Time.get_ticks_usec() - t0) / 1000.0
		_check(ms < 50.0, "Room %d: 16 warmed beats cost %.1f ms on the main thread" % [room, ms])
		warm.stop_music(0.0)
	warm.start_ambience(&"")
	root.remove_child(warm)
	warm.free()
	_check(true, "Warm-up Audio freed cleanly")


# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------

func _samples(wav: AudioStreamWAV) -> PackedFloat32Array:
	var out: PackedFloat32Array = PackedFloat32Array()
	var data: PackedByteArray = wav.data
	var count: int = data.size() >> 1
	out.resize(count)
	for i: int in range(count):
		out[i] = float(data.decode_s16(i << 1)) / 32767.0
	return out


func _format_ok(wav: AudioStreamWAV, expected_dur: float) -> bool:
	return wav != null \
		and wav.format == AudioStreamWAV.FORMAT_16_BITS \
		and wav.mix_rate == SynthScript.MIX_RATE \
		and not wav.stereo \
		and wav.data.size() > 0 \
		and absf(wav.get_length() - expected_dur) <= expected_dur * 0.01


func _peak_db(x: PackedFloat32Array) -> float:
	var peak: float = 0.0
	for v: float in x:
		peak = maxf(peak, absf(v))
	return linear_to_db(peak) if peak > 0.0 else -120.0


func _hf_ratio(x: PackedFloat32Array) -> float:
	var sig: float = 0.0
	var diff: float = 0.0
	for i: int in range(1, x.size()):
		sig += x[i] * x[i]
		var d: float = x[i] - x[i - 1]
		diff += d * d
	return sqrt(diff / sig) if sig > 0.0 else 0.0


func _check_one_shot(wav: AudioStreamWAV, expected_dur: float, label: String) -> void:
	if not _format_ok(wav, expected_dur):
		_check(false, "%s: 16-bit mono %d Hz, %.3f s" % [label, SynthScript.MIX_RATE, expected_dur])
		return
	var x: PackedFloat32Array = _samples(wav)
	var peak_db: float = _peak_db(x)
	var first_s: int = wav.data.decode_s16(0)
	var last_s: int = wav.data.decode_s16(wav.data.size() - 2)
	var hf: float = _hf_ratio(x)
	_check(
		wav.loop_mode == AudioStreamWAV.LOOP_DISABLED
		and peak_db >= MIN_PEAK_DB and peak_db <= MAX_PEAK_DB
		and absi(first_s) <= EDGE_ENDPOINT_MAX_S16 and absi(last_s) <= EDGE_ENDPOINT_MAX_S16
		and hf < MAX_HF_RATIO,
		"%s: valid soft one-shot (peak %.2f dB, ends %d/%d, hf %.2f)" % [label, peak_db, first_s, last_s, hf]
	)


func _check_loop(wav: AudioStreamWAV, expected_dur: float, label: String) -> void:
	if not _format_ok(wav, expected_dur):
		_check(false, "%s: 16-bit mono %d Hz, %.3f s" % [label, SynthScript.MIX_RATE, expected_dur])
		return
	var x: PackedFloat32Array = _samples(wav)
	var peak_db: float = _peak_db(x)
	var wrap: float = absf(x[x.size() - 1] - x[0])
	var hf: float = _hf_ratio(x)
	_check(
		wav.loop_mode == AudioStreamWAV.LOOP_FORWARD and wav.loop_begin == 0 and wav.loop_end == x.size()
		and peak_db >= MIN_PEAK_DB and peak_db <= MAX_PEAK_DB
		and wrap < LOOP_WRAP_MAX_DIFF and hf < MAX_HF_RATIO,
		"%s: seamless soft loop (peak %.2f dB, wrap %.4f, hf %.2f)" % [label, peak_db, wrap, hf]
	)


func _check(condition: bool, label: String) -> void:
	if condition:
		_passed += 1
		print("PASS: %s" % label)
	else:
		_failed += 1
		print("FAIL: %s" % label)
