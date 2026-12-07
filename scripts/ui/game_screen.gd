class_name GameScreen
extends Control

## Placeholder game screen for Uykucu Kediler (Sleepy Cats).
## Provides safe-area layout, top bar, centered BoardArea panel for the Day 2
## Shikaku board, bottom action bar (undo/restart/hint), and a debug completion
## button.

const SafeAreaContainerScript = preload("res://scripts/ui/safe_area_container.gd")
const LevelEndSceneScript = preload("res://scripts/ui/level_end_scene.gd")
const RuleTipScript = preload("res://scripts/ui/rule_tip.gd")
const RewardsScript = preload("res://scripts/core/rewards.gd")
const SettingsScreenScript = preload("res://scripts/ui/settings_screen.gd")
const AppSettingsScript = preload("res://scripts/core/app_settings.gd")
const LastCatAutoScript = preload("res://scripts/core/last_cat_auto.gd")
const THEME_PATH: String = "res://ui/theme/main_theme.tres"

const BUTTON_CORNER_RADIUS: int = 28
const PANEL_CORNER_RADIUS: int = 32
const CORNER_DETAIL: int = 12
const MIN_BUTTON_HEIGHT: float = 96.0
const TOP_BUTTON_MIN_WIDTH: float = 140.0
const TOP_BUTTON_FONT_SIZE: int = 28
const LEVEL_FONT_SIZE: int = 30
const ACTION_FONT_SIZE: int = 24
const DEBUG_FONT_SIZE: int = 26

var safe_area_container: SafeAreaContainerScript
var back_button: Button
var settings_button: Button
var level_pill: PanelContainer
var level_label: Label
var board_area: Panel
var bottom_bar: HBoxContainer
var undo_button: Button
var restart_button: Button
var hint_button: Button
var debug_complete_button: Button
var sleep_progress: SleepProgress
var reader_bar: PanelContainer
var reader_label: Label
var settings_overlay: SettingsScreenScript
var zoom_reset_button: Button
var _reader_cell: Vector2i = Vector2i(-1, -1)
var _last_cat_timer: Timer = null
var _pending_auto_rect: Rect2i = Rect2i()
var _pending_auto_cat: CatData = null
var board_view: BoardView
var board_input: BoardInput
var board_state: BoardState
var level: LevelData
var undo_stack: UndoStack
var confirm_popup: ConfirmPopup
var level_end_scene: LevelEndSceneScript
var complete_overlay: LevelCompleteOverlay
var won: bool = false
var session: LevelSession = null   # play time and counters of this attempt (saved with the board)
var _played_level: int = 0
var _help: int = 0   # Day 13 invisible help level this board was built with
var _reward: Dictionary = {}   # Day 17: fish reward granted on solve (empty for debug / unrewarded)
# Day 18: daily puzzle mode. _daily_date (YYYY-MM-DD) not empty = this board is that date's daily puzzle:
# no journey save (board_in_progress), progress, rewards, help, tutorial or intro cards are touched.
var _daily_date: String = ""
var _daily_events: Array[Vector2i] = []   # (ms, +1 placed / -1 removed) for DailyPuzzle.flow_squares
var _daily_result: Dictionary = {}        # DailyPuzzle.on_solved result
var _last_route: String = ""              # last Router key this screen asked for (tests)
# Day 19: Bedtime Routine mode. _routine true = this board is board _routine_index of the night _routine_night:
# its board lives under the "routine" save key; no journey save, progress, rewards, help, tutorial or cards.
var _routine: bool = false
var _routine_night: String = ""
var _routine_index: int = 0
var _routine_after: int = -1              # SleepRoutine.on_board_solved result (next index) after the win
var _soft_mode_on: bool = false           # this screen turned Audio soft mode on
var good_night_scene: GoodNightScene = null   # routine only, created when the night's last board is solved
var night_sky: NightSky = null            # Day 19: calm star sky behind the board (visible at night only)
var owner_card: RoomOwnerCard = null
var _owner_card_done: bool = false
var signature_card: SignatureCard = null   # Day 16: the room's signature cat joins the album (finale)
var _signature_card_done: bool = false
var intro_card: IntroCard = null
const BIG_BED_WAVE_STEP := 0.06
const PEAK_END_SPEED := 0.7   # the peak level's end scene plays ~40% longer (design 7.5)
var _app_paused: bool = false      # app in background / window lost focus
var _exiting: bool = false
var _gesture_pending: bool = false # a touch began; its blanket_placed/removed has not arrived yet
var _move_precounted: bool = false # the winning move was counted before its blanket_placed arrived
var ghost_hand: GhostHand = null              # tutorial levels 1-5 only
var tutorial_caption: TutorialCaption = null  # tutorial levels 1-5 only
var tutorial: TutorialDirector = null         # tutorial levels 1-5 only
var pamuk_view: PamukView = null
var hint_controller: HintController = null
var rule_tip: RuleTipScript = null

var _cat_moods: Dictionary[Vector2i, int] = {}
var _moods_initialized: bool = false
## Day 20: Golden Guest cat index on every 15th generated journey level (-1 if none), shard result, and newly unlocked album cat.
var _golden_guest_idx: int = -1
var _golden_shard_result: Dictionary = {}
var _unlocked_cat_id: String = ""
## Day 22: Pajama Party weekly stage (0..6, -1 = off) and Zen Mode config ({} = off).
var _pajama_stage: int = -1
var _pajama_week: String = ""
var _pajama_result: Dictionary = {}
var _zen_config: Dictionary = {}

const SLEEP_WAVE_STEP := 0.08
const TUTORIAL_CAPTION_HEIGHT := 128.0   # top strip of the board area kept free for the caption
const CAT_SLEEP_SFX_COOLDOWN_MS: int = 250

var _background: ColorRect
var _room_backdrop: TextureRect
var _last_cat_sleep_sfx_ms: int = -CAT_SLEEP_SFX_COOLDOWN_MS


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if theme == null and ResourceLoader.exists(THEME_PATH):
		theme = load(THEME_PATH) as Theme
	# Day 18: take the daily date once; the next journey Play is never daily.
	_daily_date = GameState.daily_date
	GameState.daily_date = ""
	# Day 19: take the routine flag once (a daily date wins if both were set).
	_routine = GameState.routine_active and _daily_date.is_empty()
	GameState.routine_active = false
	# Day 22: take Pajama Party stage or Zen config once.
	_pajama_stage = GameState.pajama_stage if (_daily_date.is_empty() and not _routine) else -1
	GameState.pajama_stage = -1
	_zen_config = GameState.zen_config.duplicate(true) if (_daily_date.is_empty() and not _routine and _pajama_stage < 0) else {}
	GameState.zen_config = {}

	_build_ui()
	_connect_signals()
	_load_level()
	if is_routine():
		_set_soft_mode(true)   # quieter sound for the whole routine board (off again when leaving)
	refresh()
	_update_session_running()
	var level_num: int = _played_level if _played_level > 0 else GameState.current_level
	_start_music(Rooms.display_index(level_num), Palette.is_night())


func _exit_tree() -> void:
	_exiting = true
	_cancel_last_cat_auto()
	_hide_rule_tip()
	if hint_controller != null:
		hint_controller.cancel()
	if _is_journey_board() and not won:
		LevelStats.record_left(_played_level, session)   # Day 27: saved with the board just below
	_update_session_running()   # pauses and saves the time when leaving mid-level
	_disconnect_signals()
	# Day 19: soft sound ends with the routine; stays on when the next routine board opens right after.
	if _soft_mode_on and not GameState.routine_active:
		_set_soft_mode(false)


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_refresh_texts()
		_refresh_reader_bar()
		AppSettingsScript.apply_accessibility_to_tree(self)
	elif what == NOTIFICATION_WM_GO_BACK_REQUEST and is_node_ready():
		if settings_overlay != null and settings_overlay.is_open():
			settings_overlay.close()
	elif what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_APPLICATION_FOCUS_OUT \
			or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT or what == NOTIFICATION_WM_CLOSE_REQUEST:
		_app_paused = true
		if is_node_ready():
			_update_session_running()
			SaveManager.flush()   # the autoload flushed before this screen saved the session
	elif what == NOTIFICATION_APPLICATION_RESUMED or what == NOTIFICATION_APPLICATION_FOCUS_IN \
			or what == NOTIFICATION_WM_WINDOW_FOCUS_IN:
		_app_paused = false
		if is_node_ready():
			_update_session_running()


func _unhandled_input(event: InputEvent) -> void:
	if not AppSettingsScript.is_screen_reader() or level == null or _has_blocking_overlay():
		return
	if event.is_action_pressed("ui_left"):
		move_reader_focus(Vector2i(-1, 0))
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_right"):
		move_reader_focus(Vector2i(1, 0))
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_up"):
		move_reader_focus(Vector2i(0, -1))
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_down"):
		move_reader_focus(Vector2i(0, 1))
		get_viewport().set_input_as_handled()


func refresh() -> void:
	_refresh_texts()
	_apply_palette()
	_apply_help_settings()
	AppSettingsScript.apply_accessibility_to_tree(self)


