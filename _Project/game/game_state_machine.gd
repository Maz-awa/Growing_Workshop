class_name GameStateMachine
extends StateMachine
## 游戏阶段状态机，管理战斗、拼船之间的切换

var sandbox: Sandbox


func _init() -> void:
	# 启动固定进组装界面：存档只在进组装时写，档本身就等价于「站在组装界面」
	initial_state_key = &"build"
	
	
## 只接受游戏阶段状态
func can_handle(next: State) -> bool:
	return next is GameState
	
	
func _setup_state(state: State) -> bool:
	var game_state := state as GameState
	if game_state == null or sandbox == null:
		return false
	game_state.sandbox = sandbox
	return true
