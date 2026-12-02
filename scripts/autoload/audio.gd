extends Node

## Day 11 Audio autoload ("Audio"): procedural SFX voice pool with lazy variant caching,
## deterministic per-room generative lullaby scheduler, seamless room ambience loops,
## bus creation and settings-driven volume/mute mapping, night attenuation, and headless safety.

const SynthScript = preload("res://scripts/audio/synth.gd")
const SaveManagerScript = preload("res://scripts/autoload/save_manager.gd")
const PaletteScript = preload("res://scripts/autoload/palette.gd")
const RoomThemeScript = preload("res://scripts/core/room_theme.gd")

signal music_changed

const BUS_MASTER: StringName = &"Master"
const BUS_MUSIC: StringName = &"Music"
const BUS_SFX: StringName = &"SFX"
const BUS_AMBIENT: StringName = &"Ambient"

const MAX_SFX_VOICES: int = 8
const PAD_VOICES_PER_CHORD: int = 2
const PAD_PLAYER_COUNT: int = 4
const MELODY_PLAYER_COUNT: int = 3
const STRUM_VOICES_PER_CHORD: int = 3
const STRUM_PLAYER_COUNT: int = 6

const DEFAULT_MUSIC_VOLUME: float = 0.8
const DEFAULT_SFX_VOLUME: float = 1.0
const DEFAULT_AMBIENT_VOLUME: float = 0.7
const MUTE_THRESHOLD: float = 0.0001
const MUTE_DB: float = -80.0
const NIGHT_SFX_OFFSET_DB: float = -3.0

const SFX_PITCH_JITTER: float = 0.03
const SFX_VOLUME_JITTER_DB: float = 1.5
const DRAG_TICK_BASE_STEP: int = 3

const DAY_BPM: float = 76.0
const NIGHT_BPM: float = 64.0
const BEATS_PER_CHORD: int = 4
const PAD_DURATION_SEC: float = 3.8
const PAD_VOLUME_DB: float = -12.0
const MELODY_DURATION_SEC: float = 0.55
const MELODY_BRIGHTNESS: float = 0.35
const MELODY_DAY_VOLUME_DB: float = -9.0
const MELODY_NIGHT_VOLUME_DB: float = -11.0
const MELODY_MAX_STEP: int = 7
const MAX_SILENT_BEATS: int = 4
const MUSIC_HISTORY_LIMIT: int = 128

const GUITAR_MELODY_DURATION_SEC: float = 0.90
const GUITAR_CHORD_DURATION_SEC: float = 1.80
const GUITAR_CHORD_DAY_VOLUME_DB: float = -12.0
const GUITAR_CHORD_NIGHT_VOLUME_DB: float = -13.5
const STRUM_DAY_DELAY_SEC: float = 0.036
const STRUM_NIGHT_DELAY_SEC: float = 0.042
const PERC_SPOON_PROB: float = 0.3
const PERC_SPOON_DAY_VOLUME_DB: float = -18.0
const PERC_SPOON_NIGHT_VOLUME_DB: float = -20.0
const PERC_SPOON_BEAT0_HZ: float = 2380.0
const PERC_SPOON_BEAT2_HZ: float = 2620.0

const AMBIENCE_DURATION_SEC: float = 4.0
const AMBIENCE_VOLUME_DB: float = -6.0

const SFX_IDS: Array[StringName] = [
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
]

const AMBIENCE_KINDS: Array[StringName] = [
	&"rain",
	&"fire",
	&"wind",
]

# Warm I-vi-IV-V chord voicings in C major (174-392 Hz so phone speakers reproduce them clearly).
const CHORD_FREQS: Array = [
	[261.63, 392.00], # 0: I  (C4 + G4)
	[220.00, 329.63], # 1: vi (A3 + E4)
	[174.61, 261.63], # 2: IV (F3 + C4)
	[196.00, 293.66], # 3: V  (G3 + D4)
]

const PROGRESSIONS: Array = [
	[0, 1, 2, 3], # I - vi - IV - V
	[0, 2, 1, 3], # I - IV - vi - V
	[1, 2, 0, 3], # vi - IV - I - V
	[0, 1, 3, 2], # I - vi - V - IV
]

const BEAT_MELODY_PROBS: Array[float] = [0.75, 0.35, 0.65, 0.35]
const WALK_DELTAS: Array[int] = [-2, -1, -1, 0, 1, 1, 2]

var _sfx_players: Array[AudioStreamPlayer] = []
var _sfx_voice_cursor: int = 0
var _sfx_cache: Dictionary = {}                 # StringName -> Array[AudioStreamWAV]
var _sfx_rr_index: Dictionary[StringName, int] = {}
var _level_complete_chime: AudioStreamWAV = null
var _sfx_rng: RandomNumberGenerator = RandomNumberGenerator.new()

