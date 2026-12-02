class_name Synth
extends RefCounted

## Day 11 procedural sound synthesis (static, pure; returns AudioStreamWAV).
## Synthesizes soft, warm, bedtime-friendly 16-bit mono 22050 Hz PCM streams
## peak-normalized to -6 dBFS with smooth click-free edges and seamless loops.

const MIX_RATE: int = 22050
const INV_RATE: float = 1.0 / 22050.0
const MAX_PARTIAL_HZ: float = 9922.5 # 0.45 * MIX_RATE (anti-aliasing + no harsh highs)
const TARGET_PEAK_LINEAR: float = 0.5011872336272722 # -6.0 dBFS
const TARGET_PEAK_S16: float = TARGET_PEAK_LINEAR * 32767.0
const C5_HZ: float = 523.2511306011972 # Equal-temperament C5 (A4 = 440 Hz)
const PENTATONIC_SEMITONES: Array[int] = [0, 2, 4, 7, 9] # C, D, E, G, A

const LCG_MUL: int = 1664525
const LCG_INC: int = 1013904223
const MASK_32: int = 0xFFFFFFFF
const INV_HALF_24: float = 1.0 / 8388608.0 # 2.0 / 16777216.0 -> [-1.0, 1.0)
const INV_24: float = 1.0 / 16777216.0 # [0.0, 1.0)

const MIN_FADE_IN_SEC: float = 0.015
const MIN_FADE_OUT_SEC: float = 0.018


## C major pentatonic frequency from C5 (523.25 Hz): steps 0.. go C D E G A C...
## Negative steps extend smoothly downward (e.g. -1 = A4, -5 = C4).
static func pentatonic_hz(step: int) -> float:
	var octave: int = floori(float(step) / 5.0)
	var idx: int = posmod(step, 5)
	var semis: int = octave * 12 + PENTATONIC_SEMITONES[idx]
	return C5_HZ * pow(2.0, float(semis) / 12.0)


## Kalimba / soft felt piano: fundamental + gentle 2nd/3rd harmonic, soft attack, exponential decay.
static func pluck(hz: float, dur: float = 0.35, bright: float = 0.5) -> AudioStreamWAV:
	var safe_dur: float = maxf(dur, 0.02)
	var safe_hz: float = clampf(hz, 40.0, MAX_PARTIAL_HZ)
	var b: float = clampf(bright, 0.0, 1.0)
	var n: int = maxi(2, roundi(safe_dur * float(MIX_RATE)))
	var buf: PackedFloat32Array = PackedFloat32Array()
	buf.resize(n)

	var d1: float = 5.2 / safe_dur
	var w1: float = TAU * safe_hz * INV_RATE
	var r1: float = exp(-d1 * INV_RATE)
	var a1: float = 2.0 * r1 * cos(w1)
	var b1: float = r1 * r1
	var y1_0: float = 0.0
	var y1_1: float = r1 * sin(w1)

	var hz2: float = safe_hz * 2.0
	var amp2: float = (0.08 + 0.22 * b) if hz2 < MAX_PARTIAL_HZ else 0.0
	var w2: float = TAU * minf(hz2, MAX_PARTIAL_HZ) * INV_RATE
	var r2: float = exp(-(d1 * 2.0) * INV_RATE)
	var a2: float = 2.0 * r2 * cos(w2)
	var b2: float = r2 * r2
	var y2_0: float = 0.0
	var y2_1: float = amp2 * r2 * sin(w2)

	var hz3: float = safe_hz * 3.0
	var amp3: float = (0.015 + 0.085 * b) if hz3 < MAX_PARTIAL_HZ else 0.0
	var w3: float = TAU * minf(hz3, MAX_PARTIAL_HZ) * INV_RATE
	var r3: float = exp(-(d1 * 3.4) * INV_RATE)
	var a3: float = 2.0 * r3 * cos(w3)
	var b3: float = r3 * r3
	var y3_0: float = 0.0
	var y3_1: float = amp3 * r3 * sin(w3)

	for i: int in range(n):
		buf[i] = y1_0 + y2_0 + y3_0
		var n1: float = a1 * y1_1 - b1 * y1_0
		y1_0 = y1_1
		y1_1 = n1
		var n2: float = a2 * y2_1 - b2 * y2_0
		y2_0 = y2_1
		y2_1 = n2
		var n3: float = a3 * y3_1 - b3 * y3_0
		y3_0 = y3_1
		y3_1 = n3

	var fi: int = mini(n >> 2, roundi(MIN_FADE_IN_SEC * float(MIX_RATE)))
	if fi > 0:
		var inv_fi: float = 1.0 / float(fi)
		for i: int in range(fi):
			var u: float = float(i) * inv_fi
			buf[i] *= u * u
	var fo: int = mini(n >> 2, roundi(0.020 * float(MIX_RATE)))
	if fo > 0:
		var inv_fo: float = 1.0 / float(fo)
		var fstart: int = n - fo
		for i: int in range(fo):
			var u: float = float(fo - 1 - i) * inv_fo
			buf[fstart + i] *= u * u

	return _to_wav(buf, false)


## Soft bedtime bell / glass chime with inharmonic partials (1, 2.76, 5.4) + subtle shimmer.
static func bell(hz: float, dur: float = 0.9) -> AudioStreamWAV:
	var safe_dur: float = maxf(dur, 0.05)
	var safe_hz: float = clampf(hz, 60.0, MAX_PARTIAL_HZ)
	var n: int = maxi(2, roundi(safe_dur * float(MIX_RATE)))
	var buf: PackedFloat32Array = PackedFloat32Array()
	buf.resize(n)

	var d1: float = 4.0 / safe_dur
	var w1: float = TAU * safe_hz * INV_RATE
	var r1: float = exp(-d1 * INV_RATE)
	var a1: float = 2.0 * r1 * cos(w1)
	var b1: float = r1 * r1
	var y1_0: float = 0.0
	var y1_1: float = r1 * sin(w1)

	var hz_sh: float = safe_hz * 1.003
	var amp_sh: float = 0.22 if hz_sh < MAX_PARTIAL_HZ else 0.0
	var w_sh: float = TAU * minf(hz_sh, MAX_PARTIAL_HZ) * INV_RATE
	var r_sh: float = exp(-(d1 * 1.1) * INV_RATE)
	var a_sh: float = 2.0 * r_sh * cos(w_sh)
	var b_sh: float = r_sh * r_sh
	var ysh_0: float = 0.0
	var ysh_1: float = amp_sh * r_sh * sin(w_sh)

	var hz2: float = safe_hz * 2.76
	var amp2: float = 0.24 if hz2 < MAX_PARTIAL_HZ else 0.0
	var w2: float = TAU * minf(hz2, MAX_PARTIAL_HZ) * INV_RATE
	var r2: float = exp(-(d1 * 2.25) * INV_RATE)
	var a2: float = 2.0 * r2 * cos(w2)
	var b2: float = r2 * r2
	var y2_0: float = 0.0
	var y2_1: float = amp2 * r2 * sin(w2)

	var hz3: float = safe_hz * 5.4
	var amp3: float = 0.055 if hz3 < MAX_PARTIAL_HZ else 0.0
	var w3: float = TAU * minf(hz3, MAX_PARTIAL_HZ) * INV_RATE
	var r3: float = exp(-(d1 * 4.5) * INV_RATE)
	var a3: float = 2.0 * r3 * cos(w3)
	var b3: float = r3 * r3
	var y3_0: float = 0.0
	var y3_1: float = amp3 * r3 * sin(w3)

	for i: int in range(n):
		buf[i] = y1_0 + ysh_0 + y2_0 + y3_0
		var n1: float = a1 * y1_1 - b1 * y1_0
		y1_0 = y1_1
		y1_1 = n1
		var n_sh: float = a_sh * ysh_1 - b_sh * ysh_0
		ysh_0 = ysh_1
		ysh_1 = n_sh
		var n2: float = a2 * y2_1 - b2 * y2_0
		y2_0 = y2_1
		y2_1 = n2
		var n3: float = a3 * y3_1 - b3 * y3_0
		y3_0 = y3_1
		y3_1 = n3

	var fi: int = mini(n >> 2, roundi(MIN_FADE_IN_SEC * float(MIX_RATE)))
	if fi > 0:
		var inv_fi: float = 1.0 / float(fi)
		for i: int in range(fi):
			var u: float = float(i) * inv_fi
			buf[i] *= u * u
	var fo: int = mini(n >> 2, roundi(0.035 * float(MIX_RATE)))
	if fo > 0:
		var inv_fo: float = 1.0 / float(fo)
		var fstart: int = n - fo
		for i: int in range(fo):
			var u: float = float(fo - 1 - i) * inv_fo
			buf[fstart + i] *= u * u

	return _to_wav(buf, false)


## Fabric swish / "pof" / "fis" (one-pole low-pass filtered white noise, deterministic seed).
@warning_ignore("shadowed_global_identifier")
static func noise_burst(dur: float, lowpass_hz: float, attack: float, release: float, seed: int) -> AudioStreamWAV:
	var safe_dur: float = maxf(dur, 0.02)
	var n: int = maxi(2, roundi(safe_dur * float(MIX_RATE)))
	var cutoff: float = clampf(lowpass_hz, 40.0, MAX_PARTIAL_HZ)
	var alpha: float = 1.0 - exp(-TAU * cutoff * INV_RATE)

	var att_sec: float = maxf(attack, MIN_FADE_IN_SEC)
	var rel_sec: float = maxf(release, MIN_FADE_OUT_SEC)
	var ar_sum: float = att_sec + rel_sec
	if ar_sum > safe_dur:
		var ratio: float = safe_dur / ar_sum
		att_sec *= ratio
		rel_sec *= ratio

	var att_n: int = clampi(roundi(att_sec * float(MIX_RATE)), 1, n - 1)
	var rel_n: int = clampi(roundi(rel_sec * float(MIX_RATE)), 1, n - att_n)
	var rel_start: int = n - rel_n
	var inv_att: float = 1.0 / float(att_n)
	var inv_rel: float = 1.0 / float(rel_n)

	var buf: PackedFloat32Array = PackedFloat32Array()
	buf.resize(n)
	var rng: int = _init_rng(seed)
	# Three cascaded one-pole low-passes (18 dB/oct): a soft fabric "pof"/"fis" instead of a hiss.
	var lp1: float = 0.0
	var lp2: float = 0.0
	var lp: float = 0.0
	var max_pos: float = 0.0
	var max_neg: float = 0.0

	for i: int in range(n):
		rng = (rng * LCG_MUL + LCG_INC) & MASK_32
		var white: float = float(rng >> 8) * INV_HALF_24 - 1.0
		lp1 += alpha * (white - lp1)
		lp2 += alpha * (lp1 - lp2)
		lp += alpha * (lp2 - lp)
		var env: float = 1.0
		if i < att_n:
			var u: float = float(i) * inv_att
			env = u * u
		elif i >= rel_start:
			var u: float = float(n - 1 - i) * inv_rel
			env = u * u
		var v: float = lp * env
		buf[i] = v
		if v > max_pos:
			max_pos = v
		elif v < max_neg:
			max_neg = v

	var peak: float = max_pos if max_pos >= -max_neg else -max_neg
	return _encode_wav(buf, peak, false)


## Cute "mrr?" rising cat trill (sine glide with ~25 Hz tremolo and soft formant-ish 2nd harmonic).
static func chirp(from_hz: float, to_hz: float, dur: float) -> AudioStreamWAV:
	var safe_dur: float = maxf(dur, 0.03)
	var f0: float = clampf(from_hz, 60.0, MAX_PARTIAL_HZ * 0.5)
	var f1: float = clampf(to_hz, 60.0, MAX_PARTIAL_HZ * 0.5)
	var n: int = maxi(2, roundi(safe_dur * float(MIX_RATE)))
	var buf: PackedFloat32Array = PackedFloat32Array()
	buf.resize(n)

	var att_n: int = clampi(roundi(maxf(0.020, safe_dur * 0.16) * float(MIX_RATE)), 1, n >> 1)
	var rel_n: int = clampi(roundi(maxf(0.030, safe_dur * 0.28) * float(MIX_RATE)), 1, n - att_n)
	var rel_start: int = n - rel_n
	var inv_att: float = 1.0 / float(att_n)
	var inv_rel: float = 1.0 / float(rel_n)
	var inv_span: float = 1.0 / float(n - 1)
	var df: float = f1 - f0

	# ~25 Hz feline trill oscillator
	var w_tr: float = TAU * 25.0 * INV_RATE
	var a_tr: float = 2.0 * cos(w_tr)
	var tr_0: float = 0.0
	var tr_1: float = sin(w_tr)

	var phase: float = 0.0
	var max_pos: float = 0.0
	var max_neg: float = 0.0
	for i: int in range(n):
		var t_norm: float = float(i) * inv_span
		var glide: float = t_norm * (0.35 + 0.65 * t_norm)
		var cur_hz: float = (f0 + df * glide) * (1.0 + 0.025 * tr_0)
		var s1: float = sin(phase)
		var c1: float = cos(phase)
		var s2: float = 2.0 * s1 * c1
		var s3: float = s1 * (3.0 - 4.0 * s1 * s1)
		var h2_gain: float = 0.36 if (cur_hz * 2.0 < MAX_PARTIAL_HZ) else 0.0
		var h3_gain: float = 0.07 if (cur_hz * 3.0 < 4500.0) else 0.0
		var trem: float = 0.62 + 0.38 * tr_0

		var env: float = 1.0
		if i < att_n:
			var u: float = float(i) * inv_att
			env = u * u
		elif i >= rel_start:
			var u: float = float(n - 1 - i) * inv_rel
			env = u * u

		var v: float = (s1 + h2_gain * s2 + h3_gain * s3) * trem * env
		buf[i] = v
		if v > max_pos:
			max_pos = v
		elif v < max_neg:
			max_neg = v
		phase += TAU * cur_hz * INV_RATE
		var n_tr: float = a_tr * tr_1 - tr_0
		tr_0 = tr_1
		tr_1 = n_tr

	var peak: float = max_pos if max_pos >= -max_neg else -max_neg
	return _encode_wav(buf, peak, false)


