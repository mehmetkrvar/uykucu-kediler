extends SceneTree
## Day 17: fish economy (Rewards), FishIcon wiring on MainMenu and OutOfHintsPopup,
## HintController price wiring, and GameScreen solve reward / finale room_final wiring.
## Uses a temporary save path; never touches the player's save.
## Run: godot --headless --path . --script res://tests/test_rewards.gd

const RewardsScript = preload("res://scripts/core/rewards.gd")
const FishIconScript = preload("res://scripts/ui/fish_icon.gd")
const OutOfHintsPopupScript = preload("res://scripts/ui/out_of_hints_popup.gd")
const HintControllerScript = preload("res://scripts/ui/hint_controller.gd")

# Loaded at run time because these scripts reference autoload names directly.
const GAME_SCREEN_PATH: String = "res://scripts/ui/game_screen.gd"
const MAIN_MENU_SCENE_PATH: String = "res://scenes/main_menu.tscn"

const TEST_SAVE: String = "user://test_rewards_save.json"
const SCREEN_SIZE: Vector2 = Vector2(720.0, 1280.0)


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

	func count_sfx(id: StringName) -> int:
		var count: int = 0
		for entry: Dictionary in sfx_calls:
			if StringName(entry.get("id", &"")) == id:
				count += 1
		return count


var _passed: int = 0
var _failed: int = 0

var _sm: Node = null
var _gs: Node = null
var _old_path: String = ""
var _old_persist: bool = true
var _old_fish: int = 100
var _old_hints: int = 3
var _old_level: int = 1
var _old_locale: String = "en"

var _real_audio: Node = null
var _real_audio_index: int = -1
var _fake_audio: _FakeAudio = null


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_old_locale = TranslationServer.get_locale()
	_sm = root.get_node_or_null(^"SaveManager")
	_gs = root.get_node_or_null(^"GameState")
	_check(_sm != null and _gs != null, "SaveManager and GameState autoloads present")
	if _sm == null or _gs == null:
		print("Rewards tests finished: %d passed, %d failed" % [_passed, _failed])
		quit(1)
		return

	_old_path = str(_sm.get("save_path"))
	_old_persist = bool(_sm.get("persist"))
	_old_fish = int(_gs.get("fish"))
	_old_hints = int(_gs.get("hints"))
	_old_level = int(_gs.get("current_level"))

	_install_fake_audio()
	_reset_temp_save()

	_test_constants_and_base_for_tag()
	_test_is_perfect()
	_test_compute()
	_test_grant_streak_stats_and_save()
	await _test_out_of_hints_and_hint_controller_wiring()
	await _test_main_menu_fish_badge()
	await _test_game_screen_rewards_and_finale()

	await process_frame
	_restore_real_audio()
	TranslationServer.set_locale(_old_locale)
	_restore_original_save()

	print("Rewards tests finished: %d passed, %d failed" % [_passed, _failed])
	quit(1 if _failed > 0 else 0)


# ---------------------------------------------------------------------------
# Temp save and Audio isolation
# ---------------------------------------------------------------------------

func _stop_save_debounce() -> void:
	if _sm == null:
		return
	var timer_v: Variant = _sm.get("_debounce_timer")
	if timer_v is Timer:
		(timer_v as Timer).stop()


func _cleanup_temp_save_files() -> void:
	var paths: Array[String] = [TEST_SAVE, TEST_SAVE + ".bak", TEST_SAVE + ".tmp"]
	for p: String in paths:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))


func _reset_temp_save() -> void:
	_stop_save_debounce()
	_cleanup_temp_save_files()
	_sm.set("save_path", TEST_SAVE)
	_sm.set("persist", true)
	_sm.call("load_data")
	_gs.set("fish", RewardsScript.STARTING_FISH)
	_gs.set("hints", RewardsScript.STARTING_HINTS)
	_gs.set("current_level", 1)


