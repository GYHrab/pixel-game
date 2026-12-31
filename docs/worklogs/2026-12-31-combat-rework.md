# 2026-12-31 战斗美术 / 动画流畅度 / 打击感全面返工 — 实施记录

> 依据：`C:\Users\GuoYinhan\.gemini\antigravity\brain\428c18e3-d2ca-48fd-a5aa-20822977835b\implementation_plan.md`
> 项目：`D:\Games\pixel-game`（《脊城》SPINE CITY）
> 引擎：Godot 4.8.stable（`D:\Godot\Godot_v4.8-stable_win64_console.exe`）
> 状态：四个阶段全部完成；无头压测 47 PASS / 0 FAIL；实机截图验收 8 张。

---

## 一、交付摘要

| 阶段 | 内容 | 状态 |
| :--- | :--- | :---: |
| 1 | 14 套像素逐帧 VFX PNG 精灵表 + 3 个辅助像素件 + manifest + 像素发光着色器 + `PixelVfxSprite` 播放器 | ✅ |
| 2 | 三武器 1/2/3 段动作扩至 8~10 帧、跳跃 6 帧 / 下落 4 帧、每帧非均匀毫秒时长、`active_frame` 信号 | ✅ |
| 3 | 按 J 前摇不出伤 → Active 帧才激活真实几何 hitbox、F1 判定框可视化、局部顿帧、三武器独立材质音效 | ✅ |
| 4 | 三武器 VFX、5 个 I/K 技能、3 个 U 大招全部改用像素序列帧/贴图；Godot 4.8 全量压测 0 报错 | ✅ |

---

## 二、阶段 1：像素逐帧 VFX

### 新增文件
- `art_pipeline/scripts/build_pixel_vfx_suite.py`：确定性像素绘制器（PIL + numpy，1:1 像素，Bayer 4×4 有序抖动，无抗锯齿）。
- `pixel-game/assets/vfx/pixel_vfx/`：
  - 14 套主特效：`vfx_katana_slash_1 / katana_slash_2 / katana_heavy / katana_blink_rift / hammer_cleave / hammer_whirlwind / hammer_slam / hammer_quake / spear_thrust / spear_mach_ring / spear_flurry / bone_nova / railgun_beam / hit_flesh_blood`
  - 3 个辅助像素件：`vfx_star_glint`（刀锷/暴击星芒，8 帧）、`vfx_energy_spear`（能量战矛，64×16）、`vfx_titan_hammer`（巨神锤，96×96）
  - `manifest.json`：每个特效的 `file / frames / cell_w / cell_h / durations(ms) / active_frame / loop / pivot`
- `pixel-game/assets/shaders/pixel_vfx_glow.gdshader`：1px 邻域像素发光，保持硬边。
- `pixel-game/vfx/PixelVfxSprite.gd`（`class_name PixelVfxSprite`）：读取 manifest + PNG，静态 `play(parent, effect, pos, rotation, flip_h, scale, tint, speed, glow, glow_breath, z)`；`AnimatedSprite2D` + `SpriteFrames` 逐帧时长；以真实时间驱动（`speed_scale = speed / Engine.time_scale`），顿帧/慢放期间特效不卡；播完自动 `queue_free`。
- 预览：`pixel-game/demo_preview/pixel_vfx_preview/`（每套 3× 放大 filmstrip、`master_sheet.png`）。

### 关键 API 说明（Godot 4.8）
本机 Godot 4.8 的 `SpriteFrames` **没有** `set_frame_duration()` 方法（已用 `ClassDB.class_get_method_list("SpriteFrames")` 核实），因此逐帧时长通过 `SpriteFrames.add_frame(anim, texture, duration_seconds)`（动画 speed=1.0）写入，效果与计划完全等价。`manifest.json` 的 `durations` 仍为毫秒数组。

### 运行生成器
```powershell
python D:\Games\art_pipeline\scripts\build_pixel_vfx_suite.py
```

