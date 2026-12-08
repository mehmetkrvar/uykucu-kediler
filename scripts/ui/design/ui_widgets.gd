class_name UiWidgets
extends RefCounted

## Static UI widget builders and modal/toast helpers for the Stage 1 design system.
## Provides a consistent top bar, bottom-centered toast pill above the safe area,
## modal card + backdrop + peeking-cat styling, and spring modal entrance animation.

const SafeAreaContainerScript = preload("res://scripts/ui/safe_area_container.gd")

const BACK_ICON_SIZE: Vector2 = Vector2(46.0, 46.0)
## Kit notification dot (assets/art/ui/kit/notif_dot) size in logical px.
const NOTIF_DOT_SIZE: float = 26.0
const TOAST_SLIDE_OFFSET: float = 10.0
const MODAL_START_SCALE: Vector2 = Vector2(0.90, 0.90)
const _META_TOAST_LAYER: StringName = &"_ui_widgets_toast_layer"
const _META_MODAL_TWEEN: StringName = &"_ui_widgets_modal_tween"


## Builds a standard screen top bar: 96x96 round kit Back button with the pack back arrow (vector
## fallback), display title, and optional FishPill. Returns {"bar", "back", "title", "fish"}.
static func build_top_bar(title: String, with_fish: bool = true) -> Dictionary:
	var bar: HBoxContainer = HBoxContainer.new()
	bar.name = "TopBar"
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.alignment = BoxContainer.ALIGNMENT_CENTER
	bar.add_theme_constant_override("separation", UiTokens.SP_MD)

	var back: Button = Button.new()
	back.name = "BackButton"
	back.text = ""
	back.custom_minimum_size = Vector2(float(UiTokens.BTN_H), float(UiTokens.BTN_H))
	back.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	UiTheme.apply_button(back, UiTheme.Variant.CIRCLE, UiTokens.TYPE_H2)
	var back_label: String = TranslationServer.translate("BACK")
	if back_label.is_empty():
		back_label = "Back"
	AppSettings.set_accessible_label(back, back_label)

	var icon_center: CenterContainer = CenterContainer.new()
	icon_center.name = "BackIconCenter"
	icon_center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	icon_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	back.add_child(icon_center)

	var back_icon: UiIconView = UiIconView.new()
	back_icon.name = "BackIcon"
	back_icon.icon_id = &"back"
	back_icon.primary_key = "text"
	back_icon.secondary_key = "surface"
	back_icon.ink_key = "text"
	back_icon.custom_minimum_size = BACK_ICON_SIZE
	back_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon_center.add_child(back_icon)
	bar.add_child(back)

	var title_label: Label = Label.new()
	title_label.name = "TitleLabel"
	title_label.text = title
	title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title_label.clip_text = true
	title_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	title_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UiTheme.apply_label(title_label, UiTokens.TYPE_TITLE, &"display", "text")
	bar.add_child(title_label)

	var fish: FishPill = null
	if with_fish:
		fish = FishPill.new()
		fish.name = "FishPill"
		fish.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		bar.add_child(fish)
	else:
		var spacer: Control = Control.new()
		spacer.name = "TopBarRightSpacer"
		spacer.custom_minimum_size = Vector2(float(UiTokens.BTN_H), 0.0)
		spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar.add_child(spacer)

	return {
		"bar": bar,
		"back": back,
		"title": title_label,
		"fish": fish,
	}


## Adds (once) the kit notification dot to the top-right corner of `host` and returns it. The dot
## pulses gently while visible when motion is on; toggle it with `visible`. Code-drawn when the
## picture is missing.
static func add_notif_dot(host: Control) -> Control:
	if host == null:
		return null
	var existing: Node = host.get_node_or_null(^"NotifDot")
	if existing is Control:
		return existing as Control
	var dot: _NotifDot = _NotifDot.new()
	dot.name = "NotifDot"
	host.add_child(dot)
	return dot


