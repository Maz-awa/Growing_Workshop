class_name Damage
extends RefCounted
## 一次伤害结算携带的数据包
## 只作为传值对象使用，不存进资源

## 破甲值：先削减护盾，不穿透本体
var armor_break: float = 0.0
## 能量值：扣完剩余护盾后，溢出部分扣本体
var energy: float = 0.0