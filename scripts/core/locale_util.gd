class_name LocaleUtil
extends RefCounted

## Localization helpers for number formatting, Turkish-aware uppercasing,
## and initial locale selection.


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


static func pick_initial_locale() -> String:
	if OS.get_locale_language().to_lower() == "tr":
		return "tr"
	return "en"