var _pad_players: Array[AudioStreamPlayer] = []
var _pad_pair_toggle: int = 0
var _pad_cache: Dictionary = {}                 # int (centi-Hz) -> AudioStreamWAV
var _melody_players: Array[AudioStreamPlayer] = []
var _melody_voice_cursor: int = 0
var _melody_cache: Dictionary = {}              # String ("<instrument>:<step>") -> AudioStreamWAV
var _strum_players: Array[AudioStreamPlayer] = []
var _strum_group_toggle: int = 0
var _guitar_chord_cache: Dictionary = {}        # int (centi-Hz) -> AudioStreamWAV
var _strum_timer: Timer = null
var _pending_strum: Array[AudioStreamPlayer] = []
var _perc_player: AudioStreamPlayer = null
var _perc_cache: Dictionary = {}                # int (centi-Hz) -> AudioStreamWAV
var _music_timer: Timer = null
var _music_fade_tween: Tween = null
var _music_enabled: bool = true
var _music_requested: bool = false
var _music_playing: bool = false
var _music_room: int = 0
var _music_night: bool = false
var _music_rng: RandomNumberGenerator = null
var _music_beat: int = 0
var _music_bar: int = 0
var _music_beat_in_bar: int = 0
var _music_melody_step: int = 2
var _music_beats_since_melody: int = 0
var _music_history: Array[Dictionary] = []

var _ambience_player: AudioStreamPlayer = null
var _ambience_cache: Dictionary = {}            # StringName -> AudioStreamWAV
var _ambience_kind: StringName = &""
var _ambience_playing: bool = false

var _players_built: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_sfx_rng.randomize()
	_ensure_buses()
	_build_players()
	_connect_palette()
	apply_settings()


func _exit_tree() -> void:
	_disconnect_palette()
	_kill_music_fade_tween()
	if _music_timer != null and is_instance_valid(_music_timer):
		_music_timer.stop()
	_stop_music_players_immediate()
	if _ambience_player != null and is_instance_valid(_ambience_player) and _ambience_player.playing:
		_ambience_player.stop()


# ---------------------------------------------------------------------------
# Public API (Day 11 contract)
# ---------------------------------------------------------------------------

func play_sfx(id: StringName, pitch_step: int = -1) -> void:
	if not SFX_IDS.has(id):
		push_warning("Audio: unknown SFX id '%s'." % String(id))
		return
	_ensure_buses()
	_build_players()

	var variants: Array = _get_sfx_variants(id)
	if variants.is_empty():
		return

	var rr: int = int(_sfx_rr_index.get(id, 0))
	var variant_idx: int = posmod(rr, variants.size())
	_sfx_rr_index[id] = (variant_idx + 1) % variants.size()

	var stream: AudioStreamWAV = variants[variant_idx] as AudioStreamWAV
	if stream == null:
		return

	var step_ratio: float = 1.0
	if pitch_step >= 0:
		var base_step: int = DRAG_TICK_BASE_STEP if id == &"drag_tick" else 0
		var base_hz: float = SynthScript.pentatonic_hz(base_step)
		var target_hz: float = SynthScript.pentatonic_hz(pitch_step)
		if base_hz > 0.0 and target_hz > 0.0:
			step_ratio = target_hz / base_hz

	var jitter_pitch: float = _sfx_rng.randf_range(1.0 - SFX_PITCH_JITTER, 1.0 + SFX_PITCH_JITTER)
	var final_pitch: float = clampf(step_ratio * jitter_pitch, 0.25, 4.0)
	var jitter_db: float = _sfx_rng.randf_range(-SFX_VOLUME_JITTER_DB, SFX_VOLUME_JITTER_DB)
	var final_db: float = _sfx_base_db(id) + jitter_db

	_play_on_sfx_pool(stream, final_pitch, final_db)

	if id == &"level_complete":
		var chime: AudioStreamWAV = _get_level_complete_chime()
		if chime != null:
			var chime_pitch: float = _sfx_rng.randf_range(0.985, 1.015)
			var chime_db: float = -7.0 + _sfx_rng.randf_range(-1.0, 1.0)
			_play_on_sfx_pool(chime, chime_pitch, chime_db)


func set_music_enabled(on: bool) -> void:
	if _music_enabled == on:
		return
	_music_enabled = on
	if not _music_enabled:
		if _music_playing:
			_music_playing = false
			if _music_timer != null and is_instance_valid(_music_timer):
				_music_timer.stop()
			_kill_music_fade_tween()
			_stop_music_players_immediate()
		music_changed.emit()
	else:
		if _music_requested and not _music_playing:
			_begin_music_playback()
		else:
			music_changed.emit()


