extends RaftState
## 增强器：经过的弹药能量 +1，破甲 +2

func _init() -> void:
	state_name = &"enhancer"


func output(data: BulletData, _in_dir: int) -> void:
	if data == null:
		return
	data.energy += 1.0
	data.armor_break += 2.0
	data.data_changed.emit()
	raft._send_all(data)
