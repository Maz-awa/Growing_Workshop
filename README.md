# Godot_Relay

Godot 4.7 GDScript 项目，无 C# 源码。`.csproj` / `.sln` 和 C# 工具链保留，下一棒可以直接写 C#。

## 怎么跑

用 Godot 4.7 打开项目，运行 `res://_Project/Scenes/main.tscn`。该场景只实例化 `sandbox.tscn`。

操作键都在 `project.godot` 的 `[input]` 段里，别在代码里注册 `InputMap`。

## 目录

```
_Project/
  Scenes/main.tscn          只实例化 sandbox
  sandbox.tscn / .gd        入口场景，阶段机宿主 + 画面布局参数
  autoload/                 全局脚本：对象池、音效
  basic_classes/            Entity / State / StateMachine / Direction / Damage
  bullet/
    actual/                 船外真实子弹（Bullet / BulletState / BulletStateMachine / 默认直线状态机）
    sprite/                 船内子弹（BulletSprite / MoveState）
    other_classes/          数据类（BulletData / BulletBuff / BulletType / BulletCenterResult）
    basic_buffs/            默认子弹类型
    common_buffs/           通用 buff 预留
    bullet_manager.gd       船内子弹调度器
  raft/
    other_classes/          RaftConfig / RaftPlacement / RaftState / RaftStateMachine
    visual_states/          表现状态基类 + 默认实现
    rafts/                  自定义木筏，每个一个目录
    raft.gd / raft.tscn / raft_manager.gd / raft_arrow_overlay.gd
  ship/
    ship.gd / ship_stats.gd
    player_ship/
    enemy_ship/
      other_classes/        EnemyConfig / EnemyStats / EnemyState / EnemyStateMachine
      enemies/              自定义敌人，每个一个目录
      enemy_manager.gd / enemy_ship.gd / enemy_ship.tscn
  game/
    game_state.gd / game_state_machine.gd
    game_states/            battle_state / build_state
    other_classes/          EnemyWaveConfig / WaveState / WaveStateMachine
    waves/                  波次配置，只认 wave_数字.tres
  Arts/
    icon.svg                全场通用占位贴图
    sounds/                 音效与人声切片
```

## 状态体系

三层，所有「可配置行为」都走这套：

```
State            实函数管 is_alive 门禁，生命周期拆成 _on_enter / _on_exit / _update / _physics_update 四个钩子
  └ StateMachine  注册表 + 按 key 切换；本身也是 State，可以嵌套
      └ 具体状态机  RaftStateMachine / EnemyStateMachine / BulletStateMachine / WaveStateMachine / GameStateMachine
```

约定：

- 状态文件**不写 `class_name`**，靠 `_init` 里 `state_name = &"xxx"` 当注册键
- 状态实例复用，`_on_enter` 必须重置所有可变字段
- 状态之间只通过 `change_state_to(&"key")` 切换，不直接持引用
- 实函数不要覆写，只覆写 `_` 开头的钩子

配置类统一用两个字段描述行为：

```gdscript
@export var behavior_script: Script            # State 子类，状态机或单个状态
@export var state_scripts: Array[Script] = []  # 状态机要注册的子状态，空则用状态机内部的 default
```

单状态可以直接把 `behavior_script` 指向那个状态，不需要写状态机脚本。

## 加一块新木筏

1. 在 `raft/rafts/` 下建目录，比如 `my_raft/`
2. 写状态（`extends RaftState`），`_init` 里声明 `state_name`
3. 写 `<名字>_raft_config.tres`（`RaftConfig`），填端口和 `behavior_script`
4. 多状态时补一个状态机脚本，`_init` 里设 `initial_state_key` + `default_state_scripts`

配置里的 `in_ports_mask` / `out_ports_mask` / `default_out_dir` 全是**本地方向**，`raft_rot` 会在 `Raft.on_bullet_reached_center` 里换算。

`raft/rafts/` 下的配置会被 `Sandbox._load_raft_configs()` 递归扫进随机池，`is_core == true` 的排除。

## 加一种新敌人

1. 在 `ship/enemy_ship/enemies/` 下建目录
2. 写状态（`extends EnemyState`），`_init` 里声明 `state_name`
3. 写 `<名字>_config.tres`（`EnemyConfig`），填 `key` / 血量 / `behavior_script`

`EnemyShip` 只提供 `get_target_position()` / `get_aim_position()` / `get_stats()` / `fire_at()` 和 `extra_data` 字典。移动速度、攻击间隔这类数值全写在状态里，配置类不存。