func _build_ui() -> void:
	_background = ColorRect.new()
	_background.name = "Background"
	_background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_background)

	_room_backdrop = TextureRect.new()
	_room_backdrop.name = "RoomBackdrop"
	_room_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_room_backdrop.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_room_backdrop.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_room_backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_room_backdrop)

	# Day 19: calm star sky behind the board area in every mode (NightSky draws nothing in the day theme).
	night_sky = NightSky.new()
	night_sky.name = "NightSky"
	night_sky.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	night_sky.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(night_sky)

	safe_area_container = SafeAreaContainerScript.new()
	safe_area_container.name = "SafeAreaContainer"
	add_child(safe_area_container)

	var content: VBoxContainer = VBoxContainer.new()
	content.name = "Content"
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 24)
	safe_area_container.add_child(content)

	# Top bar: back button + centered level label.
	var top_bar: HBoxContainer = HBoxContainer.new()
	top_bar.name = "TopBar"
	top_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_bar.alignment = BoxContainer.ALIGNMENT_CENTER
	top_bar.add_theme_constant_override("separation", 12)
	content.add_child(top_bar)

	back_button = Button.new()
	back_button.name = "BackButton"
	back_button.custom_minimum_size = Vector2(TOP_BUTTON_MIN_WIDTH, MIN_BUTTON_HEIGHT)
	back_button.add_theme_font_size_override("font_size", TOP_BUTTON_FONT_SIZE)
	_set_button_icon(back_button, "back", 26)
	back_button.pressed.connect(_on_back_pressed)
	top_bar.add_child(back_button)

	level_pill = PanelContainer.new()
	level_pill.name = "LevelPill"
	level_pill.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	level_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	level_pill.custom_minimum_size = Vector2(0.0, 72.0)
	level_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_bar.add_child(level_pill)

	level_label = Label.new()
	level_label.name = "LevelLabel"
	level_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	level_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	level_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	# Never let a long title widen the top bar off screen (narrow phones, long translations).
	level_label.clip_text = true
	level_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	level_label.add_theme_font_size_override("font_size", LEVEL_FONT_SIZE)
	level_pill.add_child(level_label)

	settings_button = Button.new()
	settings_button.name = "SettingsButton"
	settings_button.custom_minimum_size = Vector2(TOP_BUTTON_MIN_WIDTH, MIN_BUTTON_HEIGHT)
	settings_button.add_theme_font_size_override("font_size", 24)
	_set_button_icon(settings_button, "settings", 26)
	settings_button.pressed.connect(_on_settings_pressed)
	top_bar.add_child(settings_button)

	# Progress line: how many cats are still waiting.
	sleep_progress = SleepProgress.new()
	sleep_progress.name = "SleepProgress"
	sleep_progress.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_child(sleep_progress)

	# Center: BoardArea fills the free space; BoardView fits any grid shape inside it.
	board_area = Panel.new()
	board_area.name = "BoardArea"
	board_area.clip_contents = true
	board_area.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	board_area.size_flags_vertical = Control.SIZE_EXPAND_FILL
	board_area.size_flags_stretch_ratio = 2.6
	board_area.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	content.add_child(board_area)

	board_view = BoardView.new()
	board_view.name = "BoardView"
	board_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board_area.add_child(board_view)

	# Touch overlay on top of the board (same rect); draws the area badge above the cats.
	board_input = BoardInput.new()
	board_input.name = "BoardInput"
	board_input.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board_area.add_child(board_input)

	# Day 24: subtle "1x" fit pill shown only while pinch-zoomed in.
	zoom_reset_button = Button.new()
	zoom_reset_button.name = "ZoomResetButton"
	zoom_reset_button.custom_minimum_size = Vector2(96.0, 54.0)
	zoom_reset_button.add_theme_font_size_override("font_size", 21)
	_set_button_icon(zoom_reset_button, "fit_zoom", 22)
	zoom_reset_button.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	zoom_reset_button.offset_left = -108.0
	zoom_reset_button.offset_right = -10.0
	zoom_reset_button.offset_top = 10.0
	zoom_reset_button.offset_bottom = 64.0
	zoom_reset_button.visible = false
	zoom_reset_button.pressed.connect(_on_zoom_reset_pressed)
	board_area.add_child(zoom_reset_button)

	_last_cat_timer = Timer.new()
	_last_cat_timer.name = "LastCatAutoTimer"
	_last_cat_timer.one_shot = true
	_last_cat_timer.timeout.connect(_on_last_cat_auto_timeout)
	add_child(_last_cat_timer)

	# Day 23: live screen-reader cell narration strip (hidden unless settings.screen_reader is on).
	reader_bar = PanelContainer.new()
	reader_bar.name = "ReaderBar"
	reader_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	reader_bar.visible = false
	content.add_child(reader_bar)

	reader_label = Label.new()
	reader_label.name = "ReaderLabel"
	reader_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	reader_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	reader_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	reader_label.add_theme_font_size_override("font_size", 20)
	reader_bar.add_child(reader_label)

	# Bottom third: action row (undo, restart, hint) + debug complete button.
	var bottom_section: VBoxContainer = VBoxContainer.new()
	bottom_section.name = "BottomSection"
	bottom_section.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bottom_section.size_flags_vertical = Control.SIZE_EXPAND_FILL
	bottom_section.size_flags_stretch_ratio = 0.8
	bottom_section.alignment = BoxContainer.ALIGNMENT_END
	bottom_section.add_theme_constant_override("separation", 16)
	content.add_child(bottom_section)

	bottom_bar = HBoxContainer.new()
	bottom_bar.name = "BottomBar"
	bottom_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bottom_bar.add_theme_constant_override("separation", 12)
	bottom_section.add_child(bottom_bar)

	undo_button = _make_action_button("UndoButton", "undo")
	bottom_bar.add_child(undo_button)

	restart_button = _make_action_button("RestartButton", "restart")
	bottom_bar.add_child(restart_button)

	hint_button = _make_action_button("HintButton", "hint_lantern")
	bottom_bar.add_child(hint_button)

	debug_complete_button = Button.new()
	debug_complete_button.name = "DebugCompleteButton"
	debug_complete_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	debug_complete_button.custom_minimum_size = Vector2(0.0, MIN_BUTTON_HEIGHT)
	debug_complete_button.add_theme_font_size_override("font_size", DEBUG_FONT_SIZE)
	debug_complete_button.pressed.connect(_on_debug_complete_pressed)
	debug_complete_button.visible = OS.is_debug_build() and not is_daily() and not is_routine() and not is_pajama() and not is_zen()
	bottom_section.add_child(debug_complete_button)

	undo_button.pressed.connect(_on_undo_pressed)
	restart_button.pressed.connect(_on_restart_pressed)
	hint_button.pressed.connect(_on_hint_pressed)

	# Day 15: one-sentence rule reminder bubble above the board, below Pamuk and modal cards/popups.
	rule_tip = RuleTipScript.new()
	rule_tip.name = "RuleTip"
	rule_tip.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	rule_tip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(rule_tip)

	# Pamuk sits full-rect above the board and below the level-end scene and modal overlays.
	pamuk_view = PamukView.new()
	pamuk_view.name = "PamukView"
	pamuk_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	pamuk_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(pamuk_view)

	hint_controller = HintController.new()
	hint_controller.name = "HintController"
	hint_controller.action_started.connect(_on_hint_action_started)
	hint_controller.blanket_placed.connect(_on_blanket_placed)
	hint_controller.blanket_removed.connect(_on_blanket_removed)
	hint_controller.hint_used.connect(_on_hint_used)
	hint_controller.popup_visibility_changed.connect(_update_session_running)
	add_child(hint_controller)

	# Level-end scene sits full-rect above the board and below the overlays.
	level_end_scene = LevelEndSceneScript.new()
	level_end_scene.name = "LevelEndScene"
	level_end_scene.finished.connect(_show_complete_overlay)
	add_child(level_end_scene)

	# Day 14: intro card for newly introduced mechanics (above the board, below modal popups).
	intro_card = IntroCard.new()
	intro_card.name = "IntroCard"
	intro_card.closed.connect(_on_intro_card_closed)
	intro_card.visibility_changed.connect(_on_overlay_visibility_changed)
	add_child(intro_card)

	# Overlays live on the full-screen root, above everything else.
	confirm_popup = ConfirmPopup.new()
	confirm_popup.name = "ConfirmPopup"
	confirm_popup.confirmed.connect(_on_restart_confirmed)
	confirm_popup.visibility_changed.connect(_on_overlay_visibility_changed)
	add_child(confirm_popup)

	complete_overlay = LevelCompleteOverlay.new()
	complete_overlay.name = "LevelCompleteOverlay"
	complete_overlay.next_pressed.connect(_on_next_pressed)
	complete_overlay.menu_pressed.connect(_on_menu_pressed)
	complete_overlay.visibility_changed.connect(_on_overlay_visibility_changed)
	add_child(complete_overlay)

	# Day 13: the room owner's thank-you card after a room finale (above the result card).
	owner_card = RoomOwnerCard.new()
	owner_card.name = "RoomOwnerCard"
	owner_card.closed.connect(_on_owner_card_closed)
	add_child(owner_card)

	# Day 16: after the owner's card, the signature cat card flips over (then the result card).
	signature_card = SignatureCard.new()
	signature_card.name = "SignatureCard"
	signature_card.closed.connect(_on_signature_card_closed)
	signature_card.visibility_changed.connect(_on_overlay_visibility_changed)
	add_child(signature_card)

	# Day 23: live settings & accessibility overlay (pauses play timer while open).
	settings_overlay = SettingsScreenScript.new()
	settings_overlay.name = "SettingsOverlay"
	settings_overlay.modal_mode = true
	settings_overlay.closed.connect(_on_settings_closed)
	settings_overlay.visibility_changed.connect(_on_overlay_visibility_changed)
	add_child(settings_overlay)


