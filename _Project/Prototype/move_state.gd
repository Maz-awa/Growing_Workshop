class_name MoveState
extends RefCounted
## 进行一次按帧移动时的状态数据


## 此次移动的进行状态，false 表示暂停计算
var is_active := false
## 当前已移动时间，单位为秒
var elapsed_time := 0.0
## 此次移动需要的总时间，单位为秒
var total_duration_time := 0.0
## 起点坐标
var start_position := Vector2.ZERO
## 终点坐标
var end_position := Vector2.ZERO


func start(start_pos: Vector2, end_pos: Vector2, duration: float) -> void:
	start_position = start_pos
	end_position = end_pos
	total_duration_time = maxf(duration, 0.0001)
	elapsed_time = 0.0
	is_active = true


func tick(delta: float) -> void:
	if is_active:
		elapsed_time += delta


## 返回当前插值位置（每帧从 start_position 重算，不累积误差）
func current() -> Vector2:
	var t := clampf(elapsed_time / total_duration_time, 0.0, 1.0)
	return start_position.lerp(end_position, t)


func finished() -> bool:
	return is_active and elapsed_time >= total_duration_time


func stop() -> void:
	is_active = false
