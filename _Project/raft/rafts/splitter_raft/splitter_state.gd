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
	
	
func handle_bullet(data: BulletData, res: BulletCenterResult, in_dir: int, p_sprite: BulletSprite) -> void:
	if in_dir != Direction.DOWN:
		return
		
	# 找到下一个能出的口，最多绕一圈，全都不通就交回默认路由
	var chosen := Direction.NONE
	for step in OUT_CYCLE.size():
		var index := (_next_index + step) % OUT_CYCLE.size()
		var world_dir := Direction.dir_rotate(OUT_CYCLE[index], raft.raft_rot)
		if raft.can_exit(world_dir):
			_next_index = (index + 1) % OUT_CYCLE.size()
			chosen = world_dir
			break
			
	if chosen == Direction.NONE:
		return
		
	# 自己把子弹送出去，默认路由不再生成第二颗
	res.is_passable = false
	raft.request_spawn(raft.cell, chosen, data, p_sprite)
