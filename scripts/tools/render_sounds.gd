extends SceneTree
## Day 11 CLI tool: renders every sound the Audio autoload uses to user://sounds/<name>.wav
## via AudioStreamWAV.save_to_wav and prints name, duration, and synthesis ms.
## Run: godot --headless --path . --script res://scripts/tools/render_sounds.gd

const SynthScript = preload("res://scripts/audio/synth.gd")
const OUT_DIR: String = "user://sounds"

var _rendered: int = 0
var _failed: int = 0
var _total_synth_usec: int = 0
var _total_audio_sec: float = 0.0


func _initialize() -> void:
	var abs_out: String = ProjectSettings.globalize_path(OUT_DIR)
	var mk_err: Error = DirAccess.make_dir_recursive_absolute(abs_out)
	if mk_err != OK and mk_err != ERR_ALREADY_EXISTS:
		print("FAIL | could not create output directory %s (err=%d)" % [abs_out, int(mk_err)])
		quit(1)
		return

	print("Rendering Day 11 procedural sounds to %s" % abs_out)
	print("name                     | duration | synth_ms | status")
	print("-------------------------+----------+----------+-------")

	# 1) Pentatonic plucks 0..9 (drag_tick pitch steps & melody notes)
	for step: int in range(10):
		var hz: float = SynthScript.pentatonic_hz(step)
		_render_one("pluck_%d" % step, func() -> AudioStreamWAV: return SynthScript.pluck(hz, 0.35, 0.35))

	# 2) UI tap plucks (Audio &"ui_tap" variants)
	_render_one("ui_tap_0", func() -> AudioStreamWAV: return SynthScript.pluck(SynthScript.pentatonic_hz(0) * 0.75, 0.08, 0.25))
	_render_one("ui_tap_1", func() -> AudioStreamWAV: return SynthScript.pluck(SynthScript.pentatonic_hz(1) * 0.75, 0.075, 0.22))
	_render_one("ui_tap_2", func() -> AudioStreamWAV: return SynthScript.pluck(SynthScript.pentatonic_hz(2) * 0.75, 0.085, 0.28))

	# 3) Bells (Audio &"area_correct", &"hint_glow", &"level_complete" chime)
	var chime_hz: float = SynthScript.pentatonic_hz(5)
	_render_one("bell_area_correct_0", func() -> AudioStreamWAV: return SynthScript.bell(chime_hz, 0.52))
	_render_one("bell_area_correct_1", func() -> AudioStreamWAV: return SynthScript.bell(chime_hz * 1.005, 0.56))
	_render_one("bell_area_correct_2", func() -> AudioStreamWAV: return SynthScript.bell(chime_hz * 0.995, 0.60))
	_render_one("bell_hint_glow_0", func() -> AudioStreamWAV: return SynthScript.bell(SynthScript.pentatonic_hz(3), 0.85))
	_render_one("bell_hint_glow_1", func() -> AudioStreamWAV: return SynthScript.bell(SynthScript.pentatonic_hz(4), 0.80))
	_render_one("bell_hint_glow_2", func() -> AudioStreamWAV: return SynthScript.bell(SynthScript.pentatonic_hz(5), 0.90))
	_render_one("bell_level_complete", func() -> AudioStreamWAV: return SynthScript.bell(chime_hz, 0.95))

	# 4) Fabric / "pof" / "fis" noise variants (Audio &"blanket_place" & &"blanket_remove")
	_render_one("noise_pof_0", func() -> AudioStreamWAV: return SynthScript.noise_burst(0.22, 620.0, 0.018, 0.16, 101))
	_render_one("noise_pof_1", func() -> AudioStreamWAV: return SynthScript.noise_burst(0.24, 560.0, 0.022, 0.18, 202))
	_render_one("noise_pof_2", func() -> AudioStreamWAV: return SynthScript.noise_burst(0.20, 680.0, 0.015, 0.15, 303))
	_render_one("noise_pof_3", func() -> AudioStreamWAV: return SynthScript.noise_burst(0.23, 600.0, 0.020, 0.17, 404))
	_render_one("noise_fis_0", func() -> AudioStreamWAV: return SynthScript.noise_burst(0.15, 1250.0, 0.012, 0.11, 505))
	_render_one("noise_fis_1", func() -> AudioStreamWAV: return SynthScript.noise_burst(0.17, 1150.0, 0.015, 0.12, 606))
	_render_one("noise_fis_2", func() -> AudioStreamWAV: return SynthScript.noise_burst(0.14, 1350.0, 0.010, 0.10, 707))
	_render_one("noise_fis_3", func() -> AudioStreamWAV: return SynthScript.noise_burst(0.16, 1200.0, 0.013, 0.115, 808))

	# 5) Mrr chirp variants (Audio &"invalid")
	_render_one("chirp_mrr_0", func() -> AudioStreamWAV: return SynthScript.chirp(320.0, 520.0, 0.24))
	_render_one("chirp_mrr_1", func() -> AudioStreamWAV: return SynthScript.chirp(340.0, 560.0, 0.22))
	_render_one("chirp_mrr_2", func() -> AudioStreamWAV: return SynthScript.chirp(305.0, 495.0, 0.26))

	# 6) Purr variants (Audio &"cat_sleep" & &"level_complete")
	_render_one("purr_cat_sleep", func() -> AudioStreamWAV: return SynthScript.purr(0.55))
	_render_one("purr_level_complete", func() -> AudioStreamWAV: return SynthScript.purr(1.20))

	# 7) Pad chord voices (Audio I-vi-IV-V in C major) + blended chord previews
	var pad_f3: AudioStreamWAV = _render_one("pad_f3", func() -> AudioStreamWAV: return SynthScript.pad(174.61, 3.8))
	var pad_g3: AudioStreamWAV = _render_one("pad_g3", func() -> AudioStreamWAV: return SynthScript.pad(196.00, 3.8))
	var pad_a3: AudioStreamWAV = _render_one("pad_a3", func() -> AudioStreamWAV: return SynthScript.pad(220.00, 3.8))
	var pad_c4: AudioStreamWAV = _render_one("pad_c4", func() -> AudioStreamWAV: return SynthScript.pad(261.63, 3.8))
	var pad_d4: AudioStreamWAV = _render_one("pad_d4", func() -> AudioStreamWAV: return SynthScript.pad(293.66, 3.8))
	var pad_e4: AudioStreamWAV = _render_one("pad_e4", func() -> AudioStreamWAV: return SynthScript.pad(329.63, 3.8))
	var pad_g4: AudioStreamWAV = _render_one("pad_g4", func() -> AudioStreamWAV: return SynthScript.pad(392.00, 3.8))

	_render_chord("pad_chord_I", pad_c4, pad_g4)
	_render_chord("pad_chord_vi", pad_a3, pad_e4)
	_render_chord("pad_chord_IV", pad_f3, pad_c4)
	_render_chord("pad_chord_V", pad_g3, pad_d4)

	# 8) Seamless ambience loops (Audio &"rain", &"fire", &"wind")
	_render_one("ambience_rain", func() -> AudioStreamWAV: return SynthScript.ambience(&"rain", 4.0))
	_render_one("ambience_fire", func() -> AudioStreamWAV: return SynthScript.ambience(&"fire", 4.0))
	_render_one("ambience_wind", func() -> AudioStreamWAV: return SynthScript.ambience(&"wind", 4.0))

	print("-------------------------+----------+----------+-------")
	print(
		"Rendered %d sounds (%d failed), %.2f s audio, total synthesis %.1f ms -> %s"
		% [_rendered, _failed, _total_audio_sec, float(_total_synth_usec) / 1000.0, abs_out]
	)
	quit(0 if _failed == 0 else 1)


