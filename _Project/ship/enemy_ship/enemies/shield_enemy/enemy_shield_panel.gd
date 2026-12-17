extends Node2D
## 敌方定向盾牌（视觉 + 格挡逻辑）
## 由「盾卫」敌人（shield_enemy_state.gd）创建，跟在该敌人身边，
## 盾面法线始终指向玩家船（朝玩家），盾牌破碎后 5 秒恢复
##
## 交互：玩家子弹命中该敌人时，Bullet._try_energy_wall() 遍历本组（energy_wall_panel）中
## 属于敌方阵营的面板，满足方向/覆盖范围就由面板扣盾量并吞掉子弹；
## 激光束调 blocks_segment() 判断遮挡，只截断光束、不扣盾量

const GROUP_NAME: StringName = &"energy_wall_panel"
## 来弹方向与盾面朝向的点积阈值（与玩家盾墙一致，约 ±69°）
const BLOCK_DOT_THRESHOLD: float = -0.35
## 盾墙覆盖范围沿切线方向的额外容差（世界像素）
const BLOCK_WIDTH_MARGIN: float = 4.0
## 弧形的弯曲半径
const ARC_RADIUS: float = 70.0
## 盾量上限与破碎恢复时间（秒）
const SHIELD_MAX_HP: float = 24.0
const RECOVER_TIME: float = 5.0
## 盾墙半宽与相对敌人中心的偏移（世界像素，乘敌人缩放）
const SHIELD_HALF_LENGTH: float = 32.0
const SHIELD_OFFSET: float = 36.0
## 颜色（品红，和玩家青色盾墙区分）
const COLOR_CORE := Color(1.0, 0.72, 0.92)
const COLOR_GLOW := Color(1.0, 0.30, 0.72)

## 所属敌人
var _owner: EnemyShip
## 盾面朝向（世界单位向量，指向玩家）
var _normal: Vector2 = Vector2.DOWN
## 玩家位置（盾面朝向以此为准）
var _target_position: Vector2 = Vector2.ZERO
## 敌人缩放（盾大小/偏移按它缩放）
var _scale: float = 1.0
## 当前盾量 / 上限
var _hp: float = SHIELD_MAX_HP
var _max_hp: float = SHIELD_MAX_HP
var _half_length: float = SHIELD_HALF_LENGTH
var _offset: float = SHIELD_OFFSET
## 是否处于破碎状态（破碎期间不格挡、不绘制、5 秒后恢复）
var _broken: bool = false
## 破碎恢复剩余时间（秒）
var _recover_left: float = 0.0
## 受击闪光计时
var _flash: float = 0.0
## 呼吸动画相位
var _age: float = 0.0


func setup(p_owner: EnemyShip, p_target_position: Vector2) -> void:
	_owner = p_owner
	_target_position = p_target_position
	if _owner != null and is_instance_valid(_owner):
		_scale = maxf(_owner.scale.x, 0.1)
	_half_length = SHIELD_HALF_LENGTH * _scale
	_offset = SHIELD_OFFSET * _scale
	z_index = 20
	add_to_group(GROUP_NAME)
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	material = mat
	_update_transform()
	queue_redraw()


## 状态每帧告诉盾牌玩家在哪，盾面朝向跟着转
func set_target_position(p_target_position: Vector2) -> void:
	_target_position = p_target_position


## 所属阵营（敌方盾牌属于敌人）
func get_owner_faction() -> int:
	if _owner == null or not is_instance_valid(_owner):
		return -1
	return int(_owner.faction)


func get_hp() -> float:
	return _hp


func get_max_hp() -> float:
	return _max_hp


func get_recover_left() -> float:
	return _recover_left


func is_broken() -> bool:
	return _broken


