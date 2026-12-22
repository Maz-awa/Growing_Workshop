extends RosterWaveState
## 第 10 波：第二只 big 与略多的 splitter / shield

func _init() -> void:
	state_name = &"wave_10"


func _build_groups() -> Array[Dictionary]:
	return [
		{ "key": &"basic", "count": 5, "first": 0, "interval": 60, "mode": &"top" },
		{ "key": &"small", "count": 4, "first": 60, "interval": 30, "mode": &"small_side" },
		{ "key": &"big", "count": 1, "first": 0, "interval": 60, "mode": &"big_side", "side": "right" },
		{ "key": &"splitter", "count": 1, "first": 120, "interval": 240, "mode": &"top", "x_range": 140.0 },
		{ "key": &"shield", "count": 2, "first": 180, "interval": 200, "mode": &"top", "x_range": 110.0 },
	]
