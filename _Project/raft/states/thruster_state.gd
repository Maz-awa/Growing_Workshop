class_name ThrusterState
extends RaftState
## 所有推进器的基类。子类只填数据，不覆写任何逻辑
##
## 新移动系统：推进器不再按各自按键产生方向推力，而是统一提供速度加成；
## 其能量由 PlayerShip 的 WASD 移动统一消耗
##
## **喷口不是端口**：绝不能写进 `ports`，`validate_ports()` 会拦 `nozzle_face` 那侧

## 喷口朝向（**本地方向**，不是世界方向）。有且只有一个，推力方向是它的反方向
## 由具体模块决定，不在这里写死
var nozzle_face: int = Direction.DOWN

## 满推力。单位与质量/速度同一套（像素/秒²），具体数值见方案 21.16
var thrust_power: float = 120.0

## 满推时每秒消耗多少能量
var energy_burn_per_sec: float = 2.0

## 储能上限。防止囤一堆弹药后无限加速
const ENERGY_CAP: float = 8.0

## 一份弹药折算多少能量
const ENERGY_PER_BULLET: float = 1.0

## 当前能量
var energy: float = 0.0

## 本帧推力占比 [0,1]。能量足时 1.0，见底时按比例衰减
var _thrust_ratio: float = 0.0

## 绑定的动作名。空 = 未配置（界面画红框，见 21.6）
## 属于实例不属于 RaftConfig：同类推进器共用一份 .tres，
## 写进配置等于「所有小推进器强制同一个键」
var key_action: StringName = &""


## 充能上限：推进器储能上限
func get_energy_capacity() -> float:
	return ENERGY_CAP


func is_energy_full() -> bool:
	return energy >= ENERGY_CAP - 0.0001


## 弹药传入时调用，由 Raft.receive_bullet() 分发，**不进 inbox**
##
## 按 p_data.energy 折算而不是「一颗算一份」：上游把能量叠大了，
## 推进器也该烧得久，否则强化模块对推进器毫无意义——
## 而「给推进器喂强化弹」正是玩家会去试的联动
func absorb(p_data: BulletData) -> void:
	var gain := p_data.get_absorbed_energy() * ENERGY_PER_BULLET \
		* RunBuffs.stored_energy_gain_multiplier()
	# 接收前未满的这颗弹药允许把能量推过上限；之后 is_energy_full 会拒绝新弹药
	energy += gain


## 由 PlayerShip 的 WASD 移动统一调用：有移动输入且还有能量时燃烧燃料
## 返回 0~1 的出力占比，供喷焰显示和速度加成使用
func consume_movement(delta: float, p_ratio: float) -> float:
	if p_ratio <= 0.0 or energy <= 0.0:
		_thrust_ratio = 0.0
		return 0.0
	var want := energy_burn_per_sec * p_ratio * delta
	var used := minf(energy, want)
	energy -= used
	_thrust_ratio = used / maxf(want, 0.0001)
	return _thrust_ratio


## 本帧是否真的在出力。语义是「现在这一帧」，不是「这一拍还剩多少秒」
func is_burning() -> bool:
	return _thrust_ratio > 0.0


func get_thrust_ratio() -> float:
	return _thrust_ratio


## 推力向量（**局部**）。大小 = 满推力，方向已含在向量里
## 上层的 f.x * r.y - f.y * r.x 可以直接用，不用再乘方向
func get_thrust_local() -> Vector2:
	return Vector2(Direction.dir_to_vec2(get_thrust_local_dir())) * thrust_power


## 推力方向 = 喷口的反方向。喷口朝后，推力朝前
func get_thrust_local_dir() -> int:
	return Direction.opposite(nozzle_face)


## 模块中心在 **RaftManager 局部坐标系**里的位置，给力矩算力臂用
##
## **直接用 `get_center()`，不要再做任何旋转**。这是本节最容易多转一次的地方：
##
## - `get_center()` 返回的是**网格坐标**，而且它内部已经调过 `rotated_size()`，
##   2×1 转 90° 后返回的是 1×2 包围盒的中心——**这就是模块在 RaftManager 空间里的
##   真实中心点**，与 `ship_centroid` 同一量纲，相减即力臂。
## - 那个 .rotated(raft.rotation) 看着很合理（"Raft 节点转了，坐标也得跟着转"），
##   实际是**重复旋转**：`Raft.position` 本身就等于 `get_center()`，
##   拿两者相减再转一次，得到的是零向量或错位的点，**且不报错**。
## - 与 `get_nozzle_local_pos()` 的差别在于**量纲**：那边返回的是给 `_draw()` 与子节点
##   用的像素偏移（活在已旋转的本地空间）；这边返回的是网格坐标（世界量）。
##   一个要转、一个不要转，正好相反，别抄
func get_pivot_local() -> Vector2:
	if raft == null:
		return Vector2.ZERO
	return raft.get_center()


func is_key_pressed() -> bool:
	# 双条件：动作名非空 **且** 动作真在 InputMap 里。
	# 只判非空会漏掉「动作被删了但字段还在」，表现是「配了却按不动」，
	# 与「压根没配」症状一样，极难查
	if key_action == &"" or not InputMap.has_action(key_action):
		return false
	return Input.is_action_pressed(key_action)


## 喷口的本地像素坐标（相对模块中心）。只服务表现，不进物理
## 力臂一律用模块中心：二维推力沿法线，作用点沿这条线移动不改变 τ
func get_nozzle_local_pos() -> Vector2:
	# **这里禁止过 Raft.rotated_size()**，与工程全局约定相反的特例：
	# Raft 节点自己带着 rotation（由 raft_rot 设进去），_draw() 与全部子节点
	# 都活在**未旋转**的本地空间里，旋转由节点承担。这里再乘一次旋转，
	# 2×2 转 90 度后喷口会跑到相邻那条边去，且不报错。
	# get_center() 之所以过 rotated_size，是因为它算的是 cell 网格坐标（世界量），
	# 量纲不同，别抄
	var half := Vector2(raft.get_size()) * Raft.CELL_SIZE * 0.5
	match nozzle_face:
		Direction.UP:    return Vector2(0.0, -half.y)
		Direction.DOWN:  return Vector2(0.0, half.y)
		Direction.LEFT:  return Vector2(-half.x, 0.0)
		Direction.RIGHT: return Vector2(half.x, 0.0)
	return Vector2.ZERO