## Shows a bottom-centered toast pill above the safe area with a +10 px slide and fade.
## Replaces any previous active UiWidgets toast on `host` and returns the visible PanelContainer.
static func show_toast(host: Control, text: String) -> PanelContainer:
	var toast: PanelContainer = PanelContainer.new()
	toast.name = "CozyToast"
	toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toast.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	toast.size_flags_vertical = Control.SIZE_SHRINK_END
	toast.visible = true
	UiTheme.apply_card(toast, &"toast")

	var label: Label = Label.new()
	label.name = "ToastLabel"
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UiTheme.apply_label(label, UiTokens.TYPE_BODY, &"bold", "text")
	toast.add_child(label)

	if host == null:
		return toast

	# Clear any previous toast layer hosted on this control.
	var stale: Array[Node] = []
	for child: Node in host.get_children():
		if child.has_meta(_META_TOAST_LAYER):
			stale.append(child)
	for old_layer: Node in stale:
		host.remove_child(old_layer)
		old_layer.queue_free()

	var layer: SafeAreaContainerScript = SafeAreaContainerScript.new()
	layer.name = "UiWidgetsToastLayer"
	layer.set_meta(_META_TOAST_LAYER, true)
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.z_index = 50
	host.add_child(layer)

	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.name = "ToastVBox"
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.alignment = BoxContainer.ALIGNMENT_END
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(vbox)

	vbox.add_child(toast)

	var bottom_pad: Control = Control.new()
	bottom_pad.name = "ToastBottomPad"
	bottom_pad.custom_minimum_size = Vector2(0.0, float(UiTokens.SP_MD))
	bottom_pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(bottom_pad)

	if toast.is_inside_tree():
		var tw: Tween = toast.create_tween()
		if UiTokens.motion_enabled():
			toast.modulate.a = 0.0
			layer.offset_top = TOAST_SLIDE_OFFSET
			layer.offset_bottom = TOAST_SLIDE_OFFSET
			tw.set_parallel(true)
			tw.tween_property(toast, "modulate:a", 1.0, UiTokens.DUR_TOAST_IN) \
				.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
			tw.tween_property(layer, "offset_top", 0.0, UiTokens.DUR_TOAST_IN) \
				.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
			tw.tween_property(layer, "offset_bottom", 0.0, UiTokens.DUR_TOAST_IN) \
				.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
			tw.set_parallel(false)
			tw.tween_interval(UiTokens.TOAST_HOLD)
			tw.tween_property(toast, "modulate:a", 0.0, UiTokens.DUR_TOAST_OUT) \
				.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
			tw.tween_callback(layer.queue_free)
		else:
			toast.modulate.a = 1.0
			tw.tween_interval(UiTokens.TOAST_HOLD)
			tw.tween_callback(layer.queue_free)

	return toast


## Styles a modal's backdrop and popup card and attaches exactly one ModalCatPeek to the card.
static func style_modal(backdrop: ColorRect, card: PanelContainer) -> void:
	if backdrop != null:
		backdrop.color = UiTokens.color("backdrop")
	if card != null:
		card.add_theme_stylebox_override(&"panel", UiTheme.card_box(&"popup"))
		var existing_peek: ModalCatPeek = null
		for child: Node in card.get_children():
			if child is ModalCatPeek:
				existing_peek = child as ModalCatPeek
				break
		if existing_peek != null:
			existing_peek.queue_redraw()
		else:
			var peek: ModalCatPeek = ModalCatPeek.new()
			peek.name = "ModalCatPeek"
			card.add_child(peek)


