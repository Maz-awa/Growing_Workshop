extends BulletStateMachine
## 默认直线子弹的状态机：进入即 straight 状态


const STRAIGHT_STATE := preload("res://_Project/bullet/actual/basic_bullet_state.gd")


func _init() -> void:
	initial_state_key = &"straight"
	default_state_scripts = [STRAIGHT_STATE]