func start_music(room_index: int = 0, night: bool = false) -> void:
	_ensure_buses()
	_build_players()

	var same_track: bool = _music_playing and _music_room == room_index and _music_night == night
	if same_track and _music_fade_tween == null:
		return

	_music_room = room_index
	_music_night = night
	_music_requested = true

	if not _music_enabled:
		return

	_begin_music_playback()


func stop_music(fade: float = 1.0) -> void:
	var was_playing: bool = _music_playing
	_music_requested = false
	_music_playing = false

	if _music_timer != null and is_instance_valid(_music_timer):
		_music_timer.stop()

	_cancel_pending_strum()
	_kill_music_fade_tween()

	var playing_nodes: Array[AudioStreamPlayer] = _active_music_players()
	if fade > 0.0 and not _is_headless() and is_inside_tree() and not playing_nodes.is_empty():
		_music_fade_tween = create_tween()
		_music_fade_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		_music_fade_tween.set_parallel(true)
		for p: AudioStreamPlayer in playing_nodes:
			_music_fade_tween.tween_property(p, "volume_db", MUTE_DB, fade)
		_music_fade_tween.chain().tween_callback(_on_music_fade_finished)
	else:
		_stop_music_players_immediate()

	if was_playing:
		music_changed.emit()


func start_ambience(kind: StringName) -> void:
	_ensure_buses()
	_build_players()

	if kind == &"":
		_ambience_kind = &""
		_ambience_playing = false
		if _ambience_player != null and is_instance_valid(_ambience_player) and _ambience_player.playing:
			_ambience_player.stop()
		return

	if not AMBIENCE_KINDS.has(kind):
		push_warning("Audio: unknown ambience kind '%s'." % String(kind))
		return

	if _ambience_playing and _ambience_kind == kind:
		return

	var stream: AudioStreamWAV = _get_ambience_stream(kind)
	if stream == null:
		return

	_ambience_kind = kind
	_ambience_playing = true
	_ambience_player.stream = stream
	_ambience_player.bus = BUS_AMBIENT
	_ambience_player.volume_db = AMBIENCE_VOLUME_DB
	_ambience_player.pitch_scale = 1.0
	if not _is_headless():
		_ambience_player.play()


func apply_settings() -> void:
	_ensure_buses()
	var music_vol: float = _read_setting_float("music", DEFAULT_MUSIC_VOLUME)
	var sfx_vol: float = _read_setting_float("sfx", DEFAULT_SFX_VOLUME)
	var ambient_vol: float = _read_setting_float("ambient", DEFAULT_AMBIENT_VOLUME)
	var sfx_offset_db: float = NIGHT_SFX_OFFSET_DB if _is_palette_night() else 0.0

	_apply_bus_volume(BUS_MUSIC, music_vol, 0.0)
	_apply_bus_volume(BUS_SFX, sfx_vol, sfx_offset_db)
	_apply_bus_volume(BUS_AMBIENT, ambient_vol, 0.0)


# ---------------------------------------------------------------------------
# Inspection / scheduler helpers (used by screens and tests)
# ---------------------------------------------------------------------------

func is_music_playing() -> bool:
	return _music_playing


func is_music_enabled() -> bool:
	return _music_enabled


func current_music_room() -> int:
	return _music_room


func current_instrument() -> StringName:
	return RoomThemeScript.instrument(_music_room)


func is_music_night() -> bool:
	return _music_night


func music_beat_seconds() -> float:
	var bpm: float = NIGHT_BPM if _music_night else DAY_BPM
	return 60.0 / bpm


func get_music_history() -> Array[Dictionary]:
	var copy: Array[Dictionary] = []
	for entry: Dictionary in _music_history:
		copy.append(entry.duplicate())
	return copy


func is_ambience_playing() -> bool:
	return _ambience_playing


func current_ambience() -> StringName:
	return _ambience_kind


func sfx_pool_size() -> int:
	return _sfx_players.size()


func sfx_variant_count(id: StringName) -> int:
	if not _sfx_cache.has(id):
		return 0
	var variants: Array = _sfx_cache[id] as Array
	return variants.size()


