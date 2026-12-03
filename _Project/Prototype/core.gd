class_name Core
extends Raft
## 船体核心：同时是发射源与一个特殊的木筏
## 不接受任何子弹进入（in_ports_mask = 0），只负责按固定周期向外发射

signal core_fired(dir: int)

const FIRE_INTERVAL := 1.0
## 核心的默认配置，不接受进入、四面可发射
const DEFAULT_CORE_CONFIG := preload("res://_Project/Prototype/core_config.tres")

var _cooldown := 1.0


func _init() -> void:
	config = DEFAULT_CORE_CONFIG


func _ready() -> void:
	super()


func _physics_process(delta: float) -> void:
	_cooldown -= delta
	if _cooldown > 0.0:
		return
	_cooldown = FIRE_INTERVAL

	for dir: int in [Direction.UP]:
		core_fired.emit(dir)
