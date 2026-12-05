class_name BulletType
extends BulletBuff
## 子弹类型：一种特殊的 buff
## 每颗子弹只能挂一个，可以整体替换，不能叠加
## 是唯一能改变子弹行为（移动方式）的 buff


## 移动行为脚本，State 子类（状态机或单个状态）；为空时用默认直线
@export var behavior_script: Script
## behavior_script 是状态机时，要注册的子状态脚本；为空则用状态机内部的默认
@export var state_scripts: Array[Script] = []
