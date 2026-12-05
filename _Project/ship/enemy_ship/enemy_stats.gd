class_name EnemyStats
extends ShipStats

var move_speed: float = 60.0


## 从配置灌数值，只应在敌人创建时调用一次
func setup(p_config: EnemyConfig) -> void:
	if p_config == null:
		push_error("EnemyStats.setup 收到了空配置，沿用默认值")
		return

	max_hp = p_config.max_hp
	hp = max_hp
	max_shield = p_config.max_shield
	shield = max_shield
	move_speed = p_config.move_speed
