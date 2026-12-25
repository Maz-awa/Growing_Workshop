class_name RaftConfig
extends Resource
## 木筏的配置文件


## 显示名，拼船候选池里用
@export var display_name: String = ""
#等級,决定多高等级的商店可以刷出
@export var level: int = 1
## 商店分类。取值见 ShopPanel.CATEGORIES（「武器」「功能」「护盾」「推进」）；
## 留空或写错时商店统一归到「功能」
@export var category: String = ""
## 商店里的一行说明，写「这个东西做什么」，不写数值表（数值看 price / 尺寸）
@export var description: String = ""
## 尺寸，单边 1..5。锚点是旋转后包围盒的左上格（见 Raft.cell）
## 占多格不会放大产量：外圈面段数随尺寸反而摊薄（5×5 是 20 段 / 25 格 = 0.8 段每格，
## 1×1 是 4 段 / 1 格 = 4 段每格），所以大模块换来的是「省掉内部咬合」和
## 「一次处理多条路径」，不是更多出口。要放大产量请调 energy_ratio
@export var size: Vector2i = Vector2i.ONE
## 安装数量上限：同种模块在整条船上最多能装几块；0 = 不限
## 超级武器为 1（不能靠叠 4 个再生力场赖着不死）
@export var max_install: int = 0
## 四个方向的端口类型
## key 用 Direction 的 dir 值（1/2/4/8），value 有两种形态：
##   int   —— 该方向**所有面段**都是这个 kind（现有模块全是这种，无需改动）
##   Array —— 逐面段配置，长度不足的部分按 NONE 补齐
## 例：size = (2,1) 时 UP 边有两个面段，想只让左边那个出弹就写 [2, 0]
## 本地方向：未旋转时 UP 是木筏的「上」，运行时由 Raft 换算成世界方向
## 武器类模块（can_fire = true）**不留输出端**（第十六次改动）：弹药进武器就地开火，
## 不再沿出口传给下游；只有输入口让它照样能接在弹药链末端
@export var ports: Dictionary = {}

## 逻辑节拍，单位为秒
## 管「链路内部」的进出：模块多久往上下游动一次数据
## auto_tick 为 true 时每 run_interval 秒主动产出一拍；false 时只被动响应输入
## 一次输出若耗时超过该间隔，下一拍钳制到本拍结束，不排队堆积
## 默认 0.5 是全局统一的逻辑节拍，个别模块可在自己的 tres 里覆盖
@export var run_interval: float = 0.5
## 发射节拍，单位为秒
## 管「真正射出船体」的真实子弹多久能出一发，与链路内部的流动速度无关
## 链内可以按 run_interval 快速流动，但出口这一关按 fire_interval 限流，
## 所以加大逻辑节拍的频率不会让实际射速跟着涨
## 未到点的弹药直接作废，不压着等：压着等会让出手时机越拖越远
@export var fire_interval: float = 1.0
## 是否按 run_interval 自动触发。主动产出的模块为 true，纯被动为中转模块为 false
## 注意：它只管「要不要自己定时输出」，**不再等于「是否核心」**
@export var auto_tick: bool = false
## 是否为船体核心。连通性搜索的根、存档排除、不可拿起/拆除都判这个字段
## 必须与 auto_tick 分开：分裂模块也会自己定时输出（auto_tick = true），
## 但它依然是玩家可拆可存的普通模块，不能跟着核心一起被排除掉
@export var is_core: bool = false
## 能否**新建**弹药。核心与聚能模块为 true，其余一律 false
## 必须与 auto_tick 分开：分裂这类模块也定时输出（auto_tick = true），
## 但它们只是把上游给的弹药排出去，自己不造弹。合并字段会让它们凭空多出产量
## 也必须与 is_core 分开：聚能模块要造弹，但它是可拆可存的普通模块
@export var generates_ammo: bool = false