func _make_action_button(node_name: String, icon_name: String = "") -> Button:
	var btn: Button = Button.new()
	btn.name = node_name
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.custom_minimum_size = Vector2(0.0, MIN_BUTTON_HEIGHT)
	btn.add_theme_font_size_override("font_size", ACTION_FONT_SIZE)
	if not icon_name.is_empty():
		_set_button_icon(btn, icon_name, 28)
	return btn


func _set_button_icon(btn: Button, icon_name: String, max_px: int) -> void:
	ArtAssets.apply_button_icon(btn, ArtAssets.icon(icon_name), max_px, 8)


func _connect_signals() -> void:
	if not GameState.level_changed.is_connected(_on_level_changed):
		GameState.level_changed.connect(_on_level_changed)
	if not Palette.theme_changed.is_connected(_on_theme_changed):
		Palette.theme_changed.connect(_on_theme_changed)
	if GameState.has_signal("settings_changed") and not GameState.is_connected("settings_changed", _on_settings_changed):
		GameState.connect("settings_changed", _on_settings_changed)


func _disconnect_signals() -> void:
	if GameState.level_changed.is_connected(_on_level_changed):
		GameState.level_changed.disconnect(_on_level_changed)
	if Palette.theme_changed.is_connected(_on_theme_changed):
		Palette.theme_changed.disconnect(_on_theme_changed)
	if GameState.has_signal("settings_changed") and GameState.is_connected("settings_changed", _on_settings_changed):
		GameState.disconnect("settings_changed", _on_settings_changed)


## A saved board belongs to level n only if it was made by the current level mapping (handmade 1-5 never change).
static func _resume_matches(saved: Variant, n: int) -> bool:
	if not saved is Dictionary:
		return false
	var d: Dictionary = saved
	if int(d.get("level_number", -1)) != n:
		return false
	return n <= LevelRepository.handmade_count() or int(d.get("plan", -1)) == LevelPlan.VERSION


func _load_level() -> void:
	_cancel_last_cat_auto()
	_hide_rule_tip()
	_reset_cat_moods()
	_reward = {}
	_last_cat_sleep_sfx_ms = -CAT_SLEEP_SFX_COOLDOWN_MS
	if level_end_scene != null:
		level_end_scene.clear()
	_daily_events.clear()
	_daily_result = {}
	_routine_after = -1
	_pajama_result = {}
	if is_daily():
		_load_daily_level()
		return
	if is_routine():
		_load_routine_level()
		return
	if is_pajama():
		_load_pajama_level()
		return
	if is_zen():
		_load_zen_level()
		return
	_played_level = GameState.current_level
	# Day 13: the level is (number, help level). A board in progress keeps the help level it was built with.
	_help = InvisibleHelp.help_level()
	var resume: Variant = SaveManager.get_value("board_in_progress", null)
	if _resume_matches(resume, _played_level):
		_help = int((resume as Dictionary).get("help", _help))
	level = LevelRepository.load_level(_played_level, _help)
	# Debug builds only: `-- level_file=res://levels/tests/kinds_box.json [demo]` opens any level file;
	# `demo` pre-places part of the solution plus one wrong blanket (for screenshots).
	var demo: bool = false
	var solved_demo: bool = false   # debug: `solved` places the whole solution -> win sequence (screenshots)
	if OS.is_debug_build():
		for a: String in OS.get_cmdline_user_args():
			if a.begins_with("level_file="):
				level = LevelData.load_file(a.substr(11))
				_played_level = 0
			elif a == "demo":
				demo = true
			elif a == "solved":
				solved_demo = true
	if level == null:
		push_error("GameScreen: no level for %d" % _played_level)
		return
	board_state = BoardState.new(level)
	# Resume an interrupted board (phone call, app closed) if it belongs to this level.
	var saved: Variant = SaveManager.get_value("board_in_progress", null)
	session = null
	if _resume_matches(saved, _played_level) and str((saved as Dictionary).get("level_id", "")) == level.id:
		board_state.load_dict(saved as Dictionary)
		session = _restore_session((saved as Dictionary).get("session", null))
	if session == null:
		session = LevelSession.new(_played_level, level.id)
		if _played_level > 0:
			LevelStats.record_start(_played_level)   # Day 27: a fresh attempt (a resumed board is not)
	if _played_level == 0:
		board_state.clear()
		if demo:
			_place_demo_blankets()
		elif solved_demo:
			for r: Rect2i in level.solution:
				board_state.place(r)
	_finish_level_setup()


## Day 18: the date's daily puzzle (same level on every device). Its board in progress lives under the
## "daily" save key (DailyPuzzle.save_board / load_board), never in board_in_progress.
func _load_daily_level() -> void:
	_played_level = 0
	_help = 0
	level = DailyPuzzle.load_level(_daily_date)
	if level == null:
		push_error("GameScreen: no daily level for %s" % _daily_date)
		return
	board_state = BoardState.new(level)
	session = null
	var saved: Dictionary = DailyPuzzle.load_board(_daily_date)
	if not saved.is_empty() and str(saved.get("level_id", "")) == level.id:
		board_state.load_dict(saved)
		session = _restore_session(saved.get("session", null))
		_daily_events = _events_from_save(saved.get("events", null))
	if session == null:
		session = LevelSession.new(0, level.id)
	_finish_level_setup()


## Day 19: tonight's next Bedtime Routine board (deterministic per night and index). Its board in progress
## lives under the "routine" save key (SleepRoutine.save_board / load_board), never in board_in_progress or
## the daily board. A finished routine replays its last board (the menu does not offer it then).
func _load_routine_level() -> void:
	_played_level = 0
	_help = 0
	_routine_night = SleepRoutine.night_key()
	_routine_index = clampi(SleepRoutine.current_index(_routine_night), 0, SleepRoutine.BOARDS - 1)
	level = SleepRoutine.load_level(_routine_night, _routine_index)
	if level == null:
		push_error("GameScreen: no routine level for %s #%d" % [_routine_night, _routine_index])
		return
	board_state = BoardState.new(level)
	session = null
	var saved: Dictionary = SleepRoutine.load_board(_routine_night)
	if not saved.is_empty() and str(saved.get("level_id", "")) == level.id:
		board_state.load_dict(saved)
		session = _restore_session(saved.get("session", null))
	if session == null:
		session = LevelSession.new(0, level.id)
	_finish_level_setup()


## Day 22: weekly Pajama Party stage (0..6); board saved under pajama_party.board.
func _load_pajama_level() -> void:
	_played_level = 0
	_help = 0
	_pajama_week = PajamaParty.current_week()
	level = PajamaParty.load_level(_pajama_week, _pajama_stage)
	if level == null:
		push_error("GameScreen: no pajama level for %s #%d" % [_pajama_week, _pajama_stage])
		return
	board_state = BoardState.new(level)
	session = null
	var saved: Dictionary = PajamaParty.load_board(_pajama_stage, _pajama_week)
	if not saved.is_empty() and str(saved.get("level_id", "")) == level.id:
		board_state.load_dict(saved)
		session = _restore_session(saved.get("session", null))
	if session == null:
		session = LevelSession.new(0, level.id)
	_finish_level_setup()


## Day 22: endless calm Zen Mode board (no save-in-progress, no timer pressure, no rewards).
func _load_zen_level() -> void:
	_played_level = 0
	_help = 0
	var seed_num: int = ZenMode.next_seed()
	level = ZenMode.build(_zen_config, seed_num)
	if level == null:
		push_error("GameScreen: ZenMode.build failed for %s" % str(_zen_config))
		return
	board_state = BoardState.new(level)
	session = LevelSession.new(0, level.id)
	_finish_level_setup()


## Board view, input, hints and cat states for the loaded level (journey, daily, routine, pajama and zen).
func _finish_level_setup() -> void:
	if night_sky != null and level != null:
		night_sky.seed = LevelPlan.fnv1a_32(level.id)
	undo_stack = UndoStack.new(board_state)
	undo_stack.changed.connect(_refresh_buttons)
	board_state.changed.connect(_on_board_changed)
	board_view.set_board(board_state)
	var room_level: int = _played_level if _played_level > 0 else GameState.current_level
	board_view.room_index = _pajama_stage if is_pajama() else Rooms.display_index(room_level)
	_mark_signature_guest()
	_apply_help_settings()
	board_input.setup(board_view)
	board_input.reset_zoom(false)
	if zoom_reset_button != null:
		zoom_reset_button.visible = false
	board_input.blanket_placed.connect(_on_blanket_placed)
	board_input.blanket_removed.connect(_on_blanket_removed)
	board_input.drag_started.connect(_on_drag_started)
	board_input.drag_cancelled.connect(_on_drag_cancelled)
	board_input.cat_long_pressed.connect(_on_cat_long_pressed)
	board_input.long_press_ended.connect(_on_long_press_ended)
	if not board_input.zoom_changed.is_connected(_on_zoom_changed):
		board_input.zoom_changed.connect(_on_zoom_changed)
	if hint_controller != null:
		hint_controller.setup(self, board_view, board_input, board_state, pamuk_view, hint_button, session)
	_refresh_cat_states()
	_refresh_buttons()
	_setup_tutorial()
	if _played_level > 0:
		LevelRepository.prebuild(_played_level + 1, _help)   # next level ready before the player gets there
	# A resumed board may already be solved (e.g. saved before the win check existed).
	if RuleChecker.is_solved(board_state):
		_on_level_solved.call_deferred()
	else:
		_maybe_open_intro()


## Day 18: true while this screen plays a daily puzzle.
func is_daily() -> bool:
	return not _daily_date.is_empty()


