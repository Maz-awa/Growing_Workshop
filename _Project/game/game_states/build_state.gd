extends GameState
## 组装阶段桥接：加载 build.tscn
## 不在这里写存档——存档改由场景里的「下一关」按钮触发，
## 语义是「玩家确认出战才落盘」，进组装本身不算数

var _scene: StageScene


func _init() -> void:
	state_name = &"build"
	
	
func _on_enter() -> void:
	_scene = sandbox.load_stage(&"build")
	
	
func _on_exit() -> void:
	_scene = null