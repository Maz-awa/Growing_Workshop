# 实现笔记

给下一个接手的人 / AI 看：逐接口的实现细节、坑和遗留。

**分工**：这份讲「某个类为什么长这样、哪里容易错」；
`交接文档-第4棒.md` 讲「现在是什么状态、还缺什么、数值多少」。两份不要互相复制。

阅读顺序：基础类 → 物理 → 子弹 → 木筏（耦合最紧的三块）→ 船 / 敌人 / BOSS → 场景与流程 → 全局服务。

---

## 0. 项目本质

纯 GDScript，Godot 4.7。**行为用「配置资源 + 状态脚本」描述，很少写子类。**

```
Entity (Area2D)
├── Ship (Area2D)
│   ├── PlayerShip
│   └── EnemyShip ── BossShip（继承，不另起类型）
└── Bullet (Area2D)
   ↑ 另有 BoundsWall extends Entity（只当反射面）
Raft extends Entity（木筏本身也是 Area2D，只为"被子弹打中"）
```

其余都是 `Resource`（配置）、`RefCounted`（状态 / 数值）、`Node2D`（管理器、场景）。

判断依据：**换数值或换动作顺序 → 用配置；出现全新的实体类型 → 才考虑加类。**

---

## 1. 基础类

### `Entity extends Area2D`（`basic_classes/entity.gd`）

```gdscript
signal entity_entered(entity: Entity)

func _ready() -> void:          # 实函数：连 area_entered → _on_area_entered，再调 _on_ready()
func _on_ready() -> void:       # 钩子
func get_aim_position() -> Vector2   # 默认 global_position
func take_damage(_damage: Damage) -> float   # 默认 0；Ship 覆写
func get_hit_normal(p_from: Vector2) -> Vector2  # 默认按圆算；BoundsWall 按面法线
```

`_on_ready` 是唯一初始化钩子，`Ship._ready` 与 `Bullet._on_ready` 都靠它。

### `State extends RefCounted`（`basic_classes/state.gd`）

实函数管门禁，子类只覆写下划线钩子：

```
on_enter() / on_exit() / update(delta) / physics_update(delta)
_on_enter() / _on_exit() / _update(delta) / _physics_update(delta)
change_state_to(key)
```

- **`is_alive` 默认 false**，`on_enter()` 之后才是 true。`physics_update` 在没进入前什么都不做。
- **状态实例是复用的**：切换只换 `_current`，不重新 `new()`。**所有可变字段必须在 `_on_enter` 里重置**。

### `StateMachine extends State`

本身也是 State，所以可以嵌套（木筏 / 敌人 / 子弹 / 波次都是这套）。

```gdscript
initial_state_key       # on_enter 时自动切进去
state_scripts           # 外部配置的子状态
default_state_scripts   # 子类 _init 里填
register_state / register_state_from_script / change_state / change_state_by_key
get_current_state / restart_state
can_handle(next)        # 子类覆写成 `next is XxxState`
_setup_state(state)     # 钩子：注入宿主依赖，返回 false 拒绝注册
```

- `fallback_state` / `allowed_state_script` 是历史残留，实际永远为空（所有子类都覆写了 `can_handle`）。
- 目录自动注册已删除，**不要恢复**：木筏 / 敌人 / 波次的状态目录各不相同。

### `Direction`

位掩码工具类：`UP=1 RIGHT=2 DOWN=4 LEFT=8 NONE=0 ALL=15`。

`dir_rotate(dir, rot, reverse)`、`mask_rotate(mask, rot)`、`opposite`、`has`、`mask_to_dirs`、
`dir_to_vec2`、`dir_to_angle`。**不要把它改成 enum**，`mask_rotate` 依赖位运算。

### `Damage` / `TextureFit`

- `Damage`：`armor_break` + `energy` 两个字段，纯传值。
- `TextureFit`：按贴图尺寸反算 `scale`（`calc_scale` / `calc_scale_max_side`），别在场景里手填 scale。

---

