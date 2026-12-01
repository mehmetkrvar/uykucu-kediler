class_name CatData
extends RefCounted

enum Kind {
	NORMAL,
	MYSTERY,
	BOX,
	LONG,
	TWIN,
	KITTEN,
	MOTHER,
	GRUMPY,
	SOCIAL,
	WINDOW,
	SLEEPY,
	MIRROR,
}

const KIND_NAMES: Dictionary[String, Kind] = {
	"normal": Kind.NORMAL,
	"mystery": Kind.MYSTERY,
	"box": Kind.BOX,
	"long": Kind.LONG,
	"twin": Kind.TWIN,
	"kitten": Kind.KITTEN,
	"mother": Kind.MOTHER,
	"grumpy": Kind.GRUMPY,
	"social": Kind.SOCIAL,
	"window": Kind.WINDOW,
	"sleepy": Kind.SLEEPY,
	"mirror": Kind.MIRROR,
}

var pos: Vector2i = Vector2i.ZERO
var number: int = 0
var kind: Kind = Kind.NORMAL
var group: int = 0
var personality: StringName = &"sleepy"


static func from_dict(d: Dictionary) -> CatData:
	var cat: CatData = new()
	cat.pos = Vector2i(int(d.get("x", 0)), int(d.get("y", 0)))
	cat.number = int(d.get("n", 0))

	var raw_kind: Variant = d.get("kind", "normal")
	if raw_kind is String or raw_kind is StringName:
		var key: String = str(raw_kind).strip_edges().to_lower()
		cat.kind = KIND_NAMES.get(key, Kind.NORMAL)
	elif raw_kind is int or raw_kind is float:
		var kind_int: int = int(raw_kind)
		if kind_int >= 0 and kind_int < Kind.size():
			cat.kind = kind_int as Kind
		else:
			cat.kind = Kind.NORMAL
	else:
		cat.kind = Kind.NORMAL

	cat.group = int(d.get("group", 0))

	var raw_personality: Variant = d.get("personality", "sleepy")
	var p_str: String = str(raw_personality).strip_edges() if raw_personality != null else ""
	cat.personality = StringName(p_str) if not p_str.is_empty() else &"sleepy"

	return cat


func to_dict() -> Dictionary:
	return {
		"x": pos.x,
		"y": pos.y,
		"n": number,
		"kind": kind_name(),
		"group": group,
		"personality": String(personality),
	}


func kind_name() -> String:
	match kind:
		Kind.NORMAL:
			return "normal"
		Kind.MYSTERY:
			return "mystery"
		Kind.BOX:
			return "box"
		Kind.LONG:
			return "long"
		Kind.TWIN:
			return "twin"
		Kind.KITTEN:
			return "kitten"
		Kind.MOTHER:
			return "mother"
		Kind.GRUMPY:
			return "grumpy"
		Kind.SOCIAL:
			return "social"
		Kind.WINDOW:
			return "window"
		Kind.SLEEPY:
			return "sleepy"
		Kind.MIRROR:
			return "mirror"
	return "normal"
