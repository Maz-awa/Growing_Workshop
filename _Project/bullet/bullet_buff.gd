class_name BulletBuff
extends Resource
## 挂在子弹上的伤害修正
## 每种伤害类型各自有加算值和乘算值，互不影响
## 每个 buff 对每种类型都是一个独立的乘区，不分组


## 对护盾的加算值
@export var shield_flat: float = 0.0
## 对护盾的乘算加成，0.2 表示 +20%
@export var shield_mult: float = 0.0

## 对本体的加算值
@export var body_flat: float = 0.0
## 对本体的乘算加成
@export var body_mult: float = 0.0

## 对能量的加算值
@export var energy_flat: float = 0.0
## 对能量的乘算加成
@export var energy_mult: float = 0.0
