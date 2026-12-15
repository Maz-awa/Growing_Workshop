extends RaftState
## 分裂：把一颗数据同时送往左右两个出口，哪边没连上就作废（出口只做链内传递）


func _init() -> void:
	state_name = &"split"
	
	
func output(data: BulletData, _in_dir: int) -> void:
	# 左右各一份深拷贝，避免两条分支共享同一份数据互相写穿
	var dirs: Array[int] = [Direction.LEFT, Direction.RIGHT]
	for local_dir in dirs:
		var world_dir := Direction.dir_rotate(local_dir, raft.raft_rot)
		if raft.can_exit(world_dir):
			raft._send(data.duplicate(true) as BulletData, world_dir)