extends Node2D
## 超级武器·五芒激光阵的持续光束：从模块中心向外辐射 5 道按正五边形分布的激光，
## 整组以固定角速度缓慢旋转，持续一段时间，碰到光束的敌人逐帧受到真实伤害。
##
## 与普通激光炮的一次性光束（laser_beam.gd）不同：本节点常驻、逐帧结算、
## 会被敌方定向盾牌（energy_wall_panel 组）截断（只遮挡、不扣盾量，与普通激光一致）。
## 由 Raft.fire_rotating_laser() 创建，跟随发射它的模块移动；模块被释放后停在原地打完剩余时间。

## 光束颜色（暖金色系，与五芒激光阵贴图一致）
const COLOR_GLOW := Color(1.0, 0.45, 0.12)
const COLOR_MID := Color(1.0, 0.78, 0.35)
const COLOR_CORE := Color(1.0, 0.97, 0.85)
## 外晕 / 中层 / 核心的宽度
const WIDTH_GLOW: float = 12.0
const WIDTH_MID: float = 5.4
const WIDTH_CORE: float = 2.0
## 命中判定半径（敌人中心为圆心，世界像素；乘敌人缩放）
const HIT_RADIUS: float = 22.0
## 飘字参数
const FLOAT_RISE: float = 24.0
const FLOAT_DURATION: float = 0.5
## 伤害飘字合并间隔：连续伤害每 0.25 秒结算一次飘字，避免每帧刷屏
const FLOAT_FLUSH_INTERVAL: float = 0.25

var _origin_raft: Node2D = null
var _beam_count: int = 5
var _dps: float = 0.0
var _duration: float = 0.0
var _rotation_speed: float = 0.0
var _faction: int = 0
var _angle: float = 0.0
var _age: float = 0.0
var _hit_count: int = 0
var _beam_ends: PackedFloat32Array = PackedFloat32Array()
var _float_pending: Dictionary = {}
var _float_timer: float = 0.0
## 五芒激光阵新模式：敌人进入范围时视为被最近消耗的弹药命中
var _ammo_mode: bool = false
var _ammo_data: BulletData = null
var _ammo_hit_once: Dictionary = {}


func setup(
		p_origin_raft: Node2D,
		p_damage_per_second: float,
		p_duration: float,
		p_beam_count: int,
		p_rotation_speed: float,
		p_faction: int,
		p_start_angle: float,
) -> void:
	_origin_raft = p_origin_raft
	_dps = maxf(p_damage_per_second, 0.0)
	_duration = maxf(p_duration, 0.01)
	_beam_count = maxi(p_beam_count, 1)
	_rotation_speed = p_rotation_speed
	_faction = p_faction
	_angle = p_start_angle
	_age = 0.0
	_hit_count = 0
	_beam_ends = PackedFloat32Array()
	_beam_ends.resize(_beam_count)
	for i in _beam_count:
		_beam_ends[i] = 0.0
	if _origin_raft != null and is_instance_valid(_origin_raft):
		global_position = _origin_raft.global_position
	z_index = 19
	add_to_group(&"rotating_laser_array")
	var material := CanvasItemMaterial.new()
	material.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	self.material = material
	queue_redraw()


## 切换到“按弹药命中”模式：不再按 DPS 持续伤害，而是每颗敌人首次进入光束时吃一发弹药
func set_ammo_mode() -> void:
	_ammo_mode = true
	_dps = 0.0


## 替换最近消耗的弹药；每次替换后，让范围内新进入的敌人按新弹药结算
func set_ammo_data(p_data: BulletData) -> void:
	_ammo_data = p_data
	_ammo_hit_once.clear()


func get_beam_count() -> int:
	return _beam_count


func get_beam_angle() -> float:
	return _angle


func get_beam_angles() -> PackedFloat32Array:
	var result := PackedFloat32Array()
	result.resize(_beam_count)
	for i in _beam_count:
		result[i] = _wrap_angle(_angle + TAU * float(i) / float(_beam_count))
	return result


func get_end_distance(p_index: int) -> float:
	if p_index < 0 or p_index >= _beam_ends.size():
		return 0.0
	return _beam_ends[p_index]


func get_age() -> float:
	return _age


func get_duration() -> float:
	return _duration


func get_dps() -> float:
	return _dps


func get_hit_count() -> int:
	return _hit_count


func get_faction() -> int:
	return _faction


