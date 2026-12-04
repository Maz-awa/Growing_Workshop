class_name EnemyStats
extends ShipStats

var move_speed: float = 60.0
var attack_range: float = 200.0
var attack_interval_frames: int = 60
var bullet_data: BulletData


## 从配置灌数值，只应在敌人创建时调用一次
func setup(p_config: EnemyConfig) -> void:
	if p_config == null:
		push_error("EnemyStats.setup 收到了空配置，沿用默认值")
		return

	max_hp = p_config.max_hp
	hp = max_hp
	move_speed = p_config.move_speed
	attack_range = p_config.attack_range
	attack_interval_frames = p_config.attack_interval_frames
	bullet_data = p_config.bullet_data

	if bullet_data == null:
		push_error("EnemyConfig 没配 bullet_data，敌人将无法开火：%s" % p_config.resource_path)
