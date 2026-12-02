extends SceneTree
## Day 16: signature cats. SignatureCats data (look, name keys, guest pick, won rooms with a temporary
## save), the SignatureCard (flip, close flight, reduce_motion fades, Android back), CatView drawing
## every signature look in all states, and the GameScreen guest marking + finale card order.
## Uses a temporary save path; never touches the player's save.
## Run: godot --headless --path . --script res://tests/test_signature.gd

const SignatureCatsScript = preload("res://scripts/core/signature_cats.gd")
const SignatureCardScript = preload("res://scripts/ui/signature_card.gd")
const CatViewScript = preload("res://scripts/board/cat_view.gd")
const CatDataScript = preload("res://scripts/core/cat_data.gd")
const PaletteScript = preload("res://scripts/autoload/palette.gd")
const GAME_SCREEN_PATH := "res://scripts/ui/game_screen.gd"   # loaded at run time: autoload names are unknown at compile time

const TEST_SAVE: String = "user://test_signature_save.json"
const SCREEN_SIZE: Vector2 = Vector2(720.0, 1280.0)
const DRAW_KINDS: Array[String] = ["normal", "mystery", "box", "long", "kitten"]

var _passed: int = 0
var _failed: int = 0
var _sm: Node = null
var _gs: Node = null
var _palette: Node = null
var _old_path: String = ""
var _old_locale: String = ""
var _old_level: int = 1
var _old_night_mode: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_old_locale = TranslationServer.get_locale()
	_sm = root.get_node_or_null(^"SaveManager")
	_gs = root.get_node_or_null(^"GameState")
	_palette = root.get_node_or_null(^"Palette")
	if _palette != null:
		_old_night_mode = int(_palette.get("night_mode"))
	if _gs != null:
		_old_level = int(_gs.get("current_level"))
	if _sm != null:
		_old_path = str(_sm.get("save_path"))
		_cleanup_temp_save_files()
		_sm.set("save_path", TEST_SAVE)
		_sm.call("load_data")
		_sm.call("set_value", "board_in_progress", null)
		_sm.call("set_value", "settings.reduce_motion", false)
	if _gs != null:
		_gs.set("current_level", 1)

	_test_looks()
	_test_strings()
	_test_guest_index()
	_test_won_rooms()
	await _test_signature_card()
	await _test_cat_view_draws()
	await _test_game_screen_wiring()

	await process_frame
	TranslationServer.set_locale(_old_locale)
	if _palette != null:
		_palette.call("set_night_mode", _old_night_mode)
	if _gs != null:
		_gs.set("current_level", _old_level)
	if _sm != null:
		var timer_var: Variant = _sm.get("_debounce_timer")
		if timer_var is Timer:
			(timer_var as Timer).stop()
		_sm.set("save_path", _old_path)
		_sm.call("load_data")
	_cleanup_temp_save_files()

	print("Signature tests finished: %d passed, %d failed" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _cleanup_temp_save_files() -> void:
	for p: String in [TEST_SAVE, TEST_SAVE + ".bak", TEST_SAVE + ".tmp"]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))


# ---------------------------------------------------------------------------
# SignatureCats data
# ---------------------------------------------------------------------------

