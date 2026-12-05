class_name BulletType
extends BulletBuff
## 子弹类型：一种特殊的 buff
## 每颗子弹只能挂一个，可以整体替换，不能叠加
## 是唯一能改变子弹行为（移动方式）的 buff


## 移动行为脚本，State 子类（状态机或单个状态）；为空时用默认直线
@export var behavior_script: Script
## behavior_script 是状态机时，要注册的子状态脚本；为空则用状态机内部的默认
@export var state_scripts: Array[Script] = []
## 子弹渲染颜色，先用 modulate 占位，以后可以换成材质或着色器
@export var modulate: Color = Color.WHITE
## 整体缩放比例，1.0 是基准大小。贴图和碰撞箱一起缩放
@export var scale: float = 1.0
## 速度倍率，1.0 是基准速度，会乘到 BulletData.move_speed 上
@export var speed_ratio: float = 1.0
## 命中后是否销毁自己。false 表示打穿继续飞，同一个目标只打一次
@export var is_destroy_on_hit: bool = true
