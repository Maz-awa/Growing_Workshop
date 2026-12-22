extends RosterWaveState
## 第 2 波：普通敌人数量小幅增加

func _init() -> void:
	state_name = &"wave_2"


func _build_groups() -> Array[Dictionary]:
	return [
		{ "key": &"basic", "count": 3, "first": 0, "interval": 60, "mode": &"top" },
	]
