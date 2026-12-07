class_name LevelCompleteOverlay
extends Control

## Cozy full-rect level completion overlay for Uykucu Kediler (Sleepy Cats).
## Fades in smoothly over 0.4 s (unless reduce_motion is enabled), keeps its
## rounded celebration card inside SafeAreaContainer, places a large NEXT
## button and smaller MENU button comfortably in the bottom third of the screen,
## and (Day 17) presents fish rewards, the Perfect badge, custom headlines, a
## top-right fish counter pill, and curved flying-fish animations that can be
## skipped at any time without delaying NEXT or MENU.

const PaletteScript = preload("res://scripts/autoload/palette.gd")
const SafeAreaContainerScript = preload("res://scripts/ui/safe_area_container.gd")
const FishIconScript = preload("res://scripts/ui/fish_icon.gd")
const HapticsScript = preload("res://scripts/core/haptics.gd")
const THEME_PATH: String = "res://ui/theme/main_theme.tres"

const BUTTON_CORNER_RADIUS: int = 28
const CARD_CORNER_RADIUS: int = 32
const PILL_CORNER_RADIUS: int = 28
const REWARD_BOX_CORNER_RADIUS: int = 22
const CHIP_CORNER_RADIUS: int = 18
const CORNER_DETAIL: int = 12
const NEXT_BUTTON_HEIGHT: float = 112.0
const MENU_BUTTON_HEIGHT: float = 96.0
const MENU_BUTTON_MIN_WIDTH: float = 280.0
const HEADLINE_FONT_SIZE: int = 40
const TITLE_FONT_SIZE: int = 26
const NEXT_FONT_SIZE: int = 34
const MENU_FONT_SIZE: int = 28
const FISH_COUNTER_FONT_SIZE: int = 30
const PERFECT_FONT_SIZE: int = 24
const REWARD_FONT_SIZE: int = 34
const BONUS_CHIP_FONT_SIZE: int = 22
const MEDALLION_SIZE: Vector2 = Vector2(96.0, 96.0)
const PILL_FISH_SIZE: Vector2 = Vector2(36.0, 24.0)
const REWARD_FISH_SIZE: Vector2 = Vector2(44.0, 30.0)
const FLY_FISH_SIZE: Vector2 = Vector2(38.0, 24.0)
const PERFECT_STAR_SIZE: Vector2 = Vector2(28.0, 28.0)
const MAX_CARD_WIDTH: float = 600.0
const CARD_SIDE_MARGIN: float = 64.0
const TOP_PILL_CLEARANCE: float = 72.0
const FADE_IN_DURATION: float = 0.4
const COUNT_DURATION: float = 0.4
const CHIP_POP_DURATION: float = 0.15
const CHIP_POP_START_SCALE: float = 0.6
const FISH_STAGGER_SEC: float = 0.07
const FISH_FLIGHT_SEC: float = 0.55
const PILL_PULSE_SCALE: float = 1.12
const PILL_PULSE_DURATION: float = 0.12
const MIN_FLY_FISH: int = 3
const MAX_FLY_FISH: int = 12

signal next_pressed
signal menu_pressed

var safe_area_container: SafeAreaContainerScript = null
var backdrop: ColorRect = null
var card: PanelContainer = null
var headline_label: Label = null
var level_title_label: Label = null
var time_label: Label = null
## Day 13: extra line (peak "You did it!", Big Bed / finale "Triple reward!"); key-based so it re-translates.
var extra_label: Label = null
var next_button: Button = null
var menu_button: Button = null
## Day 17 read-only references for tests: reward_row is null when hidden or not built.
var reward_row: Control = null
var perfect_label: Label = null
var fish_counter_label: Label = null

var _extra_keys: PackedStringArray = PackedStringArray()
var _extra_args: Dictionary = {}   # Day 18: extra key -> int, formatted into texts that have %d
var _next_key: String = ""         # Day 18: NEXT button text key ("" = NEXT_LEVEL); reset by close()
var _headline_key: String = ""
var _headline_arg: String = ""
var _reward: Dictionary = {}
var _has_reward: bool = false
var _reward_granted: bool = false
var _reward_perfect: bool = false
var _reward_base: int = 0
var _reward_bonus: int = 0
var _reward_total: int = 0
var _has_explicit_fish_before: bool = false
var _fish_before: int = 0
var _fish_after: int = 0
var _displayed_base: int = 0
var _displayed_fish: int = 0

var _ui_built: bool = false
var _is_open: bool = false
var _level_number: int = 1
var _raw_title_text: String = ""
var _time_ms: int = -1
var _top_spacer: Control = null
var _medallion: _CelebrationCatMedallion = null
var _fish_pill: PanelContainer = null
var _pill_fish_icon: FishIconScript = null
var _perfect_row: HBoxContainer = null
var _perfect_star: _PerfectStar = null
var _reward_row_box: PanelContainer = null
var _reward_fish_icon: FishIconScript = null
var _reward_amount_label: Label = null
var _perfect_bonus_chip: PanelContainer = null
var _perfect_bonus_label: Label = null
var _fly_layer: Control = null
var _fly_body_color: Color = Color(0.96, 0.74, 0.40)
var _fly_ink_color: Color = Color(0.27, 0.22, 0.20)
var _active_fishes: Array[_FlyingFish] = []

var _fade_tween: Tween = null
var _reward_tween: Tween = null
var _pulse_tween: Tween = null
var _flight_tweens: Array[Tween] = []
var _reward_animating: bool = false
var _fish_total_flights: int = 0
var _fish_landed_count: int = 0


func _init() -> void:
	anchor_left = 0.0
	anchor_top = 0.0
	anchor_right = 1.0
	anchor_bottom = 1.0
	offset_left = 0.0
	offset_top = 0.0
	offset_right = 0.0
	offset_bottom = 0.0
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	grow_vertical = Control.GROW_DIRECTION_BOTH
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if theme == null and ResourceLoader.exists(THEME_PATH):
		theme = load(THEME_PATH) as Theme

	_ensure_ui()
	_connect_signals()
	_update_card_width()
	_apply_palette()
	_refresh_texts()


func _exit_tree() -> void:
	_kill_all_tweens()
	_reward_animating = false
	_clear_flying_fish()
	_disconnect_signals()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_refresh_texts()


func _gui_input(event: InputEvent) -> void:
	if _should_skip_on_input(event):
		if is_inside_tree():
			accept_event()
		skip_animation()


## Day 13: extra lines for the next open() (e.g. ["PEAK_DONE"], ["REWARD_X3"]); [] clears.
func set_extra(keys: PackedStringArray) -> void:
	_extra_keys = keys


## Day 18: values for extra keys whose text has %d (e.g. {"DAILY_STREAK": 5}); {} clears.
func set_extra_args(args: Dictionary) -> void:
	_extra_args = args.duplicate()
	if _ui_built and _is_open:
		_refresh_texts()


## Day 18: text key of the NEXT button ("" = NEXT_LEVEL). close() resets it.
func set_next_key(key: String) -> void:
	_next_key = key
	if _ui_built:
		_refresh_texts()


## Day 17: headline key for the next open() (empty = default RESULT_ALL_ASLEEP).
## When the translated pattern has %s and arg is non-empty, arg is formatted in (and re-translated).
func set_headline(key: String, arg: String = "") -> void:
	_headline_key = key
	_headline_arg = arg
	if _ui_built and _is_open:
		_refresh_texts()


