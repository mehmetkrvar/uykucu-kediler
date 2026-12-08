extends SceneTree

## Tests for CatSpriteView (painted, recoloured board cats), its use inside CatView and the painted
## PamukView poses. Uses a SaveManager on a temporary save_path (never touches user://save.json).
## Run: godot --headless --path . --script res://tests/test_cat_sprite.gd

const CatSpriteScript = preload("res://scripts/board/cat_sprite.gd")
const CatViewScript = preload("res://scripts/board/cat_view.gd")
const PamukViewScript = preload("res://scripts/board/pamuk_view.gd")
const CatDataScript = preload("res://scripts/core/cat_data.gd")
const CatCatalogScript = preload("res://scripts/core/cat_catalog.gd")
const SignatureCatsScript = preload("res://scripts/core/signature_cats.gd")
const SaveManagerScript = preload("res://scripts/autoload/save_manager.gd")

const TEST_SAVE_PATH: String = "user://test_cat_sprite_save.json"

var _passed: int = 0
var _failed: int = 0
var _host: Control = null
var _sm: Node = null


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_delete_test_files()
	_install_test_save_manager()
	_host = Control.new()
	_host.name = "CatSpriteTestHost"
	_host.size = Vector2(720.0, 1280.0)
	root.add_child(_host)
	for i: int in range(3):
		await process_frame

	_set_reduce_motion(false)
	await _test_states_and_kinds_draw()
	_test_coats()
	_test_coat_for_look()
	_test_shader_material()
	await _test_cross_fade()
	await _test_hop_shake_breath()
	await _test_reduced_motion()
	await _test_cat_view_mapping()
	await _test_cat_view_coats()
	await _test_pamuk_poses()
	_finish()


# --- CatSpriteView --------------------------------------------------------------------------------

func _new_sprite(sz: Vector2 = Vector2(60.0, 60.0)) -> CatSpriteScript:
	var v: CatSpriteScript = CatSpriteScript.new()
	v.size = sz
	_host.add_child(v)
	return v


func _test_states_and_kinds_draw() -> void:
	var expected: Dictionary = {
		&"": "",
		&"mystery": "mystery_",
		&"box": "box_",
		&"long": "long_h",
	}
	var all_ok: bool = true
	var views: Array[CatSpriteScript] = []
	for k: StringName in [&"", &"mystery", &"box", &"long"]:
		for st: StringName in CatSpriteScript.STATES:
			var v: CatSpriteScript = _new_sprite()
			v.kind = k
			v.state = st
			views.append(v)
			var pic: String = v.picture_name()
			var want: String = String(st) if k == &"" else str(expected[k])
			if k == &"mystery" or k == &"box":
				want += "sleep" if st == &"sleeping" else "awake"
			if not v.has_picture() or pic != want:
				all_ok = false
				print("  picture mismatch kind=%s state=%s got=%s want=%s" % [k, st, pic, want])
	_check(all_ok, "Every state x kind loads the expected picture")
	var lv: CatSpriteScript = _new_sprite()
	lv.kind = &"long"
	lv.long_vertical = true
	_check(lv.has_picture() and lv.picture_name() == "long_v", "Long vertical uses long_v")
	views.append(lv)
	for v: CatSpriteScript in views:
		v.queue_redraw()
	await process_frame
	await process_frame
	var r: Rect2 = views[0].picture_rect()
	_check(
		r.size.x > 0.0 and r.size.y > 0.0 and is_equal_approx(r.end.y, 60.0) and r.size.x <= 60.01 and r.size.y <= 60.01,
		"Picture keeps its aspect, bottom-aligned inside the rect"
	)
	_check(is_equal_approx(r.get_center().x, 30.0), "Picture is horizontally centred")
	var bad: CatSpriteScript = _new_sprite()
	bad.state = &"no_such_state"
	_check(bad.state == &"waiting" and bad.has_picture(), "Unknown state falls back to waiting")
	for v: CatSpriteScript in views:
		v.queue_free()
	bad.queue_free()
	await process_frame