func _physics_process(delta: float) -> void:
	if _origin_raft != null and is_instance_valid(_origin_raft):
		global_position = _origin_raft.global_position
	_age += delta
	if _age >= _duration:
		queue_free()
		return
	_angle = _wrap_angle(_angle + _rotation_speed * delta)
	_update_beam_ends()
	if _ammo_mode:
		_apply_ammo_damage()
	else:
		_apply_damage(delta)
	_flush_float_numbers(delta)
	queue_redraw()


func _wrap_angle(p_angle: float) -> float:
	return wrapf(p_angle, -PI, PI)


func _beam_dir(p_index: int) -> Vector2:
	var a := _angle + TAU * float(p_index) / float(_beam_count)
	return Vector2.from_angle(a)


## 每道光束的实际长度：先算固定长度，再被最近的敌对定向盾牌截断
func _update_beam_ends() -> void:
	for i in _beam_count:
		var dir := _beam_dir(i)
		var stop := _find_shield_block(global_position, dir, 1200.0)
		if stop < 0.0:
			stop = 1200.0
		_beam_ends[i] = stop


## 找最近的敌对定向盾牌截断点；没有阻挡返回 -1
func _find_shield_block(p_origin: Vector2, p_dir: Vector2, p_length: float) -> float:
	var tree := get_tree()
	if tree == null:
		return -1.0
	var best := -1.0
	for node in tree.get_nodes_in_group(&"energy_wall_panel"):
		if not is_instance_valid(node):
			continue
		if not node.has_method(&"blocks_segment"):
			continue
		if node.has_method(&"get_owner_faction") and int(node.call(&"get_owner_faction")) == _faction:
			continue
		var hit: float = float(node.call(&"blocks_segment", p_origin, p_dir, p_length))
		if hit < 0.0 or hit > p_length:
			continue
		if best < 0.0 or hit < best:
			best = hit
	return best


## 逐帧对光束覆盖范围内的敌对飞船结算真实伤害（无视护盾，不削减护盾）
func _apply_damage(delta: float) -> void:
	if _dps <= 0.0:
		return
	var tree := get_tree()
	if tree == null:
		return
	var origin := global_position
	var per_frame := _dps * delta
	for node in tree.get_nodes_in_group(&"entity_enemy"):
		if not is_instance_valid(node):
			continue
		if not (node is Ship):
			continue
		var ship := node as Ship
		if int(ship.faction) == _faction:
			continue
		var center := ship.global_position
		var radius := HIT_RADIUS * maxf(ship.global_scale.x, 0.1)
		var touched := false
		for i in _beam_count:
			var length := _beam_ends[i]
			if length <= 0.0:
				continue
			var dir := _beam_dir(i)
			var to_center := center - origin
			var along := clampf(to_center.dot(dir), 0.0, length)
			var closest := origin + dir * along
			if closest.distance_to(center) <= radius:
				touched = true
				break
		if not touched:
			continue
		var applied := ship.take_true_damage(per_frame)
		if applied <= 0.0:
			continue
		_hit_count += 1
		_accumulate_float(ship, applied)


## 弹药模式：只对尚未在本发弹药下被结算过的敌人触发一次“被视为弹药命中”
func _apply_ammo_damage() -> void:
	if _ammo_data == null:
		return
	var tree := get_tree()
	if tree == null:
		return
	var origin := global_position
	for node in tree.get_nodes_in_group(&"entity_enemy"):
		if not is_instance_valid(node) or not (node is Ship):
			continue
		var ship := node as Ship
		if int(ship.faction) == _faction:
			continue
		if ship.stats == null or not ship.stats.is_alive():
			continue
		var id := ship.get_instance_id()
		if _ammo_hit_once.has(id):
			continue
		if not _ship_touched_by_beam(ship, origin):
			continue
		_ammo_hit_once[id] = true
		var damage := _ammo_data.make_damage()
		if _ammo_data.has_special_flag(BulletType.SpecialFlags.Critical):
			damage.energy *= 2.0
		# 额外奖励的金币/低血量/波次增伤也作用于五芒激光阵的弹药伤害
		var extra_multiplier := RunBuffs.extra_outgoing_damage_multiplier()
		damage.energy *= extra_multiplier
		damage.armor_break *= extra_multiplier
		var applied := ship.take_damage(damage)
		if applied <= 0.0:
			continue
		_apply_ammo_status(ship)
		if _ammo_data.source_raft_id != 0:
			var source := instance_from_id(_ammo_data.source_raft_id) as Raft
			if source != null and is_instance_valid(source):
				source.on_bullet_hit(ship)
		_hit_count += 1
		_accumulate_float(ship, applied)