## Advances the generative music scheduler by one beat and returns the scheduled event dictionary.
func step_music_beat() -> Dictionary:
	if not _music_playing or _music_rng == null:
		return {}

	var instrument: StringName = RoomThemeScript.instrument(_music_room)
	var perc_kind: StringName = RoomThemeScript.percussion(_music_room)

	var prog_idx: int = posmod(_music_room, PROGRESSIONS.size())
	var progression: Array = PROGRESSIONS[prog_idx] as Array
	var chord_slot: int = posmod(_music_bar, progression.size())
	var chord_id: int = int(progression[chord_slot])

	var played_chord: int = -1
	if _music_beat_in_bar == 0:
		played_chord = chord_id
		if instrument == RoomThemeScript.INSTRUMENT_GUITAR:
			_play_guitar_strum(chord_id)
		else:
			_play_pad_chord(chord_id)

	var prob: float = BEAT_MELODY_PROBS[_music_beat_in_bar]
	var roll: float = _music_rng.randf()
	var delta_idx: int = _music_rng.randi_range(0, WALK_DELTAS.size() - 1)
	var played_melody: int = -1
	if roll < prob or _music_beats_since_melody >= MAX_SILENT_BEATS:
		var delta: int = WALK_DELTAS[delta_idx]
		_music_melody_step = clampi(_music_melody_step + delta, 0, MELODY_MAX_STEP)
		played_melody = _music_melody_step
		_music_beats_since_melody = 0
		_play_melody_note(played_melody, _music_beat_in_bar, instrument)
	else:
		_music_beats_since_melody += 1

	# Draw percussion RNG only when percussion is enabled so piano rooms keep identical sequences.
	var played_perc: bool = false
	if perc_kind != RoomThemeScript.PERCUSSION_NONE \
			and (_music_beat_in_bar == 0 or _music_beat_in_bar == 2):
		var perc_roll: float = _music_rng.randf()
		if perc_roll < PERC_SPOON_PROB:
			played_perc = true
			_play_percussion(perc_kind, _music_beat_in_bar)

	var event: Dictionary = {
		"beat": _music_beat,
		"bar": _music_bar,
		"beat_in_bar": _music_beat_in_bar,
		"chord": played_chord,
		"harmony": chord_id,
		"melody": played_melody,
		"instrument": instrument,
		"perc": played_perc,
	}
	_music_history.append(event)
	if _music_history.size() > MUSIC_HISTORY_LIMIT:
		_music_history.remove_at(0)

	_music_beat += 1
	_music_beat_in_bar += 1
	if _music_beat_in_bar >= BEATS_PER_CHORD:
		_music_beat_in_bar = 0
		_music_bar += 1

	return event


# ---------------------------------------------------------------------------
# Bus & settings internals
# ---------------------------------------------------------------------------

func _ensure_buses() -> void:
	var required: Array[StringName] = [BUS_MUSIC, BUS_SFX, BUS_AMBIENT]
	for bus_name: StringName in required:
		if AudioServer.get_bus_index(bus_name) == -1:
			AudioServer.add_bus(-1)
			var idx: int = AudioServer.get_bus_count() - 1
			AudioServer.set_bus_name(idx, String(bus_name))
			AudioServer.set_bus_send(idx, BUS_MASTER)


func _apply_bus_volume(bus_name: StringName, linear_vol: float, offset_db: float) -> void:
	var idx: int = AudioServer.get_bus_index(bus_name)
	if idx == -1:
		return
	var clamped: float = clampf(linear_vol, 0.0, 1.0)
	if clamped <= MUTE_THRESHOLD:
		AudioServer.set_bus_mute(idx, true)
		AudioServer.set_bus_volume_db(idx, MUTE_DB)
	else:
		AudioServer.set_bus_mute(idx, false)
		AudioServer.set_bus_volume_db(idx, linear_to_db(clamped) + offset_db)


func _read_setting_float(setting_key: String, default_value: float) -> float:
	var sm: SaveManagerScript = _get_autoload("SaveManager") as SaveManagerScript
	if sm == null:
		return default_value
	var raw: Variant = sm.get_value("settings." + setting_key, default_value)
	if raw is float or raw is int:
		return clampf(float(raw), 0.0, 1.0)
	return default_value


func _is_palette_night() -> bool:
	var palette: PaletteScript = _get_autoload("Palette") as PaletteScript
	if palette == null:
		return false
	return palette.is_night()


func _connect_palette() -> void:
	var palette: PaletteScript = _get_autoload("Palette") as PaletteScript
	if palette != null and not palette.theme_changed.is_connected(_on_palette_theme_changed):
		palette.theme_changed.connect(_on_palette_theme_changed)


func _disconnect_palette() -> void:
	var palette: PaletteScript = _get_autoload("Palette") as PaletteScript
	if palette != null and palette.theme_changed.is_connected(_on_palette_theme_changed):
		palette.theme_changed.disconnect(_on_palette_theme_changed)


func _on_palette_theme_changed(is_night: bool) -> void:
	apply_settings()
	if _music_requested:
		var changed: bool = _music_night != is_night
		_music_night = is_night
		if _music_playing and changed:
			if _music_timer != null and is_instance_valid(_music_timer):
				_music_timer.wait_time = music_beat_seconds()
			music_changed.emit()


func _get_autoload(node_name: String) -> Node:
	if is_inside_tree():
		return get_node_or_null("/root/" + node_name)
	var parent_node: Node = get_parent()
	if parent_node != null:
		return parent_node.get_node_or_null(node_name)
	return null


func _is_headless() -> bool:
	return DisplayServer.get_name() == "headless"


# ---------------------------------------------------------------------------
# Player pool setup
# ---------------------------------------------------------------------------

