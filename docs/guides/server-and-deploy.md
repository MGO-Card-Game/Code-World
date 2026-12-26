# Godot 独立房间服

公网 `wss://212.129.221.32:8787` 运行 Godot 4.8 Linux x86_64 独立服。Windows 测试客户端默认直连。玩家无需安装 Godot 或 Steam。原网页入口已停用。[2026-12-13 上线记录与包校验值](#2026-12-13-上线记录)

## 和朋友开一局

1. 两人各自解压同一个 `Dicebound-WindowsClient-x64.zip`，保留全部文件。运行 `Dicebound.exe`，它会读取同目录的 `Dicebound.pck`。
2. 点「修改」填昵称。房主可以选 2–4 人上限，点「创建远征队」，把等待页的五位邀请码发给朋友。
3. 朋友点「凭邀请码加入」，输入房间码，点「加入」。至少两人入座且所有已入座玩家在线，房主就能点「开始登山」，不必等到满员。
4. 短暂掉线时保留窗口，客户端会自动重连。进程已关时，用原电脑、原配置档和房间码重新加入。对局中主动离开会保留原席和进度。登顶后可以离开或观战，包括房主。

同一台电脑开两份客户端时，分别运行 `.\Dicebound.exe -- --profile=p1` 和 `.\Dicebound.exe -- --profile=p2`。昵称可以更改。身份保存在各自的 `user://dicebound_identity*.cfg`，不要分享配置档。发给朋友只需客户端 ZIP。

| 现象 | 处理 |
|---|---|
| 提示该账号已在房间中 | 同机多开时使用不同的 profile。断线重开时先等服务器确认旧连接已断开。 |
| 房间码无效、房间不存在 | 检查五位邀请码、双方所用版本和服务器。两人应使用同一发布包，检查有无 `DICEBOUND_SERVER_URL` 环境变量覆盖。 |
| 提示协议或内容不同 | 两端一起更新到匹配服务器的客户端，保留同一版 EXE 和 PCK。 |
| 连接超时或证书错误 | 检查电脑时间、网络能否访问 TCP 8787 和服务状态。使用带正确公钥证书的客户端，无需安装系统证书。 |

## 如何维护

服务入口是 [room_server.tscn](../../godot/scenes/room_server.tscn) 和 [server_main.gd](../../godot/scripts/server/server_main.gd)。[WebSocket 传输](../../godot/scripts/server/websocket_server.gd)处理 TCP、TLS、心跳、队列和速率限制。[房间目录](../../godot/scripts/server/room_registry.gd)管理五位邀请码、连接与玩家令牌摘要。[RoomHost](../../godot/scripts/server/room_host.gd) 绑定座位、检查动作、执行 [Godot 规则](../../godot/scripts/shared/session/local_game.gd)，再通过[协议](../../godot/scripts/shared/net/room_protocol.gd)分别发给每一席。当前源码使用协议版本 6，客户端和房间服需要同步更新。所有席位都能看到玩家手牌、商栈货架上的卷轴、已发出的交易报价、PvE 战后三张候选和已确认的领奖结果。未揭晓的战斗选牌和待整理的清单按席位处理。

- [战后奖励](../archive/work-orders/wo37-pve-scroll-rewards.md)的选牌、跳过、装备取舍和继续动作都需要本场的 `rewardId`。房间服仅接受领奖席操作，回座恢复同一份奖励。断线超时会保留已选牌，跳过待选基础牌，放弃待处理的新装备，再按原规则整理手牌、处理首领成长。
- 开局由房主发起。进入对局后禁止联机重开。随机种子、完整状态与回放只保留在服务器。游戏行动请求携带局号、版本号和连续请求号，重复发送只返回结果。协议握手会比对版本及两份 JSON 的内容指纹。
- 房主开局时通过 `startGame.fastPlayback` 指定初始倍速。对局中由入座顺序里首位在线且未登顶的玩家发送 `setPlaybackSpeed`，当前控制者记为 `hostSeat`。房间服单独广播 `playbackSpeed`，保持行动版本和请求号不变。每份对局快照都带有 `room.fastPlayback`，供回座时恢复。
- 等待室中来客断线 30 秒释放席位，房主断线 30 秒会关闭等待室。对局中未登顶席位有 30 秒宽限期，仍有其他未登顶玩家在线时，超时按[当前阶段](../../godot/scripts/shared/rules/disconnect_policy.gd)处理。原成员仍可回座，不撤销已经结算的动作。
- 每席快照带有 `finishOrder`，按登顶顺序保留所有已完成席位。全体未登顶者离线时暂停推进，若交接回合时无可行动席则进入 `waitingForPlayers`，回座时再启动下一回合。
- 最后一人登顶后，服务器发送 `status=finished` 的最终 `roomState`，并释放邀请码和连接绑定。客户端保留榜单并停止重连。异常关闭和空闲回收仍使用 `roomClosed`。
- 房间仅存在内存中，重启会清空。开局后全员断线保留 10 分钟，有人在线但 2 小时无操作会回收。服务器上限为 64 个房间、256 条连接。单条请求最大 64 KiB，每个连接每秒补充 12 次请求额度，最多积存 32 次。这些是配置上限，未做满载容量承诺。
- 公网只开放多人房间。离线同屏独立运行，开发版的本机调试仅限本机双人。Steam 接入仍暂缓。

## 在 Windows 上构建与复测

在仓库根目录用 PowerShell 运行。准备 Godot 及匹配的 Windows Desktop、Linux 导出模板。既有上线记录使用 4.8，WO24 本机验证使用 4.7.2。以下命令假定 `godot` 在 PATH 中。使用绝对路径时，PowerShell 脚本可通过 `-Godot` 或 `GODOT_BIN` 指定引擎。引擎目录应含 `LICENSE.txt` 和 `COPYRIGHT.txt`。首次检出时先导入工程，日常导出脚本会生成隔离副本。

```powershell
godot --headless --path godot --import
godot --headless --path godot --script res://tests/run_tests.gd
.\scripts\verify\check-room.ps1
.\scripts\build\build-room.ps1 -Target All
```

[构建脚本](../../scripts/build/build-room.ps1)支持单独指定 `LinuxServer`、`WindowsServer` 或 `WindowsClient`，默认写入仓库下的 `builds/` 目录，产物不提交到 Git，每个包旁有 `.sha256`。可用 `-OutputDirectory` 保留不同批次。服务端只打包规则、数据和网络所需文件，独立启动，不包含主界面、测试、调试面板和私钥。客户端包含图像、字体和许可。平台说明见 [Godot 专用服务器导出](https://docs.godotengine.org/en/stable/tutorials/export/exporting_for_dedicated_servers.html)。

```powershell
Expand-Archive .\builds\Dicebound-WindowsServer-x64.zip .\builds\test-server -Force
Expand-Archive .\builds\Dicebound-WindowsClient-x64.zip .\builds\test-client -Force
.\scripts\verify\check-room.ps1 -ServerExe .\builds\test-server\DiceboundServer.exe -ClientPack .\builds\test-client\Dicebound.pck
```

[联机检查](../../scripts/verify/check-room.ps1)只在回环地址随机端口运行。默认测试五客户端双房间、三人报价与还价、赠送、重复确认、双进程界面操作和真实掉线超时。回合和赠送分别等待 30 秒。传入 PCK 时由测试引擎加载发布资源，测试脚本保留在包外。加 `-SkipTimeout` 可快速检查。要再做完整对局对照，可先用 `.\scripts\verify\check-multiplayer.ps1 -OutputDirectory builds\reference` 生成参考轨迹，再用 `.\scripts\verify\check-room.ps1 -ReplayDirectory builds\reference`。[Godot 模拟](../../godot/tests/integration/run_multiplayer_sim.gd)生成轨迹，重放会启动只监听回环地址的测试服务，固定的种子由测试注入。

源码客户端默认连 `ws://127.0.0.1:8787`。手动开服和双客户端的命令见[联调说明](../../godot/README.md#启动与双人联调)。使用源码连公网可运行 `godot --path godot -- --server=wss://212.129.221.32:8787`。发布包默认地址取自 [project.godot](../../godot/project.godot) 中的 `network/dicebound/pinned_url`。可在构建时用 `-ServerUrl` 覆盖，运行时 `--server=` 优先于环境变量和包内设置。

## 检查与更新现有服务器

Linux 服务为 `dicebound-room@current`，由 [systemd](../../ops/room/dicebound-room%40.service) 以动态用户运行，已启用开机启动和失败重启。程序目录为 `/opt/dicebound-room/releases/<压缩包 SHA256>/`，`current` 指向正在使用的版本。下面第一条命令只读，查询当前进程和实际 WSS 握手，健康响应只含版本与房间、在线席位数量。原来的 HTTP `/healthz` 仅用于 Web 版。

```powershell
.\scripts\build\deploy-room.ps1 -Action Status
ssh ubuntu@212.129.221.32 "sudo journalctl -u dicebound-room@current -n 50 --no-pager"
```

后续更新用 [deploy-room.ps1](../../scripts/build/deploy-room.ps1)，需要已信任的 SSH 主机、已配置的登录方式和服务器上的 sudo 权限。保留要发布的一批压缩包和对应校验文件。构建时如果指定了输出目录，后续 Stage 和 Activate 也要用相同的 `-OutputDirectory`。

1. 先完成本机复测。运行 `.\scripts\build\deploy-room.ps1 -Action Stage`，把服务端包、公钥证书和部署脚本上传到服务器。它会比对 SHA-256、证书和候选服务的协议版本。候选进程只监听服务器的 `127.0.0.1:18787`。
2. 如需联调候选版本，在一个终端保持 `ssh -N -L 127.0.0.1:18787:127.0.0.1:18787 ubuntu@212.129.221.32`。另一终端运行 `godot --headless --path godot --script res://tests/integration/run_dedicated_smoke.gd -- --server=wss://127.0.0.1:18787 --trusted-cert=res://data/room_server.pem`。完成后关闭隧道。
3. 确认准备上线时运行 `.\scripts\build\deploy-room.ps1 -Action Activate`。脚本核对候选包哈希，并间隔 3 秒检查两次当前服务。存在房间或在线席位就退出，断线保留的房间也会阻止切换。启动失败会尝试恢复前一版。对当前版本重复执行会检查健康状态并保留运行进程。
4. 再运行 `.\scripts\build\deploy-room.ps1 -Action Status` 并用客户端开一局。要恢复上一版 Godot，可用保留的上一版包重新走 Stage 和 Activate。玩家也需使用与该版协议和内容匹配的客户端。

### 证书

[客户端](../../godot/scripts/shared/net/room_tls.gd)仅对配置的公网端点自动加载 [room_server.pem](../../godot/data/room_server.pem)，按 `dicebound-room.invalid` 验证身份。私钥留在服务器 `/etc/dicebound-room/server.key`，由 systemd 凭据传入，禁止打进客户端或放入仓库。其他 WSS 地址默认走系统信任链。参见 [Godot TLSOptions](https://docs.godotengine.org/en/stable/classes/class_tlsoptions.html)。

本次证书到期时间为 **2029-12-11 12:07:44 UTC**。在到期前安排维护窗口，预先生成新证书和密钥，使用新的公钥证书构建并测试对应客户端，再协调切换两端。保留旧证书、密钥和配套客户端以便回退。首次准备新主机可在主机上运行 [prepare.sh](../../ops/room/prepare.sh)，它不会覆盖已有密钥。现有上线脚本针对本机已有部署或已备份的旧 Web 服务。

### 历史运维记录与恢复原 Web 服务

旧 Docker 容器 `code-world` 已停止并保留。2026-12-12 的回滚目录为 `/var/backups/dicebound-room/web-20261212T121209Z/`，`last-web` 指向该目录。包内有原镜像、镜像 ID、Compose 配置、回滚脚本和校验清单。仅在决定恢复原网页和 TypeScript 房间服时执行以下命令，它会停止并禁用公网 Godot 服务。

```powershell
ssh ubuntu@212.129.221.32 "sudo /var/backups/dicebound-room/last-web/rollback-web.sh"
```

[回滚脚本](../../ops/room/rollback-web.sh)先校验备份、核对原容器镜像，检测到仍有 Godot 房间或玩家时中止。容器不存在时从备份恢复。恢复后检查旧 Web 的 `/healthz`。主仓已停用旧网页发布入口。备份与回滚脚本只用于历史服务恢复。

## 2026-12-13 上线记录

### 05:24（UTC+8）交易、转盘和结算

从 `06e7a34` 导出三个发布包，保存在 `builds/releases/06e7a34/`。已同步 `builds/` 下的压缩包、校验文件和解压的 Windows 客户端。沿用协议 1、内容指纹和公钥证书。新版房间服在终局发送各席击败的怪物总数，包含首领。新版客户端连接旧服时显示精英与首领战绩。

| 包 | 字节 | SHA-256 |
|---|---:|---|
| Dicebound-WindowsClient-x64.zip | 43,331,574 | `cbf79e1962074cc904cd64eb5cf88a36ecfbf3f99da53315df6d62984ac59ace` |
| Dicebound-LinuxServer-x64.tar.gz | 30,611,709 | `7f0ece039f2da9b2ff838970167ed2f1561297bfa94552252caaaa614b8ad4b4` |
| Dicebound-WindowsServer-x64.zip | 38,976,768 | `2b348011c12f9179465062b56c0dd8dc89eefa677d566777eac69c242e82aaab` |

- Windows 导出服和 Linux 候选服都通过了五客户端双房间、重连和真实 30 秒断线超时检查。掉线席位只跳过一回合，随后能回到原席。
- 切换前间隔 3 秒两次检查公网服务，均为 0 个房间、0 名玩家。切换后检查了 WSS 健康响应，线上可执行文件和 PCK 的 SHA-256 均与 Linux 包内文件一致。候选进程已停止。上一版保存在 `builds/releases/2baf156/`，可按上文的 Stage 和 Activate 步骤回滚。
- 两轮双进程公网验证均使用新版客户端 PCK 的默认地址，分别覆盖房主和来客先掷。双方看到的首掷一致，经菜单离房后都返回大厅，服务报告 0 个房间、0 名玩家。

### 04:42（UTC+8）地图事件和商店

从已推送的 `2baf156` 导出 Windows 客户端、Windows 服务端和 Linux 服务端，包含[地图事件](../archive/work-orders/wo18-map-event-ui.md)、[商店和统一局内菜单](../archive/work-orders/wo19-shop-ui.md)。本次沿用协议 1、原内容指纹和公钥证书。三个压缩包及配套的 `.sha256` 文件保存在构建机的 `builds/releases/2baf156/`，并更新了 `builds/` 下的同名文件。

| 包 | 字节 | SHA-256 |
|---|---:|---|
| Dicebound-WindowsClient-x64.zip | 43,284,252 | `dda21aa1672c3ca9ef5b7fb64f1bc6ed2faa87a119c71aa27dfba2b9646e22f4` |
| Dicebound-LinuxServer-x64.tar.gz | 30,611,090 | `749f11b06a1ba1cbf3d5beceb109eb9de2701d485bb5c4074119ad65e46e23e3` |
| Dicebound-WindowsServer-x64.zip | 38,976,310 | `f73803cac6308c952bbfeedfef76a58462696221b52f95c2a67b736ebd3359ba` |

- **上线前**　Windows 导出服和 Linux 候选服均通过五客户端双房间检查，覆盖重连、重复请求、重开和首掷。真实断线宽限期结束后均只推进一回合，原席能重新入座。
- **切换**　间隔 3 秒连续两次确认原服务有 0 个房间、0 名玩家。04:42（UTC+8）切换到新版，健康检查通过，线上可执行文件和 PCK 的 SHA-256 与 Linux 包一致，候选进程已停止。上版文件保留在构建机的 `builds/releases/20261212-6d858681/`，可按上文的 Stage 和 Activate 流程恢复。
- **公网复测**　在同一台 Windows 电脑上用两个独立 Godot 进程加载新版客户端 PCK，使用默认公网地址。分别验证房主和客人先掷，双方结果一致。房主通过「菜单 → 离开房间」退出后两端均回到大厅。首次联调发现脚本直接断开连接会遗漏主场景的动画清理，已将[包外联调脚本](../../godot/tests/integration/run_desktop_pair.gd)改为点击实际按钮并检查退出状态。

## 2026-12-12 上线记录

在 `1abc5c2` 上的工作区使用 Godot 4.8 stable 构建。切换前检查了旧服务健康响应、容器网络和宿主机 TCP 连接，间隔 3 秒连续两次均为 0 房间、0 连接。20:18（UTC+8）完成 8787 切换。镜像压缩包已校验，未在生产机实际执行回滚演练。

| 包 | 字节 | SHA-256 |
|---|---:|---|
| Dicebound-WindowsClient-x64.zip | 40,467,411 | `05d7393f4435d10d6a270ee4e0bdd19272fb44e8ac831f17b92894dcd1ef65b1` |
| Dicebound-LinuxServer-x64.tar.gz | 30,610,655 | `6d8586818a0416d4a8e560e28b57d7c92424736f7b284d6b46e79e1667dc1ea4` |
| Dicebound-WindowsServer-x64.zip | 38,975,791 | `6e8a2a47532d08cd08004b3582ee0073683c6c7c5fe5e1bfb50d28936c65a29b` |

| 检查范围 | 实测结果 |
|---|---|
| 公网 8787 | 从同一台 Windows 电脑用两个独立 Godot 进程加载发布包 PCK，分别点击建房和加入、校验房主开局权限并完成首掷。局号、版本和骰子事件一致，关闭后返回大厅。另用五客户端同时开两个房间，验证隔离、重复请求、拒绝越权、双方重连、重开和新局首掷。 |
| 实际超时 | Linux 候选版本与 Windows 导出服务端都在 30 秒宽限期后只推进一次，原成员可回原席。 |
| 本机 TCP 整局 | 2、3、4 席各 1 局，共 5,198 次请求，4,830 次接受，368 次拒绝。每步完整状态和各席视图匹配参考摘要，三局都完成胜利、重开和下一手。 |
| 本机回归 | Godot 2,197 项检查通过。WO16 另跑 6 局和 25 个阶段共 1,424 个断线样本。旧 TypeScript 服务的双端和单人双席测试在本地通过。 |

2026-12-14 更新见 [WO24](../archive/work-orders/wo24-archive-web-and-pure-godot.md)。两份内容数据已由 Godot 工程直接维护，主仓构建和全部回归均可独立运行。