## 一颗来袭子弹是否会被这面盾牌格挡
func blocks(p_hit_pos: Vector2, p_travel_dir: Vector2) -> bool:
	if _broken or _hp <= 0.0 or p_owner_is_gone():
		return false
	var travel := p_travel_dir.normalized() if not p_travel_dir.is_zero_approx() else Vector2.ZERO
	if travel.dot(_normal) > BLOCK_DOT_THRESHOLD:
		return false
	var tangent := Vector2(-_normal.y, _normal.x)
	return absf((p_hit_pos - global_position).dot(tangent)) <= _half_length + BLOCK_WIDTH_MARGIN


## 线段（激光束）被盾面截断的距离；未命中/未阻挡/破碎返回 -1。只判断遮挡不扣盾
func blocks_segment(p_origin: Vector2, p_dir: Vector2, p_max_length: float) -> float:
	if _broken or _hp <= 0.0 or p_owner_is_gone():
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


## 承受一次格挡：扣盾量，归零则破碎并进入 5 秒恢复计时
func absorb(p_damage: float) -> void:
	if _broken:
		return
	_hp = maxf(_hp - maxf(p_damage, 0.0), 0.0)
	_flash = minf(_flash + 0.28, 0.5)
	if _hp <= 0.0:
		_broken = true
		_recover_left = RECOVER_TIME
		AudioManager.play_sfx(&"enemy_shield_break", -10.0)
	queue_redraw()


## 破碎后 5 秒恢复满盾
func restore() -> void:
	_broken = false
	_hp = _max_hp
	_recover_left = 0.0
	_flash = 0.0
	AudioManager.play_sfx(&"shield_restore", -16.0)
	queue_redraw()


func p_owner_is_gone() -> bool:
	return _owner == null or not is_instance_valid(_owner) or _owner.is_queued_for_deletion()


func _physics_process(delta: float) -> void:
	if p_owner_is_gone():
		queue_free()
		return
	_age += delta
	if _flash > 0.0:
		_flash = maxf(_flash - delta, 0.0)
	if _broken:
		_recover_left -= delta
		if _recover_left <= 0.0:
			restore()
	_update_transform()
	queue_redraw()


## 位置/朝向：盾牌在敌人朝玩家方向的前方 offset 处，法线指向玩家
func _update_transform() -> void:
	if _owner == null or not is_instance_valid(_owner):
		return
	var origin := _owner.global_position
	var dir := _target_position - origin
	if dir.length_squared() < 0.0001:
		dir = Vector2.DOWN
	_normal = dir.normalized()
	global_position = origin + _normal * _offset
	# 本地 +Y 指向盾面外侧
	global_rotation = _normal.angle() - PI * 0.5


func _draw() -> void:
	if _broken or _hp <= 0.0:
		return
	var ratio := clampf(_hp / _max_hp, 0.0, 1.0)
	var pulse := 0.94 + 0.06 * sin(_age * 6.0)
	var flash := clampf(_flash * 2.0, 0.0, 1.0)
	var core := COLOR_CORE.lerp(Color.WHITE, flash)
	var glow := COLOR_GLOW.lerp(Color.WHITE, flash * 0.6)
	var alpha := (0.45 + 0.55 * ratio) * pulse

	var points: PackedVector2Array = PackedVector2Array()
	var count := 14
	for i in count:
		var t := float(i) / float(count - 1)
		var x := lerpf(-_half_length, _half_length, t)
		var inside := ARC_RADIUS * ARC_RADIUS - x * x
		var y := -ARC_RADIUS + sqrt(maxf(inside, 0.0))
		points.append(Vector2(x, y))

	draw_polyline(points, Color(glow.r, glow.g, glow.b, 0.18 * alpha), 11.0, true)
	draw_polyline(points, Color(glow.r, glow.g, glow.b, 0.5 * alpha), 5.0, true)
	draw_polyline(points, Color(core.r, core.g, core.b, 0.95 * alpha), 2.2, true)

	for idx in [0, count - 1]:
		draw_circle(points[idx], 2.6, Color(core.r, core.g, core.b, 0.9 * alpha))
