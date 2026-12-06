extends RaftVisualState
## 默认表现：不做任何动态效果
## 中心图只染模块类型色，亮度恒定——持有中的模块不需要呼吸光之类的反馈，
## 那类效果只在「子弹正在通过」这种真实状态才有意义，而那个信息现在由
## 舱内传递的动画弹提供，模块自身不必再示意


func _init() -> void:
	state_name = &"default"


func _on_enter() -> void:
	pass


func _physics_update(_delta: float) -> void:
	pass