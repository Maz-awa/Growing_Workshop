extends Node2D
## 子弹的可视化层：自发光、两侧激波、定时消失的尾迹、追踪弹的虚线
## 纯表现，不参与任何伤害/命中/飞行结算——所有数值都只读 bullet.data 与 bullet.behavior
##
## 挂在 bullet.tscn 的 Bullet 下作为子节点，运行时取父级 Bullet。
## 用 Additive（加色）混合来画：深色背景上直接叠加发光，不需要任何贴图。
## 颜色一律用白色 + alpha，由父节点 Bullet.modulate（子弹类型色）统一上色：
## 普通/电磁炮/霰弹/弹射 = 青，导弹 = 黄，重炮 = 红，敌人弹 = 白。

## 尾迹最多保留多少个采样点（防止高帧率下无限增长）
const TRAIL_MAX_POINTS: int = 48
## 尾迹的透明度系数（加色混合下 1.0 会过亮盖住弹体，统一再乘这个数）
const TRAIL_ALPHA: float = 0.5
## 追踪虚线：每段实线长、间隔长、流动速度（像素/秒）、线宽
const DASH_LENGTH: float = 7.0
const DASH_GAP: float = 5.0
const DASH_SPEED: float = 28.0
const DASH_WIDTH: float = 1.8
## 能量换算成发光强度：能量 <= 0.5 时最暗，>= 5.5 时最亮（普通弹 ≈1.5，重炮 ≈6）
const GLOW_ENERGY_MIN: float = 0.5
const GLOW_ENERGY_MAX: float = 5.5
## 破甲（穿透）换算成激波强度：破甲 <= 0.5 看不见，>= 2.25 即封顶最明显
## 实测场上的破甲值：重炮/霰弹单颗约 0.5（几乎无）、导弹约 1.5（中等）、
## 普通弹约 1.5（中等）、电磁炮约 4.5（封顶最强）——发射时统一乘过 1.5 散射补偿
const SHOCK_ARMOR_MIN: float = 0.5
const SHOCK_ARMOR_MAX: float = 2.25

var bullet: Bullet
## 尾迹采样点：{ "pos": Vector2(世界坐标), "age": float(秒) }
var _trail: Array[Dictionary] = []
## 内部时钟：驱动追踪虚线的流动与呼吸
var _clock: float = 0.0


func _ready() -> void:
	bullet = get_parent() as Bullet
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	material = mat


func _process(delta: float) -> void:
	if bullet == null or not is_instance_valid(bullet):
		return
	_clock += delta
	var life := _trail_life()
	# 尾迹变老，过期的点清掉（定时消失）
	for p in _trail:
		p["age"] = float(p["age"]) + delta
	while not _trail.is_empty() and float(_trail[0]["age"]) > life:
		_trail.pop_front()
	# 位置动了才采样：停在原地不会叠出一串同点
	var pos := bullet.global_position
	if _trail.is_empty() or pos.distance_squared_to(_trail[_trail.size() - 1]["pos"]) > 0.01:
		_trail.append({"pos": pos, "age": 0.0})
	while _trail.size() > TRAIL_MAX_POINTS:
		_trail.pop_front()
	queue_redraw()


func _draw() -> void:
	if bullet == null or not is_instance_valid(bullet) or bullet.data == null:
		return
	_draw_trail()
	_draw_shockwave()
	_draw_glow()
	_draw_homing_line()


# ---- 参数读取（全部只读） ----

func _bullet_type() -> BulletType:
	if bullet == null or bullet.data == null:
		return null
	return bullet.data.bullet_type


func _trail_life() -> float:
	var bt := _bullet_type()
	if bt == null:
		return 0.16
	return maxf(bt.trail_life, 0.02)


func _trail_width() -> float:
	var bt := _bullet_type()
	if bt == null:
		return 2.0
	return bt.trail_width


func _trail_strength() -> float:
	var bt := _bullet_type()
	if bt == null:
		return 0.5
	return clampf(bt.trail_strength, 0.0, 1.0)


## 发光强度 0~1：能量越大越亮
func _glow_factor() -> float:
	var energy := bullet.data.energy
	return clampf((energy - GLOW_ENERGY_MIN) / (GLOW_ENERGY_MAX - GLOW_ENERGY_MIN), 0.0, 1.0)


## 激波强度 0~1：破甲（穿透）越强越明显
func _shock_factor() -> float:
	var armor := bullet.data.armor_break
	return clampf((armor - SHOCK_ARMOR_MIN) / (SHOCK_ARMOR_MAX - SHOCK_ARMOR_MIN), 0.0, 1.0)