func _restore_original_save() -> void:
	_stop_save_debounce()
	_cleanup_temp_save_files()
	_sm.set("save_path", _old_path)
	_sm.set("persist", _old_persist)
	_sm.call("load_data")
	_gs.set("fish", _old_fish)
	_gs.set("hints", _old_hints)
	_gs.set("current_level", _old_level)
	_check(str(_sm.get("save_path")) == _old_path, "SaveManager.save_path restored")
	_check(not FileAccess.file_exists(TEST_SAVE), "temp save file cleaned up")


func _install_fake_audio() -> void:
	var existing: Node = root.get_node_or_null(^"Audio")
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


func _restore_real_audio() -> void:
	if _fake_audio != null and is_instance_valid(_fake_audio):
		if _fake_audio.is_inside_tree():
			root.remove_child(_fake_audio)
		_fake_audio.free()
		_fake_audio = null
	if _real_audio != null and is_instance_valid(_real_audio):
		if not _real_audio.is_inside_tree():
			root.add_child(_real_audio)
			if _real_audio_index >= 0:
				root.move_child(_real_audio, mini(_real_audio_index, root.get_child_count() - 1))
		_real_audio = null


# ---------------------------------------------------------------------------
# Pure Rewards logic
# ---------------------------------------------------------------------------

func _test_constants_and_base_for_tag() -> void:
	_check(RewardsScript.LEVEL_FISH == 10, "LEVEL_FISH == 10")
	_check(RewardsScript.PERFECT_BONUS == 5, "PERFECT_BONUS == 5")
	_check(RewardsScript.BIG_BED_FISH == 30, "BIG_BED_FISH == 30")
	_check(RewardsScript.FINALE_FISH == 150, "FINALE_FISH == 150")
	_check(RewardsScript.DAILY_FISH == 25, "DAILY_FISH == 25")
	_check(RewardsScript.HINT_PRICE == 60, "HINT_PRICE == 60")
	_check(RewardsScript.STARTING_FISH == 100, "STARTING_FISH == 100")
	_check(RewardsScript.STARTING_HINTS == 3, "STARTING_HINTS == 3")

	var expected_bases: Dictionary = {
		"": RewardsScript.LEVEL_FISH,
		"intro": RewardsScript.LEVEL_FISH,
		"breath": RewardsScript.LEVEL_FISH,
		"peak": RewardsScript.LEVEL_FISH,
		"big_bed": RewardsScript.BIG_BED_FISH,
		"finale": RewardsScript.FINALE_FISH,
		"unknown_tag": RewardsScript.LEVEL_FISH,
	}
	for tag_key: Variant in expected_bases.keys():
		var tag: String = str(tag_key)
		var want: int = int(expected_bases[tag_key])
		var got: int = RewardsScript.base_for_tag(tag)
		_check(got == want, "base_for_tag('%s') == %d (got %d)" % [tag, want, got])


func _test_is_perfect() -> void:
	_check(RewardsScript.is_perfect(0, false), "is_perfect(0, false) is true")
	_check(not RewardsScript.is_perfect(0, true), "is_perfect(0, true) is false when help is on")
	_check(not RewardsScript.is_perfect(1, false), "is_perfect(1, false) is false when a paid hint was used")
	_check(not RewardsScript.is_perfect(3, true), "is_perfect(3, true) is false")
	_check(RewardsScript.is_perfect(-1, false), "is_perfect(-1, false) is true")


func _test_compute() -> void:
	var tags: Array[String] = ["", "intro", "breath", "peak", "big_bed", "finale", "custom"]
	for tag: String in tags:
		var expected_base: int = RewardsScript.base_for_tag(tag)
		for perfect: bool in [false, true]:
			var r: Dictionary = RewardsScript.compute(tag, perfect)
			var expected_bonus: int = RewardsScript.PERFECT_BONUS if perfect else 0
			var ok: bool = (
				int(r.get("base", -1)) == expected_base
				and bool(r.get("perfect", not perfect)) == perfect
				and int(r.get("bonus", -1)) == expected_bonus
				and int(r.get("total", -1)) == expected_base + expected_bonus
				and str(r.get("tag", "__bad__")) == tag
			)
			_check(ok, "compute('%s', %s) = %s" % [tag, str(perfect), str(r)])


