# Godot_Relay

拼木筏打怪的 Godot 4 项目。核心发射子弹，子弹在木筏之间逐格路由（导流 / 分裂 / 吸收），飞出船体后命中敌人。玩家在战斗阶段移动整船，在拼船阶段摆木筏、改子弹路径。

> 项目已从上一棒的 C# 版本归并为纯 GDScript：旧 C# 源码和自动吸附玩法全部移除，`.csproj` / `.sln` 和 C# 工具链保留，下一棒想用 C# 可以直接写。
> 还没做的：拼船 UI 的候选池、关卡演出、子弹穿透 / 追踪的实际行为、护盾数值。

## 怎么跑

用 Godot 4.7 打开项目，运行 `res://_Project/Scenes/main.tscn`（主场景，只实例化 `sandbox.tscn`）。

**战斗阶段**

- 自动进入，1 秒准备期后敌人从上方生成
- `WASD` 或方向键移动，按住 `Shift` 或鼠标右键切低速；低速时核心上方显示红色判定点
- 本波敌人清空后停 1.5 秒，再黑屏过场切到拼船

**拼船阶段**

- 船回到 `(0,0)`、镜头拉近，此时不能移动
- 鼠标左键放置木筏（必须贴着已有木筏），`Q` `E` 旋转朝向，右键拆除
- 放置范围：左右各 3 格、上下各 4 格；`(0,0)` 是锚点格，不能拆
- 右侧上方的「试发射」按钮点亮后核心照常发弹，可以实时看子弹路线；熄灭只停发，场上已有子弹不会被清掉
- `空格` 回战斗

木筏贴图的朝向就是子弹的出口方向，核心是暖色那块。

## 目录

```
_Project/
  Scenes/main.tscn          项目主场景，只实例化 sandbox
  sandbox.tscn              游戏入口场景
  sandbox.gd                阶段机宿主 + 画面布局参数（游玩区、相机、过场）
  autoload/                 全局自动加载脚本（对象池、音效）
  basic_classes/            Entity / State / StateMachine / Direction / Damage
  bullet/                   子弹基础（脚本、数据、默认配置）
    actual/                 船外真实子弹（Bullet / BulletState / BulletStateMachine / 默认直线状态机 / states/shotgun 之外的公共状态）
    sprite/                 船内子弹（BulletSprite / MoveState）
    other_classes/          子弹数据（BulletData / BulletBuff / BulletType / BulletCenterResult）
    basic_buffs/            默认子弹类型（BulletType 是 BulletBuff 子类）
    common_buffs/           通用 buff 预留目录，跨木筏、跨敌人复用的放这里
    bullet_manager.gd       船内子弹调度器
  raft/                     木筏基础（实体、管理器、基类）
    other_classes/          RaftConfig / RaftPlacement / RaftState / RaftStateMachine
    visual_states/          表现状态基类 + 默认实现（占用闪烁）
    rafts/                  自定义木筏，每个一个目录，自带 config / 状态 / 状态机
      basic_raft/           普通木筏
      core_raft/            核心木筏，周期向四方向发弹
      split_raft/           分裂木筏，下方进、左上出两颗
      splitter_raft/        分流器，下方进，按 上/右/左 顺序轮流送出
      shotgun_raft/         霰弹，让子弹炸成 4 颗弹丸
      cannon_raft/          重炮，吸收子弹充能，每 5 点打一发追踪弹
      energy_shield_raft/   能量盾，吸收子弹把能量伤害转成玩家护盾
      homing_raft/          追踪，让子弹变成追踪弹
      simple_boost_raft/    增伤木筏
      density_boost_raft/   增伤木筏
  ship/                     船基类、玩家船、敌人
    player_ship/            玩家船场景与脚本
    enemy_ship/             敌人脚本、管理器
      other_classes/        EnemyConfig / EnemyStats / EnemyState / EnemyStateMachine
      enemies/              自定义敌人，每个一个目录，自带配置 / 状态 / 状态机
        basic_enemy/        减速下移 + 三连发
        big_enemy/          下移后停下 + 环形弹幕
        small_enemy/        定向匀速飞行 + 连发 5 发，出屏即消失
  game/                     游戏阶段机与阶段状态
    other_classes/          EnemyWaveConfig / WaveState / WaveStateMachine
    game_states/            battle_state / build_state
    waves/                  波次配置，只认 wave_数字.tres 这种命名
      wave_1.tres ~ wave_5.tres
      wave_N_state.gd       每个波次自己的刷怪逻辑
  Arts/
    sounds/                 音效与人声切片，按文件名当 key 自动登记
```