## 2. 物理

### `PhysicsWorld`（`basic_classes/physics_world.gd`）

通用刚体解算器：**只解算，不积分**。body 自己在 `_physics_process` 里积分位置/速度，
本节点在它们之后统一结算（靠 `process_physics_priority = 100`，**不是**树序）。

body 只需实现四个方法（duck typing）：`get_collision_polys_world()` / `get_collision_centroid_world()` /
`get_inv_mass()` / `get_inv_inertia()`，外加可写字段 `velocity` / `angular_velocity` / `global_position`。

- 恢复系数 `RESTITUTION = 0.25`；低于 `RESTITUTION_THRESHOLD = 5` px/s 不反弹（防贴墙抖动）。
- 四面边界是**内部静态壳**（`STATIC_THICKNESS = 64`，贴 `move_bounds`），不是节点。
- 给 `bodies` 赋值必须 `assign()`，直接赋数组字面量是运行时类型错误。
- 船的 `invI` 用 `ship_inertia` **裸值**（碰撞侧），推进器那边才乘 `inertia_scale`。

### `PhysBox`

可撞动的方块，自绘、零场景依赖（没有 CollisionShape2D）。质量 + 矩形惯量。

---

## 3. 子弹

### 舱内（数据 + 动画）

`BulletData extends Resource`：`faction` / `move_speed` / `energy` / `armor_break` /
`ricochet_left` / `pellet_count` / `bullet_type` / `tint`；`MIN_VALUE = 0.5`；
`get_modulate()`（有类型时用类型色，忽略 tint）；`make_damage()`。

`BulletType extends Resource`：`behavior_script` / `state_scripts` / `modulate` / `scale` /
`speed_ratio` / `damage_ratio` / `armor_break_ratio`。**一颗弹只能挂一个类型**。

`TransitSprite extends Sprite2D`：纯贴图 + tween + 回池回调，**不持有数据、不做判断**。

`BulletManager extends Node2D` 管两件事：

1. **动画池**：`play_transit()` 从出口沿方向飞固定 `TRANSIT_DISTANCE = 16`（一格），
   每个「出口面段」最多同时 `MAX_TRANSIT_PER_PORT = 5` 个（按实例 id + 方向 + 面段计），超了直接不播。
2. **真实子弹发射**：`request_launch()` 攒进 `_pending_launches`，`_physics_process` 末尾统一发射。
   散射：总量 `energy × SCATTER_DAMAGE_BONUS(1.5)`，按 `pellet_count` 均分；
   总张角 `SCATTER_TOTAL_DEGREE = 160°`，按弹数分，除以 `count` 而不是 `count-1`。

**路由不在 manager 里**：谁收谁发全由木筏的连接图决定。

### 船外（真实子弹）

`Bullet extends Entity`，场景里 `collision_layer = 2`、`collision_mask = 1`、`monitoring = false`
（判定靠扫掠，不靠信号）。

- `_physics_process`：先判 `despawn_bounds` 出界 + `MAX_LIFETIME`，再 `behavior.physics_update()`
  （有行为时），没有行为走内置 `move_straight()`。
- `_sweep()`：`cast_motion` 求「撞前能走多远」，在 `fractions[1]` 的位置 `intersect_shape` 查是谁；
  **返回给调用方的分数是 `fractions[0]`**。扫到不该交互的对象就加进 `exclude_rids` 重扫。
- `_can_interact_with()`：墙一律交互；木筏只在**敌方子弹**时交互；船按 `faction` 互斥，
  且 `has_hit()` 过的不再交互。
- `_on_hit()`：先造伤（`take_damage` + 飘字），再弹射（`ricochet_left <= 0` 就 `die()`，
  否则按法线反射 + `RICOCHET_JITTER_DEGREE = 20°` 抖动）。

`BoundsWall extends Entity`：四面反射面。**必须是 Area2D**（`collide_with_bodies = false`），
法线取 `opposite(facing)`（指向场内）。

---

## 4. 木筏

