class_name RaftConfig
extends Resource
## 木筏的配置文件


## 子弹准入口
@export_flags("UP", "RIGHT", "DOWN", "LEFT") var in_ports_mask: int = Direction.DOWN
## 子弹准出口，默认出口由 default_out_dir 配置
@export_flags("UP", "RIGHT", "DOWN", "LEFT") var out_ports_mask: int = Direction.UP
## 子弹默认出口
@export_enum("UP:1", "RIGHT:2", "DOWN:4", "LEFT:8") var default_out_dir: int = Direction.UP
## 子弹在木筏中心时的停留时间，单位为秒。有子弹停留时，尝试进入木筏的子弹会直接自刎归天
@export var stay_time: float = 0.0
## 为子弹添加的 buff 数组
@export var buffs: Array[BulletBuff] = []
