class_name PlayerShip
extends Ship
## 玩家船根节点

## 本体血量上限（基础值，实际值会按关卡倍率放大）
## 10 点时敌人一发 1 点伤害，10 发就死，容错太窄；30 点让玩家能吃几次失误
@export var max_hp: float = 30.0
## 护盾上限，开局满盾
## **不能高**：护盾是百分比减伤，满盾即完全免伤，20 已经是安全上限
## 想变强只能靠护盾模块的恢复量，抬高上限会让玩家直接被锁成无敌
@export var max_shield: float = 20.0
## 移动范围，由 Sandbox 在初始化时按游玩区比例注入
var move_bounds: Rect2 = Rect2(-151.0, -476.0, 643.0, 552.0)

## 是否允许移动，拼船阶段由阶段状态机关闭
var is_movement_enabled: bool = true

## 线速度，像素/秒。**玩家船唯一的位移来源**（方案 23.3 P1）
## P5b 之后键盘直接改 global_position 的那一段已删，位移只有这一条通道：
## 推进器推力 → velocity → _integrate_velocity() 积分
var velocity: Vector2 = Vector2.ZERO

## 线性阻尼系数，每秒衰减到该比例。1.0 表示不衰减
## **必须用 pow(damping, delta)**，不能每帧直接乘：后者在 60fps 与 144fps
## 下每秒乘的次数不同，衰减差一倍多，且完全不报错，
## 只表现为「高刷屏上船特别难开」
@export var linear_damping: float = 0.9

## **调试用**推力，像素/秒²
## 默认零，所以落地后游戏表现与改动前完全一致，可用它单独验证积分
## **P5b 之后这是「没有推进器 prefab 时唯一能把船开动」的手段**，暂时不能删：
## 推进器还没有 `.tres` 与 prefab（等 P6），删了组装期造的船在战斗里完全不能动
@export var debug_thrust: Vector2 = Vector2.ZERO

## 速度死区，像素/秒。低于它直接归零
## 阻尼是指数衰减，理论值永远到不了 0，不加死区船会一直「飘」到天荒地老
const VELOCITY_EPSILON: float = 1.0

## 角速度，弧度/秒。方案 23.4 P2
var angular_velocity: float = 0.0

## 角阻尼，每秒衰减到该比例。与 linear_damping 同理，必须 pow(damping, delta)
## **这一项不是调味料**：力矩恒定时若没有阻尼，角速度会线性增长永不收敛，
## 船会一直加速自转直到无法操作
##
## **0.6 而不是 0.9**（用户裁定「角速度下降更快，便于转向」）。
## 0.9 时半衰期 6.6 秒、降到 5% 要 28 秒，松手后船还在慢慢转，
## 停船必须手动反打；0.6 半衰期 1.4 秒、降到 5% 用 5.9 秒，松手就基本停住。
##
## **它同时治了「α 过猛」那条旧账**：稳态角速度 ≈ τ/(I·(-ln d))，
## 0.9 → -ln d = 0.105，0.6 → 0.511，同一力矩下转速降到约 1/4.9。
## 此前 3 格船 30 帧转 7 圈就是缺这一项，**不要再用调小惯性去压**，
## 否则转向会连带变钝
@export var angular_damping: float = 0.6

## 调试用转动惯量。**只在 RaftManager 还没烘焙出 ship_inertia 时兜底**
## 正常路径走 raft_manager.ship_inertia（按格子算，5×5 算 25 格不是 1 块）
## 二维转动惯量是**标量**，没有张量
@export var debug_inertia: float = 1.0

## **调试用**力矩，N·m 量纲。P5 接真实推进器后删掉
@export var debug_torque: float = 0.0

## 角速度死区，弧度/秒
const ANGULAR_EPSILON: float = 0.01

@onready var raft_manager: RaftManager = %RaftManager
@onready var bullet_manager: BulletManager = %BulletManager
## 船体几何中心（包围盒中点），相机跟随与存档锚点都读它
## **是 PlayerShip 的子节点**，所以它自动跟着船的位移与旋转走，
## global_position 永远有效。做成 World 下的兄弟节点就要每帧手动同步，
## 一旦漏掉，船转了它不转，相机会跟着一个静止点跑
@onready var geometry_center: Marker2D = %GeometryCenter
## 低速时显示的判定点，仿东方
@onready var _hit_point: Sprite2D = $HitPoint


