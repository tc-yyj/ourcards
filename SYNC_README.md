# OurCards 战斗样板同步说明

本工程用于试跑“公司保存修改、另一台电脑接着修改和运行”的流程。当前只连接本机模拟的中转仓库，未上传到互联网，也没有连接家里的电脑。本机第二副本用于验证克隆和交接，不能代替真正的异地副本或独立备份。

## 日常使用

1. 开工前，双击“开工更新.cmd”。脚本会检查本地是否有未提交改动，确认干净后下载最新提交和 LFS 素材。更新完成再打开工程。
2. 双击原有的“打开战斗样板.cmd”，或直接用 Edge/Chrome 打开 `index.html`。试玩无需 Node、Python 或安装网页依赖。
3. 换电脑前，保存并关闭工程，双击“收工同步.cmd”。先检查显示的文件清单，输入修改说明，脚本再提交并推送。确认成功后另一副本才能收到。

两个同步入口需要 Git for Windows 和 Git LFS。脚本只为当前 PowerShell 进程设置执行策略，不修改系统执行策略。更新遇到未保存修改、历史分叉或上传错误会停止，不强推、不自动覆盖文件。没有新文件改动时，“收工同步”仍会尝试上传之前已经提交但未推送的内容。

## 同步范围

保留游戏的 HTML、CSS、JavaScript、运行素材、源图、素材来源和工具脚本。PNG 等二进制素材由 `.gitattributes` 中的 LFS 规则管理。

`evidence/` 中的旧录像、截图和验收输出保留在原目录，但不进入本源码仓库。它们不是运行游戏所需文件，第二副本没有这些旧证据是预期行为。缓存、临时文件和本机设置按 `.gitignore` 排除。原交付校验清单属于原交付包记录，并不代表克隆中包含整份旧录像与截图。

以后增加大的素材类型，应在首次提交之前补充 LFS 规则。已经进入历史的大文件不会因为新增规则而自动迁移。Unity 或 Unreal 工程应使用各自忽略规则，不要直接套用本网页样板的规则。

## 独立副本检查

可选安装 Node 后，在工程目录执行：

```powershell
node tools/sync-check.cjs
```

该检查只使用 Node 内置模块，不需要本机工作区以外的文件。它检查页面、样式和精灵引用的资源是否齐全，检查 PNG 是否已从 LFS 还原，并通过战斗公开接口完成两敌和三敌固定遭遇。它不执行浏览器画面检查，不证明与原生 Godot 游戏完全一致。

原有 `tools/verify_engine.cjs` 等维护工具仍可能依赖仓库外的正式 baseline、当前用户的 Playwright/Edge 路径；`assets/characters/process_sprites.py` 仍依赖原制作环境。这些工具的原行为保留，跨机器运行前需单独配置对应依赖。

## 以后接入真正的远程私有仓库

先在选定的平台创建空的私有仓库，再在本工程目录执行下面命令，把示例地址换成实际仓库地址：

```powershell
git remote set-url origin https://your-git-host/your-account/ourcards-battle.git
git push -u origin main
```

在家里的电脑安装 Git 和 LFS、登录拥有仓库权限的账号，然后克隆该地址。LFS 素材也必须下载完成：

```powershell
git lfs install
git clone https://your-git-host/your-account/ourcards-battle.git
```

克隆完成后可运行独立副本检查，再打开游戏。家里的存放路径可以不同，游戏和新增同步脚本都按自身位置查找文件。提交署名使用“魔笛”；另一台电脑需配置自己的 Git 作者名和邮箱。
