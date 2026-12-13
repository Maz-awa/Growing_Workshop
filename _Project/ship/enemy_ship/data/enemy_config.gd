class_name EnemyConfig
extends Resource

@export var max_hp: float = 3.0
@export var max_shield: float = 5.0

## 护盾自动恢复：距上次挨打多少秒后开始回盾，<= 0 表示从不恢复
## 有延迟才叫「护盾」而不是「第二条血条」：玩家打一轮爆发能压住它，
## 但停下来磨嘴皮就会看到它回满，逼玩家在窗口期内把输出打足
@export var shield_regen_delay: float = 2.0
## 开始恢复后每秒回多少（按 max_shield 的比例）
## 0.1 = 每秒回 10%，基础敌人 10 盾时是 1/秒、约 10 秒回满
## 上限只有 10 盾，回得再快也只是把「破甲磨掉的减伤」补回来，不会变成第二条血条
@export var shield_regen_rate: float = 0.1
## 这个敌人在波次配置的字典里的键名
@export var key: StringName = &""
## 整体缩放比例，1.0 是基准大小。贴图、血条、碰撞箱一起缩放
@export var scale: float = 1.0

## 行为脚本，State 子类（状态机或单个状态）
@export var behavior_script: Script
## behavior_script 是状态机时，要注册的子状态脚本；为空则用状态机内部的默认
@export var state_scripts: Array[Script] = []
