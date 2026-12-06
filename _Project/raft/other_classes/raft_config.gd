class_name RaftConfig
extends Resource
## 木筏的配置文件


## 显示名，拼船候选池里用
@export var display_name: String = ""
## 四个方向的端口类型
## key 用 Direction 的 dir 值（1/2/4/8），value 用 PortKind 的三态
## 本地方向：未旋转时 UP 是木筏的「上」，运行时由 Raft 换算成世界方向
@export var ports: Dictionary = {}
## 子弹默认出口，本地方向。只在该方向确实配成 OUTPUT 时生效
@export_enum("UP:1", "RIGHT:2", "DOWN:4", "LEFT:8") var default_out_dir: int = Direction.UP

## 自动节拍间隔，单位为秒
## auto_tick 为 true 时每 run_interval 秒主动产出一次；false 时只被动响应输入
## 一次输出若耗时超过该间隔，下一拍钳制到本拍结束，不排队堆积
@export var run_interval: float = 0.5
## 是否按 run_interval 自动触发。核心为 true，被动模块为 false
@export var auto_tick: bool = false

## 经过这块木筏时给弹药加的能量增量，可负；既加伤害也加可吸收的能量
## **当前没有模块使用**：增益类模块已全部改成下面的倍率字段，
## 留作以后若要再加「纯加算」流派时的现成入口
@export var energy_delta: float = 0.0
## 经过这块木筏时给弹药加的破甲增量，可负
## **当前没有模块使用**，同 energy_delta
@export var armor_break_delta: float = 0.0
## 经过这块木筏时把弹药伤害**乘**上这个倍率，1.0 表示不变
## 用倍率而不是加算：加算在基础值低时会显得极强（+0.4 等于翻四成），
## 基础值高时又几乎无效；倍率在任何基数下的手感都一致，也不容易数值膨胀
@export var energy_ratio: float = 1.0
## 经过这块木筏时把弹药破甲**乘**上这个倍率，1.0 表示不变
@export var armor_break_ratio: float = 1.0
## 经过这块木筏时把弹药**速度**乘上这个倍率，1.0 表示不变
## 纯数值模块用它表达代价（比如破甲弹打得更慢），不需要另造 BulletType——
## 类型只承载「怎么飞」的行为逻辑，只改数据的模块套类型没有意义
@export var speed_ratio: float = 1.0
## 经过这块木筏时给弹药加的弹丸数量，可负
## 发射时按这个数散射，并同步把伤害按比例切分（见 BulletManager.SCATTER_DAMAGE_BONUS）
@export var pellet_count_delta: int = 0
## 经过这块木筏时给弹药加的弹射次数，可负
## 弹射发生在命中之后，命中墙或敌船时按法线反射（见 Bullet._handle_ricochet）
@export var ricochet_delta: int = 0
## 子弹经过这块木筏后要换成的类型，留空表示不改变类型
@export var bullet_type: BulletType

## 木筏整体的颜色调制，只作用于中心图（Center），背景与端口不受影响
@export var modulate: Color = Color.WHITE

## 模块预制体，指向 _Project/raft/prefabs/ 下对应的场景
## 外观（背景贴图、中心贴图）放在预制体里由美术改，配置只管逻辑
@export var prefab_scene: PackedScene
## 中心盖板贴图，留空则用预制体自带的
@export var center_texture: Texture2D
## 表现状态脚本，为空时用默认的占用闪烁
@export var visual_state_script: Script
## 行为脚本，State 子类（状态机或单个状态）；为空表示只做基础端口路由
@export var behavior_script: Script
## behavior_script 是状态机时，要注册的子状态脚本；为空则用状态机内部的默认
@export var state_scripts: Array[Script] = []


## 本地方向下这个端口是什么类型
## 没配的方向一律当 NONE，避免「两张 mask 都没写」时被误判成入口
func get_port_kind(p_local_dir: int) -> int:
	var raw: Variant = ports.get(p_local_dir)
	if raw is int:
		var kind := raw as int
		if PortKind.is_valid(kind):
			return kind
	return PortKind.NONE


## 所有本地方向里指定类型的端口
func get_dirs_of_kind(p_kind: int) -> Array[int]:
	var result: Array[int] = []
	for dir in Direction.DIRECTIONS:
		if get_port_kind(dir) == p_kind:
			result.append(dir)
	return result


## 默认出口是否真的配成了 OUTPUT。没配成的默认出口是无效配置，取出口时要回退
func is_default_out_valid() -> bool:
	return get_port_kind(default_out_dir) == PortKind.OUTPUT


## 校验端口配置是否说得通，返回问题描述列表，空数组表示没问题
## 只做配置层面的粗筛（有没有口），真正的连通性
## （能不能从核心走到这块）由放置时的端口链校验负责
func validate_ports() -> Array[String]:
	var errors: Array[String] = []
	var ins := get_dirs_of_kind(PortKind.INPUT).size()
	var outs := get_dirs_of_kind(PortKind.OUTPUT).size()
	
	# 只查「一个口都没有」这一种。有口就无法判断对错：
	# 核心只有出口、吸收模块（炮台/能量盾）只有入口，两者都是合法配置
	if ins == 0 and outs == 0:
		errors.append("%s：四个方向全是 NONE，永远无法接入船体" % display_name)
		
	return errors