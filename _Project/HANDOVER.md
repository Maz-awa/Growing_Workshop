# 交接文档

> 给下一个 AI 会话读的。项目计划看 `_Project/TODO.md`，用户习惯看 `~/.dsh/USER_PROFILE.md`。

## 项目

- Godot 4 + GDScript，游戏接龙第二棒，用 GDScript 重写前一棒的 C#。
- 玩法：拼木筏打怪。核心发射子弹 → 子弹在木筏间逐格路由（导流 / 复制 / 吸收）→ 飞出船体打敌人。
- 原型在 `_Project/Prototype/`，正式项目迁移（`0.6.10`）尚未开始。

## 当前进度

`0.8.5`（Ship 基类、状态机、敌人反击）进行中。

**已完成**

- `basic_classes/entity.gd`：`Entity extends Area2D`，`entity_entered` 信号 + `get_aim_position()`
- `basic_classes/state.gd`：`State extends RefCounted`。实函数 `on_enter` / `on_exit` / `update` / `physics_update` 管 `is_alive` 与门禁；子类只覆写 `_on_enter` / `_on_exit` / `_update` / `_physics_update`
- `basic_classes/state_machine.gd`：`StateMachine extends State`，注册表 + `change_state_by_key` + `restart_state` + `can_handle` + `allowed_state_script`
- `ship/ship.gd`、`ship/ship_stats.gd`、`ship/player_ship/`、`ship/enemy_ship/enemy_state.gd`、`ship/enemy_ship/enemy_state_machine.gd`

**未完成（`0.8.5` 剩余）**

1. `straight_chase_state.gd`：补 `state_name`、删掉未赋值的 `const NEXT_STATE`、切换改 `change_state_to(&"attack")`
2. `attack_state.gd`：补完整实现（`_on_enter` 重置冷却、`_physics_update` 判目标/距离/冷却、扣血、超距切回）
3. `state_machine.gd`：加"遍历同级 `states/` 目录自动注册"
4. `enemy_ship.gd`：删 `behavior`，加 `state_machine` + `attack_interval_frames` + `_create_state_machine()`
5. 删 `behavior/` 目录

## 状态机方案（已和用户确认）

- `State` 加 `state_name: StringName` 作为注册键
- `StateMachine` 默认在与自己同级的 `states/` 目录里遍历脚本，`can_handle` 通过的自动注册
- 子类可在 `_init` 里改默认路径
- 状态文件**不写 `class_name`**，靠 `preload` + `state_name`
- 导出后脚本扩展名可能是 `.gd` 或 `.gdc`，两种都要认
- `state_name` 重名要 `push_warning`
- 状态实例复用，`_on_enter` 必须重置内部字段

## 后续路线

```
0.8.5 → 敌人攻击 + 血量联动
0.8.6 → 拼船阶段
0.8.7 → EnemyManager + 对象池
0.8.8 → 木筏数据驱动（删 SplitRaft / DamageBuffRaft）
0.6.10 → 骨架移植，开始迁正式项目
```

## 数据驱动敌人的预备

`EnemyConfig`（Resource）里放 `state_machine_script: Script`，`EnemyShip._create_state_machine()` 从 config 读，`StraightChaseEnemyShip` 这类子类将来可删。所以现在写子类时保持 `_create_state_machine()` 只做一件事。

## 仓库与提交

- 分支 `relay2-gdscript`，基线 tag `relay2-csharp-baseline`（对应 `21fa5d3`）。
- 远程 `http://61.147.247.66:28515/Maz/Godot_Relay.git`。
- 提交脚本：`push.ps1`（PowerShell 5.1 + UTF-8 BOM），入口用 `push.cmd`。**不要用 `pwsh`**，用户机器上没有。
- 调用方式：`& 'D:\GodotProductions\Godot_Relay\push.ps1' '提交信息'`。脚本自己 `git add -A`，无信息时用 `wip: <timestamp>` 兜底。
- 提交信息前缀：`feat:` / `fix:` / `refactor:` / `docs:` / `chore:` / `test:`。
- **推送经常认证失败**（`remote: Failed to authenticate user`）。失败时不要盲目重试，告诉用户跑一次 `git push` 或重新登录；本地提交会保留，等用户处理后一次推上去。
- 文档改动也要提交。commit 后如果推送失败，明确告诉用户"本地已提交，待推送"。
- 改目录结构前让用户关掉 Godot 编辑器，否则 `.tres` / `.tscn` 会被旧 uid 缓存回写。

## 坑

- `CELL_SIZE` 统一在 `raft/raft.gd`，`bullet/bullet_manager.gd` 直接引用 `Raft.CELL_SIZE`
- `Bullet` 用 `area_entered`（`Entity` 转发成 `entity_entered`），不要用 `body_entered`
- 改目录前让用户关 Godot 编辑器，否则 `.tres` / `.tscn` 会被缓存回写旧路径
- 时序统一整数帧，不用浮点秒
- 命名：`_time` / `_position` / `_speed` 等后缀；bool 用 `is_` 前缀；循环变量用单数名词
- 改代码前先读最新文件，用户会自己改
