class_name Bounds
extends Node2D
## 四面碰撞墙的生成器：给弹射子弹提供确定的反射面
##
## 不把四面墙写死进场景，是因为它们的位置完全由游玩区推导。
## 游玩区是场景里的 PlayArea 节点，玩家一拖就变；墙上一次写死的尺寸必然对不上，
## 结果就是子弹在看不见的地方反弹，或者在看得见的边界外飞出去。
##
## 位置的取法：墙的内表面正好贴在游玩区边界上。
## 游玩区本身有淡蓝边框，玩家看到的框就是子弹反弹的框，两者永远一致。
## 墙的厚度朝外长，不侵占游玩区内部的空间。

## 墙的场景模板：碰撞层 / mask / monitoring / 矩形碰撞体都在场景里设好，
## 打开编辑器就能看到墙长什么样，不用读代码猜
const WALL_SCENE := preload("res://_Project/game/bounds_wall.tscn")

## 墙的厚度，朝游玩区外侧长
const THICKNESS: float = Raft.CELL_SIZE * 2.0

## 生成出来的四面墙，按 UP / RIGHT / DOWN / LEFT 顺序
var _walls: Array[BoundsWall] = []


## 按游玩区世界矩形生成（或重建）四面墙，场景进场时调一次
func build(p_bounds: Rect2) -> void:
	_clear()
	if p_bounds.size.x <= 0.0 or p_bounds.size.y <= 0.0:
		return
		
	var outer := p_bounds.grow(THICKNESS)
	
	# 每条墙都横跨整个游玩区边长，再叠上两侧的厚度形成封闭矩形
	_add_wall(Direction.UP, Rect2(
		Vector2(outer.position.x, outer.position.y),
		Vector2(outer.size.x, THICKNESS)
	))
	_add_wall(Direction.DOWN, Rect2(
		Vector2(outer.position.x, p_bounds.end.y),
		Vector2(outer.size.x, THICKNESS)
	))
	_add_wall(Direction.LEFT, Rect2(
		Vector2(outer.position.x, p_bounds.position.y),
		Vector2(THICKNESS, p_bounds.size.y)
	))
	_add_wall(Direction.RIGHT, Rect2(
		Vector2(p_bounds.end.x, p_bounds.position.y),
		Vector2(THICKNESS, p_bounds.size.y)
	))
	
	
## 摆一面墙：实例化场景，只填位置和尺寸这类由游玩区推导的值
## 结构（Area2D + 矩形碰撞体 + 碰撞层）已在场景里，这里不再重复设置
func _add_wall(p_facing: int, p_rect: Rect2) -> void:
	var wall := WALL_SCENE.instantiate() as BoundsWall
	wall.name = "Wall" + Direction.to_str(p_facing)
	wall.facing = p_facing
	wall.position = p_rect.get_center()
	# 碰撞体是场景里的共享资源，必须复制一份再改尺寸，
	# 否则四面墙共用同一个 Shape2D，最后一面会把前四面一起改掉
	var shape := wall.get_node(^"HitShape") as CollisionShape2D
	shape.shape = (shape.shape as RectangleShape2D).duplicate()
	(shape.shape as RectangleShape2D).size = p_rect.size
	
	add_child(wall)
	_walls.append(wall)
	
	
func _clear() -> void:
	for wall in _walls:
		if is_instance_valid(wall):
			wall.queue_free()
	_walls.clear()