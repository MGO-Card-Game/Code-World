# 骰境登峰 · Windows 测试版启动器

面向 Windows 10/11 x64 和 .NET Framework 4.8。玩家无需安装 Git、Godot 或开发工具。游戏可以独立运行，启动器只管理 `%LOCALAPPDATA%\Dicebound\Test`。它不接管原有 ZIP 解压目录、Steam 安装目录或 Godot 的 `user://` 身份与昵称。

## 给测试玩家

| 收到的文件 | 如何使用 |
| --- | --- |
| `DiceboundStarter.exe` | 包含一版游戏。首次运行可以离线安装。保留这个文件，以后仍从这里打开。 |
| `DiceboundLauncher.exe` | 轻量版。首次使用需要能访问已发布的 GitHub 测试频道，或已用同一签名密钥的内置版完成安装。 |

打开时会同时查询 GitHub 测试频道和房间服。看右下角的版本提示，点击「开始游戏」。房间服不匹配时仍可在本机双人游玩。网络中断时可以启动已有的完整版本。

- **检查更新** 会重新查询频道和房间服。规则和协议未变的新版自动安装。如果发生变化，只有确认房间服与新版匹配后才自动切换，其他情况可在公告区点击「安装新版」确认。首次安装没有旧版本时可先安装供本机游玩。
- **修复游戏** 会校验当前版本的全部文件，按需重新获取受损部分。内置版本可直接用原来的 Starter 修复。
- **上一版** 会切换到上次完整安装并暂停自动更新。点击「恢复新版」或手动安装更新后恢复。切换前先退出游戏。
- 若要卸载，退出游戏后删除启动器和 `%LOCALAPPDATA%\Dicebound\Test`。保留身份配置和开发者的 `Signing` 目录。

## 本地构建

在仓库根目录使用 Windows PowerShell 7.2+，准备 Godot 4.7.2、匹配的 Windows 导出模板和引擎目录下的 LICENSE.txt 与 COPYRIGHT.txt。脚本复用 [build-room.ps1](../scripts/build/build-room.ps1)，通过系统自带的 .NET Framework 编译器生成独立 EXE。

```powershell
$env:GODOT_BIN = 'D:\Steam\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe'
.\launcher\build.ps1 -InitializeKey -Bundle -Test -Version 0.0.1 -Notes '第一次测试'
```

`-InitializeKey` 只在本机尚未创建密钥时初始化。**换机时先导入原密钥，避免生成另一把密钥。** 用 `-TemporaryKey` 可以在隔离环境验证流程，临时密钥构建的 EXE 无法接收正式频道更新。不要把临时密钥版本发给玩家。输出默认在 `builds/launcher/`，可通过 `-OutputDirectory` 指定空目录。

| 文件 | 用途 |
| --- | --- |
| `DiceboundLauncher.exe` | 包含发布公钥、房间服证书和界面资源。 |
| `DiceboundStarter.exe` | 仅加 `-Bundle` 时生成，另含下列三份发布文件。 |
| `channel.json` | 已签名的版本、提交、公告、协议、内容指纹和文件清单。 |
| `runtime.zip` | 游戏引擎和许可证。仅当对应文件变化或损坏时下载。 |
| `Dicebound.pck` | Godot 游戏内容。日常更新通常只需要这一份。 |
| `preview.png` | 加 `-Test` 时渲染的窗口预览。 |

复用已有包时加 `-ClientZip <本次提交的 Windows 客户端 ZIP 路径>`。需要保留同目录下的 `.zip.sha256` 和 `.inventory.json`。构建时比对规则、内容和证书的导出清单，版本信息取当前 Git HEAD。不要混用不同提交的客户端和源码。

`-Test` 使用真实客户端进行无窗口启动，验证内置安装、签名、模拟 GitHub 下载与重定向、内容单独更新、取消、损坏、修复和回退。默认不连接公网房间服。需要验证实际证书和版本时，先设置 `$env:DICEBOUND_PROBE_ROOM = '1'`。完整游戏测试和重新导出可运行 `.\launcher\tools\verify-game.ps1`。

## 备份和换机

只用 GitHub Actions 发布时，新电脑无需导入私钥。需要本地签名或重建 GitHub 环境密钥时，再导入备份。以下命令在 Windows 上的 PowerShell 7.2+ 中运行。请使用可信的脚本副本，密码只在本机窗口中输入。

