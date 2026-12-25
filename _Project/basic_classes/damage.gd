class_name Damage
extends RefCounted
## 一次伤害结算携带的数据包
## 只作为传值对象使用，不存进资源

## 破甲值：目标有护盾时计入本次伤害（能量 + 破甲）；目标无护盾时不参与结算
var armor_break: float = 0.0
## 能量值：基础伤害；护盾先消耗，溢出部分扣本体
var energy: float = 0.0