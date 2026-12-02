extends SceneTree

## Headless integration tests for Day 11 sound wiring (BoardInput, GameScreen,
## MainMenu, ConfirmPopup, LevelCompleteOverlay, and defensive null /root/Audio).
## Run: godot --headless --path . --script res://tests/test_sound_wiring.gd

const BoardInputScript = preload("res://scripts/board/board_input.gd")
const DragLogicScript = preload("res://scripts/core/drag_logic.gd")
const PaletteScript = preload("res://scripts/autoload/palette.gd")
const ConfirmPopupScript = preload("res://scripts/ui/confirm_popup.gd")
const LevelCompleteOverlayScript = preload("res://scripts/ui/level_complete_overlay.gd")
const GAME_SCENE_PATH: String = "res://scenes/game.tscn"
const MAIN_MENU_SCENE_PATH: String = "res://scenes/main_menu.tscn"

const TEST_VIEWPORT_SIZE: Vector2 = Vector2(720.0, 1280.0)


class _FakeAudio extends Node:
	var sfx_calls: Array[Dictionary] = []
	var music_calls: Array[Dictionary] = []

	func play_sfx(id: StringName, pitch_step: int = -1) -> void:
		sfx_calls.append({"id": id, "pitch_step": pitch_step})

	func start_music(room_index: int = 0, night: bool = false) -> void:
		music_calls.append({"room_index": room_index, "night": night})

	func stop_music(_fade: float = 1.0) -> void:
		pass

	func start_ambience(_kind: StringName) -> void:
		pass

	func set_music_enabled(_on: bool) -> void:
		pass

	func apply_settings() -> void:
		pass

	func clear() -> void:
		sfx_calls.clear()
		music_calls.clear()

	func calls_for(id: StringName) -> Array[Dictionary]:
		var out: Array[Dictionary] = []
		for entry: Dictionary in sfx_calls:
			if (entry["id"] as StringName) == id:
				out.append(entry)
		return out

	func count_sfx(id: StringName) -> int:
		return calls_for(id).size()


