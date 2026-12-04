class_name RaftPlacement
extends Resource
## 一块木筏在船上的初始摆放信息

## 生成用的场景，为空时用 RaftManager 的默认木筏场景
@export var scene: PackedScene
## 木筏配置，为空时用场景里自带的配置
@export var config: RaftConfig
## 格子坐标
@export var cell: Vector2i = Vector2i.ZERO
## 朝向
@export_enum("UP:1", "RIGHT:2", "DOWN:4", "LEFT:8") var raft_rot: int = Direction.UP
