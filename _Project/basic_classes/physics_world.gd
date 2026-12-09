class_name PhysicsWorld
extends Node2D
## 通用刚体碰撞解算器：任意 body 两两之间、以及 body 与四面边界之间的碰撞
##
## **只做解算，不做积分。** 各 body 自己在 `_physics_process` 里积分速度与位置，
## 本节点在它们之后（`process_physics_priority = 100`）统一结算碰撞。
##
## 为什么这么分：PlayerShip 的积分里混着推进器、能量、阶段状态机，
## 搬进统一积分器改动面太大。分开之后船那边反而是净删代码。
##
## ⚠️ **顺序必须靠 `process_physics_priority` 保证，不能靠场景树顺序。**
## 漏掉这一条的症状是「碰撞延迟一帧」——不报错，只在高速时看出船在墙里停了一帧
##
## body 只需实现四个方法（duck typing，不要求继承某个基类）：
##   get_collision_polys_world() -> Array          世界空间凸多边形列表
##   get_collision_centroid_world() -> Vector2     世界质心
##   get_inv_mass() -> float                       静态体返回 0
##   get_inv_inertia() -> float                    静态体返回 0
## 以及三个可写字段：velocity / angular_velocity / global_position

## 恢复系数。撞上去那一刻反弹多少
##
## **实际观感会比这个数更软**：弹出去之后还会被各 body 自己的阻尼继续消耗。
## 要「弹得更远」优先调大这个，**不要动 damping**，后者影响所有运动手感
const RESTITUTION: float = 0.25

## 反弹速度阈值，像素/秒。低于它不反弹（恢复系数按 0 算）
##
## **这不是「把速度归零」，而是「不反弹」**：解算器自然把法向速度解到 0。
## 没有它，贴着墙持续推会每帧「反弹成反向速度、推力又推回来」—— 贴墙抖动
##
## 阈值依据：5 格船配大推进器（thrust_power 360）单帧速度增量
## 360 / 5 / 60 = 1.2 px/s，4 台同开 4.8。5.0 恰好覆盖
##
## ⚠️ 与各 body 自己的 VELOCITY_EPSILON 语义不同，各管各的，**不要合并**
const RESTITUTION_THRESHOLD: float = 5.0

## 内部静态边界体的厚度，朝游玩区外侧长
##
## **要够厚**：位置更新后立刻解算，穿透深度就是真实深度，不存在「一帧穿过」。
## 但厚度太薄时，高速体一帧能整块跨到墙外，此时「推出」会把它推到墙的另一侧。
## 64 = 单帧最大位移的量级，够用
const STATIC_THICKNESS: float = 64.0

## 参与解算的动态体。**显式登记，不自动扫描子节点**
##
## 自动扫描只能靠 `has_method` 猜，漏一个就静默不碰撞；
## 显式登记漏了是「明显不碰撞」，排查成本低得多
var bodies: Array[Node2D] = []

## 四面边界静态体，内部构造，不是节点
## **用无类型 Array 而不是 `Array[StaticHull]`**：内部类作泛型参数在各版本
## GDScript 上的支持不一致，一旦编译器不认，整个项目的脚本加载都会失败。
## 只有 4 个元素，无类型数组的遍历代价可以忽略
var _static_hulls: Array = []


## 静态体：四边界的哑壳，invM = invI = 0，永远不会被推动
## 不继承 Node，因为它不需要进场景树，也不需要任何引擎能力
class StaticHull:
	var poly: PackedVector2Array
	var centroid: Vector2

	# ⚠️ **这三个字段虽然恒为常量，但必须存在**：解算器对 A、B 一视同仁地
	# 读写 `velocity` / `angular_velocity` / `global_position`。
	# 缺了它们不是「静态体不被推动」，而是「每帧撞墙都抛一个属性不存在的运行时错误」。
	# 之所以恒不被推动，靠的是 invM = invI = 0，不是靠缺字段
	var velocity: Vector2 = Vector2.ZERO
	var angular_velocity: float = 0.0
	var global_position: Vector2 = Vector2.ZERO

	func _init(p_poly: PackedVector2Array) -> void:
		poly = p_poly
		var sum := Vector2.ZERO
		for v in p_poly:
			sum += v
		centroid = sum / float(p_poly.size())
		global_position = centroid

	## 返回单元素数组，与动态体接口保持一致
	func get_collision_polys_world() -> Array:
		return [poly]

	func get_collision_centroid_world() -> Vector2:
		return centroid

	func get_inv_mass() -> float:
		return 0.0

	func get_inv_inertia() -> float:
		return 0.0


