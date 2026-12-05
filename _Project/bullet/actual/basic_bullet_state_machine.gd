extends BulletStateMachine


const STRAIGHT_STATE := preload("res://_Project/bullet/actual/basic_bullet_state.gd")


func _init() -> void:
	initial_state_key = &"straight"
	default_state_scripts = [STRAIGHT_STATE]
