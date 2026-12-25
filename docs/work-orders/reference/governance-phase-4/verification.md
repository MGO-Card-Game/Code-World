# Phase 4 复测记录

[验收结论与回退](../../../archive/work-orders/governance-phase-4.md) · [阶段与子画面审计](../governance-stage-0/experience.md#界面与输入) · [首战精确期望](#首战精确期望) · [桌面差异](#桌面与像素) · [命令](#复测命令) · [实际文件](#实际文件)

2026-12-24，Windows x64，PowerShell 7.7.0，Godot `4.7.2.stable.steam.ed1daf0bf`，官方 4.7.2 模板，OpenGL Compatibility，音频 Dummy。Python 3.12.7，Pillow 10.4.0。基线 `3747700d2fcd4a3aa41ea3ba8f347d3bd8e21e17`，产品和测试候选 `661c096abb9c576c84d9a808b95636859f2faca6`。各组从 Git 归档独立导入，未复用工作区缓存。整组与分组有重叠，计数不相加。原始截图、对局、日志和临时脚本不入库。

## A · 源码和回归

| 检查 | 基线 | 候选 |
|---|---:|---:|
| 架构扫描 / 违规 | 166 / 0 | 166 / 0 |
| 单元 | 11,074 | 11,074 |
| 完整，headless | 17,520 | 17,759 |
| 完整，带图形和截图 | 17,524 | 17,763 |
| session / map / shop / battle，每档窗口 | 1,651 / 1,858 / 1,379 / 1,591 | 1,671 / 2,017 / 1,411 / 1,619 |

导入、上述入口和重复模拟中的完整检查均通过，0 失败、0 运行错误、0 孤立节点。候选另跑本机调试 114 项。两个版本的 `godot/` 文件列表相同，逐文件比较，差异为客户端 22 个脚本、测试 17 个脚本，与 Git 差异相符。每份归档 241 个 `.uid` 和 182 个 `.import` 均有对应资源，423 个 UID 各不相同。产品脚本与测试物理行分别增加 208、259 行。`git diff --check` 通过。

### 首战精确期望

干净基线的普通、静音、双倍速都报 `wrong battle round or persistent intro`。只改测试的标题期望后，三次都继续报 `round 0 missing roll or damage calculation in the journal`。检查 [战斗记录](../../../../godot/scripts/client/ui/battle/battle_journal.gd) 和历史 `4397fd3`，用临时观察入口读取三轮完整记录和底栏摘要，核实实际输出。下表为 [`f715b29` 唯一改动的首战脚本](../../../../godot/tests/integration/run_presentation_smoke.gd) 中的断言变化。旧产品单独配上该脚本后，三种模式全部跑完。此对照仅用于首战复测，原版三项失败仍列入基线。

| 目标 | 原检查 | 新检查及保留行为 |
|---|---|---|
| 轮次 | 首行等于“第 %d 回合” | 首行等于“第 %d 轮”，轮次仍为 1、2、3。先攻和开场遮罩均须消失。 |
| 第 1 轮 | 任意位置含“攻击总值 8 − 防御总值 2 = 6”和“基础” | 当轮伤害行末为“攻击总值 8 − 防御总值 2 = 6 · 生命 8 → 2”。防御 0 + D6（2）= 2，攻击 5 + D6（3）= 8。 |
| 第 2 轮 | 任意位置含“攻击总值 2 对 防御总值 6 · 伤害 0”和“基础” | 当轮伤害行末为“攻击总值 2 对 防御总值 6 · 伤害 0 · 生命 20 → 20”。防御 2 + D6（4）= 6，攻击 1 + D6（1）= 2。 |
| 第 3 轮 | 任意位置含“造成 5 点伤害 · 生命 2 → 0”和“基础” | 当轮伤害行末为“攻击总值 7 − 防御总值 2 = 5 · 造成 5 点伤害 · 生命 2 → 0”。防御 0 + D6（2）= 2，攻击 5 + D6（2）= 7。算式伤害 5，实际扣血 2。 |
| 三轮摘要 | 各含相应伤害片段 | 摘要必须等于本轮完整伤害行。记录至少四行，按标题、伤害、防御、攻击固定顺序读取，防止旧轮内容误通过。 |

攻防两行除名字前缀外，逐字核对“防御总值 2 = 防御 0 + 骰点总值 2 · D6（2）”等完整算式。种子 108 仍按 1、2、3 移动，先攻 3 比 2。保留旅行者短靴、+25 金币和 `frostNail / firstAidBandage / pitfallTrap` 的通知与卡片顺序，收起、检视、恢复后领取第二张。后续重开、换手、种子 175 地道与倍速检查均执行。

### 分屏断言与故障复查

| 位置 | 之前的行为或中间失败 | 复测 |
|---|---|---|
| [底栏](../../../../godot/tests/ui/test_overlay_restore.gd) | 已有 28 种状态检查是否登记以及不含“仅展示”。未知键会直接显示，新增 4 项先失败。 | 逐种核对非空的中文登记值与实际文本相等，不含内部键。未知阶段在两席都显示“当前阶段暂不可操作”，残留的禁掷字段不影响结果。待播时显示“交接回合”，结束后恢复中文提示。 |
| [事件](../../../../godot/tests/ui/test_map_events.gd) | 金钱雨、女神、选牌、路线分别验恢复标签。 | 保留“回到金钱雨”“回到湖中女神”“继续置换卷轴”“继续选择路线”，新增“回到卷轴收藏家”。五个画面均核对 `mapEventNotice`、隐藏的“旅途见闻”、原待办键、收起和恢复焦点以及完整阶段未变。 |
| [终局](../../../../godot/tests/ui/test_room_views.gd) | 手写登顶顺序、首领标志与胜者，导致“击败怪物 0（含首领 1）”。新测试初版直接比较经 JSON 往返的整个整数词典，数值类型不同导致失败。 | 预置第 12、25 回合的巨龙残血战斗，逐席经房主提交真实出牌请求。核对名次、离席冠军、两个计数键各为 1、两行各显示“击败怪物 1（含首领 1）”。没有改真实统计或用显示层补数。 |
| 手牌与地图 | 先悬停再切换目标时，原焦点仍可操作，地图 2 项、战斗 1 项先失败。 | 同组从键盘切回指针后空格只操作当前牌。多选、翻页、末项删除、页外禁焦点、暗牌与换席清除继续检查。完整卡仍为 72×92。 |
| 领奖、回收与交易 | 等回执时 Esc 打开下层菜单，三档领奖共 6 项失败。中间将总览按钮换成待办理由，完整检查另有 2 项失败。 | 用按键事件验证三处等待锁，不能透传或重发。总览保留“继续”“继续选择成长”“整理手牌”，原因交给待办行、提示与读屏。卡片页明确“请先选一张卷轴”“确认选择”“跳过卷轴”。 |
| 棋盘和档案 | 陷阱原检查只包住控件。关闭情报只核对隐藏。 | 逐格覆盖第 2–31 格，四席同格、邻格陷阱、外框 2 px，按 1×、2×、3× 复核边缘、中心、命中及归属说明。旅者、守关门、双方战斗头像关闭后核对焦点。 |
| 大厅、商栈和交易 | 只核对开局权限、缺钱时可预览、售罄、赠送提示等。 | 保留旧判断，加长名、掉线、空席、售罄与私有说明清除，核对同意赠送时读出“不会获得回报”。还价 Esc 后焦点回到原报价的还价按钮。 |

## B · 对局与联机

地图事件回环 16 组，商栈回环 4 组。本机棋盘 363 项，12 局合计 30,164 步、3,367 次换手，玩家一胜 8 局，玩家二胜 4 局。两份本机日志 SHA-256 均为 `febd50272e51963d11dc64a85a82ff1b388723bf0c812c3027524f78ffabce47`。表中回合、操作和换手对应 `turn`、`steps`、`handoffs`。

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

多人基线一轮，候选带截图与无截图各一轮。每轮房主 404 项，21,405 个请求、21,258 次接受，均全员完赛、房间关闭、重放匹配。27 种超时阶段中 808 次状态变更、994 次维持原状。六份 JSONL 共 3,645,295 字节，逐份比对原文。`simulation.json` 的 SHA-256 均为 `7fb2403d83751783b8408f6f384f6259dcb2071fd4dc2ef734d479f859f1d789`，未替换字段或忽略版本。

| 席位 / 种子 | 登顶顺序 | 请求 / 接受 | 最大包 B | JSONL SHA-256 |
|---|---|---:|---:|---|
| 2 / 1 | 2 → 1 | 1,737 / 1,714 | 14,178 | `a50ea3df90ceee86c4e9e693d1db605530b90ed77f23bb505eb724ccea0af728` |
| 2 / 6 | 1 → 2 | 2,585 / 2,561 | 14,897 | `5c3cc50a24720facec9fa63cf0fd81c070a3002b3dfd65d967965bb83ce865c4` |
| 3 / 108 | 1 → 3 → 2 | 3,607 / 3,583 | 16,376 | `a78882ae27a21978e473dda017e694fc7ea627fdd7942a3827af552e01dd0326` |
| 3 / 61 | 3 → 2 → 1 | 3,958 / 3,932 | 16,785 | `6de80a1ae935aee0fdf2d8c2c0d7ae0b0896e86884dd9d77479259d97fe97c68` |
| 4 / 1829526068 | 3 → 4 → 2 → 1 | 5,475 / 5,450 | 18,416 | `bbd8f4c590280081b9ba1e6b34a530d381e4bb59f20d5718810d8ec55af10290` |
| 4 / 5 | 4 → 3 → 1 → 2 | 4,043 / 4,018 | 17,651 | `46e291fcd02048402547a0f5205164fe2ef67a3f78bbbe735ccbe2a08bda57a8` |

源码和 Windows 包分别跑 5 客户端、2 个并存房间、房主与来客双进程、重复和过期请求、交易、退出和回座。交易断线撤单 / 超时跳过的实测时间，源码 30,095 / 30,071 ms，包 30,039 / 30,135 ms，保留原有 30,000 ms 规则。两次均恢复原席位，房主离开后其他旅者仍可继续。源码另跑三局真实回环，使用模拟生成的轨迹核对每一步。

| 席位 / 种子 | 接受数 | 胜者 | 山脚 / 山腰 / 山顶奖励同步次数 | 全部完赛、房间释放 |
|---|---:|---|---:|---|
| 2 / 6 | 2,561 | player1 | 30 / 50 / 84 | 通过 |
| 3 / 108 | 3,583 | player1 | 74 / 120 / 51 | 通过 |
| 4 / 1829526068 | 5,450 | player3 | 220 / 168 / 117 | 通过 |

## C · 导出与版本

按 [RoomProtocol.versions](../../../../godot/scripts/shared/net/room_protocol.gd) 先统一换行，两版 `rules_data.json` 的 SHA-256 都是 `df68208121cb9cbc98edf1c1f6c7e2e78695052ea0ddb21c6d06ccb0fc177e2e`，`content_catalog.json` 都是 `ed2bb302cacbf4dab95a405b8b8ebf9e0819a6ac33515cd436d551257639da4e`。独立计算、三份多人报告和分别挂载三个 PCK 调用 `versions()` 的结果均为协议 **6**、内容 `994af058dad7408066e677aa56f257dbde0f21cf4716f93859aa1b970811a09e`。

5 组 Windows 隔离通过。Debug 可打开本机调试。普通 Release 和刻意携带调试脚本的测试 Release 各用正常启动和 `--dev-tools`，均保持 F3 禁用、拦住 14 项调用并检查 5 个 Shader。正式导出配置使用回环地址，校验每个压缩包随附的 SHA-256 文件。

| 本次本机导出 | 逻辑资源 / 文件 | 压缩包 SHA-256 |
|---|---:|---|
| Windows 客户端 | 347 / 689 | `6952ac4d4bb9eb3add4342e99f9013d616937bb407876b0bf8585625585f8ea7` |
| Windows 房间服 | 60 / 121 | `5e0c5b62a9f822a17667f1bd828edfef90b373cb1cda9eb08dd8184bddb63673` |
| Linux 房间服 | 60 / 121 | `c9dac3fc8dce4df0700c0bca978551c2d2a5248b70000210b506a7666f5c8b57` |

未在 Linux 启动服务，未访问公网、更新频道、验证安装器或签名发布。压缩包摘要只标识本次归档，重建包可能含不同的打包时间。

## 桌面与像素

三档初始窗口为 960×540、1280×720、1920×1080。以下图数来自 [桌面入口](../../../../godot/tests/integration/run_presentation_smoke.gd)。旧版首战对照使用仅更新上述测试的 `3747700`，其余组用原版。按相对文件名和尺寸逐对匹配，用 Pillow 比较完整像素，保留房间码与动画差异。表内为全量比较结果，画面内容为关键帧抽查。

| 桌面模式 | 基线 → 候选 | 像素相同 / 图对 | 差异摘要 |
|---|---|---:|---|
| 默认、静音、双倍速 | 三项原版失败 → 三项通过 | 22、24、22 / 各 29 | 实时走位、落点、受击、收起、换手、地道有采样差异。另固定 120 fps 各复跑一次，均为 28/29 相同，唯一差别是 `07a-reward-hidden-map` 右下恢复入口。 |
| `--window-fit` | 通过 → 通过 | 0 / 0 | 候选 F11 从 960×540 切到 2880×1800、逻辑画布 960×600，再恢复原窗口。 |
| `--scroll-casts` | 168 → 168 | 13 / 14 | `target` 仅房间码区域不同，差异坐标为 x 447–511、y 52–63。 |
| `--giant-battles --double-speed` | 363 → 363 | 68 / 90 | 检视返回后头像有焦点轮廓和身份文字。抽查巨龙与霜牙巨兽，骰子与血条保留。 |
| `--battle-controls` | 137 → 137 | 42 / 42 | 格挡、抵消与操控画面一致。 |
| `--pve-rewards` | 341 → 365 | 10 / 23 | 三选一首项焦点、跳过按钮、换装预览。长描述仍能完整显示。 |
| `--hands` | 139 → 165 | 24 / 48 | 取舍和回收危险轮廓、附注和确认文字。截图为 960×540 和 1280×720。 |
| `--shops` | 794 → 794 | 26 / 27 | `online-menu-960x540` 显示默认焦点与离房轮廓。 |
| `--map-events` | 676 → 727 | 65 / 89 | 置换、列表和湖中女神的棋盘背景。核对弹层的问句、选择和返回路径。 |

上述 420 对中 316 对完全一致。额外 87 对固定步长首战中 84 对相同。另有 4 对多人图，`trade-observer` 和 `trade-participant` 一致，`summit-spectator` 和 `summit-final` 使用实际击杀后的新局面。比较前未遮盖区域，未将实时帧差异当作规则变化的证据。

**铁匠与回收补测。** 在验收目录中临时继承场景测试入口，设置种子 59、位置 3、500 金币与指定装备，在真实控件排版结束后读取可见行、矩形、滚动条和读屏字段。旧版“里·鬼切”的“铭刻”跨行，候选的基础说明、强化与铭刻、女神加成分三行，实测说明区域 530×54，显示 3/3 行。覆盖前能看到旧铭刻消失和 100 金币费用。回收例中显示 500 → 635 金币、卸下后的变化、加成损失以及“确认回收「里·鬼切」 +135 金币”。

- 960×540，按规则表的 24 件武器 × 8 类铭刻、28 件防具 × 6 类铭刻和 15 件鞋具组合，加入适用强化与武器女神加成。铁匠铺 375 例中 185 例两行、190 例三行。可见行完整，说明与加工页签、加工面板与底部按钮均未相交。
- 加上 21 件饰品，回收共 396 例。375 例两行、21 例一行，均无纵向滚动。最长确认文字宽 216 px，按钮宽 270 px。检查装备、实收、铭刻和女神加成的提示。两个遍历均为展示夹具，未实际购买或回收数百次。真实操作另由商栈和多人回放覆盖。
- 首次观察误把进化专属装备当作可直接抽取，改用普通鬼切实例设置进化状态。回收观察脚本初版类型推断失败，修正后又在放入装备前取了空背包视图，缺少报价。改为先放入装备，再由 `view_for` 生成真实报价后重新遍历。无效观察均不计入结果。

**像素工具。** 两个专组 51/51、27/27。指定 `godot/assets` 与无参数默认各为 158/158，缺失 0。去掉默认输出的本机路径前缀后，逐行内容相同。Python 工具测试 10 项通过。一次验收命令将单路径作为字符串展开，拆成单字符参数，递归枚举超出项目范围，已中止。该轮未得出结果。重跑改为下列字面路径，工具和校验标准均未改动。

## 复测命令

从仓库根目录为两版分别导出 `godot` 和 `scripts`。各组使用新的输出目录。以下示例省略独立日志路径，`$engine` 指向已安装的 Godot 可执行文件，`$out` 指向专用临时目录。Windows 上通过 `Start-Process -WindowStyle Hidden -Wait -PassThru` 等待 Godot 并检查退出码、错误和成功标记。代码块把调用简写为 `& $engine`，每个脚本都要等待退出。

```powershell
git archive -o "$out/source.tar" 661c096 godot scripts
tar.exe -xf "$out/source.tar" -C $out
Set-Location -LiteralPath $out
& $engine --path godot --headless --import
& $engine --path godot --headless --script res://tests/unit/run_unit_tests.gd
& $engine --path godot --headless --script res://tests/run_tests.gd
foreach ($test in 'local_debug_smoke','event_room','shop_room') {
    & $engine --path godot --headless --script "res://tests/integration/run_$test.gd"
}
& $engine --path godot --headless --script res://tests/integration/run_local_journey_smoke.gd -- --journeys
& ./scripts/verify/check-multiplayer.ps1 -Godot $engine -OutputDirectory "$out/multi" -Capture
& ./scripts/verify/check-multiplayer.ps1 -Godot $engine -OutputDirectory "$out/repeat"
& ./scripts/verify/check-room.ps1 -Godot $engine -ReplayDirectory "$out/multi"
& ./scripts/verify/check-export-isolation.ps1 -Godot $engine -OutputDirectory "$out/isolation"
& ./scripts/build/build-room.ps1 -Godot $engine -OutputDirectory "$out/packages" -Target All -ServerUrl ws://127.0.0.1:8787
Expand-Archive -LiteralPath "$out/packages/Dicebound-WindowsClient-x64.zip" -DestinationPath "$out/client"
Expand-Archive -LiteralPath "$out/packages/Dicebound-WindowsServer-x64.zip" -DestinationPath "$out/server"
& ./scripts/verify/check-room.ps1 -Godot $engine -ServerExe "$out/server/DiceboundServer.exe" -ClientPack "$out/client/Dicebound.pck"
foreach ($size in '960x540','1280x720','1920x1080') {
    foreach ($group in 'session','map','shop','battle') {
        & $engine --path godot --resolution $size --audio-driver Dummy --script res://tests/run_tests.gd -- "--ui=$group"
    }
}
$entry = 'res://tests/integration/run_presentation_smoke.gd'
$modes = [ordered]@{
    window = @('--window-fit')
    normal = @()
    muted = @('--muted')
    double = @('--double-speed')
    casts = @('--scroll-casts')
    giants = @('--giant-battles','--double-speed')
    rewards = @('--pve-rewards')
    controls = @('--battle-controls')
    hands = @('--hands')
    shops = @('--shops')
    events = @('--map-events')
}
foreach ($id in $modes.Keys) {
    $flags = $modes[$id]
    $step = @()
    if ($id -notin 'window','normal','muted','double') { $step = @('--fixed-fps','60') }
    $dir = New-Item -ItemType Directory -Path "$out/captures/$id"
    & $engine --path godot --resolution 960x540 --audio-driver Dummy @step --script $entry -- @flags "--captures=$($dir.FullName)"
}
foreach ($id in 'normal','muted','double') {
    $flags = $modes[$id]
    $dir = New-Item -ItemType Directory -Path "$out/captures/fps-$id"
    & $engine --path godot --resolution 960x540 --audio-driver Dummy --fixed-fps 120 --script $entry -- @flags "--captures=$($dir.FullName)"
}
python -B scripts/art/pixelize_asset.py check godot/assets/battle godot/assets/icons
python -B scripts/art/pixelize_asset.py check godot/assets/map godot/assets/scrolls godot/assets/rewards
python -B scripts/art/pixelize_asset.py check godot/assets
python -B scripts/art/pixelize_asset.py check
python -B -m unittest discover -s scripts/art -v
```

复核原版失败时将归档提交换为 `3747700`。仅做修正后首战对照时，在独立基线副本中以 `661c096` 的 `godot/tests/integration/run_presentation_smoke.gd` 替换同名文件，其余文件均来自基线。用 `Get-FileHash -Algorithm SHA256` 分别比较本机日志、六份逐局文件、多人汇总及随包校验文件。

## 实际文件

`git diff --name-only 3747700..661c096` 共 39 项。另有本次 5 份文档。左列为相对仓库根目录的路径，右列逐一列出文件名。

| 目录 | 文件 |
|---|---|
| `godot/scripts/client/app/` | `overlay_coordinator.gd` |
| `godot/scripts/client/` | `main.gd` |
| `godot/scripts/client/ui/art/` | `ui_theme.gd` |
| `godot/scripts/client/ui/board/` | `roster_panel.gd` |
| `godot/scripts/client/ui/common/` | `phase_modal.gd`、`scroll_card.gd` |
| `godot/scripts/client/ui/inspect/` | `inspect_overlay.gd` |
| `godot/scripts/client/ui/lobby/` | `lobby_screen.gd`、`local_game_menu.gd`、`waiting_room_panel.gd` |
| `godot/scripts/client/ui/map_event/` | `map_event_overlay.gd` |
| `godot/scripts/client/ui/overlays/` | `equipment_sale.gd`、`final_standings.gd`、`hand_overlay.gd`、`phase_overlay_router.gd`、`pve_reward_view.gd`、`replacement_choice.gd` |
| `godot/scripts/client/ui/shop/` | `forge_overlay.gd`、`forge_quote.gd`、`shop_card.gd`、`shop_counter.gd` |
| `godot/scripts/client/ui/trade/` | `trade_overlay.gd` |
| `godot/tests/integration/` | `run_presentation_smoke.gd` |
| `godot/tests/ui/` | `test_battle_hand.gd`、`test_battle_pvp.gd`、`test_catalog_text.gd`、`test_forge_ui.gd`、`test_hand_overlay.gd`、`test_lobby.gd`、`test_main_screen.gd`、`test_map_board.gd`、`test_map_events.gd`、`test_map_scroll_and_inspect_ui.gd`、`test_overlay_restore.gd`、`test_pve_rewards.gd`、`test_room_views.gd`、`test_settings.gd`、`test_shop_ui.gd`、`test_trade_and_outcome_ui.gd` |
| `docs/` | `godot-migration.md` |
| `docs/work-orders/` | `governance-stage-0.md`、`governance-phase-3.md`、`governance-phase-4.md` |
| `docs/work-orders/reference/governance-phase-4/` | `verification.md` |