var _passed: int = 0
var _failed: int = 0
var _real_audio: Node = null
var _real_audio_index: int = -1
var _fake_audio: _FakeAudio = null


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var sm: Node = root.get_node_or_null("SaveManager")
	var gs: Node = root.get_node_or_null("GameState")
	var palette: Node = root.get_node_or_null("Palette")

	# Never touch the real user://save.json during tests.
	var saved_level: int = int(gs.get("current_level")) if gs != null else 1
	var saved_board: Variant = _copy_variant(sm.call("get_value", "board_in_progress", null)) if sm != null else null
	var saved_stats: Variant = _copy_variant(sm.call("get_value", "stats", null)) if sm != null else null
	var saved_recent: Variant = _copy_variant(sm.call("get_value", "recent", null)) if sm != null else null
	var saved_night_mode: int = int(palette.get("night_mode")) if palette != null else int(PaletteScript.NightMode.AUTO)
	if sm != null:
		sm.set("persist", false)

	_install_fake_audio()
	_check(root.get_node_or_null("Audio") == _fake_audio, "Fake /root/Audio installed cleanly")

	await _test_board_input_drag_and_actions()
	await _test_board_input_one_cat_and_invalid()
	await _test_game_screen_wiring(sm, gs, palette)
	await _test_main_menu_and_overlays(sm, gs, palette)
	await _test_missing_audio_defensive(sm, gs)

	# Restore in-memory state (persist stays false so quit never writes save.json).
	if palette != null:
		palette.call("set_night_mode", saved_night_mode)
	if gs != null:
		gs.set("current_level", saved_level)
	if sm != null:
		sm.call("set_value", "current_level", saved_level)
		sm.call("set_value", "board_in_progress", saved_board)
		sm.call("set_value", "stats", saved_stats)
		sm.call("set_value", "recent", saved_recent)

	_restore_real_audio()

	print("Sound wiring tests finished: %d passed, %d failed" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _install_fake_audio() -> void:
	var existing: Node = root.get_node_or_null("Audio")
	if existing != null and existing != _fake_audio:
		_real_audio = existing
		_real_audio_index = existing.get_index()
		root.remove_child(existing)
	if _fake_audio == null or not is_instance_valid(_fake_audio):
		_fake_audio = _FakeAudio.new()
		_fake_audio.name = "Audio"
	if not _fake_audio.is_inside_tree():
		root.add_child(_fake_audio)
	_fake_audio.clear()


func _detach_fake_audio() -> void:
	if _fake_audio != null and is_instance_valid(_fake_audio) and _fake_audio.is_inside_tree():
		root.remove_child(_fake_audio)


func _restore_real_audio() -> void:
	_detach_fake_audio()
	if _fake_audio != null and is_instance_valid(_fake_audio):
		_fake_audio.free()
		_fake_audio = null
	if _real_audio != null and is_instance_valid(_real_audio):
		if not _real_audio.is_inside_tree():
			root.add_child(_real_audio)
			if _real_audio_index >= 0:
				root.move_child(_real_audio, mini(_real_audio_index, root.get_child_count() - 1))
		_real_audio = null


func _test_board_input_drag_and_actions() -> void:
	# Level 4: 5x5 board with cat (1,1)=6 -> solution rect (0,0,2,3).
	var level: LevelData = LevelRepository.load_level(4)
	_check(level != null, "Level 4 loads for BoardInput sound wiring tests")
	if level == null:
		return

	var rig: Dictionary = await _build_rig(level)
	var view: BoardView = rig["view"] as BoardView
	var board_input: BoardInputScript = rig["input"] as BoardInputScript
	var state: BoardState = rig["state"] as BoardState

	var p_0_0: Vector2 = _cell_to_input_local(view, board_input, Vector2i(0, 0))
	var p_1_0: Vector2 = _cell_to_input_local(view, board_input, Vector2i(1, 0))
	var p_0_1: Vector2 = _cell_to_input_local(view, board_input, Vector2i(0, 1))
	var p_1_1: Vector2 = _cell_to_input_local(view, board_input, Vector2i(1, 1))
	var p_1_2: Vector2 = _cell_to_input_local(view, board_input, Vector2i(1, 2))
	var p_4_4: Vector2 = _cell_to_input_local(view, board_input, Vector2i(4, 4))

	# 1) Drag ticks fire only on area changes with rising pitch steps clamp(area-1, 0, 9),
	#    and area_correct fires once when status becomes CORRECT.
	_fake_audio.clear()
	_send_touch_down(board_input, p_0_0)
	_check(
		_fake_audio.count_sfx(&"drag_tick") == 0 and _fake_audio.count_sfx(&"area_correct") == 0,
		"Touch down does not emit drag_tick or area_correct"
	)

	# Drag inside same cell: no area change -> no tick.
	_send_drag(board_input, p_0_0)
	_check(_fake_audio.count_sfx(&"drag_tick") == 0, "Drag within same cell does not emit drag_tick")

	# Area 1 -> 2 (step 1).
	_send_drag(board_input, p_1_0)
	# Rect changes 2x1 -> 1x2, area stays 2 -> must NOT emit another drag_tick.
	_send_drag(board_input, p_0_1)
	# Area 2 -> 4 (step 3).
	_send_drag(board_input, p_1_1)
	# Area 4 -> 6 (step 5) and status OK -> CORRECT (area_correct once).
	_send_drag(board_input, p_1_2)
	# Staying on (1,2) keeps area 6 and status CORRECT -> no duplicate tick or area_correct.
	_send_drag(board_input, p_1_2)

	var ticks: Array[Dictionary] = _fake_audio.calls_for(&"drag_tick")
	var steps: Array[int] = []
	for entry: Dictionary in ticks:
		steps.append(int(entry["pitch_step"]))
	var expected_steps: Array[int] = [1, 3, 5]
	_check(
		steps == expected_steps,
		"drag_tick fires once per area change with rising pitch steps [1, 3, 5] (got %s)" % str(steps)
	)
	_check(
		_fake_audio.count_sfx(&"area_correct") == 1,
		"area_correct fires exactly once when drag status becomes CORRECT"
	)

	# Upper clamp (area 25 -> clamp(24, 0, 9) == 9) and lower clamp (area 1 -> 0).
	_fake_audio.clear()
	_send_drag(board_input, p_4_4)
	_send_drag(board_input, p_0_0)
	var clamp_ticks: Array[Dictionary] = _fake_audio.calls_for(&"drag_tick")
	var clamp_steps: Array[int] = []
	for entry: Dictionary in clamp_ticks:
		clamp_steps.append(int(entry["pitch_step"]))
	var expected_clamp: Array[int] = [9, 0]
	_check(
		clamp_steps == expected_clamp,
		"drag_tick pitch_step clamps to [0, 9] for areas 25 and 1 (got %s)" % str(clamp_steps)
	)

	# Second finger cancels active drag without emitting blanket_place.
	_fake_audio.clear()
	_send_touch_down(board_input, p_4_4, 1)
	_send_touch_up(board_input, p_0_0, 0)
	_check(
		_fake_audio.count_sfx(&"blanket_place") == 0 and state.blankets.is_empty(),
		"Cancelled drag does not emit blanket_place"
	)

	# 2) Drag release places blanket and emits blanket_place.
	_fake_audio.clear()
	_send_touch_down(board_input, p_0_0)
	_send_drag(board_input, p_1_2)
	_send_touch_up(board_input, p_1_2)
	_check(
		_fake_audio.count_sfx(&"blanket_place") == 1 and state.blankets.size() == 1,
		"Drag release emits blanket_place once"
	)

	# 3) Tap on existing blanket emits blanket_remove.
	_fake_audio.clear()
	_send_touch_down(board_input, p_1_1)
	_send_touch_up(board_input, p_1_1)
	_check(
		_fake_audio.count_sfx(&"blanket_remove") == 1 and state.blankets.is_empty(),
		"Tap on placed blanket emits blanket_remove once"
	)

	# 4) Tap on empty cell emits neither blanket_place nor blanket_remove.
	_fake_audio.clear()
	_send_touch_down(board_input, p_0_0)
	_send_touch_up(board_input, p_0_0)
	_check(
		_fake_audio.count_sfx(&"blanket_place") == 0 and _fake_audio.count_sfx(&"blanket_remove") == 0,
		"Tap on empty cell emits no place or remove SFX"
	)

	await _cleanup_rig(rig)


func _test_board_input_one_cat_and_invalid() -> void:
	var level: LevelData = LevelData.from_dict({
		"id": "test_sound_obs",
		"width": 3,
		"height": 3,
		"tier": 1,
		"rows": [
			".#.",
			"...",
			"...",
		],
		"cats": [
			{"x": 0, "y": 0, "n": 1},
			{"x": 2, "y": 0, "n": 3},
			{"x": 1, "y": 2, "n": 4},
		],
	})

	var rig: Dictionary = await _build_rig(level)
	var view: BoardView = rig["view"] as BoardView
	var board_input: BoardInputScript = rig["input"] as BoardInputScript
	var state: BoardState = rig["state"] as BoardState

	var p_0_0: Vector2 = _cell_to_input_local(view, board_input, Vector2i(0, 0))
	var p_2_0: Vector2 = _cell_to_input_local(view, board_input, Vector2i(2, 0))

	# Tap 1-cat -> places 1x1 blanket and emits blanket_place.
	_fake_audio.clear()
	_send_touch_down(board_input, p_0_0)
	_send_touch_up(board_input, p_0_0)
	_check(
		_fake_audio.count_sfx(&"blanket_place") == 1 and state.blanket_at(Vector2i(0, 0)) != null,
		"Tap on 1-cat emits blanket_place"
	)

	# Tap covered 1-cat -> removes blanket and emits blanket_remove.
	_fake_audio.clear()
	_send_touch_down(board_input, p_0_0)
	_send_touch_up(board_input, p_0_0)
	_check(
		_fake_audio.count_sfx(&"blanket_remove") == 1 and state.blanket_at(Vector2i(0, 0)) == null,
		"Second tap on covered 1-cat emits blanket_remove"
	)

	# Drag across obstacle (1,0) and release -> BLOCKED -> Day 14: puzzled "mrr", no blanket_place.
	_fake_audio.clear()
	_send_touch_down(board_input, p_0_0)
	_send_drag(board_input, p_2_0)
	_check(view.preview_status == DragLogicScript.Status.BLOCKED, "Drag over obstacle sets BLOCKED status")
	_send_touch_up(board_input, p_2_0)
	_check(
		_fake_audio.count_sfx(&"mrr") == 1 and _fake_audio.count_sfx(&"invalid") == 0
		and _fake_audio.count_sfx(&"blanket_place") == 0
		and state.blankets.is_empty(),
		"Blocked drop on an obstacle emits mrr SFX and does not place"
	)

	await _cleanup_rig(rig)


func _test_game_screen_wiring(sm: Node, gs: Node, palette: Node) -> void:
	var packed: PackedScene = load(GAME_SCENE_PATH) as PackedScene
	_check(packed != null, "game.tscn loads for GameScreen sound wiring tests")
	if packed == null:
		return

	if sm != null:
		sm.call("set_value", "board_in_progress", null)
	if gs != null:
		gs.set("current_level", 4)
	if palette != null:
		palette.call("set_night_mode", PaletteScript.NightMode.ON)

	_fake_audio.clear()
	var host: Control = Control.new()
	host.name = "GameScreenSoundTestHost"
	host.position = Vector2.ZERO
	host.size = TEST_VIEWPORT_SIZE
	root.add_child(host)

	var screen: Control = packed.instantiate() as Control
	host.add_child(screen)
	await process_frame
	await process_frame

	# 1) start_music called on _ready with room of level and night flag.
	var expected_room: int = Rooms.room_index(4)
	var music_ok: bool = (
		_fake_audio.music_calls.size() == 1
		and int(_fake_audio.music_calls[0]["room_index"]) == expected_room
		and bool(_fake_audio.music_calls[0]["night"]) == true
	)
	_check(music_ok, "GameScreen._ready calls start_music(room=%d, night=true)" % expected_room)
	_check(_fake_audio.count_sfx(&"cat_sleep") == 0, "GameScreen initial load does not emit cat_sleep")

	var board_input: BoardInputScript = screen.get("board_input") as BoardInputScript
	var level: LevelData = screen.get("level") as LevelData
	var undo_btn: Button = screen.get("undo_button") as Button
	var restart_btn: Button = screen.get("restart_button") as Button
	var hint_btn: Button = screen.get("hint_button") as Button
	var back_btn: Button = screen.get("back_button") as Button
	var popup: ConfirmPopupScript = screen.get("confirm_popup") as ConfirmPopupScript
	var overlay: LevelCompleteOverlayScript = screen.get("complete_overlay") as LevelCompleteOverlayScript

	_check(
		board_input != null and level != null and level.solution.size() >= 6,
		"GameScreen loaded handmade level 4 with solution"
	)
	if board_input == null or level == null or level.solution.size() < 6:
		host.queue_free()
		await process_frame
		return

	# 2) Cat newly falling asleep emits cat_sleep once.
	_fake_audio.clear()
	_drag_rect(board_input, level.solution[0])
	_check(
		_fake_audio.count_sfx(&"cat_sleep") == 1 and _fake_audio.count_sfx(&"blanket_place") == 1,
		"First sleeping cat emits cat_sleep once alongside blanket_place"
	)

	# 3) Second cat falling asleep immediately (< 0.25 s) is rate-limited.
	_fake_audio.clear()
	_drag_rect(board_input, level.solution[1])
	_check(
		_fake_audio.count_sfx(&"cat_sleep") == 0,
		"cat_sleep is rate-limited within 0.25 s cooldown"
	)

	# 4) After >= 0.25 s cooldown, next sleeping cat emits cat_sleep again.
	await _wait_ms(300)
	_fake_audio.clear()
	_drag_rect(board_input, level.solution[2])
	_check(
		_fake_audio.count_sfx(&"cat_sleep") == 1,
		"cat_sleep fires again after 0.25 s cooldown elapses"
	)

	# 5) GameScreen buttons emit ui_tap.
	_fake_audio.clear()
	undo_btn.pressed.emit()
	_check(_fake_audio.count_sfx(&"ui_tap") == 1, "GameScreen undo_button emits ui_tap")

	_fake_audio.clear()
	restart_btn.pressed.emit()
	_check(
		_fake_audio.count_sfx(&"ui_tap") == 1 and popup != null and popup.visible,
		"GameScreen restart_button emits ui_tap and opens ConfirmPopup"
	)

	_fake_audio.clear()
	if popup != null and popup.no_button != null:
		popup.no_button.pressed.emit()
	_check(
		_fake_audio.count_sfx(&"ui_tap") == 1 and popup != null and not popup.visible,
		"ConfirmPopup no_button inside GameScreen emits ui_tap once"
	)

	_fake_audio.clear()
	hint_btn.pressed.emit()
	_check(_fake_audio.count_sfx(&"ui_tap") == 1, "GameScreen hint_button emits ui_tap")

	_fake_audio.clear()
	_emit_button_without_router_transition(back_btn)
	_check(_fake_audio.count_sfx(&"ui_tap") == 1, "GameScreen back_button emits ui_tap")

	# 6) Solving the level emits level_complete once and suppresses cat_sleep on the win wave.
	_drag_rect(board_input, level.solution[2])
	_drag_rect(board_input, level.solution[3])
	_drag_rect(board_input, level.solution[4])
	# Wait past cat_sleep cooldown so suppression on win is proven independent of rate limit.
	await _wait_ms(300)
	_fake_audio.clear()
	_drag_rect(board_input, level.solution[5])
	_check(bool(screen.get("won")), "GameScreen marks level as won after placing final blanket")
	_check(
		_fake_audio.count_sfx(&"level_complete") == 1,
		"GameScreen emits level_complete once on win"
	)
	_check(
		_fake_audio.count_sfx(&"cat_sleep") == 0,
		"GameScreen does not emit cat_sleep during the win move / win wave"
	)

	# 7) LevelCompleteOverlay menu_button inside GameScreen emits ui_tap once (no double tap).
	if overlay != null and overlay.menu_button != null:
		overlay.open(4, "Level 4", 12000)
		_fake_audio.clear()
		_emit_button_without_router_transition(overlay.menu_button)
		_check(
			_fake_audio.count_sfx(&"ui_tap") == 1,
			"LevelCompleteOverlay menu_button in GameScreen emits ui_tap exactly once"
		)

	host.queue_free()
	await process_frame


func _test_main_menu_and_overlays(sm: Node, gs: Node, palette: Node) -> void:
	var menu_packed: PackedScene = load(MAIN_MENU_SCENE_PATH) as PackedScene
	_check(menu_packed != null, "main_menu.tscn loads for MainMenu sound wiring tests")
	if menu_packed != null:
		if sm != null:
			sm.call("set_value", "board_in_progress", null)
		if gs != null:
			gs.set("current_level", 4)
		if palette != null:
			palette.call("set_night_mode", PaletteScript.NightMode.OFF)

		_fake_audio.clear()
		var host: Control = Control.new()
		host.name = "MainMenuSoundTestHost"
		host.position = Vector2.ZERO
		host.size = TEST_VIEWPORT_SIZE
		root.add_child(host)

		var menu: Control = menu_packed.instantiate() as Control
		host.add_child(menu)
		await process_frame
		await process_frame

		var expected_room: int = Rooms.room_index(4)
		var menu_music_ok: bool = (
			_fake_audio.music_calls.size() == 1
			and int(_fake_audio.music_calls[0]["room_index"]) == expected_room
			and bool(_fake_audio.music_calls[0]["night"]) == false
		)
		_check(menu_music_ok, "MainMenu._ready calls start_music(room=%d, night=false)" % expected_room)

		var settings_btn: Button = menu.get("settings_button") as Button
		var play_btn: Button = menu.get("play_button") as Button

		_fake_audio.clear()
		if settings_btn != null:
			settings_btn.pressed.emit()
		_check(_fake_audio.count_sfx(&"ui_tap") == 1, "MainMenu settings_button emits ui_tap")

		_fake_audio.clear()
		if play_btn != null:
			_emit_button_without_router_transition(play_btn)
		_check(_fake_audio.count_sfx(&"ui_tap") == 1, "MainMenu play_button emits ui_tap")

		host.queue_free()
		await process_frame

	# Standalone ConfirmPopup buttons -> ui_tap.
	var popup_host: Control = Control.new()
	popup_host.name = "PopupSoundTestHost"
	popup_host.size = TEST_VIEWPORT_SIZE
	root.add_child(popup_host)

	var popup: ConfirmPopupScript = ConfirmPopupScript.new()
	popup_host.add_child(popup)
	await process_frame

	popup.open("RESTART_CONFIRM", "YES", "NO")
	_fake_audio.clear()
	popup.yes_button.pressed.emit()
	_check(_fake_audio.count_sfx(&"ui_tap") == 1, "ConfirmPopup yes_button emits ui_tap")

	popup.open("RESTART_CONFIRM", "YES", "NO")
	_fake_audio.clear()
	popup.no_button.pressed.emit()
	_check(_fake_audio.count_sfx(&"ui_tap") == 1, "ConfirmPopup no_button emits ui_tap")

	popup_host.queue_free()
	await process_frame

	# Standalone LevelCompleteOverlay buttons -> ui_tap.
	var overlay_host: Control = Control.new()
	overlay_host.name = "OverlaySoundTestHost"
	overlay_host.size = TEST_VIEWPORT_SIZE
	root.add_child(overlay_host)

	var overlay: LevelCompleteOverlayScript = LevelCompleteOverlayScript.new()
	overlay_host.add_child(overlay)
	await process_frame

	overlay.open(4, "Level 4", 83000)
	_fake_audio.clear()
	overlay.next_button.pressed.emit()
	_check(_fake_audio.count_sfx(&"ui_tap") == 1, "LevelCompleteOverlay next_button emits ui_tap")

	_fake_audio.clear()
	overlay.menu_button.pressed.emit()
	_check(_fake_audio.count_sfx(&"ui_tap") == 1, "LevelCompleteOverlay menu_button emits ui_tap")

	overlay_host.queue_free()
	await process_frame


func _test_missing_audio_defensive(sm: Node, gs: Node) -> void:
	_detach_fake_audio()
	_check(root.get_node_or_null("Audio") == null, "/root/Audio absent for defensive null test")

	var level: LevelData = LevelRepository.load_level(4)
	var rig: Dictionary = await _build_rig(level)
	var view: BoardView = rig["view"] as BoardView
	var board_input: BoardInputScript = rig["input"] as BoardInputScript
	var state: BoardState = rig["state"] as BoardState

	var p_0_0: Vector2 = _cell_to_input_local(view, board_input, Vector2i(0, 0))
	var p_1_2: Vector2 = _cell_to_input_local(view, board_input, Vector2i(1, 2))
	_send_touch_down(board_input, p_0_0)
	_send_drag(board_input, p_1_2)
	_send_touch_up(board_input, p_1_2)
	_check(state.blankets.size() == 1, "BoardInput drag and place succeeds when /root/Audio is null")

	_send_touch_down(board_input, p_0_0)
	_send_touch_up(board_input, p_0_0)
	_check(state.blankets.is_empty(), "BoardInput tap remove succeeds when /root/Audio is null")
	await _cleanup_rig(rig)

	if sm != null:
		sm.call("set_value", "board_in_progress", null)
	if gs != null:
		gs.set("current_level", 4)
	var menu_packed: PackedScene = load(MAIN_MENU_SCENE_PATH) as PackedScene
	if menu_packed != null:
		var host: Control = Control.new()
		host.name = "NullAudioMenuHost"
		host.size = TEST_VIEWPORT_SIZE
		root.add_child(host)
		var menu: Control = menu_packed.instantiate() as Control
		host.add_child(menu)
		await process_frame
		var settings_btn: Button = menu.get("settings_button") as Button
		if settings_btn != null:
			settings_btn.pressed.emit()
		_check(menu.is_inside_tree(), "MainMenu runs and handles taps when /root/Audio is null")
		host.queue_free()
		await process_frame

	var ui_host: Control = Control.new()
	ui_host.name = "NullAudioUiHost"
	ui_host.size = TEST_VIEWPORT_SIZE
	root.add_child(ui_host)
	var popup: ConfirmPopupScript = ConfirmPopupScript.new()
	var overlay: LevelCompleteOverlayScript = LevelCompleteOverlayScript.new()
	ui_host.add_child(popup)
	ui_host.add_child(overlay)
	await process_frame
	popup.open("RESTART_CONFIRM", "YES", "NO")
	popup.yes_button.pressed.emit()
	overlay.open(4, "Level 4", 1000)
	overlay.next_button.pressed.emit()
	_check(not popup.visible and overlay.visible, "ConfirmPopup and LevelCompleteOverlay handle taps when /root/Audio is null")
	ui_host.queue_free()
	await process_frame


func _build_rig(level: LevelData) -> Dictionary:
	var host: Control = Control.new()
	host.name = "TestSoundBoardHost"
	host.position = Vector2.ZERO
	host.size = TEST_VIEWPORT_SIZE
	root.add_child(host)

	var view: BoardView = BoardView.new()
	view.name = "BoardView"
	view.position = Vector2.ZERO
	view.size = TEST_VIEWPORT_SIZE
	host.add_child(view)

	var board_input: BoardInputScript = BoardInputScript.new()
	board_input.name = "BoardInput"
	board_input.position = Vector2.ZERO
	board_input.size = TEST_VIEWPORT_SIZE
	host.add_child(board_input)

	var state: BoardState = BoardState.new(level)
	view.set_board(state)
	board_input.setup(view)

	await process_frame
	await process_frame

	return {
		"host": host,
		"view": view,
		"input": board_input,
		"state": state,
	}


func _cleanup_rig(rig: Dictionary) -> void:
	var host: Node = rig.get("host") as Node
	if host != null and is_instance_valid(host):
		host.queue_free()
	await process_frame


func _cell_to_input_local(view: BoardView, board_input: BoardInputScript, cell: Vector2i) -> Vector2:
	var view_local: Vector2 = view.layout.cell_rect(cell).get_center()
	var global_pos: Vector2 = view.get_global_transform_with_canvas() * view_local
	return board_input.get_global_transform_with_canvas().affine_inverse() * global_pos


func _send_touch_down(board_input: BoardInputScript, pos: Vector2, index: int = 0) -> void:
	var ev: InputEventScreenTouch = InputEventScreenTouch.new()
	ev.index = index
	ev.pressed = true
	ev.position = pos
	board_input._gui_input(ev)


func _send_touch_up(board_input: BoardInputScript, pos: Vector2, index: int = 0) -> void:
	var ev: InputEventScreenTouch = InputEventScreenTouch.new()
	ev.index = index
	ev.pressed = false
	ev.position = pos
	board_input._gui_input(ev)


func _send_drag(board_input: BoardInputScript, pos: Vector2, index: int = 0) -> void:
	var ev: InputEventScreenDrag = InputEventScreenDrag.new()
	ev.index = index
	ev.position = pos
	board_input._gui_input(ev)


func _drag_rect(board_input: BoardInputScript, r: Rect2i) -> void:
	var a: Vector2 = _cell_to_input_local(board_input.view, board_input, r.position)
	var b: Vector2 = _cell_to_input_local(board_input.view, board_input, r.end - Vector2i.ONE)
	_send_touch_down(board_input, a)
	if r.size != Vector2i.ONE:
		_send_drag(board_input, b)
	_send_touch_up(board_input, b)


func _emit_button_without_router_transition(btn: Button) -> void:
	var router: Node = root.get_node_or_null("Router")
	var prev_transitioning: bool = false
	if router != null:
		prev_transitioning = bool(router.get("_transitioning"))
		router.set("_transitioning", true)
	btn.pressed.emit()
	if router != null:
		router.set("_transitioning", prev_transitioning)


func _wait_ms(ms: int) -> void:
	var t0: int = Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < ms:
		await process_frame


func _copy_variant(v: Variant) -> Variant:
	if v is Dictionary:
		return (v as Dictionary).duplicate(true)
	if v is Array:
		return (v as Array).duplicate(true)
	return v


func _check(condition: bool, label: String) -> void:
	if condition:
		_passed += 1
		print("PASS: %s" % label)
	else:
		_failed += 1
		print("FAIL: %s" % label)
