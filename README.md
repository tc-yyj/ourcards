# OurCards

## 当前完整游戏：1.1（Godot）

- [1.1 版本页与试玩包](https://github.com/tc-yyj/ourcards/releases/tag/v1.1)
- [固定源码标签 v1.1](https://github.com/tc-yyj/ourcards/tree/v1.1)，提交 `3735e2d88e47234a93151f5087d70601535b240f`
- [Godot 源码分支 godot-release-1.1](https://github.com/tc-yyj/ourcards/tree/godot-release-1.1)
- [上一版源码 playtest-polish-b001](https://github.com/tc-yyj/ourcards/tree/playtest-polish-b001)

1.1 已固定为 42 种专图、46 种后备图；B02/B03 候选及后续美术、剧情、数值扩展保持暂停。
原工作区 1.1 与 POLISH 沿用同一试玩数据目录，源码和包的同步不包含玩家存档。

家里电脑要下载完整 Godot 游戏源码，在选好的文件夹打开终端执行：

```powershell
git clone --config core.autocrlf=false --branch godot-release-1.1 https://github.com/tc-yyj/ourcards.git ourcards-godot
```

然后使用 Godot 4.7.2 导入 `ourcards-godot/project.godot`。版本页中的 PCK 也需要对应 Godot 引擎运行。

## 网页战斗样板（main 分支）

下面的浏览器试玩和双击同步按钮说明只适用于 `main` 中的网页样板。

这里保存 OurCards 的独立 HTML/CSS/JavaScript 战斗样板、运行素材和修改历史。
仓库为私有：<https://github.com/tc-yyj/ourcards>。

## 打开游戏

下载完整工程后，双击 `打开战斗样板.cmd`，或用 Edge / Chrome 打开 `index.html`。
试玩可以离线进行，无需安装 Node、Python 或网页依赖。

## 家里电脑第一次下载

1. 安装 [Git for Windows](https://git-scm.com/install/windows)，确认 `git lfs version` 可以运行。
2. 在准备存放游戏的文件夹打开 PowerShell / 终端，执行：

```powershell
git lfs install
git clone https://github.com/tc-yyj/ourcards.git
cd ourcards
git lfs pull
```

首次遇到 GitHub 登录窗口时，使用有权访问此私有仓库的账号完成登录。
`clone` 会新建 `ourcards` 文件夹；LFS 会下载完整图片素材。
准备在这台电脑提交修改时，还需设置提交署名：

```powershell
git config user.name "魔笛"
git config user.email "2418605026@qq.com"
```

## 每天在两台电脑之间继续

| 时机 | 操作 |
| --- | --- |
| 开工更新前 | 保存并关闭仍然打开的工程，双击 `开工更新.cmd`，等待成功后打开游戏 |
| 工作中 | 正常修改、运行和保存文件 |
| 收工换电脑前 | 保存并关闭工程，双击 `收工同步.cmd`，检查文件清单并输入本次修改说明，等待推送成功 |

例如提交说明可以写“调整卡牌说明”或“加入一个敌人”。另一台电脑更新后才能收到这些修改。
脚本遇到本地未提交改动或历史分叉会停止，保留文件等待处理。

## GitHub 页面怎么用

- `Code / 代码`：查看工程文件、提交记录，以及克隆地址。
- `Issues / 议题`：记录 Bug、待办功能和玩法想法。
- `README.md`：这份首页操作说明；详细同步说明见 [SYNC_README.md](SYNC_README.md)。

## 同步内容与范围

- 代码、配置、源图和运行素材纳入版本管理；PNG 等二进制素材使用 Git LFS。
- `evidence/` 中的旧录像、截图保留在原交付目录，不进入源码仓库；缓存和本机临时文件按 `.gitignore` 排除。
- 当前 `main` 保留网页战斗样板；完整 Godot 1.1 源码位于上方列出的独立分支和固定标签。
- 原有的部分制作、验收脚本依赖原工作环境。可选安装 Node 后执行 `node tools/sync-check.cjs`，进行不依赖外部 baseline 的资源和战斗检查。

## 尚需完成的设备接入

家里电脑需要按上面的步骤首次克隆。手机对话配对和工程文件同步分别设置；这份仓库不自动搬运聊天记录。
