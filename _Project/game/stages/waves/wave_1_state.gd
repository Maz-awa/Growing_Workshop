extends RosterWaveState
## 第 1 波：少量普通敌人，作为难度曲线起点

func _init() -> void:
	state_name = &"wave_1"


func _build_groups() -> Array[Dictionary]:
	return [
		{ "key": &"basic", "count": 2, "first": 0, "interval": 60, "mode": &"top" },
	]
