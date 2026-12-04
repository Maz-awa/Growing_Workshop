class_name PlayerShip
extends Ship
## 玩家船根节点


func _on_death(_death_cause) -> void:
	print("哎你怎么似了")
	# 占位：暂时直接销毁，以后改成留在场上显示残骸 / 失败界面
	queue_free()