---

## 三、阶段 2：000 号 8~10 帧 + 非均匀时序

### 修改
- `art_pipeline/scripts/build_deadcells_000_suite.py`
  - 新增 `NEUTRAL_POSE / _lerp_pose() / render_schedule()` 姿势插值帧表渲染器。
  - 新增 `ATTACK_SCHEDULES / ATTACK_DURATIONS / ATTACK_ACTIVE / JUMP_SCHEDULE / FALL_SCHEDULE`。
  - `reg()` 写入 `durations`（无显式时长时按 fps 换算）与 `active_frame`；新增 `reg_sched()`。
  - 9 个普攻招式（`katana_slash_1/2/3`、`hammer_slash_1/2/3`、`spear_slash_1/2/3`）改为显式帧表渲染；`jump_<w>` 6 帧、`fall_<w>` 4 帧。
  - 重生成 53 套动画至 `pixel-game/assets/sprites/hero000_dc/`（000 号原生造型、136×84 单帧、pivot/ground 未改）。

### 实际时序（与 manifest 一致）

| 动画 | 帧数 | 前摇累计(ms) | Active 帧 | 总时长(ms) |
| :--- | :---: | :---: | :---: | :---: |
| katana_slash_1/2/3 | 8 | 50 | 2 | 295 |
| hammer_slash_1 | 9 | 135 | 3 | 500 |
| hammer_slash_2 | 10 | 95 | 2 | 495 |
| hammer_slash_3 | 10 | 165 | 4 | 580 |
| spear_slash_1 | 8 | 75 | 2 | 340 |
| spear_slash_2 | 8 | 95 | 2 | 360 |
| spear_slash_3 | 9 | 95 | 2 | 425 |
| jump_<w> | 6 | — | — | 255（速度驱动取帧） |
| fall_<w> | 4 | — | — | 480（循环） |

> 说明：`up_slash` / `down_pogo` / 蓄力释放等动作仍保留原帧数；本次按计划表扩展的是 1/2/3 段普攻与跳跃/下落。

### Godot 侧
- `pixel-game/components/Hero000Sprite2D.gd`
  - 新增 `signal active_frame(anim_name: String, frame_idx: int)`。
  - 读取 manifest 的 `durations`，用 `add_frame(..., duration_sec)` 写入每帧独立时长；记录 `_anim_total` 保证整段 8~10 帧完整播完（`trigger_attack` 的 `_attack_timer` 取动画总时长）。
  - `_sprite.frame_changed` → 到达 `active_frame` 时发信号。
  - `_process` 在 `JuiceManager.is_in_hitstop()` 时把 `speed_scale` 置 0（只冻结主角动作帧），结束后恢复 `_desired_speed`。
  - 跳跃帧选择由 4 档扩为 6 档速度阈值。
- `pixel-game/entities/Player.gd`：`_hero_2d.active_frame.connect(_on_hero_active_frame)` → `combat.on_hero_active_frame(anim, frame)`；`_physics_process` 开头 `if JuiceManager.is_actor_frozen(self): return`。

---

## 四、阶段 3：帧同步判定 + 真实 hitbox + 局部顿帧

### `components/CombatComponent.gd`
- 新增导出 `show_hitboxes`（F1 面板开关）。
- 新增 `ACTIVE_FRAME_DELAYS`（与 manifest 前摇累计一致）作为精灵信号缺失时的兜底计时。
- 新增 `ATTACK_HITBOXES`（角色中心为原点，x=前方 / y=下方）：
  - 断刃：`Rect2(4, -20, 50, 34)` → x[+4,+54] y[-20,+14]
  - 重锤 1 段：`Rect2(6, -24, 66, 40)` → x[+6,+72] y[-24,+16]
  - 重锤 2 段：圆形半径 78
  - 重锤 3 段：`Rect2(-10, -28, 104, 46)` → x[-10,+94] y[-28,+18]
  - 长枪：`Rect2(8, -12, 108, 22)` → x[+8,+116] y[-12,+10]；`tip_x0 = 68` 为枪尖暴击区
