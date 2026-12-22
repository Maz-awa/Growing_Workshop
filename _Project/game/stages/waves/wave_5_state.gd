extends RosterWaveState
## 第 5 波：引入第一只 big 与少量冲脸型 rusher

func _init() -> void:
	state_name = &"wave_5"


func _build_groups() -> Array[Dictionary]:
	return [
		{ "key": &"basic", "count": 4, "first": 0, "interval": 60, "mode": &"top" },
		{ "key": &"big", "count": 1, "first": 0, "interval": 60, "mode": &"big_side", "side": "left" },
		{ "key": &"rusher", "count": 2, "first": 240, "interval": 90, "mode": &"top", "x_range": 160.0 },
	]
