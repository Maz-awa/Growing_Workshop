class_name BulletCenterResult
extends RefCounted
## 木筏处理完一颗子弹后返回的信息


## 这颗子弹是否还要继续往前走
## 为 true 时 Raft 会按默认出口再请求生成一颗新子弹
var is_passable: bool = true
## 子弹在木筏中央的停留时间，单位为秒
var stay_time: float = 0.0
