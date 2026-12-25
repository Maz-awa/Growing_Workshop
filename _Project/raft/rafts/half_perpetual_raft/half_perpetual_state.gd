extends RaftState
## 4级半永动机：每次相邻模块发动攻击时，使自身相邻的、仍在冷却中的模块
## 冷却进度额外增加 0.5 秒。

const COOLDOWN_ADVANCE: float = 0.5


func _init() -> void:
	state_name = &"half_perpetual"


## 半永动机本身不处理弹药数值，只作为可接入船体的功能模块通过弹药
func output(data: BulletData, _in_dir: int) -> void:
	if data != null:
		raft._send_all(data)


## Raft._notify_adjacent_attack() 调用：只接受真正相邻模块的攻击事件
func on_adjacent_module_attack(_attacker: Raft) -> void:
	if raft == null or not is_instance_valid(raft):
		return
	for other in raft.get_neighbor_rafts(false, 1):
		if other != null and is_instance_valid(other):
			other.advance_cooldown(COOLDOWN_ADVANCE)


func get_status_lines() -> Array[String]:
	return ["相邻模块攻击时，使周围冷却中的模块冷却进度 +%.1f 秒" % COOLDOWN_ADVANCE]
