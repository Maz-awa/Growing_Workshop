extends RaftState
## 从下方进入的子弹一分为左右两颗


func _init() -> void:
	state_name = &"split"


func handle_bullet(data: BulletData, res: BulletCenterResult, in_dir: int, p_sprite: BulletSprite) -> void:
	if in_dir != Direction.DOWN:
		return

	res.is_passable = false

	for local_dir in [Direction.LEFT, Direction.RIGHT]:
		var world_dir := Direction.dir_rotate(local_dir, raft.raft_rot)
		if raft.can_exit(world_dir):
			raft.request_spawn(raft.cell, world_dir, data.duplicate(true), p_sprite)
