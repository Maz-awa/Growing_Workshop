extends EnemyState


const MOVE_SPEED: float = 200.0
const MOVE_DURATION: float = 2.5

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
	enemy_ship.global_position.y += speed * delta
	_elapsed += delta
