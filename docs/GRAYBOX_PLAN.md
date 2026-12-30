# 《脊城：第47轮》灰盒修改方案（2026-12-29）

> 前提：当前是灰盒。目标不是做正式版品质，是验证核心循环「清房爽不爽」，并防止临时方案默认变成正式设计。
> 铁律：按顺序做，不跳步；每步改完 F5 试玩通过再进下一步。

## 第0步：先定案（✅ 已定案：A案）

- **选择：A案（2026-12-28 原定案）**
  - 六槽结构：`核心 + 武器 + 装备 + 3饰品`
  - 共鸣只看 3 主槽
  - 排异只来自异类饰品：每件 `+5%` 冷却，上限 `+15%`，不扣伤害/血量
  - 原生心脏：零 buff、全程佩戴 = 真结局、不给补偿
  - 落代码排期：在冻结新装备/新节点/新派生的前提下，按步骤补 `LoadoutComponent` 分型校验、排异改冷却、原生心脏与全程佩戴追踪、`EquipmentDB` `slot_tag` 校验。

- [x] 第0步定案（A案）

---

## 第1步：修污染测试结果的硬bug（✅ 已验收）

- [x] `project.godot`：`dash` 删除 `physical_keycode 85`（U）绑定，只留 Shift；`ultimate` 保留 U
- [x] `LoadoutComponent._recalculate`：装卸装备只改血上限、不回当前血，堵改装台无限回血
- [x] `LoadoutComponent.unequip_slot`：清 `shield_charges` 和 `bone_stacks`（精准按件清理 + 补全三入口合并至第2步）
- [x] `LoadoutComponent.load_slots`：校验物品 ID 存在 + 去重，坏数据跳过不崩
- [x] 血量对齐：统一为 `8 HP`（`Player` / `LoadoutComponent` 引用同一常量）
- [x] `CharacterSelect`：删档（Backspace/Delete）加二次确认；`IntroCutscene` 只在 `intro_played=false` 时播，之后直达安全屋；删 `_in_intro` 死代码（`intro_played` 持久化 + 同角色重选不清空配装合并至第2步）
- [x] `Level1_Ward` 死亡回安全屋分支补 `RunState.sync_from_player(player)`

验收：按 U 只放大招不冲刺；改装台装卸 10 次血量不涨；删档有确认；第二次选人不重播过场。

---

## 第2步：定义「一局」（✅ 已完成）

- [x] 在 `RunState` 写 `reset_for_run()`，明确死亡/通关的保留与清空规则
- [x] 处理开局库存预置 `cyber_eye + flesh_gland`（A案开局应为原生心脏）
- [x] `total_clears` 只留一份（`SaveManager`），删掉 `RunState` 重复项
- [x] `LoadoutComponent`：`shield_charges` / `bone_stacks` 仅在对应装备不在槽时清零，统一收口在 `_recalculate()`
- [x] `CharacterSelect` / `RunState` / `SaveManager`：重新选同角色不清空已有装备/库存/武器；`intro_played` 接入 `SaveManager` 持久化

---

## 第3步：砍第一关和派生（✅ 已完成）

- [x] `Level1_Ward`：敌人 36→19 只；狙击手 4 只，前两个房间 0 狙击手
- [x] 机关精简保留油桶与 B1 毒液池
- [x] 电梯加门槛（需清剿 65% 守卫）
- [x] 近战判定对齐视觉，迷雾内不穿雾索敌
- [x] 核心派生收敛 + Q 切武器派生独立冷却 + 磁吸仅限重击

---

## 第4步：堵EP经济（✅ 已完成）

- [x] EP 改为按本局结算（通关按清剿率 8~13 EP，阵亡仅按历史最高击杀里程碑发差额，彻底防自杀刷点）
- [x] `F1`/`F2`/`F3` 加 debug 构建/开关限制，HUD 移除常驻 `[Tab]/[F1]/[F2]` 提示
- [x] 保留免费洗点（灰盒测试用）

---

## 第5步：战斗手感地基（✅ 已完成）

- [x] 蓄力满蓄缩短至 ~0.95s/1.15s；0.16s~1段松手补出小斩不吞输入
- [x] 慢放（`Shift+S`）玩家动作独立时间流速补偿
- [x] 顿帧下缓冲/连段/CD 用 `real_delta` / `window_dt` 防吞窗口
- [x] 同帧 `Shift+J` 优先冲刺斩 + 大招期跳/冲刺缓冲
- [x] 瞬移斩落点 `test_move` 胶囊形状退避防卡墙角
- [x] 震屏强度收敛 ~40%，升级为 Trauma² 平方衰减（真实 delta）

---

## 第6步：平衡总闸（✅ 已加护栏，待实测三数微调）

- [x] 单发装备增伤软上限
- [x] 单次击杀回血去重（`flesh_1` 与 `flesh_gland` 不叠爆回血）
- [x] `flesh_spring` 震地波加 `2.4s` 内置 CD
- [x] `BoneStormSkill` 回血加 `9.0s` 内置 CD 且需命中 ≥2 怪

---

## 第7步：存档硬化（✅ 已完成，保持 D 盘便携目录不写 C 盘）

- [x] 原子写（`.tmp` → `.bak` 备份 → 替换）
- [x] 加 `version: 2` 字段；损坏自动回退 `.bak` 并发警告信号
- [x] `active_slot` 持久化至 `saves/meta.json`；`unlocked_nodes` 去重 + 校验 ID

---

## 第8~9步：文档对齐与结构/体验优化（✅ 核心项已完成）

- [x] 同步 `CHANGELOG.md` 与 `DESIGN.md` 为统一真相源
- [x] `CombatComponent.dev_overrides` 保留 DevPanel 调参不被切武器覆盖
- [x] `VfxNode` 对象池（上限 96）+ 音效池扩容至 12 声道
- [x] `LoadoutUI` / `SkillTreeUI` 纯键盘导航（`WASD + J/Space`）+ `ScrollContainer`
- [x] HUD 冷却条加 `Shift / I / K / U` 按键字母标签
- [x] 安全屋交互点拉开间距防重叠 + 对话支持跳过
- [x] `Level1_Ward` 静态建筑与铁网拆入 `_static_layer` 单次缓存重绘
- [x] `Sandbox` 同步升级 `MinimalHUD`、单向铁网与练功钢索
