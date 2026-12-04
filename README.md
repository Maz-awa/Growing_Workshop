# Godot_Relay

拼木筏打怪的 Godot 4 项目。核心发射子弹，子弹在木筏之间逐格路由（导流 / 分裂 / 吸收），飞出船体后命中敌人。玩家在战斗阶段移动整船，在拼船阶段摆木筏、改子弹路径。

> 项目已从上一棒的 C# 版本归并为纯 GDScript：旧 C# 源码和自动吸附玩法全部移除，`.csproj` / `.sln` 和 C# 工具链保留，下一棒想用 C# 可以直接写。
> 还没做的：玩家移动、相机跟随、对象池、完整数值模型。

## 怎么跑

用 Godot 4.7 打开项目，运行 `res://_Project/Scenes/main.tscn`（主场景，只实例化 `sandbox.tscn`）。

- 自动进入战斗阶段，核心每秒向上发一颗子弹，敌人从上方生成并反击
- 本波敌人清空后自动切到拼船阶段
- 拼船阶段：鼠标左键放置木筏（必须贴着已有木筏），`Q` `E` 旋转朝向，右键拆除，`空格` 回战斗
- 木筏贴图的朝向就是子弹的出口方向，核心是暖色那个

## 目录

```
_Project/
  Scenes/main.tscn          项目主场景，只实例化 sandbox
  sandbox.tscn              游戏入口场景
  sandbox.gd                阶段机宿主，持有船体与两个 manager 的引用
  basic_classes/            Entity / State / StateMachine / Direction
  bullet/                   子弹数据、船内表现、真实子弹、BulletManager
  raft/                     木筏、木筏配置、木筏管理器、木筏行为状态
    core/                   核心木筏
    states/                 木筏行为状态（normal / split）
  ship/                     船基类、玩家船、敌人、敌人管理器、敌人状态
    enemy_ship/
      straight_chase_enemy/ 敌人状态机与状态
  game/                     游戏阶段机与阶段状态
  Arts/                     美术资源
```

## 核心概念

### 格子坐标系

船的木板以 `Vector2i` 格子为单位，一个格子边长 `Raft.CELL_SIZE`（当前 40 像素）。世界坐标 = `Vector2(cell) * CELL_SIZE`。整个游戏只有这一处定义格子大小，其他代码一律引用 `Raft.CELL_SIZE`。

核心木筏固定在 `(0, 0)`。

### 子弹的两段生命周期

1. **船内**：`BulletSprite` 是纯表现节点，逻辑由 `BulletManager` 驱动。每走半格发一次 `bullet_arrived`，走到木筏中心时由 `Raft.on_bullet_reached_center()` 决定下一步：换方向、停留、分裂、还是被吸收。
2. **船外**：`Bullet` 是 `Area2D`，直线飞行，撞到不同阵营的 `Ship` 就扣血并消失。

两段用不同的类，是因为船内要精确到格子、船外只要直线飞。

### 状态机三层结构

```
State            实函数管 is_alive 门禁，把生命周期拆成 _on_enter / _on_exit / _update / _physics_update 四个钩子
  └ StateMachine  注册表 + 按 key 切换 + 目录自动注册；本身也是一个 State，可以被父状态机当作整体
      └ 具体状态机  EnemyStateMachine / RaftStateMachine / GameStateMachine
```

约定：

- 状态文件不写 `class_name`，靠 `_init` 里 `state_name` 作为注册键
- 状态机在自己的脚本同级 `states/` 目录里扫 `.gd` / `.gdc`，`can_handle` 通过才注册
- 状态实例复用，`_on_enter` 必须重置内部字段
- 状态之间只通过 `change_state_to(&"key")` 切换，不直接持引用

### 数据驱动

敌人和木筏都不写子类，靠「配置资源 + 状态机脚本」描述：

- `EnemyConfig`：血量、移速、射程、攻击间隔、子弹模板、状态机脚本
- `RaftConfig`：进出端口、默认出口、停留时间、buff、贴图、状态机脚本
- 配置里的 `state_machine_script` 是 `Script` 引用，`states_dir_path` 为空时用状态机脚本同级的 `states/`

## 接口清单

标注 `[钩子]` 的是给子类覆写的，外部不调。

### 基础类

**`Entity extends Area2D`** — 可被瞄准的单位基类

- `signal entity_entered(entity: Entity)`：子节点进入时转发
- `get_aim_position() -> Vector2`：被瞄准的位置，默认是 `global_position`
- `[钩子] _on_ready()`：`Entity._ready()` 完成后调

**`State extends RefCounted`** — 状态基类

- `var state_machine: StateMachine` / `var is_alive: bool` / `var state_name: StringName`
- `change_state_to(state_key: StringName)`：按 key 请求切换
- `on_enter()` / `on_exit()` / `update(delta)` / `physics_update(delta)`：实函数，管 `is_alive` 和门禁
- `[钩子] _on_enter()` / `_on_exit()` / `_update(delta)` / `_physics_update(delta)`

