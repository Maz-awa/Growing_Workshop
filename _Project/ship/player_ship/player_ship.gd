class_name PlayerShip
extends Ship
## 玩家船根节点

@onready var raft_manager: RaftManager = $RaftManager
@onready var bullet_manager: BulletManager = $BulletManager


## 船创建完成后建立木筏管理器与子弹管理器的引用关系
func _on_ready() -> void:
	if raft_manager == null or bullet_manager == null:
		push_error("PlayerShip 缺少 RaftManager 或 BulletManager")
		return

	raft_manager.build_initial_layout()
	bullet_manager.raft_manager = raft_manager


func _on_death(_death_cause) -> void:
	print("哎你怎么似了")
	# 占位：暂时直接销毁，以后改成留在场上显示残骸 / 失败界面
	queue_free()


## 清掉场上所有活跃子弹，阶段切换时用
func clear_all_bullets() -> void:
	if bullet_manager == null:
		return

	bullet_manager.clear_all_ship_bullets()
	bullet_manager.clear_all_world_bullets()