### `PortKind` / `RaftConfig`

`PortKind`：`NONE=0 / INPUT=1 / OUTPUT=2`（枚举，不是位掩码）。

`RaftConfig extends Resource` 的字段：

```
display_name  size(1..5)  ports   # ports 的 key 是 Direction 值，value 是 kind 或逐面段 Array
run_interval  fire_interval       # 链内节拍 / 真实发射节拍（秒）
auto_tick  is_core  generates_ammo  can_fire
energy_ratio  armor_break_ratio  speed_ratio  pellet_count_delta  ricochet_delta  bullet_type
price  prefab_scene  visual_state_script  behavior_script  state_scripts
```

`can_fire` 是「有没有枪」：只有 普通 / 破甲弹 / 重炮 的 `.tres` 填了 `true`。
`get_port_kind()` 整边判，`get_segment_kind()` 逐面段判，`validate_ports()` 只查「一个口都没有」。

### `Raft extends Entity`

锚点 `cell` 是**旋转后包围盒的左上格**；`get_center()` 换算成像素中心。

- 几何：`rotated_size` / `occupied_cells` / `segment_local_cell` / `rotate_cell_offset`，
  全是 static——拼船校验时手上还没有实例。
- 端口三角的索引沿边界**顺时针**绕行（UP 西→东、RIGHT 北→南…），旋转时索引不动。
- 逻辑：`inbox`（收）/ `outbox`（待发，带 `frames_left`）/ `outputs`（世界方向 → `RaftLink`）。
  `_physics_process` 顺序固定：喷口动画 → `logic_enabled` 总闸 → 行为/表现 → `_tick_outbox`
  → `_drain_inbox` → `_tick_interval` → 冷却 → `_on_physics_update`。
- `_flush_output()`：武器类模块（`can_fire`）先朝最近敌人打一份，然后有下游就 `deliver`，
  没下游就 `launch_from`（朝出口方向）。
- 发射收口在 `_launch_cooled()`：三道门——是不是武器 / 场上有没有敌人 / 冷却到没到。
  **`request_launch` 全项目只有这一个调用点**，要关发射改这里。
- `launch_at()` 用冷却档位 `Direction.NONE`，一块模块共用一份 `fire_interval`；
  `launch_from()` 按 `(方向, 面段)` 分别计档。

### `RaftManager extends Node2D`

`grid`（每格 → 同一实例，只做 O(1) 单格查询，遍历走 `get_rafts()`）。
烘焙：`ship_mass` / `ship_centroid` / `ship_bounds_center` / `ship_inertia`（**裸值**）/ `ship_hull_rects`。

- `build_links()` 判端口互补并建连接图；**组装场景不建**（隐藏死口会让玩家没法拼），
  航行进场时建一次，切走前再建一次。
- `place_raft()` / `remove_raft()`：`owner` 指向船根，木筏里的 `%BulletManager` 才解析得到；
  删木筏要顺带 `_drop_links_to()`。
- `collect_thrust()`：把推进器的本地推力按 `raft_rot` 转到 RaftManager 空间，力臂用**模块中心**。
  **世界空间那一步由 `PlayerShip` 做**，这里不转；力矩不额外旋转（二维叉积是旋转不变量）。
- `refresh_physics()`：按"相邻同类格子贪心合并"烘碰撞矩形（比凸包精确，凹形船不会卡住）。

### 状态

`RaftState.output(data, in_dir)` 是模块对弹药的唯一处理入口：改数值 / 换类型 / 选出口。
**不调 `_send()`/`launch_from()` 就是吸收**（转化、护盾、重炮）。

`ThrusterState`：`nozzle_face`（本地）、`thrust_power`、`energy_burn_per_sec`、
`ENERGY_CAP = 8`、`ENERGY_PER_BULLET = 1`；`absorb()` 把弹药折成能量；
`_thrust_ratio` 每帧按消耗比例更新；`get_thrust_local()` 是**喷口的反方向**；
`get_pivot_local()` 直接返回 `raft.get_center()`（**不要**再 `.rotated()`，那是重复旋转）。

