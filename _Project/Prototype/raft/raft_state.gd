class_name RaftState
extends State
## 木筏行为状态基类

var raft: Raft


## 子弹到达木筏中心时，由当前状态补充自己的行为
## 基础端口路由已经由 Raft._apply_bullet_config 处理完毕
func handle_bullet(_data: BulletData, _res: BulletCenterResult, _in_dir: int) -> void:
	pass
