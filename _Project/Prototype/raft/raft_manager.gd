class_name RaftManager
extends Node2D
## 木筏的登记与查询，木筏的增删都走这里
## 其他节点不要再自己维护格子表，要查木筏就调这里的方法

## 格子坐标 -> 木筏节点
var grid: Dictionary[Vector2i, Raft] = {}


## 从宿主船的子树里重建格子表
## 用宿主船的子节点而不是全场景扫组，避免两条船同时在场时互相串
func rebuild() -> void:
	grid.clear()
	for child in get_parent().get_children():
		if child is Raft:
			grid[child.cell] = child


func get_raft(cell: Vector2i) -> Raft:
	return grid.get(cell)


func has_raft(cell: Vector2i) -> bool:
	return grid.has(cell)


## 登记木筏并挂到宿主船下
## 进树后 Raft._ready 会自己按 cell 摆位置
func place_raft(raft: Raft, cell: Vector2i) -> void:
	raft.cell = cell
	get_parent().add_child(raft)
	# 动态节点默认 owner 为空，% 唯名访问会解析不到，这里补上
	raft.owner = get_parent()
	grid[cell] = raft


func remove_raft(cell: Vector2i) -> void:
	var raft: Raft = grid.get(cell)
	if raft == null:
		return

	grid.erase(cell)
	raft.queue_free()
