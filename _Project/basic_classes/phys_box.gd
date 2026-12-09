class_name PhysBox
extends Node2D
## 可被撞动的方形刚体。**零场景依赖**：自绘矩形，复制这个节点就是多一块
##
## 它只负责「积分 + 回答几何问题」，碰撞结算在 PhysicsWorld 里。
## 四个接口方法的名字与语义见 physics_world.gd 文件头，改动必须同步
##
## ⚠️ **不自带碰撞体（CollisionShape2D / Area2D）**：
## PhysicsWorld 用的是解析几何（SAT），不查物理空间。
## 加一个碰撞体进去，子弹会开始撞它，那是另一套系统的事，不要混

## 边长，像素
@export var size: Vector2 = Vector2(32.0, 32.0)

## 质量。惯量按矩形公式 `m·(w²+h²)/12` 自动算，不单独暴露
## 调大 = 更难推动、撞起来更「重」
@export var mass: float = 4.0

## 线速度，像素/秒
var velocity: Vector2 = Vector2.ZERO

## 角速度，弧度/秒
var angular_velocity: float = 0.0

## 线性阻尼，每秒衰减到该比例。1.0 表示不衰减
## **必须用 pow(damping, delta)**：直接每帧乘的话，高刷屏上衰减快一倍多，
## 表现为「方块滑行距离随帧率变」，且完全不报错
@export var linear_damping: float = 0.94

## 角阻尼。比船的（0.6）柔和得多，撞完看得出它在慢慢转停
@export var angular_damping: float = 0.92

## 速度死区，像素/秒。低于它直接归零
## 指数衰减永远到不了 0，不加死区方块会一直「飘」到天荒地老
const VELOCITY_EPSILON: float = 1.0

## 角速度死区，弧度/秒
const ANGULAR_EPSILON: float = 0.01

## 自绘颜色。**用常量而不是 @export**：这只是一个占位方块，
## 真做美术时会换成 Sprite2D，颜色留在代码里不会挡路
const FILL_COLOR: Color = Color(0.62, 0.52, 0.38, 0.9)
const OUTLINE_COLOR: Color = Color(0.9, 0.82, 0.66, 1.0)


func _ready() -> void:
	# 用 queue_redraw 而不是直接调 _draw()：_ready 时节点未必已经进入
	# 可绘制的状态，直接调可能画出一次空白。交给引擎在下一帧统一处理
	queue_redraw()


func _physics_process(delta: float) -> void:
	if velocity == Vector2.ZERO and angular_velocity == 0.0:
		return

	# 阻尼一律按 delta 归一，理由见 linear_damping 的注释
	velocity *= pow(linear_damping, delta)
	angular_velocity *= pow(angular_damping, delta)

	if velocity.length_squared() < VELOCITY_EPSILON * VELOCITY_EPSILON:
		velocity = Vector2.ZERO
	if absf(angular_velocity) < ANGULAR_EPSILON:
		angular_velocity = 0.0

	if velocity == Vector2.ZERO and angular_velocity == 0.0:
		return

	global_position += velocity * delta
	rotation += angular_velocity * delta


## 世界空间的四个角。顺序无所谓，SAT 会自己找边
## **每次现算而不是缓存**：位置和旋转每帧都变，缓存必然过期
func get_collision_polys_world() -> Array:
	var half := size * 0.5
	return [PackedVector2Array([
		global_transform * Vector2(-half.x, -half.y),
		global_transform * Vector2(half.x, -half.y),
		global_transform * Vector2(half.x, half.y),
		global_transform * Vector2(-half.x, half.y),
	])]


## 质心就是节点原点。**方块是均匀矩形，几何中心与质心重合**，
## 不像格子船那样要按格心加权求和
func get_collision_centroid_world() -> Vector2:
	return global_position


func get_inv_mass() -> float:
	return 1.0 / maxf(mass, 0.0001)


## 均匀矩形的转动惯量 I = m(w² + h²)/12
##
## ⚠️ 与船的 `ship_inertia`（按格心做 Σm·r²，且是**裸值**不乘 inertia_scale）
## 口径不同，这是**故意的**：船的质量离散在格点上，格心求和就是它的既有定义；
## 方块是连续实体，矩形公式更准。两者各自独立，混用不会出错
func get_inv_inertia() -> float:
	var i := mass * (size.x * size.x + size.y * size.y) / 12.0
	return 1.0 / maxf(i, 0.0001)


func _draw() -> void:
	var half := size * 0.5
	var rect := Rect2(-half, size)
	draw_rect(rect, FILL_COLOR, true)
	draw_rect(rect, OUTLINE_COLOR, false, 2.0)
	# 一条对角线，让旋转看得出来。纯正方形没有参照物时转了也看不出
	draw_line(Vector2(-half.x, -half.y), Vector2(half.x, half.y), OUTLINE_COLOR, 1.0)