## Cozy cat purr (~25 Hz pulsed low noise + 50 Hz warm hum, smooth swell and fade).
static func purr(dur: float = 1.2) -> AudioStreamWAV:
	var safe_dur: float = maxf(dur, 0.08)
	var n: int = maxi(4, roundi(safe_dur * float(MIX_RATE)))
	var buf: PackedFloat32Array = PackedFloat32Array()
	buf.resize(n)
	var inv_span: float = 1.0 / float(n - 1)

	# ~25.5 Hz purr cadence oscillator
	var w_p: float = TAU * 25.5 * INV_RATE
	var a_p: float = 2.0 * cos(w_p)
	var p_0: float = 0.0
	var p_1: float = sin(w_p)

	# 50 Hz hum + gentle 100 Hz / 150 Hz harmonics so purr stays warm on phone speakers
	var w_h1: float = TAU * 50.0 * INV_RATE
	var a_h1: float = 2.0 * cos(w_h1)
	var h1_0: float = 0.0
	var h1_1: float = 0.45 * sin(w_h1)

	var w_h2: float = TAU * 100.0 * INV_RATE
	var a_h2: float = 2.0 * cos(w_h2)
	var h2_0: float = 0.0
	var h2_1: float = 0.24 * sin(w_h2)

	var w_h3: float = TAU * 150.0 * INV_RATE
	var a_h3: float = 2.0 * cos(w_h3)
	var h3_0: float = 0.0
	var h3_1: float = 0.09 * sin(w_h3)

	var alpha1: float = 1.0 - exp(-TAU * 240.0 * INV_RATE)
	var alpha2: float = 1.0 - exp(-TAU * 380.0 * INV_RATE)
	var lp1: float = 0.0
	var lp2: float = 0.0
	var rng: int = _init_rng(0x50555252)
	var max_pos: float = 0.0
	var max_neg: float = 0.0

	for i: int in range(n):
		rng = (rng * LCG_MUL + LCG_INC) & MASK_32
		var white: float = float(rng >> 8) * INV_HALF_24 - 1.0
		lp1 += alpha1 * (white - lp1)
		lp2 += alpha2 * (lp1 - lp2)

		var pulse: float = 0.5 + 0.5 * p_0
		var mod: float = 0.22 + 0.78 * pulse * pulse
		var hum: float = h1_0 + h2_0 + h3_0
		var u: float = float(i) * inv_span
		var swell: float = 4.0 * u * (1.0 - u)
		var v: float = (lp2 * 3.2 * mod + hum * (0.50 + 0.50 * mod)) * (swell * swell)
		buf[i] = v
		if v > max_pos:
			max_pos = v
		elif v < max_neg:
			max_neg = v

		var np: float = a_p * p_1 - p_0
		p_0 = p_1
		p_1 = np
		var nh1: float = a_h1 * h1_1 - h1_0
		h1_0 = h1_1
		h1_1 = nh1
		var nh2: float = a_h2 * h2_1 - h2_0
		h2_0 = h2_1
		h2_1 = nh2
		var nh3: float = a_h3 * h3_1 - h3_0
		h3_0 = h3_1
		h3_1 = nh3

	var peak: float = max_pos if max_pos >= -max_neg else -max_neg
	return _encode_wav(buf, peak, false)


## Warm detuned sines with slow attack and release (lullaby music bed).
static func pad(hz: float, dur: float) -> AudioStreamWAV:
	var safe_dur: float = maxf(dur, 0.08)
	var safe_hz: float = clampf(hz, 40.0, MAX_PARTIAL_HZ * 0.8)
	var n: int = maxi(4, roundi(safe_dur * float(MIX_RATE)))
	var buf: PackedFloat32Array = PackedFloat32Array()
	buf.resize(n)

	var att_n: int = clampi(roundi(maxf(0.025, safe_dur * 0.28) * float(MIX_RATE)), 1, n >> 1)
	var rel_n: int = clampi(roundi(maxf(0.035, safe_dur * 0.38) * float(MIX_RATE)), 1, n - att_n)
	var rel_start: int = n - rel_n
	var inv_att: float = 1.0 / float(att_n)
	var inv_rel: float = 1.0 / float(rel_n)

	# Three warm detuned sines (hz, hz * 1.0028, hz * 0.9972) via exact identity:
	# sin(w*t) + 0.36*sin((w+dw)*t) + 0.36*sin((w-dw)*t) = (1 + 0.72*cos(dw*t)) * sin(w*t).
	var w1: float = TAU * safe_hz * INV_RATE
	var a1: float = 2.0 * cos(w1)
	var y_0: float = 0.0
	var y_1: float = sin(w1)

	var dw: float = TAU * (safe_hz * 0.0028) * INV_RATE
	var a_d: float = 2.0 * cos(dw)
	var d_0: float = 1.0
	var d_1: float = cos(dw)

	var max_pos: float = 0.0
	var max_neg: float = 0.0
	for i: int in range(n):
		var env: float = 1.0
		if i < att_n:
			var u: float = float(i) * inv_att
			env = u * u * (3.0 - 2.0 * u)
		elif i >= rel_start:
			var u: float = float(n - 1 - i) * inv_rel
			env = u * u * (3.0 - 2.0 * u)

		var v: float = y_0 * (1.0 + 0.72 * d_0) * env
		buf[i] = v
		if v > max_pos:
			max_pos = v
		elif v < max_neg:
			max_neg = v

		var ny: float = a1 * y_1 - y_0
		y_0 = y_1
		y_1 = ny
		var nd: float = a_d * d_1 - d_0
		d_0 = d_1
		d_1 = nd

	var peak: float = max_pos if max_pos >= -max_neg else -max_neg
	return _encode_wav(buf, peak, false)


## Short questioning cat trill ("mrr?", ~0.3 s): warm voiced tone ~300-420 Hz with soft harmonics,
## gentle rolled-r amplitude flutter (~25-30 Hz), rising pitch bend at the end, soft attack/release.
static func mrr(variant: int = 0) -> AudioStreamWAV:
	var idx: int = posmod(variant, 3)
	var dur: float = 0.30
	var f0: float = 310.0
	var f1: float = 420.0
	var trill_hz: float = 27.0
	if idx == 1:
		dur = 0.28
		f0 = 335.0
		f1 = 445.0
		trill_hz = 29.0
	elif idx == 2:
		dur = 0.33
		f0 = 295.0
		f1 = 405.0
		trill_hz = 25.5

	var n: int = maxi(4, roundi(dur * float(MIX_RATE)))
	var buf: PackedFloat32Array = PackedFloat32Array()
	buf.resize(n)

	var att_n: int = clampi(roundi(0.035 * float(MIX_RATE)), 1, n >> 1)
	var rel_n: int = clampi(roundi(0.065 * float(MIX_RATE)), 1, n - att_n)
	var rel_start: int = n - rel_n
	var inv_att: float = 1.0 / float(att_n)
	var inv_rel: float = 1.0 / float(rel_n)
	var inv_span: float = 1.0 / float(n - 1)
	var df: float = f1 - f0

	# Gentle ~25-29 Hz rolled-r trill oscillator.
	var w_tr: float = TAU * trill_hz * INV_RATE
	var a_tr: float = 2.0 * cos(w_tr)
	var tr_0: float = 0.0
	var tr_1: float = sin(w_tr)

	var phase: float = 0.0
	var max_pos: float = 0.0
	var max_neg: float = 0.0
	for i: int in range(n):
		var t_norm: float = float(i) * inv_span
		# Hold warm purr-pitch early, then bend upward smoothly at the end ("mrr?").
		var t2: float = t_norm * t_norm
		var glide: float = 0.15 * t_norm + 0.85 * t2 * t_norm
		var cur_hz: float = (f0 + df * glide) * (1.0 + 0.018 * tr_0)

		var s1: float = sin(phase)
		var c1: float = cos(phase)
		var s2: float = 2.0 * s1 * c1
		var s3: float = s1 * (3.0 - 4.0 * s1 * s1)
		var s4: float = 2.0 * s2 * (1.0 - 2.0 * s1 * s1)
		var voiced: float = s1 + 0.42 * s2 + 0.18 * s3 + 0.06 * s4

		var trill_depth: float = 0.30 * (1.0 - 0.35 * t2)
		var flutter: float = 1.0 - trill_depth * (0.5 - 0.5 * tr_0)

		var env: float = 1.0
		if i < att_n:
			var u: float = float(i) * inv_att
			env = u * u
		elif i >= rel_start:
			var u: float = float(n - 1 - i) * inv_rel
			env = u * u

		var v: float = voiced * flutter * env
		buf[i] = v
		if v > max_pos:
			max_pos = v
		elif v < max_neg:
			max_neg = v

		phase += TAU * cur_hz * INV_RATE
		var n_tr: float = a_tr * tr_1 - tr_0
		tr_0 = tr_1
		tr_1 = n_tr

	var peak: float = max_pos if max_pos >= -max_neg else -max_neg
	return _encode_wav(buf, peak, false)


## Soft porcelain / spoon "tink" (~0.18 s): inharmonic partials (1, 2.76, 5.4) with fast decay.
static func clink(hz: float) -> AudioStreamWAV:
	var safe_dur: float = 0.18
	var safe_hz: float = clampf(hz, 200.0, MAX_PARTIAL_HZ * 0.9)
	var n: int = maxi(4, roundi(safe_dur * float(MIX_RATE)))
	var buf: PackedFloat32Array = PackedFloat32Array()
	buf.resize(n)

	var d1: float = 26.0
	var w1: float = TAU * safe_hz * INV_RATE
	var r1: float = exp(-d1 * INV_RATE)
	var a1: float = 2.0 * r1 * cos(w1)
	var b1: float = r1 * r1
	var y1_0: float = 0.0
	var y1_1: float = r1 * sin(w1)

	# Subtle porcelain wall asymmetry shimmer.
	var hz_sh: float = safe_hz * 1.006
	var amp_sh: float = 0.18 if hz_sh < MAX_PARTIAL_HZ else 0.0
	var w_sh: float = TAU * minf(hz_sh, MAX_PARTIAL_HZ) * INV_RATE
	var r_sh: float = exp(-(d1 * 1.15) * INV_RATE)
	var a_sh: float = 2.0 * r_sh * cos(w_sh)
	var b_sh: float = r_sh * r_sh
	var ysh_0: float = 0.0
	var ysh_1: float = amp_sh * r_sh * sin(w_sh)

	# Inharmonic partial 2.76x (fast decay; kept gentle above 3.5 kHz for phone speakers).
	var hz2: float = safe_hz * 2.76
	var amp2: float = 0.0
	if hz2 < MAX_PARTIAL_HZ:
		amp2 = 0.14 if hz2 > 3500.0 else 0.22
	var w2: float = TAU * minf(hz2, MAX_PARTIAL_HZ) * INV_RATE
	var r2: float = exp(-(d1 * 2.8) * INV_RATE)
	var a2: float = 2.0 * r2 * cos(w2)
	var b2: float = r2 * r2
	var y2_0: float = 0.0
	var y2_1: float = amp2 * r2 * sin(w2)

	# Inharmonic partial 5.4x (only when below anti-aliasing limit; ultra-fast strike transient).
	var hz3: float = safe_hz * 5.4
	var amp3: float = 0.06 if hz3 < MAX_PARTIAL_HZ else 0.0
	var w3: float = TAU * minf(hz3, MAX_PARTIAL_HZ) * INV_RATE
	var r3: float = exp(-(d1 * 4.5) * INV_RATE)
	var a3: float = 2.0 * r3 * cos(w3)
	var b3: float = r3 * r3
	var y3_0: float = 0.0
	var y3_1: float = amp3 * r3 * sin(w3)

	var fi: int = mini(n >> 2, roundi(0.004 * float(MIX_RATE)))
	var fo: int = mini(n >> 2, roundi(0.018 * float(MIX_RATE)))
	var fstart: int = n - fo
	var inv_fi: float = 1.0 / float(maxi(1, fi))
	var inv_fo: float = 1.0 / float(maxi(1, fo))

	var max_pos: float = 0.0
	var max_neg: float = 0.0
	for i: int in range(n):
		var env: float = 1.0
		if i < fi:
			var u: float = float(i) * inv_fi
			env = u * u
		elif i >= fstart:
			var u: float = float(n - 1 - i) * inv_fo
			env = u * u

		var v: float = (y1_0 + ysh_0 + y2_0 + y3_0) * env
		buf[i] = v
		if v > max_pos:
			max_pos = v
		elif v < max_neg:
			max_neg = v

		var n1: float = a1 * y1_1 - b1 * y1_0
		y1_0 = y1_1
		y1_1 = n1
		var n_sh: float = a_sh * ysh_1 - b_sh * ysh_0
		ysh_0 = ysh_1
		ysh_1 = n_sh
		var n2: float = a2 * y2_1 - b2 * y2_0
		y2_0 = y2_1
		y2_1 = n2
		var n3: float = a3 * y3_1 - b3 * y3_0
		y3_0 = y3_1
		y3_1 = n3

	var peak: float = max_pos if max_pos >= -max_neg else -max_neg
	return _encode_wav(buf, peak, false)


## Warm Karplus-Strong nylon guitar pluck: deterministic seeded excitation, low-pass loop filter,
## fractional delay for accurate tuning, and smooth click-free edges.
static func guitar(hz: float, dur: float = 1.0) -> AudioStreamWAV:
	var safe_dur: float = maxf(dur, 0.05)
	var safe_hz: float = clampf(hz, 65.0, MAX_PARTIAL_HZ * 0.4)
	var n: int = maxi(4, roundi(safe_dur * float(MIX_RATE)))
	var buf: PackedFloat32Array = PackedFloat32Array()
	buf.resize(n)

	# 2-tap averaging filter in the feedback loop adds 0.5 samples of group delay.
	var period: float = float(MIX_RATE) / safe_hz
	var delay_f: float = maxf(2.0, period - 0.5)
	var d_int: int = floori(delay_f)
	var frac: float = delay_f - float(d_int)
	var one_minus_frac: float = 1.0 - frac
	var ring_len: int = d_int + 2

	# Frequency-aware loop damping so low and high notes share a warm, natural nylon decay.
	var cycles: float = maxf(safe_hz * safe_dur, 1.0)
	var lp_gain: float = maxf(cos(PI * safe_hz * INV_RATE), 0.5)
	var desired_per_cycle: float = pow(0.08, 1.0 / cycles)
	var rho: float = clampf(desired_per_cycle / lp_gain, 0.96, 0.9985)

	# Deterministic seeded excitation, pre-filtered through a 2-pole low-pass (~1.8 kHz)
	# so the pluck sounds like a soft thumb on nylon rather than a bright pick hiss.
	var seed_val: int = 0x47545200 ^ roundi(safe_hz * 100.0)
	var rng: int = _init_rng(seed_val)
	var exc_alpha: float = 1.0 - exp(-TAU * 1800.0 * INV_RATE)
	var lp1: float = 0.0
	var lp2: float = 0.0
	for _w: int in range(64):
		rng = (rng * LCG_MUL + LCG_INC) & MASK_32
		var w0: float = float(rng >> 8) * INV_HALF_24 - 1.0
		lp1 += exc_alpha * (w0 - lp1)
		lp2 += exc_alpha * (lp1 - lp2)

	var ring: PackedFloat32Array = PackedFloat32Array()
	ring.resize(ring_len)
	var mean_sum: float = 0.0
	var inv_delay: float = TAU / delay_f
	for k: int in range(ring_len):
		rng = (rng * LCG_MUL + LCG_INC) & MASK_32
		var white: float = float(rng >> 8) * INV_HALF_24 - 1.0
		lp1 += exc_alpha * (white - lp1)
		lp2 += exc_alpha * (lp1 - lp2)
		var sample_init: float = lp2 + 0.14 * sin(float(k) * inv_delay)
		ring[k] = sample_init
		mean_sum += sample_init

	var mean_val: float = mean_sum / float(ring_len)
	for k: int in range(ring_len):
		ring[k] -= mean_val

	var fi: int = mini(n >> 2, roundi(0.008 * float(MIX_RATE)))
	var fo: int = mini(n >> 2, roundi(0.025 * float(MIX_RATE)))
	var fstart: int = n - fo
	var inv_fi: float = 1.0 / float(maxi(1, fi))
	var inv_fo: float = 1.0 / float(maxi(1, fo))

	var write_idx: int = 0
	var r0: int = posmod(write_idx - d_int, ring_len)
	var r1: int = posmod(write_idx - d_int - 1, ring_len)
	var prev_delayed: float = ring[r1]
	# Gentle post-loop warmth filter (~2.6 kHz) keeps phone-speaker tone cozy without muting attack.
	var body_alpha: float = 1.0 - exp(-TAU * 2600.0 * INV_RATE)
	var body_lp: float = 0.0

	var max_pos: float = 0.0
	var max_neg: float = 0.0
	for i: int in range(n):
		var delayed: float = ring[r0] * one_minus_frac + ring[r1] * frac
		var next_val: float = 0.5 * (delayed + prev_delayed) * rho
		prev_delayed = delayed
		ring[write_idx] = next_val

		write_idx += 1
		if write_idx >= ring_len:
			write_idx = 0
		r0 += 1
		if r0 >= ring_len:
			r0 = 0
		r1 += 1
		if r1 >= ring_len:
			r1 = 0

		body_lp += body_alpha * (next_val - body_lp)

		var env: float = 1.0
		if i < fi:
			var u: float = float(i) * inv_fi
			env = u * u
		elif i >= fstart:
			var u: float = float(n - 1 - i) * inv_fo
			env = u * u

		var v: float = body_lp * env
		buf[i] = v
		if v > max_pos:
			max_pos = v
		elif v < max_neg:
			max_neg = v

	var peak: float = max_pos if max_pos >= -max_neg else -max_neg
	return _encode_wav(buf, peak, false)


