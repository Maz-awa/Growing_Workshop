extends Node2D
## 超级武器·火雨覆盖炮的落地炮弹：从炮口沿直线飞向目标点，抵达后原地爆炸，
## 对溅射范围内的敌对飞船结算一次范围伤害（衰减规则与普通子弹溅射一致：60% → 25%）。
## 不经过 BulletManager（数据在发射模块里直接算好、含 1.5 散射加成与增益倍率），
## 加入 world_bullet 组：本波敌人全灭时会被统一清除。

## 溅射衰减：爆心附近 / 边缘
const SPLASH_CENTER_RATIO: float = 0.6
const SPLASH_EDGE_RATIO: float = 0.25
## 爆炸圈脚本
const EXPLOSION_RING_PATH: String = "res://_Project/bullet/actual/explosion_ring.gd"
## 飞行轨迹的表现颜色
const COLOR_GLOW := Color(1.0, 0.55, 0.18)
const COLOR_CORE := Color(1.0, 0.92, 0.68)
const TRAIL_LIFE: float = 0.22

var _start: Vector2 = Vector2.ZERO
var _target: Vector2 = Vector2.ZERO
var _speed: float = 260.0
var _energy: float = 1.0
var _armor_break: float = 0.0
var _splash_radius: float = 30.0
var _faction: int = 0
var _color: Color = Color(1.0, 0.62, 0.2)
var _age: float = 0.0
var _travel_time: float = 0.0
## 尾迹采样：元素 [位置, 年龄]
var _trail: Array = []
var _exploded: bool = false


func setup(
		p_start: Vector2,
		p_target: Vector2,
		p_energy: float,
		p_armor_break: float,
		p_splash_radius: float,
		p_faction: int,
		p_speed: float = 260.0,
		p_color: Color = Color(1.0, 0.62, 0.2),
) -> void:
	_start = p_start
	_target = p_target
	_energy = maxf(p_energy, 0.0)
	_armor_break = maxf(p_armor_break, 0.0)
	_splash_radius = maxf(p_splash_radius, 1.0)
	_faction = p_faction
	_speed = maxf(p_speed, 1.0)
	_color = p_color
	global_position = _start
	_travel_time = maxf(_start.distance_to(_target) / _speed, 0.01)
	z_index = 18
	add_to_group(&"world_bullet")
	add_to_group(&"barrage_shell")
	var material := CanvasItemMaterial.new()
	material.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	self.material = material
	queue_redraw()


func get_target_position() -> Vector2:
	return _target


func get_splash_radius() -> float:
	return _splash_radius


func _physics_process(delta: float) -> void:
	if _exploded:
		return
	_age += delta
	var t := clampf(_age / _travel_time, 0.0, 1.0)
	global_position = _start.lerp(_target, t)
	_trail.append([global_position, 0.0])
	for entry in _trail:
		entry[1] = float(entry[1]) + delta
	while _trail.size() > 0 and float(_trail[0][1]) >= TRAIL_LIFE:
		_trail.pop_front()
	queue_redraw()
	if t >= 1.0:
		_explode()


func _explode() -> void:
	_exploded = true
	_spawn_explosion_ring()
	_apply_splash_damage()
	queue_free()


func _apply_splash_damage() -> void:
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
		var distance := _target.distance_to(ship.global_position)
		if distance > _splash_radius + 24.0 * maxf(ship.global_scale.x, 0.1):
			continue
		var falloff := clampf(distance / _splash_radius, 0.0, 1.0)
		var ratio := lerpf(SPLASH_CENTER_RATIO, SPLASH_EDGE_RATIO, falloff)
		var splash := Damage.new()
		splash.energy = _energy * ratio
		splash.armor_break = _armor_break * ratio
		var applied := ship.take_damage(splash)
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
	label.add_theme_color_override("font_color", Color(1.0, 0.84, 0.42))
	label.text = "%.2f" % p_amount
	container.add_child(label)
	parent.add_child(container)
	var tween := container.create_tween()
	tween.set_parallel(true)
	tween.tween_property(container, "position:y", p_position.y - 24.0, 0.5)
	tween.tween_property(container, "modulate:a", 0.0, 0.5)
	tween.chain().tween_callback(container.queue_free)


func _spawn_explosion_ring() -> void:
	var ring_script := load(EXPLOSION_RING_PATH) as Script
	if ring_script == null:
		return
	var parent := get_tree().current_scene
	if parent == null:
		parent = get_parent()
	if parent == null:
		return
	var ring := ring_script.new() as Node2D
	if ring == null:
		return
	ring.call(&"setup", _splash_radius, _color)
	parent.add_child(ring)
	ring.global_position = _target


func _draw() -> void:
	for entry in _trail:
		var point: Vector2 = entry[0]
		var age_f: float = float(entry[1])
		var life := clampf(1.0 - age_f / TRAIL_LIFE, 0.0, 1.0)
		var local := point - global_position
		draw_circle(local, 5.0 * life + 0.5, Color(COLOR_GLOW.r, COLOR_GLOW.g, COLOR_GLOW.b, 0.28 * life))
		draw_circle(local, 2.2 * life + 0.4, Color(COLOR_CORE.r, COLOR_CORE.g, COLOR_CORE.b, 0.7 * life))
	draw_circle(Vector2.ZERO, 9.0, Color(COLOR_GLOW.r, COLOR_GLOW.g, COLOR_GLOW.b, 0.30))
	draw_circle(Vector2.ZERO, 4.6, Color(COLOR_GLOW.r, COLOR_GLOW.g, COLOR_GLOW.b, 0.85))
	draw_circle(Vector2.ZERO, 2.4, Color(COLOR_CORE.r, COLOR_CORE.g, COLOR_CORE.b, 0.95))