## Day 19: true while this screen plays a Bedtime Routine board.
func is_routine() -> bool:
	return _routine


## Day 22: true while this screen plays a weekly Pajama Party stage.
func is_pajama() -> bool:
	return _pajama_stage >= 0


## Day 22: true while this screen plays a calm Zen Mode puzzle.
func is_zen() -> bool:
	return not _zen_config.is_empty()


## Day 18: (ms, +1) for a placed blanket, (ms, -1) for a removed / undone one (daily mode only).
func _record_daily_event(delta: int, count: int = 1) -> void:
	if not is_daily() or won or count <= 0:
		return
	var ms: int = session.current_ms() if session != null else 0
	for i: int in count:
		_daily_events.append(Vector2i(ms, delta))


static func _events_from_save(raw: Variant) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if not raw is Array:
		return out
	for item: Variant in raw as Array:
		if item is Array and (item as Array).size() >= 2:
			out.append(Vector2i(int((item as Array)[0]), int((item as Array)[1])))
	return out


func _events_to_save() -> Array:
	var out: Array = []
	for e: Vector2i in _daily_events:
		out.append([e.x, e.y])
	return out


## Day 16 + Day 20: on generated boards one NORMAL cat wears the room's signature cat look, and on
## every 15th journey level (non-finale) a second NORMAL cat shimmers as a Golden Guest (design 9.4).
func _mark_signature_guest() -> void:
	_golden_guest_idx = -1
	_golden_shard_result = {}
	_unlocked_cat_id = ""
	if board_view == null or level == null or _played_level <= 0:
		return
	var idx: int = SignatureCats.guest_cat_index(level, _played_level)
	if idx >= 0 and idx < level.cats.size():
		var cv: CatView = board_view.cat_view_at(level.cats[idx].pos)
		if cv != null:
			cv.signature_room = Rooms.display_index(_played_level)
	var g_idx: int = CatAlbum.golden_guest_index(level, _played_level, idx)
	if g_idx >= 0 and g_idx < level.cats.size():
		_golden_guest_idx = g_idx
		var g_cv: CatView = board_view.cat_view_at(level.cats[g_idx].pos)
		if g_cv != null:
			g_cv.golden_aura = true
			g_cv.custom_look = {
				"fur": Color("#F8D476"),
				"pattern": CatCatalog.PATTERN_STARS,
				"pattern_color": Color("#FFF6D1"),
				"eyes": [Color("#C97B18"), Color("#C97B18")],
				"accessory": SignatureCats.ACCESSORY_NONE,
				"ears": SignatureCats.EARS_NORMAL,
				"tail": SignatureCats.TAIL_NORMAL,
				"golden": true,
			}


func _maybe_open_intro() -> void:
	if intro_card == null or _played_level <= 0:
		return
	if tutorial != null or TutorialDirector.has_tutorial(_played_level):
		return
	var key: String = LevelPlan.intro_key(_played_level)
	if key.is_empty() or IntroCard.has_seen(key):
		return
	_hide_rule_tip()
	intro_card.open(key, Rooms.display_index(_played_level))


func _on_intro_card_closed() -> void:
	_update_session_running()


## Tutorial levels 1-5 (design 22.1): caption strip at the top of the board area, ghost hand above the
## touch layer, and the director that drives both. Never for other levels or debug level files.
func _setup_tutorial() -> void:
	if _played_level <= 0 or not TutorialDirector.has_tutorial(_played_level):
		return
	board_view.offset_top = TUTORIAL_CAPTION_HEIGHT
	board_input.offset_top = TUTORIAL_CAPTION_HEIGHT

	tutorial_caption = TutorialCaption.new()
	tutorial_caption.name = "TutorialCaption"
	tutorial_caption.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	tutorial_caption.offset_bottom = TUTORIAL_CAPTION_HEIGHT
	tutorial_caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	board_area.add_child(tutorial_caption)

	# Last child of BoardInput's parent: drawn above the board and the touch layer, never takes input.
	ghost_hand = GhostHand.new()
	ghost_hand.name = "GhostHand"
	ghost_hand.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ghost_hand.mouse_filter = Control.MOUSE_FILTER_IGNORE
	board_input.get_parent().add_child(ghost_hand)

	tutorial = TutorialDirector.new()
	tutorial.name = "TutorialDirector"
	add_child(tutorial)
	tutorial.setup(_played_level, board_view, board_input, board_state, ghost_hand, tutorial_caption)


## Places about two thirds of the stored solution and, for the first special cat left, a wrong-shape
## blanket of the right area when one fits, so every feedback look shows up in one screenshot.
func _place_demo_blankets() -> void:
	var keep: int = int(level.solution.size() * 2 / 3)
	for i: int in keep:
		board_state.place(level.solution[i])
	for i: int in range(keep, level.solution.size()):
		var r: Rect2i = level.solution[i]
		var cats: Array[CatData] = board_state.cats_in(r)
		if cats.size() != 1 or cats[0].kind == CatData.Kind.NORMAL:
			continue
		var flipped: Rect2i = Rect2i(r.position, Vector2i(r.size.y, r.size.x))
		if flipped != r and board_state.can_place(flipped) and board_state.cats_in(flipped).size() == 1:
			board_state.place(flipped)
			return


## The saved session counts only if it belongs to the same level number and id.
func _restore_session(data: Variant) -> LevelSession:
	if not (data is Dictionary):
		return null
	var s: LevelSession = LevelSession.from_dict(data as Dictionary)
	if s.level_number != _played_level or s.level_id != level.id:
		return null
	return s


## Time runs only while the board is really in front of the player: not after the win, not behind a
## popup or the result card, not while the app is in the background, not after leaving the screen.
func _session_should_run() -> bool:
	if session == null or won or _exiting or _app_paused or not is_inside_tree():
		return false
	if confirm_popup != null and confirm_popup.visible:
		return false
	if complete_overlay != null and complete_overlay.visible:
		return false
	if intro_card != null and intro_card.is_open():
		return false
	if signature_card != null and signature_card.is_open():
		return false
	if settings_overlay != null and settings_overlay.is_open():
		return false
	if hint_controller != null and hint_controller.is_popup_open():
		return false
	return true


func _update_session_running() -> void:
	var should_run: bool = _session_should_run()
	if not should_run:
		_hide_rule_tip()
	if hint_controller != null:
		hint_controller.set_idle_paused(not should_run)
	if session == null:
		return
	if should_run:
		session.start()
	elif session.running:
		session.pause()
		_save_board()   # so the time survives the app being killed


func _on_overlay_visibility_changed() -> void:
	if _has_blocking_overlay():
		_hide_rule_tip()
	if (confirm_popup != null and confirm_popup.visible) \
			or (complete_overlay != null and complete_overlay.visible) \
			or (intro_card != null and intro_card.is_open()):
		if hint_controller != null:
			hint_controller.cancel()
	_update_session_running()


func _apply_help_settings() -> void:
	if board_view != null:
		board_view.show_mistakes = AppSettingsScript.is_show_mistakes()
		board_view.sure_glow = AppSettingsScript.is_sure_glow()
		board_view.high_contrast_grid = AppSettingsScript.is_high_contrast_grid()
		if level != null:
			for cat: CatData in level.cats:
				var cv: CatView = board_view.cat_view_at(cat.pos)
				if cv != null:
					cv.queue_redraw()
	if board_input != null:
		board_input.smart_drag = false
		board_input.chain_draw = false
		board_input.magnifier_mode = AppSettingsScript.magnifier_mode()
	_apply_left_handed_layout()
	_refresh_reader_bar()


func _apply_left_handed_layout() -> void:
	if bottom_bar == null or undo_button == null or restart_button == null or hint_button == null:
		return
	if AppSettingsScript.is_left_handed():
		bottom_bar.move_child(hint_button, 0)
		bottom_bar.move_child(restart_button, 1)
		bottom_bar.move_child(undo_button, 2)
	else:
		bottom_bar.move_child(undo_button, 0)
		bottom_bar.move_child(restart_button, 1)
		bottom_bar.move_child(hint_button, 2)


## Moves the screen-reader cell cursor by delta and announces the new cell.
func move_reader_focus(delta: Vector2i) -> String:
	if level == null or board_view == null:
		return ""
	if not level.in_bounds(_reader_cell):
		_reader_cell = level.cats[0].pos if not level.cats.is_empty() else Vector2i.ZERO
	else:
		_reader_cell = Vector2i(
			clampi(_reader_cell.x + delta.x, 0, maxi(level.width - 1, 0)),
			clampi(_reader_cell.y + delta.y, 0, maxi(level.height - 1, 0))
		)
	board_view.focused_cell = _reader_cell
	var text: String = AppSettingsScript.describe_cell(level, board_state, _reader_cell)
	if reader_label != null:
		reader_label.text = text
	AppSettingsScript.speak(text)
	return text


func _refresh_reader_bar() -> void:
	if reader_bar == null or reader_label == null:
		return
	var on: bool = AppSettingsScript.is_screen_reader()
	reader_bar.visible = on
	if not on:
		_reader_cell = Vector2i(-1, -1)
		if board_view != null:
			board_view.focused_cell = Vector2i(-1, -1)
		return
	if level != null:
		if not level.in_bounds(_reader_cell):
			_reader_cell = level.cats[0].pos if not level.cats.is_empty() else Vector2i.ZERO
		if board_view != null:
			board_view.focused_cell = _reader_cell
		reader_label.text = AppSettingsScript.describe_cell(level, board_state, _reader_cell)
	else:
		reader_label.text = ""


