extends EnemyState
## 逐渐减速向玩家移动一段距离后停下，并定时发射子弹


const INIT_MOVE_SPEED: float = 100.0
const MOVE_DURATION: float = 4.0
const ATTACK_INTERVAL: float = 3.0

const BULLET_DATA: BulletData = preload("res://_Project/ship/enemy_ship/enemies/basic_enemy/basic_enemy_bullet_data.tres")

var elapsed: float = 0.0
var attack_timer: float


func _init() -> void:
	state_name = &"basic"


func _on_enter() -> void:
	# 状态实例复用，每次进入都要重置计时
	elapsed = 0.0
	attack_timer = ATTACK_INTERVAL


func _physics_update(delta: float) -> void:
	var target_pos := enemy_ship.get_target_position()

	# 速度从 INIT_MOVE_SPEED 线性降到 0，持续 MOVE_DURATION 秒
	if elapsed < MOVE_DURATION:
		var move_speed := lerpf(INIT_MOVE_SPEED, 0.0, elapsed / MOVE_DURATION)
		enemy_ship.global_position = enemy_ship.global_position.move_toward(
			target_pos, move_speed * delta
		)

	elapsed += delta

	attack_timer -= delta
	if attack_timer <= 0.0:
		enemy_ship.fire_at(target_pos, BULLET_DATA)
		attack_timer = ATTACK_INTERVAL