## 是否允许把弹药**射出船体**（变成真实子弹）。只有武器类模块为 true：
## 普通 / 电磁炮 / 重炮 / 导弹 / 霰弹 / 弹射（全部 6 个武器，现在都是自己开火）；
## 其余模块一律只做链内传递
##
## **核心不算武器**：初始船只有一块核心，开局不该有任何子弹飞出来。
## 这一条是「有没有枪」的判定；「场上有没有敌人」「炮塔对准没」「冷却到没到」
## 是另外几道门，都在 `Raft._begin_launch()` / `fire_turret()` 里收口
@export var can_fire: bool = false

## 有没有炮塔（底座之上可旋转的部件）。
## 全部 6 个武器类模块为 true，且都会自己朝目标开火
## （普通 / 电磁炮单发、霰弹散 2 颗、弹射加 1 次弹射、重炮攒 5 点打一发、导弹逐发装填）。
## 炮塔朝向独立于底座朝向：自动朝最近敌人，航行中按住鼠标左键改为朝鼠标
## （见 `Raft._tick_turret()` / `Raft.fire_turret()`）
@export var has_turret: bool = false
## 炮塔转速（弧度/秒）。越大转得越快；0 表示不转（朝向停在原处）
## 每个武器可在自己的 tres 里覆盖：导弹最慢（2.0）、重炮 2.5、电磁炮 4.0、弹射最快（10.0）
@export var turret_turn_speed: float = 6.0
## 炮口（子弹出生点）沿炮塔朝向、距模块中心多少格。默认 0.5 = 8 世界px（占位炮管长 8）。
## 炮塔美术更长/更短时改这里：电磁炮的加速线圈伸到 ~12.8px，设 0.8；导弹发射巢嘴到 ~14.4px，设 0.9。
## 见 `Raft._turret_muzzle_world()`（`TURRET_MUZZLE_OFFSET_RATIO` 是兜底默认值）
@export var turret_muzzle_ratio: float = 0.5
## 开火音效 key（`AudioManager.play_sfx` 用的文件名，去扩展名）。
## 留空时 `Raft._fire_sfx_key()` 回落到 `fire_basic`。
## 每种武器可在自己的 tres 里指定：普通 fire_basic、电磁炮 fire_railgun、
## 重炮 fire_cannon、霰弹 fire_shotgun、弹射 fire_ricochet、导弹 fire_missile、
## 激光炮 fire_laser、速射炮 fire_rapid、近防炮 fire_close_in、
## 五芒激光阵 fire_pentagon、灭星炮 fire_killshot、火雨覆盖炮 fire_barrage、
## 聚能核弹 fire_nuke、无人机基站 fire_drone
@export var fire_sfx: StringName = &""

## 经过这块木筏时把弹药伤害**乘**上这个倍率，1.0 表示不变
## 用倍率而不是加算：加算在基础值低时会显得极强（+0.4 等于翻四成），
## 基础值高时又几乎无效；倍率在任何基数下的手感都一致，也不容易数值膨胀
##
## **弹药类模块一般不填小于 1 的值**（霰弹 / 弹射……）：
## 这些模块改变的是弹药的「形态」，代价不该是削伤害。
## 削伤害会让「装了这个模块反而更弱」变成玩家的直觉障碍——
## 玩家看到弹出去了、也打中了，却因为伤害被打折而觉得模块没用。
## 代价一律用「射速 / 速度 / 发射节拍」这类能被玩家直接看到的量来表达。
## **电磁炮是明确例外**：玩家要求它「速度快、破甲高、伤害低」，所以
## `armor_pierce_raft_config.tres` 里 energy_ratio = 0.5（伤害砍半）
@export var energy_ratio: float = 1.0
## 经过这块木筏时把弹药破甲**乘**上这个倍率，1.0 表示不变
@export var armor_break_ratio: float = 1.0
## 经过这块木筏时把弹药**速度**乘上这个倍率，1.0 表示不变
## 纯数值模块用它表达代价或特性（比如电磁炮弹速更快），不需要另造 BulletType——
## 类型只承载「怎么飞」的行为逻辑，只改数据的模块套类型没有意义
@export var speed_ratio: float = 1.0
## 经过这块木筏时给弹药加的弹丸数量，可负
## 发射时按这个数散射，并同步把伤害按比例切分（见 BulletManager.SCATTER_DAMAGE_BONUS）
@export var pellet_count_delta: int = 0
## 固定单颗弹丸能量，0 表示不启用
## >0 时：弹数 = floor(输入端总能量 / 这个值)，每颗威力固定为该值，余量丢弃（霰弹用）
@export var pellet_energy: float = 0.0
## 经过这块木筏时给弹药加的弹射次数，可负
## 弹射发生在命中之后，命中墙或敌船时按法线反射（见 Bullet._handle_ricochet）
@export var ricochet_delta: int = 0
## 子弹经过这块木筏后要换成的类型，留空表示不改变类型
@export var bullet_type: BulletType