---

## 5. 船、敌人、BOSS

### `Ship` / `ShipStats`

`Ship` 只管 `faction` + `stats` + `_create_stats()` 钩子 + `take_damage()` 转发。

`ShipStats`（RefCounted）是**扣血结算的唯一入口**，顺序写死：

1. 目标有护盾时，本次普通伤害 = `energy + armor_break`；没有护盾时只算 `energy`；
2. 先消耗护盾，护盾不足的溢出部分再扣本体；
3. 生命归零触发死亡；真实伤害仍无视护盾。

护盾是优先消耗的「第二层生命」，不是减伤率池。`DeathCause`：`UNKNOWN=-1`、`LEFT_SCREEN=0`、`CRUSHED=1`。

### `PlayerShip`

- `max_hp = 30`、`max_shield = 20`；位移只有一条通道：推力 → `velocity` → 积分。
- 阻尼必须 `pow(damping, delta)`；死区 `VELOCITY_EPSILON = 1.0` / `ANGULAR_EPSILON = 0.01`。
- `_sync_geometry_center()` 每帧把 `GeometryCenter` 同步到 `ship_bounds_center`（相机与存档锚点）。
- 死亡：`_on_death()` → 清档 → **暂停整棵场景树** → 铺 YOU DIED（不遮世界）→ 任意键 `quit()`。
  `_input` 只认 Enter？不，死亡画面认**任意键**（`InputEventKey` 按下且非 echo）。

### `EnemyShip` / `EnemyStats` / `EnemyConfig`

- `config: EnemyConfig`、`behavior: State`、`extra_data: Dictionary`（状态之间传参的唯一通道）。
- `fire_at(target_pos, data)`：复制一份 `BulletData`、设 `faction`、挂到 `current_scene`。
- 血条是 `HealthBar/ShieldBar` + `HealthBar/BodyBar`，宽度由 `@export bar_width` 控制（BOSS 用 120）。
- `EnemyStats` 在 `ShipStats` 之上加「护盾延迟回充」；`tick_regen()` 由 `EnemyShip._physics_process` 驱动。
- 敌人攻击冷却统一由 `EnemyState` 基类管理：时长取 `EnemyConfig.attackInterval`（<= 0 视为不攻击），
  状态进入时重置，`physics_update()` 先跑子类 `_physics_update()` 再倒计时，到点调用 `_attack()` 并重新计时。
  子类只覆写 `_attack()`，不要再保存 `_attack_timer` / `ATTACK_INTERVAL`。
  `EnemyState.on_enter()` 覆写了实函数，但只负责重置冷却，再调 `super()` 走原来的 `_on_enter()` 钩子。

### `EnemyManager`

- `enemy_scene`（通用小怪）/ `boss_scene`（BOSS）/ `enemy_config` / `target_entity` /
  `play_bounds` / `despawn_bounds` / 默认刷怪参数。
- `start_wave(wave)`：有 `behavior_script` 就交给波次状态，否则跑默认流程。
- `spawn_one(config, scene)`：**scene 可覆盖**（BOSS 波传自己的场景）。
- `get_alive_count()` 是波次清场的唯一判据；`notify_wave_cleared()` 由波次状态主动发。
- 目标丢失时把最后已知位置写进 `extra_data[&"fallback_target"]`。

### BOSS（`ship/enemy_ship/boss/`）

- `boss_ship.tscn`：Area2D + 立绘（`Nyarlathotep.png`，0.26 缩放）+ 判定圈 r=80 + 血条。
- `boss_entity.gd extends EnemyShip`：`_on_ready()` 里 `super()` 后进 `entity_boss` 组，
  并连 `area_entered` → **碰 Raft 就 `remove_raft`（核心除外）、碰 EnemyShip 就 `die(CRUSHED)`**。
- `boss_state.gd`：`MOVE_SPEED = 10` px/s 朝玩家平移，不射击。
- `boss_config.tres`：60 血 / 20 盾 / 不回充。