## Per-room instrument voice dispatch (Day 16): cello, flute, music_box, ukulele, oud, koto,
## plus existing piano (pluck) and guitar; unknown instrument names fall back to pluck.
static func voice(instrument: StringName, hz: float, dur: float = 0.55) -> AudioStreamWAV:
	match instrument:
		&"piano":
			return pluck(hz, dur, 0.35)
		&"guitar":
			return guitar(hz, dur)
		&"cello":
			return _voice_cello(hz, dur)
		&"flute":
			return _voice_flute(hz, dur)
		&"music_box":
			return _voice_music_box(hz, dur)
		&"ukulele":
			return _voice_ukulele(hz, dur)
		&"oud":
			return _voice_oud(hz, dur)
		&"koto":
			return _voice_koto(hz, dur)
	return pluck(hz, dur)


## Soft, breathy Turkish ney reed-flute phrase note (slow attack, hollow harmonics, velvety air).
static func ney(hz: float, dur: float = 1.6) -> AudioStreamWAV:
	var safe_dur: float = maxf(dur, 0.12)
	var safe_hz: float = clampf(hz, 140.0, MAX_PARTIAL_HZ * 0.4)
	var n: int = maxi(8, roundi(safe_dur * float(MIX_RATE)))
	var buf: PackedFloat32Array = PackedFloat32Array()
	buf.resize(n)

	var att_n: int = clampi(roundi(clampf(safe_dur * 0.28, 0.04, 0.38) * float(MIX_RATE)), 1, n >> 1)
	var rel_n: int = clampi(roundi(clampf(safe_dur * 0.34, 0.05, 0.45) * float(MIX_RATE)), 1, n - att_n)
	var rel_start: int = n - rel_n
	var inv_att: float = 1.0 / float(att_n)
	var inv_rel: float = 1.0 / float(rel_n)

	var g2: float = _harmonic_gain(safe_hz * 2.0, 0.14, 2400.0)
	var g3: float = _harmonic_gain(safe_hz * 3.0, 0.09, 2400.0)

	# Slow soulful vibrato (~4.3 Hz) easing in after the initial breath scoop.
	var w_vib: float = TAU * 4.3 * INV_RATE
	var a_vib: float = 2.0 * cos(w_vib)
	var vib_0: float = 0.0
	var vib_1: float = sin(w_vib)
	var vib_delay_n: int = roundi(minf(0.14, safe_dur * 0.25) * float(MIX_RATE))
	var vib_ramp_n: int = maxi(1, roundi(0.24 * float(MIX_RATE)))
	var inv_vramp: float = 1.0 / float(vib_ramp_n)

	var scoop: float = 1.0
	var scoop_mul: float = exp(-INV_RATE / 0.055)

	# Velvety 3-pole low-pass breath noise (no hiss above ~1.5 kHz) minus low mud (< 420 Hz).
	var seed_val: int = 0x4E455900 ^ roundi(safe_hz * 100.0)
	var rng: int = _init_rng(seed_val)
	var a_lp: float = 1.0 - exp(-TAU * 1500.0 * INV_RATE)
	var a_hp: float = 1.0 - exp(-TAU * 420.0 * INV_RATE)
	var lp1: float = 0.0
	var lp2: float = 0.0
	var lp3: float = 0.0
	var hp: float = 0.0
	for _w: int in range(48):
		rng = (rng * LCG_MUL + LCG_INC) & MASK_32
		var w0: float = float(rng >> 8) * INV_HALF_24 - 1.0
		lp1 += a_lp * (w0 - lp1)
		lp2 += a_lp * (lp1 - lp2)
		lp3 += a_lp * (lp2 - lp3)
		hp += a_hp * (lp3 - hp)

	var phase: float = 0.0
	var max_pos: float = 0.0
	var max_neg: float = 0.0
	for i: int in range(n):
		rng = (rng * LCG_MUL + LCG_INC) & MASK_32
		var white: float = float(rng >> 8) * INV_HALF_24 - 1.0
		lp1 += a_lp * (white - lp1)
		lp2 += a_lp * (lp1 - lp2)
		lp3 += a_lp * (lp2 - lp3)
		hp += a_hp * (lp3 - hp)
		var breath: float = lp3 - hp

		var vib_env: float = 0.0 if i < vib_delay_n else minf(1.0, float(i - vib_delay_n) * inv_vramp)
		var cur_hz: float = safe_hz * (1.0 - 0.016 * scoop + 0.0075 * vib_env * vib_0)
		scoop *= scoop_mul

		var s1: float = sin(phase)
		var c1: float = cos(phase)
		var s2: float = 2.0 * s1 * c1
		var s3: float = s1 * (3.0 - 4.0 * s1 * s1)
		var tone: float = s1 + g2 * s2 + g3 * s3

		var env: float = 1.0
		if i < att_n:
			var u: float = float(i) * inv_att
			env = u * u * (3.0 - 2.0 * u)
		elif i >= rel_start:
			var u: float = float(n - 1 - i) * inv_rel
			env = u * u * (3.0 - 2.0 * u)

		var v: float = (tone + 0.32 * breath) * env
		buf[i] = v
		if v > max_pos:
			max_pos = v
		elif v < max_neg:
			max_neg = v

		phase += TAU * cur_hz * INV_RATE
		var nv: float = a_vib * vib_1 - vib_0
		vib_0 = vib_1
		vib_1 = nv

	var peak: float = max_pos if max_pos >= -max_neg else -max_neg
	return _encode_wav(buf, peak, false)


## Kyoto wind chime cluster: 3 delicate staggered tinkles (~0.62 s total). The tinkles sit a whole tone
## and a fifth above hz, so a C or G base stays inside C major pentatonic (C D G / G A D).
static func chime(hz: float) -> AudioStreamWAV:
	var safe_dur: float = 0.62
	var safe_hz: float = clampf(hz, 260.0, 2600.0)
	var n: int = maxi(8, roundi(safe_dur * float(MIX_RATE)))
	var buf: PackedFloat32Array = PackedFloat32Array()
	buf.resize(n)

	var offsets: Array[float] = [0.0, 0.11, 0.23]
	var ratios: Array[float] = [1.0, 1.122462, 1.498307]
	var gains: Array[float] = [1.0, 0.72, 0.48]

	for t_idx: int in range(3):
		var start: int = clampi(roundi(offsets[t_idx] * float(MIX_RATE)), 0, n - 4)
		var t_len: int = n - start
		var t_hz: float = minf(safe_hz * ratios[t_idx], 3200.0)
		var t_gain: float = gains[t_idx]

		var d1: float = 12.5
		var w1: float = TAU * t_hz * INV_RATE
		var r1: float = exp(-d1 * INV_RATE)
		var a1: float = 2.0 * r1 * cos(w1)
		var b1: float = r1 * r1
		var y1_0: float = 0.0
		var y1_1: float = r1 * sin(w1)

		var hz_sh: float = minf(t_hz * 1.004, MAX_PARTIAL_HZ)
		var amp_sh: float = 0.18 if (t_hz * 1.004 < MAX_PARTIAL_HZ) else 0.0
		var w_sh: float = TAU * hz_sh * INV_RATE
		var r_sh: float = exp(-(d1 * 1.12) * INV_RATE)
		var a_sh: float = 2.0 * r_sh * cos(w_sh)
		var b_sh: float = r_sh * r_sh
		var ysh_0: float = 0.0
		var ysh_1: float = amp_sh * r_sh * sin(w_sh)

		var hz2_raw: float = t_hz * 2.76
		var amp2: float = _harmonic_gain(hz2_raw, 0.16, 2600.0)
		var w2: float = TAU * minf(hz2_raw, MAX_PARTIAL_HZ) * INV_RATE
		var r2: float = exp(-(d1 * 2.6) * INV_RATE)
		var a2: float = 2.0 * r2 * cos(w2)
		var b2: float = r2 * r2
		var y2_0: float = 0.0
		var y2_1: float = amp2 * r2 * sin(w2)

		var fi: int = mini(t_len >> 2, roundi(0.011 * float(MIX_RATE)))
		var inv_fi: float = 1.0 / float(maxi(1, fi))
		for k: int in range(t_len):
			var env_t: float = 1.0
			if k < fi:
				var u: float = float(k) * inv_fi
				env_t = u * u
			buf[start + k] += (y1_0 + ysh_0 + y2_0) * t_gain * env_t
			var n1: float = a1 * y1_1 - b1 * y1_0
			y1_0 = y1_1
			y1_1 = n1
			var n_sh: float = a_sh * ysh_1 - b_sh * ysh_0
			ysh_0 = ysh_1
			ysh_1 = n_sh
			var n2: float = a2 * y2_1 - b2 * y2_0
			y2_0 = y2_1
			y2_1 = n2

	var fo: int = mini(n >> 2, roundi(0.025 * float(MIX_RATE)))
	if fo > 0:
		var inv_fo: float = 1.0 / float(fo)
		var fstart: int = n - fo
		for i: int in range(fo):
			var u: float = float(fo - 1 - i) * inv_fo
			buf[fstart + i] *= u * u

	return _to_wav(buf, false)


## Soft wooden / paper / cardboard knock (~0.13-0.145 s, 2 deterministic variants).
static func knock(variant: int = 0) -> AudioStreamWAV:
	var idx: int = posmod(variant, 2)
	# Body pitches sit above ~300 Hz so the knock still reads on small phone speakers.
	var dur: float = 0.13 if idx == 0 else 0.145
	var f0: float = 430.0 if idx == 0 else 360.0
	var f1: float = 330.0 if idx == 0 else 280.0
	var f_hi: float = 860.0 if idx == 0 else 730.0
	var body_d: float = 34.0 if idx == 0 else 30.0
	var lp_hz: float = 1400.0 if idx == 0 else 1200.0
	var seed_val: int = 0x4B4E4F00 if idx == 0 else 0x4B4E4F01

	var n: int = maxi(8, roundi(dur * float(MIX_RATE)))
	var buf: PackedFloat32Array = PackedFloat32Array()
	buf.resize(n)

	var drop: float = 1.0
	var drop_mul: float = exp(-INV_RATE / 0.015)
	var b_env: float = 1.0
	var b_mul: float = exp(-body_d * INV_RATE)

	var w_hi: float = TAU * f_hi * INV_RATE
	var r_hi: float = exp(-(body_d * 1.9) * INV_RATE)
	var a_hi: float = 2.0 * r_hi * cos(w_hi)
	var b_hi: float = r_hi * r_hi
	var yhi_0: float = 0.0
	var yhi_1: float = 0.36 * r_hi * sin(w_hi)

	var rng: int = _init_rng(seed_val)
	var a_lp: float = 1.0 - exp(-TAU * lp_hz * INV_RATE)
	var lp1: float = 0.0
	var lp2: float = 0.0
	var lp3: float = 0.0
	var tap_env: float = 1.0
	var tap_mul: float = exp(-75.0 * INV_RATE)

	var fi: int = mini(n >> 2, roundi(0.010 * float(MIX_RATE)))
	var fo: int = mini(n >> 2, roundi(0.020 * float(MIX_RATE)))
	var fstart: int = n - fo
	var inv_fi: float = 1.0 / float(maxi(1, fi))
	var inv_fo: float = 1.0 / float(maxi(1, fo))

	var phase: float = 0.0
	var max_pos: float = 0.0
	var max_neg: float = 0.0
	for i: int in range(n):
		rng = (rng * LCG_MUL + LCG_INC) & MASK_32
		var white: float = float(rng >> 8) * INV_HALF_24 - 1.0
		lp1 += a_lp * (white - lp1)
		lp2 += a_lp * (lp1 - lp2)
		lp3 += a_lp * (lp2 - lp3)

		var cur_hz: float = f1 + (f0 - f1) * drop
		drop *= drop_mul
		var body: float = sin(phase) * b_env + yhi_0
		b_env *= b_mul
		var tap: float = lp3 * tap_env * 0.65
		tap_env *= tap_mul

		var env: float = 1.0
		if i < fi:
			var u: float = float(i) * inv_fi
			env = u * u
		elif i >= fstart:
			var u: float = float(n - 1 - i) * inv_fo
			env = u * u

		var v: float = (body + tap) * env
		buf[i] = v
		if v > max_pos:
			max_pos = v
		elif v < max_neg:
			max_neg = v

		phase += TAU * cur_hz * INV_RATE
		var nhi: float = a_hi * yhi_1 - b_hi * yhi_0
		yhi_0 = yhi_1
		yhi_1 = nhi

	var peak: float = max_pos if max_pos >= -max_neg else -max_neg
	return _encode_wav(buf, peak, false)


