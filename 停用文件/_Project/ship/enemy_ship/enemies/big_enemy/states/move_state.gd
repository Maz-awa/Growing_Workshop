extends EnemyState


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