func _render_one(sound_name: String, make_fn: Callable) -> AudioStreamWAV:
	var t0: int = Time.get_ticks_usec()
	var wav: AudioStreamWAV = make_fn.call() as AudioStreamWAV
	var elapsed_usec: int = Time.get_ticks_usec() - t0
	_total_synth_usec += elapsed_usec

	if wav == null:
		_failed += 1
		print("%-24s | %7.3fs | %6.2fms | FAIL (null stream)" % [sound_name, 0.0, float(elapsed_usec) / 1000.0])
		return null

	var dur_sec: float = wav.get_length()
	_total_audio_sec += dur_sec
	var file_path: String = OUT_DIR.path_join(sound_name + ".wav")
	var err: Error = wav.save_to_wav(file_path)
	if err == OK:
		_rendered += 1
		print("%-24s | %7.3fs | %6.2fms | OK" % [sound_name, dur_sec, float(elapsed_usec) / 1000.0])
	else:
		_failed += 1
		print("%-24s | %7.3fs | %6.2fms | FAIL (save err=%d)" % [sound_name, dur_sec, float(elapsed_usec) / 1000.0, int(err)])
	return wav


func _render_chord(sound_name: String, a: AudioStreamWAV, b: AudioStreamWAV) -> void:
	if a == null or b == null:
		_failed += 1
		print("%-24s | %7.3fs | %6.2fms | FAIL (missing voice)" % [sound_name, 0.0, 0.0])
		return
	var t0: int = Time.get_ticks_usec()
	var da: PackedByteArray = a.data
	var db: PackedByteArray = b.data
	var sample_count: int = mini(da.size(), db.size()) >> 1
	var out_bytes: PackedByteArray = PackedByteArray()
	out_bytes.resize(sample_count << 1)
	var j: int = 0
	for _i: int in range(sample_count):
		var s: int = (da.decode_s16(j) + db.decode_s16(j)) >> 1
		out_bytes.encode_s16(j, s)
		j += 2
	var wav: AudioStreamWAV = AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SynthScript.MIX_RATE
	wav.stereo = false
	wav.data = out_bytes
	var elapsed_usec: int = Time.get_ticks_usec() - t0
	var dur_sec: float = wav.get_length()
	var file_path: String = OUT_DIR.path_join(sound_name + ".wav")
	var err: Error = wav.save_to_wav(file_path)
	if err == OK:
		_rendered += 1
		print("%-24s | %7.3fs | %6.2fms | OK (chord mix)" % [sound_name, dur_sec, float(elapsed_usec) / 1000.0])
	else:
		_failed += 1
		print("%-24s | %7.3fs | %6.2fms | FAIL (save err=%d)" % [sound_name, dur_sec, float(elapsed_usec) / 1000.0, int(err)])
