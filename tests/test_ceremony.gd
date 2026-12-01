extends SceneTree
## Day 13: Big Bed wave, room owner card, result card extras, owner strings.
## Run: godot --headless --path . --script res://tests/test_ceremony.gd

var _passed: int = 0
var _failed: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await _test_wave()
	await _test_owner_card()
	await _test_overlay_extras()
	_test_strings()
	print("Ceremony tests finished: %d passed, %d failed" % [_passed, _failed])
	quit(1 if _failed > 0 else 0)


func _test_wave() -> void:
	var level: LevelData = LevelRepository.load_level(3)
	var state: BoardState = BoardState.new(level)
	var view: BoardView = BoardView.new()
	view.size = Vector2(700, 900)
	root.add_child(view)
	view.set_board(state)
	for r: Rect2i in level.solution:
		state.place(r)
	await create_timer(BoardView.PLACE_ANIM_SEC + 0.3).timeout
	_check(not view.is_animating(), "placing settled")
	view.play_wave(level.solution, 0.05)
	_check(view.is_animating(), "play_wave starts animating")
	await create_timer(level.solution.size() * 0.05 + BoardView.PLACE_ANIM_SEC + 0.5).timeout
	_check(not view.is_animating(), "play_wave ends")
	view.queue_free()


func _test_owner_card() -> void:
	var card: RoomOwnerCard = RoomOwnerCard.new()
	card.size = Vector2(720, 1280)
	root.add_child(card)
	var got: Array[bool] = [false]
	card.closed.connect(func() -> void: got[0] = true)
	TranslationServer.set_locale("tr")
	card.open(2)
	await process_frame
	_check(card.visible and card.is_open(), "owner card opens")
	_check(card.note_label.text.contains("Kitaplarım"), "library owner's note (got %s)" % card.note_label.text)
	_check(card.sign_label.text.contains(tr("ROOM_3")), "signed with the room name")
	card.close_button.pressed.emit()
	_check(got[0] and not card.visible, "close emits closed and hides")
	card.open(23)
	_check(card.note_label.text.length() > 10, "room 24 has a note")
	card.close()
	card.queue_free()


func _test_overlay_extras() -> void:
	var ov: LevelCompleteOverlay = LevelCompleteOverlay.new()
	ov.size = Vector2(720, 1280)
	root.add_child(ov)
	ov.set_extra(PackedStringArray(["PEAK_DONE", "REWARD_X3"]))
	ov.open(19, "Bölüm 19", 65000)
	await process_frame
	_check(ov.extra_label != null and ov.extra_label.visible, "extras visible")
	_check(ov.extra_label.text.contains(tr("PEAK_DONE")) and ov.extra_label.text.contains(tr("REWARD_X3")), "extras text")
	ov.close()
	ov.set_extra(PackedStringArray())
	ov.open(21, "Bölüm 21", 65000)
	await process_frame
	_check(not ov.extra_label.visible, "no extras for a normal level")
	ov.queue_free()


func _test_strings() -> void:
	for loc: String in ["tr", "en"]:
		TranslationServer.set_locale(loc)
		for key: String in ["BIG_BED", "ROOM_FINALE", "PEAK_DONE", "REWARD_X3"]:
			_check(tr(key) != key, "%s translated in %s" % [key, loc])
		for i: int in range(1, 25):
			var k: String = "OWNER_%d" % i
			_check(tr(k) != k and tr(k).length() > 15, "%s translated in %s" % [k, loc])
	TranslationServer.set_locale("tr")


func _check(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		print("FAIL: " + label)