## Plays the cozy modal entrance animation (root alpha 0->1, card scale 0.90->1.0 TRANS_BACK).
## Snaps immediately when motion is disabled or the modal is outside the tree.
static func modal_open(root: Control, card: Control) -> void:
	if root == null:
		return
	cancel_modal_tween(root, card)
	if not root.is_inside_tree() or not UiTokens.motion_enabled():
		root.modulate.a = 1.0
		if card != null:
			card.scale = Vector2.ONE
		return

	root.modulate.a = 0.0
	if card != null:
		var pivot_size: Vector2 = card.size
		if pivot_size.x <= 0.0 or pivot_size.y <= 0.0:
			pivot_size = Vector2(maxf(card.custom_minimum_size.x, 300.0), maxf(card.custom_minimum_size.y, 260.0))
		card.pivot_offset = pivot_size * 0.5
		card.scale = MODAL_START_SCALE

	var tw: Tween = root.create_tween()
	tw.set_parallel(true)
	tw.tween_property(root, "modulate:a", 1.0, UiTokens.DUR_FADE) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	if card != null:
		tw.tween_property(card, "scale", Vector2.ONE, UiTokens.DUR_MODAL_IN) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	root.set_meta(_META_MODAL_TWEEN, tw)


## Cancels any active modal_open tween on `root` and restores alpha/scale cleanly.
static func cancel_modal_tween(root: Control, card: Control = null) -> void:
	if root != null and root.has_meta(_META_MODAL_TWEEN):
		var prev: Variant = root.get_meta(_META_MODAL_TWEEN)
		if prev is Tween and (prev as Tween).is_valid():
			(prev as Tween).kill()
		root.remove_meta(_META_MODAL_TWEEN)
	if root != null:
		root.modulate.a = 1.0
	if card != null:
		card.scale = Vector2.ONE


## Kit notification dot: the pack picture (or a coral disc with an ink ring), anchored to the
## host's top-right corner, with a slow breathing pulse (throttled tween, stops when hidden).
class _NotifDot:
	extends Control

	var _tex: Texture2D = null
	var _pulse: Tween = null

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(NOTIF_DOT_SIZE, NOTIF_DOT_SIZE)
		set_anchors_preset(Control.PRESET_TOP_RIGHT)
		offset_left = -NOTIF_DOT_SIZE * 0.85
		offset_right = NOTIF_DOT_SIZE * 0.15
		offset_top = -NOTIF_DOT_SIZE * 0.15
		offset_bottom = NOTIF_DOT_SIZE * 0.85
		pivot_offset = Vector2(NOTIF_DOT_SIZE, NOTIF_DOT_SIZE) * 0.5
		var raw: Texture2D = ArtAssets.kit("notif_dot")
		if raw != null:
			_tex = ArtAssets.sized_texture(raw, int(ceilf(NOTIF_DOT_SIZE * 1.5)))

	func _notification(what: int) -> void:
		if what == NOTIFICATION_VISIBILITY_CHANGED or what == NOTIFICATION_ENTER_TREE:
			_sync_pulse.call_deferred()
		elif what == NOTIFICATION_EXIT_TREE:
			_stop_pulse()

	func _draw() -> void:
		var rect: Rect2 = Rect2(Vector2.ZERO, size)
		if _tex != null:
			ArtAssets.draw_contain(self, _tex, rect)
			return
		var c: Vector2 = rect.get_center()
		var r: float = minf(size.x, size.y) * 0.5
		draw_circle(c, r, UiTokens.color("ink"))
		draw_circle(c, r - 2.5, UiTokens.color("notif"))

	func _sync_pulse() -> void:
		if not is_inside_tree():
			return
		if not is_visible_in_tree() or not UiTokens.motion_enabled():
			_stop_pulse()
			return
		if _pulse != null and _pulse.is_valid():
			return
		_pulse = create_tween().set_loops()
		_pulse.tween_property(self, "scale", Vector2(1.12, 1.12), 0.7) 			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		_pulse.tween_property(self, "scale", Vector2.ONE, 0.7) 			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

	func _stop_pulse() -> void:
		if _pulse != null and _pulse.is_valid():
			_pulse.kill()
		_pulse = null
		scale = Vector2.ONE