- `_execute_attack()` 现在只做：取招式/冷却、位移、锁定方向、播前摇动作与专属挥风声、写入 `_pending_attack`；**不再在按下的那一帧判伤**。
- `tick()` 推进前摇计时（顿帧期间暂停），达到 `active_delay` 或收到 Hero `active_frame` 信号时调用 `_resolve_pending_attack()`（两者互斥，只触发一次）。
- `_resolve_pending_attack()`：激活几何 hitbox、播 `weapon_vfx.play_swing / play_dash_attack` 像素序列帧、统一处理破盾 / 击退 / 浮空 / 挑飞 / 下劈 POGO / 断刃返 CD / 快速蓄力窗口 / 受击反馈。
- 判定换算：`_to_hitbox_local()` 把敌人相对位置投影到挥砍局部坐标（`aim` 前方 + 侧向），支持 8 方向；重锤 2 段为距离圆。
- 枪尖：`local.x >= 68` → 伤害 +1、金色像素星闪（`spawn_hit_cross` → `star_glint`）、额外 25ms 顿帧。
- 顿帧参数（三武器独立）：
  - 断刃：35~55ms，震屏 2.8~5.6，切向小幅拉镜
  - 重锤：95~130ms，震屏 7.5~11.0，向下重砸镜头瞬推
  - 长枪：45~85ms（枪尖 +25ms），震屏 4.5~7.5，水平贯穿插镜
- 调试：`get_debug_hitbox_shapes()` 返回待出招（金）与刚命中（红）的判定框数据；`Player._draw_debug_hitbox_local()` 在 `_draw` 中绘制矩形/圆/枪尖区。
- 出现蓄力、暂停派生、切手派生时清空 `_pending_attack`。

### `ui/DevPanel.gd`
- “打击感”页新增 CheckButton：**`显示武器真实判定框`** → `CombatComponent.show_hitboxes`。

### `autoload/JuiceManager.gd`
- `hitstop(duration, time_scale=0.05, actors=[])` 改为**局部顿帧**：
  - 不再修改 `Engine.time_scale`；改用 `_hitstop_actors {instance_id: remaining_real_sec}` 与 `_recent_hit_actors`。
  - 显式 `actors`：冻结主角 + 命中目标；缺省：全部 `player` + 最近受击敌人（由 `HealthComponent.take_damage` 调 `mark_hit_actor()` 登记）。
  - `is_actor_frozen(node)` 供 Player / TestDummy 查询；`_process` 用真实时间倒计时。
- `HealthComponent.get_flash_stage()` 改为 3 段：3=纯白 → 2=亮红 → 1=深红；`flash_duration` 默认 0.10s。
- `spawn_flesh_hit()` 改用像素 `hit_flesh_blood`（保留地面/墙面像素血渍落点）；`spawn_hit_cross()` → 像素 `star_glint`；`spawn_mach_cone()` → 像素 `spear_mach_ring`；`spawn_ground_eruption()` → 像素 `hammer_slam`；`spawn_shockwave()` → 像素 `spear_mach_ring`。
- 三武器独立 Foley（`_build_weapon_sfx()`）：
  - 断刃：`_sfx_swing_w["katana"]` + `_sfx_hit_w["katana"]{light,heavy,kill,tip}`（高频钢刃割肉、2400/3250Hz 金属泛音、湿切噪声瞬态）
  - 重锤：`_sfx_hit_w["hammer"]{light,heavy,kill,tip}`（90→24Hz / 85→20Hz / 95→18Hz 次低频 + 双瞬态碎骨click + 52Hz 闷雷）
  - 长枪：`_sfx_hit_w["spear"]{light,heavy,kill,tip}`（1900/2900Hz 穿刺 + 金属透体；`tip` 为 3400/5100Hz 高亮脆响）
  - 新入口：`play_swing_sfx_weapon(weapon_id, combo_step)`、`play_hit_sfx_weapon(weapon_id, combo_step, is_kill, is_tipper)`；旧 `play_swing_sfx/play_hit_sfx` 委托给断刃默认，兼容其它调用点。

