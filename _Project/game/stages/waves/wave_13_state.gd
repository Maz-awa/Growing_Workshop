extends RosterWaveState
## 第 13 波：高速突进 + 分裂体混编

func _init() -> void:
	state_name = &"wave_13"


func _build_groups() -> Array[Dictionary]:
	return [
		{ "key": &"basic", "count": 6, "first": 0, "interval": 60, "mode": &"top" },
		{ "key": &"dash", "count": 2, "first": 120, "interval": 90, "mode": &"dash_side" },
		{ "key": &"rusher", "count": 2, "first": 240, "interval": 90, "mode": &"top", "x_range": 160.0 },
		{ "key": &"splitter", "count": 1, "first": 120, "interval": 240, "mode": &"top", "x_range": 140.0 },
		{ "key": &"healer", "count": 1, "first": 300, "interval": 240, "mode": &"top", "x_range": 120.0 },
		{ "key": &"shield", "count": 1, "first": 180, "interval": 240, "mode": &"top", "x_range": 110.0 },
	]
