class_name BoundsWall
extends Entity
## 四面碰撞墙：只给弹射子弹提供确定的反射面，不吃伤害、不参与任何玩法判定
##
## 为什么必须是 Area2D 而不是 StaticBody2D：
## Bullet._sweep() 用的是 PhysicsShapeQueryParameters2D 且 collide_with_bodies = false，
## 它同时被 cast_motion() 和 intersect_shape() 共用。StaticBody2D 的墙既不会被扫掠拦住，
## 也不会出现在 intersect_shape() 的结果里——写 StaticBody2D 等于墙不存在。
##
## 为什么继承 Entity：Bullet._sweep() 里用 `collider is Entity` 做筛选，
## 不是 Entity 的碰撞体一律被排除，墙会被当成无关对象跳过。
## 墙不是 Ship 也不是 Raft，所以 Bullet._can_interact_with() 会放它通过，
## 而 _apply_damage() 开头 `if not (p_entity is Ship): return` 让造伤自然空转，
## 只走弹射——不需要为墙单独写分支。

## 面的朝向：1 = 朝上、2 = 朝右、4 = 朝下、8 = 朝左（与 Direction 一致）
## 用来回答「子弹从哪一侧撞上来」，法线就取这个方向
@export_enum("UP:1", "RIGHT:2", "DOWN:4", "LEFT:8") var facing: int = Direction.UP


## 按面朝向给法线，而不是按圆心连线
## 墙是长条矩形，圆心连线在斜角处会给出奇怪的方向，子弹会贴着墙滑走；
## 固定用面法线，反射方向永远是「弹回场内」这一个确定解
##
## 法线必须指向场内，与 Ship.get_hit_normal 的约定一致：两者都返回
## 「子弹该飞往的那一侧」。facing 记的是这面墙在游玩区的哪一边，
## 所以法线取它的反方向。取同向会让法线指向场外，
## Bullet._handle_ricochet 里那个「修正是否跑进墙里」的判断恒为真，
## 弹射抖动会被整段丢弃，子弹只会沿纯镜面反射来回弹
func get_hit_normal(_p_from: Vector2) -> Vector2:
	return Direction.dir_to_vec2(Direction.opposite(facing))