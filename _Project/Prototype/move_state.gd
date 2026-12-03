class_name MoveState
extends RefCounted
## 进行一次按帧移动时的状态数据
## 通过线性插值的方式计算当前坐标，保证动画表现与逻辑完全吻合
## 用整数帧计数而非浮点秒，避免 "0.4999 < 0.5" 导致每段多跑一帧


## 此次移动的进行状态，false 表示暂停计算
var is_active := false
## 已经走过的帧数
var elapsed_frames := 0
## 此次移动总共需要多少帧
var total_frames := 0
## 起点坐标
var start_position := Vector2.ZERO
## 终点坐标
var end_position := Vector2.ZERO


## 开始一次新的移动并初始化移动数据
## duration 单位为秒，内部换算成物理帧数（四舍五入）
func start(start_pos: Vector2, end_pos: Vector2, duration: float) -> void:
	start_position = start_pos
	end_position = end_pos
	total_frames = maxi(int(round(duration * Engine.physics_ticks_per_second)), 1)
	elapsed_frames = 0
	is_active = true


## 使此次移动前进一帧
func tick() -> void:
	if is_active:
		elapsed_frames += 1


## 返回当前插值位置
func get_current_position() -> Vector2:
	var t := clampf(float(elapsed_frames) / float(total_frames), 0.0, 1.0)
	return start_position.lerp(end_position, t)


## 返回此次移动是否已经结束
func is_finished() -> bool:
	return is_active and elapsed_frames >= total_frames


## 停止此次移动
func stop() -> void:
	is_active = false
