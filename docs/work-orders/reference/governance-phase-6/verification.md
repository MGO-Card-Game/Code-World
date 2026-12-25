# Phase 6 复测记录

2026-12-25 · [验收摘要与实拍](../../../archive/work-orders/governance-phase-6.md) · [工单索引](../../../godot-migration.md)

测试环境为 Windows、Godot 4.8 stable Steam `6b1d9928d`、OpenGL Compatibility。每个提交分别通过 `git archive` 生成干净的 `godot/` 和 `scripts/` 副本。桌面测试使用 Dummy 音频驱动和临时档案。原始截图和运行日志保存在本机 `builds/checks/gov6-b13886f-1225/`，仓库只收录下文链接的 13 张原帧。

| 副本 | 提交 | 用途 |
|---|---|---|
| before | `b13886f` | 本轮基线，含前序内容调整。先导入并运行单元、完整、本机旅程、多人、桌面、三包导出和像素检查 |
| after | `c7e97d0` | 最终产品代码，运行 A–D、三包导出、独立房间服回放与导出包回环 |
| proof | `bd7a12f` | 只改两份 UI 测试。再次独立导入，复跑单元、完整、本机旅程、多人、桌面矩阵、静音与双倍速、像素工具 |

`git diff c7e97d0 bd7a12f` 只含 `tests/ui/test_event_feedback.gd` 和 `tests/ui/test_forge_ui.gd`。导出清单不含测试文件。阶段开始前的旧指纹和模拟步数不能用作本轮比较。

## A · 自动回归

| 检查 | before | after | proof |
|---|---:|---:|---:|
| 单元 | 11,216 | 11,216 | 11,216 |
| 完整 headless | 17,955 | 18,271 | 18,272 |
| 带多人截图的完整检查 | 17,959 | 18,275 | 18,276 |
| 架构扫描 / 违规 | 169 / 0 | 172 / 0 | 172 / 0 |
| 本机双人旅程 | 12 | 12 | 12 |
| 多人模拟 | 6 | 6 | 6 |

上表单元和完整检查各次均为 0 失败、0 运行时错误、0 孤立节点。最终版按三档初始窗口分别单独跑四组桌面 UI。用例内按需切换尺寸，初始尺寸不能代表所有检查都固定在该尺寸。

| 初始窗口 | session | map | shop | battle |
|---|---:|---:|---:|---:|
| 960×540 | 1,749 | 2,146 | 1,413 | 1,781 |
| 1280×720 | 1,749 | 2,146 | 1,413 | 1,781 |
| 1920×1080 | 1,749 | 2,146 | 1,413 | 1,781 |

四组均通过。覆盖键盘、焦点、Esc、读屏标签、换席清理、房间重连、重复快照、暗牌、先后手、巨龙探爪和击中、生命保护、击倒、控制恢复和奖励确认。另跑本机调试 114 项、事件回环 16 场（8 场事件、4 场收藏家、4 场湖中女神）和商栈回环 4 场，含买方与旁观者。未实测第三方读屏软件的发音。

## B · 规则一致性与回环

本机棋盘另有 363 项检查。三份 `journeys.log` 按字节一致，共 33,485 步，1 席胜 5 局、2 席胜 7 局。种子按原顺序为 52、12、1、2、3、15、24、175、564、916、815621826、1829526068。

三轮多人各 404 项房主检查，共 29,576 次请求，接受 29,426 次。每轮 27 种超时阶段，808 个应变样本、941 个应保持样本。四类陷阱实际放置 270 次、触发 215 次。各局都完成全员登顶、关闭房间并匹配回放。

| 席数 | 种子 | 请求 / 接受 | 首位 | 最大包（字节） |
|---:|---:|---:|---|---:|
| 2 | 1 | 3,106 / 3,082 | player2 | 14,880 |
| 2 | 6 | 4,459 / 4,434 | player1 | 14,610 |
| 3 | 108 | 4,544 / 4,519 | player3 | 16,829 |
| 3 | 61 | 6,899 / 6,873 | player2 | 17,288 |
| 4 | 1829526068 | 6,261 / 6,236 | player1 | 18,171 |
| 4 | 5 | 4,307 / 4,282 | player4 | 17,683 |

