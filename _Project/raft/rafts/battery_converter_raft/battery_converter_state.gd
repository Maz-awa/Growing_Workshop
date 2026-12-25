extends RaftState
## 电池转化器：经过的弹药破甲 -1，并把类型改为电池弹

const TARGET_TYPE: BulletType = preload("res://_Project/raft/rafts/tag_battery_raft/battery_bullet_type.tres")


func _init() -> void:
	state_name = &"battery_converter"


func output(data: BulletData, _in_dir: int) -> void:
	if data == null:
		return
	data.armor_break = maxf(data.armor_break - 1.0, BulletData.MIN_VALUE)
	data.bullet_type = TARGET_TYPE
	data.special_flags.clear()
	data.data_changed.emit()
	raft._send_all(data)
