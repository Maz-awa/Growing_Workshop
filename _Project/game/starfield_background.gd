extends CanvasLayer
## 星空背景：4 层星盘（星图）视差背景
##
## 每一层都是一片平铺的「星盘」图案（同心圆环 + 刻度 + 十字轴 + 星点/星芒），
## 画在 CanvasLayer 的屏幕坐标里，放在世界画布（layer 0）下面，所以不影响玩法。
##
## 视差：每层按「玩家/相机位置 × 系数」改变自身位置：
##   第 1 层系数 0.0  → 绝对位置永远不动（最远，贴着屏幕）
##   第 2 层系数 0.05 → 随玩家位置变化 × 0.05
##   第 3 层系数 0.15 → × 0.15
##   第 4 层系数 0.30 → × 0.30
## 越靠上的层动得越多，读起来就是「不同距离的星星因视角变化而移动程度不同」。
##
## 图案用固定种子确定性生成；画一次后只移动节点位置（不每帧重画）。
## 位置对平铺周期取模，所以地图再大也不会走到图案外面去。

## 每层的视差系数（顺序 = 从底到上）
const LAYER_FACTORS: Array[float] = [0.0, 0.05, 0.15, 0.30]
## 背景底色（深空蓝黑）
const BASE_COLOR := Color(0.020, 0.026, 0.052, 1.0)
## 每个图块重复单元的边长（逻辑像素）
const TILE_SIZE: float = 800.0

var _camera: Camera2D
var _layers: Array = []