## Short bubbly water-drop "bloop" for flying fish rewards (4 deterministic variants, 95-125 ms).
## Rising pentatonic-friendly sine sweep with a tiny soft 2nd harmonic and 3-pole low-passed droplet breath.
static func fish_fly(variant: int = 0) -> AudioStreamWAV:
	var idx: int = posmod(variant, 4)
	var dur: float = 0.105
	var f0: float = 440.0       # A4 -> G5
	var f1: float = 783.99
	var seed_val: int = 0x46495300
	if idx == 1:
		dur = 0.095
		f0 = 523.25             # C5 -> A5
		f1 = 880.0
		seed_val = 0x46495301
	elif idx == 2:
		dur = 0.115
		f0 = 587.33             # D5 -> C6
		f1 = 1046.5
		seed_val = 0x46495302
	elif idx == 3:
		dur = 0.125
		f0 = 659.25             # E5 -> D6
		f1 = 1174.66
		seed_val = 0x46495303

	var n: int = maxi(8, roundi(dur * float(MIX_RATE)))
	var buf: PackedFloat32Array = PackedFloat32Array()
	buf.resize(n)

	var fi: int = mini(n >> 2, roundi(MIN_FADE_IN_SEC * float(MIX_RATE)))
	var fo: int = mini(n >> 2, roundi(0.022 * float(MIX_RATE)))
	var fstart: int = n - fo
	var inv_fi: float = 1.0 / float(maxi(1, fi))
	var inv_fo: float = 1.0 / float(maxi(1, fo))
	var inv_span: float = 1.0 / float(n - 1)
	var df: float = f1 - f0

	var body_env: float = 1.0
	var body_mul: float = exp(-2.8 * INV_RATE / dur)
	var h2_env: float = 1.0
	var h2_mul: float = exp(-9.5 * INV_RATE / dur)

	# Tiny 3-pole low-passed liquid meniscus warmth (no hiss above ~1.05 kHz).
	var rng: int = _init_rng(seed_val)
	var a_lp: float = 1.0 - exp(-TAU * 1050.0 * INV_RATE)
	var a_hp: float = 1.0 - exp(-TAU * 260.0 * INV_RATE)
	var lp1: float = 0.0
	var lp2: float = 0.0
	var lp3: float = 0.0
	var hp: float = 0.0
	for _w: int in range(32):
		rng = (rng * LCG_MUL + LCG_INC) & MASK_32
		var w0: float = float(rng >> 8) * INV_HALF_24 - 1.0
		lp1 += a_lp * (w0 - lp1)
		lp2 += a_lp * (lp1 - lp2)
		lp3 += a_lp * (lp2 - lp3)
		hp += a_hp * (lp3 - hp)
	var drop_env: float = 1.0
	var drop_mul: float = exp(-INV_RATE / 0.014)

	var phase: float = 0.0
	var max_pos: float = 0.0
	var max_neg: float = 0.0
	for i: int in range(n):
		rng = (rng * LCG_MUL + LCG_INC) & MASK_32
		var white: float = float(rng >> 8) * INV_HALF_24 - 1.0
		lp1 += a_lp * (white - lp1)
		lp2 += a_lp * (lp1 - lp2)
		lp3 += a_lp * (lp2 - lp3)
		hp += a_hp * (lp3 - hp)
		var splash: float = (lp3 - hp) * drop_env * 0.08
		drop_env *= drop_mul

		var t_norm: float = float(i) * inv_span
		# Smooth accelerating pitch rise like a pinching water bubble.
		var cur_hz: float = f0 + df * (0.28 * t_norm + 0.72 * t_norm * t_norm)
		var s1: float = sin(phase)
		var c1: float = cos(phase)
		var s2: float = 2.0 * s1 * c1
		var h2_gain: float = _harmonic_gain(cur_hz * 2.0, 0.14, 2400.0) * h2_env
		var tone: float = (s1 + h2_gain * s2) * body_env
		body_env *= body_mul
		h2_env *= h2_mul

		var env: float = 1.0
		if i < fi:
			var u: float = float(i) * inv_fi
			env = u * u
		elif i >= fstart:
			var u: float = float(n - 1 - i) * inv_fo
			env = u * u

		var v: float = (tone + splash) * env
		buf[i] = v
		if v > max_pos:
			max_pos = v
		elif v < max_neg:
			max_neg = v

		phase += TAU * cur_hz * INV_RATE

	var peak: float = max_pos if max_pos >= -max_neg else -max_neg
	return _encode_wav(buf, peak, false)


## Tiny happy meow-like formant glide + soft pentatonic sparkle chime (~0.60-0.64 s, 2 variants).
static func cat_unlock(variant: int = 0) -> AudioStreamWAV:
	var idx: int = posmod(variant, 2)
	var dur: float = 0.60 if idx == 0 else 0.64
	var meow_dur: float = 0.33 if idx == 0 else 0.35
	var f_start: float = 500.0 if idx == 0 else 540.0
	var f_peak: float = 720.0 if idx == 0 else 780.0
	var f_end: float = 560.0 if idx == 0 else 605.0
	var vib_hz: float = 24.0 if idx == 0 else 26.0
	var seed_val: int = 0x43415400 if idx == 0 else 0x43415401

	var n: int = maxi(16, roundi(dur * float(MIX_RATE)))
	var buf: PackedFloat32Array = PackedFloat32Array()
	buf.resize(n)
	buf.fill(0.0)

	# 1) Tiny formant-shaped meow ("me-ow") with soft 3-pole low-passed breath warmth.
	var meow_n: int = mini(n - 4, maxi(8, roundi(meow_dur * float(MIX_RATE))))
	var m_att: int = clampi(roundi(0.032 * float(MIX_RATE)), 1, meow_n >> 1)
	var m_rel: int = clampi(roundi(0.085 * float(MIX_RATE)), 1, meow_n - m_att)
	var m_rel_start: int = meow_n - m_rel
	var inv_m_att: float = 1.0 / float(m_att)
	var inv_m_rel: float = 1.0 / float(m_rel)
	var inv_m_span: float = 1.0 / float(maxi(1, meow_n - 1))

	var w_vib: float = TAU * vib_hz * INV_RATE
	var a_vib: float = 2.0 * cos(w_vib)
	var vib_0: float = 0.0
	var vib_1: float = sin(w_vib)

	var rng: int = _init_rng(seed_val)
	var a_lp: float = 1.0 - exp(-TAU * 1350.0 * INV_RATE)
	var a_hp: float = 1.0 - exp(-TAU * 360.0 * INV_RATE)
	var lp1: float = 0.0
	var lp2: float = 0.0
	var lp3: float = 0.0
	var hp: float = 0.0
	for _w: int in range(32):
		rng = (rng * LCG_MUL + LCG_INC) & MASK_32
		var w0: float = float(rng >> 8) * INV_HALF_24 - 1.0
		lp1 += a_lp * (w0 - lp1)
		lp2 += a_lp * (lp1 - lp2)
		lp3 += a_lp * (lp2 - lp3)
		hp += a_hp * (lp3 - hp)

	var phase: float = 0.0
	for i: int in range(meow_n):
		rng = (rng * LCG_MUL + LCG_INC) & MASK_32
		var white: float = float(rng >> 8) * INV_HALF_24 - 1.0
		lp1 += a_lp * (white - lp1)
		lp2 += a_lp * (lp1 - lp2)
		lp3 += a_lp * (lp2 - lp3)
		hp += a_hp * (lp3 - hp)
		var breath: float = lp3 - hp

		var m_u: float = float(i) * inv_m_span
		var cur_hz: float
		if m_u < 0.42:
			var r_u: float = m_u / 0.42
			cur_hz = f_start + (f_peak - f_start) * (r_u * (2.0 - r_u))
		else:
			var d_u: float = (m_u - 0.42) / 0.58
			cur_hz = f_peak + (f_end - f_peak) * (d_u * d_u * (3.0 - 2.0 * d_u))
		cur_hz *= 1.0 + 0.009 * vib_0

		# Vowel opening arch: mouth opens from "m" -> "ee/aa" -> closes to "oo".
		var vowel: float = 4.0 * m_u * (1.0 - m_u)
		var f_formant: float = 1050.0 + 800.0 * vowel
		var d1_f: float = (cur_hz - f_formant) / 460.0
		var d2_f: float = (cur_hz * 2.0 - f_formant) / 460.0
		var d3_f: float = (cur_hz * 3.0 - f_formant) / 460.0
		var d4_f: float = (cur_hz * 4.0 - f_formant) / 460.0

		var w1: float = 0.58 + 0.42 / (1.0 + d1_f * d1_f)
		var w2: float = _harmonic_gain(cur_hz * 2.0, 0.30 + 0.52 / (1.0 + d2_f * d2_f), 2500.0)
		var w3: float = _harmonic_gain(cur_hz * 3.0, 0.14 + 0.36 / (1.0 + d3_f * d3_f), 2500.0)
		var w4: float = _harmonic_gain(cur_hz * 4.0, 0.05 + 0.16 / (1.0 + d4_f * d4_f), 2400.0)

		var s1: float = sin(phase)
		var c1: float = cos(phase)
		var s2: float = 2.0 * s1 * c1
		var c2: float = 2.0 * c1 * c1 - 1.0
		var s3: float = s2 * c1 + c2 * s1
		var s4: float = 2.0 * s2 * c2
		var voiced: float = w1 * s1 + w2 * s2 + w3 * s3 + w4 * s4

		var m_env: float = 1.0
		if i < m_att:
			var u: float = float(i) * inv_m_att
			m_env = u * u
		elif i >= m_rel_start:
			var u: float = float(meow_n - 1 - i) * inv_m_rel
			m_env = u * u

		buf[i] += (voiced + 0.06 * breath) * m_env * 0.68

		phase += TAU * cur_hz * INV_RATE
		var nv: float = a_vib * vib_1 - vib_0
		vib_0 = vib_1
		vib_1 = nv

	# 2) Three ascending pentatonic sparkle chime tines blooming as the meow resolves.
	var offsets: Array[float] = [0.18, 0.255, 0.33]
	var steps: Array[int] = [5, 7, 8]
	if idx == 1:
		offsets[0] = 0.19
		offsets[1] = 0.27
		offsets[2] = 0.35
		steps[0] = 6
		steps[1] = 8
		steps[2] = 9
	var gains: Array[float] = [0.54, 0.48, 0.42]

	for c_idx: int in range(3):
		var start: int = clampi(roundi(offsets[c_idx] * float(MIX_RATE)), 0, n - 4)
		var t_len: int = n - start
		var t_hz: float = pentatonic_hz(steps[c_idx])
		var t_gain: float = gains[c_idx]

		var d1: float = 11.0
		var w1_c: float = TAU * t_hz * INV_RATE
		var r1: float = exp(-d1 * INV_RATE)
		var a1: float = 2.0 * r1 * cos(w1_c)
		var b1: float = r1 * r1
		var y1_0: float = 0.0
		var y1_1: float = r1 * sin(w1_c)

		var hz_sh: float = minf(t_hz * 1.0028, MAX_PARTIAL_HZ)
		var amp_sh: float = 0.20 if (t_hz * 1.0028 < MAX_PARTIAL_HZ) else 0.0
		var w_sh: float = TAU * hz_sh * INV_RATE
		var r_sh: float = exp(-(d1 * 1.12) * INV_RATE)
		var a_sh: float = 2.0 * r_sh * cos(w_sh)
		var b_sh: float = r_sh * r_sh
		var ysh_0: float = 0.0
		var ysh_1: float = amp_sh * r_sh * sin(w_sh)

		var hz2_raw: float = t_hz * 2.0
		var amp2: float = _harmonic_gain(hz2_raw, 0.16, 2500.0)
		var w2_c: float = TAU * minf(hz2_raw, MAX_PARTIAL_HZ) * INV_RATE
		var r2: float = exp(-(d1 * 2.2) * INV_RATE)
		var a2: float = 2.0 * r2 * cos(w2_c)
		var b2: float = r2 * r2
		var y2_0: float = 0.0
		var y2_1: float = amp2 * r2 * sin(w2_c)

		var fi: int = mini(t_len >> 2, roundi(0.010 * float(MIX_RATE)))
		var inv_fi: float = 1.0 / float(maxi(1, fi))
		for k: int in range(t_len):
			var env_t: float = 1.0
			if k < fi:
				var u: float = float(k) * inv_fi
				env_t = u * u
			buf[start + k] += (y1_0 + ysh_0 + y2_0) * t_gain * env_t
			var n1: float = a1 * y1_1 - b1 * y1_0
			y1_0 = y1_1
			y1_1 = n1
			var n_sh: float = a_sh * ysh_1 - b_sh * ysh_0
			ysh_0 = ysh_1
			ysh_1 = n_sh
			var n2: float = a2 * y2_1 - b2 * y2_0
			y2_0 = y2_1
			y2_1 = n2

	var fo: int = mini(n >> 2, roundi(0.035 * float(MIX_RATE)))
	if fo > 0:
		var inv_fo: float = 1.0 / float(fo)
		var fstart: int = n - fo
		for i: int in range(fo):
			var u: float = float(fo - 1 - i) * inv_fo
			buf[fstart + i] *= u * u

	return _to_wav(buf, false)