## Day 17: reward dictionary as returned by Rewards.grant() (call before open).
## Empty dictionary = no reward row and no counter (old look).
## granted == false = no reward row, counter shows the current fish without counting.
func set_reward(reward: Dictionary) -> void:
	_reward = reward.duplicate()
	_has_reward = not _reward.is_empty()
	if not _has_reward:
		_reward_granted = false
		_reward_perfect = false
		_reward_base = 0
		_reward_bonus = 0
		_reward_total = 0
		_has_explicit_fish_before = false
		_fish_before = 0
		_fish_after = 0
		return
	_reward_granted = bool(_reward.get("granted", true))
	_reward_perfect = bool(_reward.get("perfect", false))
	_reward_base = maxi(0, int(_reward.get("base", 0)))
	var raw_bonus: int = maxi(0, int(_reward.get("bonus", 0)))
	# Perfect: the '+5 perfect' chip. Day 18: a bonus without perfect (the daily weekly chest) shows '+N'.
	_reward_bonus = raw_bonus
	_reward_total = maxi(0, int(_reward.get("total", _reward_base + _reward_bonus)))
	_has_explicit_fish_before = _reward.has("fish_before")
	if _has_explicit_fish_before:
		_fish_before = maxi(0, int(_reward.get("fish_before", 0)))
		_fish_after = _fish_before + _reward_total if _reward_granted else _fish_before


## time_ms >= 0 shows a "Time 1:23" line under the level title; -1 hides it.
func open(level_number: int, title_text: String, time_ms: int = -1) -> void:
	_ensure_ui()
	_kill_all_tweens()
	_reward_animating = false
	_fish_total_flights = 0
	_fish_landed_count = 0
	_clear_flying_fish()

	_level_number = level_number
	_raw_title_text = title_text
	_time_ms = time_ms
	_resolve_reward_fish_bounds()

	_is_open = true
	visible = true
	mouse_filter = Control.MOUSE_FILTER_STOP

	var reduce_motion: bool = _should_reduce_motion()
	var will_animate_reward: bool = _has_reward and _reward_granted and _reward_total > 0 \
			and is_inside_tree() and not reduce_motion

	if _has_reward:
		if _reward_granted:
			if will_animate_reward:
				_displayed_base = 0
				_displayed_fish = _fish_before
			else:
				_displayed_base = _reward_base
				_displayed_fish = _fish_after
		else:
			_displayed_base = 0
			_displayed_fish = _fish_before
	else:
		_displayed_base = 0
		_displayed_fish = 0

	_sync_reward_visibility()
	_refresh_texts()
	_apply_palette()
	_update_card_width()

	if _fish_pill != null:
		_fish_pill.scale = Vector2.ONE
	if _perfect_bonus_chip != null:
		if will_animate_reward and _reward_bonus > 0:
			_perfect_bonus_chip.scale = Vector2(CHIP_POP_START_SCALE, CHIP_POP_START_SCALE)
			_perfect_bonus_chip.modulate.a = 0.0
		else:
			_perfect_bonus_chip.scale = Vector2.ONE
			_perfect_bonus_chip.modulate.a = 1.0

	if is_inside_tree() and not reduce_motion:
		modulate.a = 0.0
		_reward_animating = will_animate_reward
		_fade_tween = create_tween()
		_fade_tween.tween_property(self, "modulate:a", 1.0, FADE_IN_DURATION) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		if will_animate_reward:
			_fade_tween.tween_callback(_start_reward_sequence)
	else:
		modulate.a = 1.0
		if _has_reward and _reward_granted and _reward_total > 0 and is_inside_tree() and reduce_motion:
			_play_sfx(&"fish_fly")


func close() -> void:
	_kill_all_tweens()
	_reward_animating = false
	_fish_total_flights = 0
	_fish_landed_count = 0
	_clear_flying_fish()
	_is_open = false
	visible = false
	modulate.a = 1.0
	if not _next_key.is_empty():
		_next_key = ""
		if next_button != null:
			next_button.text = tr("NEXT_LEVEL")
	if _fish_pill != null:
		_fish_pill.scale = Vector2.ONE
		_fish_pill.visible = false
	if fish_counter_label != null:
		fish_counter_label.visible = false
	if _perfect_row != null:
		_perfect_row.visible = false
	if perfect_label != null:
		perfect_label.visible = false
	if _reward_row_box != null:
		_reward_row_box.visible = false
	reward_row = null
	if _perfect_bonus_chip != null:
		_perfect_bonus_chip.scale = Vector2.ONE
		_perfect_bonus_chip.modulate.a = 1.0
		_perfect_bonus_chip.visible = false


## Finishes every running fade, count, chip pop, pill pulse, and fish flight at once.
func skip_animation() -> void:
	_kill_all_tweens()
	_reward_animating = false
	_fish_landed_count = _fish_total_flights
	_clear_flying_fish()
	if _is_open:
		modulate.a = 1.0
	if _fish_pill != null:
		_fish_pill.scale = Vector2.ONE
	if _perfect_bonus_chip != null:
		_perfect_bonus_chip.scale = Vector2.ONE
		_perfect_bonus_chip.modulate.a = 1.0
	if _has_reward:
		if _reward_granted:
			_set_displayed_base(_reward_base)
			_set_displayed_fish(_fish_after)
		else:
			_set_displayed_fish(_fish_before)


func is_animating() -> bool:
	if _reward_animating:
		return true
	if _is_tween_running(_fade_tween):
		return true
	if _is_tween_running(_reward_tween):
		return true
	if _is_tween_running(_pulse_tween):
		return true
	for tw: Tween in _flight_tweens:
		if _is_tween_running(tw):
			return true
	return false


func flying_count() -> int:
	return _active_fishes.size()