## 船创建完成后建立木筏管理器与子弹管理器的引用关系
func _on_ready() -> void:
	# 供需要找玩家船的东西（比如能量盾木筏）使用
	add_to_group(&"entity_player")
	
	if raft_manager == null or bullet_manager == null:
		push_error("PlayerShip 缺少 RaftManager 或 BulletManager")
		return
		
	raft_manager.build_initial_layout()
	# 这里不建连接图：船还要反复摆放拆除，建了也是白建。
	# 由场景进场的 _start() 调 build_links()
	bullet_manager.raft_manager = raft_manager
	
	
## 把关节点同步到几何中心
##
## **每帧一次比较，而不是「在所有布局变更点分别调一次」**：
## 布局会在组装期随时变（放、拆、旋转、清理悬空），
## 逐个补调用迟早漏一处，而漏了的表现只是「相机永远偏」——不报错。
## 一次 Vector2 比较的代价可以忽略
func _sync_geometry_center() -> void:
	if not is_instance_valid(geometry_center) or raft_manager == null:
		return
	var target := raft_manager.ship_bounds_center
	if geometry_center.position != target:
		geometry_center.position = target


## 数值从 @export 灌进 stats，Ship._ready 在创建时就调用
## **关卡制已删除，血量不再乘 level_scale**：没有难度成长也就没有成长的理由，
## 血量固定为基础值
func _create_stats() -> ShipStats:
	var ship_stats := ShipStats.new()
	ship_stats.max_hp = max_hp
	ship_stats.hp = ship_stats.max_hp
	ship_stats.max_shield = max_shield
	ship_stats.shield = max_shield
	return ship_stats
	
	
func _physics_process(delta: float) -> void:
	_sync_geometry_center()
	
	if not is_movement_enabled:
		# **必须清零，不能只 return**：P5 之后位移来自速度积分，
		# 关掉时船可能正带着速度，只 return 会让它以原速度一直滑下去。
		# 键盘位移时代「停就是停」是自动的，换成积分后就不是了
		velocity = Vector2.ZERO
		angular_velocity = 0.0
		_hit_point.visible = false
		return

	# ---- 由推进器驱动（方案 23.7 P5）----
	var is_thrusting := _apply_thruster_forces(delta)
	# ---- 速度积分（方案 23.3 P1）----
	_integrate_velocity(delta, is_thrusting)
	# ---- 角速度积分（方案 23.4 P2）----
	_integrate_rotation(delta, is_thrusting)

	var is_focusing := Input.is_action_pressed(&"focus_mode")
	_hit_point.visible = is_focusing


## 把全船推进器的合力与合力矩变成 velocity / angular_velocity 的增量
## 返回本帧是否有任何推力/力矩出力（供 _integrate_velocity 判死区）
##
## 三个阶段各管一件事，顺序不能换：
## ① 取局部的合力与合力矩（RaftManager.collect_thrust）
## ② **推力转世界方向**：get_thrust_local 是船体局部方向，velocity 是世界速度。
##    漏掉 .rotated(rotation) 的症状是「船不转时完全正常，一旋转推力方向就不对」，
##    **且不报错**，只在边转边推时暴露——而正常操作里这种情况非常多
## ③ **力矩绝对不要转**：二维叉积是旋转不变量，船转到任何角度，
##    同一个力对同一个力臂算出的 τ 都一样。多转一次就是「转弯方向莫名反了」
func _apply_thruster_forces(delta: float) -> bool:
	if raft_manager == null:
		return false

	# collect_thrust 内部已做第一次旋转（Raft 本地 → RaftManager 空间），
	# 这里只需补第二次（RaftManager → 世界）
	var sum := raft_manager.collect_thrust()
	var force_local: Vector2 = sum[0]
	var torque: float = sum[1]
	if force_local == Vector2.ZERO and torque == 0.0:
		return false

	# ② 推力要转成世界向量。质量分母沿用 ship_mass（一格一质量）
	if force_local != Vector2.ZERO:
		var accel := force_local.rotated(rotation) / maxf(raft_manager.ship_mass, 0.0001)
		velocity += accel * delta

	# ③ 力矩不转。惯量已在 RaftManager 里用 inertia_scale 折算过，
	# 这里不要再乘任何系数，否则两个旋钮互相抵消
	if torque != 0.0:
		var inertia := maxf(raft_manager.ship_inertia * raft_manager.inertia_scale, 0.0001)
		angular_velocity += (torque / inertia) * delta

	return true