# ---------------------------------------------------------------------------
# Rewards.grant, perfect_streak, stats.fish_earned, persistence
# ---------------------------------------------------------------------------

func _test_grant_streak_stats_and_save() -> void:
	_reset_temp_save()

	_check(not RewardsScript.can_grant(0), "can_grant(0) is false")
	_check(not RewardsScript.can_grant(-5), "can_grant(-5) is false")
	_check(RewardsScript.can_grant(1), "can_grant(1) is true on fresh save")
	_check(RewardsScript.perfect_streak() == 0, "perfect_streak starts at 0")

	# Level 0 / negative grant pays nothing.
	var r0: Dictionary = RewardsScript.grant(0, "", true)
	_check(
		not bool(r0.get("granted", true))
		and int(r0.get("fish_before", -1)) == 100
		and int(_gs.get("fish")) == 100
		and RewardsScript.perfect_streak() == 0,
		"grant(0) returns granted=false and leaves fish unchanged"
	)

	# First grant: level 1, normal, perfect (+15: 100 -> 115).
	var r1: Dictionary = RewardsScript.grant(1, "", true)
	_check(
		bool(r1.get("granted", false))
		and int(r1.get("fish_before", -1)) == 100
		and int(r1.get("base", 0)) == 10
		and int(r1.get("bonus", 0)) == 5
		and int(r1.get("total", 0)) == 15
		and bool(r1.get("perfect", false)),
		"grant(1, '', true) returns full reward with fish_before=100"
	)
	_check(int(_gs.get("fish")) == 115, "GameState.fish updated to 115")
	_check(int(_sm.call("get_value", "fish", -1)) == 115, "SaveManager fish matches GameState.fish (115)")
	_check(int(_sm.call("get_value", "rewarded_level", 0)) == 1, "rewarded_level set to 1")
	_check(RewardsScript.perfect_streak() == 1, "perfect_streak increments to 1")
	_check(_saved_fish_earned() == 15, "stats.fish_earned is 15")

	# Second grant for the same level: granted=false, fish / streak / fish_earned unchanged.
	var r1_again: Dictionary = RewardsScript.grant(1, "", true)
	_check(
		not bool(r1_again.get("granted", true))
		and int(r1_again.get("fish_before", -1)) == 115
		and int(r1_again.get("total", 0)) == 15
		and int(_gs.get("fish")) == 115
		and int(_sm.call("get_value", "fish", -1)) == 115
		and RewardsScript.perfect_streak() == 1
		and _saved_fish_earned() == 15,
		"second grant for level 1 returns granted=false without changing fish, streak, or fish_earned"
	)
	_check(not RewardsScript.can_grant(1) and RewardsScript.can_grant(2), "can_grant updates after paying level 1")

	# Level 2 peak, perfect (+15: 115 -> 130, streak 2).
	var r2: Dictionary = RewardsScript.grant(2, "peak", true)
	_check(
		bool(r2.get("granted", false))
		and int(r2.get("fish_before", -1)) == 115
		and int(r2.get("total", 0)) == 15
		and int(_gs.get("fish")) == 130
		and RewardsScript.perfect_streak() == 2
		and _saved_fish_earned() == 30,
		"grant(2, 'peak', true) pays 15 and streak becomes 2"
	)

	# Level 10 big_bed, perfect (+35: 130 -> 165, streak 3).
	var r10: Dictionary = RewardsScript.grant(10, "big_bed", true)
	_check(
		bool(r10.get("granted", false))
		and int(r10.get("fish_before", -1)) == 130
		and int(r10.get("base", 0)) == 30
		and int(r10.get("bonus", 0)) == 5
		and int(r10.get("total", 0)) == 35
		and int(_gs.get("fish")) == 165
		and RewardsScript.perfect_streak() == 3
		and _saved_fish_earned() == 65,
		"grant(10, 'big_bed', true) pays 35 and streak becomes 3"
	)

	# Level 11 non-perfect resets streak (+10: 165 -> 175, streak 0).
	var r11: Dictionary = RewardsScript.grant(11, "", false)
	_check(
		bool(r11.get("granted", false))
		and int(r11.get("fish_before", -1)) == 165
		and int(r11.get("bonus", -1)) == 0
		and int(r11.get("total", 0)) == 10
		and int(_gs.get("fish")) == 175
		and RewardsScript.perfect_streak() == 0
		and _saved_fish_earned() == 75,
		"non-perfect grant(11) pays 10 and resets perfect_streak to 0"
	)

	# Level 50 finale, perfect (+155: 175 -> 330, streak 1).
	var r50: Dictionary = RewardsScript.grant(50, "finale", true)
	_check(
		bool(r50.get("granted", false))
		and int(r50.get("fish_before", -1)) == 175
		and int(r50.get("base", 0)) == 150
		and int(r50.get("bonus", 0)) == 5
		and int(r50.get("total", 0)) == 155
		and int(_gs.get("fish")) == 330
		and RewardsScript.perfect_streak() == 1
		and _saved_fish_earned() == 230,
		"grant(50, 'finale', true) pays 155 and starts new streak at 1"
	)

	# Lower level replay does not pay or reset streak.
	var r25: Dictionary = RewardsScript.grant(25, "finale", false)
	_check(
		not bool(r25.get("granted", true))
		and int(_gs.get("fish")) == 330
		and RewardsScript.perfect_streak() == 1
		and _saved_fish_earned() == 230,
		"grant for level below rewarded_level is ignored"
	)

	# Flush to temp save file and reload: disk save and GameState match.
	_sm.call("flush")
	var reloaded: Dictionary = _sm.call("load_data") as Dictionary
	var reloaded_stats_v: Variant = reloaded.get("stats", {})
	var reloaded_stats: Dictionary = reloaded_stats_v as Dictionary if reloaded_stats_v is Dictionary else {}
	_check(
		int(reloaded.get("fish", -1)) == int(_gs.get("fish")) and int(reloaded.get("fish", -1)) == 330,
		"saved fish on disk matches GameState.fish after flush and reload (330)"
	)
	_check(int(reloaded.get("rewarded_level", -1)) == 50, "rewarded_level persists across reload")
	_check(
		int(reloaded.get("perfect_streak", -1)) == 1 and RewardsScript.perfect_streak() == 1,
		"perfect_streak persists across reload"
	)
	_check(int(reloaded_stats.get("fish_earned", -1)) == 230, "stats.fish_earned persists across reload")
	_check(not RewardsScript.can_grant(50) and RewardsScript.can_grant(51), "can_grant holds after reload")