func _test_coats() -> void:
	_check(CatSpriteScript.coat_count() == 12, "12 board coats")
	var furs: Array[Color] = []
	var names: Array[StringName] = []
	var keys_ok: bool = true
	for i: int in range(12):
		var c: Dictionary = CatSpriteScript.coat_for_index(i)
		for key: String in ["fur", "stripe", "belly", "eye", "stripe_strength"]:
			if not c.has(key):
				keys_ok = false
		furs.append(c["fur"] as Color)
		names.append(c.get("name", &"") as StringName)
	_check(keys_ok, "Every coat has fur, stripe, belly, eye, stripe_strength")
	var min_dist: float = 99.0
	for i: int in range(12):
		for j: int in range(i + 1, 12):
			var a: Color = furs[i]
			var b: Color = furs[j]
			var d: float = Vector3(a.r - b.r, a.g - b.g, a.b - b.b).length()
			var cs_a: Color = CatSpriteScript.coat_for_index(i)["stripe"] as Color
			var cs_b: Color = CatSpriteScript.coat_for_index(j)["stripe"] as Color
			d += Vector3(cs_a.r - cs_b.r, cs_a.g - cs_b.g, cs_a.b - cs_b.b).length() * 0.5
			d += absf(float(CatSpriteScript.coat_for_index(i)["stripe_strength"]) - float(CatSpriteScript.coat_for_index(j)["stripe_strength"])) * 0.3
			min_dist = minf(min_dist, d)
	_check(min_dist > 0.12, "The 12 coats are clearly different (min distance %.3f)" % min_dist)
	var unique: Dictionary = {}
	for n: StringName in names:
		unique[n] = true
	_check(unique.size() == 12, "12 distinct coat names")
	_check(CatSpriteScript.coat_for_index(12)["fur"] == CatSpriteScript.coat_for_index(0)["fur"], "coat_for_index wraps at 12")
	_check(CatSpriteScript.coat_for_index(-1)["fur"] == CatSpriteScript.coat_for_index(11)["fur"], "coat_for_index wraps negative")
	var black: Dictionary = CatSpriteScript.coat_for_index(4)
	_check((black["fur"] as Color).get_luminance() < 0.25 and (black["belly"] as Color).get_luminance() > 0.9, "Black tuxedo has a white belly")
	var white: Dictionary = CatSpriteScript.coat_for_index(5)
	_check((white["fur"] as Color).get_luminance() > 0.9, "Snow white coat is white")
	_check(bool(CatSpriteScript.golden_coat().get("golden", false)), "Golden coat is marked golden")


func _test_coat_for_look() -> void:
	var ok: bool = true
	var fur_ok: bool = true
	var golden_ok: bool = true
	for id: String in CatCatalogScript.ids():
		var look: Dictionary = CatCatalogScript.look(id)
		var c: Dictionary = CatSpriteScript.coat_for_look(look)
		for key: String in ["fur", "stripe", "belly", "eye", "stripe_strength"]:
			if not c.has(key):
				ok = false
		if not bool(c.get("golden", false)) and not (c["fur"] as Color).is_equal_approx(look["fur"] as Color):
			fur_ok = false
			print("  fur mismatch for ", id)
		var gc: Dictionary = CatSpriteScript.coat_for_look(CatCatalogScript.look(id, true))
		if not bool(gc.get("golden", false)):
			golden_ok = false
	_check(ok, "coat_for_look returns a full coat for every CatCatalog id (%d ids)" % CatCatalogScript.ids().size())
	_check(fur_ok, "coat_for_look keeps the catalog fur colour")
	_check(golden_ok, "Golden catalog looks map to the golden coat")
	var sig: Dictionary = CatSpriteScript.coat_for_look(SignatureCatsScript.look(1))
	_check(float(sig["stripe_strength"]) >= 0.9, "Tabby pattern gives full stripes")
	_check(not CatSpriteScript.coat_for_look({}).is_empty(), "Empty look falls back to a board coat")


func _test_shader_material() -> void:
	var v: CatSpriteScript = CatSpriteScript.new()
	var mat: ShaderMaterial = v.material as ShaderMaterial
	_check(mat != null and mat.shader != null and mat.shader.resource_path == "res://shaders/cat_recolor.gdshader", "Sprite owns the recolour ShaderMaterial")
	v.coat = CatSpriteScript.coat_for_index(4)
	var fur: Color = CatSpriteScript.coat_for_index(4)["fur"] as Color
	var u: Variant = mat.get_shader_parameter("fur_color") if mat != null else null
	_check(u is Vector3 and (u as Vector3).is_equal_approx(Vector3(fur.r, fur.g, fur.b)), "Coat setter updates the fur uniform")
	v.silhouette = true
	_check(mat != null and is_equal_approx(float(mat.get_shader_parameter("silhouette")), 1.0), "Silhouette sets the shader uniform")
	v.free()


