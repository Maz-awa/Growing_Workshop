class_name RaftState
extends State
## 木筏行为状态基类

var raft: Raft


## 一块木筏收到一颗数据后，决定它去哪
## 这是有行为脚本的模块对弹药的唯一处理入口：改数值 / 换类型 / 选出口 / 攒发都在这里做
## 不调 raft._send() 也不开火，就是吸收（炮台充能、能量盾回盾）
## 基类默认行为：按所有出口各送一份
func output(data: BulletData, _in_dir: int) -> void:
	raft._send_all(data)


## 某个世界输入方向下，行为内部还存着多少颗弹药（融合器这类分口存储）
func get_stored_ammo_count_for_input(_p_world_in_dir: int) -> int:
	return 0


## 充能类模块的能量上限；0 表示没有能量上限
func get_energy_capacity() -> float:
	return 0.0


## 是否带储能池（用于“充能模块获得能量 +50%”）；
## 有容量上限的模块默认算；无上限但内部存能量的模块在子类覆盖
func has_energy_storage() -> bool:
	return get_energy_capacity() > 0.0


## 能量是否已到上限
func is_energy_full() -> bool:
	var capacity := get_energy_capacity()
	if capacity <= 0.0:
		return false
	return get_heirloom_energy() >= capacity - 0.0001


## 行为内部的弹药存储是否已满（导弹装填架、反转/五芒的待发队列等）
func is_ammo_storage_full() -> bool:
	return false


## 半永动机/时间加速器：提前推进本模块自己的内部冷却
func advance_cooldown(_p_seconds: float) -> void:
	pass


## 外部送入弹药前统一检查：能量满或内部弹药满都拒绝新弹药
## 只检查接收前状态；尚未满时收到的一颗弹药可以把它推过上限，之后才会拒绝
func is_storage_full() -> bool:
	return is_energy_full() or is_ammo_storage_full()


## 模块当前可用于“第一类永动机”的储能；没有储能池的模块返回 0
func get_heirloom_energy() -> float:
	return 0.0


## “生物发电电池”等外部加能量入口：有储能池的模块在子类里覆盖；
## 加能量必须走各模块自己的充能/转发数逻辑，不能只改一个不消费的变量
func add_heirloom_energy(_p_amount: float) -> void:
	pass