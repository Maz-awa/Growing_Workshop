extends Node2D
## 能量盾墙（视觉 + 格挡逻辑）
## 由「定向护盾」模块（energy_wall_state.gd）在接收到弹药时生成，
## 方向 = 模块的本地「上」方向（随船旋转），持续 10 秒或盾量耗尽
##
## 交互方式：敌方子弹命中玩家船/模块时，Bullet._try_energy_wall() 会遍历
## 本组（energy_wall_panel）中激活的面板，若来弹方向正对盾面且命中点落在
## 盾墙覆盖范围内，就由面板扣掉盾量并吞掉这颗子弹

## 面板所属分组
const GROUP_NAME: StringName = &"energy_wall_panel"
## 来弹方向与盾面朝向的点积阈值：来弹必须大致朝盾面飞来
## 0.35 ≈ 允许约 ±69° 的偏斜（正对 -1、侧面 0、背对 +1）
const BLOCK_DOT_THRESHOLD: float = -0.35
## 盾墙覆盖范围沿切线方向的额外容差（世界像素）
const BLOCK_WIDTH_MARGIN: float = 4.0
## 弧形的弯曲半径（决定盾墙鼓起程度，越大越平）
const ARC_RADIUS: float = 70.0
## 颜色
const COLOR_CORE := Color(0.72, 0.95, 1.0)
const COLOR_GLOW := Color(0.3, 0.68, 1.0)

## 所属模块
var _raft: Raft
## 盾面朝向（世界单位向量，指向面板外侧）
var _normal: Vector2 = Vector2.UP
## 盾墙半宽（世界像素）
var _half_length: float = 26.0
## 面板中心相对模块中心的偏移（世界像素）
var _offset: float = 22.0
## 当前盾量 / 上限
var _hp: float = 0.0
var _max_hp: float = 1.0
## 剩余持续时间（秒）
var _time_left: float = 0.0
## 受击闪光计时
var _flash: float = 0.0
## 呼吸动画相位
var _age: float = 0.0


func setup(p_raft: Raft, p_half_length: float, p_offset: float) -> void:
	_raft = p_raft
	_half_length = p_half_length
	_offset = p_offset
	z_index = 20
	add_to_group(GROUP_NAME)
	# 加色发光，在深色背景上更亮
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	material = mat
	_update_transform()
	queue_redraw()


## 充入盾量并刷新持续时间
func add_shield(p_amount: float, p_duration: float, p_max_hp: float) -> void:
	if p_raft_is_gone():
		return
	var was_active := _hp > 0.0
	_hp = minf(_hp + maxf(p_amount, 0.0), maxf(p_max_hp, 1.0))
	_max_hp = maxf(p_max_hp, 1.0)
	_time_left = maxf(p_duration, 0.0)
	_flash = minf(_flash + 0.12, 0.35)
	if not was_active:
		AudioManager.play_sfx(&"shield_on", -14.0)
	queue_redraw()


## 当前盾量（供测试/UI 读取）
func get_hp() -> float:
	return _hp


func get_max_hp() -> float:
	return _max_hp


func get_time_left() -> float:
	return _time_left


## 判断一颗来袭子弹是否会被这面盾墙格挡
func blocks(p_hit_pos: Vector2, p_travel_dir: Vector2) -> bool:
	if _hp <= 0.0 or p_raft_is_gone():
		return false
	var travel := p_travel_dir.normalized() if not p_travel_dir.is_zero_approx() else Vector2.ZERO
	# 子弹必须大致朝盾面飞来（来弹方向与盾面外法线相反）
	if travel.dot(_normal) > BLOCK_DOT_THRESHOLD:
		return false
	var tangent := Vector2(-_normal.y, _normal.x)
	return absf((p_hit_pos - global_position).dot(tangent)) <= _half_length + BLOCK_WIDTH_MARGIN


## 所属阵营（能量盾墙属于玩家船；激光按阵营决定是否被挡住）
func get_owner_faction() -> int:
	if _raft != null and is_instance_valid(_raft):
		var ship := _raft.get_owner_ship()
		if ship != null:
			return int(ship.faction)
	return int(BulletData.Factions.PLAYER)


