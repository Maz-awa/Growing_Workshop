extends EnemyState
## 向下移动一段距离后停下，停下后交给攻击状态
## 和 basic 的区别：不瞄准玩家，只沿 y 轴往下走


const MOVE_SPEED: float = 200.0
const MOVE_DURATION: float = 2.5

var _elapsed: float = 0.0


func _init() -> void:
	state_name = &"move"


func _on_enter() -> void:
	_elapsed = 0.0


func _physics_update(delta: float) -> void:
	if _elapsed >= MOVE_DURATION:
		change_state_to(&"attack")
		return

	var speed := lerpf(MOVE_SPEED, 0.0, _elapsed / MOVE_DURATION)
	enemy_ship.global_position.y += speed * delta
	_elapsed += delta
