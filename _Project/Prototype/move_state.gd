class_name MoveState
extends RefCounted
## 进行一次按帧移动时的状态数据
## 通过线性插值的方式计算当前坐标，保证动画表现与逻辑完全吻合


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


## 开始一次新的移动并初始化移动数据
func start(start_pos: Vector2, end_pos: Vector2, duration: float) -> void:
	start_position = start_pos
	end_position = end_pos
	total_duration_time = maxf(duration, 0.0001)
	elapsed_time = 0.0
	is_active = true


## 使此次移动的数据更新至 delta 秒后
func tick(delta: float) -> void:
	if is_active:
		elapsed_time += delta


## 返回当前插值位置
func get_current_position() -> Vector2:
	var t := clampf(elapsed_time / total_duration_time, 0.0, 1.0)
	return start_position.lerp(end_position, t)


## 返回此次移动是否已经结束
func is_finished() -> bool:
	return is_active and elapsed_time >= total_duration_time


## 停止此次移动
func stop() -> void:
	is_active = false