## Writes board + session into board_in_progress (never for debug level files or after the win).
## Day 18: a daily board goes to DailyPuzzle.save_board instead (board_in_progress is never touched).
func _save_board() -> void:
	if won or level == null or board_state == null:
		return
	if is_daily():
		var dd: Dictionary = board_state.to_dict()
		dd["level_id"] = level.id
		if session != null:
			dd["session"] = session.to_dict()
		dd["events"] = _events_to_save()
		DailyPuzzle.save_board(_daily_date, dd)
		return
	if is_routine():
		var rd: Dictionary = board_state.to_dict()
		rd["level_id"] = level.id
		if session != null:
			rd["session"] = session.to_dict()
		SleepRoutine.save_board(rd, _routine_night)
		return
	if is_pajama():
		var pd: Dictionary = board_state.to_dict()
		pd["level_id"] = level.id
		if session != null:
			pd["session"] = session.to_dict()
		PajamaParty.save_board(_pajama_stage, pd, _pajama_week)
		return
	if is_zen():
		return
	if _played_level <= 0:
		return
	var d: Dictionary = board_state.to_dict()
	d["level_id"] = level.id
	d["level_number"] = _played_level
	d["help"] = _help
	d["plan"] = LevelPlan.VERSION
	if session != null:
		d["session"] = session.to_dict()
	SaveManager.set_value("board_in_progress", d)


func _reset_cat_moods() -> void:
	_cat_moods.clear()
	_moods_initialized = false


func _hide_rule_tip() -> void:
	if rule_tip != null and is_instance_valid(rule_tip):
		rule_tip.hide_tip()


func _has_blocking_overlay() -> bool:
	if confirm_popup != null and confirm_popup.visible:
		return true
	if complete_overlay != null and complete_overlay.visible:
		return true
	if intro_card != null and intro_card.is_open():
		return true
	if owner_card != null and owner_card.is_open():
		return true
	if signature_card != null and signature_card.is_open():
		return true
	if settings_overlay != null and settings_overlay.is_open():
		return true
	if hint_controller != null and hint_controller.is_popup_open():
		return true
	return false


func _cat_anchor_global(cell: Vector2i) -> Rect2:
	if board_view == null:
		return Rect2()
	var cv: CatView = board_view.cat_view_at(cell)
	if cv != null and cv.size.x > 0.0 and cv.size.y > 0.0:
		return cv.get_global_rect()
	if board_view.layout != null and board_view.layout.cell_size > 0.0:
		var local_r: Rect2 = board_view.layout.cell_rect(cell)
		var xform: Transform2D = board_view.get_global_transform()
		var p0: Vector2 = xform * local_r.position
		var p1: Vector2 = xform * local_r.end
		return Rect2(p0, p1 - p0)
	return board_view.get_global_rect()


func _on_cat_long_pressed(cell: Vector2i) -> void:
	if won or rule_tip == null or board_view == null or level == null:
		return
	if _has_blocking_overlay():
		return
	var cat: CatData = level.cat_at(cell)
	if cat == null:
		return
	rule_tip.show_for(cat, _cat_anchor_global(cell))


func _on_long_press_ended() -> void:
	_hide_rule_tip()


func _on_drag_started(_cell: Vector2i) -> void:
	_cancel_last_cat_auto()
	_hide_rule_tip()
	_gesture_pending = true


func _on_drag_cancelled() -> void:
	_hide_rule_tip()
	_gesture_pending = false


func _on_hint_action_started() -> void:
	_hide_rule_tip()
	_gesture_pending = true


func _on_hint_used(_paid: bool) -> void:
	if _is_journey_board():
		LevelStats.record_hint(_played_level, session)
	_save_board()


## Day 27: a journey level (LevelStats counts only these; never daily, routine, Pajama, Zen or debug files).
func _is_journey_board() -> bool:
	return _played_level > 0 and session != null and not (is_daily() or is_routine() or is_pajama() or is_zen())


func _count_move() -> void:
	_gesture_pending = false
	if _move_precounted:
		_move_precounted = false
		return
	if session != null:
		session.moves += 1
	_save_board()


func _on_blanket_placed(b: Blanket, removed: Array) -> void:
	undo_stack.record_place(b, removed)
	_record_daily_event(-1, removed.size())   # blankets pushed aside by the new one count as removals
	_record_daily_event(1)
	if not is_zen() and b != null:
		DailyQuests.record_blanket_placed(b.area())
	_count_move()


func _on_blanket_removed(b: Blanket) -> void:
	undo_stack.record_remove(b)
	_record_daily_event(-1)
	_count_move()


func _on_board_changed() -> void:
	_hide_rule_tip()
	if won:
		return
	_save_board()   # debug level files never touch the real save
	var solved: bool = RuleChecker.is_solved(board_state)
	_refresh_cat_states(not solved)
	_refresh_status()
	_refresh_reader_bar()
	if solved:
		_cancel_last_cat_auto()
		_on_level_solved()
	else:
		_schedule_last_cat_auto_if_ready()


## Cat looks follow the rules (design 3.5): sleeping when its blanket fits, restless when it shares a
## blanket, eyes open with a "3/4" badge when the area is wrong.
func _refresh_cat_states(allow_sleep_sfx: bool = false) -> void:
	if board_state == null or level == null or board_view == null:
		return
	var newly_sleeping: bool = false
	for cat: CatData in level.cats:
		var cv: CatView = board_view.cat_view_at(cat.pos)
		if cv == null:
			continue
		var was_sleeping: bool = cv.state == CatView.State.SLEEPING
		var mood: RuleChecker.CatMood = RuleChecker.cat_mood(board_state, cat)
		var cur_mood: int = int(mood)
		var had_prev: bool = _cat_moods.has(cat.pos)
		var prev_mood: int = _cat_moods[cat.pos] if had_prev else int(RuleChecker.CatMood.WAITING)
		_cat_moods[cat.pos] = cur_mood

		var st: CatView.State = CatView.State.WAITING
		if mood == RuleChecker.CatMood.SLEEPING:
			st = CatView.State.SLEEPING
		elif mood == RuleChecker.CatMood.RESTLESS:
			st = CatView.State.RESTLESS
		cv.set_state(st)
		if allow_sleep_sfx and not was_sleeping and st == CatView.State.SLEEPING:
			newly_sleeping = true
		cv.badge_text = RuleChecker.cat_badge_text(board_state, cat)
		# Area is right but the kind's own rule (shape, pair, neighbours, window) is not: orange badge.
		var is_rule_warn: bool = (
			mood == RuleChecker.CatMood.WRONG_SHAPE
			or mood == RuleChecker.CatMood.RULE_BROKEN
		)
		cv.badge_warn = is_rule_warn
		if cat.kind == CatData.Kind.MYSTERY:
			var mystery_blanket: Blanket = board_state.blanket_at(cat.pos) if mood == RuleChecker.CatMood.SLEEPING else null
			cv.revealed_number = mystery_blanket.area() if mystery_blanket != null else 0
		else:
			cv.revealed_number = 0
		if _moods_initialized and had_prev and is_rule_warn and prev_mood != cur_mood:
			cv.shake_head()
	_moods_initialized = true
	if newly_sleeping and not won:
		var now_ms: int = Time.get_ticks_msec()
		if now_ms - _last_cat_sleep_sfx_ms >= CAT_SLEEP_SFX_COOLDOWN_MS:
			_last_cat_sleep_sfx_ms = now_ms
			_play_sfx(&"cat_sleep")


func _waiting_cat_count() -> int:
	if board_state == null:
		return 0
	return level.cats.size() - RuleChecker.sleeping_count(board_state)


func _refresh_status() -> void:
	if level == null or board_state == null:
		sleep_progress.set_progress(0, 0)
		return
	sleep_progress.set_progress(RuleChecker.sleeping_count(board_state), level.cats.size())


func _refresh_buttons() -> void:
	undo_button.disabled = won or undo_stack == null or not undo_stack.can_undo()
	restart_button.disabled = won or board_state == null or board_state.blankets.is_empty()
	hint_button.disabled = won or board_state == null


func _on_undo_pressed() -> void:
	_cancel_last_cat_auto()
	_hide_rule_tip()
	if won or undo_stack == null:
		return
	if hint_controller != null:
		hint_controller.cancel()
	board_input.cancel_drag()
	_gesture_pending = false
	if not undo_stack.can_undo():
		return
	_play_sfx(&"ui_tap")
	if session != null:
		session.undos += 1
	_record_daily_event(-1)
	undo_stack.undo()


func _on_restart_pressed() -> void:
	_hide_rule_tip()
	if won or board_state == null or board_state.blankets.is_empty():
		return
	if hint_controller != null:
		hint_controller.cancel()
	_play_sfx(&"ui_tap")
	board_input.cancel_drag()
	confirm_popup.open(tr("RESTART_CONFIRM"), tr("YES"), tr("NO"))


func _on_hint_pressed() -> void:
	_hide_rule_tip()
	if won:
		return
	if (confirm_popup != null and confirm_popup.visible) \
			or (complete_overlay != null and complete_overlay.visible) \
			or (intro_card != null and intro_card.is_open()):
		return
	board_input.cancel_drag()
	_gesture_pending = false
	_play_sfx(&"ui_tap")
	if hint_controller != null:
		hint_controller.on_hint_pressed()


