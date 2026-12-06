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

## 连接图是否需要重建
## 拼船阶段每次摆放/拆除只置这个标记，不实际建图——
## 建图要遍历全船格子并做方向匹配，在拼船阶段每放一块都跑一遍毫无意义，
## 反正那期间核心不发射，也没人消费连接。真正进入战斗/试运行时才建一次。
var _links_dirty: bool = true


## 标记连接图失效，下次进战斗时会重建
func mark_links_dirty() -> void:
	_links_dirty = true


## 建立全部舱内连接，进入战斗或开启试运行时调一次
## 规则：A 的某个世界方向出口 + 相邻格 B 在该方向的入口 = 一条 A → B 的连接
## 只有真正接上的方向才建边；没接上的出口在运行时走发射
## 已经建过且布局没变时直接返回，重复调用不产生开销
func build_links() -> void:
	if not _links_dirty:
		return
	_links_dirty = false
	
	_validate_ports()
	
	for raft in grid.values():
		if not is_instance_valid(raft):
			continue
		raft.outputs.clear()
		
	for raft in grid.values():
		if not is_instance_valid(raft):
			continue
			
		for out_dir in raft.get_output_dirs():
			# raft 取自 Dictionary.values()，是 Variant，raft.cell 的类型推不出来
			# 这里必须写显式类型，否则 := 会报「无法推断类型」
			var neighbor_cell: Vector2i = raft.cell + Vector2i(Direction.dir_to_vec2(out_dir))
			var neighbor: Raft = grid.get(neighbor_cell)
			if neighbor == null or not is_instance_valid(neighbor):
				continue
				
			# 相邻木筏必须以反方向接收，才算接上；背对背不算连接
			if not neighbor.can_enter(Direction.opposite(out_dir)):
				continue
				
			raft.outputs[out_dir] = RaftLink.new(raft, out_dir, neighbor)
			
			
## 建图前把显然配错的模块报出来
## 不阻断：接力项目里让模块能放下去、只报警，比直接崩掉更合适
func _validate_ports() -> void:
	for raft in grid.values():
		if not is_instance_valid(raft) or raft.config == null:
			continue
		for message in raft.config.validate_ports():
			push_warning("木筏配置有问题 —— " + message)
			
			
## 清空全部连接，拆改布局前调
func clear_links() -> void:
	for raft in grid.values():
		if is_instance_valid(raft):
			raft.outputs.clear()
	_links_dirty = true


## 按初始布局摆好整条船
## 先 rebuild 把场景里预置的木筏收进表，再生成配置里的
func build_initial_layout() -> void:
	rebuild()
	
	for placement in initial_layout:
		spawn_raft(placement)
		
		
## 取一个放置项对应的木筏场景
## 优先级：放置项显式指定的 scene > 配置自带预制体 > 全局兜底 raft_scene
## 「配置自带预制体」是常态，另两个只在老布局与兜底时用得上
func get_scene_for(p_placement: RaftPlacement) -> PackedScene:
	if p_placement == null:
		return raft_scene
	if p_placement.scene != null:
		return p_placement.scene
	if p_placement.config != null and p_placement.config.prefab_scene != null:
		return p_placement.config.prefab_scene
	return raft_scene
	
	
## 按一条摆放信息生成木筏并登记
func spawn_raft(p_placement: RaftPlacement) -> Raft:
	if p_placement == null:
		return null
		
	var scene := get_scene_for(p_placement)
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
	
	
## 收集场上所有会自动产出的木筏（核心）
func get_cores() -> Array[Raft]:
	var cores: Array[Raft] = []
	
	for raft in grid.values():
		if raft.config != null and raft.config.auto_tick:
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
	# 布局变了，连接图作废。这里只置标记不重建——
	# 拼船阶段每放一块就全船重建一遍完全是浪费，等进战斗时统一建一次
	_links_dirty = true
	raft.outputs.clear()
	
	
## 注销并销毁木筏，返回被删的节点供调用方回收它的配置
func remove_raft(cell: Vector2i) -> Raft:
	var raft: Raft = grid.get(cell)
	if raft == null:
		return null
		
	grid.erase(cell)
	# 被拆的木筏可能还是别人的下游，先断开所有指向它的连接
	_drop_links_to(raft)
	_links_dirty = true
	raft.queue_free()
	return raft
	
	
## 断开所有指向 p_target 的连接，避免下游悬空
func _drop_links_to(p_target: Raft) -> void:
	for raft in grid.values():
		if not is_instance_valid(raft):
			continue
		for out_dir in raft.outputs.keys():
			var link: RaftLink = raft.outputs[out_dir]
			if link != null and link.to == p_target:
				raft.outputs.erase(out_dir)