func _ensure_ui() -> void:
	if _ui_built:
		return
	_ui_built = true

	backdrop = ColorRect.new()
	backdrop.name = "Backdrop"
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	backdrop.gui_input.connect(_on_backdrop_gui_input)
	add_child(backdrop)

	safe_area_container = SafeAreaContainerScript.new()
	safe_area_container.name = "SafeAreaContainer"
	safe_area_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(safe_area_container)

	var layout_vbox: VBoxContainer = VBoxContainer.new()
	layout_vbox.name = "LayoutVBox"
	layout_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	layout_vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	layout_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	safe_area_container.add_child(layout_vbox)

	# Keep the sleeping board softly visible above while buttons sit in the bottom third.
	_top_spacer = Control.new()
	_top_spacer.name = "TopSpacer"
	_top_spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_top_spacer.size_flags_stretch_ratio = 1.25
	_top_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layout_vbox.add_child(_top_spacer)

	card = PanelContainer.new()
	card.name = "Card"
	card.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	card.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	card.custom_minimum_size = Vector2(MAX_CARD_WIDTH, 0.0)
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	card.gui_input.connect(_on_card_gui_input)
	layout_vbox.add_child(card)

	var bottom_spacer: Control = Control.new()
	bottom_spacer.name = "BottomSpacer"
	bottom_spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	bottom_spacer.size_flags_stretch_ratio = 0.45
	bottom_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layout_vbox.add_child(bottom_spacer)

	var card_vbox: VBoxContainer = VBoxContainer.new()
	card_vbox.name = "CardVBox"
	card_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card_vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	card_vbox.add_theme_constant_override("separation", 12)
	card_vbox.mouse_filter = Control.MOUSE_FILTER_PASS
	card.add_child(card_vbox)

	_medallion = _CelebrationCatMedallion.new()
	_medallion.name = "SleepingCatMedallion"
	_medallion.custom_minimum_size = MEDALLION_SIZE
	_medallion.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_medallion.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card_vbox.add_child(_medallion)

	headline_label = Label.new()
	headline_label.name = "HeadlineLabel"
	headline_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	headline_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	headline_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	headline_label.add_theme_font_size_override("font_size", HEADLINE_FONT_SIZE)
	headline_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card_vbox.add_child(headline_label)

	level_title_label = Label.new()
	level_title_label.name = "LevelTitleLabel"
	level_title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	level_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	level_title_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	level_title_label.add_theme_font_size_override("font_size", TITLE_FONT_SIZE)
	level_title_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card_vbox.add_child(level_title_label)

	time_label = Label.new()
	time_label.name = "TimeLabel"
	time_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	time_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	time_label.add_theme_font_size_override("font_size", TITLE_FONT_SIZE)
	time_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	time_label.visible = false
	card_vbox.add_child(time_label)

	# Day 17: Perfect line with a small drawn star (shown when reward.perfect is true).
	_perfect_row = HBoxContainer.new()
	_perfect_row.name = "PerfectRow"
	_perfect_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_perfect_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_perfect_row.add_theme_constant_override("separation", 10)
	_perfect_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_perfect_row.visible = false
	card_vbox.add_child(_perfect_row)

	_perfect_star = _PerfectStar.new()
	_perfect_star.name = "PerfectStar"
	_perfect_star.custom_minimum_size = PERFECT_STAR_SIZE
	_perfect_star.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_perfect_star.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_perfect_star.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_perfect_row.add_child(_perfect_star)

	perfect_label = Label.new()
	perfect_label.name = "PerfectLabel"
	perfect_label.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	perfect_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	perfect_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	perfect_label.add_theme_font_size_override("font_size", PERFECT_FONT_SIZE)
	perfect_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	perfect_label.visible = false
	_perfect_row.add_child(perfect_label)

	extra_label = Label.new()
	extra_label.name = "ExtraLabel"
	extra_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	extra_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	extra_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	extra_label.add_theme_font_size_override("font_size", TITLE_FONT_SIZE + 4)
	extra_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	extra_label.visible = false
	card_vbox.add_child(extra_label)

	# Day 17: reward row (44 px FishIcon + '+N' base label + optional '+5 perfect' chip).
	_reward_row_box = PanelContainer.new()
	_reward_row_box.name = "RewardRow"
	_reward_row_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_reward_row_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_reward_row_box.visible = false
	card_vbox.add_child(_reward_row_box)

	var reward_flow: HFlowContainer = HFlowContainer.new()
	reward_flow.name = "RewardFlow"
	reward_flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	reward_flow.alignment = FlowContainer.ALIGNMENT_CENTER
	reward_flow.add_theme_constant_override("h_separation", 14)
	reward_flow.add_theme_constant_override("v_separation", 8)
	reward_flow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_reward_row_box.add_child(reward_flow)

	var base_group: HBoxContainer = HBoxContainer.new()
	base_group.name = "RewardBaseGroup"
	base_group.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	base_group.alignment = BoxContainer.ALIGNMENT_CENTER
	base_group.add_theme_constant_override("separation", 10)
	base_group.mouse_filter = Control.MOUSE_FILTER_IGNORE
	reward_flow.add_child(base_group)

	_reward_fish_icon = FishIconScript.new()
	_reward_fish_icon.name = "RewardFishIcon"
	_reward_fish_icon.custom_minimum_size = REWARD_FISH_SIZE
	_reward_fish_icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_reward_fish_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_reward_fish_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	base_group.add_child(_reward_fish_icon)

	_reward_amount_label = Label.new()
	_reward_amount_label.name = "RewardAmountLabel"
	_reward_amount_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_reward_amount_label.add_theme_font_size_override("font_size", REWARD_FONT_SIZE)
	_reward_amount_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	base_group.add_child(_reward_amount_label)

	_perfect_bonus_chip = PanelContainer.new()
	_perfect_bonus_chip.name = "PerfectBonusChip"
	_perfect_bonus_chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_perfect_bonus_chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_perfect_bonus_chip.visible = false
	_perfect_bonus_chip.resized.connect(_on_perfect_chip_resized)
	reward_flow.add_child(_perfect_bonus_chip)

	_perfect_bonus_label = Label.new()
	_perfect_bonus_label.name = "PerfectBonusLabel"
	_perfect_bonus_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_perfect_bonus_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_perfect_bonus_label.add_theme_font_size_override("font_size", BONUS_CHIP_FONT_SIZE)
	_perfect_bonus_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_perfect_bonus_chip.add_child(_perfect_bonus_label)

	var action_spacer: Control = Control.new()
	action_spacer.name = "ActionSpacer"
	action_spacer.custom_minimum_size = Vector2(0.0, 8.0)
	action_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card_vbox.add_child(action_spacer)

	next_button = Button.new()
	next_button.name = "NextButton"
	next_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	next_button.custom_minimum_size = Vector2(0.0, NEXT_BUTTON_HEIGHT)
	next_button.add_theme_font_size_override("font_size", NEXT_FONT_SIZE)
	next_button.pressed.connect(_on_next_pressed)
	card_vbox.add_child(next_button)

	menu_button = Button.new()
	menu_button.name = "MenuButton"
	menu_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	menu_button.custom_minimum_size = Vector2(MENU_BUTTON_MIN_WIDTH, MENU_BUTTON_HEIGHT)
	menu_button.add_theme_font_size_override("font_size", MENU_FONT_SIZE)
	menu_button.pressed.connect(_on_menu_pressed)
	card_vbox.add_child(menu_button)

	# Day 17: fish counter pill in the top-right of the safe area (outside the card).
	_fish_pill = PanelContainer.new()
	_fish_pill.name = "FishCounterPill"
	_fish_pill.size_flags_horizontal = Control.SIZE_SHRINK_END
	_fish_pill.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_fish_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fish_pill.visible = false
	_fish_pill.resized.connect(_on_fish_pill_resized)
	safe_area_container.add_child(_fish_pill)

	var pill_row: HBoxContainer = HBoxContainer.new()
	pill_row.name = "FishPillRow"
	pill_row.alignment = BoxContainer.ALIGNMENT_CENTER
	pill_row.add_theme_constant_override("separation", 10)
	pill_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fish_pill.add_child(pill_row)

	_pill_fish_icon = FishIconScript.new()
	_pill_fish_icon.name = "PillFishIcon"
	_pill_fish_icon.custom_minimum_size = PILL_FISH_SIZE
	_pill_fish_icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_pill_fish_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_pill_fish_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pill_row.add_child(_pill_fish_icon)

	fish_counter_label = Label.new()
	fish_counter_label.name = "FishCounterLabel"
	fish_counter_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	fish_counter_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	fish_counter_label.add_theme_font_size_override("font_size", FISH_COUNTER_FONT_SIZE)
	fish_counter_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fish_counter_label.visible = false
	pill_row.add_child(fish_counter_label)

	# Day 17: full-rect child Control above the card drawing flying fish (mouse ignored).
	_fly_layer = Control.new()
	_fly_layer.name = "FlyingFishLayer"
	_fly_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fly_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fly_layer.draw.connect(_draw_flying_fish)
	add_child(_fly_layer)


func _connect_signals() -> void:
	if not resized.is_connected(_on_resized):
		resized.connect(_on_resized)
	var palette_node: Node = _get_palette()
	if palette_node != null and palette_node.has_signal("theme_changed"):
		if not palette_node.is_connected("theme_changed", _on_theme_changed):
			palette_node.connect("theme_changed", _on_theme_changed)