func _test_looks() -> void:
	var all_ok: bool = true
	for room: int in range(24):
		var lk: Dictionary = SignatureCatsScript.look(room)
		var ok: bool = lk.get("fur") is Color and lk.get("pattern") is StringName \
				and lk.get("pattern_color") is Color and lk.get("accessory") is StringName \
				and lk.get("ears") is StringName and lk.get("tail") is StringName and lk.get("eyes") is Array
		if ok:
			var eyes: Array = lk["eyes"] as Array
			ok = eyes.size() == 2 and eyes[0] is Color and eyes[1] is Color
		if not ok:
			all_ok = false
			print("FAIL detail: look(%d) = %s" % [room, str(lk)])
	_check(all_ok, "look() returns the full descriptor for rooms 0..23")

	_check(SignatureCatsScript.name_key(0) == "SIG_1" and SignatureCatsScript.name_key(23) == "SIG_24",
		"name_key maps rooms 0..23 to SIG_1..SIG_24")
	_check(SignatureCatsScript.name_key(24) == "SIG_1", "name_key wraps like Rooms")
	_check((SignatureCatsScript.look(24)["fur"] as Color).is_equal_approx(SignatureCatsScript.look(0)["fur"] as Color),
		"look wraps after 24 rooms")

	var l0: Dictionary = SignatureCatsScript.look(0)
	var fur0: Color = l0["fur"] as Color
	_check(fur0.v > 0.95 and fur0.s < 0.1, "Pamuk is white")
	var l2: Dictionary = SignatureCatsScript.look(2)
	_check(l2["ears"] == SignatureCatsScript.EARS_FOLDED and l2["accessory"] == SignatureCatsScript.ACCESSORY_GLASSES,
		"Professor: folded ears and glasses")
	_check(SignatureCatsScript.look(1)["pattern"] == SignatureCatsScript.PATTERN_TABBY, "Cinnamon is a tabby")
	_check(SignatureCatsScript.look(3)["pattern"] == SignatureCatsScript.PATTERN_CALICO
		and SignatureCatsScript.look(3)["accessory"] == SignatureCatsScript.ACCESSORY_DAISY, "Daisy: calico with a daisy")
	_check(SignatureCatsScript.look(4)["accessory"] == SignatureCatsScript.ACCESSORY_CROWN, "Box King wears a crown")
	_check(SignatureCatsScript.look(5)["accessory"] == SignatureCatsScript.ACCESSORY_SCARF
		and SignatureCatsScript.look(5)["tail"] == SignatureCatsScript.TAIL_FLUFFY, "Snowy: scarf and fluffy tail")
	var eyes6: Array = SignatureCatsScript.look(6)["eyes"] as Array
	_check((eyes6[0] as Color).b > (eyes6[0] as Color).r, "Wave has turquoise eyes")
	var eyes7: Array = SignatureCatsScript.look(7)["eyes"] as Array
	_check(not (eyes7[0] as Color).is_equal_approx(eyes7[1] as Color), "Van Cat has odd eyes")
	_check(SignatureCatsScript.look(7)["tail"] == SignatureCatsScript.TAIL_AUBURN, "Van Cat has an auburn tail")
	_check(SignatureCatsScript.look(8)["tail"] == SignatureCatsScript.TAIL_BOBTAIL
		and SignatureCatsScript.look(8)["accessory"] == SignatureCatsScript.ACCESSORY_PETAL, "Sakura: bobtail and petal")
	var later_plain: bool = true
	for room: int in range(9, 24):
		if SignatureCatsScript.look(room)["accessory"] != SignatureCatsScript.ACCESSORY_NONE:
			later_plain = false
	_check(later_plain, "rooms 10..24 have no accessory yet")

	# look() hands out a copy: changing it must not change the data.
	var lk_copy: Dictionary = SignatureCatsScript.look(7)
	(lk_copy["eyes"] as Array)[0] = Color.RED
	lk_copy["fur"] = Color.BLACK
	var again: Dictionary = SignatureCatsScript.look(7)
	_check(not (again["fur"] as Color).is_equal_approx(Color.BLACK)
		and not ((again["eyes"] as Array)[0] as Color).is_equal_approx(Color.RED), "look() returns a fresh copy")


func _test_strings() -> void:
	var expected_tr: Dictionary[int, String] = {1: "Pamuk", 2: "Tarçın", 3: "Profesör", 8: "Van Kedisi", 9: "Sakura"}
	var expected_en: Dictionary[int, String] = {2: "Cinnamon", 3: "Professor", 4: "Daisy", 5: "Box King", 6: "Snowy"}
	for loc: String in ["en", "tr"]:
		TranslationServer.set_locale(loc)
		var all_ok: bool = true
		for i: int in range(1, 25):
			var key: String = "SIG_%d" % i
			var txt: String = tr(key)
			if txt == key or txt.is_empty():
				all_ok = false
				print("FAIL detail: %s untranslated in %s" % [key, loc])
		_check(all_ok, "SIG_1..SIG_24 translate in %s" % loc)
		var line: String = tr("SIG_NEW_FRIEND")
		_check(line != "SIG_NEW_FRIEND" and not line.is_empty(), "SIG_NEW_FRIEND translates in %s" % loc)
		var names: Dictionary[int, String] = expected_en if loc == "en" else expected_tr
		var names_ok: bool = true
		for i: int in names.keys():
			if tr("SIG_%d" % i) != names[i]:
				names_ok = false
				print("FAIL detail: SIG_%d in %s is '%s'" % [i, loc, tr("SIG_%d" % i)])
		_check(names_ok, "signature names match design EK B in %s" % loc)
	TranslationServer.set_locale("en")


