# 骰境登峰

《骰境登峰》是一款骰子棋盘游戏。**本机同屏固定 2 人，联机支持 2–4 人。** 从山脚一路登上峰顶，沿途收集卷轴和装备。首位击败峰顶巨龙的玩家夺冠，最后一位登顶后全员结算。

本仓库维护 Godot 客户端、GDScript 规则、Godot 独立房间服和 [Windows 测试版启动器](launcher/README.md)。旧网页原型已停止维护，保存在 [Code-World-Web](https://github.com/Rys1amNXxx/Code-World-Web)。

## 开始游戏

收到 `DiceboundStarter.exe` 的玩家直接运行即可安装，以后仍用它启动和检查更新。测试频道发布后，也可以使用轻量版 `DiceboundLauncher.exe`。使用传统 ZIP 包时，解压后保留全部文件并运行 `Dicebound.exe`。

- **本机双人**直接从大厅随机开局，按提示交接操作。两席都可以从菜单重开或返回大厅。
- **联机**由房主在「修改」中设定旅者名和人数，点「创建远征队」后把五位邀请码发给朋友。其他玩家点「凭邀请码加入」。至少两人入座且全员在线后，由房主点「开始登山」。

登顶后自动跳过回合。联机时可以留在房间观战，也可以从右上角菜单离开，房主同样可以。其余玩家继续登山，只剩一人时可连续行动。最后一人登顶时，服务器解散房间，在线玩家可在榜单查看所有人的名次和战绩。

Windows 测试包默认连接公网房间服。源码默认使用本机服务。联机需要客户端和房间服的协议及内容版本一致。全员登顶使用协议 6。

## 从源码运行

在 Godot 编辑器中导入 [godot/project.godot](godot/project.godot) 并运行主场景，或从仓库根目录执行以下命令。开本机双人无需启动服务。

```powershell
godot --headless --path godot --import
godot --path godot
```

本地联机时，在单独的终端启动房间服，再分别启动两个客户端。用不同的 profile 保存各自的玩家身份。

```powershell
godot --headless --path godot res://scenes/room_server.tscn
godot --path godot -- --profile=p1
godot --path godot -- --profile=p2
```

## 开发与验证

- 在 [godot/data](godot/data/) 直接维护内容和规则。新增卷轴、装备、敌人或事件时，按[内容扩展指南](docs/guides/content-extension.md)同步数据、处理器和美术。
- 只改规则时运行[单元测试](godot/tests/unit/run_unit_tests.gd)。改界面时可[按功能选组](godot/README.md#按改动选择测试)，例如在完整测试命令末尾加 `-- --ui=battle`。完整回归已包含单元测试和所有界面组。下列命令从仓库根目录运行。PowerShell 脚本默认从 PATH 寻找 Godot，也可以设置 `GODOT_BIN` 或传入 `-Godot`。Windows 导出需要匹配引擎的导出模板。

```powershell
godot --headless --path godot --script res://tests/unit/run_unit_tests.gd
godot --headless --path godot --script res://tests/run_tests.gd
.\scripts\verify\check-room.ps1
.\scripts\verify\check-multiplayer.ps1
.\scripts\verify\check-export-isolation.ps1
```

[游戏规则](docs/guides/game-rules.md) · [装备与卷轴图鉴](docs/guides/equipment-and-scrolls.md) · [Godot 操作与测试](godot/README.md) · [构建和部署](docs/guides/server-and-deploy.md) · [项目进度和工单](docs/godot-migration.md) · [历史资料](docs/archive/README.md)
