class_name ResearchTreeCanvas
extends Control
## 科研树的连线层：只负责画父支点 → 子支点的连线。
## 节点本身是上层 Button，这样点击、悬停和禁用状态都直接复用按钮控件，
## 不需要自己做坐标命中判定。

var _edges: Array[Dictionary] = []


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func set_edges(p_edges: Array[Dictionary]) -> void:
	_edges = p_edges
	queue_redraw()


func _draw() -> void:
	for entry in _edges:
		var a: Vector2 = entry.get("a", Vector2.ZERO)
		var b: Vector2 = entry.get("b", Vector2.ZERO)
		var color: Color = entry.get("color", Color(0.45, 0.55, 0.75, 0.9))
		draw_line(a, b, color, 3.0, true)