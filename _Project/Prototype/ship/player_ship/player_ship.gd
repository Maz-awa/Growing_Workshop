class_name PlayerShip
extends Ship
## 玩家船根节点


## 船创建完成后建立木筏管理器与子弹管理器的引用关系
func _on_ready() -> void:
	var raft_manager := get_node_or_null("RaftManager") as RaftManager
	var bullet_manager := get_node_or_null("BulletManager") as BulletManager
	if raft_manager == null or bullet_manager == null:
		push_error("PlayerShip 缺少 RaftManager 或 BulletManager")
		return

	raft_manager.rebuild()
	bullet_manager.raft_manager = raft_manager


func _on_death(_death_cause) -> void:
	print("哎你怎么似了")
	# 占位：暂时直接销毁，以后改成留在场上显示残骸 / 失败界面
	queue_free()
