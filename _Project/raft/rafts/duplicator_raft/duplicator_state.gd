extends RaftState
## 复制器：把一颗弹药同时送往左右两个出口，哪边没连上就作废（出口只做链内传递）


func _init() -> void:
	state_name = &"duplicator"


func output(data: BulletData, _in_dir: int) -> void:
	# 所有能输出的方向各送一份；满的方向跳过，全部满时由 _send_all 整体滞留
	raft._send_all(data)
