extends RaftState
## 薪柴升级器：经过的灼燃或蔓生弹能量 ×2、破甲 ×2

func _init() -> void:
	state_name = &"fuel_upgrade"


func output(data: BulletData, _in_dir: int) -> void:
	if data == null:
		return
	if data.has_special_flag(BulletType.SpecialFlags.Fire) \
			or data.has_special_flag(BulletType.SpecialFlags.Growth):
		data.energy *= 2.0
		data.armor_break *= 2.0
		data.data_changed.emit()
	raft._send_all(data)
