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


## Seamless ambience loop (LOOP_FORWARD, loop_begin 0, loop_end = sample count):
## &"rain" (filtered noise + random drops), &"fire" (brown noise + crackles), &"wind" (slow filtered noise).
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