func _on_restart_confirmed() -> void:
	_cancel_last_cat_auto()
	_hide_rule_tip()
	if confirm_popup.visible:
		confirm_popup.close()
	if hint_controller != null:
		hint_controller.cancel()
	if won or board_state == null:
		return
	var removed: Array[Blanket] = []
	for b: Blanket in board_state.blankets:
		if not b.fixed:
			removed.append(b)
	if removed.is_empty():
		return
	if session != null:
		session.restarts += 1
	_record_daily_event(-1, removed.size())
	board_state.clear()
	undo_stack.record_clear(removed)


## Every cell covered and every blanket follows its cat's rule: the cats fall asleep in a wave
## from the top-left corner, progress is saved, the level-end scene plays, then the result card opens.
func _on_level_solved() -> void:
	_cancel_last_cat_auto()
	if won:
		return
	won = true
	if board_input != null and board_input.is_zoomed():
		board_input.reset_zoom(true)
	_hide_rule_tip()
	if hint_controller != null:
		hint_controller.cancel()
	board_input.enabled = false
	Haptics.purr()   # design 18.4: the level-complete purr starts with the sleep wave
	_play_sfx(&"level_complete")
	if session != null:
		# The winning blanket's blanket_placed signal arrives after this; count that move now.
		if _gesture_pending:
			session.moves += 1
			_move_precounted = true
		session.pause()
	if is_daily():
		_solve_daily()
	elif is_routine():
		_solve_routine()
	elif is_pajama():
		_solve_pajama()
	elif is_zen():
		_solve_zen()
	elif _played_level > 0:
		SaveManager.set_value("board_in_progress", null)
		Progress.record_completion(level, _played_level, session)
		LevelStats.record_win(_played_level)
		if level.tag == "finale" and not Rooms.is_bonus_night(_played_level):
			var fin_room: int = Rooms.room_index(_played_level)
			SignatureCats.mark_won(fin_room)   # Day 16: the signature cat joins the album
			CatAlbum.unlock_for_room(fin_room)
		elif level.tag == "big_bed":
			_unlocked_cat_id = CatAlbum.unlock_for_big_bed(_played_level)   # Day 20: Big Bed unlocks a Common cat
		if _golden_guest_idx >= 0:
			_golden_shard_result = CatAlbum.collect_golden_shard(_played_level)
		var milestone_cats: PackedStringArray = CatAlbum.check_milestones()
		if _unlocked_cat_id.is_empty() and level.tag != "finale" and not milestone_cats.is_empty():
			_unlocked_cat_id = milestone_cats[0]
		var help_on: bool = bool(SaveManager.get_value("settings.show_mistakes", false)) \
				or bool(SaveManager.get_value("settings.sure_glow", false))
		var hints_used: int = session.hints_used if session != null else 0
		var elapsed_ms: int = session.elapsed_ms if session != null else 0
		DailyQuests.record_level_solved(level, elapsed_ms, hints_used, "journey")
		var perfect: bool = RewardsScript.is_perfect(hints_used, help_on)
		_reward = RewardsScript.grant(_played_level, level.tag, perfect)
		var next_help: int = InvisibleHelp.update_after(_played_level, level.tier, session)
		LevelRepository.prebuild(_played_level + 1, next_help)
		GameState.complete_level()
	else:
		_reward = {}
	_refresh_buttons()
	var order: Array[CatData] = _sorted_cats()
	for i: int in order.size():
		var cv: CatView = board_view.cat_view_at(order[i].pos)
		if cv != null:
			cv.badge_text = ""
			cv.badge_warn = false
			cv.play_sleep(i * SLEEP_WAVE_STEP)
	var wave_wait: float = float(order.size()) * SLEEP_WAVE_STEP
	if level.tag == "big_bed" and board_view != null:
		# Design 6.2: the Big Bed's blankets unfold again one after another, like a wave.
		var rects: Array[Rect2i] = level.solution.duplicate()
		rects.sort_custom(func(a: Rect2i, b: Rect2i) -> bool: return a.position.x + a.position.y < b.position.x + b.position.y)
		board_view.play_wave(rects, BIG_BED_WAVE_STEP)
		wave_wait = maxf(wave_wait, float(rects.size()) * BIG_BED_WAVE_STEP + BoardView.PLACE_ANIM_SEC)
	if wave_wait > 0.0:
		get_tree().create_timer(wave_wait).timeout.connect(_start_level_end_scene)
	else:
		_start_level_end_scene()


## Day 18: the daily puzzle pays once per date (DailyPuzzle.on_solved: 25 fish, weekly chest, streak,
## freeze, history; it also clears the daily board). Journey progress, rewards and help stay as they are.
func _solve_daily() -> void:
	var ms: int = session.elapsed_ms if session != null else 0
	var hints_used: int = session.hints_used if session != null else 0
	if _gesture_pending:
		_daily_events.append(Vector2i(ms, 1))   # the winning blanket's blanket_placed arrives after the win
	var flow: String = DailyPuzzle.flow_squares(_daily_events, ms)
	_daily_result = DailyPuzzle.on_solved(_daily_date, ms, hints_used, flow)
	DailyQuests.record_level_solved(level, ms, hints_used, "daily")
	_unlocked_cat_id = str(_daily_result.get("new_cat", ""))
	if not DailyPuzzle.load_board(_daily_date).is_empty():
		DailyPuzzle.clear_board()   # a solved board is never resumed (on_solved keeps it for an older date)
	_reward = {
		"base": int(_daily_result.get("fish", 0)),
		"bonus": int(_daily_result.get("chest", 0)),
		"total": int(_daily_result.get("total", 0)),
		"perfect": false,
		"fish_before": int(_daily_result.get("fish_before", GameState.fish)),
		"granted": bool(_daily_result.get("granted", false)),
	}


## Day 19: a routine board only moves the night's routine on (no fish, streak, progress or help).
func _solve_routine() -> void:
	_routine_after = SleepRoutine.on_board_solved(_routine_night)   # also clears the routine board
	if _routine_after >= SleepRoutine.BOARDS:
		CatAlbum.check_milestones()   # calm unlock (e.g. Moon Cat at 7 routines); never interrupts good-night scene
		DailyQuests.record_routine_completed()
	_reward = {}


## Day 22: Pajama Party stage solved — pays stage fish (and grand prize at 7/7) and updates daily quests.
func _solve_pajama() -> void:
	var ms: int = session.elapsed_ms if session != null else 0
	var hints_used: int = session.hints_used if session != null else 0
	_pajama_result = PajamaParty.on_stage_solved(_pajama_stage, _pajama_week)
	DailyQuests.record_level_solved(level, ms, hints_used, "pajama")
	_reward = {
		"base": int(_pajama_result.get("fish", 0)),
		"bonus": int(_pajama_result.get("grand_fish", 0)),
		"total": int(_pajama_result.get("total", 0)),
		"perfect": false,
		"fish_before": int(_pajama_result.get("fish_before", GameState.fish)),
		"granted": bool(_pajama_result.get("granted", false)),
	}


## Day 22: Zen Mode solved — calm symbolic count only; never touches fish, journey, daily, or quests.
func _solve_zen() -> void:
	ZenMode.record_solved()
	_reward = {}


## Day 19: the night's last routine board was just solved (the good-night scene follows, no result card).
func is_routine_finished() -> bool:
	return is_routine() and _routine_after >= SleepRoutine.BOARDS


func _sorted_cats() -> Array[CatData]:
	if level == null:
		return []
	var order: Array[CatData] = level.cats.duplicate()
	order.sort_custom(func(a: CatData, b: CatData) -> bool: return a.pos.x + a.pos.y < b.pos.x + b.pos.y)
	return order


func _start_level_end_scene() -> void:
	if not is_inside_tree() or _exiting:
		return
	if level_end_scene == null:
		_show_complete_overlay()
		return
	var to_end_local: Transform2D = level_end_scene.get_global_transform().affine_inverse()
	var sky_rect: Rect2 = _end_scene_sky_rect(to_end_local)
	var cat_points: Array[Vector2] = []
	for cat: CatData in _sorted_cats():
		var cv: CatView = board_view.cat_view_at(cat.pos)
		if cv == null:
			continue
		var global_center: Vector2
		if cv.size.x > 0.0 and cv.size.y > 0.0:
			global_center = cv.get_global_transform() * (cv.size * 0.5)
		else:
			global_center = board_view.get_global_transform() * board_view.cell_center_local(cat.pos)
		cat_points.append(to_end_local * global_center)
		cv.spawn_zzz()
	level_end_scene.play(sky_rect, cat_points, PEAK_END_SPEED if level.tag == "peak" else 1.0)


func _end_scene_sky_rect(to_end_local: Transform2D) -> Rect2:
	var scene_size: Vector2 = level_end_scene.size
	if scene_size.x <= 0.0 or scene_size.y <= 0.0:
		scene_size = size
	var board_top_y: float = 0.0
	if board_view != null and board_view.layout != null and board_view.layout.cell_size > 0.0:
		var board_tl_global: Vector2 = board_view.get_global_transform() * board_view.layout.board_rect().position
		board_top_y = (to_end_local * board_tl_global).y
	elif board_area != null:
		var area_tl_global: Vector2 = board_area.get_global_transform() * Vector2.ZERO
		board_top_y = (to_end_local * area_tl_global).y
	if board_top_y <= 0.0:
		board_top_y = scene_size.y * 0.25
	var sky_h: float = clampf(board_top_y, 0.0, scene_size.y)
	return Rect2(Vector2.ZERO, Vector2(scene_size.x, sky_h))