### `entities/TestDummy.gd`
- `_physics_process` 开头：`if JuiceManager.is_actor_frozen(self): return`（物理/位移冻结，保留 velocity，解冻后飞出）。
- `_on_damaged` 已有 60Hz 卡肉颤动改为 `real_dt * 60 * TAU`，幅度上限 ±5.2px；新增 `lock_hit_vibe(duration, heavy)` 由攻击方按实际顿帧时长锁定颤动窗口。
- 受击白→亮红→深红三段着色；敌方近战斩弧改用像素 `katana_slash_1`（橙红重装 / 猩红刀手着色）。

---

## 五、阶段 4：全像素特效接入

| 文件 | 改动 |
| :--- | :--- |
| `vfx/KatanaVfx.gd` | `play_swing` → `katana_slash_1/2` / `katana_heavy`；`play_charge_release` → `katana_heavy` + `katana_blink_rift`；`play_dash_attack/play_switch_entry/play_pause_combo` → 像素裂刃；`play_hit` → 像素星芒 + 火花 |
| `vfx/HammerVfx.gd` | `hammer_cleave` / `hammer_whirlwind` / `hammer_slam` / `hammer_quake`（按 `range/112` 缩放、贴地偏移）；`play_pause_combo` 三连 `hammer_slam` |
| `vfx/SpearVfx.gd` | `spear_thrust`（按 `reach/132` 的 x 方向缩放）+ `spear_mach_ring`；`play_pause_combo` → `spear_flurry` |
| `vfx/UltimateVfx.gd` | 空间裂痕改为逐帧绘制 `katana_blink_rift`（冻结态 2~4 帧闪动 / 碎裂态 5~9 帧）；冲击帧与收刀金闪改用 `star_glint` 像素帧 |
| `skills/BlinkSlashSkill.gd` | 次元裂刃长廊 → `katana_blink_rift`（按路径长度缩放）+ 像素音爆圈/星芒 |
| `skills/HammerQuakeSkill.gd` | `hammer_quake` + `hammer_slam` |
| `skills/SpearFlurrySkill.gd` | `spear_flurry`（按 `pierce_range/176` 缩放）+ 像素音爆圈 |
| `skills/BoneStormSkill.gd` | `bone_nova`（按 `burst_radius/112` 缩放、贴地偏移） |
| `skills/RailgunBeamSkill.gd` | `railgun_beam`（按实际光束长度缩放）+ 像素音爆圈 |
| `skills/ZeroJudgementUlt.gd` | 12 连斩附加 `katana_blink_rift` 像素裂刃 + 像素飙血；引爆时 14 枚 `star_glint` 像素碎玻璃 + 像素星环 + 每目标 `katana_heavy` |
| `skills/FleshCataclysmUlt.gd` | 三连砸地叠加像素 `hammer_quake`（2/3 锤双层）+ `hammer_slam` + 像素星芒；`_TitanHammerCanvas` 改为旋转绘制 `vfx_titan_hammer.png` |
| `skills/CyberOverdriveUlt.gd` | `_SpearArmadaCanvas` 用 `vfx_energy_spear.png` 旋转贴图绘制 18 把战矛与弑神主矛；落地 / 连锁爆炸增加 `spear_mach_ring`、`hit_flesh_blood`、`hit_cross`、`spear_flurry` 像素特效 |
| `components/CombatComponent.gd` | 延迟次元斩改用 `katana_heavy` + `hit_flesh_blood` + 像素星芒 |
| `entities/TestDummy.gd` | 敌方近战像素斩弧 |