func _saved_fish_earned() -> int:
	var stats_v: Variant = _sm.call("get_value", "stats", {})
	if stats_v is Dictionary:
		return int((stats_v as Dictionary).get("fish_earned", 0))
	return 0


# ---------------------------------------------------------------------------
# OutOfHintsPopup & HintController price + FishIcon wiring
# ---------------------------------------------------------------------------

func _test_out_of_hints_and_hint_controller_wiring() -> void:
	_check(
		OutOfHintsPopupScript.DEFAULT_FISH_PRICE == RewardsScript.HINT_PRICE,
		"OutOfHintsPopup.DEFAULT_FISH_PRICE == Rewards.HINT_PRICE"
	)
	_check(
		HintControllerScript.FISH_PRICE == RewardsScript.HINT_PRICE,
		"HintController.FISH_PRICE == Rewards.HINT_PRICE"
	)

	_reset_temp_save()
	_gs.set("fish", RewardsScript.HINT_PRICE - 1)
	_gs.set("hints", 0)

	var host: Control = Control.new()
	host.name = "OutOfHintsTestHost"
	host.size = SCREEN_SIZE
	root.add_child(host)

	var popup: OutOfHintsPopupScript = OutOfHintsPopupScript.new()
	popup.name = "OutOfHintsPopup"
	host.add_child(popup)
	await process_frame

	TranslationServer.set_locale("en")
	popup.open()
	await process_frame

	var icon_node: Node = popup.buy_button.find_child("FishIcon", true, false) if popup.buy_button != null else null
	_check(icon_node != null and icon_node is FishIconScript, "OutOfHintsPopup buy button contains a FishIcon")
	var icon_ctrl: Control = icon_node as Control
	_check(
		icon_ctrl != null and is_equal_approx(icon_ctrl.custom_minimum_size.x, 28.0),
		"OutOfHintsPopup FishIcon width is 28 px"
	)
	_check(
		popup.buy_label != null and popup.buy_label.text.contains(str(RewardsScript.HINT_PRICE)),
		"OutOfHintsPopup buy label shows HINT_PRICE in en (%s)" % (popup.buy_label.text if popup.buy_label != null else "")
	)
	TranslationServer.set_locale("tr")
	popup.notification(Node.NOTIFICATION_TRANSLATION_CHANGED)
	_check(
		popup.buy_label != null and popup.buy_label.text.contains(str(RewardsScript.HINT_PRICE)),
		"OutOfHintsPopup buy label re-translates in tr (%s)" % (popup.buy_label.text if popup.buy_label != null else "")
	)
	TranslationServer.set_locale("en")
	_check(popup.buy_button != null and popup.buy_button.disabled, "OutOfHintsPopup buy button disabled below HINT_PRICE")

	# Adding 1 fish enables the buy button via GameState.fish_changed, and buying deducts HINT_PRICE.
	_gs.call("add_fish", 1)
	_check(popup.buy_button != null and not popup.buy_button.disabled, "OutOfHintsPopup buy button enables at HINT_PRICE")

	var purchased_count: Array[int] = [0]
	popup.purchased.connect(func() -> void: purchased_count[0] += 1)
	popup.buy_button.pressed.emit()
	_check(
		purchased_count[0] == 1
		and not popup.is_open()
		and int(_gs.get("fish")) == 0
		and int(_gs.get("hints")) == 1,
		"OutOfHintsPopup purchase spends HINT_PRICE, adds 1 hint, closes, and emits purchased"
	)

	host.queue_free()
	await process_frame


