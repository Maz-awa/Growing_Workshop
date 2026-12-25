extends RaftState
## 爆炎：经过的子弹命中时立即引爆目标身上的灼燃

func _init() -> void:
	state_name = &"burst"


func output(data: BulletData, _in_dir: int) -> void:
	if data == null:
		return
	data.burn_detonate_on_hit = true
	data.data_changed.emit()
	raft._send_all(data)