func _make_level(kinds: Array[String], tag: String = "") -> LevelData:
	var cats: Array = []
	for i: int in range(kinds.size()):
		cats.append({"x": i, "y": 0, "n": 1, "kind": kinds[i]})
	var lvl: LevelData = LevelData.from_dict({
		"id": "test_sig",
		"width": maxi(kinds.size(), 1),
		"height": 1,
		"tier": 2,
		"cats": cats,
	})
	lvl.tag = tag
	return lvl


func _test_guest_index() -> void:
	var kinds: Array[String] = ["box", "normal", "mystery", "normal", "normal", "long", "normal"]
	var lvl: LevelData = _make_level(kinds)
	var all_normal: bool = true
	var deterministic: bool = true
	var picks: Dictionary[int, bool] = {}
	for n: int in range(6, 200):
		if LevelPlan.level_tag(n) == "finale":
			continue
		var idx: int = SignatureCatsScript.guest_cat_index(lvl, n)
		if idx < 0 or idx >= lvl.cats.size() or lvl.cats[idx].kind != CatData.Kind.NORMAL:
			all_normal = false
		if SignatureCatsScript.guest_cat_index(lvl, n) != idx:
			deterministic = false
		# Same level number on another device: a fresh copy of the level gives the same pick.
		if SignatureCatsScript.guest_cat_index(_make_level(kinds), n) != idx:
			deterministic = false
		picks[idx] = true
	_check(all_normal, "guest is always a NORMAL cat")
	_check(deterministic, "guest pick is deterministic for the level number")
	_check(picks.size() >= 3, "guest pick varies between levels (%d different cats)" % picks.size())

	var tutorial_ok: bool = true
	for n: int in range(1, 6):
		if SignatureCatsScript.guest_cat_index(lvl, n) != -1:
			tutorial_ok = false
	_check(tutorial_ok, "no guest on handmade levels 1..5")
	_check(SignatureCatsScript.guest_cat_index(lvl, 50) == -1, "no guest on a room finale (by level number)")
	_check(SignatureCatsScript.guest_cat_index(_make_level(kinds, "finale"), 77) == -1, "no guest on a finale-tagged level")
	var specials: Array[String] = ["box", "mystery", "long"]
	_check(SignatureCatsScript.guest_cat_index(_make_level(specials), 77) == -1, "no guest without a NORMAL cat")
	_check(SignatureCatsScript.guest_cat_index(null, 77) == -1, "null level gives -1")


func _test_won_rooms() -> void:
	if _sm == null:
		_check(false, "SaveManager autoload present")
		return
	_sm.call("set_value", SignatureCatsScript.SAVE_KEY, [])
	_check(SignatureCatsScript.won_rooms().is_empty(), "no signature cat won at start")
	_check(not SignatureCatsScript.has_won(3), "has_won false before mark_won")
	SignatureCatsScript.mark_won(3)
	SignatureCatsScript.mark_won(0)
	SignatureCatsScript.mark_won(3)
	SignatureCatsScript.mark_won(-1)
	SignatureCatsScript.mark_won(24)
	_check(SignatureCatsScript.has_won(3) and SignatureCatsScript.has_won(0), "mark_won records rooms")
	_check(not SignatureCatsScript.has_won(1) and not SignatureCatsScript.has_won(24), "other rooms not won")
	_check(SignatureCatsScript.won_rooms() == [0, 3], "won_rooms sorted, no duplicates, range checked")
	var raw: Variant = _sm.call("get_value", SignatureCatsScript.SAVE_KEY, [])
	_check(raw is Array and (raw as Array).size() == 2, "won rooms stored under SAVE_KEY in the (temp) save")
	# A save loaded from JSON holds floats.
	_sm.call("set_value", SignatureCatsScript.SAVE_KEY, [5.0, 2.0, "x", 99.0])
	_check(SignatureCatsScript.won_rooms() == [2, 5], "won_rooms reads JSON floats and skips junk")
	_sm.call("set_value", SignatureCatsScript.SAVE_KEY, [])