## 核心概念

### 格子坐标系

船的木板以 `Vector2i` 格子为单位，一个格子边长 `Raft.CELL_SIZE`（当前 16 像素）。世界坐标 = `Vector2(cell) * CELL_SIZE`。整个游戏只有这一处定义格子大小。

核心默认在 `(0,0)`，但已经不是硬编码——位置由 `RaftManager.initial_layout` 决定，理论上可以有多个核心。

### 子弹的两段生命周期

1. **船内**：`BulletSprite` 是纯数据 + 贴图，逻辑全在 `BulletManager`。每走半格由 `tick()` 返回 `ARRIVED`，走到木筏中心时交给 `Raft.on_bullet_reached_center()` 决定下一步：换方向、停留、分裂、还是被吸收。
2. **船外**：`Bullet` 是 `Area2D`，移动由 `BulletType` 指定的状态机决定（默认直线），命中用 `cast_motion` 形状扫掠，撞到不同阵营的 `Ship` 就扣血并消失。飞出相机可见区域时自动销毁。

两段用不同的类，是因为船内要精确到格子、船外要自由行为。

### 伤害模型

```
Damage (RefCounted)        shield / body / energy
BulletBuff (Resource)      三种伤害类型各自有 flat 和 mult
BulletType (Resource)      继承 BulletBuff，多三个状态机字段
BulletData (Resource)      base_shield / base_body / base_energy + bullet_type + damage_buffs
```

`get_damage()` 的顺序是「基础值 → 全部加算（含 `bullet_type.flat`）→ 全部乘算（含 `bullet_type.mult`）」，每个 buff 对每种伤害类型都是一个独立乘区，不分组。

`Damage` 只负责装数值，怎么消费由 `ShipStats.take_damage()` 决定：先扣护盾，护盾没吸收完的比例再穿透到本体。

### 状态机三层结构

```
State            实函数管 is_alive 门禁，把生命周期拆成 _on_enter / _on_exit / _update / _physics_update 四个钩子
  └ StateMachine  注册表 + 按 key 切换 + 目录自动注册；本身也是一个 State，可以被父状态机当作整体
      └ 具体状态机  EnemyStateMachine / RaftStateMachine / BulletStateMachine / GameStateMachine
```

约定：

- 状态文件不写 `class_name`，靠 `_init` 里 `state_name` 作为注册键
- 配置里只有一个 `behavior_script`，指向 `State` 子类——可以是单个状态，也可以是状态机（状态机本身也是 `State`）
- 状态机在 `_init` 里设 `initial_state_key` 和 `default_state_scripts`（preload 子状态脚本），`on_enter()` 时自动注册子状态并切到初始状态
- 外部想覆盖子状态，就往配置的 `state_scripts` 数组塞脚本，非空时优先于 `default_state_scripts`
- 状态实例复用，`_on_enter` 必须重置内部字段
- 状态之间只通过 `change_state_to(&"key")` 切换，不直接持引用

### 数据驱动

敌人、木筏、子弹都不写子类，靠「配置资源 + 行为脚本」描述：

- `EnemyConfig`：血量、护盾、`behavior_script`
- `RaftConfig`：进出端口、默认出口、停留时间、buff、贴图、`behavior_script`
- `BulletType`：`behavior_script` + 伤害修正
- `RaftPlacement`：一块木筏的 `scene` / `config` / `cell` / `raft_rot`，由 `RaftManager.initial_layout` 批量生成

