extends BulletState
## 直线飞行，沿发射方向一直前进


func _init() -> void:
	state_name = &"straight"


func _physics_update(delta: float) -> void:
	bullet.move_straight(delta)
