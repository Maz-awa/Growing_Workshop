extends Node2D
## 核弹命中特效：剧烈发光（强光爆闪）+ 波动状全屏冲击波
## 纯表现，不参与任何伤害判定（伤害在 Bullet._explode() 里结算）
## 波动感：几层同心波依次向外扩散（半径线性增长、不减速），每层越扩越细直至完全消失。

## 冲击波总时长（秒）
const DURATION: float = 0.8
## 强光爆闪时长（秒）
const FLASH_DURATION: float = 0.22
## 起始半径（像素）
const START_RADIUS: float = 10.0
## 最粗时的环宽（像素）
const RING_WIDTH: float = 16.0
## 强光射线条数
const RAY_COUNT: int = 18
## 同心波层数
const RIPPLE_COUNT: int = 4
## 单层波从生成到极限的时长（秒）
const RIPPLE_DURATION: float = 0.52
## 相邻两层波的起始延迟（秒）
const RIPPLE_DELAY: float = 0.09
## 环宽收细指数（越大越早变细）
const WIDTH_SHRINK: float = 1.6

## 最大半径（= 子弹的 shockwave_radius，覆盖全屏）
var max_radius: float = 300.0
## 颜色（沿用产生它的子弹颜色）
var ring_color: Color = Color(0.7, 0.92, 1.0)
var _age: float = 0.0


## 主波（第一层）某一时刻的半径：线性插值（匀速、不减速）
func get_radius_at(p_age: float) -> float:
	return lerpf(START_RADIUS, max_radius, clampf(p_age / RIPPLE_DURATION, 0.0, 1.0))


## 主波某一时刻的环宽：随扩散幂次收细，到极限正好为 0
func get_ring_width_at(p_age: float) -> float:
	var t := clampf(p_age / RIPPLE_DURATION, 0.0, 1.0)
	return RING_WIDTH * pow(1.0 - t, WIDTH_SHRINK)


func setup(p_radius: float, p_color: Color) -> void:
	max_radius = maxf(p_radius, 64.0)
	ring_color = p_color
	z_index = 30
	add_to_group(&"shockwave")
	# 加色发光，在深色背景上更亮更显眼
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	material = mat


func _process(delta: float) -> void:
	_age += delta
	if _age >= DURATION:
		queue_free()
		return
	queue_redraw()


func _draw() -> void:
	_draw_flash()
	_draw_ripples()


## 强光爆闪：命中瞬间炮弹所在位置剧烈发白，并射出长短交替的射线
func _draw_flash() -> void:
	if _age >= FLASH_DURATION:
		return
	var t := clampf(_age / FLASH_DURATION, 0.0, 1.0)
	var inv := 1.0 - t
	var c := ring_color
	var grow := 1.0 - pow(1.0 - t, 3.0)
	var core_r := lerpf(8.0, max_radius * 0.16, grow)
	draw_circle(Vector2.ZERO, core_r * 3.2, Color(c.r, c.g, c.b, 0.16 * inv))
	draw_circle(Vector2.ZERO, core_r * 2.0, Color(c.r, c.g, c.b, 0.45 * inv))
	draw_circle(Vector2.ZERO, core_r * 1.15, Color(1.0, 1.0, 1.0, 0.78 * inv))
	draw_circle(Vector2.ZERO, core_r * 0.62, Color(1.0, 1.0, 1.0, 0.98 * inv))
	var ray_len := lerpf(30.0, max_radius * 0.42, grow)
	var ray_w := 5.0 * inv + 0.6
	for i in RAY_COUNT:
		var a := TAU * float(i) / float(RAY_COUNT) + 0.18
		var dir := Vector2.from_angle(a)
		var length_k := 1.0 if i % 2 == 0 else 0.5
		draw_line(dir * core_r * 0.4, dir * ray_len * length_k,
			Color(1.0, 1.0, 1.0, 0.62 * inv), ray_w, true)
	var halo := core_r * 1.9
	if halo < ray_len:
		draw_arc(Vector2.ZERO, halo, 0.0, TAU, 64,
			Color(1.0, 1.0, 1.0, 0.35 * inv), maxf(2.0, 6.0 * inv), true)


## 冲击波：同心涟漪依次向外扩散（半径匀速线性增长），每层越扩越细、越淡，到极限完全消失
func _draw_ripples() -> void:
	var c := ring_color
	for i in RIPPLE_COUNT:
		var start_time := float(i) * RIPPLE_DELAY
		var local_age := _age - start_time
		if local_age <= 0.0:
			continue
		var t := clampf(local_age / RIPPLE_DURATION, 0.0, 1.0)
		if t >= 1.0:
			continue
		var radius := lerpf(START_RADIUS, max_radius, t)
		var width := RING_WIDTH * pow(1.0 - t, WIDTH_SHRINK)
		var fade := pow(1.0 - t, 1.25)
		var front_alpha := 0.85 * fade / (1.0 + float(i) * 0.35)
		if width > 0.35:
			draw_arc(Vector2.ZERO, radius, 0.0, TAU, 128,
				Color(c.r, c.g, c.b, 0.30 * fade / (1.0 + float(i) * 0.3)), width * 2.6, true)
			draw_arc(Vector2.ZERO, radius, 0.0, TAU, 128,
				Color(1.0, 1.0, 1.0, front_alpha), width, true)
		else:
			# 收细到极限：变成一条极细的线并淡出
			draw_arc(Vector2.ZERO, radius, 0.0, TAU, 128,
				Color(1.0, 1.0, 1.0, front_alpha * 0.6), 1.0, true)