func _test_cross_fade() -> void:
	var v: CatSpriteScript = _new_sprite()
	await process_frame
	v.state = &"sleeping"
	_check(v.is_fading() and v.picture_name() == "sleeping", "State change cross-fades to the new picture")
	await _wait(0.35)
	_check(not v.is_fading(), "Cross-fade finishes within 0.35 s")
	v.kind = &"box"
	_check(not v.is_fading() and v.picture_name() == "box_sleep", "Kind change swaps the picture instantly")
	v.queue_free()
	await process_frame


func _test_hop_shake_breath() -> void:
	var v: CatSpriteScript = _new_sprite()
	await process_frame
	v.hop()
	_check(v.is_hopping(), "hop() starts the hop tween")
	v.shake()
	_check(v.is_shaking(), "shake() starts the shake tween")
	await _wait(0.12)
	var mid: Transform2D = v.picture_transform()
	_check(not mid.is_equal_approx(Transform2D.IDENTITY), "Hop / shake move the picture")
	await _wait(0.5)
	_check(not v.is_hopping() and not v.is_shaking(), "Hop and shake finish")
	var t0: Transform2D = v.picture_transform()
	await _wait(0.4)
	var t1: Transform2D = v.picture_transform()
	_check(not t0.is_equal_approx(t1), "Breathing changes the picture scale over time")
	var sx: float = t1.get_scale().y
	_check(sx > 0.97 and sx < 1.03, "Breathing stays gentle (scale %.3f)" % sx)
	v.breathing = false
	await process_frame
	_check(v.picture_transform().is_equal_approx(Transform2D.IDENTITY), "breathing = false settles the picture")
	v.queue_free()
	await process_frame


func _test_reduced_motion() -> void:
	_set_reduce_motion(true)
	var v: CatSpriteScript = _new_sprite()
	await process_frame
	v.refresh_motion()
	v.state = &"uneasy"
	_check(not v.is_fading() and v.picture_name() == "uneasy", "Reduce motion: instant picture swap")
	v.hop()
	v.shake()
	_check(not v.is_hopping() and not v.is_shaking(), "Reduce motion: no hop / shake")
	await _wait(0.2)
	_check(v.picture_transform().is_equal_approx(Transform2D.IDENTITY), "Reduce motion: settled frame (no breathing)")
	v.queue_free()
	_set_reduce_motion(false)
	await process_frame


# --- CatView ---------------------------------------------------------------------------------------

func _make_cat(kind: CatDataScript.Kind, pos: Vector2i, number: int = 4) -> CatDataScript:
	var c: CatDataScript = CatDataScript.new()
	c.kind = kind
	c.pos = pos
	c.number = number
	return c


func _new_cat_view(c: CatDataScript, sz: float = 80.0) -> CatViewScript:
	var cv: CatViewScript = CatViewScript.new()
	cv.size = Vector2(sz, sz)
	_host.add_child(cv)
	cv.setup(c)
	return cv