## 按游玩区矩形重建四面静态边界。进场时调一次
##
## 与 `Bounds`（服务子弹、贴地图边缘、厚 32）**是两套，互不干扰**：
## 这里贴的是 `move_bounds`（比地图内收 play_area_margin），只服务刚体
func set_bounds(p_bounds: Rect2) -> void:
	_static_hulls.clear()
	if p_bounds.size.x <= 0.0 or p_bounds.size.y <= 0.0:
		return

	var outer := p_bounds.grow(STATIC_THICKNESS)

	# 四条各自外扩，正好围成封闭矩形（左右墙纵向覆盖到上下墙之间的整段）
	_add_static_hull(Rect2(
		Vector2(outer.position.x, outer.position.y),
		Vector2(outer.size.x, STATIC_THICKNESS)
	))
	_add_static_hull(Rect2(
		Vector2(outer.position.x, p_bounds.end.y),
		Vector2(outer.size.x, STATIC_THICKNESS)
	))
	_add_static_hull(Rect2(
		Vector2(outer.position.x, p_bounds.position.y),
		Vector2(STATIC_THICKNESS, p_bounds.size.y)
	))
	_add_static_hull(Rect2(
		Vector2(p_bounds.end.x, p_bounds.position.y),
		Vector2(STATIC_THICKNESS, p_bounds.size.y)
	))


func _add_static_hull(p_rect: Rect2) -> void:
	_static_hulls.append(StaticHull.new(PackedVector2Array([
		p_rect.position,
		Vector2(p_rect.end.x, p_rect.position.y),
		p_rect.end,
		Vector2(p_rect.position.x, p_rect.end.y),
	])))


## 每帧结算所有对。**先动态对动态，再动态对静态**
##
## 两种对可以各自叠加：角落处「船 vs 上墙」「船 vs 左墙」是两个独立对，
## 各推一次、方向垂直，不冲突。**只有同一对内部的多个多边形才只能取最深的一个**
func _physics_process(_delta: float) -> void:
	var alive: Array[Node2D] = []
	for body in bodies:
		if is_instance_valid(body):
			alive.append(body)
	if alive.is_empty():
		return

	if alive.size() > 1:
		for i in alive.size():
			for j in range(i + 1, alive.size()):
				_resolve_pair(alive[i], alive[j])

	if _static_hulls.is_empty():
		return
	for body in alive:
		for hull in _static_hulls:
			_resolve_pair(body, hull)


## 解一对 body。**每对只处理最深的那一处接触**
##
## ⚠️ 船有多个合并矩形，同一面墙上可能有 3~4 个同时穿透。
## 逐个修正会推出 3~4 倍深度，表现为「撞墙被弹飞」。
## 只取最深那个，其余的下一帧自然处理
func _resolve_pair(p_a, p_b) -> void:
	var polys_a: Array = p_a.get_collision_polys_world()
	var polys_b: Array = p_b.get_collision_polys_world()
	if polys_a.is_empty() or polys_b.is_empty():
		return

	var best_depth := -INF
	var best_normal := Vector2.ZERO
	var best_poly_a := PackedVector2Array()
	var best_poly_b := PackedVector2Array()

	for pa in polys_a:
		var poly_a: PackedVector2Array = pa
		for pb in polys_b:
			var poly_b: PackedVector2Array = pb
			var hit := _sat(poly_a, poly_b)
			if hit.is_empty():
				continue
			# 显式标类型：`hit` 是无类型 Array，`hit[0]` 是 Variant，
			# 不标的话下一句 `depth > best_depth` 的 `depth` 推不出类型，
			# 编译器直接报 "Cannot infer the type of depth"
			var depth: float = hit[0]
			var normal: Vector2 = hit[1]
			if depth > best_depth:
				best_depth = depth
				best_normal = normal
				best_poly_a = poly_a
				best_poly_b = poly_b

	if best_depth <= 0.0:
		return

	_apply(p_a, p_b, best_normal, best_depth, best_poly_a, best_poly_b)