func _disconnect_signals() -> void:
	if resized.is_connected(_on_resized):
		resized.disconnect(_on_resized)
	var palette_node: Node = _get_palette()
	if palette_node != null and palette_node.has_signal("theme_changed"):
		if palette_node.is_connected("theme_changed", _on_theme_changed):
			palette_node.disconnect("theme_changed", _on_theme_changed)


func _on_resized() -> void:
	_update_card_width()


func _on_fish_pill_resized() -> void:
	if _fish_pill != null:
		_fish_pill.pivot_offset = _fish_pill.size * 0.5


func _on_perfect_chip_resized() -> void:
	if _perfect_bonus_chip != null:
		_perfect_bonus_chip.pivot_offset = _perfect_bonus_chip.size * 0.5


func _update_card_width() -> void:
	if card == null:
		return
	var card_w: float = _current_card_width()
	card.custom_minimum_size = Vector2(card_w, 0.0)
	if menu_button != null:
		var menu_w: float = clampf(card_w * 0.54, 200.0, MENU_BUTTON_MIN_WIDTH)
		menu_button.custom_minimum_size = Vector2(menu_w, MENU_BUTTON_HEIGHT)
	var card_style: StyleBox = card.get_theme_stylebox("panel")
	if card_style is StyleBoxFlat:
		var pad_x: float = 20.0 if card_w < 400.0 else 30.0
		var flat: StyleBoxFlat = card_style as StyleBoxFlat
		flat.content_margin_left = pad_x
		flat.content_margin_right = pad_x
	_update_perfect_wrap(card_w)


func _current_card_width() -> float:
	var avail_w: float = size.x
	if avail_w <= 0.0:
		avail_w = MAX_CARD_WIDTH + CARD_SIDE_MARGIN
	return clampf(avail_w - CARD_SIDE_MARGIN, 280.0, MAX_CARD_WIDTH)


func _update_perfect_wrap(card_w: float) -> void:
	if perfect_label == null:
		return
	var pad_x: float = 20.0 if card_w < 400.0 else 30.0
	var inner_w: float = maxf(160.0, card_w - pad_x * 2.0)
	var font: Font = perfect_label.get_theme_font("font")
	if font == null:
		font = ThemeDB.fallback_font
	var text_w: float = 0.0
	if font != null and not perfect_label.text.is_empty():
		text_w = font.get_string_size(perfect_label.text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, PERFECT_FONT_SIZE).x
	var needed_w: float = text_w + PERFECT_STAR_SIZE.x + 12.0
	if needed_w <= inner_w:
		perfect_label.autowrap_mode = TextServer.AUTOWRAP_OFF
		perfect_label.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		perfect_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	else:
		perfect_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		perfect_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		perfect_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT


func _on_backdrop_gui_input(event: InputEvent) -> void:
	if _should_skip_on_input(event):
		if backdrop != null and backdrop.is_inside_tree():
			backdrop.accept_event()
		skip_animation()


func _on_card_gui_input(event: InputEvent) -> void:
	if _should_skip_on_input(event):
		if card != null and card.is_inside_tree():
			card.accept_event()
		skip_animation()


func _should_skip_on_input(event: InputEvent) -> bool:
	if not _is_open or not visible or not is_animating():
		return false
	if event is InputEventScreenTouch:
		return (event as InputEventScreenTouch).pressed
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		return mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed
	return false


func _on_next_pressed() -> void:
	if not _is_open:
		return
	skip_animation()
	_play_sfx(&"ui_tap")
	next_pressed.emit()


func _on_menu_pressed() -> void:
	if not _is_open:
		return
	skip_animation()
	_play_sfx(&"ui_tap")
	menu_pressed.emit()


func _sync_reward_visibility() -> void:
	var show_pill: bool = _is_open and _has_reward
	var show_perfect: bool = _is_open and _has_reward and _reward_perfect
	var show_reward_row: bool = _is_open and _has_reward and _reward_granted
	var show_bonus_chip: bool = show_reward_row and _reward_bonus > 0

	if _top_spacer != null:
		_top_spacer.custom_minimum_size = Vector2(0.0, TOP_PILL_CLEARANCE if show_pill else 0.0)
	if _fish_pill != null:
		_fish_pill.visible = show_pill
	if fish_counter_label != null:
		fish_counter_label.visible = show_pill
	if _perfect_row != null:
		_perfect_row.visible = show_perfect
	if perfect_label != null:
		perfect_label.visible = show_perfect
	if _reward_row_box != null:
		_reward_row_box.visible = show_reward_row
	reward_row = _reward_row_box if show_reward_row else null
	if _perfect_bonus_chip != null:
		_perfect_bonus_chip.visible = show_bonus_chip


func _resolve_reward_fish_bounds() -> void:
	if not _has_reward:
		_fish_before = 0
		_fish_after = 0
		return
	if _has_explicit_fish_before:
		_fish_before = maxi(0, int(_reward.get("fish_before", 0)))
	else:
		var cur_fish: int = _current_game_fish()
		_fish_before = maxi(0, cur_fish - _reward_total) if _reward_granted else cur_fish
	_fish_after = _fish_before + _reward_total if _reward_granted else _fish_before


func _start_reward_sequence() -> void:
	if not _is_open or not _reward_animating or not is_inside_tree():
		return
	_kill_reward_tween()
	_reward_tween = create_tween()
	_reward_tween.tween_method(_on_count_step, 0.0, float(_reward_base), COUNT_DURATION) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	if _reward_bonus > 0 and _perfect_bonus_chip != null:
		_reward_tween.tween_callback(_prepare_perfect_chip_pivot)
		_reward_tween.tween_property(_perfect_bonus_chip, "scale", Vector2.ONE, CHIP_POP_DURATION) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		_reward_tween.parallel().tween_property(_perfect_bonus_chip, "modulate:a", 1.0, CHIP_POP_DURATION * 0.7) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_reward_tween.tween_callback(_launch_flying_fish)


func _on_count_step(value: float) -> void:
	_set_displayed_base(clampi(roundi(value), 0, _reward_base))


func _prepare_perfect_chip_pivot() -> void:
	if _perfect_bonus_chip != null:
		_perfect_bonus_chip.pivot_offset = _perfect_bonus_chip.size * 0.5


func _launch_flying_fish() -> void:
	if not _is_open or not _reward_animating or not is_inside_tree():
		return
	if _reward_total <= 0:
		_set_displayed_fish(_fish_after)
		_reward_animating = false
		return

	_kill_flight_tweens()
	_clear_flying_fish()

	var fish_count: int = clampi(floori(float(_reward_total) / 5.0), MIN_FLY_FISH, MAX_FLY_FISH)
	_fish_total_flights = fish_count
	_fish_landed_count = 0

	var layer_size: Vector2 = _fly_layer.size if (_fly_layer != null and _fly_layer.size.x > 0.0 and _fly_layer.size.y > 0.0) else Vector2(720.0, 1280.0)
	var start_pos: Vector2 = _reward_origin_in_layer(layer_size)
	var end_pos: Vector2 = _pill_target_in_layer(layer_size)
	var mid: Vector2 = (start_pos + end_pos) * 0.5
	var vertical_lift: float = clampf(absf(start_pos.y - end_pos.y) * 0.30, 90.0, 200.0)

	for i: int in range(fish_count):
		var lane: float = float((i % 3) - 1)
		var fish: _FlyingFish = _FlyingFish.new()
		fish.p0 = start_pos + Vector2(lane * 10.0, absf(lane) * 5.0)
		fish.p2 = end_pos
		var ctrl_x: float = clampf(mid.x - 75.0 + lane * 42.0, 48.0, maxf(48.0, layer_size.x - 48.0))
		var ctrl_y: float = maxf(24.0, mid.y - vertical_lift - absf(lane) * 20.0)
		fish.p1 = Vector2(ctrl_x, ctrl_y)
		fish.pos = fish.p0
		fish.face_left = end_pos.x < start_pos.x
		fish.scale_factor = 0.85
		fish.alpha = 0.35

		var tw: Tween = create_tween()
		_flight_tweens.append(tw)
		var delay: float = float(i) * FISH_STAGGER_SEC
		if delay > 0.0:
			tw.tween_interval(delay)
			tw.tween_callback(_on_fish_takeoff.bind(fish))
		else:
			_on_fish_takeoff(fish)
		tw.tween_method(_on_fish_step.bind(fish), 0.0, 1.0, FISH_FLIGHT_SEC) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		tw.tween_callback(_on_fish_landed.bind(fish))