func _test_cat_view_mapping() -> void:
	var cv: CatViewScript = _new_cat_view(_make_cat(CatDataScript.Kind.NORMAL, Vector2i(1, 1)))
	await process_frame
	var sp: CatSpriteScript = cv.sprite_view()
	_check(cv.uses_sprite() and sp != null and sp.visible, "CatView draws its body with a CatSpriteView")
	_check(sp.show_behind_parent, "Sprite draws behind the CatView's badges and marks")
	_check(sp.state == &"waiting", "WAITING -> waiting")
	cv.look_up()
	_check(sp.state == &"looking", "look_up (finger near) -> looking")
	cv._clear_reaction()
	_check(sp.state == &"waiting", "Reaction end -> waiting")
	cv.set_state(CatViewScript.State.RESTLESS)
	_check(sp.state == &"uneasy", "RESTLESS (two cats under one blanket) -> uneasy")
	cv.set_state(CatViewScript.State.WAITING)
	cv.badge_warn = true
	_check(sp.state == &"wrong_shape", "badge_warn -> wrong_shape")
	cv.badge_warn = false
	cv.badge_text = "3/4"
	_check(sp.state == &"uncertain", "Wrong area badge -> uncertain")
	cv.shake_head()
	await _wait(0.12)
	_check(cv.is_shaking_head() and absf(sp.pose_rotation) > 0.001, "shake_head tilts the painted body")
	cv.badge_warn = false
	cv.badge_text = ""
	cv.set_state(CatViewScript.State.SLEEPING)
	_check(sp.state == &"sleeping", "SLEEPING -> sleeping")
	cv.queue_free()

	var kinds: Dictionary = {
		CatDataScript.Kind.MYSTERY: ["mystery_awake", "mystery_sleep"],
		CatDataScript.Kind.BOX: ["box_awake", "box_sleep"],
		CatDataScript.Kind.LONG: ["long_h", "long_h"],
	}
	for k: int in kinds.keys():
		var kv: CatViewScript = _new_cat_view(_make_cat(k as CatDataScript.Kind, Vector2i(2, 2)))
		var pics: Array = kinds[k] as Array
		_check(kv.sprite_view().picture_name() == str(pics[0]), "Kind %d awake picture %s" % [k, pics[0]])
		kv.set_state(CatViewScript.State.SLEEPING)
		_check(kv.sprite_view().picture_name() == str(pics[1]), "Kind %d sleeping picture %s" % [k, pics[1]])
		kv.queue_free()

	var normal: CatViewScript = _new_cat_view(_make_cat(CatDataScript.Kind.NORMAL, Vector2i(0, 0)))
	var kitten: CatViewScript = _new_cat_view(_make_cat(CatDataScript.Kind.KITTEN, Vector2i(0, 1)))
	_check(kitten.sprite_view().size.y < normal.sprite_view().size.y, "Kitten draws smaller")
	var all_kinds_ok: bool = true
	var views: Array[CatViewScript] = [normal, kitten]
	for k: int in range(CatDataScript.Kind.size()):
		var any: CatViewScript = _new_cat_view(_make_cat(k as CatDataScript.Kind, Vector2i(k, 3)))
		any.pair_color = CatViewScript.pair_color_for(1)
		any.mirror_side = -1
		if not any.uses_sprite():
			all_kinds_ok = false
		views.append(any)
	_check(all_kinds_ok, "Every cat kind uses the painted body")
	var golden: CatViewScript = _new_cat_view(_make_cat(CatDataScript.Kind.NORMAL, Vector2i(5, 5)))
	golden.golden_aura = true
	golden.custom_look = CatCatalogScript.look(CatCatalogScript.ids()[0], true)
	_check(bool(golden.sprite_view().coat.get("golden", false)), "Golden guest gets the golden coat")
	var sil: CatViewScript = _new_cat_view(_make_cat(CatDataScript.Kind.NORMAL, Vector2i(6, 5)))
	sil.custom_look = CatCatalogScript.look(CatCatalogScript.ids()[1])
	sil.silhouette = true
	_check(sil.sprite_view().silhouette, "Locked portrait silhouette reaches the sprite")
	views.append(golden)
	views.append(sil)
	for i: int in range(4):
		await process_frame
	for v: CatViewScript in views:
		v.queue_free()
	await process_frame


func _test_cat_view_coats() -> void:
	var centre: CatViewScript = _new_cat_view(_make_cat(CatDataScript.Kind.NORMAL, Vector2i(4, 4)))
	var centre_name: StringName = centre.sprite_view().coat.get("name", &"") as StringName
	var differ: bool = true
	var views: Array[CatViewScript] = [centre]
	for dy: int in [-1, 0, 1]:
		for dx: int in [-1, 0, 1]:
			if dx == 0 and dy == 0:
				continue
			var n: CatViewScript = _new_cat_view(_make_cat(CatDataScript.Kind.NORMAL, Vector2i(4 + dx, 4 + dy)))
			if (n.sprite_view().coat.get("name", &"") as StringName) == centre_name:
				differ = false
			views.append(n)
	_check(differ, "Neighbouring cats never share a coat")
	var look: Dictionary = CatCatalogScript.look(CatCatalogScript.ids()[4])
	var lv: CatViewScript = _new_cat_view(_make_cat(CatDataScript.Kind.NORMAL, Vector2i(0, 0)))
	lv.custom_look = look
	_check((lv.sprite_view().coat["fur"] as Color).is_equal_approx(look["fur"] as Color), "Catalog look cats use coat_for_look")
	views.append(lv)
	var t1: CatDataScript = _make_cat(CatDataScript.Kind.TWIN, Vector2i(0, 0))
	t1.group = 2
	var t2: CatDataScript = _make_cat(CatDataScript.Kind.TWIN, Vector2i(5, 0))
	t2.group = 2
	var tv1: CatViewScript = _new_cat_view(t1)
	var tv2: CatViewScript = _new_cat_view(t2)
	_check(tv1.sprite_view().coat["fur"] == tv2.sprite_view().coat["fur"], "Twins share their group's coat")
	views.append(tv1)
	views.append(tv2)
	await process_frame
	for v: CatViewScript in views:
		v.queue_free()
	await process_frame


