extends Node

signal theme_changed(is_night: bool)
## Day 19: emitted when the time-of-day phase changes (value = Phase). Checked with theme_changed.
signal phase_changed(phase: int)

enum NightMode {
	AUTO,
	ON,
	OFF,
}

## Day 19: time of day by current_hour(): 06-11 morning, 11-17 noon, 17-21 evening, 21-06 night.
enum Phase {
	MORNING,
	NOON,
	EVENING,
	NIGHT,
}

const DAY: Dictionary[String, Color] = {
	"bg": Color("#FFF6EC"),
	"bg_bottom": Color("#F5E5D1"),
	"surface": Color("#FFFBF5"),
	"surface_alt": Color("#F6E9D7"),
	"grid": Color("#F3E3CC"),
	"border": Color("#E2CCB0"),
	"border_strong": Color("#C4A484"),
	"highlight": Color("#FFFFFF8C"),
	"shadow": Color("#4A3B3229"),
	"text": Color("#4A3B32"),
	"text_muted": Color("#735F52"),
	"positive": Color("#7BC47F"),
	"on_positive": Color("#233A25"),
	"accent": Color("#F2A65A"),
	"lamp": Color("#FFD98E"),
	"warning": Color("#E57373"),
	"info": Color("#76B5D9"),
	"pajama": Color("#B69AE6"),
	"backdrop": Color("#3B2C227A"),
	# Art pack UI kit (assets/art/ui/kit): peach primary pill, espresso outline, pale drop band.
	"primary": Color("#FBB18A"),
	"on_primary": Color("#4A3B32"),
	"ink": Color("#4E3A2A"),
	"drop": Color("#DEC5A6"),
	"honey": Color("#F5D580"),
	"track_off": Color("#DBC39D"),
	"notif": Color("#F88C70"),
}

const NIGHT: Dictionary[String, Color] = {
	"bg": Color("#2B2440"),
	"bg_bottom": Color("#1E1830"),
	"surface": Color("#362E50"),
	"surface_alt": Color("#2E2646"),
	"grid": Color("#3A3155"),
	"border": Color("#524675"),
	"border_strong": Color("#7C6DAE"),
	"highlight": Color("#FFE9BE1F"),
	"shadow": Color("#0B07186B"),
	"text": Color("#F1E4D3"),
	"text_muted": Color("#C2B6CF"),
	"positive": Color("#8BBF88"),
	"on_positive": Color("#19291B"),
	"accent": Color("#EDB572"),
	"lamp": Color("#FFD98E"),
	"warning": Color("#E0827E"),
	"info": Color("#78A7C9"),
	"pajama": Color("#A78ED6"),
	"backdrop": Color("#100B1FB8"),
	# Art pack night menu: dusky peach primary, deep indigo outline, dark drop band.
	"primary": Color("#D8957A"),
	"on_primary": Color("#2B1D17"),
	"ink": Color("#19132B"),
	"drop": Color("#0E0A1AB3"),
	"honey": Color("#E2BE6E"),
	"track_off": Color("#4A4068"),
	"notif": Color("#F28570"),
}

const BLANKETS: Array[Color] = [
	Color("#FFB49A"), # peach
	Color("#A8E6CF"), # mint
	Color("#CDB4F6"), # lavender
	Color("#A0D2EB"), # sky
	Color("#FFE29A"), # butter
	Color("#F7A8C4"), # rose
]

const NIGHT_START_HOUR: int = 21
const NIGHT_END_HOUR: int = 6
const CHECK_INTERVAL_SEC: float = 60.0
const NIGHT_BLANKET_SATURATION_SCALE: float = 0.8
const NIGHT_BLANKET_WARM_BLEND: float = 0.12
const NIGHT_BLANKET_VALUE_SCALE: float = 0.92

