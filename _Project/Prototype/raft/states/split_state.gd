extends RaftState
## 从下方进入的子弹一分为左右两颗


func _init() -> void:
	state_name = &"split"


func handle_bullet(_data: BulletData, res: BulletCenterResult, in_dir: int) -> void:
	if in_dir != Direction.DOWN:
		return

	res.is_passable = false
	res.spawned_bullets.append(BulletCenterResult.SpawnedBullet.new(Direction.LEFT))
	res.spawned_bullets.append(BulletCenterResult.SpawnedBullet.new(Direction.RIGHT))
