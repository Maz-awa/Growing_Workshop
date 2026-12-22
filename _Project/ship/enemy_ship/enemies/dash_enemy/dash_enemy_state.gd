extends EnemyState
## 横跳型：左右快速来回冲刺（碰到战斗区边界就掉头），定期打一发瞄准弹


const DASH_SPEED: float = 190.0
## 每隔多久掉头，秒
const FLIP_TIME: float = 0.42
const BULLET_DATA: BulletData = preload("res://_Project/ship/enemy_ship/enemies/basic_enemy/basic_enemy_bullet_data.tres")

var _direction: float = 1.0
var _flip_timer: float


func _init() -> void:
	state_name = &"dash"


func _on_enter() -> void:
	_direction = 1.0 if randf() < 0.5 else -1.0
	_flip_timer = FLIP_TIME


func _physics_update(delta: float) -> void:
	var pos := enemy_ship.global_position
	pos.x += _direction * DASH_SPEED * delta

	# 碰边界就掉头，避免横跳出战斗区
	var bounds: Rect2 = enemy_ship.extra_data.get(&"play_bounds", Rect2())
	if bounds.size.x > 0.0:
		if pos.x <= bounds.position.x:
			pos.x = bounds.position.x
			_direction = 1.0
		elif pos.x >= bounds.end.x:
			pos.x = bounds.end.x
			_direction = -1.0

	_flip_timer -= delta
	if _flip_timer <= 0.0:
		_direction = -_direction
		_flip_timer = FLIP_TIME

	enemy_ship.global_position = pos


func _attack() -> void:
	enemy_ship.fire_at(enemy_ship.get_target_position(), BULLET_DATA)