## Day 19: room light, a multiply colour over the whole screen (DaylightLayer). Kept subtle: the darkest
## channel factor is 0.82, so contrast between text and its background stays within ~10 % of the untinted look.
const MORNING_START_HOUR: int = 6
const NOON_START_HOUR: int = 11
const EVENING_START_HOUR: int = 17
const MORNING_TINT: Color = Color(0.97, 0.99, 1.0)      # cool, fresh morning light
const NOON_TINT: Color = Color(1.0, 1.0, 1.0)           # neutral daylight
const EVENING_TINT: Color = Color(1.0, 0.95, 0.88)      # warm orange lamp light
const WARM_NIGHT_TINT: Color = Color(1.0, 0.93, 0.82)   # night blue-light filter (design 19.1)
const DAYLIGHT_LAYER_NAME: String = "DaylightLayer"

var night_mode: NightMode = NightMode.AUTO:
	set(value):
		night_mode = value
		if _initialized:
			if not _quiet:
				_mode_touched = true
			_check_theme_flip()

## Day 19: hour used instead of the clock when >= 0 (tests, screenshots). Setting it re-checks the theme/phase.
var hour_override: int = -1:
	set(value):
		hour_override = value
		if _initialized:
			_check_theme_flip()

## Day 19: night theme uses the warm blue-light filter tint (settings.warm_night, default true).
var warm_night: bool = true:
	set(value):
		warm_night = value
		if _initialized:
			_refresh_light()

## Day 19: the screen-wide light layer (child of Palette, created in _ready).
var daylight: DaylightLayer = null

var _initialized: bool = false
var _last_is_night: bool = false
var _last_phase: int = Phase.NOON
var _check_timer: Timer = null
var _night_blankets: Array[Color] = []
## Startup apply runs deferred; it never overrides a night mode set explicitly before it (tests, screenshots).
var _mode_touched: bool = false
## true while applying settings at startup: no cross-fade, the light snaps.
var _quiet: bool = false


func _init() -> void:
	_build_night_blankets()
	_last_is_night = is_night()
	_last_phase = phase()
	_initialized = true


func _ready() -> void:
	daylight = DaylightLayer.new()
	daylight.name = DAYLIGHT_LAYER_NAME
	add_child(daylight)
	daylight.snap_to(light_tint())
	_check_timer = Timer.new()
	_check_timer.name = "NightCheckTimer"
	_check_timer.wait_time = CHECK_INTERVAL_SEC
	_check_timer.one_shot = false
	_check_timer.autostart = false
	_check_timer.process_mode = Node.PROCESS_MODE_ALWAYS
	_check_timer.timeout.connect(_on_check_timer_timeout)
	add_child(_check_timer)
	_check_timer.start()
	_check_theme_flip()
	# SaveManager is registered after Palette: read the saved settings once it exists.
	_apply_saved_settings_at_start.call_deferred()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_RESUMED or what == NOTIFICATION_APPLICATION_FOCUS_IN:
		if _initialized:
			_check_theme_flip()


func is_night() -> bool:
	match night_mode:
		NightMode.ON:
			return true
		NightMode.OFF:
			return false
		NightMode.AUTO:
			var hour: int = current_hour()
			return hour >= NIGHT_START_HOUR or hour < NIGHT_END_HOUR
	return false


## Day 19: hour_override when set (>= 0), else the local clock hour (0-23).
func current_hour() -> int:
	if hour_override >= 0:
		return hour_override % 24
	var now: Dictionary = Time.get_datetime_dict_from_system()
	return int(now.get("hour", 12))


## Day 19: time-of-day phase by current_hour(), independent of the night theme setting.
func phase() -> Phase:
	var hour: int = current_hour()
	if hour >= MORNING_START_HOUR and hour < NOON_START_HOUR:
		return Phase.MORNING
	if hour >= NOON_START_HOUR and hour < EVENING_START_HOUR:
		return Phase.NOON
	if hour >= EVENING_START_HOUR and hour < NIGHT_START_HOUR:
		return Phase.EVENING
	return Phase.NIGHT


