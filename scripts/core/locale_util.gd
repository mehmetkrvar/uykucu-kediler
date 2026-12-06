class_name LocaleUtil
extends RefCounted

## Localization helpers for number formatting, Turkish-aware uppercasing,
## and initial locale selection.


static func is_turkish() -> bool:
	return _is_turkish_locale()


static func _is_turkish_locale() -> bool:
	var locale: String = TranslationServer.get_locale().to_lower()
	return locale == "tr" or locale.begins_with("tr_") or locale.begins_with("tr-")


static func format_number(n: int) -> String:
	var sep: String = "." if _is_turkish_locale() else ","
	var raw: String = str(n)
	var is_negative: bool = raw.begins_with("-")
	var digits: String = raw.substr(1) if is_negative else raw
	var length: int = digits.length()
	if length <= 3:
		return raw
	var parts: PackedStringArray = PackedStringArray()
	var first_group: int = length % 3
	if first_group > 0:
		parts.append(digits.substr(0, first_group))
	var idx: int = first_group
	while idx < length:
		parts.append(digits.substr(idx, 3))
		idx += 3
	var formatted: String = sep.join(parts)
	return "-" + formatted if is_negative else formatted


static func upper(text: String) -> String:
	if _is_turkish_locale():
		var mapped: String = text.replace("i", "İ").replace("ı", "I")
		return mapped.to_upper()
	return text.to_upper()


static func lower(text: String) -> String:
	if _is_turkish_locale():
		var mapped: String = text.replace("İ", "i").replace("I", "ı")
		return mapped.to_lower()
	return text.to_lower()


## Formats a localized singular/plural count string (GDD §21):
## English chooses singular_key when n == 1 and plural_key otherwise;
## Turkish never appends a plural suffix after a number (both keys stay singular).
static func format_count(n: int, singular_key: String, plural_key: String) -> String:
	var key: String = singular_key if n == 1 else plural_key
	var pattern: String = TranslationServer.translate(key)
	if pattern.contains("%s"):
		return pattern % format_number(n)
	if pattern.contains("%d"):
		return pattern % n
	return pattern


## Shrinks a Button's font size cleanly when longer translations (e.g. Turkish, +20-30%)
## or Large Text would exceed the button's horizontal content area.
static func fit_button_font(btn: Button, target_size: int, min_size: int = 16, max_width: float = -1.0) -> void:
	if btn == null:
		return
	var sz: int = maxi(target_size, min_size)
	var text: String = btn.text
	var width: float = max_width if max_width > 0.0 else btn.size.x
	if text.is_empty() or width <= 40.0:
		btn.add_theme_font_size_override("font_size", sz)
		return
	var style: StyleBox = btn.get_theme_stylebox("normal")
	var pad_x: float = 28.0
	if style != null:
		pad_x = maxf(style.content_margin_left, 0.0) + maxf(style.content_margin_right, 0.0)
	var avail_w: float = maxf(width - pad_x - 6.0, 24.0)
	var font: Font = btn.get_theme_font("font")
	if font == null:
		font = ThemeDB.fallback_font
	while sz > min_size:
		var text_w: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, sz).x if font != null else 0.0
		if text_w <= 0.0:
			# Headless fallback when no font glyph metrics are loaded.
			text_w = float(text.length()) * float(sz) * 0.56
		if text_w <= avail_w:
			break
		sz -= 1
	btn.add_theme_font_size_override("font_size", sz)


static func pick_initial_locale() -> String:
	if OS.get_locale_language().to_lower() == "tr":
		return "tr"
	return "en"
