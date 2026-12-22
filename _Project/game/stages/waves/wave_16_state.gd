extends RosterWaveState
## 第 16 波：BOSS 前的大混编（后半，全类型但分两批 big）

func _init() -> void:
	state_name = &"wave_16"


func _build_groups() -> Array[Dictionary]:
	return [
		{ "key": &"basic", "count": 6, "first": 0, "interval": 60, "mode": &"top", "x_range": 220.0 },
		{ "key": &"small", "count": 4, "first": 0, "interval": 30, "mode": &"small_side" },
		{ "key": &"big", "count": 1, "first": 0, "interval": 60, "mode": &"big_side", "side": "left" },
		{ "key": &"big", "count": 1, "first": 360, "interval": 60, "mode": &"big_side", "side": "right" },
		{ "key": &"kiter", "count": 2, "first": 120, "interval": 150, "mode": &"top", "x_range": 140.0 },
		{ "key": &"splitter", "count": 1, "first": 180, "interval": 240, "mode": &"top", "x_range": 140.0 },
		{ "key": &"healer", "count": 1, "first": 300, "interval": 240, "mode": &"top", "x_range": 120.0 },
		{ "key": &"shield", "count": 2, "first": 180, "interval": 200, "mode": &"top", "x_range": 110.0 },
		{ "key": &"rusher", "count": 2, "first": 360, "interval": 120, "mode": &"top", "x_range": 160.0 },
	]
