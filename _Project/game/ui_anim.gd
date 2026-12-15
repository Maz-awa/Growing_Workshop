class_name UiAnim
extends RefCounted
## 界面打开时的小动画：淡入 + 轻微回弹缩放 / 弹出脉冲。
## 统一放在这里，各面板调用同一套节奏，开合不再生硬。

## 弹出：透明度 0→1 + 缩放 0.92→1（回弹）。用于窗口、对话框、提示面板。
static func pop_in(p_control: Control, p_duration: float = 0.18) -> void:
	if p_control == null or not is_instance_valid(p_control):
		return
	p_control.modulate.a = 0.0
	p_control.scale = Vector2(0.92, 0.92)
	_pop_in_deferred(p_control, p_duration)


static func _pop_in_deferred(p_control: Control, p_duration: float) -> void:
	await p_control.get_tree().process_frame
	if p_control == null or not is_instance_valid(p_control) or not p_control.is_inside_tree():
		return
	if p_control.size.x > 0.0 and p_control.size.y > 0.0:
		p_control.pivot_offset = p_control.size * 0.5
	var tween := p_control.create_tween().set_parallel(true)
	tween.tween_property(p_control, "modulate:a", 1.0, p_duration) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(p_control, "scale", Vector2.ONE, p_duration) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## 淡入：只动透明度。用于整屏遮罩、手绘面板。
static func fade_in(p_control: CanvasItem, p_duration: float = 0.16) -> void:
	if p_control == null or not is_instance_valid(p_control):
		return
	p_control.modulate.a = 0.0
	var tween := p_control.create_tween()
	tween.tween_property(p_control, "modulate:a", 1.0, p_duration) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


## 脉冲：放大一下再回到 1。用于倒计时数字、按钮反馈。
static func pulse(p_control: Control, p_scale: float = 1.14, p_duration: float = 0.14) -> void:
	if p_control == null or not is_instance_valid(p_control):
		return
	if p_control.size.x > 0.0 and p_control.size.y > 0.0:
		p_control.pivot_offset = p_control.size * 0.5
	var tween := p_control.create_tween()
	tween.tween_property(p_control, "scale", Vector2(p_scale, p_scale), p_duration * 0.5) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(p_control, "scale", Vector2.ONE, p_duration * 0.5) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
