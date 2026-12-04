class_name SplitRaft
extends Raft
## 将从下方进入的子弹分为左右两颗

const CONFIG := preload("res://_Project/Prototype/raft/split_raft_config.tres")


func _init() -> void:
	config = CONFIG


func _apply_bullet_special(_data: BulletData, res: BulletCenterResult, in_dir: int) -> void:
	if in_dir == Direction.DOWN:
		res.is_passable = false
		res.spawned_bullets.append(BulletCenterResult.SpawnedBullet.new(Direction.LEFT))
		res.spawned_bullets.append(BulletCenterResult.SpawnedBullet.new(Direction.RIGHT))

#func _handle_bullet(_data: BulletData, in_dir: int) -> BulletCenterResult:
	#var res := BulletCenterResult.new()
	#res.is_passable = false
#
	#if in_dir == Direction.DOWN:
		#res.spawned_bullets.append(BulletCenterResult.SpawnedBullet.new(Direction.LEFT))
		#res.spawned_bullets.append(BulletCenterResult.SpawnedBullet.new(Direction.RIGHT))
	#
	#return res