## 按速度积分推进船体
## 加速度的两个来源分工明确，**不叠加**：
## - 推进器：`_apply_thruster_forces()` 已经把 `F/m` 加进 velocity 了
## - 调试：`debug_thrust` 在这里加，仅为 P1/P2 阶段无推进器时验证积分
## 两者如果同时开，船的加速度会莫名其妙翻倍，所以调试推力默认 0
##
## `p_is_thrusting` = 本帧推进器真的出力了。**这个参数是死区的开关，不能省**：
## 死区的用途是「松手后把指数衰减的残留清掉」，但它会连**刚产生的速度**一起清。
## 3 格船配两台小推进器时单帧增量只有 `120/3/60 ≈ 0.67 < 1.0`，
## 每帧都被死区归零，速度**永远攒不起来**，表现是「推进器在烧能量、船一动不动」，
## 且完全不报错。有推力时必须绕过死区
func _integrate_velocity(delta: float, p_is_thrusting: bool = false) -> void:
	if debug_thrust == Vector2.ZERO and velocity == Vector2.ZERO:
		return

	velocity += debug_thrust * delta
	# **必须按 delta 归一**，理由见 linear_damping 的注释
	velocity *= pow(linear_damping, delta)

	# 阻尼是指数衰减，永远到不了精确的 0：从 300 衰减到 0.01 要一百多秒，
	# 期间船一直在「飘」。加一个死区直接归零，否则松手后肉眼看不见的位移
	# 会让镜头与包围盒每帧都在重算
	# **推进器出力时不清**：见上面的注释，清了就等于推进器白烧燃料
	if not p_is_thrusting \
			and velocity.length_squared() < VELOCITY_EPSILON * VELOCITY_EPSILON:
		velocity = Vector2.ZERO
		return

	# 边界交给 PhysicsWorld 解算，**这里不再钳制位置、也不再扫掠**。
	# 原来的 clamp 是「钳住位置 + 把推向界外的速度分量清零」，
	# 它和碰撞抢同一件事：位置被硬拉回来，就永远不会有接触发生，
	# 表现是「撞墙毫无反应，船贴着看不见的墙停住」
	#
	# **位移只能在这一处推进**：这里只做积分，
	# 解算与位置修正在 PhysicsWorld（priority 100）里之后执行
	global_position += velocity * delta


# ---- 碰撞接口（PhysicsWorld 调用）----
#
# 只回答四个几何/质量问题，并提供三个可写字段
# （velocity / angular_velocity / global_position，其中后两个本来就是节点属性）。
# **解算与位置修正在 PhysicsWorld 里做**，这里一行碰撞数学都没有


## 世界空间的碰撞多边形列表：每个合并矩形一个
##
## ⚠️ **绝不能把全部顶点拼成一个多边形**：船是若干合并矩形的并集，可能是 L 形（凹）。
## 凹多边形做 SAT 会给出错误结果，表现为「L 形船的凹口撞不到东西」，且不报错
func get_collision_polys_world() -> Array:
	var polys: Array = []
	if raft_manager == null:
		return polys
	for rect in raft_manager.ship_hull_rects:
		polys.append(PackedVector2Array([
			global_transform * rect.position,
			global_transform * Vector2(rect.end.x, rect.position.y),
			global_transform * rect.end,
			global_transform * Vector2(rect.position.x, rect.end.y),
		]))
	return polys


## 世界质心
##
## ⚠️ **ship_centroid 是局部量，必须先变换**。拿局部质心配世界接触点，
## 力臂会整体偏一个位移量，症状是「力矩方向随船位置随机偏向」
func get_collision_centroid_world() -> Vector2:
	if raft_manager == null:
		return global_position
	return global_transform * raft_manager.ship_centroid


## 一格一质量。返回 0 时 PhysicsWorld 视作静态体，不会被碰撞推动
func get_inv_mass() -> float:
	if raft_manager == null or raft_manager.ship_mass <= 0.0:
		return 0.0
	return 1.0 / raft_manager.ship_mass


## ⚠️⚠️ **必须用 `ship_inertia` 裸值，不乘 `inertia_scale`**
##
## `inertia_scale`（0.01）是放大推进器角加速度的系数。用在碰撞上会让 denom 暴涨，
## 分流给线速度的冲量几乎归零，表现是「撞墙后没减速却疯狂自转」，**且不报错**
func get_inv_inertia() -> float:
	if raft_manager == null or raft_manager.ship_inertia <= 0.0:
		return 0.0
	return 1.0 / raft_manager.ship_inertia


