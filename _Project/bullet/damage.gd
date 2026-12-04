class_name Damage
extends RefCounted
## 一次伤害结算携带的数据包
## 只作为传值对象使用，不存进资源


## 对护盾的伤害
var shield: float = 0.0
## 对本体的伤害
var body: float = 0.0
## 对能量的伤害，用于特殊木筏充能一类的判定
var energy: float = 0.0
