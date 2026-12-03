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


## 返回世界方向下指定的 dir 是否有端口
func has_port(dir: int) -> bool:
	return Direction.has(_get_world_ports(), dir)


## 子弹到达此木筏中心点时触发
## 因为全局方向与木筏本地方向的一大堆问题，子类不得直接重写此方法
## 若想在子类中更改子弹到达中心时的行为，请覆写 _handle_bullet 函数
func on_bullet_reached_center(data: BulletData, in_dir: int) -> BulletCenterResult:
	# 把 in_dir 这个世界方向转成本地方向并丢给 _handle_bullet 获取返回值
	var res := _handle_bullet(data, Direction.dir_rotate(in_dir, raft_rot, true))
	
	# 把 res 里的本地方向全部转回世界方向
	res.rotate_all(raft_rot)

	return res


## 获得考虑了木筏旋转的端口 mask
## 我只是觉得这么封装一下很好看而已（
func _get_world_ports() -> int:
	return Direction.mask_rotate(ports_mask, raft_rot)


## 在 on_bullet_reached_center 内部被调用
## 此函数内的所有涉及的 dir 均为相对木筏的输入方向
## 子类可以通过覆写此函数、更改返回的 BulletCenterResult 属性更改木筏对子弹的行为
func _handle_bullet(_data:BulletData, _in_dir: int) -> BulletCenterResult:
	var res := BulletCenterResult.new()
	
	res.stay_time = 1.0
	res.out_dir = out_dir
	assert(has_port(Direction.dir_rotate(out_dir, raft_rot)), "木筏 %s 的出口没有对应端口" % name)
	
	return res
