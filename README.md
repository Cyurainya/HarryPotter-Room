# magic-room

使用 SwiftUI + AppKit 的原生 macOS 可交互桌面。需要 macOS 14 或更新版本，当前构建适用于 Apple Silicon。

## 运行

双击 `output/magic-room.app`。菜单栏会出现星光图标，选择「进入书房」可以将房间暂时显示在其他窗口前面。点击「回到桌面」后房间继续留在桌面层。退出应用不会修改系统壁纸。

## 使用

- 将 Finder 中的普通文件拖到左侧书架，对应层出现带文件名的书脊。点击打开书架副本，右键可以在 Finder 中显示、移动书架层或关联一条待办。
- 羊皮纸上直接输入任务并回车，勾选方框完成。点击「全部待办」可修改、删除或为任务开始专注。
- 点击沙漏，选择任务和 1–120 分钟时长。支持暂停、继续和提前结束。
- 计时到期自动写入专注手记。任务需要手动确认完成，避免仅因时间到了就误勾选。
- 点击桌面摊开的书或底部「专注手记」查看历史，并导出 JSON。
- 设置中可关闭魔法棒鼠标、显示互动位置、关闭系统提示音。

## 数据

保存在 `~/Library/Application Support/MagicStudy`。`Files` 内为独立副本，`study.json` 保存任务、文件目录、计时状态、记录和设置。书架中修改的副本与原文件互不影响。同名文件可重复入架。移除书架文件会将副本移到废纸篓，原文件保留。

计时依据实际结束时间，切换应用、睡眠或重启后不会重新开始倒数。退出应用期间无法发出提醒，重新打开时补记已到期的专注。暂不提供云同步、开机自启或文件夹导入。

## 构建与检查

```sh
bash scripts/build-app.sh
bash scripts/check.sh
```

构建仅依赖 Apple Command Line Tools。检查程序直接使用 Swift 编译，不依赖 XCTest 或第三方测试库。

开发窗口和隔离的数据目录可通过以下命令启动。

```sh
.build/debug/MagicStudy --preview --data-dir /tmp/MagicStudy-Development
```

应用支持 `--snapshot /绝对路径/room.png` 生成原生视图截图，`--section records` 可检查管理界面。

## 图片

最终底图位于 `Sources/MagicStudy/Resources/room-final.png`。采用用户最后提供的空书架整图，六件装饰物从 `3D.png` 原物裁切合成，书架之外保持空书架原图。源文件在 `Artwork/room-empty.png`，合成脚本为 `scripts/prepare-room.py`，该可选美术处理脚本需要 Pillow 和 NumPy。应用本身无需 Python。

当前 `.app` 使用本机临时签名，尚未使用 Apple Developer 证书签名或公证，面向本机试用。