自定义木筏放 `raft/rafts/<名字>/`，自定义敌人放 `ship/enemy_ship/enemies/<名字>/`，每个目录自带自己的 config、状态、状态机。拼船随机池递归扫 `raft/rafts/`，加载所有 `RaftConfig`，`is_core` 为 true 的排除。

### 画面布局

`Sandbox` 上几个参数决定整个画面：

| 变量 | 含义 |
|---|---|
| `play_area_aspect` | 游玩区宽高比，高度吃满视口，宽度由它算 |
| `play_area_margin` | 游玩区四边内收的像素 |
| `battle_camera_zoom` / `build_camera_zoom` | 两套相机缩放（单值） |
| `battle_player_bottom_offset` | 战斗时 `(0,0)` 距游玩区底边的像素 |

相机坐标不手填，由 `_get_camera_position_for(zoom, bottom_offset)` 算出来。`get_play_bounds()` 返回玩家可移动的世界矩形，`get_battle_view_bounds()` 返回整块可见区域（子弹出屏判定用）。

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

- `var fallback_state: State` / `var initial_state_key: StringName` / `var state_scripts: Array[Script]` / `var default_state_scripts: Array[Script]`
- `register_state(key, state)`：手动注册
- `register_state_from_script(script)`：从脚本实例化并注册，key 用 `state_name`
- `change_state_by_key(key)` / `change_state(next)` / `restart_state()` / `get_current_state()`
- `can_handle(next) -> bool`：子类覆写成 `is XxxState`
- `on_enter()` 自动注册 `state_scripts`（空则 `default_state_scripts`）并切到 `initial_state_key`
- `[钩子] _setup_state(state) -> bool`：注册时注入依赖，返回 false 拒绝注册

### 子弹

**`Damage extends RefCounted`** — 一次伤害结算的数据包

- `shield` / `body` / `energy`

**`BulletBuff extends Resource`** — 伤害修正

- `shield_flat` / `shield_mult` / `body_flat` / `body_mult` / `energy_flat` / `energy_mult`

**`BulletType extends BulletBuff`** — 子弹类型，唯一能改变行为的 buff

- `behavior_script: Script`（State 子类，状态机或单个状态）/ `state_scripts: Array[Script]`
- `modulate: Color`：子弹渲染颜色
- `scale: float`：整体缩放，贴图和碰撞箱一起变
- `speed_ratio: float`：速度倍率，`Bullet._on_ready` 里乘到 `data.move_speed`

**`BulletData extends Resource`** — 一颗子弹的数据

- `signal data_changed`
- `move_speed` / `faction` / `base_shield` / `base_body` / `base_energy` / `bullet_type` / `damage_buffs`
- `enum Factions { NO_FACTION, PLAYER, ENEMY }`
- `get_damage() -> Damage`：按「加算 → 乘算」算出三种类型的最终值

**`Bullet extends Entity`** — 船外真实子弹

- `data: BulletData` / `angle: float` / `behavior: State` / `despawn_bounds: Rect2`
- `setup(data, angle, position)`：发射前调用
- `move_straight(delta)`：直线推进一帧，命中就结算；行为脚本可以调它
- `die()`：销毁
- `[钩子] _can_interact_with(entity) -> bool`：默认只和不同阵营的 `Ship` 交互
- `[钩子] _on_hit(entity)`：命中结算，拿到实际伤害后飘出伤害数字

**`BulletState extends State`** — 子弹移动状态基类，持有 `var bullet: Bullet`

**`BulletStateMachine extends StateMachine`** — `can_handle` 判 `is BulletState`

**子弹状态**：`bullet/actual/basic_bullet_state.gd`（默认直线，每帧调 `bullet.move_straight(delta)`）、`raft/rafts/homing_raft/homing_state.gd`（追踪）

**`BulletSprite extends Sprite2D`** — 船内子弹，纯数据 + 贴图

