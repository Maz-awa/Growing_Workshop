extends RaftState
## 灼燃转化器：获得弹药时存储；每 1.5 秒把所有存储的弹药合并成一颗，类型改为灼燃弹后输出

const TARGET_TYPE: BulletType = preload("res://_Project/raft/rafts/tag_fire_raft/fire_bullet_type.tres")
const FLUSH_INTERVAL: float = 1.5

var _stored: Array[BulletData] = []
var _timer: float = 0.0


func _init() -> void:
	state_name = &"fire_converter"


func _on_enter() -> void:
	_stored.clear()
	_timer = 0.0


func output(data: BulletData, _in_dir: int) -> void:
	if data == null:
		return
	if _stored.is_empty():
		_timer = 0.0
	_stored.append(data.duplicate(true) as BulletData)


func _physics_update(delta: float) -> void:
	if _stored.is_empty():
		return
	_timer += delta
	if _timer + 0.0001 < FLUSH_INTERVAL:
		return
	_timer = 0.0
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
	return ["存储弹药：%d 枚　下一次合并：%.1f 秒" % [
		_stored.size(), maxf(FLUSH_INTERVAL - _timer, 0.0)
	]]