---

## 6. 场景与流程

### `StageScene`

只放与玩法无关的东西：`run_data` / `raft_configs` / `sandbox` 注入、`save_now()` 空壳、
`request_scene(key)`、`world_to_cell()`、游玩区/相机换算、两个教程钩子
（`begin_tutorial_fight()` / `begin_normal_waves()`，基类空实现）。

### `Sandbox`（`sandbox.gd`）

- 持有 `SCENES`（voyage / build 的路径）、`run_data`、`active_scene`、`active_scene_key`、`raft_configs`。
- `load_scene(key)`：**离开前先让旧场景 `save_now()` 再摘节点**；进入侧由场景自己在 `_start()` 末尾存。
- `_load_run_data()`：没有存档就建新档（`RunData.gold = STARTER_GOLD` 并落盘）；
  版本不同就落盘一次（迁移只在内存里，不写回会永远停在旧版本号）。
- **教程状态机**也在这里（它是唯一跨场景存活的节点）：
  - `TUTORIAL_LINES`（13 句）+ 一组命名常量 `LINE_ASK_NAME`…`LINE_FIGHT`；
  - `_process` 里按「动作是否达成」自动翻页，`_input` 里 ENTER 手动翻、F1 跳过；
  - 起名：`LineEdit` × 2 + 确定，写进 `RunData.player_name/ship_name`；
  - 彩蛋：名字填「格林」→ 换上 `EGG_LINES`、撤立绘、变 `？？？`，最后清档回标题；
  - 教程期间 BGM 用 `set_bgm_override()` 锁死，结束时 `clear_bgm_override()`。

### `VoyageScene`

- 地图 `WORLD_CELLS = 120×80`，相机跟随 `geometry_center`，参照物按 `LANDMARK_STEP_CELLS` 铺。
- `_start()` 顺序不能乱：清子弹 → 血量 HUD → 恢复布局 → 灌键位 → `build_links()` →
  `refresh_physics()` → 摆回存档位置 → `correct_spawn_inside_bounds()` → 边界/物理 →
  接敌人 → 开核心 → 相机 → 参照物 → **最后落盘**。
- 波次：`_request_wave()` 统一入口，**先 3 秒倒计时**再 `start_wave`；
  打完最后一波 → `_request_boss_wave()`；BOSS 清空 → `_show_victory()`。
- HUD：顶部 `HealthLabel`（生命/护盾）+ `BossHealthLabel`（BOSS 生命/护甲，无 BOSS 时隐藏）。
- 胜利：不暂停，铺不透明遮罩 + `VICTORY`，任意键 `quit()`。

### `BuildScene` + `BuildInteraction`

- 船 `reset_to_origin()` + `rotation = 0`：**这是整条拼船链成立的前提**。
- 背包槽合并同类型；`bag_rots` 与 `candidates` 等长；旋转走 `rebuild_bag_visuals()`。
- 放置合法性只看**四连通能连到核心**；端口互补留给 `build_links()`。
- 商店 `ShopPanel`：全屏遮罩，列 `price > 0` 的模块；支持**按住拖动滚动**
  （frame/margin/column/scroll/grid 都是 `MOUSE_FILTER_PASS`，按钮 `STOP`）。
- 喷口按键面板 `ThrusterKeyPanel`：自绘画布；槽位与锚点格写回 `RunData` 后才落盘。

---

## 7. 波次与教程数据

- `EnemyWaveConfig`：`enemy_configs`（按 `key` 建字典）+ `behavior_script` + `state_scripts`。
- 波次状态都在 `game/stages/waves/`，继承 `WaveState`，自己在 `_physics_update` 里刷怪 / 判清场，
  清场时调 `manager.notify_wave_cleared()`。
- 命名规则：`_load_wave_configs()` **只收 `wave_数字.tres`**。
  `tutorial_wave.tres` 与 `boss_wave.tres` 故意不带 `wave_` 前缀，不会被扫进正常轮次。