func _show_complete_overlay() -> void:
	if not is_inside_tree() or _exiting:
		return
	_hide_rule_tip()
	# Design 8.6: a room finale first shows the room owner's thank-you card.
	# Bonus Nights (after the shipped rooms) have no owner or signature card: that room is not in this version.
	var room_finale: bool = level != null and level.tag == "finale" and _played_level > 0 \
			and not Rooms.is_bonus_night(_played_level)
	if room_finale and not _owner_card_done and owner_card != null:
		_play_sfx(&"room_final")
		owner_card.open(Rooms.room_index(_played_level))
		return
	# Day 16: then the signature cat card flips over; the result card only after it flew away.
	if room_finale and not _signature_card_done and signature_card != null:
		signature_card.open(Rooms.room_index(_played_level))
		return
	# Day 20: Big Bed, weekly chest or milestone unlocks reveal their new album cat before the result card.
	if not _unlocked_cat_id.is_empty() and not _signature_card_done and signature_card != null:
		signature_card.open_cat(_unlocked_cat_id)
		return
	if is_daily():
		_show_daily_overlay()
		return
	if is_routine():
		_show_routine_end()
		return
	if is_pajama():
		_show_pajama_overlay()
		return
	if is_zen():
		_show_zen_overlay()
		return
	var tag: String = level.tag if level != null else ""
	if tag == "big_bed":
		complete_overlay.set_headline("BIG_BED_DONE")
	elif tag == "finale":
		var fin_level: int = _played_level if _played_level > 0 else GameState.current_level
		if Rooms.is_bonus_night(fin_level):
			complete_overlay.set_headline("BONUS_NIGHT_DONE")
		else:
			complete_overlay.set_headline("RESULT_ROOM_ASLEEP", tr(Rooms.room_name_key(Rooms.room_index(fin_level))))
	else:
		complete_overlay.set_headline("")
	complete_overlay.set_reward(_reward)
	var extra: PackedStringArray = PackedStringArray()
	var extra_args: Dictionary = {}
	if tag == "peak":
		extra.append("PEAK_DONE")
	if tag == "big_bed" or tag == "finale":
		extra.append("REWARD_X3")
	if bool(_golden_shard_result.get("granted", false)):
		extra.append("ALBUM_GOLDEN_SHARD")
		extra_args["ALBUM_GOLDEN_SHARD"] = int(_golden_shard_result.get("shards", 0))
	complete_overlay.set_extra(extra)
	complete_overlay.set_extra_args(extra_args)
	complete_overlay.open(_played_level, _level_title(), session.elapsed_ms if session != null else -1)


## Day 18: result card for the daily puzzle: daily headline, fish (+ weekly chest chip), streak line,
## chest / freeze lines, and a Done button that returns to the daily screen.
func _show_daily_overlay() -> void:
	complete_overlay.set_headline("DAILY_DONE")
	complete_overlay.set_reward(_reward)
	var extra: PackedStringArray = PackedStringArray(["DAILY_STREAK"])
	var args: Dictionary = {"DAILY_STREAK": int(_daily_result.get("streak", 0))}
	var chest: int = int(_daily_result.get("chest", 0))
	if chest > 0:
		extra.append("DAILY_CHEST")
		args["DAILY_CHEST"] = chest
	if bool(_daily_result.get("freeze_used", false)):
		extra.append("DAILY_FREEZE_SAVED")
	complete_overlay.set_extra(extra)
	complete_overlay.set_extra_args(args)
	complete_overlay.set_next_key("DAILY_OK")
	complete_overlay.open(0, _level_title(), session.elapsed_ms if session != null else -1)


## Day 19: boards 1-2 of the routine get a quiet result card (no reward, "Next puzzle"); after the last
## board the good-night scene opens instead and never proposes another level.
func _show_routine_end() -> void:
	if is_routine_finished():
		_open_good_night()
		return
	complete_overlay.set_headline("RESULT_ALL_ASLEEP")
	complete_overlay.set_reward({})
	complete_overlay.set_extra(PackedStringArray())
	complete_overlay.set_next_key("ROUTINE_NEXT")
	complete_overlay.open(0, _level_title(), session.elapsed_ms if session != null else -1)


## Day 22: Pajama Party stage completion card.
func _show_pajama_overlay() -> void:
	var grand: bool = bool(_pajama_result.get("grand_won", false))
	complete_overlay.set_headline("PAJAMA_GRAND_DONE" if grand else "PAJAMA_STAGE_COMPLETE")
	complete_overlay.set_reward(_reward)
	var extra: PackedStringArray = PackedStringArray()
	var args: Dictionary = {}
	if grand:
		extra.append("PAJAMA_GRAND_SHARD")
		args["PAJAMA_GRAND_SHARD"] = int(_pajama_result.get("shards", 1))
	complete_overlay.set_extra(extra)
	complete_overlay.set_extra_args(args)
	var nxt: int = PajamaParty.next_stage(_pajama_week)
	complete_overlay.set_next_key("PAJAMA_NEXT_STAGE" if nxt >= 0 else "DAILY_OK")
	complete_overlay.open(0, _level_title(), session.elapsed_ms if session != null else -1)


## Day 22: Zen Mode completion card — no timer shown, no reward, instant Next Zen Puzzle.
func _show_zen_overlay() -> void:
	complete_overlay.set_headline("ZEN_DONE")
	complete_overlay.set_reward({})
	complete_overlay.set_extra(PackedStringArray())
	complete_overlay.set_next_key("ZEN_NEXT")
	complete_overlay.open(0, _level_title(), -1)


func _open_good_night() -> void:
	if good_night_scene == null:
		good_night_scene = GoodNightScene.new()
		good_night_scene.name = "GoodNightScene"
		good_night_scene.finished.connect(_on_good_night_finished)
		add_child(good_night_scene)   # last child: above the board, cards and popups
	if not good_night_scene.is_open():
		good_night_scene.open(Rooms.display_index(GameState.current_level))


func _on_good_night_finished() -> void:
	_route_to("main_menu")


func _on_owner_card_closed() -> void:
	_owner_card_done = true
	_show_complete_overlay()


func _on_signature_card_closed() -> void:
	_signature_card_done = true
	_show_complete_overlay()


func _on_next_pressed() -> void:
	if is_routine():
		GameState.routine_active = true   # the next screen plays the routine's next board
		_route_to("game")
		return
	if is_pajama():
		var nxt: int = PajamaParty.next_stage(_pajama_week)
		if nxt >= 0:
			GameState.pajama_stage = nxt
			_route_to("game")
		else:
			_route_to("pajama")
		return
	if is_zen():
		GameState.zen_config = _zen_config.duplicate(true)
		_route_to("game")
		return
	_route_to("daily" if is_daily() else "game")


func _route_to(key: String) -> void:
	_last_route = key
	Router.go_to(key)


## Day 18: the top bar shows only "Daily Puzzle #N" in daily mode (the weekday does not fit next to Back on
## phones); the result card keeps the full title with the weekday.
func _top_title() -> String:
	if is_daily():
		return _format_tr("DAILY_TITLE_N", DailyPuzzle.puzzle_number(_daily_date))
	return _level_title()


## Day 19: "Bedtime 2/3".
func _routine_title() -> String:
	return _format_tr("ROUTINE_TITLE_N", _routine_index + 1)


func _level_title() -> String:
	if is_daily():
		# Day 18: "Daily Puzzle #N  ·  Monday".
		return _format_tr("DAILY_TITLE_N", DailyPuzzle.puzzle_number(_daily_date)) + "  ·  " \
				+ tr("WEEKDAY_%d" % clampi(DailyPuzzle.weekday(_daily_date), 1, 7))
	if is_routine():
		return _routine_title()
	if is_pajama():
		return "%s %d/%d  ·  %s" % [tr("PAJAMA_SHORT"), _pajama_stage + 1, PajamaParty.STAGE_COUNT, tr(PajamaParty.stage_name_key(_pajama_stage))]
	if is_zen():
		return "%s  ·  %d×%d" % [tr("ZEN_SHORT"), int(_zen_config.get("width", 7)), int(_zen_config.get("height", 8))]
	var title: String = _format_tr("LEVEL_N", _played_level if _played_level > 0 else GameState.current_level)
	if level != null:
		# Day 13: special boards show their name instead of the tier (keeps the title one short line);
		# breath/peak stay invisible (design 7.5).
		if level.tag == "big_bed":
			title += "  ·  " + tr("BIG_BED")
		elif level.tag == "finale":
			title += "  ·  " + tr("BONUS_NIGHT" if Rooms.is_bonus_night(_played_level) else "ROOM_FINALE")
		else:
			title += "  ·  " + tr("TIER_%d" % clampi(level.tier, 1, 10))
	return title


func _refresh_texts() -> void:
	back_button.text = tr("BACK")
	if settings_button != null:
		settings_button.text = tr("SETTINGS")
		AppSettingsScript.set_accessible_label(settings_button, settings_button.text)
	level_label.text = _top_title()
	_refresh_status()
	undo_button.text = tr("UNDO")
	restart_button.text = tr("RESTART")
	hint_button.text = tr("HINT")
	debug_complete_button.text = tr("DEBUG_COMPLETE")
	if zoom_reset_button != null:
		zoom_reset_button.text = tr("ZOOM_FIT")
		AppSettingsScript.set_accessible_label(zoom_reset_button, zoom_reset_button.text)
	AppSettingsScript.set_accessible_label(back_button, back_button.text)
	AppSettingsScript.set_accessible_label(undo_button, undo_button.text)
	AppSettingsScript.set_accessible_label(restart_button, restart_button.text)
	AppSettingsScript.set_accessible_label(hint_button, hint_button.text)