本机日志、六份 JSONL 和汇总在三个副本逐文件相同，未剔除任何事件。

| 文件 | SHA-256 |
|---|---|
| journeys.log | `51142cd5ef743e39a1d82cc4df1a1de00465a6847a6278724f2dfc7bc1a76062` |
| simulation.json | `63d3d7dd99a297453a9b3ff9cfa77f17ed4984792c8da3b044708ef1d55ba585` |
| game-2-1.jsonl | `70a269f93826fb494bafd742c42a75f0595041dc09d4e30d2a0b97b137fb9e60` |
| game-2-6.jsonl | `aff78dc75a0624cace44747b427a7b4c5b898755e1784727cda46e82e9f4d153` |
| game-3-108.jsonl | `d0f3fc8e31b2cd5e1ce903198027189799e6891d8ea63e6ffded195eeb8a7b45` |
| game-3-61.jsonl | `d82b2c20a594ecbaf1ef6cd6cb91a26999ef578420bcd9660f2584431e544833` |
| game-4-1829526068.jsonl | `2af17ab366cdf0ff240735e19c9c0ec958b767c5bbd7d8038695cd6c3eef1205` |
| game-4-5.jsonl | `e001fdeac8a5cf005e158641f14633438f2ee0f7d880258e3d73101411fbe3f1` |

源码房间服和 Windows 验收包分别跑过双房 5 客户端、可见信息、重复与过期请求、重连、交易取消、桌面房主与访客、同骰和倍速。源码交易取消 30,049 ms、超时跳过 30,050 ms，验收包两项均为 30,084 ms。原席在第 2 回合收回，房主退出后访客仍在。

另用独立回环端口重放 2 席种子 6、3 席种子 108、4 席种子 1829526068，分别接受 4,434、4,519、6,236 次操作。三次均全员完赛、房间释放、无运行时错误。

## C · 贴图、导出和联机版本

| 检查 | 基线 | 最终 |
|---|---:|---:|
| 战斗与图标 | 51 / 51 | 51 / 51 |
| 地图、卷轴、奖励 | 27 / 27 | 27 / 27 |
| 精灵图 | 33 / 33 | 34 / 34 |
| 整个 assets 和默认清单，各一次 | 158 / 158 | 159 / 159 |
| Python 工具测试 | 10 | 12 |

全量及子集均无缺图。校验覆盖尺寸、透明度、图集格位、专类边距、留白和像素密度。新增反例覆盖六面骰重复格、漏格、尾部杂点、大尺寸非整倍像素和多面骰中央读数区。初版 24 px 图集有两点金线侵入中央 6×6 区域，调整了切面，校验条件未放宽。

实际运行 `check-export-isolation.ps1` 的 debug、release、保留脚本的 release 三种构建，后两种分别带和不带 `--dev-tools`，合计五项通过。按 `project-files.ps1` 的复制清单、实际 PCK 清单和 `problems` 数组核对。下表按基线 → 候选列出。

| 目标 | 源文件入选 | 逻辑资源 | PCK 文件 | PNG / WAV / Ogg |
|---|---:|---:|---:|---:|
| Windows 客户端 | 708 → 716 | 356 → 360 | 707 → 715 | 159 / 16 / 12 |
| Windows 房间服 | 118 → 118 | 60 → 60 | 121 → 121 | 0 / 0 / 0 |
| Linux 房间服 | 118 → 118 | 60 → 60 | 121 → 121 | 0 / 0 / 0 |

三份清单均无异常。客户端只多了 `summit_d6.png` 和 `pixel_sparks.gd`、`cast_ornament.gd`、`battle_impact.gd`。每份 PCK 通过独立进程挂载并调用 `RoomProtocol.versions()`。三包、三轮模拟和两版数据的独立计算均为协议 6，内容指纹未变。

| 按房间协议统一换行后的输入 | SHA-256 |
|---|---|
| rules_data.json | `3e582465b8183ffb318c94b59fbb7dab359d43ab3cd3ebcba1abaed7fddbc500` |
| content_catalog.json | `96d6d735480242e7118408f5c78f50bf85f866dc648240a71ac60479b6f8af53` |
| 两个十六进制摘要按上表顺序拼接后再次哈希 | `f317a63685e599b3ede793a7fb568042fb0a1d42c2a204afc6da163547ae6fa2` |