1. 在原账户运行 `.\launcher\tools\export-signing-key.ps1`。两次输入至少 12 个字符的密码，脚本会验证能否解密和签名，再将加密的 PKCS#8 备份写到文档目录下的 `Dicebound Backups`。可加 `-Path` 选择新的 `.p8` 文件。已有文件不会被覆盖。
2. 把备份保存到另一台设备或离线介质，密码单独放在密码管理器里。不要把备份、原始密钥、密码或 `.dpapi` 文件放进仓库、发布附件或聊天。保留旧机密钥，直到新机验证完成。
3. 换机后，将下面的路径换成备份位置。只检查时用第一条，直接恢复用第二条。导入会验证签名能力和[启动器公钥指纹](tools/test-channel.sha256)，并用新机的 Windows 用户重新加密。相同密钥重复导入不会改写文件，已有不同密钥时会停止。

```powershell
.\launcher\tools\import-signing-key.ps1 -Path 'E:\Backup\dicebound-test.p8' -CheckOnly
.\launcher\tools\import-signing-key.ps1 -Path 'E:\Backup\dicebound-test.p8'
```

如需验证脚本，可执行 `.\launcher\tests\signing-transfer.ps1`。测试只在临时目录生成一次性密钥，覆盖导出、密码错误、文件损坏、指纹不符、空目录恢复、重复导入与拒绝覆盖。

## 开通 GitHub 更新

工作流 [Windows 测试版](../.github/workflows/launcher-test.yml) 只支持在 `MGO-Card-Game/Code-World` 的 `main` 手动触发。普通提交不会发版。

1. 将工作流和启动器源码合入默认分支。在 GitHub 中设置 `launcher-test` 环境，仅允许受信任的主分支发布。仓库需要允许 Actions 写入 Releases。固定频道需要允许替换附件。
2. 仅在首次配置且已授权 GitHub 发布时执行。确认 GitHub CLI 已登录并有管理此环境的权限，运行 `.\launcher\tools\register-key.ps1` 将同一发布私钥写入该环境的 `DICEBOUND_SIGNING_KEY` Secret。脚本要求环境仅允许名为 `main` 的分支，校验本机公钥指纹，并拒绝覆盖同名 Secret。日常发版和换机不用重复注册。能修改主分支工作流的人员可能使用发布密钥，请审查发版脚本和工作流变更。
3. 在 Actions 中选择「骰境登峰 · Windows 测试版」，输入比已发版本更大的三段版本号，例如 `0.1.0`，填写公告。首次可不勾选发布，使用临时密钥完成验证。要让玩家收到更新，勾选发布再运行。
4. 等待工作流成功后，从带版本号的预发布页面分享 `DiceboundLauncher.exe`。原有 Starter 会自动发现同一密钥签名的更高版本。启动器本身升级时需要重新分发 EXE。

发布的测试附件对公众开放。流程不会部署服务器。修改联机规则或协议后，请单独协调房间服版本，确认版本匹配后再通知联机玩家。

## 发布和恢复机制

- 以 `dicebound-test-vX.Y.Z` 为版本标签，先创建带附件的预发布，再更新固定预发布 `dicebound-test` 下的 `channel.json`。启动器使用固定 GitHub HTTPS 下载地址，不依赖 `latest` 或玩家令牌。保留旧版本附件，以便按版本修复。
- 频道清单用 RSA/SHA-256 签名，客户端持有公钥。私钥由 Windows DPAPI 按用户保护，位于 `%LOCALAPPDATA%\Dicebound\Signing\test-channel.dpapi`。换机请使用上面的加密备份。正式工作流会将发布密钥的公钥指纹与仓库记录进行比对。更换签名密钥需要重新分发启动器。清单签名与 Windows 可执行文件的 Authenticode 签名相互独立。
- 下载先写入独立版本目录，校验签名、文件名、大小和 SHA-256 后才原子替换 `active.txt`。更新失败时旧版仍可运行。若发行包有问题，可用更高的版本号重新发布已验证的游戏内容。
- 启动器和发布脚本均在 `godot/` 之外。以后发布 Steam 版时直接打包游戏本体、配置 `Dicebound.exe` 为启动入口，交给 Steam 管理更新。