需要外部参数时，往 `enemy.extra_data[&"你的key"]` 塞，状态自己读。`EnemyShip` 不为任何子类预留具体字段。

## 加一个新波次

1. 在 `game/waves/` 下建 `wave_数字.tres`（`EnemyWaveConfig`），往里放 `enemy_configs` 列表和 `behavior_script`
2. 写波次状态（`extends WaveState`），刷怪的数量/间隔/位置全写在这里

`Sandbox._load_wave_configs()` 只认 `wave_` + 纯数字的文件名，按数字升序排进 `wave_configs`。`BattleState` 开波时取 `wave_configs[current_wave_index]` 并推进下标，用完回绕。

## 关键系统

### 船内子弹（BulletManager）

`BulletManager._physics_process` 每帧固定五段，顺序不能改：

```
1. 停留中的子弹递减计时
2. 运动中的子弹推进半格，到边界或中心时结算
3. 播放死亡表现的子弹递减帧数，播完回池
4. 生成上一帧攒下的舱内子弹
5. 发射上一帧攒下的真实子弹
```

`BulletSprite` 只是数据和贴图，不参与任何判断。所有路由决策在 manager 和 `Raft` 里。

子弹有**寿命**概念：`BulletSprite.life_left`，每离开一格减 1，在木筏中心处理完之后判生死。木筏状态可以改这个值给子弹续命。

分裂类木筏不要自己 `new` 子弹，调 `raft.request_spawn(...)`，请求会挂到当前子弹的 `pending_spawns` 上，交接时统一进队列。

### 船外子弹（Bullet）

`Bullet._physics_process` 先判 `despawn_bounds` 出界销毁，再跑 `behavior.physics_update(delta)`。没有 `behavior` 时走内置 `move_straight`。

命中判定用 `PhysicsDirectSpaceState2D.cast_motion()` 求安全位置、再在接触位置 `intersect_shape()` 查碰撞体，不用 `area_entered` 信号。不满足 `_can_interact_with` 的目标会加进 `exclude_rids` 重扫。

`BulletType` 是唯一能改变子弹行为的 buff，字段：`behavior_script` / `state_scripts` / `modulate` / `scale` / `speed_ratio` / `is_destroy_on_hit`。后四个由 `Bullet._on_ready` 应用。

### 伤害

```
Damage (RefCounted)        shield / body / energy，只装数值
BulletBuff (Resource)      三种类型各自的 flat 和 mult
BulletType (Resource)      继承 BulletBuff，多行为配置字段
BulletData (Resource)      base_* + bullet_type + damage_buffs
ShipStats (RefCounted)     消费方，扣血结算唯一入口
```

`BulletData.get_damage()` 顺序：基础值 → 全部加算（含 `bullet_type`）→ 全部乘算（每个 buff 独立乘区）。

`ShipStats.take_damage()` 返回实际造成的伤害总量：`shield` 伤害扣护盾，`body` 伤害在护盾存在时按 `shield` 未吸收比例穿透到本体。护盾和本体是所有 `Ship` 都有的属性，默认 0。

### 对象池（PoolManager）

autoload，全局 `PoolManager.get_instance(scene)` / `return_instance(node)`。

只认「场景 → 实例」，用节点 meta `pool_scene` 记来源。池子不管业务字段，回池前必须由使用方调 `reset_for_reuse()` 把字段清干净。

目前只有 `BulletSprite` 走池。

### 音效（AudioManager）

autoload。`_ready` 时递归扫 `Arts/sounds/`，**文件名去扩展名就是 key**，重名会告警并覆盖。

每个 key 一个独立 `AudioStreamPlayer`，`max_polyphony = 4`，不同 key 之间不会互相打断。`play_sfx(key, volume_db = 0.0)`，key 不存在时静默返回。

### 阶段机

`Sandbox` 持有 `GameStateMachine`，`_create_phase_machine()` 里显式配 `state_scripts`。

`change_phase_with_transition(key)` 做黑屏淡入 → 切状态 → 淡出，内部有 `_is_transitioning` 防重入。

## 约定

- 时序逻辑一律用 `_physics_process` 和整数帧计数，不用 `_process` 和浮点累加
- bool 用 `is_` 前缀，时间和坐标带 `_time` / `_position` 后缀
- 需要子类扩展的地方给 `_` 开头的钩子，实函数锁住流程
- 路径写死在 `const` 里，`.tscn` / `.tres` 的引用带 uid，改路径时两者一起改
