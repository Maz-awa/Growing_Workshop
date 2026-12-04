extends GameState
## 战斗阶段：核心开火，清完敌人后按确认键进入拼船


func _init() -> void:
	state_name = &"battle"


func _on_enter() -> void:
	sandbox.core_raft.is_firing = true
	print("[阶段] 进入战斗")


func _on_exit() -> void:
	sandbox.core_raft.is_firing = false


func _physics_update(_delta: float) -> void:
	# 原型阶段先用按键切阶段，等 EnemyManager 做完再改成"清完波次自动切"
	if Input.is_action_just_pressed(&"ui_accept"):
		change_state_to(&"build")
