# 实现笔记

给下一个接手的 AI 看。README 是给人的概览，这份是逐接口的实现细节、坑点和迁移建议。

阅读顺序建议：先看「基础类」，再看「子弹系统」和「木筏」（这两块耦合最紧），最后看剩下部分。

---

## 0. 项目本质

纯 GDScript，Godot 4.7。所有「可配置的行为」都通过 **配置资源 + 状态脚本** 描述，不写子类。整个项目只有三类实体继承链：

```
Entity (Area2D)
├── Ship
│   ├── PlayerShip
│   └── EnemyShip
└── Bullet
```

其余全是 `Resource`（配置）、`RefCounted`（状态、数值）、`Node2D`/`Sprite2D`（实体和管理器）。

判断依据：如果只是想换数值或换动作顺序，用配置；只有出现「全新的实体类型」才考虑加类。

---

## 1. 基础类

### `Entity extends Area2D`

`basic_classes/entity.gd`。

```gdscript
signal entity_entered(entity: Entity)

func _ready() -> void:
    area_entered.connect(_on_area_entered)
    _on_ready()

func _on_ready() -> void:            # 钩子，子类覆写
func get_aim_position() -> Vector2:  # 默认返回 global_position
```

`_on_ready` 是唯一的初始化钩子。`Ship._ready` 和 `Bullet._on_ready` 都靠它。

`get_aim_position` 是为了「瞄准点」和「节点位置」不一致的情况预留的，目前没有子类覆写。

### `State extends RefCounted`

`basic_classes/state.gd`。

```gdscript
var state_name: StringName = &""     # 注册键，在 _init 里设
var state_machine: State             # 由注册时注入

var is_alive: bool = false

func on_enter() -> void:             # 实函数：置 is_alive = true，然后调 _on_enter()
func on_exit() -> void:              # 实函数：调 _on_exit()，然后置 is_alive = false
func update(delta) -> void:          # 实函数：is_alive 门禁 + 调 _update()
func physics_update(delta) -> void:  # 实函数：is_alive 门禁 + 调 _physics_update()
func change_state_to(key) -> void:   # 转发给 state_machine.change_state_by_key()

func _on_enter() -> void:            # 钩子
func _on_exit() -> void:             # 钩子
func _update(delta) -> void:         # 钩子
func _physics_update(delta) -> void: # 钩子
```

**`is_alive` 默认 false，`on_enter()` 之后才是 true。** 所以 `physics_update` 在没进入状态前什么都不做——这是「状态机切换到某个状态」和「状态实例存在但未激活」的区别。

状态实例是**复用**的：`StateMachine.on_enter()` 会注册并 `change_state_by_key`，之后切换只是换 `_current`，不重新 `new()`。**任何可变字段都必须在 `_on_enter` 里重置**，否则第二次进入会带着上次的残留。

### `StateMachine extends State`

`basic_classes/state_machine.gd`。

```gdscript
var fallback_state: State              # 拒绝状态时的替代，目前无人设置
var allowed_state_script: Script       # 目前无人设置（所有子类都覆写了 can_handle）
var initial_state_key: StringName = &""
var state_scripts: Array[Script] = []   # 外部配置的子状态
var default_state_scripts: Array[Script] = []  # 子类 _init 里填

func on_enter():
    super()
    _register_state_scripts()          # 注册 state_scripts，空则用 default
    if _current != null:
        _current.on_enter()
        return
    if initial_state_key != &"":
        change_state_by_key(initial_state_key)   # 自动切初始状态

func register_state(key, state)              # 注入 _setup_state 后入表
func register_state_from_script(script)      # 从脚本 new 出来再注册
func change_state(next)                      # can_handle 校验 → on_exit → on_enter
func change_state_by_key(key)
func get_current_state() -> State
func restart_state()                         # 保留接口，目前无调用
func can_handle(next: State) -> bool         # 子类覆写成 is XxxState
func _setup_state(state) -> bool             # 钩子，注入宿主依赖，返回 false 拒绝注册
```

`register_states_from_dir()` 和 `states_dir_path` 已经删除——目录自动注册那套会在本仓库里失效（木筏和敌人各自的状态目录不同），改成配置里显式给脚本。**不要恢复它。**

`fallback_state` 和 `allowed_state_script` 是历史残留，只在 `can_handle` 的默认实现里用到，所有实际状态机都覆写了 `can_handle`，所以这两个字段永远为空。要么不管，要么一起删。

### `Direction`

`basic_classes/direction.gd`，纯静态工具类。

```gdscript
UP = 1, RIGHT = 2, DOWN = 4, LEFT = 8, NONE = 0, ALL = 15

dir_rotate(dir, rot, is_inverse = false) -> int    # 方向旋转
mask_rotate(mask, rot, is_inverse = false) -> int  # 位掩码旋转
opposite(dir) -> int
has(mask, dir) -> bool
dir_to_vec2(dir) -> Vector2i
dir_to_angle(dir) -> float
```

**`dir_rotate` 的语义容易搞错**：`raft_rot` 是木筏自身的旋转值（也是位标志），`dir_rotate(world_dir, raft_rot, true)` 把世界方向转进木筏本地坐标系。`Raft.on_bullet_reached_center` 是唯一做这个换算的地方，其余代码拿到的都是本地方向。

