extends RaftState
## 汇流器：3 个输入口（本地左/下/右）的弹药都从 1 个输出口（本地上）送出。
## 不做合并、不改数值，只负责把三路输入汇流成一路输出。

func _init() -> void:
	state_name = &"confluence"


func output(data: BulletData, _in_dir: int) -> void:
	if data == null:
		return
	raft._send_all(data)