- `enum Event { MOVING, ARRIVED, DEATH_FINISHED }`
- `enum Phase { ENTERING, PROCESSING, STAYING, LEAVING }`
- `enum DeathCause { LAUNCHED, BLOCKED, OCCUPIED, ABSORBED, EXHAUSTED, HANDOVER, CLEARED, ... }`
- `var phase` / `var cell` / `var target_cell` / `var dir` / `var step_count` / `var life_left` / `var stay_frames_left` / `var current_raft` / `var is_passable` / `var bullet_data`
- `life_left`：剩余寿命（格），每离开一格减 1；最后一格是带着 0 寿命走完、经过木筏计算后才判 `EXHAUSTED`；木筏状态可以给它续命
- `var is_dying` / `var dying_frames_left`：死亡表现
- `var pending_spawns: Array[Dictionary]`：木筏请求生成的下游子弹
- `tick() -> Event`：前进一个物理帧
- `die(cause)`：标记死亡并开始死亡帧
- `bind_data(data)`：切换 `BulletData` 并重连 `data_changed`
- `reset_for_reuse()`：回池前复原全部字段

**`BulletCenterResult extends RefCounted`** — 木筏处理子弹后的返回值

- `is_passable: bool` / `stay_time: float`

**`BulletManager extends Node2D`** — 船内子弹调度器

- `@export var world_node: Node2D` / `@export var initial_life: int`
- `var raft_manager: RaftManager` / `var despawn_bounds: Rect2` / `var bullet_move_time: float`
- `initial_life`：核心生成子弹时的初始寿命（格），默认 16
- `spawn_bullet(cell, dir, data, step, source = null, life_left = -1)`：请求生成，`life_left` 为负时用 `initial_life`
- `request_launch(data, angle, position)`：请求发射真实子弹
- `clear_all_ship_bullets()` / `clear_all_world_bullets()`
- `cell_to_world(cell) -> Vector2`

**`MoveState extends RefCounted`** — 按物理帧推进的插值移动

- `start(start_pos, end_pos, duration)` / `tick()` / `get_current_position()` / `is_finished()` / `stop()`

### 木筏

**`Raft extends Sprite2D`** — 木筏基类

- `const CELL_SIZE: float = 16.0`
- `@export var config: RaftConfig` / `@export var cell: Vector2i` / `@export var raft_rot: int`
- `var is_occupied: bool` / `var behavior: State` / `var visual_state: RaftVisualState`
- `can_enter(world_dir)` / `can_exit(world_dir)`
- `on_bullet_reached_center(data, in_dir, sprite) -> BulletCenterResult`：外部唯一入口，`in_dir` 是世界方向
- `request_spawn(cell, dir, data, sprite)` / `request_launch(data, angle, position)`
- `[钩子] _handle_bullet(data, in_dir, sprite)`：本地方向，基础路由 + 状态行为
- `[钩子] _apply_bullet_config(data, res)`
- `[钩子] _create_behavior() -> State`

核心木筏不是独立类，就是「`is_core = true` 的 `Raft`」，在 `_on_physics_update` 里按 `fire_interval_frames` 向 `out_ports_mask` 各方向发弹。`is_firing` 字段只在核心上有意义，拼船阶段由阶段机关闭。

**`RaftConfig extends Resource`**

- `in_ports_mask` / `out_ports_mask` / `default_out_dir` / `stay_time` / `buffs`
- `texture` / `center_texture` / `bullet_type` / `visual_state_script` / `behavior_script` / `state_scripts`
- `is_core` / `fire_interval_frames` / `modulate`

**`RaftPlacement extends Resource`** — 一块木筏的初始摆放

- `scene: PackedScene` / `config: RaftConfig` / `cell: Vector2i` / `raft_rot: int`

**`RaftManager extends Node2D`** — 木筏登记表，木筏增删的唯一入口

- `@export var raft_scene: PackedScene` / `@export var initial_layout: Array[RaftPlacement]`
- `build_initial_layout()`：按 `initial_layout` 摆好整条船
- `spawn_raft(placement) -> Raft`
- `get_cores() -> Array[Raft]`
- `get_raft(cell)` / `has_raft(cell)` / `place_raft(raft, cell)` / `remove_raft(cell)` / `rebuild()`

