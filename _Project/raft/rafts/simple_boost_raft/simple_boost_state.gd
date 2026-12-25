extends RaftState
## 强化（乘算）：普通弹药能量 ×1.5、破甲 ×1.5；电池弹能量改为 ×2（破甲仍 ×1.5）

const NORMAL_ENERGY_RATIO: float = 1.5
const BATTERY_ENERGY_RATIO: float = 2.0


func _init() -> void:
	state_name = &"simple_boost"


func output(data: BulletData, _in_dir: int) -> void:
	if data == null:
		return
	var energy_ratio := NORMAL_ENERGY_RATIO
	if data.has_special_flag(BulletType.SpecialFlags.Battery):
		energy_ratio = BATTERY_ENERGY_RATIO
	data.energy *= energy_ratio
	data.data_changed.emit()
	raft._send_all(data)
