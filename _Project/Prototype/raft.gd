class_name Raft
extends Node2D

const CELL_SIZE := 124

## 木筏坐标
@export var cell: Vector2i = Vector2i.ZERO
## 允许子弹进出的端口的位掩码
@export_flags("UP", "RIGHT", "DOWN", "LEFT") var ports_mask: int = Direction.ALL
## 木筏朝向，UP 视作未旋转方向
@export_enum("UP:1", "RIGHT:2", "DOWN:4", "LEFT:8") var raft_rot: int = Direction.UP
## 子弹的默认出口
## 后面可能要改逻辑，但就先这么写着吧
@export_enum("UP:1", "RIGHT:2", "DOWN:4", "LEFT:8") var out_dir: int = Direction.UP


func _ready() -> void:
	position = Vector2(cell) * CELL_SIZE
	add_to_group(&"raft")


## 返回世界方向下指定的方向是否有端口
func has_port(dir: int) -> bool:
	return Direction.has(_get_world_ports(), dir)


## 子弹到达此木筏中心点时触发
func on_bullet_reached_center(_in_dir: int) -> Dictionary:
	var world_out_dir := Direction.dir_rotate(out_dir, raft_rot)
	print(Direction.to_str(world_out_dir))
	assert(has_port(world_out_dir), "木筏 %s 的出口没有对应端口" % name)	# 从ds那抄的
	return {
		&"is_passable": true,
		&"out_dir": world_out_dir,
	}


## 获得考虑了木筏旋转的端口 mask
## 我只是觉得这么封装一下很好看而已（
func _get_world_ports() -> int:
	print(Direction.to_str(Direction.mask_rotate(ports_mask, raft_rot)))
	return Direction.mask_rotate(ports_mask, raft_rot)
