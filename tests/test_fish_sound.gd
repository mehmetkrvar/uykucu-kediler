extends SceneTree
## Headless tests for Day 17 reward sounds: Synth fish_fly / cat_unlock / room_final,
## Audio registration, variant counts and distinctness, lengths, phone-friendly warmth,
## peak levels under the existing loudest SFX, 12x fish_fly burst safety, and
## SignatureCard cat_unlock playback at the card flip.
## Run: godot --headless --path . --script res://tests/test_fish_sound.gd

const SynthScript = preload("res://scripts/audio/synth.gd")
const AudioScript = preload("res://scripts/autoload/audio.gd")
const SignatureCardScript = preload("res://scripts/ui/signature_card.gd")

const MIN_PEAK_DB: float = -9.0
const MAX_PEAK_DB: float = -3.0
const EDGE_ENDPOINT_MAX_S16: int = 16
const EDGE_SILENCE_MAX: float = 0.15
const EDGE_SILENCE_RMS: float = 0.06
# RMS(first difference) / RMS(signal) = 2 * sin(pi * f / 22050); 1.0 ~ 3.6 kHz (no harsh highs / hiss).
const MAX_HF_RATIO: float = 1.0

const EXISTING_SFX_IDS: Array[StringName] = [
	&"ui_tap",
	&"drag_tick",
	&"area_correct",
	&"blanket_place",
	&"blanket_remove",
	&"invalid",
	&"cat_sleep",
	&"level_complete",
	&"hint_glow",
	&"mrr",
	&"obstacle_clink",
	&"obstacle_leaf",
	&"obstacle_knock",
]

const NEW_SFX_IDS: Array[StringName] = [
	&"fish_fly",
	&"cat_unlock",
	&"room_final",
]


class _SpyAudio extends Node:
	var sfx_calls: Array[StringName] = []

	func play_sfx(id: StringName, _pitch_step: int = -1) -> void:
		sfx_calls.append(id)

	func count_sfx(id: StringName) -> int:
		var count: int = 0
		for entry: StringName in sfx_calls:
			if entry == id:
				count += 1
		return count

	func clear() -> void:
		sfx_calls.clear()


