class_name WaveState
extends State
## 波次行为基类
## 宿主由 WaveStateMachine 或 EnemyManager 在注册/创建时注入

## 生成敌人用的管理器
var manager: EnemyManager
## 这一波的数据
var wave: EnemyWaveConfig
