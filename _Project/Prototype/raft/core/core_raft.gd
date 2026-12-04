class_name CoreRaft
extends Raft
## 核心木筏
## 周期向外发射子弹
## 目前暂定为四向发射，具体的后面再说

signal core_fired(dir: int)

const FIRE_INTERVAL := 1.0
const DEFAULT_CORE_CONFIG := preload("res://_Project/Prototype/raft/core/core_config.tres")

## 是否允许发射，拼船阶段由阶段状态机关闭
var is_firing: bool = true

## 子弹发射的冷却计时
var _cooldown := 1.0


func _init() -> void:
	config = DEFAULT_CORE_CONFIG


func _ready() -> void:
	super()


func _physics_process(delta: float) -> void:
	if not is_firing:
		return

	_cooldown -= delta
	if _cooldown > 0.0:
		return
	_cooldown = FIRE_INTERVAL
	
	# 目前为了测试，只向上方发射子弹
	#for fire_dir in Direction.mask_to_dirs(config.out_ports_mask):
	for dir: int in [Direction.UP]:
		core_fired.emit(dir)


## 原型阶段的临时表现：核心用暖色，和普通木筏区分开
func _draw() -> void:
	var half := CELL_SIZE * 0.5
	var rect := Rect2(Vector2(-half, -half), Vector2(CELL_SIZE, CELL_SIZE))

	draw_rect(rect, Color(0.9, 0.35, 0.2, 0.45))
	draw_rect(rect, Color(1.0, 0.65, 0.3, 0.95), false, 2.0)
