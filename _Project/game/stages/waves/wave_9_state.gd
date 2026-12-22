extends RosterWaveState
## 第 9 波：big / splitter / healer / shield 的轻度混编

func _init() -> void:
	state_name = &"wave_9"


func _build_groups() -> Array[Dictionary]:
	return [
		{ "key": &"basic", "count": 5, "first": 0, "interval": 60, "mode": &"top" },
		{ "key": &"small", "count": 3, "first": 60, "interval": 30, "mode": &"small_side" },
		{ "key": &"big", "count": 1, "first": 0, "interval": 60, "mode": &"big_side", "side": "left" },
		{ "key": &"splitter", "count": 2, "first": 120, "interval": 240, "mode": &"top", "x_range": 140.0 },
		{ "key": &"healer", "count": 1, "first": 300, "interval": 240, "mode": &"top", "x_range": 120.0 },
		{ "key": &"shield", "count": 1, "first": 180, "interval": 200, "mode": &"top", "x_range": 110.0 },
	]