`RaftConfig` 里的 `in_ports_mask` / `out_ports_mask` / `default_out_dir` **全是本地方向**。

### `Damage extends RefCounted`

```gdscript
var shield: float = 0.0
var body: float = 0.0
var energy: float = 0.0
```

只装数值，不做任何消费逻辑。谁扣血谁解释这三个字段的含义。

---

## 2. 子弹系统

### 数据链

```
BulletData (Resource)
├── move_speed: float = 900.0
├── faction: Factions
├── base_shield / base_body / base_energy: float = 1.0
├── bullet_type: BulletType        # 决定行为和最终伤害修正
└── damage_buffs: Array[BulletBuff]

func get_damage() -> Damage:
    基础值 → 遍历 damage_buffs 加 flat（含 bullet_type 的 flat）→ 遍历加 mult（每个 buff 独立乘区）
```

**`duplicate(true)` 是必须的。** 同一个 `BulletData` 实例被多颗子弹共享会互相写穿 buff 列表。`Raft.request_spawn` / 分裂类状态 / `EnemyShip.fire_at` 都做了深拷贝。

### `BulletBuff extends Resource`

```gdscript
shield_flat / body_flat / energy_flat: float = 0.0
shield_mult / body_mult / energy_mult: float = 1.0   # 注意默认是 1.0
```

**乘算语义是「直接乘这个数」**：1.0 = 不变，1.2 = +20%，0.5 = 减半。早期版本是「1.0 + mult」，已经改掉，别改回去。

### `BulletType extends BulletBuff`

```gdscript
behavior_script: Script            # State 子类，空则用默认直线状态机
state_scripts: Array[Script] = []
modulate: Color = Color.WHITE
scale: float = 1.0
speed_ratio: float = 1.0
is_destroy_on_hit: bool = true
```

后四个由 `Bullet._on_ready` 应用：

```gdscript
modulate = data.bullet_type.modulate
if not is_equal_approx(scale, 1.0): scale = Vector2(s, s)     # 缩放根节点，Sprite2D + CollisionShape2D 一起
if not is_equal_approx(speed_ratio, 1.0): data.move_speed *= speed_ratio
```

`data` 是这颗子弹独占的，所以改 `move_speed` 安全。

### `BulletManager extends Node2D`

船内子弹调度器，挂在 `PlayerShip/BulletManager`。**所有船内逻辑都在这里，`BulletSprite` 只是数据载体。**

`_physics_process` 五段，顺序不能改：

```
1. _tick_staying      停留子弹递减 stay_frames_left，到 0 调 _handover
2. _tick_moving       推进半格；ARRIVED 时按 Phase 分发到 _on_left_old_cell / _on_reached_center
3. _tick_dying        死亡表现递减，播完 _recycle 回池
4. _flush_pending_sprites   生成上一帧攒下的舱内子弹
5. _flush_pending_launches  发射上一帧攒下的真实子弹
```

为什么分两帧：`_on_reached_center` 里木筏会 `request_spawn`，新子弹不能在同一帧继续推进（会一帧穿多格），所以挂到 `_pending_sprites` 下一帧再生成。

关键方法：

```gdscript
spawn_bullet(cell, dir, data, step, source = null, life_left = -1) -> void
    # source 非空时挂到它的 pending_spawns，否则进本帧队列
    # life_left < 0 时用 initial_life

request_launch(data, angle, position) -> void
    # 进 _pending_launches，本帧末尾发射

clear_all_ship_bullets() / clear_all_world_bullets()
cell_to_world(cell) -> Vector2
get_alive_count()  # 不存在，那是 EnemyManager 的
```

**占用释放点只有 `_kill` 和 `_recycle` 两个。** 任何新的「让子弹消失」路径都必须经过它们，否则 `current_raft.is_occupied` 永远为 true，那块木筏会卡住所有后续子弹。曾经因为 `clear_all_ship_bullets` 绕过 `_kill` 导致分裂木筏永久堵塞。

### `BulletSprite extends Sprite2D`

```gdscript
enum Event { MOVING, ARRIVED, DEATH_FINISHED }
enum Phase { ENTERING, PROCESSING, STAYING, LEAVING }
enum DeathCause { UNKNOWN, LAUNCHED, BLOCKED, OCCUPIED, ABSORBED, EXHAUSTED, HANDOVER, CLEARED }

var life_left: int = DEFAULT_LIFE   # 16
var step_count / stay_frames_left / current_raft / is_passable / bullet_data
var pending_spawns: Array[Dictionary]

func tick() -> Event           # 推进一个物理帧
func die(cause)                # 标记死亡，播 DEATH_FRAMES 帧表现
func bind_data(data)           # 切换数据并重连 data_changed
func reset_for_reuse()         # 回池前复原所有字段
```

`reset_for_reuse` 必须列全所有业务字段。池化之后 `_ready` 不会重跑，漏一个字段就会污染下一个使用者。

`_on_data_changed` 按类型颜色和伤害染色：`bullet_type.modulate` 非白色时用它，否则 `body > 1.0` 变红。**不要在这里做逻辑判断**，它只负责表现。

### 寿命机制

`BulletSprite.life_left`，时机很关键：

- **扣减**在 `_on_left_old_cell` 开头——子弹走完半格、到达两格交界、准备进下一格时
- **判定**在 `_on_reached_center` 末尾——木筏处理完之后
- 所以最后一格是带着 `life_left == 0` 走完、还经历了木筏计算才死

