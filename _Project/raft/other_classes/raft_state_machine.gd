class_name RaftStateMachine
extends StateMachine
## 木筏行为状态机
## 每个木筏实例各持有一份，状态实例不跨木筏共享

var raft: Raft


## 只接受木筏状态
func can_handle(next: State) -> bool:
	return next is RaftState
	
	
func _setup_state(state: State) -> bool:
	var raft_state := state as RaftState
	if raft_state == null or raft == null:
		return false
	raft_state.raft = raft
	return true
