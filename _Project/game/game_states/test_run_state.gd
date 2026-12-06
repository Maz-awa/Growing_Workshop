extends GameState
## 试运行阶段桥接：加载 test_run.tscn，退出回组装
## 只验证发射表现，不改任何数据、不写存档

var _scene: StageScene


func _init() -> void:
	state_name = &"test_run"
	
	
func _on_enter() -> void:
	_scene = sandbox.load_stage(&"test_run")
	
	
func _on_exit() -> void:
	_scene = null