## 分离轴定理：返回 [穿透深度, 最小穿透轴] 或空数组（分离）
##
## 候选轴 = 两个多边形的所有边法线。任一轴上投影不重叠即分离；
## 全部重叠时取 overlap 最小的轴 —— 那就是「最短的推开方向」
##
## 法线方向统一成 **A → B**，后续位置修正与冲量的符号全靠它
static func _sat(p_a: PackedVector2Array, p_b: PackedVector2Array) -> Array:
	var center_a := _poly_center(p_a)
	var center_b := _poly_center(p_b)

	var axes: Array[Vector2] = []
	_collect_axes(p_a, axes)
	_collect_axes(p_b, axes)

	var best_depth := INF
	var best_normal := Vector2.ZERO
	for axis in axes:
		var overlap := _overlap_on_axis(p_a, p_b, axis)
		if overlap < 0.0:
			return []
		if overlap < best_depth:
			best_depth = overlap
			best_normal = axis

	if best_depth == INF:
		return []

	if (center_b - center_a).dot(best_normal) < 0.0:
		best_normal = -best_normal

	return [best_depth, best_normal]


## 收集多边形的边法线。**方向不重要**：投影区间重叠量与法线正负无关，
## 所以每条边只取一个法线就够，重复的轴不影响最小值
static func _collect_axes(p_poly: PackedVector2Array, p_out: Array[Vector2]) -> void:
	var n := p_poly.size()
	for i in n:
		var edge := p_poly[(i + 1) % n] - p_poly[i]
		if edge.length_squared() < 0.000001:
			continue
		p_out.append(Vector2(-edge.y, edge.x).normalized())


## 两个多边形在 p_axis 上的投影区间重叠量。负值 = 该轴分离
static func _overlap_on_axis(
		p_a: PackedVector2Array, p_b: PackedVector2Array, p_axis: Vector2
) -> float:
	var a_min := INF
	var a_max := -INF
	for v in p_a:
		var d := v.dot(p_axis)
		a_min = minf(a_min, d)
		a_max = maxf(a_max, d)

	var b_min := INF
	var b_max := -INF
	for v in p_b:
		var d := v.dot(p_axis)
		b_min = minf(b_min, d)
		b_max = maxf(b_max, d)

	return minf(a_max, b_max) - maxf(a_min, b_min)


## 接触点 = 两个轴上「重叠区中点」的组合位置
##
## **这是整段解算最关键的一步**，也是「斜撞会转」的唯一来源。
##
## 为什么不能用支撑点：斜撞时「法线方向最远的点」必然落在角上，
## 而角点与法线近似共线 → `r × n ≈ 0` → 结构上就不产生转动，增益调多大都没用。
## 重叠区中点则天然偏向伸进去的那一角 → `r × n` 非零 → 转动自然发生
##
## ⚠️ 这是有意的近似：倾斜严重时重叠区不是矩形，两轴中点会偏离真实形心几像素。
## 误差只影响力臂大小，不影响方向。代价是省掉 `Geometry2D.intersect_polygons()`
## （Clipper，转整数运算，每帧每对一次，贵且可能因精度返回空）
static func _contact_point(
		p_a: PackedVector2Array, p_b: PackedVector2Array, p_n: Vector2
) -> Vector2:
	var t := Vector2(-p_n.y, p_n.x)
	return p_n * _interval_mid(p_a, p_b, p_n) + t * _interval_mid(p_a, p_b, t)


## 两个多边形在 p_axis 上投影区间的**交集**中点
##
## 用交集而不是「A 最远点与 B 最远点的中点」，是因为前者在「一个完全包含另一个」
## 时也正确（后者会把接触点算到重叠区外面）。包含关系在船与方块之间极少出现，
## 但公式统一更省心
static func _interval_mid(
		p_a: PackedVector2Array, p_b: PackedVector2Array, p_axis: Vector2
) -> float:
	var a_min := INF
	var a_max := -INF
	for v in p_a:
		var d := v.dot(p_axis)
		a_min = minf(a_min, d)
		a_max = maxf(a_max, d)

	var b_min := INF
	var b_max := -INF
	for v in p_b:
		var d := v.dot(p_axis)
		b_min = minf(b_min, d)
		b_max = maxf(b_max, d)

	return (maxf(a_min, b_min) + minf(a_max, b_max)) * 0.5


