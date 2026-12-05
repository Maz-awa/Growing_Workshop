class_name EnemyWave
extends Resource
## 一波敌人的配置
## 只描述「这一波由谁来驱动」，具体刷什么、刷几只、从哪刷、什么时候算结束
## 全部由行为脚本内部的状态自己决定和计算，这里不再持有任何具体数值


## 行为脚本，State 子类（状态机或单个状态）；为空时走 EnemyManager 的默认刷怪流程
@export var behavior_script: Script
## behavior_script 是状态机时，要注册的子状态脚本；为空则用状态机内部的默认
@export var state_scripts: Array[Script] = []