func _reward_origin_in_layer(layer_size: Vector2) -> Vector2:
	if _fly_layer == null:
		return Vector2(layer_size.x * 0.5, layer_size.y * 0.62)
	var to_layer: Transform2D = _fly_layer.get_global_transform().affine_inverse()
	if _reward_fish_icon != null and _reward_fish_icon.size.x > 0.0 and _reward_fish_icon.size.y > 0.0:
		return to_layer * (_reward_fish_icon.get_global_transform() * (_reward_fish_icon.size * 0.5))
	if _reward_row_box != null and _reward_row_box.size.x > 0.0 and _reward_row_box.size.y > 0.0:
		return to_layer * (_reward_row_box.get_global_transform() * (_reward_row_box.size * 0.5))
	return Vector2(layer_size.x * 0.5, layer_size.y * 0.62)


func _pill_target_in_layer(layer_size: Vector2) -> Vector2:
	if _fly_layer == null:
		return Vector2(layer_size.x - 84.0, 52.0)
	var to_layer: Transform2D = _fly_layer.get_global_transform().affine_inverse()
	if _pill_fish_icon != null and _pill_fish_icon.size.x > 0.0 and _pill_fish_icon.size.y > 0.0:
		return to_layer * (_pill_fish_icon.get_global_transform() * (_pill_fish_icon.size * 0.5))
	if _fish_pill != null and _fish_pill.size.x > 0.0 and _fish_pill.size.y > 0.0:
		return to_layer * (_fish_pill.get_global_transform() * (_fish_pill.size * 0.5))
	return Vector2(layer_size.x - 84.0, 52.0)


func _on_fish_takeoff(fish: _FlyingFish) -> void:
	if not _is_open or not _reward_animating:
		return
	fish.pos = fish.p0
	fish.alpha = 0.35
	fish.scale_factor = 0.85
	if not _active_fishes.has(fish):
		_active_fishes.append(fish)
	if _fly_layer != null:
		_fly_layer.queue_redraw()


func _on_fish_step(t: float, fish: _FlyingFish) -> void:
	if not _is_open or not _reward_animating:
		return
	var u: float = clampf(t, 0.0, 1.0)
	var inv: float = 1.0 - u
	fish.pos = (inv * inv) * fish.p0 + (2.0 * inv * u) * fish.p1 + (u * u) * fish.p2
	var deriv: Vector2 = 2.0 * inv * (fish.p1 - fish.p0) + 2.0 * u * (fish.p2 - fish.p1)
	if deriv.length_squared() > 0.01:
		var dx: float = -deriv.x if fish.face_left else deriv.x
		var raw_angle: float = atan2(deriv.y, maxf(1.0, dx))
		if fish.face_left:
			raw_angle = -raw_angle
		fish.rot = clampf(raw_angle * 0.40, -0.40, 0.40)
	fish.scale_factor = 0.85 + 0.25 * sin(PI * u)
	fish.alpha = clampf(0.35 + (u / 0.12) * 0.65, 0.35, 1.0)
	if _fly_layer != null:
		_fly_layer.queue_redraw()


func _on_fish_landed(fish: _FlyingFish) -> void:
	if not _is_open or not _reward_animating:
		return
	var idx: int = _active_fishes.find(fish)
	if idx >= 0:
		_active_fishes.remove_at(idx)
	if _fly_layer != null:
		_fly_layer.queue_redraw()

	_fish_landed_count += 1
	if _fish_landed_count >= _fish_total_flights:
		_set_displayed_fish(_fish_after)
		_reward_animating = false
		_flight_tweens.clear()
	else:
		var step_total: int = roundi(float(_reward_total) * float(_fish_landed_count) / float(_fish_total_flights))
		_set_displayed_fish(_fish_before + step_total)

	_pulse_fish_pill()
	_play_sfx(&"fish_fly")
	HapticsScript.tick()


func _pulse_fish_pill() -> void:
	if _fish_pill == null or not is_inside_tree():
		return
	_kill_pulse_tween()
	_fish_pill.pivot_offset = _fish_pill.size * 0.5
	_fish_pill.scale = Vector2.ONE
	_pulse_tween = create_tween()
	_pulse_tween.tween_property(
		_fish_pill,
		"scale",
		Vector2(PILL_PULSE_SCALE, PILL_PULSE_SCALE),
		PILL_PULSE_DURATION * 0.45
	).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_pulse_tween.tween_property(
		_fish_pill,
		"scale",
		Vector2.ONE,
		PILL_PULSE_DURATION * 0.55
	).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)


func _draw_flying_fish() -> void:
	if _fly_layer == null or _active_fishes.is_empty():
		return
	for fish: _FlyingFish in _active_fishes:
		if fish.alpha <= 0.001:
			continue
		var sz: Vector2 = FLY_FISH_SIZE * fish.scale_factor
		var body: Color = Color(_fly_body_color.r, _fly_body_color.g, _fly_body_color.b, _fly_body_color.a * fish.alpha)
		var ink: Color = Color(_fly_ink_color.r, _fly_ink_color.g, _fly_ink_color.b, _fly_ink_color.a * fish.alpha)
		_fly_layer.draw_set_transform(fish.pos, fish.rot, Vector2.ONE)
		FishIconScript.draw_fish(_fly_layer, Rect2(-sz * 0.5, sz), body, ink, fish.face_left)
	_fly_layer.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _clear_flying_fish() -> void:
	if not _active_fishes.is_empty():
		_active_fishes.clear()
		if _fly_layer != null:
			_fly_layer.queue_redraw()


func _set_displayed_base(amount: int) -> void:
	_displayed_base = maxi(0, amount)
	if _reward_amount_label != null:
		_reward_amount_label.text = _format_fish_gain(_displayed_base)


func _set_displayed_fish(amount: int) -> void:
	_displayed_fish = maxi(0, amount)
	if fish_counter_label != null:
		fish_counter_label.text = _format_fish_count(_displayed_fish)


func _is_tween_running(tw: Tween) -> bool:
	return tw != null and tw.is_valid() and tw.is_running()


func _kill_fade_tween() -> void:
	if _fade_tween != null and _fade_tween.is_valid():
		_fade_tween.kill()
	_fade_tween = null


func _kill_reward_tween() -> void:
	if _reward_tween != null and _reward_tween.is_valid():
		_reward_tween.kill()
	_reward_tween = null


func _kill_pulse_tween() -> void:
	if _pulse_tween != null and _pulse_tween.is_valid():
		_pulse_tween.kill()
	_pulse_tween = null


func _kill_flight_tweens() -> void:
	for tw: Tween in _flight_tweens:
		if tw != null and tw.is_valid():
			tw.kill()
	_flight_tweens.clear()


func _kill_all_tweens() -> void:
	_kill_fade_tween()
	_kill_reward_tween()
	_kill_pulse_tween()
	_kill_flight_tweens()


