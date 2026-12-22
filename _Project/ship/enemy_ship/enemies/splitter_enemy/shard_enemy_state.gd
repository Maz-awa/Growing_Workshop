extends EnemyState
## 分裂体小碎片：快速贴近并单发瞄准（由分裂体死亡时生成）


const MOVE_SPEED: float = 150.0
const STOP_DISTANCE: float = 70.0
const BULLET_DATA: BulletData = preload("res://_Project/ship/enemy_ship/enemies/basic_enemy/basic_enemy_bullet_data.tres")


func _init() -> void:
	state_name = &"shard"


func _physics_update(delta: float) -> void:
	var target_pos := enemy_ship.get_target_position()
	var to_target := target_pos - enemy_ship.global_position
	if to_target.length() > STOP_DISTANCE:
		enemy_ship.global_position += to_target.normalized() * MOVE_SPEED * delta


func _attack() -> void:
	enemy_ship.fire_at(enemy_ship.get_target_position(), BULLET_DATA)
