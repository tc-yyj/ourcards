# OurCards 网页战斗样板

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
- 当前仓库包含网页战斗样板。原 Godot 完整游戏的源码还需要从家里电脑另行整理接入。
- 原有的部分制作、验收脚本依赖原工作环境。可选安装 Node 后执行 `node tools/sync-check.cjs`，进行不依赖外部 baseline 的资源和战斗检查。

## 尚需完成的设备接入

家里电脑需要按上面的步骤首次克隆。手机对话配对和工程文件同步分别设置；这份仓库不自动搬运聊天记录。
