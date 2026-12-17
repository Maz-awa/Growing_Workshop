# 美术贴图生成脚本（第 5 棒整理入库）

本目录是生成 `_Project/Arts/rafts/*.png` 与 `_Project/Arts/enemies/*.png` 的 PowerShell 脚本。
PNG 本身**已经全部入库**（`_Project/Arts/rafts/`、`_Project/Arts/enemies/`，连同 `.import`），
下一棒即使不跑脚本也可以直接编辑 PNG；脚本用于按「同风格重画 / 改尺寸 / 改配色」。

## 运行方式

- 环境：Windows + PowerShell 5.1（或 7），依赖 `System.Drawing`（Windows 自带）。
- 脚本内的输出目录是绝对路径 `D:\Godot_Relay-snowfox_creation\godot_relay\_Project\Arts\...`；
  若仓库换了位置，改脚本顶部 `$outDir` / `$RAFTS` / `$ENEMIES` / `$OUT` / `$dir` / `$TEX` 一行即可。
- `gen_new_modules_art.ps1`、`gen_rapid_fire_art.ps1`、`gen_repair_field_art.ps1`、
  `gen_superweapons_art.ps1` 通过 `$PSScriptRoot\rw_helpers.ps1` 加载公共绘图辅助函数；
  直接 `powershell -File .\_Project\Arts\generators\gen_xxx.ps1` 即可（不需要 `%TEMP%`）。
- 重生成 PNG 后需要在 Godot 里重新导入（关闭编辑器后 `godot --headless --path <repo> --import`，
  或开编辑器自动导入），否则 `.ctex` 还是旧图。

## 脚本 → 产物（均在 `_Project/Arts/` 下）

| 脚本 | 产物 |
|---|---|
| `gen_rafts_art.ps1` | 核心/非武器模块 Body 与 glow：`convert_*`、`splitter_*`、`split_*`、`gather_*`、`wide_*`、`simple_boost_*`、`small_shield_*`、`energy_shield_*`、`small_thruster_*`、`large_thruster_*`、`armor_pierce_raft.png` / `armor_pierce_raft_glow.png`（还包含 `simple_boost`/`wide` 2×1、`large_thruster` 2×2 的 1024² 视图与喷焰相关细节） |
| `gen_turret_art.ps1` | `rafts/armor_pierce_turret.png`（电磁炮炮塔；其它武器炮塔在 `gen_weapon_art.ps1`） |
| `gen_weapon_art.ps1` | 武器 Body/glow 与炮塔：`basic_*`、`cannon_*`、`ricochet_*`、`shotgun_raft*`、`homing_raft*`、`basic_turret`、`cannon_turret`、`ricochet_turret` |
| `gen_enemy_art.ps1` | 旧版敌人贴图（已被 `gen_enemy_art2.ps1` 覆盖，留作参考） |
| `gen_enemy_art2.ps1` | 10 张敌人贴图：`enemies/basic_enemy.png`、`small_enemy.png`、`big_enemy.png`、`kiter_enemy.png`、`dash_enemy.png`、`rusher_enemy.png`、`splitter_enemy.png`、`shard_enemy.png`、`healer_enemy.png`、`tutorial_enemy.png` |
| `gen_energy_wall_art.ps1` | `rafts/energy_wall_raft.png`、`energy_wall_raft_glow.png`（定向护盾） |
| `gen_laser_shield_art.ps1` | `rafts/laser_raft.png`、`laser_raft_glow.png`、`laser_turret.png`；`enemies/shield_enemy.png`（激光炮 + 盾卫） |
| `gen_superweapons_art.ps1` | `rafts/pentagon_laser_raft*.png`、`killshot_raft*.png`、`barrage_raft*.png`、`nuke_raft*.png`、`killshot_turret.png`、`barrage_turret.png`、`nuke_turret.png` |
| `gen_repair_field_art.ps1` | `rafts/repair_field_raft.png`、`repair_field_raft_glow.png`（再生力场） |
| `gen_rapid_fire_art.ps1` | `rafts/rapid_fire_raft.png`、`rapid_fire_raft_glow.png`、`rapid_fire_turret.png`（速射炮） |
| `gen_new_modules_art.ps1` | `rafts/drone_base_raft*.png`、`curse_field_raft*.png`、`close_in_raft*.png`、`close_in_turret.png`（无人机基站 / 禁咒立场 / 近防炮） |
| `gen_sound_effects.py`（Python 3） | `sounds/sfx/*.wav` 36 个合成音效（安装/拆除、14 种武器发射音、命中/爆炸分档、护盾/禁咒/治疗/无人机/蓄能、敌人开火/死亡/BOSS） |
| `rw_helpers.ps1` | 公共辅助函数（Col/Pt/P/Begin-Tex/Save-Tex/RRPath/FillRP/StrokeRP/FillCircle/StrokeCircle/FillPts/StrokePts/Lin/LinPP/Rad/SoftBlob/PenS/Solid/Draw-Text/Draw-Plate 等） |

## 没有对应脚本的历史贴图（PNG 已入库，可直接改图）

以下 PNG 在早期用临时脚本画完后脚本已清理，`generators/` 里没有复刻：

- `rafts/core_raft.png` / `core_raft_glow.png`（第 5 棒最早的核心光球贴图）
- `rafts/homing_turret_0.png` … `homing_turret_4.png`（导弹 5 帧发射架）
- `rafts/shotgun_turret.png`（霰弹扇形炮塔）

它们都是 512² PNG，和本目录其它产物同一画风；要改可以照 `gen_weapon_art.ps1` /
`rw_helpers.ps1` 的写法重画，或直接用图像工具改 PNG。

## 画风约定（改图/新画时照做）

- 模块贴图尺寸：1×1 用 512²，2×1/2×2 用 1024²（`large_thruster_raft.png` 等）；透明背景，
  外圈留圆角描边（`Draw-Plate`）。
- 模块 prefab 通常有两个 Sprite：`Body`（z=-1，整张图）与 `Center`（z=10，光球/核心 `*_glow.png`）。
  白色端口三角由 `raft.gd._draw_port_triangle()` 画在 Body 上，不需要画进 PNG。
- 炮塔贴图：本地 **+X 是炮口**，512²，中心 (256,256)；`RaftConfig.turret_muzzle_ratio`
  决定炮口世界位置；导弹用 `turret_frames`（5 帧，下标=剩弹数）。
- 新模块照现有 prefab 改：`_Project/raft/prefabs/<name>.tscn` 里 `ext_resource` 指向新 PNG 的 `uid`，
  填 `_Project/raft/rafts/<name>/<name>_raft_config.tres`（名称/分类/描述/价格/端口/行为脚本）。
- 非贴图类「美术」是代码绘制（不是 PNG）：`_Project/game/starfield_background.gd`（星盘视差背景）、
  `_Project/bullet/actual/bullet_visual.gd`（弹体/尾迹/激波/导弹虚线）、`shockwave.gd`（核弹冲击波）、
  `explosion_ring.gd`、`laser_beam.gd`、`curse_field.gd`、`rotating_laser_array.gd`、
  `energy_wall_panel.gd` / `enemy_shield_panel.gd`（护盾弧）、`module_tooltip.gd`（悬停提示 UI）。
  改这些是改代码常量/`_draw()`，不涉及 PNG 导入。