木筏状态可以在 `handle_bullet` 里改 `p_sprite.life_left` 给子弹续命（判定在它返回之后）。

### `Raft` 的子弹路由

`Raft` 是 `Sprite2D`，不参与移动，只在两个时刻被 `BulletManager` 询问：

**穿过格子边界** → `can_enter(world_dir)`，返回 false 就 `BLOCKED` 销毁。

**到达格子中心** → `on_bullet_reached_center(data, in_dir, sprite)`，把世界方向转成本地后进 `_handle_bullet`：

```gdscript
func _handle_bullet(data, in_dir, sprite) -> BulletCenterResult:
    var res := BulletCenterResult.new()
    _apply_bullet_config(data, res)          # stay_time / buffs / bullet_type

    var current_state := _current_state()
    if current_state != null:
        current_state.handle_bullet(data, res, in_dir, sprite)

    if res.is_passable:
        var world_out_dir := Direction.dir_rotate(_resolve_out_dir(), raft_rot)
        request_spawn(cell, world_out_dir, data, sprite)

    return res
```

`_resolve_out_dir()` 会校验 `default_out_dir` 是否在 `out_ports_mask` 里，不在就告警并按 `UP → RIGHT → DOWN → LEFT` 回退。

**自定义木筏的通用套路**：在 `handle_bullet` 里把 `res.is_passable = false` 关掉默认出口，然后自己 `raft.request_spawn(...)`。

`_current_state()` 兼容两种情况：`behavior` 是状态机时取当前子状态，是单个状态时就是它自己。

### `Bullet extends Entity`

船外真实子弹。

```gdscript
func _physics_process(delta):
    if despawn_bounds.has_area() and not despawn_bounds.has_point(global_position):
        die(); return
    if behavior != null:
        behavior.physics_update(delta); return
    move_straight(delta)

func move_straight(delta):
    var displacement := Vector2.from_angle(angle) * data.move_speed * delta
    var hit := _sweep(displacement)
    if hit.is_empty(): position += displacement; return
    position += displacement * float(hit["fraction"])
    _on_hit(hit["collider"] as Entity)
```

**`_sweep` 是这套判定最容易写错的地方**：

```gdscript
func _sweep(p_displacement: Vector2) -> Dictionary:
    var params := PhysicsShapeQueryParameters2D.new()
    params.shape = hit_shape.shape
    params.collide_with_areas = true
    params.collide_with_bodies = false
    params.collision_mask = collision_mask
    var exclude_rids: Array[RID] = [get_rid()]

    while true:
        params.transform = start_transform
        params.motion = p_displacement
        params.exclude = exclude_rids

        var fractions := space_state.cast_motion(params)
        if fractions.size() < 2 or fractions[0] >= 1.0:
            return {}                              # 一路无阻挡

        params.transform = start_transform.translated(p_displacement * fractions[1])
        params.motion = Vector2.ZERO

        var hits := space_state.intersect_shape(params, 8)
        if hits.is_empty(): return {}

        for hit in hits:
            var collider: Object = hit["collider"]
            if collider is Entity and _can_interact_with(collider as Entity):
                return {"collider": collider, "fraction": fractions[0]}
            exclude_rids.append(hit["rid"] as RID)
    return {}
```

要点：

- `cast_motion` 返回 `[安全距离, 接触距离]`，**查询必须用 `fractions[1]`**，用 `fractions[0]` 会查不到东西
- 返回给调用方的是 `fractions[0]`，子弹停在碰撞前一刻
- `intersect_shape` 的结果**没有 `point` 键**，位置全靠 `fractions`
- 查到的目标不满足 `_can_interact_with` 时加进 `exclude` 重扫，所以友军不会挡住子弹
- Godot 4 的 `PhysicsDirectSpaceState2D` **没有 `shape_cast`**，别照着 Godot 3 的资料写

`_hit_rids` 记录已命中的目标 RID，`is_destroy_on_hit = false` 的子弹靠它避免反复打同一个目标。

`_on_hit` 里调 `Ship.take_damage()` 拿返回值（实际伤害总和），飘伤害数字，然后按 `is_destroy_on_hit` 决定是否 `die()`。

### 伤害数字

`_show_damage_number` 在命中位置创建一个 `Node2D` + `Label`，`z_index = 4000`，用 `Tween` 上飘 24 像素、0.5 秒淡出、`queue_free`。

格式化用 `"%.2f" % amount`。**GDScript 不支持 `%g`**，写 `"%g"` 会原样输出占位符。

---

## 3. 木筏

### `Raft extends Sprite2D`

```gdscript
const CELL_SIZE: float = 16.0

@export var config: RaftConfig
@export var cell: Vector2i
@export var raft_rot: int          # setter 里同步 rotation

var is_occupied: bool = false
var is_firing: bool = true         # 只对 is_core 有效
var behavior: State
var visual_state: RaftVisualState

func _physics_process(delta):
    if behavior != null: behavior.physics_update(delta)
    if visual_state != null: visual_state.physics_update(delta)
    _on_physics_update(delta)      # 钩子，默认实现只有核心发射逻辑
```

**`_physics_process` 是实函数，子类不要覆写。** 曾经 `CoreRaft` 覆写它但没调 `super()`，导致状态机和表现层全停。现在核心就是 `config.is_core = true` 的普通 `Raft`，逻辑在 `_on_physics_update` 钩子里。

