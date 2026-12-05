class_name EnemyConfig
extends Resource

@export var max_hp: float = 3.0
@export var max_shield: float = 5.0
## 这个敌人在波次配置的字典里的键名
@export var key: StringName = &""
## 整体缩放比例，1.0 是基准大小。贴图、血条、碰撞箱一起缩放
@export var scale: float = 1.0

## 行为脚本，State 子类（状态机或单个状态）
@export var behavior_script: Script
## behavior_script 是状态机时，要注册的子状态脚本；为空则用状态机内部的默认
@export var state_scripts: Array[Script] = []
