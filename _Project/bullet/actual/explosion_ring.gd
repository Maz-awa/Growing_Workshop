extends Node2D
## 爆炸 AOE 的视觉圈：命中后从爆心向外扩张、同时渐淡消失
## 纯表现，不参与任何伤害判定；溅射伤害在 Bullet._explode() 里结算
## 颜色沿用产生它的子弹颜色（Bullet 调 setup 传入），重炮改成红色后圈也跟着红

## 一圈的持续时间（秒）
const DURATION: float = 0.45
## 圈涨到最大半径所用时间占整个生命周期的比例（剩余时间停在最大半径上渐淡）
const EXPAND_RATIO: float = 0.6
## 起始半径占最大半径的比例：从小圈开始迅速涨大（先快后慢）
const START_SCALE: float = 0.12
## 最大半径（= 子弹的溅射半径）
var max_radius: float = 40.0
## 圈的颜色
var ring_color: Color = Color(1.0, 0.3, 0.2)
var _age: float = 0.0
## 实际持续时间：按半径缩放（大范围爆炸圈看得更久、涨得更慢）
var _duration: float = DURATION


func setup(p_radius: float, p_color: Color) -> void:
	max_radius = maxf(p_radius, 1.0)
	ring_color = p_color
	_duration = DURATION * clampf(max_radius / 48.0, 0.85, 3.0)
	z_index = 20
	# 加色发光，在深色背景上更亮更显眼
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	material = mat


func _process(delta: float) -> void:
	_age += delta
	if _age >= _duration:
		queue_free()
		return
	queue_redraw()


func _draw() -> void:
	var k := clampf(_age / _duration, 0.0, 1.0)
	# 先快后慢地涨到最大半径（占生命周期前 60%），之后停在最大半径上继续渐淡
	var grow := clampf(_age / (_duration * EXPAND_RATIO), 0.0, 1.0)
	var eased := 1.0 - pow(1.0 - grow, 2.2)
	var radius := maxf(max_radius * lerpf(START_SCALE, 1.0, eased), 0.5)
	var fade := 1.0 - k
	var c := ring_color
	
	# 内部柔光填充，随扩张一起变淡
	draw_circle(Vector2.ZERO, radius, Color(c.r, c.g, c.b, 0.13 * fade))
	# 外圈主光环：越到后面越细越淡
	draw_arc(Vector2.ZERO, radius, 0.0, TAU, 48, Color(c.r, c.g, c.b, 0.85 * fade), 2.6 * fade + 0.6, true)
	# 内圈：跟着扩张，淡得更快，做出层次
	draw_arc(Vector2.ZERO, radius * 0.62, 0.0, TAU, 36, Color(c.r, c.g, c.b, 0.42 * fade), 1.8 * fade + 0.4, true)
