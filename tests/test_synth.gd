extends SceneTree
## Headless unit tests for Day 11 procedural sound synthesis (Synth).
## Run: godot --headless --path . --script res://tests/test_synth.gd

const SynthScript = preload("res://scripts/audio/synth.gd")

const EXPECTED_PENTATONIC_SEMIS: Array[int] = [0, 2, 4, 7, 9, 12, 14, 16, 19, 21]
const MIN_PEAK_DB: float = -9.0
const MAX_PEAK_DB: float = -3.0
const EDGE_SILENCE_MAX: float = 0.15
const EDGE_SILENCE_RMS: float = 0.06
const EDGE_ENDPOINT_MAX_S16: int = 16
const LOOP_WRAP_MAX_DIFF: float = 0.08
const SPEED_TARGET_MS: float = 400.0
const SPEED_FAIL_MS: float = 1500.0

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
	_check(SynthScript.MIX_RATE == 22050, "Synth.MIX_RATE is 22050 Hz")

	# 1) Pentatonic frequencies: C5 = 523.25 (+-0.01) and steps follow C D E G A
	var hz0: float = SynthScript.pentatonic_hz(0)
	_check(absf(hz0 - 523.25) <= 0.01, "pentatonic_hz(0) == 523.25 +-0.01 (got %.4f)" % hz0)

	var scale_ok: bool = true
	var prev_hz: float = 0.0
	for step: int in range(EXPECTED_PENTATONIC_SEMIS.size()):
		var hz: float = SynthScript.pentatonic_hz(step)
		var expected: float = hz0 * pow(2.0, float(EXPECTED_PENTATONIC_SEMIS[step]) / 12.0)
		if absf(hz - expected) > 0.02 or hz <= prev_hz:
			scale_ok = false
		prev_hz = hz
	_check(scale_ok, "pentatonic_hz(0..9) follows ascending C D E G A scale across two octaves")

	var hz_oct_up: float = SynthScript.pentatonic_hz(5)
	var hz_oct_down: float = SynthScript.pentatonic_hz(-5)
	var hz_a4: float = SynthScript.pentatonic_hz(-1)
	_check(
		absf(hz_oct_up - hz0 * 2.0) <= 0.02
		and absf(hz_oct_down - hz0 * 0.5) <= 0.02
		and absf(hz_a4 - 440.0) <= 0.05,
		"pentatonic_hz octave wrap (+5=%.2f, -5=%.2f, -1=%.2f)" % [hz_oct_up, hz_oct_down, hz_a4]
	)

	# 2) Individual synthesis functions: format, duration (+-1%), peak (-9..-3 dBFS), edge silence / loop continuity
	_check_stream(SynthScript.pluck(523.25), 0.35, false, "pluck(523.25) default")
	_check_stream(SynthScript.pluck(SynthScript.pentatonic_hz(9), 0.25, 0.35), 0.25, false, "pluck high step 9")
	_check_stream(SynthScript.pluck(SynthScript.pentatonic_hz(0) * 0.75, 0.08, 0.25), 0.08, false, "pluck short ui_tap")
	_check_stream(SynthScript.bell(SynthScript.pentatonic_hz(5)), 0.9, false, "bell(C6) default")
	_check_stream(SynthScript.bell(SynthScript.pentatonic_hz(5), 0.52), 0.52, false, "bell area_correct")
	_check_stream(SynthScript.noise_burst(0.22, 620.0, 0.018, 0.16, 101), 0.22, false, "noise_burst pof")
	_check_stream(SynthScript.noise_burst(0.15, 1250.0, 0.012, 0.11, 505), 0.15, false, "noise_burst fis")
	_check_stream(SynthScript.chirp(320.0, 520.0, 0.24), 0.24, false, "chirp mrr")
	_check_stream(SynthScript.purr(), 1.2, false, "purr default")
	_check_stream(SynthScript.purr(0.55), 0.55, false, "purr short cat_sleep")
	_check_stream(SynthScript.pad(261.63, 2.0), 2.0, false, "pad C4 2.0s")
	_check_stream(SynthScript.ambience(&"rain"), 4.0, true, "ambience rain")
	_check_stream(SynthScript.ambience(&"fire", 4.0), 4.0, true, "ambience fire")
	_check_stream(SynthScript.ambience(&"wind", 4.0), 4.0, true, "ambience wind")

	# 3) noise_burst determinism
	var nb_a: AudioStreamWAV = SynthScript.noise_burst(0.18, 850.0, 0.02, 0.12, 4242)
	var nb_b: AudioStreamWAV = SynthScript.noise_burst(0.18, 850.0, 0.02, 0.12, 4242)
	var nb_c: AudioStreamWAV = SynthScript.noise_burst(0.18, 850.0, 0.02, 0.12, 4243)
	_check(nb_a.data == nb_b.data and nb_a.data.size() > 0, "noise_burst is bit-exact deterministic for same seed")
	_check(nb_a.data != nb_c.data, "noise_burst differs for different seeds")

	# 4) Full Audio set synthesis speed benchmark
	_benchmark_full_audio_set()

	print("Synth tests finished: %d passed, %d failed" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _check_stream(wav: AudioStreamWAV, expected_dur: float, is_loop: bool, label: String) -> void:
	if wav == null:
		_check(false, "%s: non-null AudioStreamWAV" % label)
		return

	var fmt_ok: bool = (
		wav.format == AudioStreamWAV.FORMAT_16_BITS
		and wav.mix_rate == 22050
		and not wav.stereo
		and wav.data.size() > 0
		and (wav.data.size() % 2) == 0
	)
	var sample_count: int = wav.data.size() >> 1
	var actual_dur: float = wav.get_length()
	var dur_err: float = absf(actual_dur - expected_dur)
	var dur_ok: bool = dur_err <= expected_dur * 0.01
	_check(
		fmt_ok and dur_ok,
		"%s: 16-bit mono 22050 Hz, dur=%.3fs (expected %.3fs +-1%%)" % [label, actual_dur, expected_dur]
	)

	var data: PackedByteArray = wav.data
	var max_abs: int = 0
	var j: int = 0
	for _i: int in range(sample_count):
		var s: int = absi(data.decode_s16(j))
		if s > max_abs:
			max_abs = s
		j += 2

	var peak_lin: float = float(max_abs) / 32767.0
	var peak_db: float = linear_to_db(peak_lin) if peak_lin > 0.0 else -120.0
	_check(
		peak_db >= MIN_PEAK_DB and peak_db <= MAX_PEAK_DB,
		"%s: peak %.2f dBFS within [%.1f, %.1f] dBFS" % [label, peak_db, MIN_PEAK_DB, MAX_PEAK_DB]
	)

	var first_s: int = data.decode_s16(0)
	var last_s: int = data.decode_s16((sample_count - 1) << 1)

	if is_loop:
		var loop_meta_ok: bool = (
			wav.loop_mode == AudioStreamWAV.LOOP_FORWARD
			and wav.loop_begin == 0
			and wav.loop_end == sample_count
		)
		var wrap_diff: float = absf(float(last_s - first_s) / 32767.0)
		_check(
			loop_meta_ok and wrap_diff < LOOP_WRAP_MAX_DIFF,
			"%s: LOOP_FORWARD [0..%d], wrap |last-first|=%.4f (< %.2f)"
			% [label, sample_count, wrap_diff, LOOP_WRAP_MAX_DIFF]
		)
	else:
		var edge_n: int = mini(sample_count >> 1, roundi(0.005 * float(SynthScript.MIX_RATE)))
		var head_max: float = 0.0
		var head_sq: float = 0.0
		var tail_max: float = 0.0
		var tail_sq: float = 0.0
		var tail_start: int = sample_count - edge_n
		for i: int in range(edge_n):
			var hf: float = absf(float(data.decode_s16(i << 1)) / 32767.0)
			if hf > head_max:
				head_max = hf
			head_sq += hf * hf
			var tf: float = absf(float(data.decode_s16((tail_start + i) << 1)) / 32767.0)
			if tf > tail_max:
				tail_max = tf
			tail_sq += tf * tf

		var inv_edge: float = 1.0 / float(maxi(1, edge_n))
		var head_rms: float = sqrt(head_sq * inv_edge)
		var tail_rms: float = sqrt(tail_sq * inv_edge)
		var edges_ok: bool = (
			wav.loop_mode == AudioStreamWAV.LOOP_DISABLED
			and absi(first_s) <= EDGE_ENDPOINT_MAX_S16
			and absi(last_s) <= EDGE_ENDPOINT_MAX_S16
			and head_max < EDGE_SILENCE_MAX
			and tail_max < EDGE_SILENCE_MAX
			and head_rms < EDGE_SILENCE_RMS
			and tail_rms < EDGE_SILENCE_RMS
		)
		_check(
			edges_ok,
			"%s: first/last 5ms near silent (head max=%.4f rms=%.4f, tail max=%.4f rms=%.4f)"
			% [label, head_max, head_rms, tail_max, tail_rms]
		)


func _benchmark_full_audio_set() -> void:
	var t0: int = Time.get_ticks_usec()
	var streams: Array[AudioStreamWAV] = []

	# Pentatonic plucks 0..9
	for step: int in range(10):
		streams.append(SynthScript.pluck(SynthScript.pentatonic_hz(step), 0.35, 0.35))

	# UI tap variants
	streams.append(SynthScript.pluck(SynthScript.pentatonic_hz(0) * 0.75, 0.08, 0.25))
	streams.append(SynthScript.pluck(SynthScript.pentatonic_hz(1) * 0.75, 0.075, 0.22))
	streams.append(SynthScript.pluck(SynthScript.pentatonic_hz(2) * 0.75, 0.085, 0.28))

	# Bells (area_correct, hint_glow, level_complete)
	var chime_hz: float = SynthScript.pentatonic_hz(5)
	streams.append(SynthScript.bell(chime_hz, 0.52))
	streams.append(SynthScript.bell(chime_hz * 1.005, 0.56))
	streams.append(SynthScript.bell(chime_hz * 0.995, 0.60))
	streams.append(SynthScript.bell(SynthScript.pentatonic_hz(3), 0.85))
	streams.append(SynthScript.bell(SynthScript.pentatonic_hz(4), 0.80))
	streams.append(SynthScript.bell(SynthScript.pentatonic_hz(5), 0.90))
	streams.append(SynthScript.bell(chime_hz, 0.95))

	# Fabric / pof / fis noise variants
	streams.append(SynthScript.noise_burst(0.22, 620.0, 0.018, 0.16, 101))
	streams.append(SynthScript.noise_burst(0.24, 560.0, 0.022, 0.18, 202))
	streams.append(SynthScript.noise_burst(0.20, 680.0, 0.015, 0.15, 303))
	streams.append(SynthScript.noise_burst(0.23, 600.0, 0.020, 0.17, 404))
	streams.append(SynthScript.noise_burst(0.15, 1250.0, 0.012, 0.11, 505))
	streams.append(SynthScript.noise_burst(0.17, 1150.0, 0.015, 0.12, 606))
	streams.append(SynthScript.noise_burst(0.14, 1350.0, 0.010, 0.10, 707))
	streams.append(SynthScript.noise_burst(0.16, 1200.0, 0.013, 0.115, 808))

	# Mrr chirp variants
	streams.append(SynthScript.chirp(320.0, 520.0, 0.24))
	streams.append(SynthScript.chirp(340.0, 560.0, 0.22))
	streams.append(SynthScript.chirp(305.0, 495.0, 0.26))

	# Purr variants
	streams.append(SynthScript.purr(0.55))
	streams.append(SynthScript.purr(1.20))

	# Pad chord notes (I-vi-IV-V unique voices)
	var pad_freqs: Array[float] = [174.61, 196.00, 220.00, 261.63, 293.66, 329.63, 392.00]
	for hz: float in pad_freqs:
		streams.append(SynthScript.pad(hz, 3.8))

	# Ambience loops
	streams.append(SynthScript.ambience(&"rain", 4.0))
	streams.append(SynthScript.ambience(&"fire", 4.0))
	streams.append(SynthScript.ambience(&"wind", 4.0))

	var elapsed_ms: float = float(Time.get_ticks_usec() - t0) / 1000.0
	var total_sec: float = 0.0
	for s: AudioStreamWAV in streams:
		if s != null:
			total_sec += s.get_length()

	var target_note: String = (
		("under %.0f ms target" % SPEED_TARGET_MS)
		if elapsed_ms < SPEED_TARGET_MS
		else ("above %.0f ms target" % SPEED_TARGET_MS)
	)
	print(
		"INFO: Full Audio set (%d streams, %.2f s audio) synthesized in %.1f ms (%s; fail > %.0f ms)"
		% [streams.size(), total_sec, elapsed_ms, target_note, SPEED_FAIL_MS]
	)
	_check(
		elapsed_ms <= SPEED_FAIL_MS,
		"Full Audio set synthesis time %.1f ms <= %.0f ms" % [elapsed_ms, SPEED_FAIL_MS]
	)


func _check(condition: bool, label: String) -> void:
	if condition:
		_passed += 1
		print("PASS: %s" % label)
	else:
		_failed += 1
		print("FAIL: %s" % label)
