extends RaftState
## 吸血：该模块发射的弹药造成伤害时，玩家获得伤害 50% 的生命

func _init() -> void:
	state_name = &"drain"


func output(data: BulletData, _in_dir: int) -> void:
	if data == null:
		return
	data.heal_on_hit_ratio = 0.5
	data.data_changed.emit()
	raft.fire_turret(data)