func _refresh_texts() -> void:
	if headline_label != null:
		headline_label.text = _format_headline()
	if level_title_label != null:
		level_title_label.text = _format_level_title()
	if perfect_label != null:
		perfect_label.text = tr("RESULT_PERFECT")
		_update_perfect_wrap(_current_card_width())
	if extra_label != null:
		var parts: PackedStringArray = PackedStringArray()
		for k: String in _extra_keys:
			var line: String = tr(k)
			if _extra_args.has(k) and line.contains("%d"):
				line = line % int(_extra_args[k])
			parts.append(line)
		extra_label.text = "  ·  ".join(parts)
		extra_label.visible = not _extra_keys.is_empty()
	if time_label != null:
		time_label.visible = _time_ms >= 0
		time_label.text = "%s  %s" % [tr("TIME_LABEL"), format_time(_time_ms)] if _time_ms >= 0 else ""
	if _reward_amount_label != null:
		_reward_amount_label.text = _format_fish_gain(_displayed_base)
	if _perfect_bonus_label != null:
		_perfect_bonus_label.text = _format_perfect_bonus(_reward_bonus) if _reward_perfect \
				else _format_fish_gain(_reward_bonus)
	if fish_counter_label != null:
		fish_counter_label.text = _format_fish_count(_displayed_fish)
	if next_button != null:
		next_button.text = tr(_next_key if not _next_key.is_empty() else "NEXT_LEVEL")
	if menu_button != null:
		menu_button.text = tr("MAIN_MENU")


## "m:ss" (minutes are not wrapped into hours): 83000 -> "1:23", 5000 -> "0:05".
static func format_time(ms: int) -> String:
	var total_s: int = floori(maxi(0, ms) / 1000.0)
	return "%d:%02d" % [floori(total_s / 60.0), total_s % 60]


func _format_headline() -> String:
	var key: String = _headline_key if not _headline_key.is_empty() else "RESULT_ALL_ASLEEP"
	var pattern: String = tr(key)
	if not _headline_arg.is_empty() and pattern.count("%s") == 1:
		return pattern % tr(_headline_arg)
	return pattern


func _format_fish_gain(amount: int) -> String:
	var pattern: String = tr("RESULT_FISH")
	if pattern.contains("%"):
		return pattern % amount
	return "+%d" % amount


func _format_perfect_bonus(bonus: int) -> String:
	var pattern: String = tr("RESULT_PERFECT_BONUS")
	if pattern.contains("%"):
		return pattern % bonus
	return "+%d" % bonus


func _format_fish_count(amount: int) -> String:
	var pattern: String = tr("FISH_COUNT")
	if pattern.contains("%"):
		return pattern % amount
	return str(amount)


func _format_level_title() -> String:
	var level_str: String = _format_tr("LEVEL_N", _level_number) if _level_number > 0 else ""
	if _raw_title_text.is_empty():
		return level_str
	var resolved_title: String = tr(_raw_title_text)
	if _level_number > 0 and not resolved_title.contains(str(_level_number)):
		return "%s  ·  %s" % [level_str, resolved_title]
	return resolved_title


func _format_tr(key: String, value: int) -> String:
	var pattern: String = tr(key)
	if pattern.contains("%"):
		return pattern % value
	return "%s %d" % [pattern, value]


func _apply_palette() -> void:
	var is_night: bool = _is_night_mode()
	var bg_col: Color = _palette_color("bg")
	var text_col: Color = _palette_color("text")
	var grid_col: Color = _palette_color("grid")
	var positive_col: Color = _palette_color("positive")
	var border_col: Color = grid_col.lightened(0.16) if is_night else grid_col.darkened(0.08)
	var shadow_col: Color = Color(0.0, 0.0, 0.0, 0.28) if is_night else Color(text_col.r, text_col.g, text_col.b, 0.16)
	var honey_col: Color = _palette_blanket_color(FishIconScript.BODY_BLANKET_INDEX)
	var lamp_col: Color = _palette_color("lamp")

	_fly_body_color = honey_col
	_fly_ink_color = text_col
	if _fly_layer != null and not _active_fishes.is_empty():
		_fly_layer.queue_redraw()

	if backdrop != null:
		if is_night:
			var night_dim: Color = bg_col.darkened(0.55)
			backdrop.color = Color(night_dim.r, night_dim.g, night_dim.b, 0.64)
		else:
			backdrop.color = Color(text_col.r, text_col.g, text_col.b, 0.40)

	if card != null:
		var card_fill: Color = bg_col.lerp(grid_col, 0.35) if is_night else bg_col
		var card_shadow: Color = Color(0.0, 0.0, 0.0, 0.36) if is_night else Color(text_col.r, text_col.g, text_col.b, 0.22)
		var card_box: StyleBoxFlat = _make_rounded_box(
			card_fill,
			CARD_CORNER_RADIUS,
			border_col,
			2,
			card_shadow,
			18,
			Vector2(0.0, 8.0)
		)
		var pad_x: float = 20.0 if _current_card_width() < 400.0 else 30.0
		card_box.content_margin_left = pad_x
		card_box.content_margin_top = 30.0
		card_box.content_margin_right = pad_x
		card_box.content_margin_bottom = 28.0
		card.add_theme_stylebox_override("panel", card_box)

	if _medallion != null:
		var halo_col: Color = Color(positive_col.r, positive_col.g, positive_col.b, 0.24 if is_night else 0.22)
		var fur_col: Color = _palette_blanket_color(4)
		var cheek_col: Color = _palette_blanket_color(5)
		var face_ink: Color = bg_col if is_night else text_col
		var z_col: Color = lamp_col if is_night else positive_col.darkened(0.18)
		_medallion.apply_colors(halo_col, positive_col, fur_col, face_ink, cheek_col, z_col)

	if headline_label != null:
		headline_label.add_theme_color_override("font_color", text_col)

	if level_title_label != null:
		level_title_label.add_theme_color_override(
			"font_color",
			Color(text_col.r, text_col.g, text_col.b, 0.80)
		)

	if time_label != null:
		time_label.add_theme_color_override("font_color", text_col)
	if extra_label != null:
		extra_label.add_theme_color_override("font_color", text_col)

	if _perfect_star != null:
		var star_fill: Color = lamp_col if is_night else honey_col
		var star_outline: Color = bg_col if is_night else text_col
		var star_glow: Color = Color(star_fill.r, star_fill.g, star_fill.b, 0.24 if is_night else 0.30)
		_perfect_star.apply_colors(star_fill, star_outline, star_glow)

	if perfect_label != null:
		var perfect_text_col: Color = lamp_col if is_night else positive_col.darkened(0.34)
		perfect_label.add_theme_color_override("font_color", perfect_text_col)

	if _reward_row_box != null:
		var reward_fill: Color = grid_col.lerp(bg_col, 0.25) if is_night else grid_col.lerp(bg_col, 0.42)
		var reward_box: StyleBoxFlat = _make_rounded_box(
			reward_fill,
			REWARD_BOX_CORNER_RADIUS,
			border_col,
			2,
			Color(0.0, 0.0, 0.0, 0.0),
			0,
			Vector2.ZERO
		)
		reward_box.content_margin_left = 18.0
		reward_box.content_margin_top = 12.0
		reward_box.content_margin_right = 18.0
		reward_box.content_margin_bottom = 12.0
		_reward_row_box.add_theme_stylebox_override("panel", reward_box)

	if _reward_fish_icon != null:
		_reward_fish_icon.queue_redraw()
	if _reward_amount_label != null:
		_reward_amount_label.add_theme_color_override("font_color", text_col)

	if _perfect_bonus_chip != null:
		var chip_box: StyleBoxFlat = _make_rounded_box(
			honey_col,
			CHIP_CORNER_RADIUS,
			honey_col.darkened(0.14),
			2,
			Color(0.0, 0.0, 0.0, 0.0),
			0,
			Vector2.ZERO
		)
		chip_box.content_margin_left = 14.0
		chip_box.content_margin_top = 6.0
		chip_box.content_margin_right = 14.0
		chip_box.content_margin_bottom = 6.0
		_perfect_bonus_chip.add_theme_stylebox_override("panel", chip_box)

	if _perfect_bonus_label != null:
		var chip_text_col: Color = bg_col if is_night else text_col
		_perfect_bonus_label.add_theme_color_override("font_color", chip_text_col)

	if _fish_pill != null:
		var pill_fill: Color = bg_col.lerp(grid_col, 0.40) if is_night else bg_col
		var pill_shadow: Color = Color(0.0, 0.0, 0.0, 0.34) if is_night else Color(text_col.r, text_col.g, text_col.b, 0.20)
		var pill_box: StyleBoxFlat = _make_rounded_box(
			pill_fill,
			PILL_CORNER_RADIUS,
			border_col,
			2,
			pill_shadow,
			8,
			Vector2(0.0, 4.0)
		)
		pill_box.content_margin_left = 18.0
		pill_box.content_margin_top = 10.0
		pill_box.content_margin_right = 22.0
		pill_box.content_margin_bottom = 10.0
		_fish_pill.add_theme_stylebox_override("panel", pill_box)

	if _pill_fish_icon != null:
		_pill_fish_icon.queue_redraw()
	if fish_counter_label != null:
		fish_counter_label.add_theme_color_override("font_color", text_col)

	if next_button != null:
		var next_text_col: Color = bg_col if is_night else text_col
		_apply_button_palette(
			next_button,
			positive_col,
			positive_col.darkened(0.12),
			next_text_col,
			shadow_col,
			28.0
		)

	if menu_button != null:
		_apply_button_palette(
			menu_button,
			grid_col,
			border_col,
			text_col,
			shadow_col,
			24.0
		)


