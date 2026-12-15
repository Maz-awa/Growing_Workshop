extends Node2D
## 武器炮塔：挂在武器预制体里的「底座之上的可旋转部件」
##
## **现在只是占位绘制**：正式炮塔美术到位后，把 `_draw()` 换成 Sprite2D / 贴图
## 即可。旋转由 `Raft._tick_turret()` 通过 `global_rotation` 驱动（世界朝向，
## 独立于底座朝向），本节点本地 **+X 方向就是炮口朝向**，换图时保持这个约定，
## 炮口位置（`Raft.TURRET_MUZZLE_OFFSET_RATIO`）才对得上。
##
## 占位色沿用喷口那套「一眼看出还缺美术」的灰：深色描边 + 亮钢色内条，
## 转动时能清楚看出炮管指哪边
##
## **正式美术**：在武器预制体的 `Turret` 节点上设 `turret_texture`（PNG，本地 +X 为炮口方向），
## 贴图覆盖 `texture_span × texture_span` 世界像素、以轴心为中心（默认 32 = 2 格）；
## 设了贴图就不再画占位炮管。电磁炮已换（`_Project/Arts/rafts/armor_pierce_turret.png`：
## 八边形炮塔 + 两根平行加速线圈）。
##
## **多帧贴图**（导弹发射巢「打一发少一发」）：设 `turret_frames` 数组，下标 0 = 打空、最后一帧 = 装满，
## 由 `rack_remaining` 选帧；导弹状态经 `Raft.set_turret_rack_remaining()` 写入。设了 `turret_frames`
## 就优先按帧画，`turret_texture` 不再用。

@export var turret_texture: Texture2D:
	set(value):
		turret_texture = value
		queue_redraw()
## 多帧贴图：下标 0 = 打空，依次到满（导弹发射巢：剩余 4/3/2/1/0 发）；优先级高于 `turret_texture`
@export var turret_frames: Array[Texture2D] = []:
	set(value):
		turret_frames = value
		queue_redraw()
## 当前剩余装填数（0..turret_frames.size()-1），由导弹状态通过 `Raft.set_turret_rack_remaining()` 写入
@export var rack_remaining: int = 0:
	set(value):
		if rack_remaining == value:
			return
		rack_remaining = value
		queue_redraw()
## 贴图覆盖的世界边长（像素）；贴图中心 = 轴心（本地原点）
@export var texture_span: float = 32.0:
	set(value):
		texture_span = value
		queue_redraw()
## 炮口蓄能进度（0~1，激光炮发射前炮口逐渐变亮）；由 Raft.set_turret_charge() 写入
@export var charge_ratio: float = 0.0:
	set(value):
		var clamped := clampf(value, 0.0, 1.0)
		if is_equal_approx(charge_ratio, clamped):
			return
		charge_ratio = clamped
		queue_redraw()
## 炮口到轴心的距离（世界像素），由 Raft 在初始化时按 config.turret_muzzle_ratio 写入
var _muzzle_offset: float = BARREL_TIP

## 蓄能光晕颜色（紫，与激光炮贴图一致）
const CHARGE_COLOR := Color(0.78, 0.55, 1.0)
const CHARGE_CORE := Color(1.0, 0.94, 1.0)

## 深色描边（炮管轮廓 / 轴心底）
const DARK := Color(0.06, 0.08, 0.12, 0.95)
## 亮钢色（炮管 / 轴心环），压在深色描边上才在深蓝底板上看得清
const METAL := Color(0.78, 0.82, 0.90, 1.0)
## 炮管从轴心前方多远开始（世界像素）
const BARREL_START: float = 1.6
## 炮管半宽
const BARREL_HALF_WIDTH: float = 1.25
## 炮管描边外扩量
const BARREL_OUTLINE: float = 0.7
## 炮口到轴心的距离。开火时子弹从这个位置出生，见 Raft.TURRET_MUZZLE_OFFSET_RATIO
const BARREL_TIP: float = 8.0
## 轴心底圆半径与亮环半径
const HUB_RADIUS: float = 2.8
const HUB_RING_RADIUS: float = 2.0


func _draw() -> void:
	if not turret_frames.is_empty():
		var frame := turret_frames[clampi(rack_remaining, 0, turret_frames.size() - 1)]
		if frame != null:
			var half := texture_span * 0.5
			draw_texture_rect(frame, Rect2(-half, -half, texture_span, texture_span), false)
			_draw_charge_glow()
			return
	if turret_texture != null:
		var half := texture_span * 0.5
		draw_texture_rect(turret_texture, Rect2(-half, -half, texture_span, texture_span), false)
		_draw_charge_glow()
		return
	# 炮管：先画外扩一圈的深色描边，再画里面的亮钢色条
	draw_rect(
		Rect2(
			BARREL_START,
			-BARREL_HALF_WIDTH - BARREL_OUTLINE,
			BARREL_TIP - BARREL_START,
			(BARREL_HALF_WIDTH + BARREL_OUTLINE) * 2.0,
		),
		DARK,
		true,
	)
	draw_rect(
		Rect2(
			BARREL_START,
			-BARREL_HALF_WIDTH,
			BARREL_TIP - BARREL_START - BARREL_OUTLINE,
			BARREL_HALF_WIDTH * 2.0,
		),
		METAL,
		true,
	)
	# 轴心：深色底圆 + 亮色环，压住中心图标的一部分，读作「炮塔转轴」
	draw_circle(Vector2.ZERO, HUB_RADIUS, DARK)
	draw_arc(Vector2.ZERO, HUB_RING_RADIUS, 0.0, TAU, 20, METAL, 1.2, true)
	_draw_charge_glow()


## 炮口蓄能光晕：charge_ratio 0→1 炮口逐渐变亮（激光炮发射前）
func _draw_charge_glow() -> void:
	if charge_ratio <= 0.01:
		return
	var muzzle := Vector2(_muzzle_offset, 0.0)
	var r := 1.2 + charge_ratio * 3.2
	draw_circle(muzzle, r * 2.4, Color(CHARGE_COLOR.r, CHARGE_COLOR.g, CHARGE_COLOR.b, 0.16 * charge_ratio))
	draw_circle(muzzle, r * 1.5, Color(CHARGE_COLOR.r, CHARGE_COLOR.g, CHARGE_COLOR.b, 0.32 * charge_ratio))
	draw_circle(muzzle, r * 0.8, Color(CHARGE_CORE.r, CHARGE_CORE.g, CHARGE_CORE.b, 0.85 * charge_ratio))


## 供 `Raft.set_turret_charge()` 调用：设置炮口蓄能进度 0~1
func set_charge_ratio(p_ratio: float) -> void:
	charge_ratio = p_ratio


## 供 `Raft._init_turret()` 调用：设置炮口距离（世界像素）
func set_muzzle_offset(p_offset: float) -> void:
	_muzzle_offset = p_offset


## 供 `Raft.set_turret_rack_remaining()` 调用：设置当前剩余装填数（只有多帧贴图才有意义）
func set_rack_remaining(p_count: int) -> void:
	rack_remaining = p_count