func _build_players() -> void:
	if _players_built:
		return
	_players_built = true

	for i: int in range(MAX_SFX_VOICES):
		var sfx_player: AudioStreamPlayer = AudioStreamPlayer.new()
		sfx_player.name = "SfxVoice%d" % i
		sfx_player.bus = BUS_SFX
		add_child(sfx_player)
		_sfx_players.append(sfx_player)

	for i: int in range(PAD_PLAYER_COUNT):
		var pad_player: AudioStreamPlayer = AudioStreamPlayer.new()
		pad_player.name = "MusicPad%d" % i
		pad_player.bus = BUS_MUSIC
		pad_player.volume_db = PAD_VOLUME_DB
		add_child(pad_player)
		_pad_players.append(pad_player)

	for i: int in range(MELODY_PLAYER_COUNT):
		var mel_player: AudioStreamPlayer = AudioStreamPlayer.new()
		mel_player.name = "MusicMelody%d" % i
		mel_player.bus = BUS_MUSIC
		mel_player.volume_db = MELODY_DAY_VOLUME_DB
		add_child(mel_player)
		_melody_players.append(mel_player)

	for i: int in range(STRUM_PLAYER_COUNT):
		var strum_player: AudioStreamPlayer = AudioStreamPlayer.new()
		strum_player.name = "MusicStrum%d" % i
		strum_player.bus = BUS_MUSIC
		strum_player.volume_db = GUITAR_CHORD_DAY_VOLUME_DB
		add_child(strum_player)
		_strum_players.append(strum_player)

	_perc_player = AudioStreamPlayer.new()
	_perc_player.name = "MusicPerc"
	_perc_player.bus = BUS_MUSIC
	_perc_player.volume_db = PERC_SPOON_DAY_VOLUME_DB
	add_child(_perc_player)

	_ambience_player = AudioStreamPlayer.new()
	_ambience_player.name = "AmbiencePlayer"
	_ambience_player.bus = BUS_AMBIENT
	_ambience_player.volume_db = AMBIENCE_VOLUME_DB
	add_child(_ambience_player)

	_music_timer = Timer.new()
	_music_timer.name = "MusicBeatTimer"
	_music_timer.one_shot = false
	_music_timer.autostart = false
	_music_timer.wait_time = 60.0 / DAY_BPM
	_music_timer.timeout.connect(_on_music_timer_timeout)
	add_child(_music_timer)

	_strum_timer = Timer.new()
	_strum_timer.name = "MusicStrumTimer"
	_strum_timer.one_shot = true
	_strum_timer.autostart = false
	_strum_timer.wait_time = STRUM_DAY_DELAY_SEC
	_strum_timer.timeout.connect(_on_strum_timer_timeout)
	add_child(_strum_timer)


# ---------------------------------------------------------------------------
# SFX synthesis & voice pool
# ---------------------------------------------------------------------------

func _play_on_sfx_pool(stream: AudioStreamWAV, pitch_scale: float, volume_db: float) -> void:
	var player: AudioStreamPlayer = _acquire_sfx_player()
	player.stream = stream
	player.bus = BUS_SFX
	player.pitch_scale = pitch_scale
	player.volume_db = volume_db
	if not _is_headless():
		player.play()


func _acquire_sfx_player() -> AudioStreamPlayer:
	var count: int = _sfx_players.size()
	for offset: int in range(count):
		var idx: int = (_sfx_voice_cursor + offset) % count
		var candidate: AudioStreamPlayer = _sfx_players[idx]
		if not candidate.playing:
			_sfx_voice_cursor = (idx + 1) % count
			return candidate
	# All 8 voices active: steal the oldest voice at the cursor.
	var stolen: AudioStreamPlayer = _sfx_players[_sfx_voice_cursor]
	_sfx_voice_cursor = (_sfx_voice_cursor + 1) % count
	if stolen.playing:
		stolen.stop()
	return stolen


func _get_sfx_variants(id: StringName) -> Array:
	if _sfx_cache.has(id):
		return _sfx_cache[id] as Array
	var built: Array = _build_sfx_variants(id)
	_sfx_cache[id] = built
	return built


