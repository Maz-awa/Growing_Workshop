extends RosterWaveState
## 第 14 波：更多 rusher / splitter / shield

func _init() -> void:
	state_name = &"wave_14"


func _build_groups() -> Array[Dictionary]:
	return [
		{ "key": &"basic", "count": 6, "first": 0, "interval": 60, "mode": &"top" },
		{ "key": &"dash", "count": 2, "first": 120, "interval": 90, "mode": &"dash_side" },
		{ "key": &"rusher", "count": 3, "first": 240, "interval": 90, "mode": &"top", "x_range": 160.0 },
		{ "key": &"splitter", "count": 2, "first": 120, "interval": 240, "mode": &"top", "x_range": 140.0 },
		{ "key": &"healer", "count": 1, "first": 300, "interval": 240, "mode": &"top", "x_range": 120.0 },
		{ "key": &"shield", "count": 2, "first": 180, "interval": 240, "mode": &"top", "x_range": 110.0 },
	]
