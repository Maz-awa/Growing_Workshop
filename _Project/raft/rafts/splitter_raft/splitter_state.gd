extends RaftState
## 分流器：把到达的子弹按顺序轮流送往不同出口
## 顺序固定为上、右、左，第四颗回到上，如此循环
## 出口在哪一颗轮到谁，取决于计数器，不取决于入口方向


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