**`StateMachine extends State`** — 状态机基类

- `var fallback_state: State` / `var allowed_state_script: Script` / `var states_dir_path: String` / `var initial_state_key: StringName`
- `register_state(key, state)`：手动注册
- `register_states_from_dir()`：扫 `states_dir_path` 自动注册，**必须显式调用**
- `change_state_by_key(key)` / `change_state(next)` / `restart_state()` / `get_current_state()`
- `can_handle(next) -> bool`：默认按 `allowed_state_script` 判断，子类覆写成 `is XxxState`
- `[钩子] _setup_state(state) -> bool`：注册时注入依赖，返回 false 拒绝注册

### 子弹

**`BulletData extends Resource`** — 一颗子弹的数据

- `signal data_changed`
- `move_speed` / `faction` / `base_damage` / `buffs`
- `enum Factions { NO_FACTION, PLAYER, ENEMY }`
- `get_damage() -> float`：目前直接返回 `base_damage`

**`Bullet extends Entity`** — 船外真实子弹

- `data: BulletData` / `angle: float`
- `setup(data, angle, position)`：发射前调用
- `die()`：销毁

**`BulletSprite extends Sprite2D`** — 船内子弹表现

- `signal bullet_arrived`
- `enum BulletState { WAITING, ENTERING, PROCESSING, STAYING, LEAVING }`
- `enum DeathCause { ... }`
- `move_to(target, duration)` / `die(death_cause)` / `is_alive()` / `is_staying()`
- `var state` / `var current_raft` / `var bullet_data`

**`BulletCenterResult extends RefCounted`** — 木筏处理子弹后的返回值

- `is_passable` / `stay_time` / `out_dir` / `spawned_bullets`
- `rotate_all(rot)`：把里面所有方向从本地转世界

**`BulletManager extends Node2D`** — 船内子弹路由

- `@export var core: CoreRaft` / `@export var world_node: Node2D`
- `var raft_manager: RaftManager`：由 `PlayerShip` 注入
- `clear_all_ship_bullets()` / `clear_all_world_bullets()`
- `cell_to_world(cell) -> Vector2`

**`BulletBuff extends Resource`** — buff 占位类型，内部待实现

**`MoveState extends RefCounted`** — 按物理帧推进的插值移动

- `start(start_pos, end_pos, duration)` / `tick()` / `get_current_position()` / `is_finished()` / `stop()`

### 木筏

**`Raft extends Sprite2D`** — 木筏基类

- `const CELL_SIZE: float = 40.0`
- `@export var config: RaftConfig` / `@export var cell: Vector2i` / `@export var raft_rot: int`
- `var is_occupied: bool` / `var state_machine: RaftStateMachine`
- `can_enter(world_dir)` / `can_exit(world_dir)`
- `on_bullet_reached_center(data, in_dir) -> BulletCenterResult`：外部唯一入口，`in_dir` 是世界方向
- `[钩子] _handle_bullet(data, in_dir)`：本地方向，基础路由 + 状态行为
- `[钩子] _apply_bullet_config(data, res)`：把 config 写进结果
- `[钩子] _create_state_machine()`：按 config 建状态机

**`CoreRaft extends Raft`** — 核心木筏，定时发射

- `signal core_fired(dir: int)`
- `var is_firing: bool`：拼船阶段由阶段机关闭

**`RaftConfig extends Resource`**

- `in_ports_mask` / `out_ports_mask` / `default_out_dir` / `stay_time` / `buffs`
- `texture: Texture2D` / `state_machine_script: Script` / `states_dir_path: String` / `initial_state_key: StringName`

**`RaftManager extends Node2D`** — 木筏登记表，木筏增删的唯一入口

- `get_raft(cell) -> Raft` / `has_raft(cell) -> bool`
- `place_raft(raft, cell)`：登记并挂到宿主船下
- `remove_raft(cell)`：注销并 `queue_free`
- `rebuild()`：从宿主船子树重建

**`RaftState extends State`**

- `var raft: Raft`
- `[钩子] handle_bullet(data, res, in_dir)`：本地方向

**`RaftStateMachine extends StateMachine`**

- `var raft: Raft`
- `can_handle` 判 `is RaftState`，`_setup_state` 注入 `raft`

**木筏状态**：`raft/states/normal_state.gd`（空实现）、`raft/states/split_state.gd`（本地方向为 DOWN 时分裂左右两颗）

### 船

**`Ship extends Entity`**

- `@export var faction: BulletData.Factions`
- `var stats: ShipStats`
- `take_damage(amount)`：转发给 `stats`
- `[钩子] _create_stats() -> ShipStats`：决定用哪种数值类
- `[钩子] _on_death(death_cause)`

