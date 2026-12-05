class_name RaftManager
extends Node2D
## 木筏的登记与查询，木筏的增删都走这里
## 其他节点不要再自己维护格子表，要查木筏就调这里的方法

## 默认木筏场景，RaftPlacement 没指定 scene 时用它
@export var raft_scene: PackedScene
## 初始船体布局，按顺序生成
@export var initial_layout: Array[RaftPlacement] = []

## 格子坐标 -> 木筏节点
var grid: Dictionary[Vector2i, Raft] = {}


## 按初始布局摆好整条船
## 先 rebuild 把场景里预置的木筏收进表，再生成配置里的
func build_initial_layout() -> void:
	rebuild()
	
	for placement in initial_layout:
		spawn_raft(placement)
		
		
## 按一条摆放信息生成木筏并登记
func spawn_raft(p_placement: RaftPlacement) -> Raft:
	if p_placement == null:
		return null
		
	var scene := p_placement.scene if p_placement.scene != null else raft_scene
	if scene == null:
		push_error("RaftManager 没有配置木筏场景")
		return null
		
	var raft := scene.instantiate() as Raft
	if raft == null:
		push_error("木筏场景的根节点不是 Raft")
		return null
		
	if p_placement.config != null:
		raft.config = p_placement.config
	raft.raft_rot = p_placement.raft_rot
	
	place_raft(raft, p_placement.cell)
	
	return raft
	
	
## 收集场上所有核心木筏
func get_cores() -> Array[Raft]:
	var cores: Array[Raft] = []
	
	for raft in grid.values():
		if raft.config != null and raft.config.is_core:
			cores.append(raft)
			
	return cores
	
	
## 从自己的子树里重建格子表
func rebuild() -> void:
	grid.clear()
	
	for child in get_children():
		if child is Raft:
			grid[child.cell] = child
			
			
func get_raft(cell: Vector2i) -> Raft:
	return grid.get(cell)
	
	
func has_raft(cell: Vector2i) -> bool:
	return grid.has(cell)
	
	
## 登记木筏并挂到自己下面
## 进树后 Raft._ready 会自己按 cell 摆位置
func place_raft(raft: Raft, cell: Vector2i) -> void:
	raft.cell = cell
	add_child(raft)
	# owner 指向船根，木筏里的 % 唯名访问才能解析到 BulletManager 等节点
	raft.owner = get_parent()
	grid[cell] = raft
	
	
## 注销并销毁木筏，返回被删的节点供调用方回收它的配置
func remove_raft(cell: Vector2i) -> Raft:
	var raft: Raft = grid.get(cell)
	if raft == null:
		return null
		
	grid.erase(cell)
	raft.queue_free()
	return raft
