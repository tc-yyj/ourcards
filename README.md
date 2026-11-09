> 2026-11-08 协作工作副本：存档独立为 `%APPDATA%/OurCards_Collab_20261108/`，不继承原候选档。以下版本与操作说明保留原源码历史信息；本机实际引擎和验证情况见上级目录 `程序基线与验证.txt`。所有构建仅输出本工程的 `builds/`。

# Our Cards 1.0

MyGO!!!!! 主题卡牌肉鸽：三个位面、五名可选首发、最多三人小队、共享牌组与羁绊连携。

此工程从最后冻结交付的 0.5.5-night.3 源码整理为 1.0。此次只更改版本显示、入口说明，未更改运行数据、规则或素材。原内容配置 `night_v1` 与旧档兼容数据保持原标识。

## 试玩与编辑

整理目录中的 `01_游戏_1.0/OurCards.exe` 为唯一试玩入口，需同目录配套 PCK。`02_内容修改` 提供实际游戏快照的修改表和正式策划原稿参考；修改表不会自动写回游戏。原始策划文档可能含旧章节，需按修改表与最新包核对。

用 Godot 4.7.2 打开本目录 `project.godot`，F5运行。主要配置：`data/generated/content.json`、`data/run_defaults.json`、`data/events.json`；规则在 `scripts/combat`、流程在 `scripts/run`、界面在 `scripts/main.gd` 与 `scripts/ui`。

构建沿用 `tools/release.ps1 -OutputName windows_1_0 -CreateZip -CreateSourceZip`，选择新的发行目录。冻结包不可覆盖。源表导出前先核对原值及全部效果配置，不能只改中文描述。

## 存档与历史

1.0沿用 `%APPDATA%/OurCards_Candidate_20261019/` 以保留最后候选旅程。旧候选与1.0不要同时写同一存档。旧基础版本使用不同存档目录。本工程仅含1.0源码，不包含旧发行包；内部旧档配置用于兼容。

`docs/content_mapping.md`、`docs/implementation_notes.md` 与旧版测试文件保留为开发溯源，部分文字有其历史适用版本，不能替代1.0运行数据。玩法、整体平衡、未完成美术与听感仍待用户修改和确认。
