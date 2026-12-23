class_name BulletType
extends Resource
enum SpecialFlags {
	Fire,
	Apoptosis,
	Growth,
	Battery,
	Critical,
}
## 子弹类型：决定一颗子弹的行为与外观
## 承担「怎么飞、长什么样」，以及「这种飞行方式值不值原价」
## 每颗子弹只能挂一个，可以整体替换，不能叠加

## 移动行为脚本，State 子类（状态机或单个状态）；为空时用默认直线
@export var behavior_script: Script
## behavior_script 是状态机时，要注册的子状态脚本；为空则用状态机内部的默认
@export var state_scripts: Array[Script] = []
## behavior_script 是状态机时，要注册的子状态脚本；为空则用状态机内部的默认
@export var specialFlags: Array[SpecialFlags] = []
## 子弹渲染颜色，与 BulletData.tint 逐通道相乘后作为最终颜色
@export var modulate: Color = Color.WHITE
## 整体缩放比例，1.0 是基准大小。贴图和碰撞箱一起缩放
@export var scale: float = 1.0
## 速度倍率，1.0 是基准速度，会乘到 BulletData.move_speed 上
@export var speed_ratio: float = 1.0
## 伤害倍率，1.0 是原伤害，会乘到 BulletData.energy 上
## **弹药类模块不填小于 1 的值**（弹射 / 破甲……）：
## 「会拐弯」「能穿盾」这类形态优势不该用削伤害来换，
## 代价一律走 speed_ratio 或发射节拍这类玩家能直接看见的量
@export var damage_ratio: float = 1.0
## 破甲倍率，1.0 是原破甲，会乘到 BulletData.armor_break 上
@export var armor_break_ratio: float = 1.0
## 尾迹：一个尾迹采样点保留多久（秒）。越大拖得越长、消失越慢
## 普通弹短而淡；追踪弹明显一些、消失慢些（改在各自的 .tres 里）
@export var trail_life: float = 0.16
## 尾迹线宽（像素）；0 表示不画尾迹
@export var trail_width: float = 2.0
## 尾迹强度 0~1：越大越亮、越明显
@export var trail_strength: float = 0.5


func has_special_flag(p_flag: SpecialFlags) -> bool:
	return specialFlags.has(p_flag)
