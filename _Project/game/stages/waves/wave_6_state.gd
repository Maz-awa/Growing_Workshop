extends RosterWaveState
## 第 6 波：第二只 big 与更多 rusher

func _init() -> void:
	state_name = &"wave_6"


func _build_groups() -> Array[Dictionary]:
	return [
		{ "key": &"basic", "count": 3, "first": 0, "interval": 60, "mode": &"top" },
		{ "key": &"big", "count": 1, "first": 0, "interval": 60, "mode": &"big_side", "side": "right" },
		{ "key": &"rusher", "count": 3, "first": 240, "interval": 90, "mode": &"top", "x_range": 160.0 },
	]