## 追踪弹当前锁定的目标；不是追踪弹 / 没有目标时返回 null
## 目标由 homing_state 暴露的 homing_target 提供（没有该属性的子弹类型一律 null）
func _homing_target() -> Node2D:
	if bullet == null or not is_instance_valid(bullet):
		return null
	var behavior: Object = bullet.behavior
	if behavior == null:
		return null
	var target: Variant = behavior.get(&"homing_target")
	# **必须先 is_instance_valid 再 is**：目标敌人可能已在飞行途中被击杀释放，
	# 对 freed 实例做 `is` 会报「Left operand of 'is' is a previously freed instance.」
	if is_instance_valid(target) and target is Node2D:
		return target as Node2D
	return null


# ---- 绘制 ----

## 尾迹：按采样点年龄淡出、变细，越旧越淡，到 trail_life 秒完全消失
func _draw_trail() -> void:
	var strength := _trail_strength()
	var width := _trail_width()
	var life := _trail_life()
	if strength <= 0.01 or width <= 0.0 or _trail.size() < 2:
		return
	for i in range(_trail.size() - 1):
		var a: Vector2 = to_local(_trail[i]["pos"] as Vector2)
		var b: Vector2 = to_local(_trail[i + 1]["pos"] as Vector2)
		var age := float(_trail[i + 1]["age"])
		var fade := clampf(1.0 - age / life, 0.0, 1.0)
		if fade <= 0.0:
			continue
		var alpha := strength * fade * TRAIL_ALPHA
		var line_width := width * (0.35 + 0.65 * fade)
		draw_line(a, b, Color(1.0, 1.0, 1.0, alpha), line_width, true)


## 两侧激波：弹体左右各两道向后斜的短线（越靠外越淡），强度由破甲决定
func _draw_shockwave() -> void:
	var s := _shock_factor()
	if s <= 0.02:
		return
	var forward := Vector2.from_angle(bullet.angle)
	var side := Vector2(-forward.y, forward.x)
	var alpha := 0.16 + 0.46 * s
	var line_width := 1.2 + 1.1 * s
	for side_sign in [-1.0, 1.0]:
		var out: Vector2 = side * float(side_sign)
		# 内层斜线：贴着弹体往后拉
		var a1: Vector2 = forward * (1.2 + 0.6 * s) + out * (1.4 + 0.5 * s)
		var b1: Vector2 = -forward * (2.6 + 3.4 * s) + out * (2.2 + 2.2 * s)
		draw_line(a1, b1, Color(1.0, 1.0, 1.0, alpha), line_width, true)
		# 外层斜线：更靠外、更短、更淡
		var a2: Vector2 = forward * (0.2 + 0.3 * s) + out * (2.4 + 0.5 * s)
		var b2: Vector2 = -forward * (1.4 + 2.6 * s) + out * (3.6 + 2.6 * s)
		draw_line(a2, b2, Color(1.0, 1.0, 1.0, alpha * 0.55), line_width * 0.8, true)


## 自发光：多层同心圆叠加出光晕 + 中心亮核，能量越大半径越大、越亮
func _draw_glow() -> void:
	var g := _glow_factor()
	for i in 4:
		var radius := (4.0 + 3.2 * float(i)) * (0.65 + 0.55 * g)
		var alpha := (0.05 + 0.075 * g) / (1.0 + 0.6 * float(i))
		draw_circle(Vector2.ZERO, radius, Color(1.0, 1.0, 1.0, alpha))
	draw_circle(Vector2.ZERO, 1.6 + 1.2 * g, Color(1.0, 1.0, 1.0, 0.30 + 0.35 * g))


## 追踪弹：从弹体向锁定目标拉一条流动的虚线，目标端画一个小环
func _draw_homing_line() -> void:
	var target := _homing_target()
	if target == null:
		return
	var target_local := to_local(target.global_position)
	var dist := target_local.length()
	if dist < 4.0:
		return
	var dir := target_local / dist
	var phase := fmod(_clock * DASH_SPEED, DASH_LENGTH + DASH_GAP)
	var pulse := 0.72 + 0.12 * sin(_clock * 6.0)
	var dash_count := int((dist + phase) / (DASH_LENGTH + DASH_GAP)) + 1
	for i in dash_count:
		var start := float(i) * (DASH_LENGTH + DASH_GAP) - phase
		var finish := start + DASH_LENGTH
		if finish <= 0.0:
			continue
		start = maxf(start, 0.0)
		finish = minf(finish, dist)
		if finish > start:
			draw_line(dir * start, dir * finish, Color(1.0, 1.0, 1.0, 0.62 * pulse), DASH_WIDTH, true)
	# 目标端的小环标记
	draw_arc(target_local, 3.6, 0.0, TAU, 14, Color(1.0, 1.0, 1.0, 0.72 * pulse), 1.5, true)
