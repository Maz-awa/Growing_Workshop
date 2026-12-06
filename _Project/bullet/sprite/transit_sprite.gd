class_name TransitSprite
extends Sprite2D
## 舱内动画弹：只有贴图和颜色，不持有任何数据、不绑信号、不做判断
## 挂在船下、用局部坐标移动，船怎么动它都跟着，永远贴合木筏

## 显示边长，格子 16 的约五分之一，比真实子弹小一点
const FIT_SIZE: float = 3.0


## 飞完一段之后的回调，由 BulletManager 设置，用来回池
var _on_finished: Callable


func _ready() -> void:
	set_physics_process(false)
	_fit_texture()
	
	
## 按贴图实际分辨率算缩放，不在场景里写死 scale
## 写死 scale 的话，一换贴图分辨率就整体偏大偏小
func _fit_texture() -> void:
	if texture == null:
		return
	scale = TextureFit.calc_scale_max_side(texture.get_size(), FIT_SIZE)


## 从 p_from 飞到 p_to，都是局部坐标
## 时长由逻辑侧的 n 帧换算，动画只是照着走同样长的时间
func play(p_from: Vector2, p_to: Vector2, p_duration: float, p_on_finished: Callable) -> void:
	position = p_from
	modulate = Color.WHITE
	_on_finished = p_on_finished
	
	if p_duration <= 0.0:
		_finish()
		return
		
	var tween := create_tween()
	tween.tween_property(self, "position", p_to, p_duration)
	tween.tween_callback(_finish)
	
	
## 直接结束，清场时用
func cancel() -> void:
	if is_instance_valid(self):
		_on_finished = Callable()
		queue_free()
		
		
func _finish() -> void:
	var callback := _on_finished
	_on_finished = Callable()
	if callback.is_valid():
		callback.call(self)
	else:
		queue_free()