# Phase 5 复测记录

[验收结论与回退](../../../archive/work-orders/governance-phase-5.md) · [原始审计](../governance-stage-0/experience.md#音频诊断与接入计划) · [短音清单](../../wo15.5-audio-plan.md#现有声音怎么用) · [复测命令](#复测命令) · [实际文件](#实际文件)

2026-12-24，Windows x64，PowerShell 7.7.0，Godot `4.7.2.stable.steam.ed1daf0bf`，官方 4.7.2 模板，桌面用 OpenGL Compatibility 和 Dummy 音频驱动，Python 3.12.7，Pillow 10.4.0。两版分别从 Git 归档导入，不复用工作区缓存。基线 `1858725bd7e65bd6aa534c98d95bc28a1a54e446`，程序和测试候选 `fb1556e9422b45418adeae26eb6d042b2849e6aa`。`c2aa735` 仅同步说明和命令。

## A · 范围和回归

| 入口 | 基线 | 候选 |
|---|---:|---:|
| 架构文件 / 违规 | 166 / 0 | 169 / 0 |
| 单元 | 11,074 | 11,214 |
| 完整，headless | 17,759 | 17,940 |
| 完整，有图形并采集多人图 | 17,763 | 17,944 |
| session / map / shop / battle，每档初始窗口 | 1,671 / 2,017 / 1,411 / 1,619 | 1,703 / 2,017 / 1,412 / 1,627 |

每组单独启动。检查均通过，0 失败、0 运行错误、0 孤立节点。分组与完整入口重叠，不能相加。另有本机调试 114 项、地图事件 16 组、商栈 4 组。架构反例覆盖在界面中直接建立内置播放器、使用 AudioServer、加载音源和在界面场景中放置音频节点。

产品新增 3 个脚本，测试新增 3 个脚本，均附对应 UID。两份归档分别检查 423 和 429 个不重复的 UID，脚本、导入描述及其源文件均配对。场景仍为 5 个，PNG 仍为 158 张。逐文件比对归档，程序与测试差异只在客户端 20 项与测试 23 项，包含新增的 6 个 UID。规则、网络、场景、素材、发行脚本与测试种子均未改动。

## 触发与混音

[队列](../../../../godot/scripts/client/playback/event_queue.gd)的顺序和原有时长不变。自然结束时通知[拍点逻辑](../../../../godot/scripts/client/playback/event_beats.gd)，跳过及清空队列不触发结束回调。按 ID 和已走过的进度区间去重，步号只增加。长帧至多带入刚结束的一个动作，越过末尾超过 120 ms 的不补。没有样本时仍核对语义信号，只有实际起播才计入短音池记录。

| 检查 | 可复核的结果 |
|---|---|
| 移动骰、龙爪 | 1×、2× 各在揭晓前 1 ms 和揭晓瞬间检查。移动骰 224 / 112 ms，落爪 140 / 70 ms。探爪无重击。无公开技能来源沿用普通命中。 |
| 走格 | 1× 和 2× 后退三格都只触发步号 1、2、3。原报 8 步、被门拦到第 4 步的样例，长帧保留 1、4。传送无步声。真实踩中陷阱的用例触发起滚、落定、终点步号 2 和 `trapSnap`，最后实际起播的是落骰。 |
| 战斗 | 真实结算的攻低于防、攻防相等均为格挡。岩心甲使原本可造成伤害的一击降到零时为抵消。伤害额外增加、减半和保留 1 点生命按正伤播放。里·鬼切取实际抵扣，反伤与下一轮不借用旧攻防。 |
| 锻造与轮盘 | 2,500 ms 的进化回执在 900 ms 落锤，1,500 ms 揭晓。2,200 ms 的轮盘在 1,804 ms 停针。重复广播不补拍，余额与进度保持原样。 |
| 成交与奖励 | 含多件零时长转移的交易只触发一次。商栈买入治疗不叠加第二次治疗提示。售牌、回收、开箱与同批入账分别核对。拒绝、满血、战败位移无误报。只有真正全员登顶才使用终局拍点。 |
| 六个声部 | 落定的播放对象保留时可开始命中。满池优先替换更低优先级中最早的声音，同类发牌上限四路。检查重新利用的声部重设音高和增益。暂停、重开、离房、静音及回座清掉旧状态或冻结尾音。 |
| 龙爪压低 | 仅在正伤实际起播时把当前战斗音乐压低 3 dB，120 ms 时已开始恢复，250 ms 时恢复原值。相邻重击不累加。总线、音高和播放对象保持不变，暂停和重置立即清除压低。 |
| 私有信息 | 联机只提醒当前行动席，本机双人按交接提醒。PvP 双方私下选牌、切席和重发都没有选择提示，旁观者不播放私人胜负。轮到其他旅者补牌时，正面出现前不提示品质。 |

### 原检查如何迁移

| 旧检查 | 新检查以及保持的行为 |
|---|---|
| 单播放器的 `stream`、`_played_id` 和 `get_stream_playback()` | 读取实际声部的样本、事件编号、语义及播放对象，重复广播前后仍比较同一个播放对象。命中、落骰、锻造、展卷、胜负、换手的时点与目标不变。 |
| 跳过致命伤后单播放器停止且仍指向 `IMPACT` | 跳过前核对实际命中样本，记录后续启动信号。跳过和再广播后，六路均停止、最后声部指针为空、没有新增胜利声或重播。 |
| 完全减免时播放器指向 `BLOCK` | 保留原样本、战报“未受伤害”和生命不变。另核对语义 `zero`，禁止把无成对攻防的零伤当作格挡或重击。 |
| 发牌组件的 `_slide`、`_chime` 及 `muted` | 改看实际发牌声部的 ID、步号、音高、增益以及总线开关。跳过后六路均停止。开局手牌顺序、单抽正面、旁观可见时机及原有采样终点不变。 |
| 单个事件播放器的线性音量 0 / 1 | 核对分轨开关、全部声部的总线以及真实峰值。旧档启动先验证静音，再打开音效验证实际播放，最后恢复旧偏好。原始设定、快捷开关和返回位置断言均保留。 |
| 静音时也尝试取单播放器 | 桌面专项的两种模式都检查相同事件和拍点。开启时还需对应样本与真实声部，静音时要求没有声部启动。首战原有 12 个必响事件和阈值未变。 |

**复查中的一次失败。** 新增切速测试最初预期第 5 张滑牌是切速后的第一声，实际先收到第 2 张 R 牌的亮牌。种子 108 的原有公式为第 2 张在 300 + 150 + 390 + 56 = 896 ms 翻面，第 5 张在 300 + 4 × 150 = 900 ms 滑出。新断言依次核对两拍，音高 1.0 / 1.08，亮牌 −17 dB，滑牌沿用 −12 dB。检查未改发牌时点或顺序。PR 单抽另核对翻面前没有品质提示，揭晓时只启动一次且音高为 1.25。

### 混音实测

[独立入口](../../../../godot/tests/integration/run_audio_smoke.gd)用临时档案启动，关闭大厅音乐和篝火后加入一个独立播放器直接接总线，使用现有 `dice_land.wav`。每帧读 Master 左右两声道更高的线性峰值。普通和静音启动各 14 项，测试过程中主动切换开关。另用相同脚本逻辑在工程外挂载导出的 Windows 客户端 PCK 重跑两种模式。四次均通过。以下数值四舍五入。

| 输入 | 线性峰值 |
|---|---:|
| Music、SFX 各自打开，独立播放器 | 0.209045 |
| Music、SFX 各自关闭，独立播放器 | 约 0.0000000001 |
| 行动席回合提示 | 0.171728 |
| 其他席、重发、旁观 PvP 结果、陷阱触发、失焦、恢复后旧发牌 | 约 0.0000000001 |
| 聚焦后预听 / 新的 PR 翻面 | 0.209045 / 0.042902 |

首战检查按原标准核对事件 3、7、9、10、11、13、14、15、17、18、19、20。普通、双倍速最小 SFX 峰值均从约 0.07170 变为 0.04524，高于原门槛 0.01。静音首战 Master 最大值约 0.0000000001，低于原门槛 0.0001。采样值随帧和缓冲变化，只用于本轮对照。

## 桌面和长时间播放

三档初始窗口为 960×540、1280×720、1920×1080。两版各运行全部 11 组。额外将 7 个专项分别加 `--muted` 重跑，检查数和正常模式一致。窗口切换单独验 F11 及原窗口恢复。按文件名、尺寸和原始像素逐对比较截图，未裁剪或遮挡差异。

| 桌面入口 | 检查项，基线 → 候选 | 相同像素 / 图对 |
|---|---|---:|
| 普通、静音、双倍速 | 均通过 | 24、25、24 / 各 29 |
| `--window-fit` | 通过 | 0 / 0 |
| `--scroll-casts` | 168 → 169 | 13 / 14 |
| `--giant-battles --double-speed` | 363 → 363 | 90 / 90 |
| `--pve-rewards` | 365 → 365 | 23 / 23 |
| `--battle-controls` | 137 → 143 | 42 / 42 |
| `--hands` | 165 → 165 | 48 / 48 |
| `--shops` | 794 → 794 | 26 / 27 |
| `--map-events` | 727 → 727 | 89 / 89 |

**404 / 420 对逐像素一致。** 14 对实时首战差异出现在移动、落点、受击、收起奖励、换手或地道。两版各用 `--fixed-fps 120` 复跑三种首战共 87 对，全部一致。独立多人截图的交易双方视角、登顶旁观和终局 4 对也全部一致。

另外两对差异分别来自 `target` 的房间码区域和 `camp-hurt-960x540` 的治疗按钮高亮。前者差异限于 x 447–512、y 52–63，抽查确为两个房间码。后者另用同一临时驱动分别将指针置于按钮内部和外部，各版各 30 项通过。两个相同指针状态逐像素相同。内外两种状态的像素差值图与原始版本间的差值图逐字节相同，差异限于 x 418–883、y 292–377。

**十分钟连续播放。** 临时场景用种子 108 从山脚开始，以 `--headless --audio-driver Dummy --max-fps 30` 按真实时间运行 600.06 秒，音乐总线读取 18,001 帧。预览其他地区 11 次、打开旅者档案 11 次，每 30 秒切换演出速度。音轨长度约 184.50 秒，A 到 B 共 3 次，B 回 A 共 3 次。播放对象保持相同，没有意外暂停，音高和全局播放倍率始终为 1。音乐总线峰值 −15.20 dB，按帧采样统计低于 −60 dB 的最长连续时间为 0 ms。这个指标不能排除采样帧之间的极短接缝。

## B · 逐局和联机

本机棋盘 363 项，12 局合计 30,164 步、3,367 次换手，玩家一胜 8 局，玩家二胜 4 局。两版日志逐字节一致，SHA-256 均为 `febd50272e51963d11dc64a85a82ff1b388723bf0c812c3027524f78ffabce47`。

| 种子 | 胜者 | 回合 | 操作 | 换手 |
|---:|---|---:|---:|---:|
| 52 | player1 | 181 | 1,318 | 192 |
| 12 | player2 | 192 | 1,625 | 101 |
| 1 | player2 | 271 | 2,174 | 228 |
| 2 | player2 | 299 | 2,225 | 269 |
| 3 | player1 | 309 | 2,463 | 207 |
| 15 | player1 | 490 | 3,482 | 428 |
| 24 | player1 | 334 | 2,342 | 312 |
| 175 | player1 | 384 | 4,421 | 296 |
| 564 | player1 | 271 | 2,450 | 290 |
| 916 | player1 | 330 | 2,828 | 396 |
| 815621826 | player2 | 275 | 2,003 | 223 |
| 1829526068 | player1 | 396 | 2,833 | 425 |

多人模拟基线一轮，候选带截图和不带截图各一轮。每轮房主 404 项，21,405 个请求、21,258 次接受，全员完赛并释放房间。27 种超时阶段中 808 次状态变更、994 次维持原状。三份 `simulation.json` 均为 `7fb2403d83751783b8408f6f384f6259dcb2071fd4dc2ef734d479f859f1d789`，每轮六份 JSONL 共 3,645,295 字节，全部直接比较原文。

| 席位 / 种子 | 登顶顺序 | 请求 / 接受 | 最大包 B | JSONL SHA-256 |
|---|---|---:|---:|---|
| 2 / 1 | 2 → 1 | 1,737 / 1,714 | 14,178 | `a50ea3df90ceee86c4e9e693d1db605530b90ed77f23bb505eb724ccea0af728` |
| 2 / 6 | 1 → 2 | 2,585 / 2,561 | 14,897 | `5c3cc50a24720facec9fa63cf0fd81c070a3002b3dfd65d967965bb83ce865c4` |
| 3 / 108 | 1 → 3 → 2 | 3,607 / 3,583 | 16,376 | `a78882ae27a21978e473dda017e694fc7ea627fdd7942a3827af552e01dd0326` |
| 3 / 61 | 3 → 2 → 1 | 3,958 / 3,932 | 16,785 | `6de80a1ae935aee0fdf2d8c2c0d7ae0b0896e86884dd9d77479259d97fe97c68` |
| 4 / 1829526068 | 3 → 4 → 2 → 1 | 5,475 / 5,450 | 18,416 | `bbd8f4c590280081b9ba1e6b34a530d381e4bb59f20d5718810d8ec55af10290` |
| 4 / 5 | 4 → 3 → 1 → 2 | 4,043 / 4,018 | 17,651 | `46e291fcd02048402547a0f5205164fe2ef67a3f78bbbe735ccbe2a08bda57a8` |

两版程序均未触及联机逻辑。候选源码和 Windows 包分别跑 5 客户端、2 个并存房间、双进程房主和来客、交易、重复和过期请求、重连、退出。交易断线撤单 / 超时跳过的实测时间，源码 30,036 / 30,126 ms，包 30,029 / 30,112 ms，均按原 30,000 ms 规则生效。原席位可回座，房主离开后其他人仍可继续。候选源码另用实际 WebSocket 逐步校验下列对局。

| 席位 / 种子 | 接受数 | 胜者 | 山脚 / 山腰 / 山顶奖励同步次数 | 全部完赛、房间释放 |
|---|---:|---|---:|---|
| 2 / 6 | 2,561 | player1 | 30 / 50 / 84 | 通过 |
| 3 / 108 | 3,583 | player1 | 74 / 120 / 51 | 通过 |
| 4 / 1829526068 | 5,450 | player3 | 220 / 168 / 117 | 通过 |

## C · 导出与握手

[版本算法](../../../../godot/scripts/shared/net/room_protocol.gd)统一换行后，两版 `rules_data.json` SHA-256 均为 `df68208121cb9cbc98edf1c1f6c7e2e78695052ea0ddb21c6d06ccb0fc177e2e`，`content_catalog.json` 均为 `ed2bb302cacbf4dab95a405b8b8ebf9e0819a6ac33515cd436d551257639da4e`。三份模拟报告、独立计算和分别挂载三个 PCK 调用 `versions()`，均得协议 **6**、内容指纹 `994af058dad7408066e677aa56f257dbde0f21cf4716f93859aa1b970811a09e`。

Windows 隔离 5 组通过。Debug 可打开本机工具，正常 Release 和刻意带调试脚本的测试 Release 各试普通启动与 `--dev-tools`，均禁用 F3、拦截 14 项调用并检查 5 个 Shader。三个压缩包与随附 SHA-256 匹配，指向回环地址。本次压缩包摘要不作为重建时字节完全一致的要求。

| 本次导出 | 资源 / 文件 | WAV / Ogg | 压缩包 SHA-256 |
|---|---:|---:|---|
| Windows 客户端 | 350 / 695 | 10 / 12 | `50ce2e9fb60744a455bea3cb5853feb20beaf5541b5f18d6ab72a4daacc1c4df` |
| Windows 房间服 | 60 / 121 | 0 / 0 | `65521b9946b4da044fb28bf43d370486ce4fc70eb19005999a13f4e137364af7` |
| Linux 房间服 | 60 / 121 | 0 / 0 | `0af1c28862fa95347310140dad075f77cbd71a39d603a75ff8229b536f49b78b` |

## 复测命令

在空目录中按[上阶段的独立归档与 A–D 命令](../governance-phase-4/verification.md#复测命令)分别用 `1858725` 和 `fb1556e` 重新运行。保留原始种子、首战脚本、帧率、三档窗口和两组像素路径。本轮两版均直接使用各自的首战脚本。基线复跑导入、单元、完整、本机、事件、商栈、带截图的多人模拟和桌面。候选跑全套，并在额外导入的副本中追加下列检查。Windows 上以隐藏进程运行，等待退出并按日志确认成功标记、运行错误和孤立节点。

```powershell
$audio = 'res://tests/integration/run_audio_smoke.gd'
& $engine --path godot --resolution 960x540 --audio-driver Dummy --script $audio
& $engine --path godot --resolution 960x540 --audio-driver Dummy --script $audio -- --muted
$entry = 'res://tests/integration/run_presentation_smoke.gd'
foreach ($case in 'scroll-casts','battle-controls','giant-battles','map-events','pve-rewards','hands','shops') {
    $flags = @("--$case",'--muted')
    if ($case -eq 'giant-battles') { $flags += '--double-speed' }
    & $engine --path godot --resolution 960x540 --audio-driver Dummy --fixed-fps 60 --script $entry -- @flags
}
```

- 混音入口按实时时钟运行，不加固定帧率。包复查时在工程外使用 `--main-pack` 挂载 Windows 客户端 PCK，以 `--script` 执行外置的相同检测。外置脚本合入场景测试基类的启动与清理逻辑，从归档加载错误记录器。包内不放测试文件。
- 仓库内执行 `git diff --check 1858725..fb1556e`，逐文件对照 Git 归档和独立副本。`Get-FileHash -Algorithm SHA256` 分别比对日志、逐局文件、汇总和导出包。截图先比较相对文件名和尺寸，再按全部通道比对。临时观察只用于定位差异，不改验收入口。
- 未在 Linux 上运行，未做多机公网、安装器、签名和部署测试。未将试听素材写入工程。混音测试没有录制或输出游戏音乐，实际设备的响度、辨识度、接缝和聊天时的舒适度仍待真人试听。

## 实际文件

`git diff --name-only 1858725..fb1556e` 共 43 项。另有运行说明与验收文档 8 项，包括 `c2aa735` 更新的三份说明。左列为相对仓库根目录的路径。

| 目录 | 文件 |
|---|---|
| `godot/scripts/client/app/` | `audio_director.gd` |
| `godot/scripts/client/audio/` | `battle_music.gd`、`event_audio.gd`、`loop_audio.gd`、`voice_pool.gd`、`voice_pool.gd.uid` |
| `godot/scripts/client/` | `main.gd` |
| `godot/scripts/client/playback/` | `battle_result.gd`、`battle_result.gd.uid`、`event_beats.gd`、`event_beats.gd.uid`、`event_queue.gd`、`playback_controller.gd`、`visual_state.gd` |
| `godot/scripts/client/ui/battle/` | `battle_journal.gd` |
| `godot/scripts/client/ui/board/` | `mountain_board.gd`、`roster_panel.gd` |
| `godot/scripts/client/ui/effects/` | `opening_deal.gd` |
| `godot/scripts/client/ui/shop/` | `casino_wheel.gd`、`forge_overlay.gd` |
| `godot/tests/integration/` | `run_audio_smoke.gd`、`run_audio_smoke.gd.uid`、`test_local_game.gd` |
| `godot/tests/` | `run_tests.gd` |
| `godot/tests/support/` | `client_scene_case.gd` |
| `godot/tests/ui/` | `test_anim_playback.gd`、`test_audio.gd`、`test_audio.gd.uid`、`test_battle_controls.gd`、`test_battle_pve.gd`、`test_battle_pvp.gd`、`test_forge_ui.gd`、`test_giant_battles.gd`、`test_map_events.gd`、`test_room_views.gd`、`test_scene_wiring.gd`、`test_scroll_cast.gd`、`test_settings.gd` |
| `godot/tests/unit/` | `run_unit_tests.gd`、`test_architecture.gd`、`test_event_beats.gd`、`test_event_beats.gd.uid`、`test_playback_logic.gd` |
| `docs/` | `godot-migration.md` |
| `docs/work-orders/` | `governance-stage-0.md`、`governance-phase-4.md`、`governance-phase-5.md`、`wo15.5-audio-plan.md`、`wo15.5-improvements.md` |
| `docs/work-orders/reference/governance-phase-5/` | `verification.md` |
| `godot/` | `README.md` |
