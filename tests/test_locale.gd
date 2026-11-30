extends SceneTree

var _passed: int = 0
var _failed: int = 0


func _initialize() -> void:
	var original_locale: String = TranslationServer.get_locale()

	_test_format_number_tr()
	_test_format_number_en()
	_test_upper_tr()
	_test_upper_en()
	_test_pick_initial_locale()

	TranslationServer.set_locale(original_locale)

	if _failed == 0:
		print("PASS (%d assertions)" % _passed)
		quit(0)
	else:
		print("FAIL (%d passed, %d failed)" % [_passed, _failed])
		quit(1)


func _assert_eq(actual: String, expected: String, label: String) -> void:
	if actual == expected:
		_passed += 1
	else:
		_failed += 1
		printerr("FAIL [%s]: expected '%s', got '%s'" % [label, expected, actual])


func _assert_true(condition: bool, label: String) -> void:
	if condition:
		_passed += 1
	else:
		_failed += 1
		printerr("FAIL [%s]: condition was false" % label)


func _test_format_number_tr() -> void:
	TranslationServer.set_locale("tr")
	_assert_eq(LocaleUtil.format_number(0), "0", "tr format 0")
	_assert_eq(LocaleUtil.format_number(5), "5", "tr format 5")
	_assert_eq(LocaleUtil.format_number(999), "999", "tr format 999")
	_assert_eq(LocaleUtil.format_number(1000), "1.000", "tr format 1000")
	_assert_eq(LocaleUtil.format_number(1240), "1.240", "tr format 1240")
	_assert_eq(LocaleUtil.format_number(100000), "100.000", "tr format 100000")
	_assert_eq(LocaleUtil.format_number(1234567), "1.234.567", "tr format 1234567")
	_assert_eq(LocaleUtil.format_number(-5), "-5", "tr format -5")
	_assert_eq(LocaleUtil.format_number(-999), "-999", "tr format -999")
	_assert_eq(LocaleUtil.format_number(-1000), "-1.000", "tr format -1000")
	_assert_eq(LocaleUtil.format_number(-1240), "-1.240", "tr format -1240")
	_assert_eq(LocaleUtil.format_number(-1234567), "-1.234.567", "tr format -1234567")

	TranslationServer.set_locale("tr_TR")
	_assert_eq(LocaleUtil.format_number(1240), "1.240", "tr_TR format 1240")


func _test_format_number_en() -> void:
	TranslationServer.set_locale("en")
	_assert_eq(LocaleUtil.format_number(0), "0", "en format 0")
	_assert_eq(LocaleUtil.format_number(5), "5", "en format 5")
	_assert_eq(LocaleUtil.format_number(999), "999", "en format 999")
	_assert_eq(LocaleUtil.format_number(1000), "1,000", "en format 1000")
	_assert_eq(LocaleUtil.format_number(1240), "1,240", "en format 1240")
	_assert_eq(LocaleUtil.format_number(100000), "100,000", "en format 100000")
	_assert_eq(LocaleUtil.format_number(1234567), "1,234,567", "en format 1234567")
	_assert_eq(LocaleUtil.format_number(-5), "-5", "en format -5")
	_assert_eq(LocaleUtil.format_number(-999), "-999", "en format -999")
	_assert_eq(LocaleUtil.format_number(-1000), "-1,000", "en format -1000")
	_assert_eq(LocaleUtil.format_number(-1240), "-1,240", "en format -1240")
	_assert_eq(LocaleUtil.format_number(-1234567), "-1,234,567", "en format -1234567")

	TranslationServer.set_locale("en_US")
	_assert_eq(LocaleUtil.format_number(1240), "1,240", "en_US format 1240")


func _test_upper_tr() -> void:
	TranslationServer.set_locale("tr")
	_assert_eq(LocaleUtil.upper("ipucu"), "İPUCU", "tr upper ipucu")
	_assert_eq(LocaleUtil.upper("İpucu"), "İPUCU", "tr upper İpucu")
	_assert_eq(LocaleUtil.upper("uykucu kediler"), "UYKUCU KEDİLER", "tr upper uykucu kediler")
	_assert_eq(LocaleUtil.upper("kış uykusu"), "KIŞ UYKUSU", "tr upper kış uykusu")
	_assert_eq(LocaleUtil.upper("İstanbul ve Iğdır"), "İSTANBUL VE IĞDIR", "tr upper İstanbul ve Iğdır")
	_assert_eq(LocaleUtil.upper("şehir içi ışık çöğü"), "ŞEHİR İÇİ IŞIK ÇÖĞÜ", "tr upper full Turkish alphabet")
	_assert_eq(LocaleUtil.upper(""), "", "tr upper empty")

	TranslationServer.set_locale("tr_TR")
	_assert_eq(LocaleUtil.upper("ipucu"), "İPUCU", "tr_TR upper ipucu")


func _test_upper_en() -> void:
	TranslationServer.set_locale("en")
	_assert_eq(LocaleUtil.upper("hint"), "HINT", "en upper hint")
	_assert_eq(LocaleUtil.upper("sleepy cats"), "SLEEPY CATS", "en upper sleepy cats")
	_assert_eq(LocaleUtil.upper("istanbul"), "ISTANBUL", "en upper istanbul")
	_assert_eq(LocaleUtil.upper(""), "", "en upper empty")

	TranslationServer.set_locale("en_US")
	_assert_eq(LocaleUtil.upper("istanbul"), "ISTANBUL", "en_US upper istanbul")


func _test_pick_initial_locale() -> void:
	var picked: String = LocaleUtil.pick_initial_locale()
	var expected: String = "tr" if OS.get_locale_language().to_lower() == "tr" else "en"
	_assert_eq(picked, expected, "pick_initial_locale matches OS language")
	_assert_true(picked == "tr" or picked == "en", "pick_initial_locale returns tr or en")
