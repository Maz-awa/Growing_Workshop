extends RaftState
## 双口分流器：把弹药依次轮流向左右两个出口输出，每次都只走一个出口；
## 目标模块已满的方向会跳过。

const OUT_CYCLE: Array[int] = [Direction.LEFT, Direction.RIGHT]

var _next_index: int = 0


func _init() -> void:
	state_name = &"split"


func _on_enter() -> void:
	_next_index = 0


func output(data: BulletData, in_dir: int) -> void:
	# 找到下一个能出且目标还有空位的口；满的方向跳过，最多绕一圈
	for step in OUT_CYCLE.size():
		var index := (_next_index + step) % OUT_CYCLE.size()
		var world_dir := Direction.dir_rotate(OUT_CYCLE[index], raft.raft_rot)
		if raft.can_send_to(world_dir):
			_next_index = (index + 1) % OUT_CYCLE.size()
			raft._send(data, world_dir)
			return
	super(data, in_dir)