节点结构（`raft.tscn`）：

```
Raft (Sprite2D)
├── PortUp / PortRight / PortDown / PortLeft   Sprite2D, z_index = 1
├── Arrows                                     Node2D + RaftArrowOverlay, z_index = 2
└── Center                                     Sprite2D, z_index = 10
```

`_refresh_port_visuals` 按 `in_ports_mask | out_ports_mask` 开关通道，位置和缩放都除以父节点的 `scale`（木筏本身被缩放到 0.125，子节点不除会小到看不见）。

`_arrow_overlay.raft = self` 在 `_ready` 里设，否则 `_draw` 拿不到数据。

### `RaftConfig extends Resource`

```gdscript
display_name: String
in_ports_mask / out_ports_mask: int          # 本地方向位掩码
default_out_dir: int
stay_time: float = 0.0
buffs: Array[BulletBuff]
bullet_type: BulletType                      # 子弹经过后换类型，空则不改

is_core: bool = false
fire_interval_frames: int = 30
modulate: Color = Color.WHITE

texture: Texture2D
center_texture: Texture2D
visual_state_script: Script

behavior_script: Script                      # 空则只做基础端口路由
state_scripts: Array[Script] = []
```

`stay_time > 0` 时子弹进 `_staying` 表并占用木筏，期间任何想进同一块的子弹判 `OCCUPIED`。

### `RaftStateMachine` / `RaftState`

和 `EnemyStateMachine` 完全同构，`can_handle` 判 `is RaftState`，`_setup_state` 注入 `raft`。

单状态木筏（如 `split_raft`）不需要状态机脚本，直接把 `behavior_script` 指向状态。

### `RaftVisualState`

不走状态机，`Raft` 直接持有一个实例、每帧 `physics_update`。默认实现只在 `is_occupied` 时用 `sin` 让 `Center` 的 `modulate` 在 1.0~1.8 之间脉动。

`Raft._create_visual_state()` 优先用 `config.visual_state_script`，否则加载 `DEFAULT_VISUAL_STATE_PATH`。

### `RaftManager extends Node2D`

木筏增删的**唯一入口**。挂在 `PlayerShip/RaftManager`。

```gdscript
@export var raft_scene: PackedScene
@export var initial_layout: Array[RaftPlacement]

build_initial_layout()            # 按 initial_layout 摆好整条船
spawn_raft(placement) -> Raft
get_cores() -> Array[Raft]        # 按 config.is_core 过滤
get_raft(cell) / has_raft(cell)
place_raft(raft, cell) / remove_raft(cell) -> Raft
rebuild()                         # 扫自己的子节点重建登记表
```

`spawn_raft` 里 `add_child(self)` 之后要设 `owner = get_parent()`，否则 `.tscn` 里看不到。

### 现有木筏一览

| 目录 | 类型 | 行为摘要 |
|---|---|---|
| `basic_raft` | 配置 | 无 `behavior_script`，走基础端口路由 |
| `core_raft` | 配置 | `is_core = true`，向 `out_ports_mask` 各方向周期发弹 |
| `split_raft` | 单状态 | 下方进，左右各生成一颗 |
| `splitter_raft` | 单状态 | 下方进，按上/右/左轮转 |
| `shotgun_raft` | 配 `bullet_type` | 让子弹换成霰弹类型 |
| `cannon_raft` | 单状态 | 吸收子弹按能量充能，定期打重炮 |
| `energy_shield_raft` | 单状态 | 吸收子弹，能量伤害转玩家护盾 |
| `homing_raft` | 配 `bullet_type` | 让子弹变成追踪弹 |
| `simple_boost_raft` / `density_boost_raft` | 配 `buffs` | 纯伤害修正 |

`shotgun_raft` 和 `homing_raft` 的行为在**子弹类型**上，不是木筏状态上——木筏只是把 `data.bullet_type` 换掉，真正的行为要等子弹飞出船体、`Bullet._on_ready` 建状态机时才生效。

---

## 4. 船

### `Ship extends Entity`

```gdscript
@export var faction: BulletData.Factions
var stats: ShipStats

func _ready():
    stats = _create_stats()
    stats.died.connect(_on_death)
    super()

func take_damage(damage: Damage) -> float:  # 转发给 stats
func _on_death(cause):                      # 默认 queue_free
func _create_stats() -> ShipStats:          # 钩子，默认 new ShipStats()
```

### `ShipStats extends RefCounted`

```gdscript
signal hp_changed(current, maximum)
signal shield_changed(current, maximum)
signal died(death_cause: DeathCause)

enum DeathCause { UNKNOWN = -1, LEFT_SCREEN = 0 }

max_hp: float = 10.0
hp: float
max_shield: float = 0.0
shield: float

func take_damage(damage: Damage) -> float:
    if not is_alive(): return 0.0
    var applied := 0.0
    var body_ratio := 1.0
    if damage.shield > 0.0 and shield > 0.0:
        var absorbed := minf(damage.shield, shield)
        shield -= absorbed
        applied += absorbed
        body_ratio = (damage.shield - absorbed) / damage.shield
    var body_damage := damage.body * body_ratio
    hp -= body_damage
    applied += body_damage
    if is_zero_approx(hp): die()
    return applied

func die(cause) / is_alive()
```