# --- PamukView -------------------------------------------------------------------------------------

func _test_pamuk_poses() -> void:
	var p: PamukViewScript = PamukViewScript.new()
	_host.add_child(p)
	await process_frame
	_check(ArtAssets.pamuk("idle") != null and ArtAssets.pamuk("walk") != null, "Pamuk pictures load")
	p.walk_to(Vector2(200.0, 400.0), Vector2(300.0, 400.0))
	await process_frame
	_check(p.pose_name() == "walk", "Walking Pamuk uses the walk picture")
	await _wait_until(func() -> bool: return not p.is_walking(), 2000)
	await process_frame
	_check(p.pose_name() == "idle", "Arrived Pamuk is idle")
	p.say("Hello")
	await process_frame
	_check(p.pose_name() == "talk", "Talking Pamuk uses the talk picture")
	p.say("")
	p.sad = true
	await process_frame
	_check(p.pose_name() == "sad", "sad = true shows the sad picture")
	p.sad = false
	p.yawn_at(Vector2(200.0, 400.0), Vector2(100.0, 400.0))
	await _wait(0.1)
	_check(p.pose_name() == "yawn", "Yawning Pamuk uses the yawn picture")
	_check(p.material == null, "Pamuk is never recoloured")
	p.hide_pamuk()
	p.queue_free()
	await process_frame


# --- Helpers ---------------------------------------------------------------------------------------

func _install_test_save_manager() -> void:
	_remove_existing_node("GameState")
	_remove_existing_node("SaveManager")
	var sm: Node = SaveManagerScript.new() as Node
	sm.name = "SaveManager"
	sm.set("save_path", TEST_SAVE_PATH)
	root.add_child(sm)
	_sm = sm
	_check(str(_sm.get("save_path")) == TEST_SAVE_PATH, "Temp SaveManager uses isolated save_path")


func _set_reduce_motion(on: bool) -> void:
	if _sm != null:
		_sm.call("set_value", "settings.reduce_motion", on)


func _wait(sec: float) -> void:
	await create_timer(sec).timeout


func _wait_until(cond: Callable, timeout_ms: int) -> void:
	var t0: int = Time.get_ticks_msec()
	while not bool(cond.call()) and Time.get_ticks_msec() - t0 < timeout_ms:
		await process_frame


func _remove_existing_node(node_name: String) -> void:
	var existing: Node = root.get_node_or_null(node_name)
	if existing != null:
		root.remove_child(existing)
		existing.free()


func _delete_test_files() -> void:
	for suffix: String in ["", ".tmp", ".bak"]:
		if FileAccess.file_exists(TEST_SAVE_PATH + suffix):
			DirAccess.remove_absolute(TEST_SAVE_PATH + suffix)


func _check(condition: bool, label: String) -> void:
	if condition:
		_passed += 1
		print("PASS: %s" % label)
	else:
		_failed += 1
		print("FAIL: %s" % label)


func _finish() -> void:
	if is_instance_valid(_host):
		_host.queue_free()
	if _sm != null and is_instance_valid(_sm):
		_sm.set("_dirty", false)
		root.remove_child(_sm)
		_sm.free()
	_delete_test_files()
	_check(not FileAccess.file_exists(TEST_SAVE_PATH), "Cleanup temp test save file")
	print("Cat sprite tests finished: %d passed, %d failed" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)