## 出生位置纠正：把整船推回游玩区内部
##
## 存档里的位置可能是非法的。边界碰撞接管后没有 clamp 兜底，
## 船出生在墙外就永远出不来 —— 它只检测「移动中撞墙」
##
## **按包围盒算，不按逐矩形精确算**：出生时 rotation 通常是 0，
## 一次性纠正不值得为旋转迭代。包围盒偏大几像素，只会让船多退一点
func correct_spawn_inside_bounds() -> void:
	if raft_manager == null or raft_manager.ship_hull_rects.is_empty():
		return

	# 整船世界包围盒：逐矩形取并集
	var box := Rect2(global_transform * raft_manager.ship_hull_rects[0].position,
		Vector2.ZERO)
	for rect in raft_manager.ship_hull_rects:
		# 显式标 Vector2：数组字面量没有元素类型，
		# 不标的话 corner 是 Variant，`global_transform * corner` 推不出类型
		var corners: Array[Vector2] = [
			rect.position,
			Vector2(rect.end.x, rect.position.y),
			rect.end,
			Vector2(rect.position.x, rect.end.y),
		]
		for corner in corners:
			box = box.expand(global_transform * corner)

	# 逐轴算**单侧**的推回量。用一个变量同时装左右两侧会互相抵消
	var push := Vector2.ZERO
	if box.position.x < move_bounds.position.x:
		push.x = move_bounds.position.x - box.position.x
	elif box.end.x > move_bounds.end.x:
		push.x = move_bounds.end.x - box.end.x
	if box.position.y < move_bounds.position.y:
		push.y = move_bounds.position.y - box.position.y
	elif box.end.y > move_bounds.end.y:
		push.y = move_bounds.end.y - box.end.y

	if push == Vector2.ZERO:
		return

	global_position += push
	velocity = Vector2.ZERO
	angular_velocity = 0.0


## 按角速度积分旋转船体
## 力矩的两个来源同样分工明确、**不叠加**：
## - 推进器：`_apply_thruster_forces()` 已经加过 angular_velocity
## - 调试：`debug_torque` 在这里加，仅用于无推进器时验证积分
##
## **只转 PlayerShip 自己的 rotation**：木筏都是它的子节点，会自动跟着转。
## 木筏的 raft_rot 是**建图用的格子朝向**，与这里的视觉旋转是两回事，
## 绝不能混——混了会出现「船转了但端口三角不跟着转」或反过来，两者都不报错
func _integrate_rotation(delta: float, p_is_thrusting: bool = false) -> void:
	if debug_torque == 0.0 and angular_velocity == 0.0:
		return

	# 惯量来自按格子烘焙的结果（RaftManager.refresh_physics），已含 inertia_scale。
	# 船还没烘焙或船上没模块时它会是 0，此时退回 debug_inertia，
	# 保证调试力矩仍能动起来
	var inertia: float = raft_manager.ship_inertia * raft_manager.inertia_scale \
		if raft_manager != null else 0.0
	if inertia <= 0.0:
		inertia = debug_inertia

	# 除零会让 rotation 变成 NAN，之后**整条船的变换全废**，
	# 而引擎只会报「Transform 无效」，根本看不出是惯量除零引起的。
	# 船的惯量按格子算，只剩核心一格且核心在质心时它接近 0，这个保护是必需的
	angular_velocity += (debug_torque / maxf(inertia, 0.0001)) * delta
	angular_velocity *= pow(angular_damping, delta)

	# 与线速度同理：指数衰减永远到不了 0，不加死区船会一直以极慢的角速度转
	# 同样要绕过死区：大船的 α 可能很小（惯量 ∝ 尺寸⁴），
	# 每帧增量若低于 0.01 会被死区按死，表现是「推进器在烧、船一点不转」
	if not p_is_thrusting and absf(angular_velocity) < ANGULAR_EPSILON:
		angular_velocity = 0.0
		return

	rotation += angular_velocity * delta


## 死亡：本局结束
func _on_death(_death_cause) -> void:
	print("哎你怎么似了")
	AudioManager.play_sfx(&"lives", -20.0)
	# 玩家死亡 = 这一局结束：清空存档并退出
	# 清档必须在 queue_free 之前做，这里还是活节点，不依赖任何场景状态
	SaveManager.clear()
	print("[失败] 存档已清空，退出游戏")
	get_tree().quit()
	
	
## 清掉场上所有活跃子弹，阶段切换时用
func clear_all_bullets() -> void:
	if bullet_manager == null:
		return
		
	bullet_manager.clear_transits()
	bullet_manager.clear_all_world_bullets()
	
	
## 把船摆回原点，拼船阶段用
func reset_to_origin() -> void:
	global_position = Vector2.ZERO
