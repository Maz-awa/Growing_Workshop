extends Node2D
## 激光束：激光炮发射瞬间生成，穿过光束的所有敌对飞船受真实伤害，然后渐暗消失
##
## 不是 Bullet，不进 BulletManager、不参与扫掠碰撞：伤害在 setup() 里一次性结算。
## 会被敌对阵营的定向盾牌（`energy_wall_panel` 组）挡住：
## 激光在盾面处截断；只判断遮挡，**不对盾牌造成伤害**（不调用 absorb）。

## 光束从最亮到完全消失的时长，秒
const LIFETIME: float = 0.45
## 外晕 / 中层 / 核心的宽度
const WIDTH_GLOW: float = 10.0
const WIDTH_MID: float = 4.6
const WIDTH_CORE: float = 1.8
## 颜色（紫色系，对应激光炮贴图）
const COLOR_GLOW := Color(0.55, 0.32, 1.0)
const COLOR_MID := Color(0.80, 0.62, 1.0)
const COLOR_CORE := Color(1.0, 0.96, 1.0)
## 命中判定半径（敌人中心为圆心，世界像素）
const HIT_RADIUS: float = 24.0
## 飘字参数（与子弹飘字一致）
const FLOAT_RISE: float = 24.0
const FLOAT_DURATION: float = 0.5

var _angle: float = 0.0
var _length: float = 0.0
var _damage: float = 0.0
var _faction: int = 0
var _age: float = 0.0
var _end_distance: float = 0.0
var _hit_count: int = 0


func setup(
	p_origin: Vector2,
	p_angle: float,
	p_length: float,
	p_damage: float,
	p_faction: int,
) -> void:
	global_position = p_origin
	global_rotation = p_angle
	_angle = p_angle
	_length = p_length
	_damage = p_damage
	_faction = p_faction
	_age = 0.0
	z_index = 19
	add_to_group(&"laser_beam")
	var material := CanvasItemMaterial.new()
	material.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	self.material = material
	var dir := Vector2.from_angle(p_angle)
	_end_distance = _find_shield_block(p_origin, dir, p_length)
	if _end_distance < 0.0:
		_end_distance = p_length
	_apply_damage(p_origin, dir, _end_distance)
	queue_redraw()


## 供测试读取：光束实际到达的距离（被盾牌截断时为截断距离）
func get_end_distance() -> float:
	return _end_distance


func _process(delta: float) -> void:
	_age += delta
	if _age >= LIFETIME:
		queue_free()
		return
	queue_redraw()


func _draw() -> void:
	var fade := 1.0 - clampf(_age / LIFETIME, 0.0, 1.0)
	if fade <= 0.0 or _end_distance <= 0.0:
		return
	var a := Vector2.ZERO
	var b := Vector2(_end_distance, 0.0)
	draw_line(a, b, Color(COLOR_GLOW.r, COLOR_GLOW.g, COLOR_GLOW.b, 0.28 * fade), WIDTH_GLOW, true)
	draw_line(a, b, Color(COLOR_MID.r, COLOR_MID.g, COLOR_MID.b, 0.65 * fade), WIDTH_MID, true)
	draw_line(a, b, Color(COLOR_CORE.r, COLOR_CORE.g, COLOR_CORE.b, 0.95 * fade), WIDTH_CORE, true)
	# 炮口与光束端点各画一个小亮斑，让「发射」那一刻更有爆点
	draw_circle(a, 4.0 + 4.0 * fade, Color(COLOR_MID.r, COLOR_MID.g, COLOR_MID.b, 0.35 * fade))
	draw_circle(b, 2.5 + 2.5 * fade, Color(COLOR_CORE.r, COLOR_CORE.g, COLOR_CORE.b, 0.45 * fade))


## 找最近的敌对定向盾牌截断点；没有阻挡返回 -1。
## 盾牌的 blocks_segment 返回命中距离（未命中返回 -1），盾牌脚本见 energy_wall_panel.gd / enemy_shield_panel.gd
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


## 对光束覆盖范围内所有敌对飞船结算真实伤害（无视护盾，不削减护盾）
func _apply_damage(p_origin: Vector2, p_dir: Vector2, p_length: float) -> void:
	var tree := get_tree()
	if tree == null:
		return
	for node in tree.get_nodes_in_group(&"entity_enemy"):
		if not is_instance_valid(node):
			continue
		if not (node is Ship):
			continue
		var ship := node as Ship
		if int(ship.faction) == _faction:
			continue
		var center := ship.global_position
		var to_center := center - p_origin
		var along := clampf(to_center.dot(p_dir), 0.0, p_length)
		var closest := p_origin + p_dir * along
		var radius := HIT_RADIUS * maxf(ship.global_scale.x, 0.1)
		if closest.distance_to(center) > radius:
			continue
		var applied := ship.take_true_damage(_damage)
		if applied <= 0.0:
			continue
		_hit_count += 1
		_show_damage_number(ship.global_position, applied)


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
	label.add_theme_color_override("font_color", Color(0.86, 0.72, 1.0))
	label.text = "%.2f" % p_amount
	container.add_child(label)
	parent.add_child(container)
	var tween := container.create_tween()
	tween.set_parallel(true)
	tween.tween_property(container, "position:y", p_position.y - FLOAT_RISE, FLOAT_DURATION)
	tween.tween_property(container, "modulate:a", 0.0, FLOAT_DURATION)
	tween.chain().tween_callback(container.queue_free)
