extends SceneTree

## Headless unit tests for Stage 1 UI widgets:
## CozySwitch, FishPill, ModalCatPeek, UiWidgets, and restyled modal popups.
## Run: godot --headless --path . --script res://tests/test_ui_widgets.gd

const VIEWPORT_SIZE: Vector2 = Vector2(720.0, 1280.0)

var _passed: int = 0
var _failed: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await _test_cozy_switch()
	await _test_fish_pill()
	await _test_modal_cat_peek_and_style_modal()
	await _test_build_top_bar()
	await _test_show_toast()
	await _test_restyled_popups()

	print("UI widgets tests finished: %d passed, %d failed" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _test_cozy_switch() -> void:
	var sw: CozySwitch = CozySwitch.new()
	sw.text = "On"
	root.add_child(sw)
	sw.size = Vector2(220.0, 64.0)
	await process_frame

	var sw_obj: Object = sw
	_check(sw_obj is Button, "CozySwitch extends Button")
	_check(not sw.switch_on, "CozySwitch defaults to switch_on == false")
	_check(sw.text == "On", "CozySwitch keeps initial text")
	_check(sw.alignment == HORIZONTAL_ALIGNMENT_LEFT, "CozySwitch left-aligns text")

	var normal_sb: StyleBox = sw.get_theme_stylebox(&"normal")
	_check(
		normal_sb != null and normal_sb.content_margin_right >= CozySwitch.RIGHT_TEXT_MARGIN - 0.5,
		"CozySwitch reserves right content margin for the switch track"
	)

	sw.switch_on = true
	await process_frame
	_check(sw.switch_on, "CozySwitch switch_on toggles to true")
	_check(sw.text == "On", "CozySwitch keeps text when toggled on")

	sw.text = "Off"
	sw.switch_on = false
	await process_frame
	_check(not sw.switch_on, "CozySwitch switch_on toggles back to false")
	_check(sw.text == "Off", "CozySwitch keeps text when toggled off")

	_toggle_night_mode_smoke()
	await process_frame

	root.remove_child(sw)
	sw.free()


func _test_fish_pill() -> void:
	var pill: FishPill = FishPill.new()
	root.add_child(pill)
	await process_frame

	var pill_obj: Object = pill
	_check(pill_obj is PanelContainer, "FishPill extends PanelContainer")
	_check(pill.fish_icon != null, "FishPill creates fish_icon")
	_check(pill.amount_label != null, "FishPill creates amount_label")

	pill.set_amount(250, false)
	_check(pill.amount == 250, "FishPill.set_amount updates amount property")
	_check(
		pill.amount_label != null and pill.amount_label.text == "250",
		"FishPill.set_amount(250, false) updates label immediately (got '%s')" % (pill.amount_label.text if pill.amount_label != null else "")
	)

	pill.set_amount(1240, false)
	_check(
		pill.amount_label != null and pill.amount_label.text == LocaleUtil.format_number(1240),
		"FishPill formats thousands using LocaleUtil (%s)" % (pill.amount_label.text if pill.amount_label != null else "")
	)

	pill.set_amount(-15, false)
	_check(
		pill.amount == 0 and pill.amount_label != null and pill.amount_label.text == "0",
		"FishPill clamps negative amounts to 0"
	)

	pill.set_amount(75, true)
	await create_timer(FishPill.COUNT_TWEEN_DURATION + 0.08).timeout
	_check(
		pill.amount == 75 and pill.amount_label != null and pill.amount_label.text == "75",
		"FishPill animated set_amount reaches target label (got '%s')" % (pill.amount_label.text if pill.amount_label != null else "")
	)

	var gs: Node = root.get_node_or_null(^"GameState")
	if gs != null and gs.has_signal("fish_changed"):
		_check(
			gs.is_connected("fish_changed", Callable(pill, "_on_fish_changed")),
			"FishPill connects GameState.fish_changed when GameState exists"
		)

	root.remove_child(pill)
	pill.free()


func _test_modal_cat_peek_and_style_modal() -> void:
	var modal_root: Control = Control.new()
	modal_root.size = VIEWPORT_SIZE
	root.add_child(modal_root)

	var backdrop: ColorRect = ColorRect.new()
	backdrop.size = VIEWPORT_SIZE
	modal_root.add_child(backdrop)

	var card: PanelContainer = PanelContainer.new()
	card.custom_minimum_size = Vector2(520.0, 280.0)
	card.position = Vector2(100.0, 420.0)
	modal_root.add_child(card)
	await process_frame

	UiWidgets.style_modal(backdrop, card)
	_check(backdrop.color == UiTokens.color("backdrop"), "style_modal applies backdrop token color")
	_check(card.has_theme_stylebox_override(&"panel"), "style_modal applies popup panel stylebox")
	_check(_count_cat_peeks(card) == 1, "style_modal adds 1 ModalCatPeek on first call")

	UiWidgets.style_modal(backdrop, card)
	_check(_count_cat_peeks(card) == 1, "style_modal adds exactly 1 ModalCatPeek even when called twice")

	var peek: ModalCatPeek = _find_cat_peek(card)
	_check(peek != null and peek.mouse_filter == Control.MOUSE_FILTER_IGNORE, "ModalCatPeek uses MOUSE_FILTER_IGNORE")

	UiWidgets.modal_open(modal_root, card)
	await process_frame
	_check(modal_root.is_inside_tree(), "modal_open runs cleanly inside tree")
	UiWidgets.cancel_modal_tween(modal_root, card)
	_check(is_equal_approx(modal_root.modulate.a, 1.0) and card.scale.is_equal_approx(Vector2.ONE),
		"cancel_modal_tween restores alpha and card scale")

	_toggle_night_mode_smoke()
	await process_frame

	root.remove_child(modal_root)
	modal_root.free()


func _test_build_top_bar() -> void:
	var res_with_fish: Dictionary = UiWidgets.build_top_bar("Daily Puzzle", true)
	_check(
		res_with_fish.has("bar") and res_with_fish.has("back") and res_with_fish.has("title") and res_with_fish.has("fish"),
		"build_top_bar(with_fish=true) returns all 4 keys"
	)
	var bar: HBoxContainer = res_with_fish.get("bar") as HBoxContainer
	var back: Button = res_with_fish.get("back") as Button
	var title: Label = res_with_fish.get("title") as Label
	var fish: FishPill = res_with_fish.get("fish") as FishPill
	_check(bar != null, "build_top_bar 'bar' is HBoxContainer")
	_check(back != null and back.custom_minimum_size.x >= 96.0 and back.custom_minimum_size.y >= 96.0,
		"build_top_bar 'back' is >= 96x96 Button")
	_check(title != null and title.text == "Daily Puzzle", "build_top_bar 'title' displays title text")
	_check(fish != null, "build_top_bar 'fish' is FishPill when with_fish is true")

	_check(int(back.get_meta(&"ui_variant", -1)) == UiTheme.Variant.CIRCLE, "build_top_bar 'back' is a round kit button")

	root.add_child(bar)
	bar.size = Vector2(672.0, 96.0)
	await process_frame
	var dot: Control = UiWidgets.add_notif_dot(back)
	_check(dot != null and dot.mouse_filter == Control.MOUSE_FILTER_IGNORE, "add_notif_dot adds a pointer-transparent dot")
	_check(UiWidgets.add_notif_dot(back) == dot, "add_notif_dot is idempotent")
	await process_frame
	dot.visible = false
	await process_frame
	root.remove_child(bar)
	bar.free()

	var res_no_fish: Dictionary = UiWidgets.build_top_bar("Settings", false)
	_check(
		res_no_fish.has("bar") and res_no_fish.has("back") and res_no_fish.has("title") and res_no_fish.has("fish"),
		"build_top_bar(with_fish=false) still returns all 4 keys"
	)
	_check(res_no_fish.get("fish") == null, "build_top_bar 'fish' is null when with_fish is false")
	var bar2: HBoxContainer = res_no_fish.get("bar") as HBoxContainer
	if bar2 != null:
		bar2.free()


func _test_show_toast() -> void:
	var host: Control = Control.new()
	host.size = VIEWPORT_SIZE
	root.add_child(host)
	await process_frame

	var toast: PanelContainer = UiWidgets.show_toast(host, "Copied!")
	var toast_obj: Object = toast
	_check(toast != null and toast_obj is PanelContainer, "show_toast returns a PanelContainer")
	_check(toast != null and toast.visible, "show_toast returns a visible panel")
	_check(toast != null and toast.mouse_filter == Control.MOUSE_FILTER_IGNORE, "show_toast panel ignores mouse input")
	var toast_lbl: Label = toast.find_child("ToastLabel", true, false) as Label if toast != null else null
	_check(toast_lbl != null and toast_lbl.text == "Copied!", "show_toast sets toast label text")

	await process_frame
	var toast2: PanelContainer = UiWidgets.show_toast(host, "Saved!")
	_check(toast2 != null and toast2.visible, "second show_toast replaces previous and returns visible panel")

	root.remove_child(host)
	host.free()


func _test_restyled_popups() -> void:
	var confirm: ConfirmPopup = ConfirmPopup.new()
	root.add_child(confirm)
	confirm.size = VIEWPORT_SIZE
	await process_frame
	confirm.open("RESTART_CONFIRM", "YES", "NO")
	await process_frame
	_check(_count_cat_peeks(confirm.card) == 1, "ConfirmPopup attaches exactly one ModalCatPeek")
	_check(confirm.visible and confirm.yes_button.size.y >= 96.0 and confirm.no_button.size.y >= 96.0,
		"ConfirmPopup buttons stay >= 96 px after restyle")
	confirm.close()
	_check(not confirm.visible, "ConfirmPopup.close() hides synchronously")
	root.remove_child(confirm)
	confirm.free()

	var hints_popup: OutOfHintsPopup = OutOfHintsPopup.new()
	root.add_child(hints_popup)
	hints_popup.size = VIEWPORT_SIZE
	await process_frame
	hints_popup.open(60)
	await process_frame
	_check(_count_cat_peeks(hints_popup.card) == 1, "OutOfHintsPopup attaches exactly one ModalCatPeek")
	_check(hints_popup.fish_pill != null, "OutOfHintsPopup shows a FishPill")
	_check(hints_popup.is_open() and hints_popup.watch_button.disabled, "OutOfHintsPopup opens with disabled watch button")
	hints_popup.close()
	_check(not hints_popup.is_open() and not hints_popup.visible, "OutOfHintsPopup.close() hides synchronously")
	root.remove_child(hints_popup)
	hints_popup.free()


func _count_cat_peeks(card: Node) -> int:
	if card == null:
		return 0
	var count: int = 0
	for child: Node in card.get_children():
		if child is ModalCatPeek:
			count += 1
	return count


func _find_cat_peek(card: Node) -> ModalCatPeek:
	if card == null:
		return null
	for child: Node in card.get_children():
		if child is ModalCatPeek:
			return child as ModalCatPeek
	return null


func _toggle_night_mode_smoke() -> void:
	var pal: Node = root.get_node_or_null(^"Palette")
	if pal == null or not pal.has_method("set_night_mode"):
		return
	var orig: Variant = pal.get("night_mode")
	pal.call("set_night_mode", 1)
	pal.call("set_night_mode", 2)
	if orig is int:
		pal.call("set_night_mode", int(orig))


func _check(condition: bool, label: String) -> void:
	if condition:
		_passed += 1
		print("PASS: %s" % label)
	else:
		_failed += 1
		print("FAIL: %s" % label)
