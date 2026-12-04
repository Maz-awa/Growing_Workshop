class_name BulletType
extends BulletBuff
## 子弹类型：一种特殊的 buff
## 每颗子弹只能挂一个，可以整体替换，不能叠加
## 是唯一能改变子弹行为（移动方式）的 buff


## 移动状态机脚本，为空时子弹退回内置直线移动
@export var state_machine_script: Script
## 状态目录，空表示用状态机脚本同级的 states/
@export var states_dir_path: String
## 初始状态 key
@export var initial_state_key: StringName = &"straight"