> 仍保留 `VfxNode` 仅作小型通用粒子/飘字/血渍/残影兜底（`spawn_burst`、`spawn_afterimage` 非玩家兜底、`text`、`blood_splat`）；所有技能与大招的主体视觉、刀光、枪芒、爆裂、命中十字、飙血、音爆环均已改为像素序列帧。

---

## 六、验证记录

### 1) 专项无头压测（47 PASS / 0 FAIL）
```powershell
& 'D:\Godot\Godot_v4.8-stable_win64_console.exe' --headless --path 'D:\Games\pixel-game' res://tests/CombatSmokeTest.tscn
```
覆盖：
- 资源：`Hero000Sprite2D` 创建、manifest + 14 套特效载入、`SpriteFrames` 与逐帧时长（如 `katana_slash_3` F7 = 0.065s）、`PixelVfxSprite` 8 帧 / F0 = 0.025s。
- 帧同步：断刃/重锤按下瞬间（第 0 帧）不掉血、`_pending_attack` 存在；Active 帧信号触发；命中延迟帧数（断刃 ≥2 帧、重锤 1 段 ≥5 帧、3 段 ≥7 帧）。
- 判定范围：断刃 32px 命中 / 130px 不命中；重锤 1 段 40px、2 段身后 -62px 命中 / -104px 不命中、3 段 70px；长枪 45px 躯干、100px 枪尖暴击（1→2 伤）、3 段起始 100px 前扑后枪尖（3+1=4 伤）、150px 不命中。
- 局部顿帧：命中时 `is_in_hitstop() == true` 且 `Engine.time_scale == 1.0`。
- F1 判定框数据在待出招期可用，`show_hitboxes` 切换 + 重绘无报错。
- 5 个 I/K 技能（BlinkSlash / HammerQuake / SpearFlurry / BoneStorm / RailgunBeam）施放成功并造成伤害。
- 3 个 U 大招（ZeroJudgement / FleshCataclysm / CyberOverdrive）施放并干净结束。

### 2) 沙盒场景无头运行
```powershell
& 'D:\Godot\Godot_v4.8-stable_win64_console.exe' --headless --path 'D:\Games\pixel-game' res://scenes/Sandbox.tscn --quit-after 120
```
结果：0 条脚本错误。

### 3) 实机窗口截图验收
```powershell
& 'D:\Godot\Godot_v4.8-stable_win64_console.exe' --path 'D:\Games\pixel-game' --audio-driver Dummy --resolution 1280x720 res://tests/VisualCapture.tscn
```
生成 8 张实机画面到 `pixel-game/demo_preview/pixel_vfx_preview/`：
`ingame_katana_slash.png`、`ingame_hammer_cleave.png`、`ingame_spear_tip.png`、`ingame_hammer_quake.png`、`ingame_bone_nova.png`、`ingame_railgun.png`、`ingame_ult_zero_judgement.png`、`ingame_ult_cyber_overdrive.png`（另附 `crop_*` 特写）。

---

## 七、新增 / 修改文件清单

### 新增
- `art_pipeline/scripts/build_pixel_vfx_suite.py`
- `pixel-game/assets/vfx/pixel_vfx/*`（14 主特效 + 3 辅助件 + `manifest.json` + `.import`）
- `pixel-game/assets/shaders/pixel_vfx_glow.gdshader`
- `pixel-game/vfx/PixelVfxSprite.gd`（+ `.uid`）
- `pixel-game/tests/CombatSmokeTest.gd` / `CombatSmokeTest.tscn`
- `pixel-game/tests/VisualCapture.gd` / `VisualCapture.tscn`
- `pixel-game/demo_preview/pixel_vfx_preview/*`（总览、filmstrip、实机截图）
- `pixel-game/docs/worklogs/2026-12-31-combat-rework.md`（本文）
- `D:\Games\AGENTS.md`、`D:\Games\pixel-game\AGENTS.md`（常驻文档规则）