static func _poly_center(p_poly: PackedVector2Array) -> Vector2:
	var sum := Vector2.ZERO
	for v in p_poly:
		sum += v
	return sum / float(p_poly.size())


## 位置修正 + 法向冲量
##
## ⚠️⚠️ **位置修正与冲量必须严格分离**。把「推出穿透」塞进速度会形成正反馈：
## 速度变大 → 穿透更多 → 推出更多，这是贴墙抖动的真正来源
##
## ⚠️ **冲量先算、位置修正后做**：冲量要用力臂，力臂要基于真实穿透位形。
## 先修正位置再算接触点，接触点会跟着抬起 depth，力臂就不准了
func _apply(
		p_a, p_b, p_n: Vector2, p_depth: float,
		p_poly_a: PackedVector2Array, p_poly_b: PackedVector2Array
) -> void:
	var inv_ma: float = p_a.get_inv_mass()
	var inv_mb: float = p_b.get_inv_mass()
	var inv_ia: float = p_a.get_inv_inertia()
	var inv_ib: float = p_b.get_inv_inertia()
	var inv_sum := inv_ma + inv_mb
	if inv_sum <= 0.0:
		return

	# ---- ① 冲量：v_rel 与有效质量 ----
	var contact := _contact_point(p_poly_a, p_poly_b, p_n)
	var centroid_a: Vector2 = p_a.get_collision_centroid_world()
	var centroid_b: Vector2 = p_b.get_collision_centroid_world()
	var r_a := contact - centroid_a
	var r_b := contact - centroid_b

	# ⚠️ 以下全部显式标类型：`p_a` / `p_b` 是 Variant（duck typing 的参数，
	# 类型只能是 Variant），从 Variant 上读属性推不出类型。
	# 不标就是 "Cannot infer the type of ..." 编译错误
	var vel_a: Vector2 = p_a.velocity
	var vel_b: Vector2 = p_b.velocity
	var w_a: float = p_a.angular_velocity
	var w_b: float = p_b.angular_velocity

	# 接触点相对速度 v + ω×r。二维里 ω×r = (-ω·r.y, ω·r.x)
	var va := vel_a + Vector2(-w_a * r_a.y, w_a * r_a.x)
	var vb := vel_b + Vector2(-w_b * r_b.y, w_b * r_b.x)
	var vn := (vb - va).dot(p_n)

	# ⚠️ **已经在分离时只跳过冲量，位置修正照做**
	#
	# 不能在这里 `return`：两者可能因为「上一步被其他对推了一把」而重叠，
	# 但相对速度已经是分离方向。此时冲量确实不该加（否则等于凭空推一把），
	# 但穿透仍然存在，必须推出去。否则它们会**永久卡在重叠状态**，
	# 下一帧 SAT 继续报深穿透，表现为「卡死在一起推不动」
	if vn <= 0.0:
		var e := RESTITUTION if absf(vn) >= RESTITUTION_THRESHOLD else 0.0

		# r × n。r 与 n 平行（正面对撞）→ 0 → 不转；垂直（侧面擦）→ 最大
		var rn_a := r_a.x * p_n.y - r_a.y * p_n.x
		var rn_b := r_b.x * p_n.y - r_b.y * p_n.x

		var denom := inv_sum + rn_a * rn_a * inv_ia + rn_b * rn_b * inv_ib
		if denom > 0.0:
			var j := -(1.0 + e) * vn / denom

			# A 沿 -n、B 沿 +n（n 由 A 指向 B）。角冲量符号同理
			p_a.velocity = vel_a - p_n * (j * inv_ma)
			p_a.angular_velocity = w_a - rn_a * j * inv_ia
			p_b.velocity = vel_b + p_n * (j * inv_mb)
			p_b.angular_velocity = w_b + rn_b * j * inv_ib

	# ---- ② 位置修正：按质量反比推出，**无条件执行**（只要还有穿透） ----
	# 静态体 invM = 0，系数为 0，自动退化成「只动另一方」
	if inv_ma > 0.0:
		var pos_a: Vector2 = p_a.global_position
		p_a.global_position = pos_a - p_n * (p_depth * inv_ma / inv_sum)
	if inv_mb > 0.0:
		var pos_b: Vector2 = p_b.global_position
		p_b.global_position = pos_b + p_n * (p_depth * inv_mb / inv_sum)