# ---------------------------------------------------------------------------
# SignatureCard
# ---------------------------------------------------------------------------

func _test_signature_card() -> void:
	TranslationServer.set_locale("en")
	_sm.call("set_value", "settings.reduce_motion", false)
	if _palette != null:
		_palette.call("set_night_mode", PaletteScript.NightMode.OFF)
	var card: SignatureCardScript = SignatureCardScript.new()
	card.name = "TestSignatureCard"
	root.add_child(card)
	await process_frame

	var closed_count: Array[int] = [0]
	card.closed.connect(func() -> void: closed_count[0] += 1)

	_check(not card.is_open() and not card.visible, "card starts hidden")
	card.open(4)
	_check(card.is_open() and card.visible, "open() shows the card")
	_check(not card.is_face_shown(), "the card starts on its back side (flip pending)")
	_check(card.cat_view != null and card.cat_view.signature_room == 4, "the card's cat wears the room's look")
	_check(card.cat_view != null and card.cat_view.state == CatViewScript.State.SLEEPING, "the card's cat sleeps")
	_check(card.cat_view != null and not card.cat_view.show_badge, "no number badge on the card's cat")
	_check(card.name_label.text == "Box King", "name label shows tr(SIG_5): '%s'" % card.name_label.text)
	_check(card.line_label.text == tr("SIG_NEW_FRIEND"), "new friend line shown")
	_check(card.close_button.custom_minimum_size.y >= 96.0, "close button at least 96 px high")

	# Flip: scale.x goes through ~0 while the faces swap.
	var face: Control = card.get("_card") as Control
	var min_scale_x: float = 1.0
	var t0: int = Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 1200 and card.is_animating():
		min_scale_x = minf(min_scale_x, face.scale.x)
		await process_frame
	_check(min_scale_x < 0.35, "card flips (scale.x went down to %.2f)" % min_scale_x)
	_check(card.is_face_shown() and is_equal_approx(face.scale.x, 1.0), "after the flip the cat side shows")

	# Early taps are guarded; a tap after the guard closes with a flight to the top-right.
	var start_center: Vector2 = face.position + face.size * 0.5
	card.close()
	_check(card.is_closing() and card.is_open(), "close() starts the flight (still open while flying)")
	await create_timer(0.25).timeout
	var mid_center: Vector2 = face.position + face.size * 0.5
	_check(mid_center.x > start_center.x and mid_center.y < start_center.y and face.scale.x < 0.9,
		"card shrinks and flies toward the top-right corner")
	_check(closed_count[0] == 0, "closed not emitted before the flight ends")
	await create_timer(0.6).timeout
	_check(closed_count[0] == 1 and not card.is_open() and not card.visible, "closed emitted once after the flight")

	# Android back closes.
	card.open(1)
	card.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	_check(card.is_closing(), "Android back closes the card")
	await create_timer(0.8).timeout
	_check(closed_count[0] == 2 and not card.is_open(), "closed after Android back")

	# reduce_motion: no flip, no flight, plain fades.
	_sm.call("set_value", "settings.reduce_motion", true)
	if _palette != null:
		_palette.call("set_night_mode", PaletteScript.NightMode.ON)
	card.open(8)
	_check(card.is_face_shown(), "reduce_motion: cat side shown at once (no flip)")
	_check(card.cat_view.signature_room == 8, "card switches to the new room's cat")
	await create_timer(0.4).timeout
	var pos_before: Vector2 = face.position
	card.close()
	await create_timer(0.12).timeout
	_check(face.position.is_equal_approx(pos_before) and is_equal_approx(face.scale.x, 1.0),
		"reduce_motion: no flight while closing")
	await create_timer(0.4).timeout
	_check(closed_count[0] == 3 and not card.is_open(), "reduce_motion: closed after the fade")
	_sm.call("set_value", "settings.reduce_motion", false)
	if _palette != null:
		_palette.call("set_night_mode", PaletteScript.NightMode.OFF)

	# Outside the tree open/close finish immediately.
	var loose: SignatureCardScript = SignatureCardScript.new()
	var loose_closed: Array[int] = [0]
	loose.closed.connect(func() -> void: loose_closed[0] += 1)
	loose.open(2)
	loose.close()
	_check(loose_closed[0] == 1 and not loose.is_open(), "card outside the tree closes at once")
	loose.free()

	card.queue_free()
	await process_frame


