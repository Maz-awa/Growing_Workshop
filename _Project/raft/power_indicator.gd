class_name PowerIndicator
extends Node2D
## 模块的供电指示层：无电时整块压暗，右上角点一个状态灯
##
## 为什么单独一个子节点而不是画在 Raft._draw() 里：
## 父节点自绘在子节点（Body/Center）之下，压暗盖不住贴图；
## 这个节点 z_index 比 Center（10）高，才绘在模块最上层。
## 颜色状态：
##   绿色 = 耗电模块已通电；红色 = 断电（没接线 / 线路没接到发电机 / 过载）
##   黄色 = 发电机（自身永远有电）
## 背包槽 / 拖拽预览里的实例默认 powered=true，不压暗。

var raft: Raft


func _draw() -> void:
	if raft == null or raft.config == null:
		return
	if not is_instance_valid(raft):
		return
	var half := Vector2(raft.get_size()) * Raft.CELL_SIZE * 0.5
	if not raft.operates():
		draw_rect(Rect2(-half, half * 2.0), Color(0.02, 0.03, 0.06, 0.55))
	var dot := Vector2(half.x - 3.0, -half.y + 3.0)
	var color := Color(0.35, 1.0, 0.5, 0.95)
	if raft.config.is_generator:
		color = Color(1.0, 0.86, 0.25, 1.0)
	elif not raft.operates():
		color = Color(1.0, 0.3, 0.3, 0.95)
	draw_circle(dot, 2.4, color)