# ---------------------------------------------------------------------------
# MainMenu FishBadge wiring
# ---------------------------------------------------------------------------

func _test_main_menu_fish_badge() -> void:
	_reset_temp_save()
	_gs.set("current_level", 1)
	_gs.set("fish", 140)
	_sm.call("set_value", "board_in_progress", null)

	var packed: PackedScene = load(MAIN_MENU_SCENE_PATH) as PackedScene
	_check(packed != null, "main_menu.tscn loads at run time")
	if packed == null:
		return

	var menu: Control = packed.instantiate() as Control
	root.add_child(menu)
	await process_frame
	await process_frame

	var badge: Node = menu.find_child("FishBadge", true, false)
	_check(badge != null and badge is FishIconScript, "MainMenu FishBadge is a FishIcon")
	var badge_ctrl: Control = badge as Control
	_check(
		badge_ctrl != null and badge_ctrl.custom_minimum_size == Vector2(30.0, 22.0),
		"MainMenu FishBadge custom_minimum_size is 30x22"
	)
	var fl: Label = menu.get("fish_label") as Label
	_check(fl != null and fl.text == "140", "MainMenu fish_label shows initial fish count (140)")
	_gs.call("add_fish", 25)
	_check(fl != null and fl.text == "165", "MainMenu fish_label updates on GameState.add_fish (165)")

	root.remove_child(menu)
	menu.free()
	await process_frame


