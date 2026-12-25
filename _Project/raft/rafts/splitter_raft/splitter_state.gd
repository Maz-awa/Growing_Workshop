extends RaftState


## 出口循环表，本地方向
const OUT_CYCLE: Array[int] = [Direction.UP, Direction.RIGHT, Direction.LEFT]

## 下一颗子弹该走 OUT_CYCLE 里的第几个
var _next_index: int = 0


func _init() -> void:
	state_name = &"splitter"
	
	
func _on_enter() -> void:
	# 状态实例复用，每次进入都要从第一颗重新数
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
