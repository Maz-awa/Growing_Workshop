class_name RosterWaveState
extends WaveState
## 通用「编队表」波次状态。
## 子类只需要在 _build_groups() 里返回本波的刷怪组，不再为每一波重复写刷怪循环。
##
## 刷怪组字段：
##   key       敌人配置 key（必填）
##   count     本组数量（默认 0）
##   first     第一次生成的帧号（默认 0）
##   interval  两次生成间隔帧数（默认 60）
##   mode      出生方式：
##             top       顶部随机 x（默认，适用于 basic/kiter/splitter/healer/shield/rusher）
##             small_side 左右两侧交替飞入（small）
##             dash_side  左右两侧交替横跳（dash）
##             big_side   左右侧固定位置（big；side 可为 left/right）
##             big_center 顶部中间（big）
##   side      big_side 用：left / right / alternate（默认 alternate）
##   x_range / top_inset / side_offset / top_offset / y_offset / tilt_degree
##             对应出生方式的微调参数，缺省用与旧波次一致的默认值

var _elapsed_frames: int = 0
var _groups: Array[Dictionary] = []
var _spawned: Array[int] = []
var _next_frames: Array[int] = []
var _is_cleared: bool = false


func _on_enter() -> void:
	_elapsed_frames = 0
	_is_cleared = false
	_groups = _build_groups()
	# 无尽模式：按 EnemyManager 的倍率放大每一组的编队数量
	var count_scale := maxf(manager.wave_count_scale, 1.0) if manager != null else 1.0
	if not is_equal_approx(count_scale, 1.0):
		for group in _groups:
			var base_count := int(group.get("count", 0))
			if base_count > 0:
				group["count"] = maxi(1, int(round(float(base_count) * count_scale)))
	_spawned.clear()
	_next_frames.clear()
	for group in _groups:
		_spawned.append(0)
		_next_frames.append(int(group.get("first", 0)))


## 子类覆写：返回本波的刷怪组列表
func _build_groups() -> Array[Dictionary]:
	return []


func _physics_update(_delta: float) -> void:
	for i in _groups.size():
		var group: Dictionary = _groups[i]
		var count := int(group.get("count", 0))
		if _spawned[i] >= count:
			continue
		if _elapsed_frames < _next_frames[i]:
			continue
		_spawn_group(group, _spawned[i])
		_spawned[i] += 1
		_next_frames[i] += int(group.get("interval", 60))

	_elapsed_frames += 1

	for i in _groups.size():
		if _spawned[i] < int(_groups[i].get("count", 0)):
			return

	if not _is_cleared and manager.get_alive_count() == 0:
		_is_cleared = true
		manager.notify_wave_cleared()


func _spawn_group(p_group: Dictionary, p_index: int) -> void:
	var key: StringName = p_group.get("key", &"")
	var enemy := manager.spawn_one(manager.get_wave_enemy_config(key))
	if enemy == null:
		return

	var bounds := manager.get_combat_bounds()
	var mode: StringName = p_group.get("mode", &"top")
	match mode:
		&"small_side":
			var side_offset := float(p_group.get("side_offset", 60.0))
			var top_offset := float(p_group.get("top_offset", 40.0))
			var is_left := _side_for_index(p_group, p_index)
			var spawn_x := bounds.position.x - side_offset if is_left else bounds.end.x + side_offset
			enemy.position = Vector2(spawn_x, bounds.position.y + top_offset)
			var tilt := deg_to_rad(float(p_group.get("tilt_degree", 6.0)))
			var direction := Vector2(cos(tilt), sin(tilt))
			if not is_left:
				direction.x = -direction.x
			enemy.extra_data[&"move_direction"] = direction
		&"dash_side":
			var side_offset := float(p_group.get("side_offset", 60.0))
			var y_offset := float(p_group.get("y_offset", -150.0))
			var is_left := _side_for_index(p_group, p_index)
			var spawn_x := bounds.position.x + side_offset if is_left else bounds.end.x - side_offset
			enemy.position = Vector2(spawn_x, bounds.get_center().y + y_offset)
		&"big_side":
			var side_offset := float(p_group.get("side_offset", 100.0))
			var top_inset := float(p_group.get("top_inset", 20.0))
			var is_left := _side_for_index(p_group, p_index)
			var spawn_x := bounds.position.x + side_offset if is_left else bounds.end.x - side_offset
			enemy.position = Vector2(spawn_x, bounds.position.y + top_inset)
		&"big_center":
			var top_inset := float(p_group.get("top_inset", 20.0))
			enemy.position = Vector2(bounds.get_center().x, bounds.position.y + top_inset)
		_:
			var x_range := float(p_group.get("x_range", 200.0))
			var top_inset := float(p_group.get("top_inset", 40.0))
			enemy.position = Vector2(
				bounds.get_center().x + randf_range(-x_range, x_range),
				bounds.position.y + top_inset
			)


func _side_for_index(p_group: Dictionary, p_index: int) -> bool:
	var side := String(p_group.get("side", "alternate"))
	if side == "left":
		return true
	if side == "right":
		return false
	return p_index % 2 == 0