**`RaftState extends State`**：`var raft: Raft`，`[钩子] handle_bullet(data, res, in_dir, sprite)`

**`RaftStateMachine extends StateMachine`**：`can_handle` 判 `is RaftState`，`_setup_state` 注入 `raft`

**木筏状态**：`raft/rafts/split_raft/split_state.gd`（本地方向为 DOWN 时分裂左右两颗）。没有行为脚本的木筏走基础端口路由，不需要单独的空状态。

### 船

**`Ship extends Entity`**

- `@export var faction: BulletData.Factions`
- `var stats: ShipStats`
- `take_damage(damage: Damage) -> float`：转发给 `stats`，返回实际造成的伤害总量
- `[钩子] _create_stats() -> ShipStats` / `[钩子] _on_death(death_cause)`

**`ShipStats extends RefCounted`**

- `signal hp_changed(current, maximum)` / `signal died(death_cause)`
- `max_hp` / `hp` / `max_shield` / `shield`
- `take_damage(damage: Damage) -> float`：先扣护盾，溢出比例穿透本体，返回实际伤害总和
- `die(death_cause)` / `is_alive()`

**`PlayerShip extends Ship`**

- `@export var move_speed` / `@export var slow_ratio` / `@export var max_hp`（默认 10）/ `@export var max_shield`（默认 15）
- `var move_bounds: Rect2`（由 `Sandbox` 注入）/ `var is_movement_enabled: bool`
- `clear_all_bullets()` / `reset_to_origin()`
- `[钩子] _on_ready()`：建初始布局、把 `RaftManager` 注入 `BulletManager`
- `[钩子] _create_stats()`：按 `max_hp` / `max_shield` 建 `ShipStats`，开局满血满盾
- 进 `entity_player` 组，供「找玩家船」一类的逻辑使用

**`EnemyShip extends Ship`**

- `@export var target_entity: Entity` / `@export var config: EnemyConfig`
- `var target_position: Vector2` / `var behavior: State` / `var despawn_bounds: Rect2`
- `var extra_data: Dictionary`：外部附加参数，`EnemyShip` 不关心里面有什么，状态按约定的 key 读
- `fire_at(target_position, bullet_data)`：朝目标发射一颗敌方子弹
- `get_stats() -> EnemyStats` / `get_target_position() -> Vector2`
- 进 `entity_enemy` 组，供「找最近敌人」一类的逻辑使用
- 目标被销毁时 `get_target_position()` 退回 `extra_data[&"fallback_target"]`

**`EnemyConfig extends Resource`**：`max_hp` / `max_shield` / `key` / `scale` / `behavior_script` / `state_scripts`。移动速度属于状态职责，不在这里配。

**`EnemyStats extends ShipStats`**：`setup(config)`，灌 `max_hp` / `max_shield`。移动速度不在这里，由状态自己定义。

**`EnemyManager extends Node2D`**

- `signal wave_cleared`
- `@export var enemy_scene` / `enemy_config` / `target_entity` / `wave_size` / `spawn_interval_frames` / `spawn_y` / `spawn_x_range`
- `var despawn_bounds: Rect2` / `var play_bounds: Rect2`
- `var wave: EnemyWaveConfig` / `var wave_behavior: State` / `var wave_enemy_configs: Dictionary`
- `start_wave(wave = null)`：传了带 `behavior_script` 的波次时，刷怪节奏交给波次行为；否则走 `wave_size` / `spawn_interval_frames` 的默认流程
- `clear_all()` / `spawn_one(config = null) -> EnemyShip` / `notify_wave_cleared()`
- `get_alive_count()` / `get_wave_enemy_config(key)`
- `last_target_position`：目标最后已知位置，目标销毁后写进所有活敌人的 `extra_data`（占位逻辑）

**`EnemyState extends State`**：`var enemy_ship: EnemyShip`

**`EnemyStateMachine extends StateMachine`**：`can_handle` 判 `is EnemyState`

**敌人状态**：`basic_enemy_state.gd`（减速冲向目标，边冲边定时开火）

