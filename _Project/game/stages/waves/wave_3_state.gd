extends RosterWaveState
## 第 3 波：引入横跳型 dash，数量很少

func _init() -> void:
	state_name = &"wave_3"


func _build_groups() -> Array[Dictionary]:
	return [
		{ "key": &"basic", "count": 3, "first": 0, "interval": 60, "mode": &"top" },
		{ "key": &"dash", "count": 1, "first": 120, "interval": 90, "mode": &"dash_side" },
	]