## 线段（光束）是否被这面盾墙截断：返回沿光束方向到盾面的距离，没有命中/未阻挡返回 -1。
## 只判断遮挡，不改盾量——激光「会被定向盾牌阻挡且不伤盾牌」由调用方保证。
func blocks_segment(p_origin: Vector2, p_dir: Vector2, p_max_length: float) -> float:
	if _hp <= 0.0 or p_raft_is_gone():
		return -1.0
	var dir := p_dir.normalized() if not p_dir.is_zero_approx() else Vector2.ZERO
	if dir == Vector2.ZERO:
		return -1.0
	if dir.dot(_normal) > BLOCK_DOT_THRESHOLD:
		return -1.0
	var denominator := dir.dot(_normal)
	if absf(denominator) < 0.0001:
		return -1.0
	var t := (global_position - p_origin).dot(_normal) / denominator
	if t < 0.0 or t > p_max_length:
		return -1.0
	var hit_pos := p_origin + dir * t
	var tangent := Vector2(-_normal.y, _normal.x)
	if absf((hit_pos - global_position).dot(tangent)) > _half_length + BLOCK_WIDTH_MARGIN:
		return -1.0
	return t


## 承受一次格挡：扣盾量，归零即消失
func absorb(p_damage: float) -> void:
	_hp = maxf(_hp - maxf(p_damage, 0.0), 0.0)
	_flash = minf(_flash + 0.28, 0.5)
	if _hp <= 0.0:
		AudioManager.play_sfx(&"shield_break", -8.0)
		queue_free()
		return
	queue_redraw()


func p_raft_is_gone() -> bool:
	return _raft == null or not is_instance_valid(_raft) or _raft.is_queued_for_deletion()


func _physics_process(delta: float) -> void:
	if p_raft_is_gone():
		queue_free()
		return
	_time_left -= delta
	if _time_left <= 0.0:
		queue_free()
		return
	_age += delta
	if _flash > 0.0:
		_flash = maxf(_flash - delta, 0.0)
	_update_transform()
	queue_redraw()


## 跟随模块的位置与朝向：盾面法线 = 模块本地「上」的世界方向
func _update_transform() -> void:
	if _raft == null or not is_instance_valid(_raft):
		return
	_normal = Vector2.from_angle(_raft.global_rotation - PI * 0.5)
	global_position = _raft.global_position + _normal * _offset
	# 节点旋转让本地 +Y 指向盾面外侧
	global_rotation = _normal.angle() - PI * 0.5


func _draw() -> void:
	if _hp <= 0.0:
		return
	var ratio := clampf(_hp / _max_hp, 0.0, 1.0)
	var pulse := 0.94 + 0.06 * sin(_age * 6.0)
	var flash := clampf(_flash * 2.0, 0.0, 1.0)
	var core := COLOR_CORE.lerp(Color.WHITE, flash)
	var glow := COLOR_GLOW.lerp(Color.WHITE, flash * 0.6)
	var alpha := (0.45 + 0.55 * ratio) * pulse

	# 弧形盾墙：中心向外鼓，两端略向船侧收
	var points: PackedVector2Array = PackedVector2Array()
	var count := 14
	for i in count:
		var t := float(i) / float(count - 1)
		var x := lerpf(-_half_length, _half_length, t)
		var inside := ARC_RADIUS * ARC_RADIUS - x * x
		var y := -ARC_RADIUS + sqrt(maxf(inside, 0.0))
		points.append(Vector2(x, y))

	# 底层柔光 + 中层光带 + 亮芯
	draw_polyline(points, Color(glow.r, glow.g, glow.b, 0.18 * alpha), 11.0, true)
	draw_polyline(points, Color(glow.r, glow.g, glow.b, 0.5 * alpha), 5.0, true)
	draw_polyline(points, Color(core.r, core.g, core.b, 0.95 * alpha), 2.2, true)

	# 两端小光点
	for idx in [0, count - 1]:
		draw_circle(points[idx], 2.6, Color(core.r, core.g, core.b, 0.9 * alpha))