## Day 19: multiply colour for the whole screen (see the *_TINT constants).
func light_tint() -> Color:
	if is_night():
		return WARM_NIGHT_TINT if warm_night else Color.WHITE
	match phase():
		Phase.MORNING:
			return MORNING_TINT
		Phase.NOON:
			return NOON_TINT
		Phase.EVENING, Phase.NIGHT:
			# Night hours with the night theme turned Off keep the evening lamp light.
			return EVENING_TINT
	return Color.WHITE


## Day 19: reads settings.night_mode (0 Auto, 1 On, 2 Off) and settings.warm_night (default true).
## Call it again after changing those settings.
func apply_saved_settings() -> void:
	_apply_settings(true)


func color(key: String) -> Color:
	var active: Dictionary[String, Color] = NIGHT if is_night() else DAY
	if active.has(key):
		return active[key]
	var fallback: Dictionary[String, Color] = DAY if is_night() else NIGHT
	if fallback.has(key):
		return fallback[key]
	push_warning("Palette: unknown color key '%s'" % key)
	return Color.MAGENTA


func blanket_color(index: int) -> Color:
	var count: int = BLANKETS.size()
	if count == 0:
		return Color.WHITE
	var safe_index: int = posmod(index, count)
	if is_night():
		return _night_blankets[safe_index]
	return BLANKETS[safe_index]


func set_night_mode(mode: NightMode) -> void:
	night_mode = mode


func _apply_saved_settings_at_start() -> void:
	_quiet = true
	_apply_settings(not _mode_touched)
	_quiet = false
	if daylight != null:
		daylight.snap_to(light_tint())


func _apply_settings(include_mode: bool) -> void:
	var settings: Dictionary = _saved_settings()
	warm_night = bool(settings.get("warm_night", true))
	if include_mode:
		var raw_mode: Variant = settings.get("night_mode", NightMode.AUTO)
		var mode: int = int(raw_mode) if (raw_mode is int or raw_mode is float) else NightMode.AUTO
		if mode < NightMode.AUTO or mode > NightMode.OFF:
			mode = NightMode.AUTO
		set_night_mode(mode as NightMode)
	_refresh_light()


func _saved_settings() -> Dictionary:
	var sm: Node = get_node_or_null("/root/SaveManager") if is_inside_tree() else null
	if sm == null or not sm.has_method("get_value"):
		return {}
	var settings_val: Variant = sm.call("get_value", "settings", {})
	if settings_val is Dictionary:
		return settings_val as Dictionary
	return {}


func _on_check_timer_timeout() -> void:
	_check_theme_flip()


func _check_theme_flip() -> void:
	var current_is_night: bool = is_night()
	var current_phase: int = phase()
	var theme_flipped: bool = current_is_night != _last_is_night
	var phase_flipped: bool = current_phase != _last_phase
	if theme_flipped:
		if daylight != null and not _quiet:
			daylight.capture_before_flip()
		_last_is_night = current_is_night
		theme_changed.emit(current_is_night)
	if phase_flipped:
		_last_phase = current_phase
		phase_changed.emit(current_phase)
	if theme_flipped or phase_flipped:
		_refresh_light()


## Moves the light layer to light_tint(): a 3 s tween, at once while applying settings at startup.
func _refresh_light() -> void:
	if daylight == null:
		return
	if _quiet:
		daylight.snap_to(light_tint())
	else:
		daylight.fade_to(light_tint())


func _build_night_blankets() -> void:
	_night_blankets.clear()
	for base: Color in BLANKETS:
		_night_blankets.append(_to_night_blanket(base))


func _to_night_blanket(base: Color) -> Color:
	var lamp: Color = NIGHT["lamp"]
	var warmed: Color = base.lerp(lamp, NIGHT_BLANKET_WARM_BLEND)
	var target_s: float = clampf(base.s * NIGHT_BLANKET_SATURATION_SCALE, 0.0, 1.0)
	var target_v: float = clampf(base.v * NIGHT_BLANKET_VALUE_SCALE, 0.0, 1.0)
	return Color.from_hsv(warmed.h, target_s, target_v, base.a)