func _build_sfx_variants(id: StringName) -> Array:
	var list: Array = []
	match id:
		&"ui_tap":
			list.append(SynthScript.pluck(SynthScript.pentatonic_hz(0) * 0.75, 0.08, 0.25))
			list.append(SynthScript.pluck(SynthScript.pentatonic_hz(1) * 0.75, 0.075, 0.22))
			list.append(SynthScript.pluck(SynthScript.pentatonic_hz(2) * 0.75, 0.085, 0.28))
		&"drag_tick":
			var base_hz: float = SynthScript.pentatonic_hz(DRAG_TICK_BASE_STEP)
			list.append(SynthScript.pluck(base_hz, 0.22, 0.30))
			list.append(SynthScript.pluck(base_hz, 0.25, 0.36))
			list.append(SynthScript.pluck(base_hz, 0.24, 0.28))
			list.append(SynthScript.pluck(base_hz, 0.27, 0.40))
		&"area_correct":
			var chime_hz: float = SynthScript.pentatonic_hz(5)
			list.append(SynthScript.bell(chime_hz, 0.52))
			list.append(SynthScript.bell(chime_hz * 1.005, 0.56))
			list.append(SynthScript.bell(chime_hz * 0.995, 0.60))
		&"blanket_place":
			list.append(SynthScript.noise_burst(0.22, 620.0, 0.018, 0.16, 101))
			list.append(SynthScript.noise_burst(0.24, 560.0, 0.022, 0.18, 202))
			list.append(SynthScript.noise_burst(0.20, 680.0, 0.015, 0.15, 303))
			list.append(SynthScript.noise_burst(0.23, 600.0, 0.020, 0.17, 404))
		&"blanket_remove":
			list.append(SynthScript.noise_burst(0.15, 1250.0, 0.012, 0.11, 505))
			list.append(SynthScript.noise_burst(0.17, 1150.0, 0.015, 0.12, 606))
			list.append(SynthScript.noise_burst(0.14, 1350.0, 0.010, 0.10, 707))
			list.append(SynthScript.noise_burst(0.16, 1200.0, 0.013, 0.115, 808))
		&"invalid":
			list.append(SynthScript.chirp(320.0, 520.0, 0.24))
			list.append(SynthScript.chirp(340.0, 560.0, 0.22))
			list.append(SynthScript.chirp(305.0, 495.0, 0.26))
		&"cat_sleep":
			list.append(SynthScript.purr(0.55))
			list.append(SynthScript.purr(0.65))
			list.append(SynthScript.purr(0.50))
		&"level_complete":
			list.append(SynthScript.purr(1.15))
			list.append(SynthScript.purr(1.20))
			list.append(SynthScript.purr(1.25))
		&"hint_glow":
			list.append(SynthScript.bell(SynthScript.pentatonic_hz(3), 0.85))
			list.append(SynthScript.bell(SynthScript.pentatonic_hz(4), 0.80))
			list.append(SynthScript.bell(SynthScript.pentatonic_hz(5), 0.90))
		&"mrr":
			list.append(SynthScript.mrr(0))
			list.append(SynthScript.mrr(1))
			list.append(SynthScript.mrr(2))
		&"obstacle_clink":
			list.append(SynthScript.clink(2280.0))
			list.append(SynthScript.clink(2520.0))
			list.append(SynthScript.clink(2760.0))
		&"obstacle_leaf":
			list.append(SynthScript.noise_burst(0.14, 1180.0, 0.015, 0.10, 909))
			list.append(SynthScript.noise_burst(0.16, 1260.0, 0.018, 0.115, 1010))
	return list


func _get_level_complete_chime() -> AudioStreamWAV:
	if _level_complete_chime == null:
		_level_complete_chime = SynthScript.bell(SynthScript.pentatonic_hz(5), 0.95)
	return _level_complete_chime


func _sfx_base_db(id: StringName) -> float:
	match id:
		&"ui_tap":
			return -6.0
		&"drag_tick":
			return -9.0
		&"area_correct":
			return -6.0
		&"blanket_place":
			return -4.0
		&"blanket_remove":
			return -5.0
		&"invalid":
			return -5.0
		&"cat_sleep":
			return -4.5
		&"level_complete":
			return -3.0
		&"hint_glow":
			return -6.0
		&"mrr":
			return -5.0
		&"obstacle_clink":
			return -9.0
		&"obstacle_leaf":
			return -7.0
	return -6.0


# ---------------------------------------------------------------------------
# Generative music internals
# ---------------------------------------------------------------------------

func _begin_music_playback() -> void:
	_kill_music_fade_tween()
	_stop_music_players_immediate()

	_music_rng = RandomNumberGenerator.new()
	_music_rng.seed = _seed_for_room(_music_room)
	_music_beat = 0
	_music_bar = 0
	_music_beat_in_bar = 0
	_music_beats_since_melody = 0
	_music_melody_step = _music_rng.randi_range(1, 5)
	_music_history.clear()
	_pad_pair_toggle = 0
	_strum_group_toggle = 0
	_melody_voice_cursor = 0
	_music_playing = true

	step_music_beat()

	if _music_timer != null and is_instance_valid(_music_timer):
		_music_timer.wait_time = music_beat_seconds()
		if _music_timer.is_inside_tree():
			_music_timer.start()

	music_changed.emit()


func _on_music_timer_timeout() -> void:
	if not _music_playing:
		return
	step_music_beat()