`hp` 和 `shield` 的 setter 都带 clamp 和信号 emit。`max_shield` 的 setter 在调低时会顺带把 `shield` 截断。

`energy` 目前没有消费方，`take_damage` 忽略它——需要时在这里加分支。

### `PlayerShip`

```gdscript
@export var move_speed / slow_ratio / max_hp(10) / max_shield(15)

func _on_ready():
    add_to_group(&"entity_player")
    raft_manager.build_initial_layout()
    bullet_manager.raft_manager = raft_manager

func _create_stats() -> ShipStats:   # 按 max_hp / max_shield 建 stats
func _physics_process(delta):        # 输入 + 低速 + 低速时显示判定点 + clamp 到 move_bounds
func _on_death(cause):               # 播 lives 音效 + queue_free
func clear_all_bullets() / reset_to_origin()
```

`HitPoint` 是 `Sprite2D`，`z_index = 325`，只在低速时可见，和真实碰撞箱（半径 2.5）无关。

### `EnemyShip`

```gdscript
const BULLET_SCENE := preload(...)
const BAR_WIDTH: float = 24.0
const FALLBACK_TARGET_KEY: StringName = &"fallback_target"

@export var target_entity: Entity
@export var config: EnemyConfig

var target_position: Vector2
var behavior: State
var despawn_bounds: Rect2
var extra_data: Dictionary = {}       # 外部附加参数，EnemyShip 不关心内容

func _on_ready():
    add_to_group(&"entity_enemy")
    if config.scale != 1.0: scale = Vector2(s, s)
    behavior = _create_behavior()
    连 hp_changed / shield_changed，刷新血条

func _on_death(cause):
    if cause != DeathCause.LEFT_SCREEN: AudioManager.play_sfx(&"laugh", -12.0)
    super(cause)

func fire_at(target_position, bullet_data) -> void
func get_target_position() -> Vector2   # 目标失效时退回 extra_data[FALLBACK_TARGET_KEY]
func get_stats() -> EnemyStats
```

**`extra_data` 是关键约定**：`EnemyShip` 不为任何子类预留具体字段。需要额外参数的敌人状态自己定 key，外部（波次状态等）往里塞，`EnemyShip` 完全不关心内容。

现有 key：`&"move_direction"`、`&"play_bounds"`、`&"fallback_target"`。

`_create_behavior` 和 `Raft` 那套一样，兼容状态机和单状态。

**敌人血条**在 `enemy_ship.tscn` 里：`HealthBar/ShieldBar`（浅蓝）+ `HealthBar/BodyBar`（黄色），宽度用 `BAR_WIDTH` 常量，不随 `scale` 变（`scale` 缩放整个节点，血条跟着放大）。

### `EnemyConfig` / `EnemyStats`

```gdscript
# EnemyConfig
@export var max_hp: float = 3.0
@export var max_shield: float = 5.0
@export var key: StringName = &""      # 在波次字典里的键名，必填
@export var scale: float = 1.0
@export var behavior_script: Script
@export var state_scripts: Array[Script] = []

# EnemyStats
func setup(config)   # 灌 max_hp / max_shield
```

**移动速度、攻击间隔、射程都不在配置里**，全写在状态内部的常量里。这是刻意的：同一个敌人不同状态可以有不同速度。

### `EnemyManager extends Node2D`

挂在 `sandbox.tscn` 的 `%EnemyManager` 节点上（`unique_name_in_owner`）。

```gdscript
signal wave_cleared

@export var enemy_scene: PackedScene
@export var enemy_config: EnemyConfig          # 没有波次时的默认配置
@export var target_entity: Entity
@export var wave_size / spawn_interval_frames / spawn_y / spawn_x_range   # 默认流程参数

var despawn_bounds: Rect2
var play_bounds: Rect2                          # 不含右侧 UI
var wave: EnemyWaveConfig
var wave_behavior: State
var wave_enemy_configs: Dictionary              # StringName → EnemyConfig
var last_target_position: Vector2               # 目标最后已知位置
var _target_lost: bool

func start_wave(wave = null):
    clear_all()
    wave = p_wave
    _build_wave_config_dict(wave)               # 按 EnemyConfig.key 建字典
    wave_behavior = _create_wave_behavior(wave)
    if wave_behavior != null: return            # 交给波次状态
    _remaining = wave_size; _is_spawning = true # 默认流程

func spawn_one(config = null) -> EnemyShip
func clear_all() / notify_wave_cleared()
func get_alive_count() -> int
func get_wave_enemy_config(key) -> EnemyConfig

func _physics_process(delta):
    _update_target_cache()                      # 记录目标最后位置
    if wave_behavior != null:
        wave_behavior.physics_update(delta)
        return
    ...默认流程...
```

**`_on_enemy_died` 里有个分叉**：

```gdscript
func _on_enemy_died(_cause):
    _alive = maxi(_alive - 1, 0)
    if wave_behavior != null: return    # 走波次行为时清场判定交给状态自己
    _check_wave_cleared()
```

不加这个判断的话 `wave_cleared` 会发两次（一次来自死亡回调，一次来自波次状态），`BattleState` 会重复进过场。