## 一层星盘。用 _draw() 预生成绘制指令，之后只改 position。
class ChartLayer extends Node2D:
	const TILE: float = 800.0
	const SEGMENTS: int = 40
	## 四层由远到近的样式：颜色、透明度、星盘数量/半径、刻度数、星点数量/大小、星芒数量、线宽
	const STYLES: Array[Dictionary] = [
		{
			"tint": Color(0.55, 0.66, 0.95), "alpha": 0.11,
			"disks": 9, "disk_r": Vector2(18.0, 58.0), "ticks": 12,
			"stars": 160, "star_r": Vector2(0.5, 1.3), "sparkles": 10, "width": 0.7,
		},
		{
			"tint": Color(0.62, 0.78, 1.0), "alpha": 0.17,
			"disks": 8, "disk_r": Vector2(26.0, 78.0), "ticks": 16,
			"stars": 130, "star_r": Vector2(0.6, 1.6), "sparkles": 14, "width": 0.8,
		},
		{
			"tint": Color(0.82, 0.74, 1.0), "alpha": 0.24,
			"disks": 6, "disk_r": Vector2(40.0, 104.0), "ticks": 20,
			"stars": 90, "star_r": Vector2(0.7, 1.9), "sparkles": 16, "width": 0.95,
		},
		{
			"tint": Color(1.0, 0.86, 0.66), "alpha": 0.32,
			"disks": 4, "disk_r": Vector2(64.0, 150.0), "ticks": 24,
			"stars": 50, "star_r": Vector2(0.8, 2.2), "sparkles": 12, "width": 1.15,
		},
	]

	var _factor: float = 0.0
	var _prims: Array = []

	## 填入层序号与视差系数，并生成图案
	func setup(p_index: int, p_factor: float) -> void:
		_factor = p_factor
		_build_prims(p_index)
		queue_redraw()

	## 按屏幕中心世界坐标与缩放更新本层位置（对平铺周期取模）
	func update_scroll(p_center: Vector2, p_zoom: float) -> void:
		if is_zero_approx(_factor):
			position = Vector2.ZERO
			return
		position = Vector2(
			fposmod(-p_center.x * _factor * p_zoom, TILE),
			fposmod(-p_center.y * _factor * p_zoom, TILE)
		)

	func _build_prims(p_index: int) -> void:
		_prims.clear()
		var style: Dictionary = STYLES[p_index]
		var tint: Color = style["tint"]
		var base_a: float = style["alpha"]
		var width: float = style["width"]
		var rng := RandomNumberGenerator.new()
		rng.seed = 0x51A7C0DE + p_index * 7919

		# 散布的星点
		var star_count: int = style["stars"]
		var sr: Vector2 = style["star_r"]
		for _i in range(star_count):
			var c := Vector2(rng.randf() * TILE, rng.randf() * TILE)
			var r := rng.randf_range(sr.x, sr.y)
			var a := clampf(base_a * rng.randf_range(0.35, 1.25), 0.0, 1.0)
			_prims.append({"k": "dot", "c": c, "r": r, "col": Color(tint.r, tint.g, tint.b, a)})

		# 少量星芒（十字亮星）
		var sparkle_count: int = style["sparkles"]
		for _i in range(sparkle_count):
			var c := Vector2(rng.randf() * TILE, rng.randf() * TILE)
			var s := rng.randf_range(3.0, 6.0) * (1.0 + float(p_index) * 0.25)
			_prims.append({
				"k": "sparkle", "c": c, "s": s,
				"col": Color(1.0, 0.96, 0.86, clampf(base_a * 1.9, 0.0, 1.0)),
			})

		# 星盘：同心圆环 + 外圈刻度 + 十字轴 + 内部星点/连线
		var disk_count: int = style["disks"]
		var dr: Vector2 = style["disk_r"]
		var ticks: int = style["ticks"]
		for _i in range(disk_count):
			var center := Vector2(rng.randf() * TILE, rng.randf() * TILE)
			var radius := rng.randf_range(dr.x, dr.y)
			var rot := rng.randf() * TAU
			var ca := clampf(base_a * rng.randf_range(0.7, 1.1), 0.0, 1.0)
			var col := Color(tint.r, tint.g, tint.b, ca)
			_prims.append({"k": "arc", "c": center, "r": radius, "col": col, "w": width})
			_prims.append({
				"k": "arc", "c": center, "r": radius * 0.64,
				"col": Color(tint.r, tint.g, tint.b, ca * 0.55), "w": width * 0.85,
			})
			_prims.append({
				"k": "arc", "c": center, "r": radius * 0.30,
				"col": Color(tint.r, tint.g, tint.b, ca * 0.45), "w": width * 0.7,
			})
			var tick_in := radius * 0.88
			for t in range(ticks):
				var ang := rot + TAU * float(t) / float(ticks)
				var d := Vector2(cos(ang), sin(ang))
				_prims.append({
					"k": "line", "a": center + d * radius, "b": center + d * tick_in,
					"col": col, "w": width * 0.8,
				})
			for k in range(2):
				var ang := rot + float(k) * PI * 0.5
				var d := Vector2(cos(ang), sin(ang))
				_prims.append({
					"k": "line", "a": center - d * radius * 0.92, "b": center + d * radius * 0.92,
					"col": Color(tint.r, tint.g, tint.b, ca * 0.5), "w": width * 0.7,
				})
			var inner := rng.randi_range(2, 4)
			var prev := Vector2.ZERO
			for j in range(inner):
				var a_ang := rng.randf() * TAU
				var rr := rng.randf_range(radius * 0.12, radius * 0.58)
				var p := center + Vector2(cos(a_ang), sin(a_ang)) * rr
				_prims.append({
					"k": "dot", "c": p, "r": rng.randf_range(1.1, 2.4),
					"col": Color(1.0, 0.97, 0.88, clampf(ca * 1.6, 0.0, 1.0)),
				})
				if j > 0 and rng.randf() < 0.75:
					_prims.append({
						"k": "line", "a": prev, "b": p,
						"col": Color(tint.r, tint.g, tint.b, ca * 0.5), "w": width * 0.6,
					})
				prev = p

	func _draw() -> void:
		# 平铺 3×3 个图块（-TILE / 0 / +TILE）：
		# 本节点位置落在 [0, TILE)，当位置 > 0 时只画 0/+TILE 会在左侧/上方留下一块空白
		# （玩家走到 x>0 或 y>0 时背景突然缺一角/消失），所以要向负方向也铺一块。
		for ox in [-TILE, 0.0, TILE]:
			for oy in [-TILE, 0.0, TILE]:
				var off := Vector2(ox, oy)
				for prim in _prims:
					match prim["k"]:
						"dot":
							draw_circle(prim["c"] + off, prim["r"], prim["col"])
						"arc":
							draw_arc(prim["c"] + off, prim["r"], 0.0, TAU, SEGMENTS, prim["col"], prim["w"], true)
						"line":
							draw_line(prim["a"] + off, prim["b"] + off, prim["col"], prim["w"], true)
						"sparkle":
							var c: Vector2 = prim["c"] + off
							var s: float = prim["s"]
							var col: Color = prim["col"]
							draw_line(c - Vector2(s, 0.0), c + Vector2(s, 0.0), col, 1.0, true)
							draw_line(c - Vector2(0.0, s), c + Vector2(0.0, s), col, 1.0, true)
							draw_circle(c, maxf(0.8, s * 0.35), col)


func _ready() -> void:
	layer = -100
	var base := ColorRect.new()
	base.color = BASE_COLOR
	base.set_anchors_preset(Control.PRESET_FULL_RECT)
	base.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(base)
	for i in range(LAYER_FACTORS.size()):
		var chart := ChartLayer.new()
		chart.setup(i, LAYER_FACTORS[i])
		add_child(chart)
		_layers.append(chart)


func _process(_delta: float) -> void:
	if not is_instance_valid(_camera):
		_camera = get_viewport().get_camera_2d()
		if not is_instance_valid(_camera):
			return
	var center := _camera.get_screen_center_position()
	var zoom := _camera.zoom.x
	for chart in _layers:
		chart.update_scroll(center, zoom)
