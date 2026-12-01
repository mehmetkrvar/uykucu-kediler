class_name LogicResult
extends RefCounted

## Outcome of LogicSolver.solve: the human-style deduction trace of a level.

var solved: bool = false
var placements: Array[Rect2i] = []        # in the order they were deduced (fixed rects first)
var steps: Array[Dictionary] = []         # {"tech": int, "rect": Rect2i, "cat": Vector2i} one per placement/elimination batch
var tech_counts: PackedInt32Array = PackedInt32Array()   # size = LogicSolver.Tech size
var max_tech: int = -1
var lookahead_count: int = 0
var ms: int = 0


func _init() -> void:
	tech_counts.resize(LogicSolver.Tech.size())
	tech_counts.fill(0)
