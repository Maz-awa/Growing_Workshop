class_name WaveStateMachine
extends StateMachine
## 波次行为状态机
## 和 EnemyStateMachine / RaftStateMachine 同构：管注册和注入，具体行为写在状态里

var manager: EnemyManager
var wave: EnemyWaveConfig


## 只接受波次状态
func can_handle(next: State) -> bool:
	return next is WaveState
	
	
## 注入管理器与波次资源。**两者缺一就拒绝注册**：状态里拿空引用时
## 报错点在 spwan/notify 那种深处，看不出是注册阶段漏了注入
func _setup_state(state: State) -> bool:
	var wave_state := state as WaveState
	if wave_state == null or manager == null or wave == null:
		return false
	wave_state.manager = manager
	wave_state.wave = wave
	return true