## Short nostalgic music-box melody for room finales (6 pentatonic notes + soft resolving chord, ~1.80 s).
static func room_final() -> AudioStreamWAV:
	var dur: float = 1.80
	var n: int = maxi(16, roundi(dur * float(MIX_RATE)))
	var buf: PackedFloat32Array = PackedFloat32Array()
	buf.resize(n)
	buf.fill(0.0)

	# 6-note C-major pentatonic cadence (E5 - G5 - A5 - C6 - G5 - C6) plus soft C5/E5 harmony on the final note.
	var note_times: Array[float] = [0.00, 0.21, 0.42, 0.64, 0.88, 1.10, 1.10, 1.10]
	var note_steps: Array[int] = [2, 3, 4, 5, 3, 5, 0, 2]
	var note_durs: Array[float] = [0.62, 0.62, 0.64, 0.68, 0.64, 0.70, 0.70, 0.70]
	var note_gains: Array[float] = [0.78, 0.84, 0.90, 0.96, 0.78, 1.00, 0.36, 0.26]

	for idx: int in range(note_times.size()):
		var start: int = clampi(roundi(note_times[idx] * float(MIX_RATE)), 0, n - 4)
		var safe_dur: float = maxf(note_durs[idx], 0.06)
		var t_len: int = mini(n - start, maxi(8, roundi(safe_dur * float(MIX_RATE))))
		var safe_hz: float = clampf(pentatonic_hz(note_steps[idx]), 160.0, MAX_PARTIAL_HZ * 0.45)
		var gain: float = note_gains[idx]

		var d1: float = 4.2 / safe_dur
		var w1: float = TAU * safe_hz * INV_RATE
		var r1: float = exp(-d1 * INV_RATE)
		var a1: float = 2.0 * r1 * cos(w1)
		var b1: float = r1 * r1
		var y1_0: float = 0.0
		var y1_1: float = r1 * sin(w1)

		var hz_sh: float = minf(safe_hz * 1.0018, MAX_PARTIAL_HZ)
		var amp_sh: float = 0.15 if (safe_hz * 1.0018 < MAX_PARTIAL_HZ) else 0.0
		var w_sh: float = TAU * hz_sh * INV_RATE
		var r_sh: float = exp(-(d1 * 1.08) * INV_RATE)
		var a_sh: float = 2.0 * r_sh * cos(w_sh)
		var b_sh: float = r_sh * r_sh
		var ysh_0: float = 0.0
		var ysh_1: float = amp_sh * r_sh * sin(w_sh)

		var hz2_raw: float = safe_hz * 2.0
		var amp2: float = _harmonic_gain(hz2_raw, 0.24, 2600.0)
		var w2: float = TAU * minf(hz2_raw, MAX_PARTIAL_HZ) * INV_RATE
		var r2: float = exp(-(d1 * 1.9) * INV_RATE)
		var a2: float = 2.0 * r2 * cos(w2)
		var b2: float = r2 * r2
		var y2_0: float = 0.0
		var y2_1: float = amp2 * r2 * sin(w2)

		var hz3_raw: float = safe_hz * 3.0
		var amp3: float = _harmonic_gain(hz3_raw, 0.09, 2500.0)
		var w3: float = TAU * minf(hz3_raw, MAX_PARTIAL_HZ) * INV_RATE
		var r3: float = exp(-(d1 * 3.1) * INV_RATE)
		var a3: float = 2.0 * r3 * cos(w3)
		var b3: float = r3 * r3
		var y3_0: float = 0.0
		var y3_1: float = amp3 * r3 * sin(w3)

		var hz4_raw: float = safe_hz * 4.18
		var amp4: float = 0.035 if hz4_raw < 3400.0 else 0.0
		var w4: float = TAU * minf(hz4_raw, MAX_PARTIAL_HZ) * INV_RATE
		var r4: float = exp(-(d1 * 6.5) * INV_RATE)
		var a4: float = 2.0 * r4 * cos(w4)
		var b4: float = r4 * r4
		var y4_0: float = 0.0
		var y4_1: float = amp4 * r4 * sin(w4)

		var fi: int = mini(t_len >> 2, roundi(MIN_FADE_IN_SEC * float(MIX_RATE)))
		var fo_n: int = mini(t_len >> 2, roundi(0.025 * float(MIX_RATE)))
		var fstart_n: int = t_len - fo_n
		var inv_fi: float = 1.0 / float(maxi(1, fi))
		var inv_fo_n: float = 1.0 / float(maxi(1, fo_n))

		for k: int in range(t_len):
			var env: float = 1.0
			if k < fi:
				var u: float = float(k) * inv_fi
				env = u * u
			elif k >= fstart_n:
				var u: float = float(t_len - 1 - k) * inv_fo_n
				env = u * u
			buf[start + k] += (y1_0 + ysh_0 + y2_0 + y3_0 + y4_0) * gain * env
			var n1: float = a1 * y1_1 - b1 * y1_0
			y1_0 = y1_1
			y1_1 = n1
			var n_sh: float = a_sh * ysh_1 - b_sh * ysh_0
			ysh_0 = ysh_1
			ysh_1 = n_sh
			var n2: float = a2 * y2_1 - b2 * y2_0
			y2_0 = y2_1
			y2_1 = n2
			var n3: float = a3 * y3_1 - b3 * y3_0
			y3_0 = y3_1
			y3_1 = n3
			var n4: float = a4 * y4_1 - b4 * y4_0
			y4_0 = y4_1
			y4_1 = n4

	var fo: int = mini(n >> 2, roundi(0.055 * float(MIX_RATE)))
	if fo > 0:
		var inv_fo: float = 1.0 / float(fo)
		var fstart: int = n - fo
		for i: int in range(fo):
			var u: float = float(fo - 1 - i) * inv_fo
			buf[fstart + i] *= u * u

	return _to_wav(buf, false)


static func _harmonic_gain(freq: float, base_gain: float, rolloff_hz: float) -> float:
	if freq >= MAX_PARTIAL_HZ:
		return 0.0
	if freq <= rolloff_hz:
		return base_gain
	var span: float = maxf(1.0, 4200.0 - rolloff_hz)
	var t: float = clampf((freq - rolloff_hz) / span, 0.0, 1.0)
	var keep: float = 1.0 - t
	return base_gain * keep * keep


## Bowed warm cello: slow smooth attack, rich low-passed harmonics, gentle vibrato, subtle rosin.
## Long notes (sustained chord pairs) swell in and out more slowly than short melody notes.
static func _voice_cello(hz: float, dur: float) -> AudioStreamWAV:
	var safe_dur: float = maxf(dur, 0.08)
	var safe_hz: float = clampf(hz, 60.0, MAX_PARTIAL_HZ * 0.4)
	var n: int = maxi(8, roundi(safe_dur * float(MIX_RATE)))
	var buf: PackedFloat32Array = PackedFloat32Array()
	buf.resize(n)

	var att_n: int = clampi(roundi(clampf(safe_dur * 0.14, 0.020, 0.50) * float(MIX_RATE)), 1, n >> 1)
	var rel_n: int = clampi(roundi(clampf(safe_dur * 0.30, 0.025, 1.00) * float(MIX_RATE)), 1, n - att_n)
	var rel_start: int = n - rel_n
	var inv_att: float = 1.0 / float(att_n)
	var inv_rel: float = 1.0 / float(rel_n)

	var g2: float = _harmonic_gain(safe_hz * 2.0, 0.58, 2600.0)
	var g3: float = _harmonic_gain(safe_hz * 3.0, 0.32, 2600.0)
	var g4: float = _harmonic_gain(safe_hz * 4.0, 0.15, 2600.0)
	var g5: float = _harmonic_gain(safe_hz * 5.0, 0.07, 2600.0)

	var w_vib: float = TAU * 5.2 * INV_RATE
	var a_vib: float = 2.0 * cos(w_vib)
	var vib_0: float = 0.0
	var vib_1: float = sin(w_vib)
	var vib_delay_n: int = roundi(minf(0.08, safe_dur * 0.25) * float(MIX_RATE))
	var vib_ramp_n: int = maxi(1, roundi(0.18 * float(MIX_RATE)))
	var inv_vramp: float = 1.0 / float(vib_ramp_n)

	var body_cutoff: float = clampf(safe_hz * 4.5, 950.0, 1800.0)
	var a_body: float = 1.0 - exp(-TAU * body_cutoff * INV_RATE)
	var body_lp1: float = 0.0
	var body_lp2: float = 0.0

	var seed_val: int = 0x43454C00 ^ roundi(safe_hz * 100.0)
	var rng: int = _init_rng(seed_val)
	var a_ros: float = 1.0 - exp(-TAU * 900.0 * INV_RATE)
	var ros_lp1: float = 0.0
	var ros_lp2: float = 0.0
	var ros_lp3: float = 0.0

	var phase: float = 0.0
	var max_pos: float = 0.0
	var max_neg: float = 0.0
	for i: int in range(n):
		rng = (rng * LCG_MUL + LCG_INC) & MASK_32
		var white: float = float(rng >> 8) * INV_HALF_24 - 1.0
		ros_lp1 += a_ros * (white - ros_lp1)
		ros_lp2 += a_ros * (ros_lp1 - ros_lp2)
		ros_lp3 += a_ros * (ros_lp2 - ros_lp3)

		var vib_env: float = 0.0 if i < vib_delay_n else minf(1.0, float(i - vib_delay_n) * inv_vramp)
		var cur_hz: float = safe_hz * (1.0 + 0.0055 * vib_env * vib_0)

		var s1: float = sin(phase)
		var c1: float = cos(phase)
		var s2: float = 2.0 * s1 * c1
		var c2: float = 2.0 * c1 * c1 - 1.0
		var s3: float = s2 * c1 + c2 * s1
		var s4: float = 2.0 * s2 * c2
		var c4: float = 2.0 * c2 * c2 - 1.0
		var s5: float = s4 * c1 + c4 * s1
		var raw_harm: float = s1 + g2 * s2 + g3 * s3 + g4 * s4 + g5 * s5
		body_lp1 += a_body * (raw_harm - body_lp1)
		body_lp2 += a_body * (body_lp1 - body_lp2)

		var env: float = 1.0
		if i < att_n:
			var u: float = float(i) * inv_att
			env = u * u * (3.0 - 2.0 * u)
		elif i >= rel_start:
			var u: float = float(n - 1 - i) * inv_rel
			env = u * u * (3.0 - 2.0 * u)

		var v: float = (body_lp2 + 0.05 * ros_lp3) * env
		buf[i] = v
		if v > max_pos:
			max_pos = v
		elif v < max_neg:
			max_neg = v

		phase += TAU * cur_hz * INV_RATE
		var nv: float = a_vib * vib_1 - vib_0
		vib_0 = vib_1
		vib_1 = nv

	var peak: float = max_pos if max_pos >= -max_neg else -max_neg
	return _encode_wav(buf, peak, false)


## Breathy garden flute: pure warm sine + gentle 2nd harmonic + 3-pole low-passed air chiff.
static func _voice_flute(hz: float, dur: float) -> AudioStreamWAV:
	var safe_dur: float = maxf(dur, 0.06)
	var safe_hz: float = clampf(hz, 110.0, MAX_PARTIAL_HZ * 0.45)
	var n: int = maxi(8, roundi(safe_dur * float(MIX_RATE)))
	var buf: PackedFloat32Array = PackedFloat32Array()
	buf.resize(n)

	var att_n: int = clampi(roundi(clampf(safe_dur * 0.18, 0.022, 0.09) * float(MIX_RATE)), 1, n >> 1)
	var rel_n: int = clampi(roundi(clampf(safe_dur * 0.30, 0.035, 0.22) * float(MIX_RATE)), 1, n - att_n)
	var rel_start: int = n - rel_n
	var inv_att: float = 1.0 / float(att_n)
	var inv_rel: float = 1.0 / float(rel_n)

	var g2: float = _harmonic_gain(safe_hz * 2.0, 0.18, 2600.0)
	var g3: float = _harmonic_gain(safe_hz * 3.0, 0.04, 2600.0)

	var w_vib: float = TAU * 4.8 * INV_RATE
	var a_vib: float = 2.0 * cos(w_vib)
	var vib_0: float = 0.0
	var vib_1: float = sin(w_vib)
	var vib_delay_n: int = roundi(minf(0.07, safe_dur * 0.22) * float(MIX_RATE))
	var vib_ramp_n: int = maxi(1, roundi(0.16 * float(MIX_RATE)))
	var inv_vramp: float = 1.0 / float(vib_ramp_n)

	var seed_val: int = 0x464C5500 ^ roundi(safe_hz * 100.0)
	var rng: int = _init_rng(seed_val)
	var a_lp: float = 1.0 - exp(-TAU * 1900.0 * INV_RATE)
	var a_hp: float = 1.0 - exp(-TAU * 480.0 * INV_RATE)
	var lp1: float = 0.0
	var lp2: float = 0.0
	var lp3: float = 0.0
	var hp: float = 0.0
	for _w: int in range(32):
		rng = (rng * LCG_MUL + LCG_INC) & MASK_32
		var w0: float = float(rng >> 8) * INV_HALF_24 - 1.0
		lp1 += a_lp * (w0 - lp1)
		lp2 += a_lp * (lp1 - lp2)
		lp3 += a_lp * (lp2 - lp3)
		hp += a_hp * (lp3 - hp)

	var chiff: float = 1.0
	var chiff_mul: float = exp(-INV_RATE / 0.035)
	var sustain: float = 1.0
	var sustain_mul: float = exp(-0.85 * INV_RATE / safe_dur)

	var phase: float = 0.0
	var max_pos: float = 0.0
	var max_neg: float = 0.0
	for i: int in range(n):
		rng = (rng * LCG_MUL + LCG_INC) & MASK_32
		var white: float = float(rng >> 8) * INV_HALF_24 - 1.0
		lp1 += a_lp * (white - lp1)
		lp2 += a_lp * (lp1 - lp2)
		lp3 += a_lp * (lp2 - lp3)
		hp += a_hp * (lp3 - hp)
		var breath: float = lp3 - hp

		var vib_env: float = 0.0 if i < vib_delay_n else minf(1.0, float(i - vib_delay_n) * inv_vramp)
		var cur_hz: float = safe_hz * (1.0 + 0.0045 * vib_env * vib_0)

		var s1: float = sin(phase)
		var c1: float = cos(phase)
		var s2: float = 2.0 * s1 * c1
		var s3: float = s1 * (3.0 - 4.0 * s1 * s1)
		var tone: float = (s1 + g2 * s2 + g3 * s3) * sustain
		sustain *= sustain_mul

		var breath_gain: float = 0.11 + 0.24 * chiff
		chiff *= chiff_mul

		var env: float = 1.0
		if i < att_n:
			var u: float = float(i) * inv_att
			env = u * u * (3.0 - 2.0 * u)
		elif i >= rel_start:
			var u: float = float(n - 1 - i) * inv_rel
			env = u * u * (3.0 - 2.0 * u)

		var v: float = (tone + breath * breath_gain) * env
		buf[i] = v
		if v > max_pos:
			max_pos = v
		elif v < max_neg:
			max_neg = v

		phase += TAU * cur_hz * INV_RATE
		var nv: float = a_vib * vib_1 - vib_0
		vib_0 = vib_1
		vib_1 = nv

	var peak: float = max_pos if max_pos >= -max_neg else -max_neg
	return _encode_wav(buf, peak, false)


