extends GameState
## 战斗阶段桥接：加载 battle.tscn，场景结束时转组装
## 战斗逻辑全在 BattleScene 里，这里只管进出

var _scene: StageScene


func _init() -> void:
	state_name = &"battle"
	
	
func _on_enter() -> void:
	_scene = sandbox.load_stage(&"battle")
	
	
func _on_exit() -> void:
	_scene = null