**目标丢失的占位逻辑**在 `_update_target_cache` + `_apply_fallback_to_alive_enemies`：目标失效那一刻把 `last_target_position` 写进所有活敌人的 `extra_data[&"fallback_target"]`，用 `_target_lost` 保证只遍历一次。新刷的敌人由 `spawn_one` 直接带上。

---

## 5. 阶段与波次

### `Sandbox extends Node2D`

入口场景根节点，阶段机宿主。

```gdscript
const TRANSITION_TIME := 1.2
const RAFT_CONFIG_DIR := "res://_Project/raft/rafts"
const WAVE_CONFIG_DIR := "res://_Project/game/waves"
const PREVIEW_RAFT_SCENE := preload("res://_Project/raft/raft.tscn")
const CANDIDATE_BAR_HEIGHT := 100.0
const HP_BAR_HEIGHT := 24.0
const BAR_HEIGHT := 10.0
const BAR_GAP := 4.0

@export play_area_aspect / play_area_margin / battle_camera_zoom / battle_player_bottom_offset / build_camera_zoom

var phase_machine: GameStateMachine
var raft_configs: Array[RaftConfig]
var wave_configs: Array[EnemyWaveConfig]
var current_wave_index: int
var preview_cell / is_preview_visible / preview_raft

@onready player_ship / raft_manager / enemy_manager / camera / fade_rect
         ui_sprite / candidate_bar / test_fire_button / health_bar / shield_bar / body_bar
```

`_ready` 顺序：加载配置 → 布局 UI → 注边界 → 建阶段机 → 切初始阶段。

`get_play_bounds()` 是游玩区（宽 = 高 × `play_area_aspect`，四边内收 `play_area_margin`），`get_battle_view_bounds()` 是相机完整视野（含右侧 UI）。**敌人出屏判定用前者，子弹销毁用后者。**

视口尺寸必须从 `ProjectSettings.get_setting("display/window/size/viewport_width")` 读，`get_viewport_rect()` 在 headless 下返回 1152×1152。

相机位置是**推导**的，不要手写：`_get_camera_position_for(zoom, bottom_offset)` → `x = (viewport_world.x - play_width) / 2`、`y = bottom_offset - viewport_world.y / 2`。

### `GameState` / `GameStateMachine`

`GameStateMachine._init` 里设 `initial_state_key = &"battle"`，`state_scripts` 由 `Sandbox._create_phase_machine()` 显式给。

### `BattleState` / `BuildState`

两段计时的状态机：

```gdscript
# BattleState
WAVE_START_DELAY_FRAMES = 60      # 进入战斗到开波
WAVE_CLEAR_DELAY_FRAMES = 90      # 清波到切拼船

func _on_enter(): 清子弹 / 开相机 / 开核心 / 显血条 / 连 wave_cleared
func _on_exit():  关核心 / 隐血条 / 断信号 / clear_all
func _physics_update(delta): 倒计时 → _start_current_wave() 或 change_phase_with_transition(&"build")
func _start_current_wave():
    var index := sandbox.current_wave_index % wave_count
    sandbox.current_wave_index = (index + 1) % wave_count    # 取完立刻推进
    sandbox.enemy_manager.start_wave(sandbox.wave_configs[index])
```

**索引推进放在开波时而不是清波回调里**。早期放在 `_on_wave_cleared` 里没生效过，挪到 `_start_current_wave` 才稳定。

`BuildState` 处理放置 / 旋转 / 拆除 / 候选池，木筏增删全走 `RaftManager`，它只维护候选列表。

### `EnemyWaveConfig`

```gdscript
@export var enemy_configs: Array[EnemyConfig] = []   # 只是列表
@export var behavior_script: Script
@export var state_scripts: Array[Script] = []
```

**没有数量、间隔、位置字段。** 建字典的工作由 `EnemyManager._build_wave_config_dict()` 在开波时做（按每个 `EnemyConfig.key`）。

空 key 和重复 key 会 `push_error` 并跳过，所以 `EnemyConfig.key` **必须填**。

### `WaveState` / `WaveStateMachine`

和 `EnemyStateMachine` 同构，`_setup_state` 注入 `manager` 和 `wave`。

现有 5 个波次的状态都在 `game/waves/`，数值全写在各状态内部的常量里。

---

## 6. 全局系统

### `PoolManager`（autoload）

`autoload/pool_manager.gd`，无 `class_name`。

```gdscript
const POOL_SCENE_META := &"pool_scene"

func get_instance(scene: PackedScene) -> Node
func return_instance(node: Node) -> void
func clear() -> void
```

节点在池里是**脱离场景树**的状态（`remove_child` 后保存）。取出来时使用者需要自己 `add_child`。

池子记来源靠 `set_meta(POOL_SCENE_META, scene)`，所以同一个场景实例化出来的节点都能正确归位。

**池不认业务字段。** 回池前必须由使用方调 `reset_for_reuse()`，否则下一个使用者会拿到上一颗子弹的残留状态。目前只有 `BulletSprite` 走池。

### `AudioManager`（autoload）

`autoload/audio_manager.gd`，无 `class_name`。

```gdscript
const SFX_ROOT := "res://_Project/Arts/sounds"
const MAX_POLYPHONY: int = 4

var sfx_map: Dictionary        # StringName → AudioStream
var _player_map: Dictionary    # StringName → AudioStreamPlayer

func play_sfx(key: StringName, volume_db: float = 0.0) -> void
```