# ---------------------------------------------------------------------------
# GameScreen reward calculation, debug guard, and finale room_final wiring
# ---------------------------------------------------------------------------

func _test_game_screen_rewards_and_finale() -> void:
	var game_script: GDScript = load(GAME_SCREEN_PATH) as GDScript
	_check(game_script != null, "game_screen.gd loads at run time")
	if game_script == null:
		return

	_reset_temp_save()

	# 1) Regular level 1 solved with 0 hints and help off -> perfect (+15: 100 -> 115).
	var r1: Dictionary = await _solve_on_game_screen(game_script, 1, false, false, 0)
	_check(
		bool(r1.get("granted", false))
		and bool(r1.get("perfect", false))
		and int(r1.get("total", 0)) == 15
		and int(r1.get("fish_before", -1)) == 100
		and int(_gs.get("fish")) == 115
		and int(_gs.get("current_level")) == 2
		and RewardsScript.perfect_streak() == 1,
		"GameScreen level 1 solve grants perfect reward (+15) before complete_level"
	)

	# 2) Level 2 with show_mistakes on -> not perfect (+10: 115 -> 125).
	var r2: Dictionary = await _solve_on_game_screen(game_script, 2, true, false, 0)
	_check(
		bool(r2.get("granted", false))
		and not bool(r2.get("perfect", true))
		and int(r2.get("bonus", -1)) == 0
		and int(r2.get("total", 0)) == 10
		and int(_gs.get("fish")) == 125
		and RewardsScript.perfect_streak() == 0,
		"GameScreen show_mistakes disables perfect bonus"
	)

	# 3) Level 3 with sure_glow on -> not perfect (+10: 125 -> 135).
	var r3: Dictionary = await _solve_on_game_screen(game_script, 3, false, true, 0)
	_check(
		bool(r3.get("granted", false))
		and not bool(r3.get("perfect", true))
		and int(r3.get("bonus", -1)) == 0
		and int(r3.get("total", 0)) == 10
		and int(_gs.get("fish")) == 135,
		"GameScreen sure_glow disables perfect bonus"
	)

	# 4) Level 4 with 1 paid hint -> not perfect (+10: 135 -> 145).
	var r4: Dictionary = await _solve_on_game_screen(game_script, 4, false, false, 1)
	_check(
		bool(r4.get("granted", false))
		and not bool(r4.get("perfect", true))
		and int(r4.get("bonus", -1)) == 0
		and int(r4.get("total", 0)) == 10
		and int(_gs.get("fish")) == 145,
		"GameScreen paid hint disables perfect bonus"
	)

	# 5) Debug level (_played_level == 0) gets no reward and does not touch fish.
	var r_dbg: Dictionary = await _solve_on_game_screen(game_script, 2, false, false, 0, 0)
	_check(
		r_dbg.is_empty() and int(_gs.get("fish")) == 145,
		"GameScreen _played_level <= 0 grants no reward and leaves fish unchanged"
	)

	# 6) Finale owner card opens with room_final SFX; owner -> signature -> result order and headlines work.
	TranslationServer.set_locale("en")
	_sm.call("set_value", "board_in_progress", null)
	_sm.call("set_value", "settings.reduce_motion", true)
	_gs.set("current_level", 2)

	var screen: Control = game_script.new() as Control
	screen.name = "TestFinaleGameScreen"
	screen.size = SCREEN_SIZE
	root.add_child(screen)
	await process_frame
	_free_tutorial_nodes(screen)

	var lvl: LevelData = screen.get("level") as LevelData
	lvl.tag = "finale"
	screen.set("_played_level", 50)
	var fin_reward: Dictionary = RewardsScript.compute("finale", true)
	fin_reward["granted"] = true
	fin_reward["fish_before"] = 145
	screen.set("_reward", fin_reward)

	_fake_audio.clear()
	screen.call("_show_complete_overlay")
	var owner_card: Control = screen.get("owner_card") as Control
	var sig_card: Control = screen.get("signature_card") as Control
	var overlay: Control = screen.get("complete_overlay") as Control
	_check(_fake_audio.count_sfx(&"room_final") == 1, "GameScreen plays room_final SFX when owner card opens on finale")
	_check(owner_card != null and bool(owner_card.call("is_open")), "Finale opens RoomOwnerCard first")

	if owner_card != null:
		owner_card.call("close")
	_check(sig_card != null and bool(sig_card.call("is_open")), "Finale opens SignatureCard after RoomOwnerCard")
	_check(_fake_audio.count_sfx(&"room_final") == 1, "room_final SFX is not replayed after owner card closes")

	if sig_card != null:
		sig_card.call("close")
	await create_timer(0.5).timeout
	_check(overlay != null and overlay.visible, "Finale opens LevelCompleteOverlay after SignatureCard closes")
	var headline_lbl: Label = overlay.get("headline_label") as Label if overlay != null else null
	_check(
		headline_lbl != null and headline_lbl.text.contains(tr("ROOM_1")),
		"Finale overlay headline includes room name (%s)" % (headline_lbl.text if headline_lbl != null else "")
	)

	# Big Bed headline
	if overlay != null:
		overlay.call("close")
	screen.set("_owner_card_done", false)
	screen.set("_signature_card_done", false)
	lvl.tag = "big_bed"
	screen.set("_played_level", 10)
	screen.call("_show_complete_overlay")
	_check(
		overlay != null and overlay.visible and headline_lbl != null and headline_lbl.text == tr("BIG_BED_DONE"),
		"Big Bed overlay uses BIG_BED_DONE headline (%s)" % (headline_lbl.text if headline_lbl != null else "")
	)

	# Regular level headline
	if overlay != null:
		overlay.call("close")
	lvl.tag = ""
	screen.set("_played_level", 11)
	screen.call("_show_complete_overlay")
	_check(
		overlay != null and overlay.visible and headline_lbl != null and headline_lbl.text == tr("RESULT_ALL_ASLEEP"),
		"Regular level overlay uses default RESULT_ALL_ASLEEP headline (%s)" % (headline_lbl.text if headline_lbl != null else "")
	)

	screen.queue_free()
	await process_frame


