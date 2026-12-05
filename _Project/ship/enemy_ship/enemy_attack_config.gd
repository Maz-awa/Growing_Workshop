class_name EnemyAttackConfig
extends Resource
## 一种攻击方式的参数
## 攻击参数属于状态，不属于敌人本体：不会攻击的敌人根本不需要这些字段

## 触发攻击的距离
@export var attack_range: float = 200.0
## 两次攻击之间的物理帧间隔
@export var attack_interval_frames: int = 60
## 发射用的子弹模板
@export var bullet_data: BulletData