# ---------------------------------------------------------------------------
# CatView draws every signature look
# ---------------------------------------------------------------------------

func _test_cat_view_draws() -> void:
	var host: Control = Control.new()
	host.name = "SigDrawHost"
	host.size = Vector2(240.0, 240.0)
	root.add_child(host)
	var draws: Array[int] = [0]
	var broken: Array[String] = []
	for room: int in range(24):
		for kind_name: String in DRAW_KINDS:
			var c: CatDataScript = CatDataScript.from_dict({"x": 1, "y": 1, "n": 12 if room % 2 == 0 else 3, "kind": kind_name})
			var cv: CatViewScript = CatViewScript.new()
			cv.setup(c)
			cv.signature_room = room
			cv.size = Vector2(120.0, 120.0)
			host.add_child(cv)
			cv.draw.connect(func() -> void: draws[0] += 1)
			for night_on: bool in [false, true]:
				if _palette != null:
					_palette.call("set_night_mode", PaletteScript.NightMode.ON if night_on else PaletteScript.NightMode.OFF)
				for st: int in [CatViewScript.State.WAITING, CatViewScript.State.RESTLESS, CatViewScript.State.SLEEPING]:
					_sm.call("set_value", "settings.reduce_motion", st == CatViewScript.State.SLEEPING)
					cv.set_state(st as CatViewScript.State)
					for px: float in [40.0, 120.0]:
						cv.size = Vector2(px, px)
						cv.queue_redraw()
						await process_frame
						# _draw clears its per-draw look at the very end: a script error mid-draw leaves it set.
						var left: Variant = cv.get("_draw_sig_look")
						if left is Dictionary and not (left as Dictionary).is_empty():
							broken.append("room %d %s state %d %dpx night %s" % [room, kind_name, st, int(px), str(night_on)])
			cv.queue_free()
	# Reactions and a head shake on a few accessory cats.
	_sm.call("set_value", "settings.reduce_motion", false)
	for room: int in [2, 3, 4, 5, 8]:
		var c2: CatDataScript = CatDataScript.from_dict({"x": 0, "y": 0, "n": 4})
		var cv2: CatViewScript = CatViewScript.new()
		cv2.setup(c2)
		cv2.signature_room = room
		cv2.size = Vector2(96.0, 96.0)
		host.add_child(cv2)
		cv2.look_up()
		await create_timer(0.2).timeout
		cv2.yawn()
		await create_timer(0.2).timeout
		cv2.shake_head()
		await create_timer(0.2).timeout
		cv2.play_sleep(0.0)
		await create_timer(0.3).timeout
		var left2: Variant = cv2.get("_draw_sig_look")
		if left2 is Dictionary and not (left2 as Dictionary).is_empty():
			broken.append("room %d reactions" % room)
		cv2.queue_free()
	if _palette != null:
		_palette.call("set_night_mode", PaletteScript.NightMode.OFF)
	_check(draws[0] >= 24 * DRAW_KINDS.size() * 12, "CatView drew every look (%d draws)" % draws[0])
	_check(broken.is_empty(), "every signature look draws without errors %s" % str(broken.slice(0, 4)))

	# The setter redraws and -1 goes back to the regular board cat.
	var c3: CatDataScript = CatDataScript.from_dict({"x": 0, "y": 0, "n": 2})
	var cv3: CatViewScript = CatViewScript.new()
	cv3.setup(c3)
	cv3.size = Vector2(100.0, 100.0)
	host.add_child(cv3)
	await process_frame
	var before: int = draws[0]
	cv3.draw.connect(func() -> void: draws[0] += 1)
	cv3.signature_room = 6
	await process_frame
	_check(draws[0] > before, "signature_room setter redraws")
	cv3.signature_room = -1
	await process_frame
	_check(cv3.signature_room == -1, "signature_room back to -1")
	host.queue_free()
	await process_frame


# ---------------------------------------------------------------------------
# GameScreen wiring
# ---------------------------------------------------------------------------