func _solve_on_game_screen(
	game_script: GDScript,
	level_num: int,
	show_mistakes: bool,
	sure_glow: bool,
	hints_used: int,
	override_played_level: int = -1
) -> Dictionary:
	_sm.call("set_value", "board_in_progress", null)
	_sm.call("set_value", "settings.show_mistakes", show_mistakes)
	_sm.call("set_value", "settings.sure_glow", sure_glow)
	_sm.call("set_value", "settings.reduce_motion", true)
	_gs.set("current_level", level_num)

	var screen: Control = game_script.new() as Control
	screen.name = "TestRewardsGameScreen"
	screen.size = SCREEN_SIZE
	root.add_child(screen)
	await process_frame
	_free_tutorial_nodes(screen)

	if override_played_level >= 0:
		screen.set("_played_level", override_played_level)
	if hints_used > 0:
		var sess: LevelSession = screen.get("session") as LevelSession
		if sess != null:
			sess.hints_used = hints_used

	screen.call("_on_level_solved")
	var rew_v: Variant = screen.get("_reward")
	var rew: Dictionary = (rew_v as Dictionary).duplicate(true) if rew_v is Dictionary else {}
	screen.queue_free()
	await process_frame
	return rew


func _free_tutorial_nodes(screen: Node) -> void:
	for prop: String in ["tutorial", "ghost_hand", "tutorial_caption"]:
		var n: Variant = screen.get(prop)
		if n != null and is_instance_valid(n):
			(n as Node).queue_free()
			screen.set(prop, null)


func _check(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		print("FAIL: " + label)
