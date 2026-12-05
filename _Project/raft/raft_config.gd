class_name RaftConfig
extends Resource
## 木筏的配置文件


## 显示名，拼船候选池里用
@export var display_name: String = ""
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
## 子弹经过这块木筏后要换成的类型，留空表示不改变类型
@export var bullet_type: BulletType

## 是否作为核心木筏，核心会按 fire_interval_frames 周期向外发射
@export var is_core: bool = false
## 核心的发射间隔帧数，is_core 为 false 时无效
@export var fire_interval_frames: int = 30
## 木筏整体的颜色调制，核心用暖色区分
@export var modulate: Color = Color.WHITE

## 木筏贴图，为空时用 Raft.DEFAULT_TEXTURE
@export var texture: Texture2D
## 中心盖板贴图，为空时用木筏贴图
@export var center_texture: Texture2D
## 停留状态的表现脚本，为空时用默认的占用闪烁
@export var visual_state_script: Script
## 行为状态机脚本，为空表示只做基础端口路由
@export var state_machine_script: Script
## 行为状态目录，空表示用状态机脚本同级的 states/
@export var states_dir_path: String
## 行为初始状态 key
@export var initial_state_key: StringName = &"normal"
