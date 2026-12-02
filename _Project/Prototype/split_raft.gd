class_name SplitRaft
extends Raft
## 将从下放进入的子弹分为左右两颗

func _handle_bullet(_data: BulletData, in_dir: int) -> BulletCenterResult:
	var res := BulletCenterResult.new()
	res.is_passable = false

	if in_dir == Direction.DOWN:
		res.spawned_bullets.append(BulletCenterResult.SpawnedBullet.new(Direction.LEFT))
		res.spawned_bullets.append(BulletCenterResult.SpawnedBullet.new(Direction.RIGHT))
	
	return res
