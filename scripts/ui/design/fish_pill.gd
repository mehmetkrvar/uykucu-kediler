class_name FishPill
extends PanelContainer

## Cozy kit pill fish counter: the art pack fish picture (FishIcon, vector fallback) beside a formatted
## amount label. Automatically connects to GameState.fish_changed when GameState is present,
## smoothly counts up/down over ~0.4 s and gives the fish a little hop when motion is enabled.

const FishIconScript = preload("res://scripts/ui/fish_icon.gd")

const ICON_SIZE: Vector2 = Vector2(38.0, 32.0)
const COUNT_TWEEN_DURATION: float = 0.4
const FISH_HOP_SCALE: float = 1.18

var fish_icon: FishIconScript = null
var amount_label: Label = null
var amount: int = 0

var _ui_built: bool = false
var _displayed_amount: int = 0
var _amount_initialized: bool = false
var _count_tween: Tween = null
var _hop_tween: Tween = null


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ensure_ui()


func _ready() -> void:
	_ensure_ui()
	apply_theme()
	_connect_signals()
	if not _amount_initialized:
		var gs: Node = _autoload(^"GameState")
		if gs != null:
			var raw: Variant = gs.get("fish")
			if raw is int or raw is float:
				set_amount(int(raw), false)
			else:
				set_amount(0, false)
		else:
			set_amount(0, false)
	_refresh_accessibility()


func _exit_tree() -> void:
	_kill_tween()
	_disconnect_signals()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and _ui_built:
		_render_amount(_displayed_amount)
		_refresh_accessibility()


## Updates the displayed fish count. Tweens smoothly over ~0.4 s when `animate` is true,
## the node is in the scene tree, and motion is enabled.
func set_amount(value: int, animate: bool = true) -> void:
	_ensure_ui()
	var target: int = maxi(0, value)
	var start_val: int = _displayed_amount
	var had_initial: bool = _amount_initialized
	amount = target
	_amount_initialized = true
	_kill_tween()

	if animate and had_initial and is_inside_tree() and UiTokens.motion_enabled() and start_val != target:
		_count_tween = create_tween()
		_count_tween.tween_method(_on_tween_amount, float(start_val), float(target), COUNT_TWEEN_DURATION) \
			.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_count_tween.tween_callback(_on_tween_finished.bind(target))
		_hop_fish()
	else:
		_displayed_amount = target
		_render_amount(target)
	_refresh_accessibility()


## Re-applies the pill card and label styling from UiTheme.
func apply_theme() -> void:
	_ensure_ui()
	UiTheme.apply_card(self, &"pill")
	if amount_label != null:
		UiTheme.apply_label(amount_label, UiTokens.TYPE_H2, &"bold", "text")
	if fish_icon != null:
		fish_icon.queue_redraw()


## Small squash-and-hop of the fish picture when the amount changes (motion on only).
func _hop_fish() -> void:
	if fish_icon == null or not fish_icon.is_inside_tree():
		return
	if _hop_tween != null and _hop_tween.is_valid():
		_hop_tween.kill()
	fish_icon.pivot_offset = fish_icon.size * Vector2(0.5, 0.9)
	fish_icon.scale = Vector2.ONE
	_hop_tween = fish_icon.create_tween()
	_hop_tween.tween_property(fish_icon, "scale", Vector2(FISH_HOP_SCALE, FISH_HOP_SCALE), 0.10) 		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_hop_tween.tween_property(fish_icon, "scale", Vector2.ONE, 0.22) 		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _ensure_ui() -> void:
	if _ui_built:
		return
	_ui_built = true

	var row: HBoxContainer = HBoxContainer.new()
	row.name = "FishRow"
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", UiTokens.SP_SM)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(row)

	fish_icon = FishIconScript.new()
	fish_icon.name = "FishIcon"
	fish_icon.custom_minimum_size = ICON_SIZE
	fish_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	fish_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(fish_icon)

	amount_label = Label.new()
	amount_label.name = "AmountLabel"
	amount_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	amount_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	amount_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	amount_label.text = "0"
	row.add_child(amount_label)


func _on_tween_amount(val: float) -> void:
	var rounded: int = int(roundf(val))
	if rounded != _displayed_amount:
		_displayed_amount = rounded
		_render_amount(rounded)


func _on_tween_finished(target: int) -> void:
	_displayed_amount = target
	_render_amount(target)
	_count_tween = null


func _render_amount(val: int) -> void:
	if amount_label != null:
		amount_label.text = LocaleUtil.format_number(val)


func _refresh_accessibility() -> void:
	AppSettings.set_accessible_label(self, LocaleUtil.format_number(amount))


func _on_fish_changed(new_amount: int) -> void:
	set_amount(new_amount, true)


func _on_theme_changed(_is_night: bool) -> void:
	apply_theme()


func _kill_tween() -> void:
	if _count_tween != null and _count_tween.is_valid():
		_count_tween.kill()
	_count_tween = null
	if _hop_tween != null and _hop_tween.is_valid():
		_hop_tween.kill()
	_hop_tween = null
	if fish_icon != null:
		fish_icon.scale = Vector2.ONE


func _connect_signals() -> void:
	var pal: Node = _autoload(^"Palette")
	if pal != null and pal.has_signal("theme_changed"):
		if not pal.is_connected("theme_changed", _on_theme_changed):
			pal.connect("theme_changed", _on_theme_changed)
	var gs: Node = _autoload(^"GameState")
	if gs != null and gs.has_signal("fish_changed"):
		if not gs.is_connected("fish_changed", _on_fish_changed):
			gs.connect("fish_changed", _on_fish_changed)


func _disconnect_signals() -> void:
	var pal: Node = _autoload(^"Palette")
	if pal != null and pal.has_signal("theme_changed"):
		if pal.is_connected("theme_changed", _on_theme_changed):
			pal.disconnect("theme_changed", _on_theme_changed)
	var gs: Node = _autoload(^"GameState")
	if gs != null and gs.has_signal("fish_changed"):
		if gs.is_connected("fish_changed", _on_fish_changed):
			gs.disconnect("fish_changed", _on_fish_changed)


static func _autoload(node_path: NodePath) -> Node:
	var loop: MainLoop = Engine.get_main_loop()
	if loop is SceneTree:
		var tree: SceneTree = loop as SceneTree
		if tree.root != null:
			return tree.root.get_node_or_null(node_path)
	return null
