extends RaftState
## 凋亡转化器：每存储满 2 枚弹药，把它们合并成一颗，类型改为凋亡弹后输出

const TARGET_TYPE: BulletType = preload("res://_Project/raft/rafts/tag_apoptosis_raft/apoptosis_bullet_type.tres")

var _stored: Array[BulletData] = []


func _init() -> void:
	state_name = &"apoptosis_converter"


func _on_enter() -> void:
	_stored.clear()


func output(data: BulletData, _in_dir: int) -> void:
	if data == null:
		return
	_stored.append(data.duplicate(true) as BulletData)
	while _stored.size() >= 2:
		var merged := _stored.pop_front() as BulletData
		var other := _stored.pop_front() as BulletData
		merged.merge_from(other)
		merged.bullet_type = TARGET_TYPE
		merged.special_flags.clear()
		merged.data_changed.emit()
		raft._send_all(merged)


func get_status_lines() -> Array[String]:
	return ["存储弹药：%d / 2 枚" % _stored.size()]
