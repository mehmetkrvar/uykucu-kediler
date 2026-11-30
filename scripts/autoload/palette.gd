extends Node

signal theme_changed(is_night: bool)

enum NightMode {
	AUTO,
	ON,
	OFF,
}

const DAY: Dictionary[String, Color] = {
	"bg": Color("#FFF6EC"),
	"text": Color("#4A3B32"),
	"grid": Color("#F3E3CC"),
	"positive": Color("#7BC47F"),
	"warning": Color("#E57373"),
}

const NIGHT: Dictionary[String, Color] = {
	"bg": Color("#2B2440"),
	"text": Color("#F1E4D3"),
	"grid": Color("#3A3155"),
	"lamp": Color("#FFD98E"),
	"positive": Color("#8BBF88"),
	"warning": Color("#E0827E"),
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

var night_mode: NightMode = NightMode.AUTO:
	set(value):
		night_mode = value
		if _initialized:
			_check_theme_flip()

var _initialized: bool = false
var _last_is_night: bool = false
var _check_timer: Timer = null
var _night_blankets: Array[Color] = []


func _init() -> void:
	_build_night_blankets()
	_last_is_night = is_night()
	_initialized = true


func _ready() -> void:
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
			var now: Dictionary = Time.get_datetime_dict_from_system()
			var hour: int = int(now.get("hour", 12))
			return hour >= NIGHT_START_HOUR or hour < NIGHT_END_HOUR
	return false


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


func _on_check_timer_timeout() -> void:
	_check_theme_flip()


func _check_theme_flip() -> void:
	var current_is_night: bool = is_night()
	if current_is_night != _last_is_night:
		_last_is_night = current_is_night
		theme_changed.emit(current_is_night)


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