---

## 8. 全局服务

- `PoolManager`：按 `PackedScene` 缓存游离实例，节点 meta `pool_scene` 记来源；
  **回池前使用方必须自己 `reset_for_reuse()`**。目前只有 `TransitSprite` 走池。
- `AudioManager`：
  - 音效：递归扫 `Arts/sounds/**/*.wav`，key = 文件名去扩展名；每 key 一个 `AudioStreamPlayer`，
	`max_polyphony = 4`；`THROTTLE_FRAMES` 只对 `xmanbox2` 限流 6 帧。
  - 音乐：单独一个播放器；`BGM_HP_TIERS` 按血量比例选曲；`set_bgm_override()` / `clear_bgm_override()`
	用于教程与 BOSS；循环靠 `finished` 重播（不改 `stream.loop`）。
- `SaveManager`：`user://save.json`，只读写 JSON；比当前版本**新**的档拒收，旧的读进来靠 `from_dict()` 迁移。
- `DevMenu`（autoload）：全局开发者菜单。标题界面「开发者」按钮或游戏内 **F2** 打开 / 关闭（Esc 关闭）；
  「无敌模式」开关只存在本次进程里，不写存档。`god_mode` 为 true 时
  `PlayerShip.take_damage()` / `take_true_damage()` 直接返回 0（木筏受击也转投到玩家船，一并免疫）。
  菜单挂在 CanvasLayer 300，压过标题、场景 UI、商店与死亡 / 胜利层。

---

## 9. 未完成（实现层）

产品级的缺口（配平、流程、资源遗留）写在 `交接文档-第4棒.md`，这里只列**实现上还没做/需要补**的：

1. **波次进度不存档**：`RunData` 没有 `wave_index`，所以 BOSS 战中途切场景会重开。
   要加就得同时决定"重进场景是否续上"，并改 `_on_wave_cleared` 的推进逻辑。
2. **血量不跨场景**：`PlayerShip._create_stats()` 每次满血；若要让 hp/shield 入档，
   得在 `_load_run_data` 之后注入，并注意 `watch_health` 的绑定时机。
3. **核心不可破坏**：`Boss._crush_raft()` 跳过 `is_core`。目前的后果是 BOSS 会卡在核心上；
   要么给核心加"被碾压判负"，要么让 BOSS 撞到核心后位移退开。
4. `RaftManager.bake_key_vectors()` 烘的 `thrust_by_key` / `torque_by_key` 没有消费方（配平 UI 已删）。
5. `voyage_scene` 约 108 个参照物 `Sprite2D`，没有做相机裁剪 / MultiMesh。
6. `bag_rots` 不入档；背包里每块的朝向重开会回 UP。
7. 教程的自动翻页是**每帧轮询**（`Sandbox._process`），条件分散在背包/布局/键位/场景/敌人组，
   没有做事件化；节点多了以后这里会先变慢。
8. `Sandbox` 的对话框、`VoyageScene` 的胜利层、`PlayerShip` 的死亡层是三个独立的
   `CanvasLayer`（60 / 120 / 128），层级关系只靠常量维持，加新覆盖层时容易撞层。

---

## 10. 不要做的事

- 不要把 `Direction` 的位掩码改成 enum。
- 不要用 `Node` 替代 `RefCounted`（状态、stats 一旦变成节点，生命周期和池化都会变）。
- 不要删 `PoolManager`。
- 不要恢复「目录自动注册状态」。
- 不要合并 `BulletManager` 的两个职责（动画池 / 发射口）——它们共用 `transit_frames` 的节拍。
- 不要给 `enemy_ship.tscn` 的 `CollisionShape2D` 加 `position`（历史 bug：偏 98px，打中不掉血也不消失）。
- 不要在组装场景里建连接图，也不要在那里写 `core_position` / `ship_rotation`。
- 不要用 `--script` 模式跑测试（不加载 autoload，会误报 `Identifier not found`）。
