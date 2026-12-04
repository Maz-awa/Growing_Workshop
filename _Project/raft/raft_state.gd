class_name RaftState
extends State
## 木筏行为状态基类

var raft: Raft


## 子弹到达木筏中心时，由当前状态补充自己的行为
## 基础端口路由由 Raft 兜底处理，状态只负责「消费这颗子弹」的特殊部分
func handle_bullet(_data: BulletData, _res: BulletCenterResult, _in_dir: int, _sprite: BulletSprite) -> void:
	pass
