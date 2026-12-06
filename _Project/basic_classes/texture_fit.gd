@tool
class_name TextureFit
extends Sprite2D
## 贴图尺寸适配
## 用「目标尺寸反算 scale」，而不是在场景里手填 scale——
## 硬编码 scale 一旦换了贴图分辨率就会整体显示错误，这正是前几次改动踩的坑
##
## 挂在任何 Sprite2D 上，填 target_size 即可；也可以直接调静态 calc_scale()

## 目标显示尺寸（像素）
## 任一轴填 0 表示该轴按贴图原始尺寸算，两轴都填 0 则等价于 1 倍缩放
@export var target_size: Vector2 = Vector2.ZERO:
	set(value):
		target_size = value
		refit()

## 是否保持宽高比
## 开：等比缩放到刚好塞进 target_size 的框内（取两轴中更小的比例，不会溢出）
## 关：直接拉伸到 target_size，允许变形
@export var keep_aspect: bool = true:
	set(value):
		keep_aspect = value
		refit()

## 静默失败次数只在第一次报告，避免每帧刷屏
var _warned: bool = false


func _ready() -> void:
	refit()


## 按当前 texture 与参数重算缩放
## 换过贴图之后要手动调一次，属性改动会自动调
func refit() -> void:
	if texture == null:
		return

	var tex_size := texture.get_size()
	var new_scale := calc_scale(tex_size, target_size, keep_aspect)
	if new_scale == Vector2.ZERO:
		if not _warned:
			_warned = true
			push_warning("TextureFit：%s 的贴图尺寸无效（%s），未缩放" % [name, tex_size])
		return

	_warned = false
	scale = new_scale


## 算缩放：贴图尺寸 + 目标尺寸 + 是否等比
## 返回 Vector2.ZERO 表示无法计算（尺寸非法）
## 拆成静态方法是为了让不方便挂节点的代码（比如运行时换贴图的木筏）也能复用同一套算法
static func calc_scale(p_tex_size: Vector2, p_target_size: Vector2, p_keep_aspect: bool = true) -> Vector2:
	if p_tex_size.x <= 0.0 or p_tex_size.y <= 0.0:
		return Vector2.ZERO

	# 目标为零的轴按贴图原尺寸补，这样只填一轴也能用
	var target := p_target_size
	if target.x <= 0.0:
		target.x = p_tex_size.x
	if target.y <= 0.0:
		target.y = p_tex_size.y

	if not p_keep_aspect:
		return Vector2(target.x / p_tex_size.x, target.y / p_tex_size.y)

	# 等比：取更小的比例，保证缩放后两轴都不超出目标框
	var ratio := minf(target.x / p_tex_size.x, target.y / p_tex_size.y)
	return Vector2.ONE * ratio


## 按「最长边不超过 p_max_side」算缩放，等比
## 正方形、长方形贴图都能用，是最常用的钳制方式
static func calc_scale_max_side(p_tex_size: Vector2, p_max_side: float) -> Vector2:
	if p_max_side <= 0.0:
		return Vector2.ZERO
	return calc_scale(p_tex_size, Vector2(p_max_side, p_max_side), true)