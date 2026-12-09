class_name WaveStateMachine
extends StateMachine
## 波次行为状态机
## 和 EnemyStateMachine / RaftStateMachine 同构：管注册和注入，具体行为写在状态里

var manager: EnemyManager
var wave: EnemyWaveConfig


## 只接受波次状态
func can_handle(next: State) -> bool:
	return next is WaveState
	
	
func _setup_state(state: State) -> bool:
	var wave_state := state as WaveState
	if wave_state == null or manager == null or wave == null:
		return false
	wave_state.manager = manager
	wave_state.wave = wave
	return true
