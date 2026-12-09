extends BulletState


func _init() -> void:
	state_name = &"straight"
	
	
func _physics_update(delta: float) -> void:
	bullet.move_straight(delta)