## Nostalgic attic music box: bright brass comb tines with gentle shimmer and quick metallic ping.
static func _voice_music_box(hz: float, dur: float) -> AudioStreamWAV:
	var safe_dur: float = maxf(dur, 0.06)
	var safe_hz: float = clampf(hz, 160.0, MAX_PARTIAL_HZ * 0.45)
	var n: int = maxi(8, roundi(safe_dur * float(MIX_RATE)))
	var buf: PackedFloat32Array = PackedFloat32Array()
	buf.resize(n)

	var d1: float = 4.6 / safe_dur
	var w1: float = TAU * safe_hz * INV_RATE
	var r1: float = exp(-d1 * INV_RATE)
	var a1: float = 2.0 * r1 * cos(w1)
	var b1: float = r1 * r1
	var y1_0: float = 0.0
	var y1_1: float = r1 * sin(w1)

	var hz_sh: float = minf(safe_hz * 1.0018, MAX_PARTIAL_HZ)
	var amp_sh: float = 0.15 if (safe_hz * 1.0018 < MAX_PARTIAL_HZ) else 0.0
	var w_sh: float = TAU * hz_sh * INV_RATE
	var r_sh: float = exp(-(d1 * 1.08) * INV_RATE)
	var a_sh: float = 2.0 * r_sh * cos(w_sh)
	var b_sh: float = r_sh * r_sh
	var ysh_0: float = 0.0
	var ysh_1: float = amp_sh * r_sh * sin(w_sh)

	var hz2_raw: float = safe_hz * 2.0
	var amp2: float = _harmonic_gain(hz2_raw, 0.26, 2800.0)
	var w2: float = TAU * minf(hz2_raw, MAX_PARTIAL_HZ) * INV_RATE
	var r2: float = exp(-(d1 * 1.9) * INV_RATE)
	var a2: float = 2.0 * r2 * cos(w2)
	var b2: float = r2 * r2
	var y2_0: float = 0.0
	var y2_1: float = amp2 * r2 * sin(w2)

	var hz3_raw: float = safe_hz * 3.0
	var amp3: float = _harmonic_gain(hz3_raw, 0.11, 2800.0)
	var w3: float = TAU * minf(hz3_raw, MAX_PARTIAL_HZ) * INV_RATE
	var r3: float = exp(-(d1 * 3.1) * INV_RATE)
	var a3: float = 2.0 * r3 * cos(w3)
	var b3: float = r3 * r3
	var y3_0: float = 0.0
	var y3_1: float = amp3 * r3 * sin(w3)

	var hz4_raw: float = safe_hz * 4.18
	var amp4: float = 0.045 if hz4_raw < 4500.0 else 0.0
	var w4: float = TAU * minf(hz4_raw, MAX_PARTIAL_HZ) * INV_RATE
	var r4: float = exp(-(d1 * 6.5) * INV_RATE)
	var a4: float = 2.0 * r4 * cos(w4)
	var b4: float = r4 * r4
	var y4_0: float = 0.0
	var y4_1: float = amp4 * r4 * sin(w4)

	var fi: int = mini(n >> 2, roundi(0.011 * float(MIX_RATE)))
	var fo: int = mini(n >> 2, roundi(0.024 * float(MIX_RATE)))
	var fstart: int = n - fo
	var inv_fi: float = 1.0 / float(maxi(1, fi))
	var inv_fo: float = 1.0 / float(maxi(1, fo))

	var max_pos: float = 0.0
	var max_neg: float = 0.0
	for i: int in range(n):
		var env: float = 1.0
		if i < fi:
			var u: float = float(i) * inv_fi
			env = u * u
		elif i >= fstart:
			var u: float = float(n - 1 - i) * inv_fo
			env = u * u

		var v: float = (y1_0 + ysh_0 + y2_0 + y3_0 + y4_0) * env
		buf[i] = v
		if v > max_pos:
			max_pos = v
		elif v < max_neg:
			max_neg = v

		var n1: float = a1 * y1_1 - b1 * y1_0
		y1_0 = y1_1
		y1_1 = n1
		var n_sh: float = a_sh * ysh_1 - b_sh * ysh_0
		ysh_0 = ysh_1
		ysh_1 = n_sh
		var n2: float = a2 * y2_1 - b2 * y2_0
		y2_0 = y2_1
		y2_1 = n2
		var n3: float = a3 * y3_1 - b3 * y3_0
		y3_0 = y3_1
		y3_1 = n3
		var n4: float = a4 * y4_1 - b4 * y4_0
		y4_0 = y4_1
		y4_1 = n4

	var peak: float = max_pos if max_pos >= -max_neg else -max_neg
	return _encode_wav(buf, peak, false)


## Sunny beach-house ukulele: brighter, snappier Karplus-Strong pluck with small-body resonance.
static func _voice_ukulele(hz: float, dur: float) -> AudioStreamWAV:
	var safe_dur: float = maxf(dur, 0.05)
	var safe_hz: float = clampf(hz, 120.0, MAX_PARTIAL_HZ * 0.4)
	var n: int = maxi(8, roundi(safe_dur * float(MIX_RATE)))
	var buf: PackedFloat32Array = PackedFloat32Array()
	buf.resize(n)

	var period: float = float(MIX_RATE) / safe_hz
	var delay_f: float = maxf(2.0, period - 0.5)
	var d_int: int = floori(delay_f)
	var frac: float = delay_f - float(d_int)
	var one_minus_frac: float = 1.0 - frac
	var ring_len: int = d_int + 2

	var cycles: float = maxf(safe_hz * safe_dur, 1.0)
	var lp_gain: float = maxf(cos(PI * safe_hz * INV_RATE), 0.5)
	var desired_per_cycle: float = pow(0.035, 1.0 / cycles)
	var rho: float = clampf(desired_per_cycle / lp_gain, 0.94, 0.996)

	var seed_val: int = 0x554B5500 ^ roundi(safe_hz * 100.0)
	var rng: int = _init_rng(seed_val)
	var exc_alpha: float = 1.0 - exp(-TAU * 2500.0 * INV_RATE)
	var lp1: float = 0.0
	var lp2: float = 0.0
	for _w: int in range(64):
		rng = (rng * LCG_MUL + LCG_INC) & MASK_32
		var w0: float = float(rng >> 8) * INV_HALF_24 - 1.0
		lp1 += exc_alpha * (w0 - lp1)
		lp2 += exc_alpha * (lp1 - lp2)

	var ring: PackedFloat32Array = PackedFloat32Array()
	ring.resize(ring_len)
	var mean_sum: float = 0.0
	var inv_delay: float = TAU / delay_f
	for k: int in range(ring_len):
		rng = (rng * LCG_MUL + LCG_INC) & MASK_32
		var white: float = float(rng >> 8) * INV_HALF_24 - 1.0
		lp1 += exc_alpha * (white - lp1)
		lp2 += exc_alpha * (lp1 - lp2)
		var ang: float = float(k) * inv_delay
		var sample_init: float = lp2 + 0.18 * sin(ang) + 0.07 * sin(2.0 * ang)
		ring[k] = sample_init
		mean_sum += sample_init

	var mean_val: float = mean_sum / float(ring_len)
	for k: int in range(ring_len):
		ring[k] -= mean_val

	var fi: int = mini(n >> 2, roundi(0.011 * float(MIX_RATE)))
	var fo: int = mini(n >> 2, roundi(0.022 * float(MIX_RATE)))
	var fstart: int = n - fo
	var inv_fi: float = 1.0 / float(maxi(1, fi))
	var inv_fo: float = 1.0 / float(maxi(1, fo))

	var write_idx: int = 0
	var r0: int = posmod(write_idx - d_int, ring_len)
	var r1: int = posmod(write_idx - d_int - 1, ring_len)
	var prev_delayed: float = ring[r1]
	var body_lp_a: float = 1.0 - exp(-TAU * 2950.0 * INV_RATE)
	var body_hp_a: float = 1.0 - exp(-TAU * 150.0 * INV_RATE)
	var body_lp: float = 0.0
	var body_hp: float = 0.0

	var max_pos: float = 0.0
	var max_neg: float = 0.0
	for i: int in range(n):
		var delayed: float = ring[r0] * one_minus_frac + ring[r1] * frac
		var next_val: float = 0.5 * (delayed + prev_delayed) * rho
		prev_delayed = delayed
		ring[write_idx] = next_val

		write_idx += 1
		if write_idx >= ring_len:
			write_idx = 0
		r0 += 1
		if r0 >= ring_len:
			r0 = 0
		r1 += 1
		if r1 >= ring_len:
			r1 = 0

		body_lp += body_lp_a * (next_val - body_lp)
		body_hp += body_hp_a * (body_lp - body_hp)

		var env: float = 1.0
		if i < fi:
			var u: float = float(i) * inv_fi
			env = u * u
		elif i >= fstart:
			var u: float = float(n - 1 - i) * inv_fo
			env = u * u

		var v: float = (body_lp - body_hp) * env
		buf[i] = v
		if v > max_pos:
			max_pos = v
		elif v < max_neg:
			max_neg = v

	var peak: float = max_pos if max_pos >= -max_neg else -max_neg
	return _encode_wav(buf, peak, false)


## Istanbul oud: fretless double-course pluck with gentle upward slide-in and warm nasal formant.
static func _voice_oud(hz: float, dur: float) -> AudioStreamWAV:
	var safe_dur: float = maxf(dur, 0.06)
	var safe_hz: float = clampf(hz, 80.0, MAX_PARTIAL_HZ * 0.4)
	var n: int = maxi(8, roundi(safe_dur * float(MIX_RATE)))
	var buf: PackedFloat32Array = PackedFloat32Array()
	buf.resize(n)

	var base_weights: Array[float] = [1.0, 0.56, 0.42, 0.24, 0.11]
	var gains: Array[float] = []
	for k: int in range(5):
		var fh: float = safe_hz * float(k + 1)
		var df_norm: float = (fh - 950.0) / 380.0
		var formant: float = 0.62 + 0.58 / (1.0 + df_norm * df_norm)
		gains.append(_harmonic_gain(fh, base_weights[k] * formant, 2600.0))

	var g1: float = gains[0]
	var g2: float = gains[1]
	var g3: float = gains[2]
	var g4: float = gains[3]
	var g5: float = gains[4]

	var d1: float = 4.2 / safe_dur
	var e1: float = 1.0
	var e2: float = 1.0
	var e3: float = 1.0
	var e4: float = 1.0
	var e5: float = 1.0
	var e1_mul: float = exp(-d1 * INV_RATE)
	var e2_mul: float = exp(-(d1 * 1.45) * INV_RATE)
	var e3_mul: float = exp(-(d1 * 2.0) * INV_RATE)
	var e4_mul: float = exp(-(d1 * 2.7) * INV_RATE)
	var e5_mul: float = exp(-(d1 * 3.5) * INV_RATE)

	var slide: float = 1.0
	var slide_mul: float = exp(-INV_RATE / 0.018)

	var seed_val: int = 0x4F554400 ^ roundi(safe_hz * 100.0)
	var rng: int = _init_rng(seed_val)
	var a_lp: float = 1.0 - exp(-TAU * 1900.0 * INV_RATE)
	var a_hp: float = 1.0 - exp(-TAU * 450.0 * INV_RATE)
	var lp1: float = 0.0
	var lp2: float = 0.0
	var lp3: float = 0.0
	var hp: float = 0.0
	var pick_env: float = 1.0
	var pick_mul: float = exp(-INV_RATE / 0.012)

	var fi: int = mini(n >> 2, roundi(0.011 * float(MIX_RATE)))
	var fo: int = mini(n >> 2, roundi(0.024 * float(MIX_RATE)))
	var fstart: int = n - fo
	var inv_fi: float = 1.0 / float(maxi(1, fi))
	var inv_fo: float = 1.0 / float(maxi(1, fo))

	var phase_a: float = 0.0
	var phase_b: float = 0.0
	var max_pos: float = 0.0
	var max_neg: float = 0.0
	for i: int in range(n):
		rng = (rng * LCG_MUL + LCG_INC) & MASK_32
		var white: float = float(rng >> 8) * INV_HALF_24 - 1.0
		lp1 += a_lp * (white - lp1)
		lp2 += a_lp * (lp1 - lp2)
		lp3 += a_lp * (lp2 - lp3)
		hp += a_hp * (lp3 - hp)
		var pick: float = (lp3 - hp) * pick_env * 0.22
		pick_env *= pick_mul

		var cur_hz: float = safe_hz * (1.0 - 0.030 * slide)
		slide *= slide_mul

		var s1: float = sin(phase_a)
		var c1: float = cos(phase_a)
		var s2: float = 2.0 * s1 * c1
		var c2: float = 2.0 * c1 * c1 - 1.0
		var s3: float = s2 * c1 + c2 * s1
		var s4: float = 2.0 * s2 * c2
		var c4: float = 2.0 * c2 * c2 - 1.0
		var s5: float = s4 * c1 + c4 * s1

		var sb1: float = sin(phase_b)
		var cb1: float = cos(phase_b)
		var sb2: float = 2.0 * sb1 * cb1

		var course_a: float = g1 * e1 * s1 + g2 * e2 * s2 + g3 * e3 * s3 + g4 * e4 * s4 + g5 * e5 * s5
		var course_b: float = 0.28 * (g1 * e1 * sb1 + 0.45 * g2 * e2 * sb2)

		e1 *= e1_mul
		e2 *= e2_mul
		e3 *= e3_mul
		e4 *= e4_mul
		e5 *= e5_mul

		var env: float = 1.0
		if i < fi:
			var u: float = float(i) * inv_fi
			env = u * u
		elif i >= fstart:
			var u: float = float(n - 1 - i) * inv_fo
			env = u * u

		var v: float = (course_a + course_b + pick) * env
		buf[i] = v
		if v > max_pos:
			max_pos = v
		elif v < max_neg:
			max_neg = v

		var step_rad: float = TAU * cur_hz * INV_RATE
		phase_a += step_rad
		phase_b += step_rad * 1.0032

	var peak: float = max_pos if max_pos >= -max_neg else -max_neg
	return _encode_wav(buf, peak, false)