`_ready` 时递归扫 `SFX_ROOT` 下所有 `.wav`，**文件名去扩展名就是 key**。重名会 `push_warning` 然后覆盖。

**每个 key 一个独立 `AudioStreamPlayer`**，用时才 `AudioStreamPlayer.new()`。早期是 8 个播放器全局轮转，长音效会被子弹命中的短音效打断，所以改成了按 key 隔离。

`play_sfx` 在 key 不存在时**静默返回**——素材是陆续补的，调用点可以先接上。

当前调用点（改路径或改 key 时全要同步）：

| 位置 | key | 音量 |
|---|---|---|
| `Raft._fire` | `xjimix2` | 默认 |
| `Bullet._on_hit` | `xmanbox2` | -12 |
| `BuildState._try_place` | `wow` | 默认 |
| `BuildState._try_remove` | `oh_yeah` | 默认 |
| `BattleState._on_enter` | `xomajirimanbox` | -6 |
| `BattleState._on_wave_cleared` | `xwashaimanbox` | -6 |
| `PlayerShip._on_death` | `lives` | -20 |
| `EnemyShip._on_death` | `laugh` | -12（`LEFT_SCREEN` 时不播） |

---

## 7. 容易出事的地方

### 路径引用

所有 `res://` 路径集中在这些位置，改目录时要一起改：

**代码里的 `const`：**

| 文件 | 常量 | 路径 |
|---|---|---|
| `autoload/audio_manager.gd` | `SFX_ROOT` | `res://_Project/Arts/sounds` |
| `bullet/bullet_manager.gd` | `BULLET_SPRITE_SCENE` | `bullet/sprite/bullet_sprite.tscn` |
| `bullet/bullet_manager.gd` | `BULLET_SCENE` | `bullet/actual/bullet.tscn` |
| `bullet/actual/bullet.gd` | `DEFAULT_BULLET_TYPE_PATH` | `bullet/basic_buffs/basic_bullet_type.tres` |
| `bullet/actual/bullet.gd` | `DEFAULT_STATE_MACHINE_PATH` | `bullet/actual/bullet_state_machine.gd` |
| `bullet/actual/basic_bullet_state_machine.gd` | `STRAIGHT_STATE` | `bullet/actual/basic_bullet_state.gd` |
| `raft/raft.gd` | `DEFAULT_CONFIG` | `raft/rafts/basic_raft/basic_raft_config.tres` |
| `raft/raft.gd` | `DEFAULT_TEXTURE` | `Arts/icon.svg` |
| `raft/raft.gd` | `DEFAULT_VISUAL_STATE_PATH` | `raft/visual_states/default_visual_state.gd` |
| `ship/enemy_ship/enemy_ship.gd` | `BULLET_SCENE` | `bullet/actual/bullet.tscn` |
| `ship/player_ship/player_ship.tscn` | （场景引用） | `raft/rafts/core_raft/core_config.tres` / `split_raft/split_raft_config.tres` |
| `sandbox.gd` | `RAFT_CONFIG_DIR` | `raft/rafts` |
| `sandbox.gd` | `WAVE_CONFIG_DIR` | `game/waves` |
| `sandbox.gd` | `PREVIEW_RAFT_SCENE` | `raft/raft.tscn` |
| `game/waves/wave_N_state.gd` | `BULLET_DATA` 等 | 各自的子弹模板 |
| `raft/rafts/*/` 里的状态 | `BULLET_DATA` / `PELLET_TYPE_PATH` / `CANNON_DATA` | 各自目录下的 `.tres` |

`.tscn` / `.tres` 的 `ext_resource` 同时带 `uid` 和 `path`，**改路径时 uid 也要一起改**，否则 Godot 会优先按 uid 找旧文件、找不到就报错。

### 池化后必须重置

`BulletSprite.reset_for_reuse()` 必须列全所有业务字段。新增字段时忘了在这里清，就会污染下一个使用者。

### 占用状态必须释放

`Raft.is_occupied` 的释放点只有 `BulletManager._kill` 和 `_recycle`。任何新的子弹销毁路径不经过它们，那块木筏会永久卡住。

### `previously freed` 引用

玩家死亡后 `PlayerShip` 被 `queue_free`，但 `EnemyManager.target_entity` 还指着它。**对带类型的属性赋一个 freed 对象会直接报错**，必须先 `is_instance_valid()`。

同样的坑在 `EnemyShip.get_target_position()`——`freed != null` 的判断在 Godot 4 里不可靠，用 `is_instance_valid`。

### `z_index` 范围

合法范围是 `-4096 ~ 4096`。超了引擎会报错并忽略设置。`CollisionShape2D` 当前设成 `799`（仅影响调试绘制的顺序，不影响判定）。

### GDScript 的格式化

`String %` 只支持 `%s` / `%c` / `%d` / `%o` / `%x` / `%X` / `%f` / `%v` / `%%`。**没有 `%g`**，写 `"%g" % x` 会原样输出 `%g`。

### 状态实例复用

所有状态都是 `new()` 一次然后复用。`_on_enter` 不重置字段 = 第二次进入带着上次的数据。

### 时序

一律用 `_physics_process` + 整数帧计数。用 `_process` 或浮点累加会出现帧率相关的漂移。

