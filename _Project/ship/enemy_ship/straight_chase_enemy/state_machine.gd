extends EnemyStateMachine
## 状态从同级 states/ 目录自动注册，路径由基类按本脚本位置推算

func _init() -> void:
	initial_state_key = &"chase"
