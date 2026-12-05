class_name RaftVisualState
extends State
## 木筏表现状态基类
## 不走 StateMachine：Raft 直接持有一个实例，每帧调 physics_update
## 需要换表现时由 Raft 自己换实例，不涉及子状态切换


var raft: Raft