### 阶段

**`Sandbox extends Node2D`** — 入口场景，持有阶段机与画面布局参数

- `var phase_machine: GameStateMachine`
- `var preview_cell: Vector2i` / `var is_preview_visible: bool`
- `world_to_cell(position)` / `get_play_bounds()` / `get_battle_view_bounds()`
- `set_all_cores_firing(is_firing)`
- `show_test_fire_switch()` / `hide_test_fire_switch()`：拼船阶段的试发射开关显隐
- `show_health_bar()` / `hide_health_bar()`：战斗阶段的玩家血量条显隐
- `apply_battle_camera()` / `apply_build_camera()`
- `change_phase_with_transition(key)`：黑屏淡入淡出后切阶段
- `@onready`：`player_ship` / `raft_manager` / `enemy_manager` / `camera` / `fade_rect` / `ui_sprite` / `candidate_bar` / `test_fire_button` / `health_bar` / `shield_bar` / `body_bar`
- `var wave_configs: Array[EnemyWaveConfig]`：从 `game/waves/` 扫出来的波次，按文件名末尾数字升序
- `var current_wave_index: int`：下一波下标，用完回绕到 0

**玩家血量条**：右侧 UI 区，护盾在上（浅蓝）、本体在下（黄色），宽度按各自比例从左侧缩，接 `hp_changed` 和 `shield_changed` 两个信号。

### 波次

**`EnemyWaveConfig extends Resource`** — 一波敌人的配置

- `enemy_configs: Array[EnemyConfig]`：这一波可用的敌人配置
- `behavior_script: Script` / `state_scripts: Array[Script]`：刷怪节奏由行为脚本决定

只描述「这一波由谁驱动、能用哪些敌人」。刷几只、间隔多少、从哪刷、什么时候算结束，全在行为状态内部用常量算。

**`WaveState extends State`**：`var manager: EnemyManager` / `var wave: EnemyWaveConfig`

**`WaveStateMachine extends StateMachine`**：`can_handle` 判 `is WaveState`，`_setup_state` 注入 `manager` 和 `wave`

**波次目录**：`game/waves/`，只认 `wave_数字.tres` 这种命名，其它文件一律忽略。启动时扫描并按数字升序排进 `Sandbox.wave_configs`。

**现有波次**：

| 文件 | 内容 |
|---|---|
| `wave_1` | 3 只 basic |
| `wave_2` | 5 只 basic |
| `wave_3` | 开场左右两只 big，2 秒后按 1 秒节奏刷 5 只 basic |
| `wave_4` | 10 只 basic + 左右各 4 只 small |
| `wave_5` | 0 秒左侧 big / 10 秒右侧 big；basic 每 1.5 秒一只共 10 只；small 在 5~10 秒窗口内每 0.8 秒一只、左右交替 |

**推进规则**：`BattleState._start_current_wave()` 取 `wave_configs[current_wave_index]` 后立刻把下标推到下一个，用完回绕到 0，所以波次会无限循环。

**`GameState extends State`**：`var sandbox: Sandbox`

**`GameStateMachine extends StateMachine`**：`can_handle` 判 `is GameState`

**阶段状态**

- `battle_state.gd`：开火、两段计时（`WAVE_START_DELAY_FRAMES` 准备期 / `WAVE_CLEAR_DELAY_FRAMES` 收尾期）
- `build_state.gd`：停火、船回原点、禁移动、放置 / 旋转 / 拆除（`PLACE_HALF_WIDTH` / `PLACE_HALF_HEIGHT` 限制范围）

### 工具

**`Direction extends RefCounted`** — 位掩码方向工具

- 常量 `UP=1` / `RIGHT=2` / `DOWN=4` / `LEFT=8` / `ALL=15` / `NONE=0` / `DIRECTIONS`
- `dir_rotate(dir, rot, reverse)` / `mask_rotate(mask, rot)` / `opposite(dir)` / `has(mask, dir)`
- `to_str(mask)` / `mask_to_dirs(mask)` / `dir_to_vec2(dir)` / `dir_to_angle(dir)`

