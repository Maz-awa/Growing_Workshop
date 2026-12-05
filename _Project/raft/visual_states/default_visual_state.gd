extends RaftVisualState
## 默认表现：木筏被占用时中心亮起来，空闲时恢复原色

const GLOW_MIN := 1.0
const GLOW_MAX := 1.8
const GLOW_SPEED := 6.0

var _elapsed_time: float = 0.0


func _init() -> void:
	state_name = &"default"


func _on_enter() -> void:
	_elapsed_time = 0.0
	_apply_glow(GLOW_MIN)


func _physics_update(delta: float) -> void:
	if raft == null:
		return

	if not raft.is_occupied:
		_elapsed_time = 0.0
		_apply_glow(GLOW_MIN)
		return

	_elapsed_time += delta
	var wave := sin(_elapsed_time * GLOW_SPEED) * 0.5 + 0.5
	_apply_glow(lerpf(GLOW_MIN, GLOW_MAX, wave))


func _apply_glow(p_value: float) -> void:
	if raft != null:
		raft.set_center_glow(p_value)