func _play_pad_chord(chord_id: int) -> void:
	var safe_idx: int = posmod(chord_id, CHORD_FREQS.size())
	var freqs: Array = CHORD_FREQS[safe_idx] as Array
	var base_slot: int = _pad_pair_toggle * PAD_VOICES_PER_CHORD
	_pad_pair_toggle = 1 - _pad_pair_toggle

	var note_count: int = mini(freqs.size(), PAD_VOICES_PER_CHORD)
	for i: int in range(note_count):
		var hz: float = float(freqs[i])
		var stream: AudioStreamWAV = _get_pad_stream(hz)
		if stream == null:
			continue
		var player: AudioStreamPlayer = _pad_players[base_slot + i]
		player.stream = stream
		player.bus = BUS_MUSIC
		player.pitch_scale = 1.0
		player.volume_db = PAD_VOLUME_DB
		if not _is_headless():
			player.play()


func _play_melody_note(step: int, beat_in_bar: int, instrument: StringName) -> void:
	var stream: AudioStreamWAV = _get_melody_stream(step, instrument)
	if stream == null or _melody_players.is_empty():
		return
	var player: AudioStreamPlayer = _melody_players[_melody_voice_cursor]
	_melody_voice_cursor = (_melody_voice_cursor + 1) % _melody_players.size()
	var base_db: float = MELODY_NIGHT_VOLUME_DB if _music_night else MELODY_DAY_VOLUME_DB
	var accent_db: float = 0.5 if beat_in_bar == 0 else (-0.5 if (beat_in_bar == 1 or beat_in_bar == 3) else 0.0)
	player.stream = stream
	player.bus = BUS_MUSIC
	player.pitch_scale = 1.0
	player.volume_db = base_db + accent_db
	if not _is_headless():
		player.play()


func _play_guitar_strum(chord_id: int) -> void:
	_cancel_pending_strum()
	if _strum_players.size() < STRUM_VOICES_PER_CHORD:
		return
	var safe_idx: int = posmod(chord_id, CHORD_FREQS.size())
	var freqs: Array = CHORD_FREQS[safe_idx] as Array
	if freqs.is_empty():
		return

	var root_hz: float = float(freqs[0])
	var tones: Array[float] = [root_hz]
	for i: int in range(1, freqs.size()):
		tones.append(float(freqs[i]))
	tones.append(root_hz * 2.0)

	var base_slot: int = _strum_group_toggle * STRUM_VOICES_PER_CHORD
	_strum_group_toggle = 1 - _strum_group_toggle
	var chord_db: float = GUITAR_CHORD_NIGHT_VOLUME_DB if _music_night else GUITAR_CHORD_DAY_VOLUME_DB
	var note_count: int = mini(tones.size(), STRUM_VOICES_PER_CHORD)
	var headless: bool = _is_headless()

	for i: int in range(note_count):
		var stream: AudioStreamWAV = _get_guitar_chord_stream(tones[i])
		if stream == null:
			continue
		var player: AudioStreamPlayer = _strum_players[base_slot + i]
		player.stream = stream
		player.bus = BUS_MUSIC
		player.pitch_scale = 1.0
		player.volume_db = chord_db - 0.5 * float(i)
		if headless:
			continue
		if i == 0:
			player.play()
		else:
			_pending_strum.append(player)

	if not headless and not _pending_strum.is_empty() \
			and _strum_timer != null and is_instance_valid(_strum_timer) \
			and _strum_timer.is_inside_tree():
		_strum_timer.start(_strum_delay_seconds())


func _strum_delay_seconds() -> float:
	return STRUM_NIGHT_DELAY_SEC if _music_night else STRUM_DAY_DELAY_SEC


func _on_strum_timer_timeout() -> void:
	if not _music_playing or _pending_strum.is_empty():
		_pending_strum.clear()
		return
	var player: AudioStreamPlayer = _pending_strum.pop_front() as AudioStreamPlayer
	if player != null and is_instance_valid(player) and not _is_headless():
		player.play()
	if not _pending_strum.is_empty() \
			and _strum_timer != null and is_instance_valid(_strum_timer) \
			and _strum_timer.is_inside_tree():
		_strum_timer.start(_strum_delay_seconds())


func _cancel_pending_strum() -> void:
	_pending_strum.clear()
	if _strum_timer != null and is_instance_valid(_strum_timer):
		_strum_timer.stop()


func _play_percussion(perc_kind: StringName, beat_in_bar: int) -> void:
	if perc_kind != RoomThemeScript.PERCUSSION_SPOON:
		return
	if _perc_player == null or not is_instance_valid(_perc_player):
		return
	var hz: float = PERC_SPOON_BEAT0_HZ if beat_in_bar == 0 else PERC_SPOON_BEAT2_HZ
	var stream: AudioStreamWAV = _get_perc_clink_stream(hz)
	if stream == null:
		return
	_perc_player.stream = stream
	_perc_player.bus = BUS_MUSIC
	_perc_player.pitch_scale = 1.0
	_perc_player.volume_db = PERC_SPOON_NIGHT_VOLUME_DB if _music_night else PERC_SPOON_DAY_VOLUME_DB
	if not _is_headless():
		_perc_player.play()