客户端挂载后逐图比对 8 张骰子 PNG。直接比较 RGBA 时，导入器只改写了透明度为零的边缘 RGB。新六面骰有 3,928 个这类像素，多面骰 2,836 个，六个小图标各 12 个。每张图的透明度和全部可见像素都与源文件一致。按导入设置对源图在内存中执行 `Image.fix_alpha_edges()` 后，八份 RGBA 原始字节也全部相等。两个房间服均加载不到这 8 张贴图和 3 个新增 UI 脚本。没有把测试入口带入包内。

本机验收包分别用随包 `.sha256` 复核。以下哈希仅标识这次产物。客户端默认地址为本机回环，没有覆盖发行包。

| 验收产物 | SHA-256 |
|---|---|
| Dicebound-WindowsClient-x64.zip | `d111a01cdfbd3c4ad9704067fb5bc0110eeef9a0e5e732f588d1e19c74f10f4b` |
| Dicebound-WindowsServer-x64.zip | `592c34a21feaebfa6ac30b9c3e51d6dee93a00810b5afb781f2f3bb4871bbef5` |
| Dicebound-LinuxServer-x64.tar.gz | `d357b23d263130caecc77f295fac094fa9ebe0ca31c2d2f9b8b681d9e5c6fea5` |

## D · 桌面画面

普通、静音、双倍速均跑过种子 108 的开局、首战、战报、领奖、最小化及恢复，并覆盖种子 175 的走格与地道。F11 从 960×540 切换到 2560×1440 全屏，对应 1280×720 画布，再回到 960×540。窗口专项按日志和断言验收，没有截图。

| 桌面模式 | 检查数或结果 | 基线同名帧 / 最终帧 | 有像素变化的同名帧 |
|---|---:|---:|---:|
| 普通 | 通过 | 29 / 29 | 22 |
| 静音 | 通过 | 29 / 29 | 22 |
| 双倍速 | 通过 | 29 / 29 | 22 |
| 卷轴 | 249 | 14 / 15 | 14 |
| 战斗交互 | 149 | 42 / 42 | 30 |
| 巨型首领，双倍速 | 373 | 90 / 93 | 81 |
| 商栈 | 794 | 27 / 27 | 2 |
| 手牌 | 165 | 48 / 48 | 6 |
| 地图事件 | 727 | 89 / 89 | 30 |
| 战利品 | 365 | 23 / 23 | 4 |
| 反馈专项 | 120 | 0 / 18 | 新增 |
| 铁匠铺 | 58 | 0 / 6 | 新增 |

共 448 帧，基线 420 帧均找到同名同尺寸的结果，233 帧有 RGB 差异。新增 28 帧。逐帧比较保留了房间码、材质和采样时刻的差别，差异数量不代表缺陷数。另有 9 个专项的静音复测共 361 帧，360 帧逐像素一致。唯一差异位于 `target.png` 的房间码区域 `[448, 52, 511, 64)`。反馈专项再跑双倍速 123 项、18 帧，与 1× 对应帧的差异都只在右上角 42×28 倍速控件内。合计检查了 827 张演出截图，另有联机捕获的 4 张房间图。

[两类骰子](dice.png) · [24 px 高点数](tiny.png) · [旧抵消](old.png) · [新抵消](absorb.png) · [格挡](guard.png) · [治疗](heal.png) · [任意门](map.png) · [三连打](batch.png) · [陷阱](trap.png) · [巨龙](claw.png) · [铭刻](forge.png) · [战利品](loot.png) · [登顶](crown.png)

## 失败、定位及复测