func _apply_palette() -> void:
	var is_night: bool = Palette.is_night()
	var bg_col: Color = Palette.color("bg")
	var text_col: Color = Palette.color("text")
	var night_pill_fill: Color = Color("#31294E")
	var day_pill_fill: Color = Color("#FFF9EE")

	_background.color = bg_col
	if _room_backdrop != null:
		var r_idx: int = board_view.room_index if board_view != null else Rooms.display_index(GameState.current_level)
		_room_backdrop.texture = ArtAssets.room(r_idx, is_night)
		_room_backdrop.modulate = Color(1.0, 1.0, 1.0, 0.30 if is_night else 0.22)
	level_label.add_theme_color_override("font_color", text_col)

	if level_pill != null:
		ArtAssets.style_card_panel(
			level_pill, is_night, night_pill_fill if is_night else day_pill_fill, 14.0, 10.0, 34, true
		)

	ArtAssets.style_secondary_button(
		back_button, is_night, night_pill_fill if is_night else day_pill_fill, 18.0, 14.0, 30, true
	)
	if settings_button != null:
		ArtAssets.style_secondary_button(
			settings_button, is_night, night_pill_fill if is_night else day_pill_fill, 14.0, 14.0, 30, true
		)

	if reader_bar != null and reader_label != null:
		ArtAssets.style_card_panel(
			reader_bar, is_night, night_pill_fill if is_night else day_pill_fill, 16.0, 10.0, 20, true
		)
		reader_label.add_theme_color_override("font_color", text_col)

	if zoom_reset_button != null:
		ArtAssets.style_secondary_button(
			zoom_reset_button, is_night, night_pill_fill if is_night else day_pill_fill, 12.0, 10.0, 24, true
		)

	# Bottom 3 storybook buttons matching gameplay_living_room_day/night mockups:
	# Day = cream (Undo), soft apricot (Restart), warm coral-peach (Hint); Night = twilight indigo with cream rim.
	ArtAssets.style_secondary_button(
		undo_button, is_night, night_pill_fill if is_night else day_pill_fill, 12.0, 14.0, 30, true
	)
	ArtAssets.style_secondary_button(
		restart_button, is_night, night_pill_fill if is_night else Color("#F6C89F"), 12.0, 14.0, 30, true
	)
	ArtAssets.style_secondary_button(
		hint_button, is_night, night_pill_fill if is_night else Color("#F5A582"), 12.0, 14.0, 30, true
	)

	ArtAssets.style_primary_button(debug_complete_button, is_night, 24.0, 16.0, 30)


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


func _clear_button_overrides(button: Button) -> void:
	var style_names: Array[String] = ["normal", "hover", "pressed", "hover_pressed", "disabled"]
	for style_name: String in style_names:
		button.remove_theme_stylebox_override(style_name)
	var color_names: Array[String] = [
		"font_color",
		"font_hover_color",
		"font_pressed_color",
		"font_hover_pressed_color",
		"font_focus_color",
		"font_disabled_color",
	]
	for color_name: String in color_names:
		button.remove_theme_color_override(color_name)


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


func _format_tr(key: String, value: int) -> String:
	var pattern: String = tr(key)
	if pattern.contains("%"):
		return pattern % value
	return "%s %d" % [pattern, value]


func _on_level_changed(_level: int) -> void:
	level_label.text = _top_title()


func _on_theme_changed(_is_night: bool) -> void:
	_apply_palette()


func _on_settings_pressed() -> void:
	if _has_blocking_overlay():
		return
	_hide_rule_tip()
	_play_sfx(&"ui_tap")
	if settings_overlay != null:
		settings_overlay.open()


func _on_settings_closed() -> void:
	refresh()
	_update_session_running()


func _on_settings_changed(_key: String) -> void:
	if not is_node_ready():
		return
	_apply_help_settings()
	_refresh_texts()
	_apply_palette()
	AppSettingsScript.apply_accessibility_to_tree(self)


# --- Day 24: Zoom Reset & Last-Cat Auto ----------------------------------------------------------

func _on_zoom_changed(z: float) -> void:
	if zoom_reset_button != null:
		zoom_reset_button.visible = z > 1.05


func _on_zoom_reset_pressed() -> void:
	_play_sfx(&"ui_tap")
	if board_input != null:
		board_input.reset_zoom(not AppSettingsScript.is_reduce_motion())


func has_pending_last_cat_auto() -> bool:
	return _last_cat_timer != null and not _last_cat_timer.is_stopped() and _pending_auto_rect.size.x > 0


func _cancel_last_cat_auto() -> void:
	if _last_cat_timer != null:
		_last_cat_timer.stop()
	_pending_auto_rect = Rect2i()
	_pending_auto_cat = null


func _schedule_last_cat_auto_if_ready() -> void:
	_cancel_last_cat_auto()
	if won or board_state == null or level == null or tutorial != null:
		return
	if not AppSettingsScript.is_last_cat_auto():
		return
	var info: Dictionary = LastCatAutoScript.find_auto_rect(board_state)
	if info.is_empty():
		return
	_pending_auto_rect = info["rect"] as Rect2i
	_pending_auto_cat = info["cat"] as CatData
	_pamuk_yawn_for_last_cat(_pending_auto_cat)
	if _last_cat_timer != null and _last_cat_timer.is_inside_tree():
		_last_cat_timer.start(0.18 if AppSettingsScript.is_reduce_motion() else 0.48)


func _pamuk_yawn_for_last_cat(cat: CatData) -> void:
	if pamuk_view == null or board_view == null or cat == null:
		return
	var cat_rect_global: Rect2 = _cat_anchor_global(cat.pos)
	var xform_inv: Transform2D = pamuk_view.get_global_transform_with_canvas().affine_inverse()
	var cat_center: Vector2 = xform_inv * cat_rect_global.get_center()
	var bxform: Transform2D = board_view.get_global_transform_with_canvas()
	var board_local: Rect2 = board_view.layout.board_rect() if board_view.layout != null else Rect2(Vector2.ZERO, board_view.size)
	var b_top_left: Vector2 = xform_inv * (bxform * board_local.position)
	var b_bot_right: Vector2 = xform_inv * (bxform * board_local.end)
	var stand_x: float = b_bot_right.x - 44.0 if cat_center.x < (b_top_left.x + b_bot_right.x) * 0.5 else b_top_left.x + 44.0
	var stand_y: float = clampf(b_top_left.y - 46.0, 215.0, maxf(215.0, pamuk_view.size.y - 160.0))
	if board_view.layout != null:
		pamuk_view.set_cell_size(board_view.layout.cell_size)
	pamuk_view.yawn_at(Vector2(stand_x, stand_y), cat_center)


func _on_last_cat_auto_timeout() -> void:
	var target_rect: Rect2i = _pending_auto_rect
	_pending_auto_rect = Rect2i()
	_pending_auto_cat = null
	if won or board_state == null or target_rect.size.x <= 0 or not AppSettingsScript.is_last_cat_auto():
		return
	var verify: Dictionary = LastCatAutoScript.find_auto_rect(board_state)
	if verify.is_empty() or (verify["rect"] as Rect2i) != target_rect:
		return
	_play_sfx(&"blanket_place")
	Haptics.thud()
	_record_daily_event(1)
	if not is_zen():
		DailyQuests.record_blanket_placed(target_rect.size.x * target_rect.size.y)
	_count_move()
	var removed: Array[Blanket] = board_state.place(target_rect)
	var placed: Blanket = board_state.blanket_at(target_rect.position)
	if placed != null and undo_stack != null:
		undo_stack.record_place(placed, removed)


func _on_back_pressed() -> void:
	_hide_rule_tip()
	if hint_controller != null:
		hint_controller.cancel()
	_play_sfx(&"ui_tap")
	if is_daily():
		_route_to("daily")
	elif is_pajama():
		_route_to("pajama")
	elif is_zen():
		_route_to("zen")
	else:
		_route_to("main_menu")


func _on_menu_pressed() -> void:
	_route_to("main_menu")


func _on_debug_complete_pressed() -> void:
	if is_daily() or is_routine() or is_pajama() or is_zen():
		return   # the debug skip is for journey levels only
	_hide_rule_tip()
	if hint_controller != null:
		hint_controller.cancel()
	_play_sfx(&"ui_tap")
	won = true   # stops the clock without saving the board again
	if session != null:
		session.pause()
	SaveManager.set_value("board_in_progress", null)
	GameState.complete_level()
	_route_to("main_menu")


func _get_audio() -> Node:
	if not is_inside_tree():
		return null
	return get_node_or_null(^"/root/Audio")


func _play_sfx(id: StringName, pitch_step: int = -1) -> void:
	var audio: Node = _get_audio()
	if audio != null and audio.has_method("play_sfx"):
		if pitch_step >= 0:
			audio.call("play_sfx", id, pitch_step)
		else:
			audio.call("play_sfx", id)


## Day 19: Audio soft mode (about 6 dB quieter) for the Bedtime Routine. Found via the tree root so it also
## works from _exit_tree; a missing Audio or method is skipped quietly.
func _set_soft_mode(on: bool) -> void:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	var audio: Node = tree.root.get_node_or_null(^"Audio") if tree != null and tree.root != null else null
	if audio != null and audio.has_method("set_soft_mode"):
		audio.call("set_soft_mode", on)
	_soft_mode_on = on


func _start_music(room_index: int, is_night: bool) -> void:
	var audio: Node = _get_audio()
	if audio != null and audio.has_method("start_music"):
		audio.call("start_music", room_index, is_night)