**`PoolManager`（autoload，无 `class_name`）** — 通用对象池

- `get_instance(scene) -> Node`：池里有就复用，没有就新建；返回的节点不在树里
- `return_instance(node)`：摘出树并入池，靠节点 meta 记录来源场景
- `clear()`：清空所有池
- 池不认业务字段，重置由使用方负责（`BulletSprite.reset_for_reuse()`）

**`AudioManager`（autoload，无 `class_name`）** — 全局音效播放器

- 内部 8 个 `AudioStreamPlayer` 轮转
- `play_sfx(key: StringName)`：库里没有这个 key 就静默返回
- 启动时递归扫描 `res://_Project/Arts/sounds/`，**文件名去扩展名就是 key**（`destroy`、`lives`、`xjimix`…），重名时后者覆盖并报警
- 当前接入的事件：木筏放下 `wow`、木筏拆下 `oh_yeah`、核心发射 `xjimix2`、子弹命中 `xmanbox2`、进入战斗 `xomajirimanbox`、本波清空 `xwashaimanbox`、玩家死亡 `lives`、敌人死亡 `laugh`（-6 dB）
- 每个 key 一个独立 `AudioStreamPlayer`，`max_polyphony = 4`，不同音效之间不会互相抢占截断

## 路径引用清单

移动或重命名文件后照着这张表查漏。`.tscn` / `.tres` 里的 `ext_resource` 带 `uid="uid://..."` 的，改路径不改 uid 也能加载，但 uid 会在重导入时失效，**建议一起改**。

### 代码里的硬编码路径

| 位置 | 常量 | 路径 |
|---|---|---|
| `autoload/audio_manager.gd` | `SFX_ROOT` | `res://_Project/Arts/sounds` |
| `bullet/bullet_manager.gd` | `BULLET_SPRITE_SCENE` | `res://_Project/bullet/sprite/bullet_sprite.tscn` |
| `bullet/bullet_manager.gd` | `BULLET_SCENE` | `res://_Project/bullet/actual/bullet.tscn` |
| `bullet/actual/bullet.gd` | `DEFAULT_BULLET_TYPE_PATH` | `res://_Project/bullet/basic_buffs/basic_bullet_type.tres` |
| `bullet/actual/bullet.gd` | `DEFAULT_STATE_MACHINE_PATH` | `res://_Project/bullet/actual/bullet_state_machine.gd` |
| `bullet/actual/basic_bullet_state_machine.gd` | `STRAIGHT_STATE` | `res://_Project/bullet/actual/basic_bullet_state.gd` |
| `ship/enemy_ship/enemy_ship.gd` | `BULLET_SCENE` | `res://_Project/bullet/actual/bullet.tscn` |
| `raft/raft.gd` | `DEFAULT_CONFIG` | `res://_Project/raft/rafts/basic_raft/basic_raft_config.tres` |
| `raft/raft.gd` | `DEFAULT_TEXTURE` | `res://_Project/Arts/icon.svg` |
| `raft/raft.gd` | `DEFAULT_VISUAL_STATE_PATH` | `res://_Project/raft/visual_states/default_visual_state.gd` |
| `sandbox.gd` | `RAFT_CONFIG_DIR` | `res://_Project/raft/rafts` |
| `sandbox.gd` | `WAVE_CONFIG_DIR` | `res://_Project/game/waves` |
| `sandbox.gd` | `PREVIEW_RAFT_SCENE` | `res://_Project/raft/raft.tscn` |
| `raft/rafts/split_raft/split_state.gd` | 无（单状态，由 `split_raft_config.tres` 直接引用） | — |
| `game/waves/wave_1_state.gd` / `wave_2_state.gd` | `ENEMY_KEY` | 波次配置里 `EnemyConfig.key` 的值，默认 `basic` |
| `enemies/basic_enemy/basic_enemy_state.gd` | `BULLET_DATA` | 同级 `basic_enemy_bullet_data.tres` |

### 场景与资源引用