## Kyoto koto: bright silk-string pluck with string-tension pitch snap and subtle oshide bend.
static func _voice_koto(hz: float, dur: float) -> AudioStreamWAV:
	var safe_dur: float = maxf(dur, 0.06)
	var safe_hz: float = clampf(hz, 90.0, MAX_PARTIAL_HZ * 0.4)
	var n: int = maxi(8, roundi(safe_dur * float(MIX_RATE)))
	var buf: PackedFloat32Array = PackedFloat32Array()
	buf.resize(n)

	var g1: float = 1.0
	var g2: float = _harmonic_gain(safe_hz * 2.0, 0.52, 2900.0)
	var g3: float = _harmonic_gain(safe_hz * 3.0, 0.34, 2900.0)
	var g4: float = _harmonic_gain(safe_hz * 4.0, 0.18, 2900.0)
	var g5: float = _harmonic_gain(safe_hz * 5.0, 0.09, 2900.0)

	var d1: float = 4.4 / safe_dur
	var e1: float = 1.0
	var e2: float = 1.0
	var e3: float = 1.0
	var e4: float = 1.0
	var e5: float = 1.0
	var e1_mul: float = exp(-d1 * INV_RATE)
	var e2_mul: float = exp(-(d1 * 1.5) * INV_RATE)
	var e3_mul: float = exp(-(d1 * 2.2) * INV_RATE)
	var e4_mul: float = exp(-(d1 * 3.1) * INV_RATE)
	var e5_mul: float = exp(-(d1 * 4.2) * INV_RATE)

	var snap: float = 1.0
	var snap_mul: float = exp(-INV_RATE / 0.014)
	var do_bend: bool = safe_dur >= 0.30
	var inv_span: float = 1.0 / float(n - 1)

	var seed_val: int = 0x4B4F5400 ^ roundi(safe_hz * 100.0)
	var rng: int = _init_rng(seed_val)
	var a_lp: float = 1.0 - exp(-TAU * 2300.0 * INV_RATE)
	var a_hp: float = 1.0 - exp(-TAU * 700.0 * INV_RATE)
	var lp1: float = 0.0
	var lp2: float = 0.0
	var lp3: float = 0.0
	var hp: float = 0.0
	var pick_env: float = 1.0
	var pick_mul: float = exp(-INV_RATE / 0.009)

	var fi: int = mini(n >> 2, roundi(0.011 * float(MIX_RATE)))
	var fo: int = mini(n >> 2, roundi(0.024 * float(MIX_RATE)))
	var fstart: int = n - fo
	var inv_fi: float = 1.0 / float(maxi(1, fi))
	var inv_fo: float = 1.0 / float(maxi(1, fo))

	var phase: float = 0.0
	var max_pos: float = 0.0
	var max_neg: float = 0.0
	for i: int in range(n):
		rng = (rng * LCG_MUL + LCG_INC) & MASK_32
		var white: float = float(rng >> 8) * INV_HALF_24 - 1.0
		lp1 += a_lp * (white - lp1)
		lp2 += a_lp * (lp1 - lp2)
		lp3 += a_lp * (lp2 - lp3)
		hp += a_hp * (lp3 - hp)
		var pick: float = (lp3 - hp) * pick_env * 0.24
		pick_env *= pick_mul

		var bend: float = 0.0
		if do_bend:
			var t_norm: float = float(i) * inv_span
			if t_norm > 0.10 and t_norm < 0.44:
				var u_b: float = (t_norm - 0.10) / 0.34
				var arch: float = 4.0 * u_b * (1.0 - u_b)
				bend = 0.012 * arch * arch

		var cur_hz: float = safe_hz * (1.0 + 0.022 * snap + bend)
		snap *= snap_mul

		var s1: float = sin(phase)
		var c1: float = cos(phase)
		var s2: float = 2.0 * s1 * c1
		var c2: float = 2.0 * c1 * c1 - 1.0
		var s3: float = s2 * c1 + c2 * s1
		var s4: float = 2.0 * s2 * c2
		var c4: float = 2.0 * c2 * c2 - 1.0
		var s5: float = s4 * c1 + c4 * s1

		var body: float = g1 * e1 * s1 + g2 * e2 * s2 + g3 * e3 * s3 + g4 * e4 * s4 + g5 * e5 * s5
		e1 *= e1_mul
		e2 *= e2_mul
		e3 *= e3_mul
		e4 *= e4_mul
		e5 *= e5_mul

		var env: float = 1.0
		if i < fi:
			var u: float = float(i) * inv_fi
			env = u * u
		elif i >= fstart:
			var u: float = float(n - 1 - i) * inv_fo
			env = u * u

		var v: float = (body + pick) * env
		buf[i] = v
		if v > max_pos:
			max_pos = v
		elif v < max_neg:
			max_neg = v

		phase += TAU * cur_hz * INV_RATE

	var peak: float = max_pos if max_pos >= -max_neg else -max_neg
	return _encode_wav(buf, peak, false)


## Seamless ambience loop (LOOP_FORWARD, loop_begin 0, loop_end = sample count):
## &"rain" (filtered noise + random drops), &"fire" (brown noise + crackles), &"wind" (slow filtered noise),
## &"birds" (sparse soft chirps over airy bed), &"waves" (slow swells), &"harbour" (distant gulls + low ferry horn).
static func ambience(kind: StringName, dur: float = 4.0) -> AudioStreamWAV:
	var safe_dur: float = maxf(dur, 0.5)
	var n: int = maxi(64, roundi(safe_dur * float(MIX_RATE)))
	var xfade: int = clampi(roundi(minf(0.5, safe_dur * 0.25) * float(MIX_RATE)), 16, n >> 1)
	var total: int = n + xfade

	var raw: PackedFloat32Array
	if kind == &"rain":
		raw = _ambience_rain(n, total)
	elif kind == &"fire":
		raw = _ambience_fire(n, total)
	elif kind == &"birds":
		raw = _ambience_birds(n, total, xfade)
	elif kind == &"waves":
		raw = _ambience_waves(n, total)
	elif kind == &"harbour":
		raw = _ambience_harbour(n, total, xfade)
	else:
		raw = _ambience_wind(n, total)

	# Equal-power crossfade of tail [n .. n + xfade - 1] into head [0 .. xfade - 1].
	# Sample 0 becomes raw[n], continuing directly from raw[n - 1] with no seam click.
	var dtheta: float = (PI * 0.5) / float(xfade)
	var dc: float = cos(dtheta)
	var ds: float = sin(dtheta)
	var c: float = 1.0
	var s: float = 0.0
	for i: int in range(xfade):
		raw[i] = raw[n + i] * c + raw[i] * s
		var nc: float = c * dc - s * ds
		s = s * dc + c * ds
		c = nc
	raw.resize(n)

	return _to_wav(raw, true)


static func _ambience_rain(n: int, total: int) -> PackedFloat32Array:
	var raw: PackedFloat32Array = PackedFloat32Array()
	raw.resize(total)
	var rng: int = _init_rng(0x5241494E)
	var a_lp1: float = 1.0 - exp(-TAU * 900.0 * INV_RATE)
	var a_lp2: float = 1.0 - exp(-TAU * 1250.0 * INV_RATE)
	var a_hp: float = 1.0 - exp(-TAU * 160.0 * INV_RATE)
	var lp1: float = 0.0
	var lp2: float = 0.0
	var hp: float = 0.0

	for _w: int in range(256):
		rng = (rng * LCG_MUL + LCG_INC) & MASK_32
		var w0: float = float(rng >> 8) * INV_HALF_24 - 1.0
		lp1 += a_lp1 * (w0 - lp1)
		lp2 += a_lp2 * (lp1 - lp2)
		hp += a_hp * (lp2 - hp)

	var max_pos: float = 0.0
	var max_neg: float = 0.0
	for i: int in range(total):
		rng = (rng * LCG_MUL + LCG_INC) & MASK_32
		var white: float = float(rng >> 8) * INV_HALF_24 - 1.0
		lp1 += a_lp1 * (white - lp1)
		lp2 += a_lp2 * (lp1 - lp2)
		hp += a_hp * (lp2 - hp)
		var v: float = lp2 - hp
		raw[i] = v
		if v > max_pos:
			max_pos = v
		elif v < max_neg:
			max_neg = v

	var bed_peak: float = max_pos if max_pos >= -max_neg else -max_neg
	if bed_peak < 1e-6:
		return raw

	var drop_count: int = maxi(4, roundi(float(total) * INV_RATE * 7.5))
	var guard_lo: int = n - 900
	var guard_hi: int = n + 300
	var start_limit: int = maxi(1, total - 700)
	for _d: int in range(drop_count):
		rng = (rng * LCG_MUL + LCG_INC) & MASK_32
		var start: int = rng % start_limit
		if start >= guard_lo and start <= guard_hi:
			continue
		rng = (rng * LCG_MUL + LCG_INC) & MASK_32
		var drop_hz: float = 780.0 + float(rng >> 8) * (760.0 * INV_24)
		rng = (rng * LCG_MUL + LCG_INC) & MASK_32
		var drop_amp: float = bed_peak * (0.35 + float(rng >> 8) * (0.55 * INV_24))
		var drop_len: int = mini(660, total - start)
		var wd: float = TAU * drop_hz * INV_RATE
		var rd: float = exp(-110.0 * INV_RATE)
		var ad: float = 2.0 * rd * cos(wd)
		var bd: float = rd * rd
		var y0: float = 0.0
		var y1: float = drop_amp * rd * sin(wd)
		var att_d: int = mini(44, drop_len >> 2)
		var inv_ad: float = 1.0 / float(maxi(1, att_d))
		for k: int in range(drop_len):
			var env_d: float = float(k) * inv_ad if k < att_d else 1.0
			raw[start + k] += y0 * env_d
			var ny: float = ad * y1 - bd * y0
			y0 = y1
			y1 = ny

	return raw


static func _ambience_fire(n: int, total: int) -> PackedFloat32Array:
	var raw: PackedFloat32Array = PackedFloat32Array()
	raw.resize(total)
	var rng: int = _init_rng(0x46495245)
	# Cascaded filters: m1 (500 Hz warmth) -> b1 (145 Hz brown-ish rumble) -> hp (40 Hz DC cut)
	var a_m1: float = 1.0 - exp(-TAU * 500.0 * INV_RATE)
	var a_b1: float = 1.0 - exp(-TAU * 145.0 * INV_RATE)
	var a_hp: float = 1.0 - exp(-TAU * 40.0 * INV_RATE)
	var m1: float = 0.0
	var b1: float = 0.0
	var hp: float = 0.0

	var w_l1: float = TAU * 3.0 / float(n)
	var a_l1: float = 2.0 * cos(w_l1)
	var l1_0: float = 0.0
	var l1_1: float = sin(w_l1)

	for _w: int in range(256):
		rng = (rng * LCG_MUL + LCG_INC) & MASK_32
		var w0: float = float(rng >> 8) * INV_HALF_24 - 1.0
		m1 += a_m1 * (w0 - m1)
		b1 += a_b1 * (m1 - b1)
		hp += a_hp * (b1 - hp)

	var max_pos: float = 0.0
	var max_neg: float = 0.0
	for i: int in range(total):
		rng = (rng * LCG_MUL + LCG_INC) & MASK_32
		var white: float = float(rng >> 8) * INV_HALF_24 - 1.0
		m1 += a_m1 * (white - m1)
		b1 += a_b1 * (m1 - b1)
		hp += a_hp * (b1 - hp)

		var flicker: float = 0.68 + 0.32 * l1_0
		var v: float = (b1 - hp) * 1.45 + (m1 - b1) * 0.32 * flicker
		raw[i] = v
		if v > max_pos:
			max_pos = v
		elif v < max_neg:
			max_neg = v

		var nl1: float = a_l1 * l1_1 - l1_0
		l1_0 = l1_1
		l1_1 = nl1

	var bed_peak: float = max_pos if max_pos >= -max_neg else -max_neg
	if bed_peak < 1e-6:
		return raw

	var crackle_count: int = maxi(4, roundi(float(total) * INV_RATE * 6.5))
	var guard_lo: int = n - 700
	var guard_hi: int = n + 300
	var start_limit: int = maxi(1, total - 500)
	for _c: int in range(crackle_count):
		rng = (rng * LCG_MUL + LCG_INC) & MASK_32
		var start: int = rng % start_limit
		if start >= guard_lo and start <= guard_hi:
			continue
		rng = (rng * LCG_MUL + LCG_INC) & MASK_32
		var clen: int = mini(160 + (rng % 260), total - start)
		rng = (rng * LCG_MUL + LCG_INC) & MASK_32
		var c_hz: float = 1100.0 + float(rng >> 8) * (900.0 * INV_24)
		var c_alpha: float = 1.0 - exp(-TAU * c_hz * INV_RATE)
		rng = (rng * LCG_MUL + LCG_INC) & MASK_32
		var c_amp: float = bed_peak * (0.65 + float(rng >> 8) * (0.70 * INV_24))
		var clp: float = 0.0
		var inv_cl: float = 1.0 / float(maxi(1, clen - 1))
		for k: int in range(clen):
			rng = (rng * LCG_MUL + LCG_INC) & MASK_32
			var cw: float = float(rng >> 8) * INV_HALF_24 - 1.0
			clp += c_alpha * (cw - clp)
			var u: float = float(k) * inv_cl
			var env_c: float = 4.0 * u * (1.0 - u)
			raw[start + k] += clp * c_amp * (env_c * env_c)

	return raw


static func _ambience_wind(n: int, total: int) -> PackedFloat32Array:
	var raw: PackedFloat32Array = PackedFloat32Array()
	raw.resize(total)
	var rng: int = _init_rng(0x57494E44)
	var a_lo: float = 1.0 - exp(-TAU * 160.0 * INV_RATE)
	var a_hi: float = 1.0 - exp(-TAU * 460.0 * INV_RATE)
	var a_mid: float = 0.5 * (a_lo + a_hi)
	var a_span: float = 0.5 * (a_hi - a_lo)
	var a_hp: float = 1.0 - exp(-TAU * 55.0 * INV_RATE)

	var w_l1: float = TAU * 1.0 / float(n)
	var a_l1: float = 2.0 * cos(w_l1)
	var l1_0: float = 0.0
	var l1_1: float = sin(w_l1)

	var w_l2: float = TAU * 2.0 / float(n)
	var a_l2: float = 2.0 * cos(w_l2)
	var l2_0: float = 0.0
	var l2_1: float = sin(w_l2)

	var lp1: float = 0.0
	var lp2: float = 0.0
	var hp: float = 0.0
	for _w: int in range(256):
		rng = (rng * LCG_MUL + LCG_INC) & MASK_32
		var w0: float = float(rng >> 8) * INV_HALF_24 - 1.0
		lp1 += a_mid * (w0 - lp1)
		lp2 += a_mid * (lp1 - lp2)
		hp += a_hp * (lp2 - hp)

	for i: int in range(total):
		rng = (rng * LCG_MUL + LCG_INC) & MASK_32
		var white: float = float(rng >> 8) * INV_HALF_24 - 1.0
		var sweep: float = 0.7 * l1_0 + 0.3 * l2_0
		var alpha: float = a_mid + a_span * sweep
		lp1 += alpha * (white - lp1)
		lp2 += alpha * (lp1 - lp2)
		hp += a_hp * (lp2 - hp)
		var gust: float = 0.78 + 0.22 * sweep
		raw[i] = (lp2 - hp) * gust

		var nl1: float = a_l1 * l1_1 - l1_0
		l1_0 = l1_1
		l1_1 = nl1
		var nl2: float = a_l2 * l2_1 - l2_0
		l2_0 = l2_1
		l2_1 = nl2

	return raw