func _get_pad_stream(hz: float) -> AudioStreamWAV:
	var key: int = roundi(hz * 100.0)
	if _pad_cache.has(key):
		return _pad_cache[key] as AudioStreamWAV
	var stream: AudioStreamWAV = SynthScript.pad(hz, PAD_DURATION_SEC)
	_pad_cache[key] = stream
	return stream


func _get_melody_stream(step: int, instrument: StringName) -> AudioStreamWAV:
	var key: String = "%s:%d" % [String(instrument), step]
	if _melody_cache.has(key):
		return _melody_cache[key] as AudioStreamWAV
	# One octave below C5 pentatonic (C4..E5) gives a warm lo-fi felt-piano / nylon-guitar range.
	var hz: float = SynthScript.pentatonic_hz(step) * 0.5
	var stream: AudioStreamWAV = null
	if instrument == RoomThemeScript.INSTRUMENT_GUITAR:
		stream = SynthScript.guitar(hz, GUITAR_MELODY_DURATION_SEC)
	else:
		stream = SynthScript.pluck(hz, MELODY_DURATION_SEC, MELODY_BRIGHTNESS)
	_melody_cache[key] = stream
	return stream


func _get_guitar_chord_stream(hz: float) -> AudioStreamWAV:
	var key: int = roundi(hz * 100.0)
	if _guitar_chord_cache.has(key):
		return _guitar_chord_cache[key] as AudioStreamWAV
	var stream: AudioStreamWAV = SynthScript.guitar(hz, GUITAR_CHORD_DURATION_SEC)
	_guitar_chord_cache[key] = stream
	return stream


func _get_perc_clink_stream(hz: float) -> AudioStreamWAV:
	var key: int = roundi(hz * 100.0)
	if _perc_cache.has(key):
		return _perc_cache[key] as AudioStreamWAV
	var stream: AudioStreamWAV = SynthScript.clink(hz)
	_perc_cache[key] = stream
	return stream


func _get_ambience_stream(kind: StringName) -> AudioStreamWAV:
	if _ambience_cache.has(kind):
		return _ambience_cache[kind] as AudioStreamWAV
	var stream: AudioStreamWAV = SynthScript.ambience(kind, AMBIENCE_DURATION_SEC)
	if stream == null:
		push_warning("Audio: Synth.ambience returned null for '%s'." % String(kind))
		return null
	_ambience_cache[kind] = stream
	return stream


func _active_music_players() -> Array[AudioStreamPlayer]:
	var active: Array[AudioStreamPlayer] = []
	for p: AudioStreamPlayer in _pad_players:
		if is_instance_valid(p) and p.playing:
			active.append(p)
	for p: AudioStreamPlayer in _melody_players:
		if is_instance_valid(p) and p.playing:
			active.append(p)
	for p: AudioStreamPlayer in _strum_players:
		if is_instance_valid(p) and p.playing:
			active.append(p)
	if _perc_player != null and is_instance_valid(_perc_player) and _perc_player.playing:
		active.append(_perc_player)
	return active


func _stop_music_players_immediate() -> void:
	_cancel_pending_strum()
	for p: AudioStreamPlayer in _pad_players:
		if is_instance_valid(p):
			if p.playing:
				p.stop()
			p.volume_db = PAD_VOLUME_DB
	for p: AudioStreamPlayer in _melody_players:
		if is_instance_valid(p):
			if p.playing:
				p.stop()
			p.volume_db = MELODY_DAY_VOLUME_DB
	for p: AudioStreamPlayer in _strum_players:
		if is_instance_valid(p):
			if p.playing:
				p.stop()
			p.volume_db = GUITAR_CHORD_DAY_VOLUME_DB
	if _perc_player != null and is_instance_valid(_perc_player):
		if _perc_player.playing:
			_perc_player.stop()
		_perc_player.volume_db = PERC_SPOON_DAY_VOLUME_DB


func _kill_music_fade_tween() -> void:
	if _music_fade_tween != null and _music_fade_tween.is_valid():
		_music_fade_tween.kill()
	_music_fade_tween = null


func _on_music_fade_finished() -> void:
	_music_fade_tween = null
	if not _music_playing:
		_stop_music_players_immediate()


static func _seed_for_room(room_index: int) -> int:
	var h: int = 2166136261
	h = ((h ^ (room_index + 17)) * 16777619) & 0x7FFFFFFF
	h = ((h ^ ((room_index + 1) * 31)) * 16777619) & 0x7FFFFFFF
	if h == 0:
		h = 1337
	return h
