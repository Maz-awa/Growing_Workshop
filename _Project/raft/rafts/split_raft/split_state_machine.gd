extends RaftStateMachine
## 分裂木筏的状态机：进入即 split 状态


const SPLIT_STATE := preload("res://_Project/raft/rafts/split_raft/split_state.gd")


func _init() -> void:
	initial_state_key = &"split"
	default_state_scripts = [SPLIT_STATE]
