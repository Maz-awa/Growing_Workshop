extends RaftState
## 蔓生转化器：存储弹药，存储弹药的能量和大于 3 时合并全部弹药，类型改为蔓生弹后输出

const TARGET_TYPE: BulletType = preload("res://_Project/raft/rafts/tag_growth_raft/growth_bullet_type.tres")
const FLUSH_ENERGY: float = 3.0

var _stored: Array[BulletData] = []


func _init() -> void:
	state_name = &"growth_converter"


func _on_enter() -> void:
	_stored.clear()


func output(data: BulletData, _in_dir: int) -> void:
	if data == null:
		return
	_stored.append(data.duplicate(true) as BulletData)
	var total_energy := 0.0
	for entry in _stored:
		total_energy += entry.energy
	if total_energy <= FLUSH_ENERGY:
		return
	_flush()


func _flush() -> void:
	if _stored.is_empty():
		return
	var merged: BulletData = _stored[0]
	for i in range(1, _stored.size()):
		merged.merge_from(_stored[i])
	_stored.clear()
	merged.bullet_type = TARGET_TYPE
	merged.special_flags.clear()
	merged.data_changed.emit()
	raft._send_all(merged)


func get_status_lines() -> Array[String]:
	var total_energy := 0.0
	for entry in _stored:
		total_energy += entry.energy
	return ["存储弹药：%d 枚　累计能量：%.2f / %.1f" % [_stored.size(), total_energy, FLUSH_ENERGY]]