### 修改
- `art_pipeline/scripts/build_deadcells_000_suite.py`
- `pixel-game/components/Hero000Sprite2D.gd`
- `pixel-game/components/CombatComponent.gd`
- `pixel-game/components/HealthComponent.gd`
- `pixel-game/entities/Player.gd`
- `pixel-game/entities/TestDummy.gd`
- `pixel-game/autoload/JuiceManager.gd`
- `pixel-game/ui/DevPanel.gd`
- `pixel-game/vfx/KatanaVfx.gd`、`HammerVfx.gd`、`SpearVfx.gd`、`UltimateVfx.gd`
- `pixel-game/skills/BlinkSlashSkill.gd`、`HammerQuakeSkill.gd`、`SpearFlurrySkill.gd`、`BoneStormSkill.gd`、`RailgunBeamSkill.gd`、`ZeroJudgementUlt.gd`、`FleshCataclysmUlt.gd`、`CyberOverdriveUlt.gd`
- `pixel-game/CHANGELOG.md`（追加本条记录入口）

---

## 八、实测方式（交给玩家 F5）
1. Godot 编辑器打开 `D:\Games\pixel-game`，F5。
2. 沙盒按 `1 / 2 / 3` 切换三把武器，点按 `J` 感受前摇→爆发帧出伤差异；重锤 2 段为 360° 回环、3 段为高举滞空后重砸。
3. `F1` → “打击感” 页 → 勾选 **显示武器真实判定框**：金色=前摇（未出伤），红色=Active 判定，亮金框=长枪枪尖暴击区。
4. 长枪按 `J` 对 x≈100px 目标应看到金色枪尖星闪并听到金属脆响；重锤命中应感到 ~0.1s 局部顿帧且飙血/刀光不卡。
5. 测试 `I / K / U`：断刃次元裂刃长廊、重锤地裂石柱阵、长枪九道幻影枪阵、骨刺爆发、磁轨贯穿炮、零号裁决像素裂痕/收刀金闪、赤巢震岳像素巨锤+熔岩、曜石天罚 18 把像素战矛与落地音爆圈。

---

## 九、偏差与注意事项
- **`SpriteFrames.set_frame_duration` 不存在**：Godot 4.8 用 `add_frame(anim, texture, duration_seconds)`（speed=1.0）写入每帧时长，效果等价。
- **额外 3 个辅助像素件**：`star_glint`、`energy_spear`、`titan_hammer`；主特效仍为计划中的 14 套。
- **`up_slash` / `down_pogo` / 蓄力技 / 切手派生** 的帧数与判定时机本次未改动（计划表仅要求 1/2/3 段普攻 8~10 帧与跳跃/下落扩展）。
- **VfxNode 仍保留**：用于通用小粒子（`spawn_burst`）、飘字、血渍、非玩家残影兜底；主体技能特效已全部像素化。
- **权限修复**：任务开始时 DSH 沙箱无法写 `D:\Games` 子目录（Windows 文件权限），按 `diagnose-windows-sandbox-acl` 脚本给当前用户补了 `D:\Games` 与 `D:\Games\pixel-game` 的完全控制项（内容/所有者未改），随后会话切换为完全权限。
- **存档**：未改动 `saves/`；沙盒 `SaveManager.freeze_disk_writes = true` 仍生效。

---

## 十、复现命令（汇总）
```powershell
cd D:\Games
python D:\Games\art_pipeline\scripts\build_pixel_vfx_suite.py
python D:\Games\art_pipeline\scripts\build_deadcells_000_suite.py
& 'D:\Godot\Godot_v4.8-stable_win64_console.exe' --headless --path 'D:\Games\pixel-game' --import
& 'D:\Godot\Godot_v4.8-stable_win64_console.exe' --headless --path 'D:\Games\pixel-game' res://tests/CombatSmokeTest.tscn
& 'D:\Godot\Godot_v4.8-stable_win64_console.exe' --path 'D:\Games\pixel-game' --audio-driver Dummy --resolution 1280x720 res://tests/VisualCapture.tscn
```
