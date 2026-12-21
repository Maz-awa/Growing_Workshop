class_name MerchantMarkManager
extends Node2D
## 商人职业的地图红色叉形标记：每波开始随机刷出 3 个，玩家船触碰后获得（波次数×50）金币。
## 标记只在本地绘制（不参与物理碰撞），触碰判定用玩家与标记中心的距离。

const MARK_COUNT: int = 3
const TOUCH_RADIUS: float = 24.0
const MARK_HALF_SIZE: float = 9.0
const EDGE_INSET: float = 70.0
const MIN_PLAYER_DISTANCE: float = 110.0
const MIN_MARK_DISTANCE: float = 80.0

var _player: PlayerShip = null
var _spawn_bounds: Rect2 = Rect2()
var _marks: Array[Vector2] = []
var _rng := RandomNumberGenerator.new()
var _time: float = 0.0


func setup(p_player: PlayerShip, p_spawn_bounds: Rect2) -> void:
	_player = p_player
	_spawn_bounds = p_spawn_bounds
	z_index = 40
	_rng.randomize()
	queue_redraw()


func _physics_process(delta: float) -> void:
	_time += delta
	if not RunModifiers.has_profession(ProfessionCatalog.MERCHANT):
		if not _marks.is_empty():
			_marks.clear()
		queue_redraw()
		return
	if _player == null or not is_instance_valid(_player):
		return
	queue_redraw()
	for i in range(_marks.size() - 1, -1, -1):
		if _player.global_position.distance_to(_marks[i]) > TOUCH_RADIUS:
			continue
		var mark_pos := _marks[i]
		_marks.remove_at(i)
		var gold := RunModifiers.merchant_mark_gold(RunData.current_wave_number)
		if gold > 0:
			RunData.add_gold(float(gold))
			_float_text(mark_pos, "金币 +%d" % gold)


## 清空当前标记（波次结束/离开战斗时用，不立刻补刷）
func clear_marks() -> void:
	if _marks.is_empty():
		return
	_marks.clear()
	queue_redraw()


## 每波开始时调用：非商人职业清空标记；商人职业重新随机刷满 3 个
func refresh_for_wave() -> void:
	_marks.clear()
	if _player == null or not is_instance_valid(_player) \
			or not RunModifiers.has_profession(ProfessionCatalog.MERCHANT):
		queue_redraw()
		return
	var bounds := _spawn_bounds
	if not bounds.has_area():
		bounds = Rect2(-400.0, -300.0, 800.0, 600.0)
	var inner := bounds.grow(-EDGE_INSET)
	if inner.size.x <= 0.0 or inner.size.y <= 0.0:
		inner = bounds
	for _i in MARK_COUNT:
		_marks.append(_random_mark_position(inner))
	queue_redraw()


func _random_mark_position(p_inner: Rect2) -> Vector2:
	var best := p_inner.get_center()
	for _attempt in 40:
		var candidate := Vector2(
			_rng.randf_range(p_inner.position.x, p_inner.end.x),
			_rng.randf_range(p_inner.position.y, p_inner.end.y)
		)
		if _player != null and is_instance_valid(_player) \
				and candidate.distance_to(_player.global_position) < MIN_PLAYER_DISTANCE:
			continue
		var clear := true
		for existing in _marks:
			if existing.distance_to(candidate) < MIN_MARK_DISTANCE:
				clear = false
				break
		if clear:
			best = candidate
			break
	return best


func _draw() -> void:
	for mark_pos in _marks:
		# 红色发光底
		var pulse := 0.5 + 0.5 * sin(_time * 4.0 + float(mark_pos.x) * 0.02)
		draw_circle(mark_pos, 15.0 + pulse * 2.0, Color(0.9, 0.12, 0.1, 0.2))
		# 红色叉（深色描边 + 亮红内芯）
		var a := Vector2(-MARK_HALF_SIZE, -MARK_HALF_SIZE)
		var b := Vector2(MARK_HALF_SIZE, MARK_HALF_SIZE)
		var c := Vector2(MARK_HALF_SIZE, -MARK_HALF_SIZE)
		var d := Vector2(-MARK_HALF_SIZE, MARK_HALF_SIZE)
		draw_line(mark_pos + a, mark_pos + b, Color(0.1, 0.02, 0.02, 0.95), 8.0, true)
		draw_line(mark_pos + c, mark_pos + d, Color(0.1, 0.02, 0.02, 0.95), 8.0, true)
		draw_line(mark_pos + a, mark_pos + b, Color(1.0, 0.18, 0.14, 1.0), 4.0, true)
		draw_line(mark_pos + c, mark_pos + d, Color(1.0, 0.18, 0.14, 1.0), 4.0, true)


func _float_text(p_position: Vector2, p_text: String) -> void:
	var label := Label.new()
	label.text = p_text
	label.add_theme_font_size_override("font_size", 16)
	label.add_theme_color_override("font_color", Color(1.0, 0.86, 0.35, 1.0))
	label.add_theme_color_override("font_outline_color", Color(0.05, 0.06, 0.08, 0.95))
	label.add_theme_constant_override("outline_size", 5)
	label.position = p_position + Vector2(-32.0, -34.0)
	label.z_index = 50
	add_child(label)
	var tween := create_tween()
	tween.tween_property(label, "position:y", label.position.y - 28.0, 0.9)
	tween.parallel().tween_property(label, "modulate:a", 0.0, 0.9)
	tween.tween_callback(label.queue_free)


## 供测试读取
func get_mark_positions() -> Array[Vector2]:
	return _marks.duplicate()