func _apply_button_palette(
	button: Button,
	fill: Color,
	border: Color,
	label_color: Color,
	shadow_color: Color,
	margin_x: float
) -> void:
	var normal_box: StyleBoxFlat = _make_rounded_box(
		fill,
		BUTTON_CORNER_RADIUS,
		border,
		2,
		shadow_color,
		8,
		Vector2(0.0, 4.0)
	)
	_set_box_margins(normal_box, margin_x, 18.0)

	var hover_box: StyleBoxFlat = _make_rounded_box(
		fill.lightened(0.05),
		BUTTON_CORNER_RADIUS,
		border.darkened(0.05),
		2,
		shadow_color,
		10,
		Vector2(0.0, 5.0)
	)
	_set_box_margins(hover_box, margin_x, 18.0)

	var pressed_box: StyleBoxFlat = _make_rounded_box(
		fill.darkened(0.08),
		BUTTON_CORNER_RADIUS,
		border.darkened(0.10),
		2,
		shadow_color,
		3,
		Vector2(0.0, 1.0)
	)
	_set_box_margins(pressed_box, margin_x, 18.0)

	var disabled_box: StyleBoxFlat = _make_rounded_box(
		Color(fill.r, fill.g, fill.b, 0.65),
		BUTTON_CORNER_RADIUS,
		Color(border.r, border.g, border.b, 0.65),
		2,
		Color(shadow_color.r, shadow_color.g, shadow_color.b, 0.0),
		0,
		Vector2.ZERO
	)
	_set_box_margins(disabled_box, margin_x, 18.0)

	button.add_theme_stylebox_override("normal", normal_box)
	button.add_theme_stylebox_override("hover", hover_box)
	button.add_theme_stylebox_override("pressed", pressed_box)
	button.add_theme_stylebox_override("hover_pressed", pressed_box.duplicate() as StyleBoxFlat)
	button.add_theme_stylebox_override("disabled", disabled_box)

	var pressed_text: Color = label_color.darkened(0.10)
	var disabled_text: Color = Color(label_color.r, label_color.g, label_color.b, 0.45)
	button.add_theme_color_override("font_color", label_color)
	button.add_theme_color_override("font_hover_color", label_color)
	button.add_theme_color_override("font_pressed_color", pressed_text)
	button.add_theme_color_override("font_hover_pressed_color", pressed_text)
	button.add_theme_color_override("font_focus_color", label_color)
	button.add_theme_color_override("font_disabled_color", disabled_text)


func _make_rounded_box(
	fill: Color,
	radius: int,
	border: Color,
	border_width: int,
	shadow: Color,
	shadow_size: int,
	shadow_offset: Vector2
) -> StyleBoxFlat:
	var box: StyleBoxFlat = StyleBoxFlat.new()
	box.bg_color = fill
	box.corner_radius_top_left = radius
	box.corner_radius_top_right = radius
	box.corner_radius_bottom_right = radius
	box.corner_radius_bottom_left = radius
	box.corner_detail = CORNER_DETAIL
	box.anti_aliasing = true
	box.anti_aliasing_size = 1.0
	box.border_width_left = border_width
	box.border_width_top = border_width
	box.border_width_right = border_width
	box.border_width_bottom = border_width
	box.border_color = border
	box.shadow_color = shadow
	box.shadow_size = shadow_size
	box.shadow_offset = shadow_offset
	return box


func _set_box_margins(box: StyleBoxFlat, margin_x: float, margin_y: float) -> void:
	box.content_margin_left = margin_x
	box.content_margin_top = margin_y
	box.content_margin_right = margin_x
	box.content_margin_bottom = margin_y


func _on_theme_changed(_is_night: bool) -> void:
	_apply_palette()


func _should_reduce_motion() -> bool:
	if not is_inside_tree():
		return false
	var sm: Node = get_node_or_null(^"/root/SaveManager")
	if sm != null and sm.has_method("get_value"):
		return bool(sm.call("get_value", "settings.reduce_motion", false))
	return false


func _current_game_fish() -> int:
	if not is_inside_tree():
		return 0
	var gs: Node = get_node_or_null(^"/root/GameState")
	if gs != null:
		var val: Variant = gs.get("fish")
		if val is int or val is float:
			return maxi(0, int(val))
	return 0


func _get_palette() -> Node:
	if not is_inside_tree():
		return null
	return get_node_or_null(^"/root/Palette")


func _get_audio() -> Node:
	if not is_inside_tree():
		return null
	return get_node_or_null(^"/root/Audio")


func _play_sfx(id: StringName) -> void:
	var audio: Node = _get_audio()
	if audio != null and audio.has_method("play_sfx"):
		audio.call("play_sfx", id)


func _is_night_mode() -> bool:
	var palette_node: Node = _get_palette()
	if palette_node != null and palette_node.has_method("is_night"):
		return bool(palette_node.call("is_night"))
	return false


func _palette_color(key: String) -> Color:
	var palette_node: Node = _get_palette()
	if palette_node != null and palette_node.has_method("color"):
		var col: Variant = palette_node.call("color", key)
		if col is Color:
			return col as Color
	var day_dict: Dictionary = PaletteScript.DAY
	if day_dict.has(key):
		var day_col: Variant = day_dict[key]
		if day_col is Color:
			return day_col as Color
	var night_dict: Dictionary = PaletteScript.NIGHT
	if night_dict.has(key):
		var night_col: Variant = night_dict[key]
		if night_col is Color:
			return night_col as Color
	return Color.WHITE