1. 新开放的 `--forge --muted` 初测在 `test_forge_ui.gd` 访问空声部的 `latest.stream`，底层场景报 1 个运行时错误。最终版改用既有的 `_cue_matches`，有声时保留 FORGE 素材和余额 160 的要求，增加当前事件编号、拍点和铭刻状态。静音时要求同一拍已到、音效处于静音、无在播声部且 `latest == null`。普通强化另查没有铭刻或觉醒。新增截图将 1.60 秒拆成 0.46 和 1.14 秒，无截图路径仍一次推进 1.60 秒。两种模式各 58 项通过。未删除用例、替换种子或调整规则预期。
2. 早期治疗测试构造的角色生命与事件不同，截图暴露了 20 和 17 的差别。已修正测试快照，并在三档窗口核对实际显示 17、飘字 +3。没有修改结算。
3. 额外的独立混音测试曾与桌面截图并行，静音启动后恢复音效的后四段拟音无声。临时观察脚本在 8,474 ms 记录到实际失焦，`mute_unfocused` 生效，后续拍点仍到达。相同入口单独执行时无此失焦。保持原测试、原阈值和失焦设置，串行重跑普通及静音各两轮，四次各 28 项全部通过。复测混音时请勿同时启动其他桌面窗口。没有改动音频代码。

## 文件与职责

以下是 `b13886f..bd7a12f` 的全部 52 个文件。下表的 UI 路径从 [godot/scripts/client/ui](../../../../godot/scripts/client/ui/) 起算。三个新增产品脚本和一个新增测试各带同名 `.uid`。Git 中没有悬空的 UID、PNG 或导入描述。

| 路径 | 文件 | 作用 |
|---|---|---|
| godot/assets/sprites/ | d1.png 至 d6.png、d20.png、summit_d6.png、summit_d6.png.import | 两种造型，原生档位与小图标 |
| godot/scripts/client/app/ | overlay_coordinator.gd | 传递队列进度 |
| UI/art/ | pixel_sprites.gd、ui_theme.gd、pixel_sparks.gd 及 .uid、journey_art.gd、victory_art.gd | 取图与缓存、色板、纯绘制、皇冠和胜利光点 |
| UI/common/ | roll_face.gd、scroll_card.gd | 真实上限、读数、鬼牌明牌标记 |
| UI/effects/ | scroll_cast.gd、cast_ornament.gd 及 .uid、target_cast.gd | 亮牌路径、类别、品质、公开指向 |
| UI/battle/ | battle_combatant.gd、battle_impact.gd 及 .uid、battle_journal.gd、battle_panel.gd、combatant_pose.gd | 以公开战报区分结算、受击和首领动作 |
| UI/board/ | map_trail.gd、mountain_board.gd、roster_cards.gd、roster_panel.gd | 传送、陷阱、治疗、金币和成交 |
| UI/map_event/ | map_event_overlay.gd | 普通骰按钮 |
| UI/overlays/ | outcome_overlay.gd、outcome_view.gd、pve_reward_view.gd、victory_reward_row.gd | 结算与战利品动效 |
| UI/shop/ | forge_stage.gd、shop_scenery.gd | 强化、铭刻、支付、回收、治疗 |
| godot/tests/ | run_tests.gd、integration/run_presentation_smoke.gd | 原入口加专项 |
| godot/tests/ui/ | test_art_integrity.gd、test_battle_controls.gd、test_battle_presentation.gd、test_battle_pve.gd、test_event_feedback.gd 及 .uid、test_forge_ui.gd、test_giant_battles.gd、test_scroll_cast.gd | 贴图、表现、隐私和截图 |
| scripts/art/ | pixel_specs.py、test_pixelize_asset.py | 两套图集规格与反例 |

产品层新增 3 个脚本，共 359 行。纯绘制 `pixel_sparks.gd` 为 50 行，分类纹章 `cast_ornament.gd` 为 142 行，冲击 `battle_impact.gd` 为 167 行。此次没有删除既有素材或玩法代码。

| 文件与函数 | 脚本行数 | 函数行数 |
|---|---:|---:|
| roll_face.gd · _draw | 85 → 89 | 17 → 17 |
| scroll_cast.gd · _draw | 291 → 309 | 14 → 19 |
| battle_panel.gd · animate | 639 → 643 | 68 → 66 |
| mountain_board.gd · animate | 658 → 666 | 28 → 33 |
| outcome_overlay.gd · _draw | 406 → 438 | 5 → 5 |