func _ship_touched_by_beam(p_ship: Ship, p_origin: Vector2) -> bool:
	var center := p_ship.global_position
	var radius := HIT_RADIUS * maxf(p_ship.global_scale.x, 0.1)
	for i in _beam_count:
		var length := _beam_ends[i]
		if length <= 0.0:
			continue
		var dir := _beam_dir(i)
		var to_center := center - p_origin
		var along := clampf(to_center.dot(dir), 0.0, length)
		var closest := p_origin + dir * along
		if closest.distance_to(center) <= radius:
			return true
	return false


func _apply_ammo_status(p_ship: Ship) -> void:
	if _ammo_data == null or p_ship.status == null or not p_ship.stats.is_alive():
		return
	if _ammo_data.vulnerable_on_hit_duration > 0.0:
		p_ship.status.apply_vulnerable(_ammo_data.vulnerable_on_hit_duration)
	if _ammo_data.has_special_flag(BulletType.SpecialFlags.Fire):
		p_ship.status.apply_fire(_ammo_data.energy)
	if _ammo_data.has_special_flag(BulletType.SpecialFlags.Apoptosis):
		p_ship.status.apply_apoptosis(_ammo_data.energy)
	if _ammo_data.has_special_flag(BulletType.SpecialFlags.Growth):
		p_ship.status.apply_growth(_ammo_data.energy)
	if _ammo_data.burn_detonate_on_hit:
		p_ship.status.detonate_burn()


func _accumulate_float(p_ship: Ship, p_amount: float) -> void:
	var id := p_ship.get_instance_id()
	var entry: Dictionary = _float_pending.get(id, {})
	entry["amount"] = float(entry.get("amount", 0.0)) + p_amount
	entry["pos"] = p_ship.global_position
	_float_pending[id] = entry


func _flush_float_numbers(delta: float) -> void:
	_float_timer += delta
	if _float_timer < FLOAT_FLUSH_INTERVAL:
		return
	_float_timer = 0.0
	if _float_pending.is_empty():
		return
	for id in _float_pending.keys():
		var entry: Dictionary = _float_pending[id]
		_show_damage_number(entry["pos"] as Vector2, float(entry["amount"]))
	_float_pending.clear()


func _show_damage_number(p_position: Vector2, p_amount: float) -> void:
	if p_amount <= 0.0:
		return
	var parent := get_tree().current_scene
	if parent == null:
		return
	var container := Node2D.new()
	container.z_index = 4000
	container.position = p_position
	var label := Label.new()
	label.add_theme_font_size_override("font_size", 14)
	label.add_theme_color_override("font_color", Color(1.0, 0.84, 0.42))
	label.text = "%.2f" % p_amount
	container.add_child(label)
	parent.add_child(container)
	var tween := container.create_tween()
	tween.set_parallel(true)
	tween.tween_property(container, "position:y", p_position.y - FLOAT_RISE, FLOAT_DURATION)
	tween.tween_property(container, "modulate:a", 0.0, FLOAT_DURATION)
	tween.chain().tween_callback(container.queue_free)


func _draw() -> void:
	var fade := 1.0
	if _duration > 0.0:
		fade = clampf((_duration - _age) / 0.4, 0.0, 1.0)
	if fade <= 0.0:
		return
	for i in _beam_count:
		var length := _beam_ends[i]
		if length <= 0.0:
			continue
		var dir := _beam_dir(i)
		var end := dir * length
		draw_line(Vector2.ZERO, end, Color(COLOR_GLOW.r, COLOR_GLOW.g, COLOR_GLOW.b, 0.26 * fade), WIDTH_GLOW, true)
		draw_line(Vector2.ZERO, end, Color(COLOR_MID.r, COLOR_MID.g, COLOR_MID.b, 0.62 * fade), WIDTH_MID, true)
		draw_line(Vector2.ZERO, end, Color(COLOR_CORE.r, COLOR_CORE.g, COLOR_CORE.b, 0.95 * fade), WIDTH_CORE, true)
		draw_circle(end, 3.0, Color(COLOR_CORE.r, COLOR_CORE.g, COLOR_CORE.b, 0.5 * fade))
	var pulse := 0.85 + 0.15 * sin(_age * 8.0)
	draw_circle(Vector2.ZERO, 10.0 + 3.0 * pulse, Color(COLOR_MID.r, COLOR_MID.g, COLOR_MID.b, 0.30 * fade))
	draw_circle(Vector2.ZERO, 4.5, Color(COLOR_CORE.r, COLOR_CORE.g, COLOR_CORE.b, 0.95 * fade))
