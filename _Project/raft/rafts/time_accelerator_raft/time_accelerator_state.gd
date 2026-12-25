extends RaftState
## 4级时间加速器：弹药经过时使其破甲 +0.5，并使周围 3x3 内所有正在冷却的
## 模块冷却时间额外减少 0.1 秒。

const ARMOR_BREAK_BONUS: float = 0.5
const COOLDOWN_ADVANCE: float = 0.1


func _init() -> void:
	state_name = &"time_accelerator"


func output(data: BulletData, _in_dir: int) -> void:
	if data == null:
		return
	data.armor_break += ARMOR_BREAK_BONUS
	data.data_changed.emit()
	if raft != null and is_instance_valid(raft):
		for other in raft.get_neighbor_rafts(true, 1):
			if other != null and is_instance_valid(other):
				other.advance_cooldown(COOLDOWN_ADVANCE)
	raft._send_all(data)


func get_status_lines() -> Array[String]:
	return [
		"经过弹药：破甲 +%.1f；周围 3×3 冷却中模块冷却 -%.1f 秒" % [
			ARMOR_BREAK_BONUS, COOLDOWN_ADVANCE
		],
	]