按 UTF-8 文本拆行，函数从声明到下一段顶层代码前的最后一个非空行。另更新 `docs/godot-migration.md`、`docs/work-orders/governance-stage-0.md`、`docs/work-orders/wo23-scroll-cast.md`、`godot/README.md`，增加 [Phase 6 总结](../../../archive/work-orders/governance-phase-6.md)、本记录及 13 张截图。

## 复测命令

运行前指定 Godot 4.8 可执行文件及可用的导出模板，Python 环境需有 Pillow。在仓库根目录为每个版本分别执行归档步骤。Windows 实测以隐藏进程运行，通过 `--log-file` 验证退出码、成功标记、运行错误及孤立节点。下列命令省去日志重定向。旧版不含新专项。

```powershell
$engine = $env:GODOT_BIN
$ref = 'bd7a12f'
$out = (New-Item -ItemType Directory -Path "builds/checks/phase6-$ref").FullName
$src = (New-Item -ItemType Directory -Path "$out/src").FullName
git archive --format=tar $ref godot scripts | tar -xf - -C $src
Set-Location $src
& $engine --headless --path godot --import
& $engine --headless --path godot --script res://tests/unit/run_unit_tests.gd
& $engine --headless --path godot --script res://tests/run_tests.gd
foreach ($case in 'local_debug_smoke','event_room','shop_room') {
    & $engine --headless --path godot --script "res://tests/integration/run_$case.gd"
}
& $engine --headless --path godot --script res://tests/integration/run_local_journey_smoke.gd -- --journeys
& ./scripts/verify/check-multiplayer.ps1 -Godot $engine -OutputDirectory "$out/multi" -Capture
& ./scripts/verify/check-room.ps1 -Godot $engine -ReplayDirectory "$out/multi"
& ./scripts/verify/check-export-isolation.ps1 -Godot $engine -OutputDirectory "$out/isolation"
& ./scripts/build/build-room.ps1 -Godot $engine -Target All -OutputDirectory "$out/packages" -ServerUrl ws://127.0.0.1:8787
Expand-Archive -LiteralPath "$out/packages/Dicebound-WindowsClient-x64.zip" -DestinationPath "$out/client"
Expand-Archive -LiteralPath "$out/packages/Dicebound-WindowsServer-x64.zip" -DestinationPath "$out/server"
& ./scripts/verify/check-room.ps1 -Godot $engine -ServerExe "$out/server/DiceboundServer.exe" -ClientPack "$out/client/Dicebound.pck"
foreach ($size in '960x540','1280x720','1920x1080') {
    foreach ($group in 'session','map','shop','battle') {
        & $engine --path godot --resolution $size --audio-driver Dummy --script res://tests/run_tests.gd -- "--ui=$group"
    }
}
$base = @('--path','godot','--resolution','960x540','--audio-driver','Dummy')
$entry = 'res://tests/integration/run_presentation_smoke.gd'
foreach ($mode in 'normal','muted','double-speed','window-fit') {
    $flags = @("--captures=$out/captures/$mode")
    if ($mode -ne 'normal') { $flags += "--$mode" }
    & $engine @base --script $entry -- @flags
}
foreach ($case in 'feedback','forge','scroll-casts','battle-controls','giant-battles','shops','pve-rewards','hands','map-events') {
    foreach ($suffix in '','-muted') {
        $flags = @("--$case","--captures=$out/captures/$case$suffix")
        if ($case -eq 'giant-battles') { $flags += '--double-speed' }
        if ($suffix) { $flags += '--muted' }
        & $engine @base --fixed-fps 60 --script $entry -- @flags
    }
}
& $engine @base --fixed-fps 60 --script $entry -- --feedback --double-speed "--captures=$out/captures/feedback-double"
$audio = 'res://tests/integration/run_audio_smoke.gd'
& $engine @base --script $audio
& $engine @base --script $audio -- --muted
python -B scripts/art/pixelize_asset.py check godot/assets/battle godot/assets/icons
python -B scripts/art/pixelize_asset.py check godot/assets/map godot/assets/scrolls godot/assets/rewards
python -B scripts/art/pixelize_asset.py check godot/assets/sprites
python -B scripts/art/pixelize_asset.py check godot/assets
python -B scripts/art/pixelize_asset.py check
python -B -m unittest discover -s scripts/art -v
```
