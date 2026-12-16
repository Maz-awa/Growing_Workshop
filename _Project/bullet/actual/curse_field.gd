extends Node2D
## 禁咒立场：展开在目标敌人处的领域，持续 FIELD_DURATION 秒，并跟随目标移动。
## 领域内的敌人无法攻击（EnemyShip.fire_at 会检查 is_attack_blocked），BOSS 不受影响。
## 纯表现节点，不参与伤害；时间到自动销毁。

const GROUP_NAME: StringName = &"curse_field"
const BOSS_KEY: StringName = &"boss"
## 领域半径（世界像素）
const RADIUS: float = 70.0
## 持续时长（秒）
const DURATION: float = 5.0
const RING_COLOR := Color(0.78, 0.5, 1.0, 0.85)
const INNER_COLOR := Color(0.66, 0.4, 0.95, 0.5)
const FILL_COLOR := Color(0.45, 0.22, 0.8, 0.12)

var _age: float = 0.0
var _radius: float = RADIUS
var _duration: float = DURATION
var _runes: float = 0.0
## 领域跟踪的目标敌人（目标死亡后领域留在原地直到结束）
var _target: Node2D = null


func setup(p_radius: float = RADIUS, p_duration: float = DURATION, p_target: Node2D = null) -> void:
	_radius = maxf(p_radius, 1.0)
	_duration = maxf(p_duration, 0.01)
	_age = 0.0
	_target = p_target
	add_to_group(GROUP_NAME)
	z_index = 18
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	material = mat
	queue_redraw()


## 这个敌人是否被本领域封锁攻击（BOSS 不生效；只对 EnemyShip 生效）
func blocks_enemy(p_enemy: Entity) -> bool:
	if p_enemy == null or not is_instance_valid(p_enemy):
		return false
	if _is_gone():
		return false
	var cfg: Variant = p_enemy.get(&"config")
	if cfg != null and cfg.key == BOSS_KEY:
		return false
	return global_position.distance_to(p_enemy.global_position) <= _radius


func _is_gone() -> bool:
	return _age >= _duration


func _physics_process(delta: float) -> void:
	_age += delta
	_runes += delta * 0.8
	if _age >= _duration:
		queue_free()
		return
	if is_instance_valid(_target):
		global_position = _target.global_position
	queue_redraw()


func _draw() -> void:
	var fade := clampf(1.0 - _age / _duration, 0.0, 1.0)
	var pulse := 0.85 + 0.15 * sin(_age * 8.0)
	# 半透明领域盘
	draw_circle(Vector2.ZERO, _radius, Color(FILL_COLOR.r, FILL_COLOR.g, FILL_COLOR.b, FILL_COLOR.a * fade))
	# 外环 + 内环
	draw_arc(Vector2.ZERO, _radius, 0.0, TAU, 64, Color(RING_COLOR.r, RING_COLOR.g, RING_COLOR.b, RING_COLOR.a * fade * pulse), 3.0, true)
	draw_arc(Vector2.ZERO, _radius * 0.7, 0.0, TAU, 48, Color(INNER_COLOR.r, INNER_COLOR.g, INNER_COLOR.b, INNER_COLOR.a * fade), 1.6, true)
	# 旋转符文
	for i in 6:
		var a := _runes + TAU * float(i) / 6.0
		var p := Vector2.from_angle(a) * _radius * 0.85
		draw_circle(p, 4.0, Color(0.95, 0.78, 1.0, 0.85 * fade))
	# 封禁十字线
	for i in 3:
		var a2 := -_runes * 0.5 + TAU * float(i) / 3.0
		draw_line(Vector2.from_angle(a2) * _radius * 0.42, Vector2.from_angle(a2) * _radius * 0.82, Color(0.8, 0.55, 1.0, 0.4 * fade), 1.5, true)
	# 剩余时间弧
	var remain := clampf(1.0 - _age / _duration, 0.0, 1.0)
	draw_arc(Vector2.ZERO, _radius * 1.08, -PI * 0.5, -PI * 0.5 + TAU * remain, 48, Color(1.0, 0.86, 1.0, 0.9 * fade), 2.4, true)
