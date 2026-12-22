extends RosterWaveState
## 第 4 波：普通 + 更多 dash

func _init() -> void:
	state_name = &"wave_4"


func _build_groups() -> Array[Dictionary]:
	return [
		{ "key": &"basic", "count": 2, "first": 0, "interval": 60, "mode": &"top" },
		{ "key": &"dash", "count": 3, "first": 120, "interval": 90, "mode": &"dash_side" },
	]
