class_name EnemyWaveConfig
extends Resource
## 一波敌人的配置
## 只描述「这一波由谁来驱动、能用哪些敌人」，具体刷什么、刷几只、从哪刷、
## 什么时候算结束，全部由行为脚本内部的状态自己决定和计算


## 这一波可用的敌人配置
## key 用 EnemyConfig.key，value 是对应的 EnemyConfig
@export var enemy_configs: Dictionary = {}

## 行为脚本，State 子类（状态机或单个状态）；为空时走 EnemyManager 的默认刷怪流程
@export var behavior_script: Script
## behavior_script 是状态机时，要注册的子状态脚本；为空则用状态机内部的默认
@export var state_scripts: Array[Script] = []


## 按 key 取敌人配置，找不到时报警并返回空
func get_enemy_config(p_key: StringName) -> EnemyConfig:
	var config := enemy_configs.get(p_key) as EnemyConfig
	if config == null:
		push_error("EnemyWaveConfig 里没有 key 为 %s 的敌人配置" % p_key)
	return config