var _passed: int = 0
var _failed: int = 0
var _real_audio: Node = null
var _real_audio_index: int = -1
var _spy_audio: _SpyAudio = null


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_test_synth_fish_fly()
	_test_synth_cat_unlock()
	_test_synth_room_final()

	var audio: AudioScript = root.get_node_or_null("Audio") as AudioScript
	_check(audio != null and audio.is_inside_tree(), "Audio autoload is present at /root/Audio")
	if audio != null:
		_test_audio_registration_and_playback(audio)
		_test_peak_under_loudest_existing(audio)

	await _test_signature_card_flip_sound()

	print("Fish sound tests finished: %d passed, %d failed" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


# ---------------------------------------------------------------------------
# Synth direct tests
# ---------------------------------------------------------------------------

func _test_synth_fish_fly() -> void:
	var variants: Array[AudioStreamWAV] = []
	var all_rising: bool = true
	var all_det: bool = true
	for v: int in range(4):
		var wav: AudioStreamWAV = SynthScript.fish_fly(v)
		variants.append(wav)
		_check_one_shot(wav, 0.080, 0.140, "Synth.fish_fly(%d)" % v)
		var again: AudioStreamWAV = SynthScript.fish_fly(v)
		if wav == null or again == null or wav.data != again.data:
			all_det = false
		var early_hz: float = _estimate_zcr_hz(wav, 0.15, 0.40)
		var late_hz: float = _estimate_zcr_hz(wav, 0.65, 0.90)
		if early_hz < 150.0 or late_hz <= early_hz:
			all_rising = false
			print("FAIL detail: fish_fly(%d) pitch did not rise (early=%.1f Hz, late=%.1f Hz)" % [v, early_hz, late_hz])

	_check(all_det, "Synth.fish_fly(0..3) is bit-exact deterministic")
	_check(all_rising, "Synth.fish_fly(0..3) rises in pitch like a bubbly water drop")

	var all_distinct: bool = true
	for i: int in range(variants.size()):
		for j: int in range(i + 1, variants.size()):
			if variants[i].data == variants[j].data:
				all_distinct = false
	_check(all_distinct, "Synth.fish_fly(0..3) variants produce 4 distinct waveforms")

	var wrapped: AudioStreamWAV = SynthScript.fish_fly(4)
	_check(wrapped != null and wrapped.data == variants[0].data, "Synth.fish_fly variant index wraps (4 == 0)")


func _test_synth_cat_unlock() -> void:
	var v0: AudioStreamWAV = SynthScript.cat_unlock(0)
	var v1: AudioStreamWAV = SynthScript.cat_unlock(1)
	_check_one_shot(v0, 0.45, 0.80, "Synth.cat_unlock(0)")
	_check_one_shot(v1, 0.45, 0.80, "Synth.cat_unlock(1)")

	var v0_again: AudioStreamWAV = SynthScript.cat_unlock(0)
	var v1_again: AudioStreamWAV = SynthScript.cat_unlock(1)
	_check(
		v0 != null and v0_again != null and v0.data == v0_again.data
		and v1 != null and v1_again != null and v1.data == v1_again.data,
		"Synth.cat_unlock(0..1) is bit-exact deterministic"
	)
	_check(v0 != null and v1 != null and v0.data != v1.data, "Synth.cat_unlock(0..1) variants differ")

	var wrapped: AudioStreamWAV = SynthScript.cat_unlock(2)
	_check(wrapped != null and wrapped.data == v0.data, "Synth.cat_unlock variant index wraps (2 == 0)")


func _test_synth_room_final() -> void:
	var rf_a: AudioStreamWAV = SynthScript.room_final()
	var rf_b: AudioStreamWAV = SynthScript.room_final()
	_check_one_shot(rf_a, 1.40, 2.20, "Synth.room_final()")
	_check(rf_a != null and rf_b != null and rf_a.data == rf_b.data, "Synth.room_final() is bit-exact deterministic")

	if rf_a != null and rf_a.data.size() >= 8:
		var samples: PackedFloat32Array = _samples(rf_a)
		var early_rms: float = _slice_rms(samples, 0.05, 0.30)
		var mid_rms: float = _slice_rms(samples, 0.35, 0.65)
		var late_rms: float = _slice_rms(samples, 0.65, 0.90)
		_check(
			early_rms > 0.01 and mid_rms > 0.01 and late_rms > 0.01,
			"Synth.room_final() melody sustains energy across the full phrase (rms=%.3f/%.3f/%.3f)"
			% [early_rms, mid_rms, late_rms]
		)


# ---------------------------------------------------------------------------
# Audio autoload registration, playback & peak budget
# ---------------------------------------------------------------------------

func _test_audio_registration_and_playback(audio: AudioScript) -> void:
	for id: StringName in NEW_SFX_IDS:
		_check(AudioScript.SFX_IDS.has(id), "Audio.SFX_IDS contains &'%s'" % String(id))
		audio.play_sfx(id)

	_check(audio.sfx_variant_count(&"fish_fly") == 4, "Audio caches 4 variants for fish_fly (got %d)" % audio.sfx_variant_count(&"fish_fly"))
	_check(audio.sfx_variant_count(&"cat_unlock") == 2, "Audio caches 2 variants for cat_unlock (got %d)" % audio.sfx_variant_count(&"cat_unlock"))
	_check(audio.sfx_variant_count(&"room_final") == 1, "Audio caches 1 variant for room_final (got %d)" % audio.sfx_variant_count(&"room_final"))

	# Verify cached Audio variants are valid and distinct where multiple variants exist.
	var fish_vars: Array = audio._get_sfx_variants(&"fish_fly")
	var fish_distinct: bool = fish_vars.size() == 4
	if fish_distinct:
		for i: int in range(fish_vars.size()):
			var wi: AudioStreamWAV = fish_vars[i] as AudioStreamWAV
			if wi == null or wi.data.is_empty():
				fish_distinct = false
				break
			for j: int in range(i + 1, fish_vars.size()):
				var wj: AudioStreamWAV = fish_vars[j] as AudioStreamWAV
				if wj == null or wi.data == wj.data:
					fish_distinct = false
					break
	_check(fish_distinct, "Audio cached fish_fly variants are 4 distinct valid WAV streams")

	var unlock_vars: Array = audio._get_sfx_variants(&"cat_unlock")
	var unlock_distinct: bool = unlock_vars.size() == 2
	if unlock_distinct:
		var u0: AudioStreamWAV = unlock_vars[0] as AudioStreamWAV
		var u1: AudioStreamWAV = unlock_vars[1] as AudioStreamWAV
		unlock_distinct = u0 != null and u1 != null and not u0.data.is_empty() and u0.data != u1.data
	_check(unlock_distinct, "Audio cached cat_unlock variants are 2 distinct valid WAV streams")

	var final_vars: Array = audio._get_sfx_variants(&"room_final")
	var final_wav: AudioStreamWAV = (final_vars[0] as AudioStreamWAV) if final_vars.size() == 1 else null
	_check(final_wav != null and not final_wav.data.is_empty(), "Audio cached room_final is a valid WAV stream")

	# Play 12 fish_fly calls in quick succession (max flying fish burst on ResultCard).
	for _i: int in range(12):
		audio.play_sfx(&"fish_fly")
	_check(audio.sfx_pool_size() > 0 and audio.sfx_pool_size() <= 8, "12x rapid fish_fly keeps SFX pool <= 8 (pool=%d)" % audio.sfx_pool_size())
	if DisplayServer.get_name() == "headless":
		var any_playing: bool = false
		for child: Node in audio.get_children():
			if child is AudioStreamPlayer and (child as AudioStreamPlayer).playing:
				any_playing = true
				break
		_check(not any_playing, "Headless 12x fish_fly burst starts no AudioStreamPlayers")


func _test_peak_under_loudest_existing(audio: AudioScript) -> void:
	var loudest_existing_eff_db: float = -120.0
	var loudest_existing_raw_db: float = -120.0
	var loudest_existing_id: StringName = &""

	for id: StringName in EXISTING_SFX_IDS:
		var variants: Array = audio._get_sfx_variants(id)
		var base_db: float = audio._sfx_base_db(id)
		for item: Variant in variants:
			var wav: AudioStreamWAV = item as AudioStreamWAV
			if wav == null or wav.data.is_empty():
				continue
			var raw_db: float = _peak_db(_samples(wav))
			var eff_db: float = raw_db + base_db
			if raw_db > loudest_existing_raw_db:
				loudest_existing_raw_db = raw_db
			if eff_db > loudest_existing_eff_db:
				loudest_existing_eff_db = eff_db
				loudest_existing_id = id

	_check(
		loudest_existing_eff_db > -30.0 and loudest_existing_id != &"",
		"Measured existing loudest SFX '%s' at %.2f dBFS (raw %.2f dBFS)"
		% [String(loudest_existing_id), loudest_existing_eff_db, loudest_existing_raw_db]
	)

	for id: StringName in NEW_SFX_IDS:
		var variants: Array = audio._get_sfx_variants(id)
		var base_db: float = audio._sfx_base_db(id)
		var max_eff_db: float = -120.0
		var max_raw_db: float = -120.0
		for item: Variant in variants:
			var wav: AudioStreamWAV = item as AudioStreamWAV
			if wav == null or wav.data.is_empty():
				continue
			var raw_db: float = _peak_db(_samples(wav))
			var eff_db: float = raw_db + base_db
			if raw_db > max_raw_db:
				max_raw_db = raw_db
			if eff_db > max_eff_db:
				max_eff_db = eff_db

		_check(
			max_eff_db < loudest_existing_eff_db and max_raw_db <= loudest_existing_raw_db + 0.1,
			"SFX '%s' effective peak %.2f dBFS stays under loudest existing '%s' (%.2f dBFS)"
			% [String(id), max_eff_db, String(loudest_existing_id), loudest_existing_eff_db]
		)

	var fish_base_db: float = audio._sfx_base_db(&"fish_fly")
	_check(
		fish_base_db <= -9.0,
		"fish_fly base volume %.1f dB is quiet enough for 12 rapid landings" % fish_base_db
	)


# ---------------------------------------------------------------------------
# SignatureCard cat_unlock wiring
# ---------------------------------------------------------------------------

func _test_signature_card_flip_sound() -> void:
	var sm: Node = root.get_node_or_null("SaveManager")
	var saved_reduce: bool = false
	if sm != null:
		sm.set("persist", false)
		saved_reduce = bool(sm.call("get_value", "settings.reduce_motion", false))
		sm.call("set_value", "settings.reduce_motion", false)

	_install_spy_audio()

	var card: SignatureCardScript = SignatureCardScript.new()
	card.name = "TestFishSoundSignatureCard"
	root.add_child(card)
	await process_frame

	_spy_audio.clear()
	card.open(0)
	_check(
		not card.is_face_shown() and _spy_audio.count_sfx(&"cat_unlock") == 0,
		"SignatureCard starts on its back before emitting cat_unlock"
	)

	var t0: int = Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 1500 and card.is_animating():
		await process_frame

	_check(card.is_face_shown(), "SignatureCard finishes flipping to the cat face")
	_check(
		_spy_audio.count_sfx(&"cat_unlock") == 1,
		"SignatureCard emits cat_unlock once when flipping to the cat face (got %d)" % _spy_audio.count_sfx(&"cat_unlock")
	)

	_spy_audio.clear()
	if card.close_button != null:
		card.close_button.pressed.emit()
	_check(
		_spy_audio.count_sfx(&"ui_tap") == 1,
		"SignatureCard close button keeps its ui_tap sound (got %d)" % _spy_audio.count_sfx(&"ui_tap")
	)

	card.queue_free()
	await process_frame

	_restore_real_audio()
	if sm != null:
		sm.call("set_value", "settings.reduce_motion", saved_reduce)


func _install_spy_audio() -> void:
	var existing: Node = root.get_node_or_null("Audio")
	if existing != null and existing != _spy_audio:
		_real_audio = existing
		_real_audio_index = existing.get_index()
		root.remove_child(existing)
	if _spy_audio == null or not is_instance_valid(_spy_audio):
		_spy_audio = _SpyAudio.new()
		_spy_audio.name = "Audio"
	if not _spy_audio.is_inside_tree():
		root.add_child(_spy_audio)
	_spy_audio.clear()


func _restore_real_audio() -> void:
	if _spy_audio != null and is_instance_valid(_spy_audio):
		if _spy_audio.is_inside_tree():
			root.remove_child(_spy_audio)
		_spy_audio.free()
		_spy_audio = null
	if _real_audio != null and is_instance_valid(_real_audio):
		if not _real_audio.is_inside_tree():
			root.add_child(_real_audio)
			if _real_audio_index >= 0:
				root.move_child(_real_audio, mini(_real_audio_index, root.get_child_count() - 1))
		_real_audio = null


# ---------------------------------------------------------------------------
# Signal & WAV analysis helpers
# ---------------------------------------------------------------------------

func _samples(wav: AudioStreamWAV) -> PackedFloat32Array:
	var out: PackedFloat32Array = PackedFloat32Array()
	var data: PackedByteArray = wav.data
	var count: int = data.size() >> 1
	out.resize(count)
	for i: int in range(count):
		out[i] = float(data.decode_s16(i << 1)) / 32767.0
	return out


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


func _slice_rms(x: PackedFloat32Array, start_frac: float, end_frac: float) -> float:
	if x.is_empty():
		return 0.0
	var i0: int = clampi(roundi(float(x.size()) * start_frac), 0, x.size() - 1)
	var i1: int = clampi(roundi(float(x.size()) * end_frac), i0 + 1, x.size())
	var sq: float = 0.0
	for i: int in range(i0, i1):
		sq += x[i] * x[i]
	return sqrt(sq / float(maxi(1, i1 - i0)))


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


func _check_one_shot(wav: AudioStreamWAV, min_dur: float, max_dur: float, label: String) -> void:
	if wav == null:
		_check(false, "%s: non-null AudioStreamWAV" % label)
		return
	var data: PackedByteArray = wav.data
	var fmt_ok: bool = (
		wav.format == AudioStreamWAV.FORMAT_16_BITS
		and wav.mix_rate == SynthScript.MIX_RATE
		and not wav.stereo
		and wav.loop_mode == AudioStreamWAV.LOOP_DISABLED
		and data.size() > 0
		and (data.size() % 2) == 0
	)
	var dur: float = wav.get_length()
	_check(
		fmt_ok and dur >= min_dur and dur <= max_dur,
		"%s: valid 16-bit mono %d Hz WAV, dur=%.3fs in [%.3f, %.3f]" % [label, wav.mix_rate, dur, min_dur, max_dur]
	)
	if not fmt_ok:
		return

	var x: PackedFloat32Array = _samples(wav)
	var sample_count: int = x.size()
	var peak_db: float = _peak_db(x)
	var hf: float = _hf_ratio(x)
	var first_s: int = data.decode_s16(0)
	var last_s: int = data.decode_s16((sample_count - 1) << 1)

	var edge_n: int = mini(sample_count >> 1, roundi(0.005 * float(SynthScript.MIX_RATE)))
	var head_max: float = 0.0
	var head_sq: float = 0.0
	var tail_max: float = 0.0
	var tail_sq: float = 0.0
	var tail_start: int = sample_count - edge_n
	for i: int in range(edge_n):
		var hv: float = absf(x[i])
		if hv > head_max:
			head_max = hv
		head_sq += hv * hv
		var tv: float = absf(x[tail_start + i])
		if tv > tail_max:
			tail_max = tv
		tail_sq += tv * tv
	var inv_edge: float = 1.0 / float(maxi(1, edge_n))
	var head_rms: float = sqrt(head_sq * inv_edge)
	var tail_rms: float = sqrt(tail_sq * inv_edge)

	_check(
		peak_db >= MIN_PEAK_DB and peak_db <= MAX_PEAK_DB
		and hf < MAX_HF_RATIO
		and absi(first_s) <= EDGE_ENDPOINT_MAX_S16
		and absi(last_s) <= EDGE_ENDPOINT_MAX_S16
		and head_max < EDGE_SILENCE_MAX
		and tail_max < EDGE_SILENCE_MAX
		and head_rms < EDGE_SILENCE_RMS
		and tail_rms < EDGE_SILENCE_RMS,
		"%s: soft click-free one-shot (peak=%.2f dB, hf=%.2f, ends=%d/%d, edge_rms=%.4f/%.4f)"
		% [label, peak_db, hf, first_s, last_s, head_rms, tail_rms]
	)


func _check(condition: bool, label: String) -> void:
	if condition:
		_passed += 1
		print("PASS: %s" % label)
	else:
		_failed += 1
		print("FAIL: %s" % label)