**`ShipStats extends RefCounted`**

- `signal hp_changed(current, maximum)` / `signal died(death_cause)`
- `max_hp` / `hp`（setter 带 clamp）
- `take_damage(amount)` / `die(death_cause)` / `is_alive()`

**`PlayerShip extends Ship`**

- 覆写 `_on_ready`：把 `RaftManager` 注入 `BulletManager` 并 `rebuild()`
- 覆写 `_on_death`：暂时直接 `queue_free`（整棵子树销毁，发射自然停止）

**`EnemyShip extends Ship`**

- `@export var target_entity: Entity` / `@export var config: EnemyConfig`
- `var state_machine: EnemyStateMachine`
- `fire_at(target_position)`：朝目标发射一颗敌方子弹
- `get_stats() -> EnemyStats` / `get_target_position() -> Vector2`
- `[钩子] _create_state_machine()` / `[钩子] _create_stats()`

**`EnemyConfig extends Resource`**

- `max_hp` / `move_speed` / `attack_range` / `attack_interval_frames`
- `bullet_data: BulletData` / `state_machine_script: Script` / `states_dir_path: String`

**`EnemyStats extends ShipStats`**

- `move_speed` / `attack_range` / `attack_interval_frames` / `bullet_data`
- `setup(config)`：从配置灌数值

**`EnemyManager extends Node2D`**

- `signal wave_cleared`
- `@export var enemy_scene` / `enemy_config` / `target_entity` / `wave_size` / `spawn_interval_frames` / `spawn_y` / `spawn_x_range`
- `start_wave()` / `clear_all()` / `spawn_one() -> EnemyShip`

**`EnemyState extends State`**：`var enemy_ship: EnemyShip`

**`EnemyStateMachine extends StateMachine`**：`var enemy_ship`，`can_handle` 判 `is EnemyState`

**敌人状态**：`straight_chase_enemy/states/straight_chase_state.gd`（追击）、`attack_state.gd`（射程内按间隔开火）

### 阶段

**`Sandbox extends Node2D`** — 原型入口，持有阶段机

- `var phase_machine: GameStateMachine`
- `var preview_cell: Vector2i` / `var is_preview_visible: bool`：拼船阶段鼠标格子预览
- `world_to_cell(position) -> Vector2i`
- `@onready` 引用：`player_ship` / `core_raft` / `raft_manager` / `enemy_manager`

**`GameState extends State`**：`var sandbox: Sandbox`

**`GameStateMachine extends StateMachine`**：`var sandbox`，`can_handle` 判 `is GameState`

**阶段状态**：`game/states/battle_state.gd`（开火 + 起波次，清空后切拼船）、`build_state.gd`（停火 + 放置 / 旋转 / 拆除木筏）

### 工具

**`Direction extends RefCounted`** — 位掩码方向工具

- 常量 `UP=1` / `RIGHT=2` / `DOWN=4` / `LEFT=8` / `ALL=15` / `NONE=0` / `DIRECTIONS`
- `dir_rotate(dir, rot, reverse)` / `mask_rotate(mask, rot)` / `opposite(dir)` / `has(mask, dir)`
- `to_str(mask)` / `mask_to_dirs(mask)` / `dir_to_vec2(dir)` / `dir_to_angle(dir)`

> 旧的 `Enums` 已随归并删除，当前项目里没有任何枚举集合脚本。

## 约定

- **方向语义**：`dir` 是单个方向位，`rot` 是旋转量（用单个方向位表示），`mask` 是多个方向的位或。「子弹往右飞」等于「从右边格子的 LEFT 面进入」，所以入口面 = `Direction.opposite(移动方向)`
- **伤害计算归消费方**：`Damage` 只负责装三种伤害值（护盾 / 本体 / 能量），不知道它们会被怎么处理。扣血、护盾吸收、能量结算全部发生在 `ShipStats.take_damage()` 里；某个对象如果需要特殊算法（比如「本次受伤取护盾伤和本体伤的平均值」），覆写自己的 `take_damage` 即可。`Bullet` 只负责把 `Damage` 递过去，不参与任何结算。
- **阵营**：`Ship.faction` 和 `BulletData.faction` 相同时子弹不伤害。`NO_FACTION` 的船会被双方子弹都打
- **时序**：会累积的计时用整数帧跑在 `_physics_process`；一次性计时（攻击冷却）用浮点秒也行
- **命名**：文件 `snake_case.gd`、类 `PascalCase`、方法/变量 `snake_case`；bool 用 `is_` 前缀；时间/坐标/速度加 `_time` / `_position` / `_speed` 后缀
- **钩子**：`_` 开头的方法默认是给子类覆写的；实函数（`on_enter` / `physics_update` 这类）锁住必要逻辑，不要覆写
- **顺序**：GDScript 官方 Code order，变量 public → private，方法 覆写 → public → private