static func _ambience_birds(n: int, total: int, xfade: int) -> PackedFloat32Array:
	var raw: PackedFloat32Array = PackedFloat32Array()
	raw.resize(total)
	var rng: int = _init_rng(0x42495244)
	# Quiet, hiss-free airy garden breeze (3-pole LP at 620 Hz minus 140 Hz HP).
	var a_lp: float = 1.0 - exp(-TAU * 620.0 * INV_RATE)
	var a_hp: float = 1.0 - exp(-TAU * 140.0 * INV_RATE)
	var lp1: float = 0.0
	var lp2: float = 0.0
	var lp3: float = 0.0
	var hp: float = 0.0

	var w_l1: float = TAU * 1.0 / float(n)
	var a_l1: float = 2.0 * cos(w_l1)
	var l1_0: float = 0.0
	var l1_1: float = sin(w_l1)

	for _w: int in range(256):
		rng = (rng * LCG_MUL + LCG_INC) & MASK_32
		var w0: float = float(rng >> 8) * INV_HALF_24 - 1.0
		lp1 += a_lp * (w0 - lp1)
		lp2 += a_lp * (lp1 - lp2)
		lp3 += a_lp * (lp2 - lp3)
		hp += a_hp * (lp3 - hp)

	var max_pos: float = 0.0
	var max_neg: float = 0.0
	for i: int in range(total):
		rng = (rng * LCG_MUL + LCG_INC) & MASK_32
		var white: float = float(rng >> 8) * INV_HALF_24 - 1.0
		lp1 += a_lp * (white - lp1)
		lp2 += a_lp * (lp1 - lp2)
		lp3 += a_lp * (lp2 - lp3)
		hp += a_hp * (lp3 - hp)
		var v: float = (lp3 - hp) * (0.82 + 0.18 * l1_0)
		raw[i] = v
		if v > max_pos:
			max_pos = v
		elif v < max_neg:
			max_neg = v
		var nl1: float = a_l1 * l1_1 - l1_0
		l1_0 = l1_1
		l1_1 = nl1

	var bed_peak: float = max_pos if max_pos >= -max_neg else -max_neg
	if bed_peak < 1e-6:
		return raw

	# Sparse soft garden bird chirps placed strictly away from the loop crossfade seam.
	var span_start: int = xfade + 220
	var span_end: int = n - 220
	var span_len: int = span_end - span_start
	if span_len <= 2600:
		return raw

	# About one short phrase every two seconds, a little quieter than the breeze peaks (never piercing).
	var chirp_count: int = clampi(roundi(float(n) * INV_RATE * 0.45), 1, 8)
	var slot_len: int = maxi(1, int(floor(float(span_len) / float(chirp_count))))
	for c_idx: int in range(chirp_count):
		var slot_start: int = span_start + c_idx * slot_len
		var max_jitter: int = maxi(1, slot_len >> 2)
		rng = (rng * LCG_MUL + LCG_INC) & MASK_32
		var phrase_start: int = slot_start + (rng % max_jitter)

		rng = (rng * LCG_MUL + LCG_INC) & MASK_32
		var syllables: int = 2 if (rng & 1) == 0 else 1
		rng = (rng * LCG_MUL + LCG_INC) & MASK_32
		var base_hz: float = 1400.0 + float(rng >> 8) * (600.0 * INV_24)
		rng = (rng * LCG_MUL + LCG_INC) & MASK_32
		var amp: float = bed_peak * (0.55 + float(rng >> 8) * (0.30 * INV_24))

		var cur_start: int = phrase_start
		for syl: int in range(syllables):
			rng = (rng * LCG_MUL + LCG_INC) & MASK_32
			var syl_len: int = roundi((0.085 + float(rng >> 8) * (0.040 * INV_24)) * float(MIX_RATE))
			if cur_start + syl_len >= span_end:
				break
			var f_a: float = base_hz * (1.0 if syl == 0 else 1.08)
			var f_b: float = minf(f_a * (1.16 if syl == 0 else 0.92), 2400.0)
			var inv_s: float = 1.0 / float(maxi(1, syl_len - 1))
			var ph: float = 0.0
			var syl_amp: float = amp * (1.0 if syl == 0 else 0.82)
			for k: int in range(syl_len):
				var u: float = float(k) * inv_s
				var glide: float = u * u * (3.0 - 2.0 * u)
				var f_cur: float = f_a + (f_b - f_a) * glide
				var env_c: float = 4.0 * u * (1.0 - u)
				var s1: float = sin(ph)
				raw[cur_start + k] += s1 * syl_amp * (env_c * env_c)
				ph += TAU * f_cur * INV_RATE
			cur_start += syl_len + roundi(0.055 * float(MIX_RATE))

	return raw


static func _ambience_waves(n: int, total: int) -> PackedFloat32Array:
	var raw: PackedFloat32Array = PackedFloat32Array()
	raw.resize(total)
	var rng: int = _init_rng(0x57415645)

	# 3-pole low-passed surf with slow periodic swell (1 full tide cycle + soft 2nd ripple per loop).
	var a_lo: float = 1.0 - exp(-TAU * 220.0 * INV_RATE)
	var a_hi: float = 1.0 - exp(-TAU * 920.0 * INV_RATE)
	var a_hp: float = 1.0 - exp(-TAU * 95.0 * INV_RATE)
	var a_under: float = 1.0 - exp(-TAU * 260.0 * INV_RATE)
	var a_uhp: float = 1.0 - exp(-TAU * 85.0 * INV_RATE)

	var w_l1: float = TAU * 1.0 / float(n)
	var a_l1: float = 2.0 * cos(w_l1)
	var l1_0: float = 0.0
	var l1_1: float = sin(w_l1)
	var c1_0: float = 1.0
	var c1_1: float = cos(w_l1)

	var w_l2: float = TAU * 2.0 / float(n)
	var a_l2: float = 2.0 * cos(w_l2)
	var l2_0: float = 0.0
	var l2_1: float = sin(w_l2)

	var lp1: float = 0.0
	var lp2: float = 0.0
	var lp3: float = 0.0
	var hp: float = 0.0
	var u1: float = 0.0
	var u2: float = 0.0
	var uhp: float = 0.0
	var a_mid: float = 0.5 * (a_lo + a_hi)

	for _w: int in range(256):
		rng = (rng * LCG_MUL + LCG_INC) & MASK_32
		var w0: float = float(rng >> 8) * INV_HALF_24 - 1.0
		lp1 += a_mid * (w0 - lp1)
		lp2 += a_mid * (lp1 - lp2)
		lp3 += a_mid * (lp2 - lp3)
		hp += a_hp * (lp3 - hp)
		u1 += a_under * (w0 - u1)
		u2 += a_under * (u1 - u2)
		uhp += a_uhp * (u2 - uhp)

	for i: int in range(total):
		rng = (rng * LCG_MUL + LCG_INC) & MASK_32
		var white: float = float(rng >> 8) * INV_HALF_24 - 1.0
		var swell_raw: float = clampf(0.5 + 0.42 * l1_0 + 0.08 * l2_0, 0.0, 1.0)
		var swell: float = swell_raw * swell_raw * (3.0 - 2.0 * swell_raw)
		var alpha: float = a_lo + (a_hi - a_lo) * swell

		lp1 += alpha * (white - lp1)
		lp2 += alpha * (lp1 - lp2)
		lp3 += alpha * (lp2 - lp3)
		hp += a_hp * (lp3 - hp)

		u1 += a_under * (white - u1)
		u2 += a_under * (u1 - u2)
		uhp += a_uhp * (u2 - uhp)

		var surf_gain: float = 0.36 + 0.64 * swell
		var under_gain: float = 0.42 + 0.22 * (0.5 - 0.5 * c1_0)
		raw[i] = (lp3 - hp) * surf_gain + (u2 - uhp) * under_gain

		var nl1: float = a_l1 * l1_1 - l1_0
		l1_0 = l1_1
		l1_1 = nl1
		var nc1: float = a_l1 * c1_1 - c1_0
		c1_0 = c1_1
		c1_1 = nc1
		var nl2: float = a_l2 * l2_1 - l2_0
		l2_0 = l2_1
		l2_1 = nl2

	return raw


static func _ambience_harbour(n: int, total: int, xfade: int) -> PackedFloat32Array:
	var raw: PackedFloat32Array = PackedFloat32Array()
	raw.resize(total)
	var rng: int = _init_rng(0x48415242)

	# Gentle Bosphorus water & breeze bed (3-pole LP 300-540 Hz, HP 110 Hz).
	var a_lo: float = 1.0 - exp(-TAU * 300.0 * INV_RATE)
	var a_hi: float = 1.0 - exp(-TAU * 540.0 * INV_RATE)
	var a_mid: float = 0.5 * (a_lo + a_hi)
	var a_span: float = 0.5 * (a_hi - a_lo)
	var a_hp: float = 1.0 - exp(-TAU * 110.0 * INV_RATE)

	var w_l1: float = TAU * 1.0 / float(n)
	var a_l1: float = 2.0 * cos(w_l1)
	var l1_0: float = 0.0
	var l1_1: float = sin(w_l1)

	var lp1: float = 0.0
	var lp2: float = 0.0
	var lp3: float = 0.0
	var hp: float = 0.0
	for _w: int in range(256):
		rng = (rng * LCG_MUL + LCG_INC) & MASK_32
		var w0: float = float(rng >> 8) * INV_HALF_24 - 1.0
		lp1 += a_mid * (w0 - lp1)
		lp2 += a_mid * (lp1 - lp2)
		lp3 += a_mid * (lp2 - lp3)
		hp += a_hp * (lp3 - hp)

	var max_pos: float = 0.0
	var max_neg: float = 0.0
	for i: int in range(total):
		rng = (rng * LCG_MUL + LCG_INC) & MASK_32
		var white: float = float(rng >> 8) * INV_HALF_24 - 1.0
		var alpha: float = a_mid + a_span * l1_0
		lp1 += alpha * (white - lp1)
		lp2 += alpha * (lp1 - lp2)
		lp3 += alpha * (lp2 - lp3)
		hp += a_hp * (lp3 - hp)
		var v: float = (lp3 - hp) * (0.85 + 0.15 * l1_0)
		raw[i] = v
		if v > max_pos:
			max_pos = v
		elif v < max_neg:
			max_neg = v
		var nl1: float = a_l1 * l1_1 - l1_0
		l1_0 = l1_1
		l1_1 = nl1

	var bed_peak: float = max_pos if max_pos >= -max_neg else -max_neg
	if bed_peak < 1e-6:
		return raw

	var span_start: int = xfade + 220
	var span_end: int = n - 220
	var span_len: int = span_end - span_start
	if span_len <= 4400:
		return raw

	# Soft distant gulls (1-2 lazy downward cries, mellowed through a low-pass).
	var gull_count: int = 2 if span_len >= 35000 else 1
	var gull_a_lp: float = 1.0 - exp(-TAU * 2000.0 * INV_RATE)
	for g_idx: int in range(gull_count):
		var g_len: int = mini(roundi((0.36 + 0.05 * float(g_idx)) * float(MIX_RATE)), span_len >> 2)
		var g_start: int = span_start + roundi(float(span_len) * (0.12 if g_idx == 0 else 0.72))
		if g_start + g_len >= span_end:
			continue
		var f_lo: float = 1340.0 if g_idx == 0 else 1440.0
		var f_peak: float = 1820.0 if g_idx == 0 else 1920.0
		var f_end: float = 1160.0 if g_idx == 0 else 1240.0
		var g_amp: float = bed_peak * (0.80 if g_idx == 0 else 0.65)
		var inv_g: float = 1.0 / float(maxi(1, g_len - 1))
		var ph: float = 0.0
		var glp: float = 0.0
		for k: int in range(g_len):
			var u: float = float(k) * inv_g
			var cur_hz: float
			if u < 0.28:
				var r_u: float = u / 0.28
				cur_hz = f_lo + (f_peak - f_lo) * (r_u * (2.0 - r_u))
			else:
				var d_u: float = (u - 0.28) / 0.72
				cur_hz = f_peak + (f_end - f_peak) * (d_u * d_u)
			var s1: float = sin(ph)
			var c1: float = cos(ph)
			var sig: float = s1 + 0.14 * (2.0 * s1 * c1)
			glp += gull_a_lp * (sig - glp)
			var env_g: float = 4.0 * u * (1.0 - u)
			raw[g_start + k] += glp * g_amp * env_g
			ph += TAU * cur_hz * INV_RATE

	# One distant warm Bosphorus ferry horn near the centre of the loop.
	var horn_len: int = mini(roundi(1.05 * float(MIX_RATE)), span_len >> 1)
	var horn_start: int = span_start + roundi(float(span_len) * 0.34)
	if horn_len >= 4400 and horn_start + horn_len < span_end:
		var h_att: int = maxi(1, roundi(float(horn_len) * 0.25))
		var h_rel: int = maxi(1, roundi(float(horn_len) * 0.34))
		var h_rel_start: int = horn_len - h_rel
		var inv_ha: float = 1.0 / float(h_att)
		var inv_hr: float = 1.0 / float(h_rel)
		var h_amp: float = bed_peak * 0.95
		var horn_lp_a: float = 1.0 - exp(-TAU * 780.0 * INV_RATE)
		var hlp1: float = 0.0
		var hlp2: float = 0.0
		var ph1: float = 0.0
		var ph2: float = 0.0
		var step1: float = TAU * 182.0 * INV_RATE
		var step2: float = TAU * 183.4 * INV_RATE
		for k: int in range(horn_len):
			var s1: float = sin(ph1)
			var c1: float = cos(ph1)
			var s2: float = 2.0 * s1 * c1
			var c2: float = 2.0 * c1 * c1 - 1.0
			var s3: float = s2 * c1 + c2 * s1
			var s4: float = 2.0 * s2 * c2
			var horn_raw: float = s1 + 0.55 * s2 + 0.28 * s3 + 0.12 * s4 + 0.30 * sin(ph2)
			hlp1 += horn_lp_a * (horn_raw - hlp1)
			hlp2 += horn_lp_a * (hlp1 - hlp2)

			var env_h: float = 1.0
			if k < h_att:
				var u: float = float(k) * inv_ha
				env_h = u * u * (3.0 - 2.0 * u)
			elif k >= h_rel_start:
				var u: float = float(horn_len - 1 - k) * inv_hr
				env_h = u * u * (3.0 - 2.0 * u)

			raw[horn_start + k] += hlp2 * h_amp * env_h
			ph1 += step1
			ph2 += step2

	return raw


static func _init_rng(raw_seed: int) -> int:
	var s: int = (raw_seed ^ 0x9E3779B9) & MASK_32
	s = (s * LCG_MUL + LCG_INC) & MASK_32
	s = (s ^ (s >> 16)) & MASK_32
	s = (s * LCG_MUL + LCG_INC) & MASK_32
	return s


static func _to_wav(buf: PackedFloat32Array, loop: bool) -> AudioStreamWAV:
	var max_pos: float = 0.0
	var max_neg: float = 0.0
	for x: float in buf:
		if x > max_pos:
			max_pos = x
		elif x < max_neg:
			max_neg = x
	var peak: float = max_pos if max_pos >= -max_neg else -max_neg
	return _encode_wav(buf, peak, loop)


static func _encode_wav(buf: PackedFloat32Array, peak: float, loop: bool) -> AudioStreamWAV:
	var n: int = buf.size()
	var bytes: PackedByteArray = PackedByteArray()
	bytes.resize(n << 1)
	if peak > 1e-9:
		var scale: float = TARGET_PEAK_S16 / peak
		var j: int = 0
		for x: float in buf:
			bytes.encode_s16(j, int(x * scale))
			j += 2
	else:
		bytes.fill(0)

	var stream: AudioStreamWAV = AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = MIX_RATE
	stream.stereo = false
	stream.data = bytes
	if loop:
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		stream.loop_begin = 0
		stream.loop_end = n
	else:
		stream.loop_mode = AudioStreamWAV.LOOP_DISABLED
		stream.loop_begin = 0
		stream.loop_end = 0
	return stream
