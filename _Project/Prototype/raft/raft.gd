class_name Raft
extends Sprite2D
## 木筏的基类

const CELL_SIZE: float = 40.0
const DEFAULT_CONFIG := preload("res://_Project/Prototype/raft/basic_raft_config.tres")
## 原型阶段的基础贴图，正式美术资源到位后替换
const DEFAULT_TEXTURE := preload("res://_Project/Arts/icon.svg")

## 木筏所使用的配置文件
@export var config: RaftConfig
## 木筏的船体内坐标
@export var cell: Vector2i = Vector2i.ZERO
## 木筏朝向，UP 视作未旋转方向
@export_enum("UP:1", "RIGHT:2", "DOWN:4", "LEFT:8") var raft_rot: int = Direction.UP:
	set(value):
		raft_rot = value
		rotation = _rot_to_angle(value)

## 是否被子弹占用
var is_occupied: bool = false
## 行为状态机，config 没配状态机脚本时为空
var state_machine: RaftStateMachine


func _ready() -> void:
	if config == null:
		config = DEFAULT_CONFIG

	_apply_texture()

	position = Vector2(cell) * CELL_SIZE

	add_to_group(&"raft")

	state_machine = _create_state_machine()


func _physics_process(delta: float) -> void:
	if state_machine != null:
		state_machine.physics_update(delta)


## 返回世界方向下指定的 dir 是否有准入口
func can_enter(world_dir: int) -> bool:
	return Direction.has(_get_world_ports(config.in_ports_mask), world_dir)

## 返回世界方向下指定的 dir 是否有准出口
func can_exit(world_dir: int) -> bool:
	return Direction.has(_get_world_ports(config.out_ports_mask), world_dir)


## 子弹到达此木筏中心点时触发
## 因为全局方向与木筏本地方向的一大堆问题，子类不得直接重写此方法
func on_bullet_reached_center(data: BulletData, in_dir: int) -> BulletCenterResult:
	# 把 in_dir 这个世界方向转成本地方向并丢给 _handle_bullet 获取返回值
	var res := _handle_bullet(data, Direction.dir_rotate(in_dir, raft_rot, true))

	# 把 res 里的本地方向全部转回世界方向
	res.rotate_all(raft_rot)

	return res


## 在 on_bullet_reached_center 内部被调用
## 此函数内的所有涉及的 dir 均为相对木筏的输入方向
## 先走基础端口路由，再交给当前状态补充特殊行为
func _handle_bullet(data:BulletData, in_dir: int) -> BulletCenterResult:
	var res := BulletCenterResult.new()

	_apply_bullet_config(data, res)

	if state_machine != null:
		var current_state := state_machine.get_current_state() as RaftState
		if current_state != null:
			current_state.handle_bullet(data, res, in_dir)

	return res


## 根据木筏的 config 数据配置子弹的 data 数据，并更改 res 的信息
## 如果要覆写此函数，最好在开头调用 super 配置一下默认数据，不然bro鱼脑发力少写东西就老实了
func _apply_bullet_config(data: BulletData, res: BulletCenterResult) -> void:
	res.stay_time = config.stay_time
	res.out_dir = _resolve_out_dir()

	for buff in config.buffs:
		data.buffs.append(buff.duplicate(true))


# ↓ 这玩意是ai写的 ↓
## 解析实际出口：default_out_dir 合法就直接用；
## 不合法时报警，并按 UP → RIGHT → DOWN → LEFT 的顺序回退到准出口里的第一个方向
## 回退仅用于测试期兜底，正式版应改成配置校验
func _resolve_out_dir() -> int:
	var out_dir := config.default_out_dir
	if Direction.has(config.out_ports_mask, out_dir):
		return out_dir

	var fallback := Direction.NONE
	for direction in Direction.DIRECTIONS:
		if Direction.has(config.out_ports_mask, direction):
			fallback = direction
			break

	push_warning("木筏 %s：默认出口 %s 不在准出口 %s 里，已回退为 %s" % [
		name,
		Direction.to_str(out_dir),
		Direction.to_str(config.out_ports_mask),
		Direction.to_str(fallback),
	])
	return fallback


## 获得考虑了木筏旋转的端口 mask
## 我只是觉得这么封装一下很好看而已（
func _get_world_ports(ports_mask: int) -> int:
	return Direction.mask_rotate(ports_mask, raft_rot)


## 把朝向换成贴图旋转角度，UP 为 0
func _rot_to_angle(p_rot: int) -> float:
	match p_rot:
		Direction.RIGHT:
			return PI * 0.5
		Direction.DOWN:
			return PI
		Direction.LEFT:
			return PI * 1.5
	return 0.0


## 按「config 贴图 > 场景直配贴图 > 默认贴图」的优先级选贴图，并缩放到格子大小
func _apply_texture() -> void:
	if config.texture != null:
		texture = config.texture
	elif texture == null:
		texture = DEFAULT_TEXTURE

	if texture == null:
		return

	var texture_size := texture.get_size()
	var longest := maxf(texture_size.x, texture_size.y)
	if longest > 0.0:
		scale = Vector2.ONE * (CELL_SIZE / longest)


## 按 config 创建行为状态机；没配状态机脚本时返回空，木筏只做基础端口路由
func _create_state_machine() -> RaftStateMachine:
	if config == null or config.state_machine_script == null:
		return null

	var machine := config.state_machine_script.new() as RaftStateMachine
	if machine == null:
		push_error("RaftConfig.state_machine_script 不是 RaftStateMachine 的子类")
		return null

	machine.raft = self
	machine.initial_state_key = config.initial_state_key

	if config.states_dir_path != "":
		machine.states_dir_path = config.states_dir_path

	machine.register_states_from_dir()
	machine.on_enter()

	if machine.initial_state_key != &"":
		machine.change_state_by_key(machine.initial_state_key)

	return machine
