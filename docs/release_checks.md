# Windows 发行构建检查

本轮数值输出目录：`builds/windows_v05_4`（`-OutputName windows_v05_4`），音效053保留。冻结0.5.2及其他历史包保留。游戏为 Windows x86_64 Release，主文件 `OurCards.exe` 与 `OurCards.pck` 必须在同一文件夹。旧版运行中时不覆盖旧程序。

## 可重复构建

在工程目录中执行 `tools/release.ps1`，可用 `-EnginePath` 指定其他 Godot 4.7.2 可执行文件。默认引擎在 `E:/Godot/4.7.2/Godot_v4.7.2-stable_win64_console.exe`，导出模板从其自包含编辑器数据目录读取。

- 默认执行 Release 导出、独立 PCK 资源审计、真正发行 EXE 的命令行玩法检查，以及普通标题/UI启动检查。
- 战斗数值或流程改动可按影响范围加 `-RunPackagedJourneys`：从独立审计目录启动Godot，将发行PCK作为主资源包，借绝对路径的外部 `tests/run_flow.gd` 演练25次旅程。QA脚本不写入PCK；报告与元信息保存到 `builds/qa`，绑定实际PCK摘要。25次都必须正常胜利或失败，至少一次完整通关，无断言失败；不能强迫所有策略都获胜。
- `-SkipSmoke` 仅供入口尚未准备好的临时构建，不允许生成发布 ZIP。
- 冻结源码后使用 `-CreateZip`，从docs复制《游玩说明.txt》，生成包含 EXE、PCK、该说明及存在时的《音效来源与许可.txt》的 `OurCards_Windows.zip`；说明不进入PCK。
- 加上 `-CreateSourceZip`，另生成轻量 `OurCards_Source.zip`，保留project、scripts、scenes、assets、运行JSON、tools、tests、docs、README及导出预设的目录结构。排除.godot、builds、原表快照、工作簿/Word/PDF与开发报告；为重跑数值测试保留唯一必需夹具 `data/generated/verification_cases.json`。
- 源包保留 `.uid` 与项目SVG图标，排除可重建的 `.import`。生成后自动解压到 `builds/source_verify/时间_随机后缀` 的全新目录，先确认无.godot，再独立导入、生成全新缓存并执行81卡/5角色/首战检查。不会删除或复用原工程缓存；验证目录和日志写入manifest。
- 两个ZIP均在完整写入后逐项解压计算SHA256核对，再替换目标文件；文件列表与ZIP摘要写入构建manifest。
- 每次尝试在 `builds/windows/logs` 记录源文件 SHA256、整体源码摘要、UTC时间、构建与运行日志。成功构建另写 `build_manifest.json`。
- 若导出期间运行文件发生改变，脚本拒绝将该次构建标记为成功，应在修改完成后重跑。

## 导出预设

`export_presets.cfg` 使用 `Windows Desktop`，x86_64，独立 PCK，GDScript编译导出。

- `include_filter` 包含 `data/generated/content.json`、`data/run_defaults.json` 与 `data/events.json` 三个运行配置。
- 排除 tests、tools、docs、builds、`*check.gd`、工作簿/Word及全部开发快照/报告。
- `application/modify_resources=false`，不依赖额外资源修改工具；不签名。
- `debug/export_console_wrapper=0`。验证 EXE 的 PE 子系统为2（GUI），不附带旧的控制台包装器。

## 验证方法

PCK 审计在 `builds/windows/_audit` 的独立空工程执行。审计挂载已导出的 PCK，再递归列出其资源，避免误把源工程中存在的文件视为已打包。审计脚本和临时空工程不属于发行包。

必须满足：只有三个运行配置 JSON；卡牌81、角色5；JSON字节摘要与导出前源文件一致；没有测试脚本、工具、文档、工作簿快照或报告。最终资源列表以manifest为准。

真正发行 EXE 用 `--headless -- --smoke` 运行入口检查。入口关闭存档写入，固定种子开新局并进入首战，必须返回 `PACKAGE_SMOKE` 且卡牌81、角色5、手牌非空、screen=battle、status=ok，进程退出码0。

另外执行发行 EXE 普通启动 `--headless --quit-after 30`，检查标题界面初始化不产生脚本或资源读取错误。此检查不能替代屏幕布局和鼠标交互检查；后者由工程的界面测试单独完成。

## 候选记录

2026-10-18已验证首个完整候选：发行 EXE 109,268,480字节，PCK约328KB。独立包审计、81卡/5角色数据读取、开局进入战斗及普通标题启动均通过。EXE摘要与Windows Release模板相同，PE子系统2，无控制台包装器。

详细源码摘要、资源列表和最新检查结果以 `builds/windows_v03/build_manifest.json` 为准。后续源码改变后必须重新构建；最终 ZIP 在源码冻结后生成。固定种子的自动策略研究另外保存数据摘要，不作为玩家胜率或好玩程度的证明。

## 0.5.2专项

输出独立windows_v05_2，不覆盖0.5/0.5.1。verify含20套测试，新增combat_revision052与run_revision052；从empty目录加载实际新PCK，执行五首发各1新旅程并逐战断言内容v052，另验两卡基础/升级/混合、消耗检索复制、零费变体、既有v05真实旅程和战斗中档及缺字段迁移、v03/v04隔离、受影响GPU界面。旧60及招募20不混计。独立限定验收通过后方切两个开始游戏快捷方式，真实玩家存档不写入。

## 0.5.3音效专项

本轮只接入SFX001音效和用于反馈的瞬时结算事件，不重新导出正式工作簿，不改变冻结0.5.2运行JSON、随机调用、战斗规则或持久化字段。新增表现流不保存至旅程。仅执行相关命中/吸收/治疗/回能/抽牌/选择/续档/限流/音量专项、与052同操作状态和随机结果对比、独立包资源/启动/源码重开验证；不以历史大批数值测试冒充本轮证据。

14个48kHz单声道WAV进入运行assets/audio，映射与授权记录在源码docs/audio，运行PCK不带候选包中的试听演示/原始OGG/HTML/截图。发行目录附来源许可说明。专项结果和当前包身份见 builds/qa/sfx001 与 builds/windows_v05_3/build_manifest.json。主观混音、长期听觉疲劳仍待玩家听音反馈。

## 0.5.4窄数值专项

仅QA-006素世新3/旧4和内容档隔离。专项检查新局/旧旅程/旧在途快照、溢出、活跃条件、版本化状态/角色提示、96份旧有效定义、起始8/能量2-3-4/抽5/乐奈原包/052消耗，并轻量确认053音效保持。冻结实际包再做独立针对检查与6核心源/包身份核验，不重新跑测试线已交付的413战，也不宣称新玩家胜率。正式文档待维护方同步字段须在交付中明示。
