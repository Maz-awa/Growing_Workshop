extends EnemyState


const MOVE_SPEED: float = 200.0
const MOVE_DURATION: float = 2.5
## 压到离目标这么近就停，别直接开到玩家船上
const STOP_DISTANCE: float = 120.0

var _elapsed: float = 0.0


func _init() -> void:
	state_name = &"move"
	
	
## 计时归零。本状态只负责「往下压一段距离」，压完就切 attack
func _on_enter() -> void:
	_elapsed = 0.0
	
	
## 减速下压，MOVE_DURATION 秒后切到 attack
## **切换是单向的**：attack 不回到 move，所以 big 出场只有一次压进动作
func _physics_update(delta: float) -> void:
	if _elapsed >= MOVE_DURATION:
		change_state_to(&"attack")
		return
		
	var speed := lerpf(MOVE_SPEED, 0.0, _elapsed / MOVE_DURATION)
	var to_target := enemy_ship.get_target_position() - enemy_ship.global_position
	if to_target.length() > STOP_DISTANCE:
		enemy_ship.global_position += to_target.normalized() * speed * delta
	_elapsed += delta