func _palette_blanket_color(index: int) -> Color:
	var palette_node: Node = _get_palette()
	if palette_node != null and palette_node.has_method("blanket_color"):
		var col: Variant = palette_node.call("blanket_color", index)
		if col is Color:
			return col as Color
	var blankets: Array = PaletteScript.BLANKETS
	var idx: int = posmod(index, blankets.size())
	var fallback_col: Variant = blankets[idx]
	if fallback_col is Color:
		return fallback_col as Color
	return Color.WHITE


class _FlyingFish extends RefCounted:
	var p0: Vector2 = Vector2.ZERO
	var p1: Vector2 = Vector2.ZERO
	var p2: Vector2 = Vector2.ZERO
	var pos: Vector2 = Vector2.ZERO
	var rot: float = 0.0
	var scale_factor: float = 1.0
	var alpha: float = 1.0
	var face_left: bool = false


class _PerfectStar extends Control:
	var _fill: Color = Color("#FFE29A")
	var _outline: Color = Color("#4A3B32")
	var _glow: Color = Color(1.0, 0.89, 0.60, 0.28)

	func apply_colors(fill: Color, outline: Color, glow: Color) -> void:
		_fill = fill
		_outline = outline
		_glow = glow
		queue_redraw()

	func _draw() -> void:
		var s: float = minf(size.x, size.y)
		if s < 8.0:
			return
		var c: Vector2 = size * 0.5
		var outer_r: float = s * 0.44
		var inner_r: float = outer_r * 0.46
		draw_circle(c, outer_r * 1.08, _glow)
		var pts: PackedVector2Array = PackedVector2Array()
		for i: int in range(10):
			var ang: float = float(i) * PI / 5.0 - PI * 0.5
			var rad: float = outer_r if (i % 2 == 0) else inner_r
			pts.append(c + Vector2(cos(ang), sin(ang)) * rad)
		draw_colored_polygon(pts, _fill)
		var closed: PackedVector2Array = pts.duplicate()
		closed.append(pts[0])
		draw_polyline(closed, Color(_outline.r, _outline.g, _outline.b, 0.62), maxf(1.5, s * 0.065), true)


class _CelebrationCatMedallion extends Control:
	var _halo: Color = Color.TRANSPARENT
	var _ring: Color = Color.TRANSPARENT
	var _fur: Color = Color.TRANSPARENT
	var _ink: Color = Color.TRANSPARENT
	var _cheek: Color = Color.TRANSPARENT
	var _z_col: Color = Color.TRANSPARENT

	func apply_colors(halo: Color, ring: Color, fur: Color, ink: Color, cheek: Color, z_col: Color) -> void:
		_halo = halo
		_ring = ring
		_fur = fur
		_ink = ink
		_cheek = cheek
		_z_col = z_col
		queue_redraw()

	func _draw() -> void:
		var s: float = minf(size.x, size.y)
		if s < 24.0:
			return
		var center: Vector2 = size * 0.5
		var outer_r: float = s * 0.46
		var lw: float = clampf(s * 0.028, 1.8, 2.8)

		# Soft circular pastel halo behind the sleeping kitty.
		draw_circle(center, outer_r, _halo)
		draw_arc(center, outer_r, 0.0, TAU, 36, Color(_ring.r, _ring.g, _ring.b, 0.55), lw, true)

		var head_c: Vector2 = center + Vector2(-s * 0.03, s * 0.06)
		var rx: float = s * 0.24
		var ry: float = s * 0.19

		# Soft cozy ears.
		var left_ear: PackedVector2Array = PackedVector2Array([
			head_c + Vector2(-rx * 0.85, -ry * 0.18),
			head_c + Vector2(-rx * 0.72, -ry * 1.32),
			head_c + Vector2(-rx * 0.14, -ry * 0.76),
		])
		var right_ear: PackedVector2Array = PackedVector2Array([
			head_c + Vector2(rx * 0.14, -ry * 0.76),
			head_c + Vector2(rx * 0.72, -ry * 1.32),
			head_c + Vector2(rx * 0.85, -ry * 0.18),
		])
		draw_colored_polygon(left_ear, _fur)
		draw_colored_polygon(right_ear, _fur)
		draw_polyline(_close_poly(left_ear), _ink, lw, true)
		draw_polyline(_close_poly(right_ear), _ink, lw, true)

		# Warm round head.
		var head_pts: PackedVector2Array = _ellipse_points(head_c, rx, ry, 28)
		draw_colored_polygon(head_pts, _fur)
		draw_polyline(_close_poly(head_pts), _ink, lw, true)

		# Rosy sleepy cheeks.
		var blush: Color = Color(_cheek.r, _cheek.g, _cheek.b, 0.52)
		draw_circle(head_c + Vector2(-rx * 0.54, ry * 0.22), rx * 0.17, blush)
		draw_circle(head_c + Vector2(rx * 0.54, ry * 0.22), rx * 0.17, blush)

		# Peaceful closed sleeping eyes.
		var eye_rx: float = rx * 0.22
		var eye_ry: float = ry * 0.17
		for side: float in [-1.0, 1.0]:
			var ec: Vector2 = head_c + Vector2(side * rx * 0.36, -ry * 0.04)
			var arc_pts: PackedVector2Array = PackedVector2Array()
			for i: int in range(9):
				var ang: float = lerpf(0.22, PI - 0.22, float(i) / 8.0)
				arc_pts.append(ec + Vector2(cos(ang) * eye_rx, sin(ang) * eye_ry))
			draw_polyline(arc_pts, _ink, lw * 0.9, true)

		# Tiny nose + happy sleepy :3 smile.
		draw_circle(head_c + Vector2(0.0, ry * 0.22), maxf(s * 0.025, 1.8), _cheek)
		var mouth_r: float = rx * 0.13
		var mouth_y: float = head_c.y + ry * 0.32
		for side: float in [-1.0, 1.0]:
			var mc: Vector2 = Vector2(head_c.x + side * mouth_r, mouth_y)
			var m_pts: PackedVector2Array = PackedVector2Array()
			for i: int in range(7):
				var ang: float = lerpf(0.2, PI - 0.2, float(i) / 6.0)
				m_pts.append(mc + Vector2(cos(ang) * mouth_r, sin(ang) * mouth_r * 0.7))
			draw_polyline(m_pts, _ink, lw * 0.72, true)

		# Two soft floating "z" letters drifting up-right.
		var font: Font = ThemeDB.fallback_font
		if font != null:
			var z1_size: int = maxi(14, int(round(s * 0.19)))
			var z2_size: int = maxi(11, int(round(s * 0.14)))
			draw_string(font, head_c + Vector2(rx * 0.78, -ry * 0.50), "z", HORIZONTAL_ALIGNMENT_LEFT, -1.0, z1_size, _z_col)
			draw_string(font, head_c + Vector2(rx * 1.18, -ry * 1.15), "z", HORIZONTAL_ALIGNMENT_LEFT, -1.0, z2_size, _z_col)

	func _ellipse_points(center: Vector2, rx: float, ry: float, segments: int) -> PackedVector2Array:
		var pts: PackedVector2Array = PackedVector2Array()
		pts.resize(segments)
		for i: int in range(segments):
			var ang: float = float(i) / float(segments) * TAU
			pts[i] = center + Vector2(cos(ang) * rx, sin(ang) * ry)
		return pts

	func _close_poly(pts: PackedVector2Array) -> PackedVector2Array:
		var closed: PackedVector2Array = pts.duplicate()
		if not closed.is_empty():
			closed.append(closed[0])
		return closed