## 商店售价。**0 表示不卖**（不出现在商店列表里）
## 价格写在各自的 `.tres` 里而不是代码表：加模块只要建目录 + 填价格，
## 不用回来改任何脚本（与「候选池扫目录自动收」同一套思路）
@export var price: float = 0.0
## 模块可存放的弹药上限（输入队列 + 滞留输出）
@export var ammo_capacity: int = 3
## 按输入口独立计算上限（融合器开启，避免单个输入口占满共享容量导致另一口死锁）
@export var independent_input_capacity: bool = false
## 是否属于加工类模块：用于“弹药最多经过 5 个加工模块”的寿命计数
@export var is_processor_module: bool = false
## 模块重量：每个模块按这个值计入全船重量（传送带为普通模块的 1/4）
@export var weight: float = 1.0
## 商店一次购买获得的模块数量
@export var shop_buy_count: int = 2
## 持有弹药时是否在模块中心绘制弹药标记（传送带用）
@export var show_held_ammo: bool = false

## 模块预制体，指向 _Project/raft/prefabs/ 下对应的场景
## 外观（背景贴图、中心贴图、**模块颜色**、命中面）的**唯一权威**就在这个
## 预制体里，美术直接打开对应 prefab 换图改色即可，不要再到配置里找表现字段。
## 配置只管逻辑数值，不持有任何贴图或颜色资源
@export var prefab_scene: PackedScene
## 表现状态脚本，为空时用默认的占用闪烁
@export var visual_state_script: Script
## 行为脚本，State 子类（状态机或单个状态）；为空表示只做基础端口路由
@export var behavior_script: Script
## behavior_script 是状态机时，要注册的子状态脚本；为空则用状态机内部的默认
@export var state_scripts: Array[Script] = []


## 本地方向下这个端口是什么类型
## 不区分面段：只要这条边上**有任意一个**面段非 NONE 就返回它，用于不需要
## 面段精度的调用点。需要逐段判的用 get_segment_kind
## 没配的方向一律当 NONE，避免「两张 mask 都没写」时被误判成入口
func get_port_kind(p_local_dir: int) -> int:
	var raw: Variant = ports.get(p_local_dir)
	if raw is int:
		var kind := raw as int
		if PortKind.is_valid(kind):
			return kind
	elif raw is Array:
		# 整边取「第一个非 NONE 的面段」，用于快速判这条边有没有口
		var list := raw as Array
		for item: Variant in list:
			if item is int and PortKind.is_valid(item) and (item as int) != PortKind.NONE:
				return item as int
	return PortKind.NONE
	
	
## 本地方向下第 seg 个面段的类型，越界返回 NONE
## 单值配置视为「整条边都是这个 kind」，所以现有的 {1: 2, 4: 1} 一个字都不用改
func get_segment_kind(p_local_dir: int, p_seg: int) -> int:
	var raw: Variant = ports.get(p_local_dir)
	if raw is int:
		var kind := raw as int
		return kind if PortKind.is_valid(kind) else PortKind.NONE
		
	if raw is Array:
		var list := raw as Array
		if p_seg < 0 or p_seg >= list.size():
			return PortKind.NONE
		var item: Variant = list[p_seg]
		if item is int and PortKind.is_valid(item):
			return item as int
	return PortKind.NONE


## 所有本地方向里指定类型的端口
func get_dirs_of_kind(p_kind: int) -> Array[int]:
	var result: Array[int] = []
	for dir in Direction.DIRECTIONS:
		if get_port_kind(dir) == p_kind:
			result.append(dir)
	return result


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
