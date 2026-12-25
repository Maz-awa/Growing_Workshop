extends RaftState
## 扎根：攻击模块。进入的弹药能量 ×0.2，命中后生成扎根领域
## 领域持续时间 = 强化后的弹药能量 × 1.5（秒）

func _init() -> void:
	state_name = &"root_attack"


func output(data: BulletData, _in_dir: int) -> void:
	if data == null:
		return
	data.energy = maxf(data.energy * 0.2, BulletData.MIN_VALUE)
	data.root_field_on_hit = true
	data.root_field_duration = data.energy * 1.5
	data.data_changed.emit()
	raft.fire_turret(data)
