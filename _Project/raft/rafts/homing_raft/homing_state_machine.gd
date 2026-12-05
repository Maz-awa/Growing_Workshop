extends BulletStateMachine
## 追踪子弹的状态机：进入即 homing 状态


const HOMING_STATE := preload("res://_Project/raft/rafts/homing_raft/homing_state.gd")


func _init() -> void:
	initial_state_key = &"homing"
	default_state_scripts = [HOMING_STATE]
