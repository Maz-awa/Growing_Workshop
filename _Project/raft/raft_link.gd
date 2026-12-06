class_name RaftLink
extends RefCounted
## 一条舱内连接：从某块木筏的某个出口，指向相邻木筏的入口
## 进入战斗时建好一次，运行期只读，不再逐帧查格子、判端口


## 上游木筏
var from: Raft
## 上游的世界方向出口
var out_dir: int
## 下游木筏
var to: Raft


func _init(p_from: Raft = null, p_out_dir: int = Direction.NONE, p_to: Raft = null) -> void:
	from = p_from
	out_dir = p_out_dir
	to = p_to


## 把数据交给下游。走的是下游木筏的公开入口，一条连接只认这一个方法
## 下游为空（连接失效）时返回 false，调用方据此改走发射
func deliver(p_data: BulletData, p_in_dir: int) -> bool:
	if not is_instance_valid(to):
		return false
	to.receive_bullet(p_data, p_in_dir)
	return true


## 下游木筏的格子，动画用它算终点
func get_target_cell() -> Vector2i:
	return to.cell if is_instance_valid(to) else Vector2i.ZERO