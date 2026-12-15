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

@export var turret_texture: Texture2D:
	set(value):
		turret_texture = value
		queue_redraw()
## 贴图覆盖的世界边长（像素）；贴图中心 = 轴心（本地原点）
@export var texture_span: float = 32.0:
	set(value):
		texture_span = value
		queue_redraw()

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
	if turret_texture != null:
		var half := texture_span * 0.5
		draw_texture_rect(turret_texture, Rect2(-half, -half, texture_span, texture_span), false)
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
