# 《脊城》项目约定

> 用户要求（2026-12-31）：**做啥都要写 .md**。

- 每次任务 / 改动完成后，必须在 `docs/worklogs/YYYY-MM-DD-<简述>.md` 写完整实施记录（UTF-8），并在 `CHANGELOG.md` 的 `## 更新历史` 下追加摘要条目。
- worklog 内容：依据、交付摘要、修改/新增文件、关键设计与 API、验证命令与结果、偏差/限制、实测方式、复现命令。
- 通用工作区约定见上级目录 `D:\Games\AGENTS.md`。

## 引擎与测试
- Godot 4.8：`D:\Godot\Godot_v4.8-stable_win64_console.exe`
- 无头压测：`Godot --headless --path D:\Games\pixel-game res://tests/CombatSmokeTest.tscn`（要求 0 FAIL / 0 SCRIPT ERROR）
- 实机截图验收：`Godot --path D:\Games\pixel-game --audio-driver Dummy --resolution 1280x720 res://tests/VisualCapture.tscn`

## 约束
- 不改 `saves/` 存档；不篡改 000 号原生设定；保持 `F1` 调试面板兼容。
- 沙盒 `SaveManager.freeze_disk_writes = true` 保持有效。
- 美术生成脚本在 `D:\Games\art_pipeline\scripts\`，生成物在 `assets/` 与 `demo_preview/`。