func _test_game_screen_wiring() -> void:
	_sm.call("set_value", "settings.reduce_motion", true)
	TranslationServer.set_locale("en")
	var screen: Variant = (load(GAME_SCREEN_PATH) as GDScript).new()
	screen.name = "TestGameScreen"
	screen.size = SCREEN_SIZE
	root.add_child(screen)
	await process_frame
	await process_frame
	_check(screen.signature_card != null, "GameScreen creates a SignatureCard")
	_check(screen.signature_card != null and screen.owner_card != null
		and screen.signature_card.get_index() > screen.complete_overlay.get_index(),
		"SignatureCard sits above the result card")
	for node_name: String in ["tutorial", "ghost_hand", "tutorial_caption"]:
		var n: Variant = screen.get(node_name)
		if n != null and is_instance_valid(n):
			(n as Node).queue_free()
			screen.set(node_name, null)
	screen.board_view.offset_top = 0.0
	screen.board_input.offset_top = 0.0
	if screen.board_state != null and screen.board_state.changed.is_connected(screen._on_board_changed):
		screen.board_state.changed.disconnect(screen._on_board_changed)

	# Guest marking on a generated board (level 57, room 2 = Kitchen, index 1).
	var kinds: Array[String] = ["normal", "box", "normal", "normal"]
	var lvl: LevelData = _make_level(kinds)
	screen.level = lvl
	screen._played_level = 57
	var state: BoardState = BoardState.new(lvl)
	screen.board_state = state
	screen.board_view.set_board(state)
	screen._mark_signature_guest()
	var guest: int = SignatureCatsScript.guest_cat_index(lvl, 57)
	var marked: Array[int] = []
	for i: int in range(lvl.cats.size()):
		var cv: CatView = screen.board_view.cat_view_at(lvl.cats[i].pos)
		if cv != null and cv.signature_room >= 0:
			marked.append(i)
	_check(guest >= 0 and marked == [guest], "exactly the guest cat is marked (%s vs %d)" % [str(marked), guest])
	var gcv: CatView = screen.board_view.cat_view_at(lvl.cats[guest].pos) if guest >= 0 else null
	_check(gcv != null and gcv.signature_room == Rooms.room_index(57), "guest wears the room's signature look")

	# A finale board has no guest.
	var fin: LevelData = _make_level(kinds, "finale")
	screen.level = fin
	screen._played_level = 50
	var fin_state: BoardState = BoardState.new(fin)
	screen.board_state = fin_state
	screen.board_view.set_board(fin_state)
	screen._mark_signature_guest()
	var any_marked: bool = false
	for c: CatData in fin.cats:
		var fcv: CatView = screen.board_view.cat_view_at(c.pos)
		if fcv != null and fcv.signature_room >= 0:
			any_marked = true
	_check(not any_marked, "no guest on the finale board")

	# Finale flow: owner card -> signature card -> result card.
	screen._show_complete_overlay()
	_check(screen.owner_card.is_open(), "finale: owner card first")
	_check(not screen.signature_card.is_open() and not screen.complete_overlay.visible, "nothing else yet")
	screen.owner_card.close()
	_check(screen.signature_card.is_open(), "finale: signature card after the owner card")
	_check(screen.signature_card.room_index == Rooms.room_index(50), "signature card shows the finale's room")
	_check(not screen.complete_overlay.visible, "result card waits for the signature card")
	screen.won = false
	_check(not screen._session_should_run(), "session clock does not run while the signature card is open")
	_check(screen._has_blocking_overlay(), "signature card counts as a blocking overlay")
	screen.won = true
	screen.signature_card.close()
	await create_timer(0.5).timeout
	_check(not screen.signature_card.is_open() and screen.complete_overlay.visible,
		"result card opens after the signature card closed")

	# A non-finale win goes straight to the result card.
	screen.complete_overlay.close()
	screen._owner_card_done = false
	screen._signature_card_done = false
	screen.level = lvl
	screen._played_level = 57
	screen._show_complete_overlay()
	_check(not screen.owner_card.is_open() and not screen.signature_card.is_open(), "no cards for a regular level")

	_sm.call("set_value", "settings.reduce_motion", false)
	screen.queue_free()
	await process_frame
	await process_frame


func _check(ok: bool, label: String) -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
		print("FAIL: %s" % label)
