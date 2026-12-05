class_name EnemyWave
extends Resource
## 一波敌人的配置
## 具体怎么刷由 behavior_script 决定，原理和木筏、敌人一致：
## 可以是一个状态机，也可以是一个状态，编写者自己决定


## 这一波的敌人模板
@export var enemy_config: EnemyConfig
## 这一波生成多少只
@export var enemy_count: int = 5
## 两只之间隔多少物理帧
@export var spawn_interval_frames: int = 60
## 从哪条横线上生成
@export var spawn_y: float = -280.0
## 横向随机范围
@export var spawn_x_range: float = 200.0


## 行为脚本，State 子类（状态机或单个状态）；为空时走 EnemyManager 的默认刷怪流程
@export var behavior_script: Script
## behavior_script 是状态机时，要注册的子状态脚本；为空则用状态机内部的默认
@export var state_scripts: Array[Script] = []