| 文件 | 引用对象 |
|---|---|
| `Scenes/main.tscn` | `sandbox.tscn` |
| `sandbox.tscn` | `sandbox.gd` / `player_ship.tscn` / `enemy_ship.tscn` / `enemy_manager.gd` / `enemy_config.tres` / `Arts/icon.svg` |
| `ship/player_ship/player_ship.tscn` | `player_ship.gd` / `bullet/bullet_manager.gd` / `raft/raft_manager.gd` / `raft/data/raft_placement.gd` / `raft/raft.tscn` / `raft/rafts/core_raft/core_config.tres` / `raft/rafts/split_raft/split_raft_config.tres` |
| `ship/enemy_ship/enemy_ship.tscn` | `enemy_ship.gd` / `enemy_config.tres` / `Arts/icon.svg` |
| `raft/raft.tscn` | `raft.gd` / `raft_arrow_overlay.gd` |
| `bullet/actual/bullet.tscn` | `actual/bullet.gd` / `Arts/icon.svg` |
| `bullet/sprite/bullet_sprite.tscn` | `sprite/bullet_sprite.gd` / `Arts/icon.svg` |
| `bullet/basic_buffs/basic_bullet_type.tres` | `data/bullet_type.gd` / `actual/basic_bullet_state_machine.gd` |
| `raft/rafts/*/*.tres` | `raft/other_classes/raft_config.gd` / `bullet/other_classes/bullet_buff.gd` / 各自的 `behavior_script` / `homing_type.tres`（追踪那块） |
| `ship/enemy_ship/enemy_config.tres` | `other_classes/enemy_config.gd` / `enemies/basic_enemy/basic_enemy_state.gd` |
| `ship/enemy_ship/enemies/basic_enemy/basic_enemy_bullet_data.tres` | `bullet/other_classes/bullet_data.gd` |
| `game/waves/wave_1.tres` / `wave_2.tres` | `game/other_classes/enemy_wave_config.gd` / `enemies/basic_enemy/basic_enemy_config.tres` / 各自的 `wave_N_state.gd` |

### 项目配置

| 位置 | 值 |
|---|---|
| `project.godot` → `run/main_scene` | `uid://bca5ghctvddee`（`Scenes/main.tscn`） |
| `project.godot` → `config/icon` | `res://_Project/Arts/icon.svg` |
| `project.godot` → `[autoload] PoolManager` | `*res://_Project/autoload/pool_manager.gd` |
| `project.godot` → `[autoload] AudioManager` | `*res://_Project/autoload/audio_manager.gd` |

## 约定

- **方向语义**：`dir` 是单个方向位，`rot` 是旋转量（用单个方向位表示），`mask` 是多个方向的位或。「子弹往右飞」等于「从右边格子的 LEFT 面进入」，所以入口面 = `Direction.opposite(移动方向)`
- **伤害计算归消费方**：`Damage` 只负责装三种伤害值（护盾 / 本体 / 能量），不知道它们会被怎么处理。扣血、护盾吸收、能量结算全部发生在 `ShipStats.take_damage()` 里；某个对象如果需要特殊算法（比如「本次受伤取护盾伤和本体伤的平均值」），覆写自己的 `take_damage` 即可。`Bullet` 只负责把 `Damage` 递过去，不参与任何结算。
- **阵营**：`Ship.faction` 和 `BulletData.faction` 相同时子弹不伤害。`NO_FACTION` 的船会被双方子弹都打。`Bullet._can_interact_with()` 是唯一的判定点
- **时序**：会累积的计时用整数帧跑在 `_physics_process`；一次性计时（攻击冷却）用浮点秒也行
- **命名**：文件 `snake_case.gd`、类 `PascalCase`、方法/变量 `snake_case`；bool 用 `is_` 前缀；时间/坐标/速度加 `_time` / `_position` / `_speed` 后缀
- **钩子**：`_` 开头的方法默认是给子类覆写的；实函数（`on_enter` / `physics_update` 这类）锁住必要逻辑，不要覆写
- **顺序**：GDScript 官方 Code order，变量 public → private，方法 覆写 → public → private