现有的浮点累加只有两处，都是刻意的：`BasicEnemyState` / `SmallEnemyState` 的移动插值（`lerpf` 需要连续值），以及它们的射击计时。要严格帧对齐的话可以改，但目前没出问题。

### 目录扫描

`Sandbox` 会在启动时扫两个目录：

- `raft/rafts/`：递归，收所有 `RaftConfig`，`is_core == true` 的排除
- `game/waves/`：只收 `wave_` + 纯数字 + `.tres`，按数字升序

往这两个目录里放东西前先确认命名规则，放错位置不会被扫到、也不会报错。

### 视图尺寸

`get_viewport_rect()` 在 headless 下返回 `1152×1152`，和实际视口不符。一律从 `ProjectSettings.get_setting("display/window/size/viewport_width"/"...height")` 读。

---

## 8. 如果要转 C#

不敢保证下一棒还用 GDScript，这里写清楚迁移要注意的东西。

### 建议的流程

**不要一次性全转。** 这个项目的耦合点比代码量看起来少，但都集中在几个地方，一次性平移很容易在中间态卡住。

推荐顺序：

1. **先转 `basic_classes/`**（`Entity` / `State` / `StateMachine` / `Direction` / `Damage`）。这几个是纯逻辑，没有场景依赖，转完能单独测。
2. **转数据层**（`BulletData` / `BulletBuff` / `BulletType` / `RaftConfig` / `EnemyConfig` / `EnemyWaveConfig`）。全是 `Resource` 的字段搬运，注意 `[Export]` 和 `Godot.Collections.Array<T>` / `Dictionary` 的写法。
3. **转 `BulletSprite` + `MoveState` + `BulletManager`**。这块逻辑最密（五段处理 + 队列 + 池），建议对着 GDScript 版本逐段翻译，每段转完跑一次。
4. **转 `Raft` + `RaftManager`**。端口通道、箭头绘制、表现状态三块可以最后再转，先保证路由逻辑对。
5. **转 `Ship` / `ShipStats` / `PlayerShip` / `EnemyShip` / `EnemyManager`**。
6. **最后转 `Sandbox` 和各个状态的具体实现**。

### 关键差异

**`RefCounted` → `RefCounted`**：`State` 和 `ShipStats` 在 C# 里还是 `RefCounted`（继承 `GodotObject`），不是 `Node`。它们能拿到 `get_tree()` 吗？——**不能**。`State` 里所有 `get_tree()` 调用在 GDScript 版里都是从宿主（`raft` / `enemy_ship` / `bullet`）转发过去的，C# 里要保持这个模式。

**`Callable` / 信号**：GDScript 的 `signal` + `connect` 在 C# 里是 C# event 或者 `[Signal] delegate`。`ShipStats` 那三个信号建议用 C# event（`public event Action<float, float> HpChanged`），因为 C# 代码里订阅更自然。

**typed Array**：`Array[RaftPlacement]` 在 `.tscn` 里存成 `Array[ExtResource(...)]`，C# 那边是 `Godot.Collections.Array<RaftPlacement>`。场景文件格式兼容，但 C# 侧的 `[Export]` 类型要对上，否则编辑器里存不进去。

**`@export var behavior_script: Script`**：C# 里对应 `[Export] public Script BehaviorScript`。`script.new()` 在 C# 里是 `behaviorScript.Call("new")` 或者 `GD.Load<CSharpScript>` 后 `Instantiate()`。**注意 `Script.new()` 返回的是 `GodotObject`，要强转成 `State`。**

**`Dictionary` 的键类型**：GDScript 的 `Dictionary` 键可以是 `StringName`，C# 里 `Godot.Collections.Dictionary` 的键也是 `Variant`，`StringName` 能用，但读出来是 `Variant` 要手动转。

**`is_instance_valid` 的对应物**：C# 里是 `GodotObject.IsInstanceValid(obj)`。**别用 `obj == null`**，freed 对象的 `== null` 在 C# 里同样不可靠。

**`_physics_process` 的顺序**：同一节点上多个脚本的 `_physics_process` 执行顺序由树序决定，C# 里一样。`BulletManager` 的五段处理依赖这个，转的时候不要拆成多个节点。

**`Node._on_ready` 这种钩子**：C# 里没有「子类覆写钩子、基类调钩子」的惯用法（`virtual` 可以，但要注意调用顺序）。建议保持 `public override void _Ready()` + `protected virtual void OnReady()` 的模式。

### 不要做的事

- **不要试图把 `Direction` 的位掩码改成 enum**。`mask_rotate` 依赖位运算，enum 会把它搞复杂。
- **不要用 `Node` 替代 `RefCounted`**。状态和 stats 一旦变成节点，信号连接、生命周期、池化都会跟着变，改动量比想象大。
- **不要删 `PoolManager`**。子弹数量上来之后对象池是刚需，C# 里继续用。
- **不要恢复「目录自动注册状态」**。那套在 C# 里更难调试，配置里显式给脚本更稳。
- **不要合并 `BulletManager` 的五个阶段**。看似能简化，实际上每段都依赖「上一段的产物要下一帧才能用」这个约束。

### C# 工具链

`.csproj` / `.sln` 还在，`project.godot` 的 `[dotnet]` 段也保留着。直接建 `.cs` 文件就能编译。如果要彻底去 C#，删 `[dotnet]` 段、`.csproj`、`.sln`、`[config/features]` 里的 `"C#"` 即可。
