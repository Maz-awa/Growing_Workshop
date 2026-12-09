class_name RaftState
extends State
## 木筏行为状态基类

var raft: Raft


## 一块木筏收到一颗数据后，决定它去哪
## 这是模块对弹药的唯一处理入口：改数值 / 换类型 / 选出口 都在这里做
## 不调 raft._send() 也不调 raft.launch_from()，就是吸收（炮台充能、能量盾回盾）
## 基类默认行为：按所有出口各送一份
func output(data: BulletData, _in_dir: int) -> void:
	raft._send_all(data)