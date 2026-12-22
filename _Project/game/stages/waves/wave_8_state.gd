extends RosterWaveState
## 第 8 波：small / kiter / shield 混编

func _init() -> void:
	state_name = &"wave_8"


func _build_groups() -> Array[Dictionary]:
	return [
		{ "key": &"basic", "count": 5, "first": 0, "interval": 60, "mode": &"top" },
		{ "key": &"small", "count": 4, "first": 0, "interval": 30, "mode": &"small_side" },
		{ "key": &"kiter", "count": 2, "first": 120, "interval": 150, "mode": &"top", "x_range": 140.0 },
		{ "key": &"shield", "count": 1, "first": 180, "interval": 200, "mode": &"top", "x_range": 110.0 },
	]
