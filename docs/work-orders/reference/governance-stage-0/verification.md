# Stage 0 验证记录与复测命令

[回到治理方案](../../../archive/work-orders/governance-stage-0.md) · [文案逐项清单](content.md) · [界面与资产](experience.md)

**结论为基线有失败。** 独立的单元、完整入口、整局和导出通过。首战桌面回放在同一条候选牌断言失败，两个文档指定的像素检查组也失败。后续阶段需要分别解决这些失败，不能把本次结果当成全绿的发布证明。

## 复核范围

- 2026-12-24（本机日期），[提交 4c7248e](https://github.com/MGO-Card-Game/Code-World/tree/4c7248eff51e0bf8835152f986997a9c1ca88566)，Windows x64，PowerShell 7.7.0，Godot `4.8.stable.steam.6b1d9928d`，`4.8.stable` 模板，Python 3.12.14、Pillow 13.0.0。桌面使用 OpenGL Compatibility 和 Dummy 音频驱动，检测混音及触发，未做人耳试听、真人读屏或多机公网测试。
- 审计基于 Git 中的 1,272 个文件及两份本机忽略日志。先从 Git 导出独立副本，脚本、数据、资源与测试均来自同一提交。未沿用工作区导入缓存。另取两个历史提交定位首次失败。引擎和 Python 由本机完整路径启动，下文简写为 `godot`、`python`，省略逐条日志文件路径。未修改任何用例、种子、断言、规则或内容文件。
- 原始日志、JSONL 和截图留在审计机的独立验证目录，不随文档入库。以下记录了从干净副本重建结果所需的命令、计数、图名与摘要。仓库的 [旧对照脚本](../../../../scripts/verify/check-refactor.ps1#L38-L81) 绑定 [历史重构提交 6417a1e](../refactor/phase1.json)，那一轮的动作、版本和超时矩阵已不同。保留旧证据，复验本轮用下方逐局表。

## 版本与边界

[RoomProtocol 第 5、20–36 行](../../../../godot/scripts/shared/net/room_protocol.gd#L20-L36) 的协议为 **6**。依次将两份 UTF-8 文本中的 CRLF 替换成 LF，分别求 SHA-256，将小写十六进制串直接拼接，再对拼接结果求 SHA-256。普通空格、键序、句号都可能改变内容版本。运行时结果、独立计算和多人报告一致。

| 对象 | SHA-256 |
|---|---|
| `rules_data.json` 本次导出原始字节 | `249e456b6ffb35db0d0a58c296ad48cd7e4324f14655cbfb8bc16cadfa3a6ba0` |
| `rules_data.json` 统一换行后 | `6e258c02b33aff2cd6b857b79868ba565ca29179495415bf8dc36d7bd91ba8d1` |
| `content_catalog.json` 原始字节和统一换行后 | `6c59a3feb812a9b75b640f82341b3dc306f22228494c5cf339fd6f5ffdf48cf2` |
| 本次握手指纹 | `f9786e7309ee8f596062f7b8e41a17a83ad999141722b47f10f2e7a2f8b3a7b9` |

[启动器构建](../../../../launcher/build.ps1#L35-L48)先校对包内数据字节，再做相同换行处理，证书单独校验。[RoomHealth](../../../../launcher/src/RoomHealth.cs#L28-L32)比较频道与房间服的协议和内容。Phase 3 应保留协议号和指纹算法，记录新旧摘要，用新客户端及房间服同批验证，测试旧新混搭拒绝和回退。这里没有签名、发版、访问公网房间服或执行 `ops/room`。

## 实际运行

| 项目 | 结果 | 本次首轮用时或证据 |
|---|---|---|
| 独立导入、单元、完整入口 | 通过 | 5.77、2.38、19.34 秒。单元 8,946 项，完整 14,836 项，均为 0 失败、0 运行错误、0 孤立节点。两次架构输出均为 152 个文件、0 违规。完整已包含单元，不相加 |
| 本机整局 | 通过 | 首轮 256.43 秒，独立复测 213.05 秒。两轮 12 局逐行摘要相同，均重开并验证下一手 |
| 调试、地图事件、商栈 | 通过 | 调试 114 项，事件 16 组回环场景，商栈 4 组。三个脚本均为 Scene smoke PASS，0 运行错误、0 孤立节点 |
| 多人模拟 | 通过 | 截图模式 200.94 秒，含 14,840 项检查和 4 张截图。另一个干净副本普通模式 139.37 秒，含 14,836 项。逐局摘要见下 |
| 源码回环和 TCP 回放 | 通过 | 564.44 秒。5 客户端、2 房间及双进程房主和来客均通过。交易断线 30,064 ms、回合托管 30,098 ms。2、3、4 席回放分别接受 3,694、3,922、6,279 次请求，均验证完赛与房间释放 |
| Windows 导出隔离 | 通过 | 27.24 秒。Debug、正常 Release、刻意带调试脚本的测试 Release，后两者各含普通启动与 `--dev-tools`。5 组均验证 5 个 Shader，4 组 Release 各阻止 14 项调用 |
| 三端导出和 Windows 包回环 | 通过 | 103.05 秒，含压缩与哈希校验。双进程通过，交易断线 30,063 ms、回合托管 30,098 ms。Linux 未实机运行 |
| 桌面与像素 | **部分失败** | 详见下表和[像素分组诊断](experience.md#像素检查)。各组有并行，耗时不代表性能基准 |

### 桌面回放

每组独立运行，初始窗口 960×540。这里的“张数”只计当前提交原版入口保存的 405 张 PNG，不含双端截图、历史副本及额外诊断。图形回放的断言和截图抽查分别记录。

| 附加参数 | 检查结果 | PNG | 核对点 |
|---|---|---:|---|
| 无 | **退出 1** | 24 | 首战领奖 |
| `--muted` | **退出 1** | 24 | 同上 |
| `--double-speed` | **退出 1** | 24 | 同上 |
| `--window-fit` | 通过 | 0 | F11 后窗口 2560×1440、逻辑画布 1280×720，返回 960×540 |
| `--scroll-casts` | 117 项通过 | 14 | 目标、三连打、放置与触发陷阱 |
| `--giant-battles --double-speed` | 361 项通过 | 90 | 首领入场、命中、零伤、退场 |
| `--battle-controls` | 137 项通过 | 42 | 选牌、攻防、格挡和抵消 |
| `--pve-rewards` | 341 项通过 | 23 | 三种尺寸、长描述、换装与三选一 |
| `--hands` | 134 项通过 | 48 | 只保存了 960×540 和 1280×720 图，含回收、报价和满手整理 |
| `--shops` | 790 项通过 | 27 | 三档窗口、商栈、营地和付款 |
| `--map-events` | 676 项通过 | 89 | 三档窗口、事件选择、置换与恢复 |

**复测脚本自检。** 又在同一基线副本执行下方 PowerShell 函数及桌面循环，单元和完整入口计数不变，11 个桌面模式全部运行到各自退出，再次准确汇报 normal、muted、double 三处失败，整组退出 1。两轮都保存 405 张图，表中仅计第一轮。7 个固定帧率专项的 333 对截图中，332 对 SHA-256 一致。唯一不同的是 `scroll-casts/target.png`，逐像素比较只有房间码区域的 197 个像素不同，包围盒为 `[479,511) × [53,63)`。另有 72 对实时回放截图，其中 7 对在落点或受击区域有差异，不作为逐字节相同的证明。

**首战失败定位。** [入口第 187–189、352–356、433–436、478 行](../../../../godot/tests/integration/run_presentation_smoke.gd#L433-L436)在种子 108 中联合检查总览、金币、装备和按序三张候选。三次原版运行均报“首战应展示旅行者短靴、25 金币和三张候选卷轴”，各为 0 运行错误、0 孤立节点，仍然失败。失败后未执行的领奖恢复、落袋、换手、地道和最终音频峰值检查不能宣称通过。

另在仓库外继承原回放入口，观察 `_has_seed_108_loot()`，原样调用并返回父类判断，只记录总览可见性、两处文字、`notice.scrollOptions` 与卡片 `kind`。不改变规则、出牌或通过条件。三份副本的总览均可见，金币均为 `+25 金币`，装备均为旅行者短靴。

| 版本 | 通知和三张卡的实际顺序 | 原判断 |
|---|---|---|
| WO36 前 `b391cf8` | `breachDrum / firstAidBandage / tripwire` | 通过，静音回放走完 |
| WO36 `54a943e` | `frostNail / firstAidBandage / pitfallTrap` | 失败 |
| 当前 `4c7248e` | `frostNail / firstAidBandage / pitfallTrap` | 失败 |

差异出现在 [WO36 扩池提交](https://github.com/MGO-Card-Game/Code-World/commit/54a943e)边界。当前规则结果和 UI 顺序一致。建议先确认以 WO36 结果作为这条**表现样例**的新精确期望。得到确认后单独修订三张牌的精确列表并保留恢复页复查，增加逐项比对通知及当前卡片的诊断。禁止改掉落、改种子或仅断言“有三张”。若仍要求旧顺序，停止该修订，单独评估历史变更，不能借本轮改规则。

### 三档初始窗口与附加观察

对原版 `res://tests/run_tests.gd` 的 session、map、shop、battle 四组分别以三档初始分辨率启动，12 次均退出 0，均为 0 失败、0 运行错误、0 孤立节点。每档各组分别为 1,216、1,813、1,366、1,528 项。组内含共同检查，不与完整入口相加。实际调用的参数组合如下，每次另存独立日志。

```powershell
foreach ($size in '960x540','1280x720','1920x1080') {
    foreach ($group in 'session','map','shop','battle') {
        godot --path godot --resolution $size --audio-driver Dummy --script res://tests/run_tests.gd -- "--ui=$group"
    }
}
```

额外在仓库外继承原入口，在绘制后按可见场景保存等候室、交易、铁匠、赌场、档案和恢复入口等画面。额外对演出入口记录当前 phase、弹层键、提示及可见性。首版观察器错误地向主节点读取 `hand_overlay`，该次诊断无效，已改为从 `overlay_host` 读取并重跑全部观察组。原版入口与观察器分开统计。未向产品工程写入游戏脚本、引入测试探针或修改原断言。

## 逐局与打包基线

### 本机双人

两次各按原顺序运行 [12 个种子](../../../../godot/tests/support/journey_policy.gd#L12)。首轮棋盘 363 项，重开前共 38,247 次操作、3,304 次换手，玩家一胜 3 局，玩家二胜 9 局。下表的回合、操作和换手分别对应原日志的 `turn`、`steps`、`handoffs`。

| 种子 | 冠军席 | 回合 | 操作 | 换手 |
|---:|---:|---:|---:|---:|
| 52 | 2 | 310 | 2357 | 271 |
| 12 | 2 | 254 | 2104 | 125 |
| 1 | 2 | 332 | 2634 | 366 |
| 2 | 2 | 364 | 2717 | 369 |
| 3 | 2 | 612 | 8128 | 454 |
| 15 | 1 | 270 | 2027 | 188 |
| 24 | 2 | 214 | 2030 | 147 |
| 175 | 1 | 232 | 2058 | 272 |
| 564 | 2 | 489 | 6801 | 433 |
| 916 | 2 | 353 | 2805 | 221 |
| 815621826 | 1 | 239 | 1905 | 220 |
| 1829526068 | 2 | 343 | 2681 | 238 |

### 多人整局

房主 404 项，6 局共 25,811 次请求，25,665 次接受、146 次拒绝，均按名次登顶并释放房间。超时时限 30,000 ms，27 个阶段、1,813 个样本，816 次推进、997 次保持。另有仅离线触发的等待回座。按 [主模拟](../../../../godot/tests/integration/run_multiplayer_sim.gd#L56) 的统计范围验收，不能直接拿底栏的 28 个阶段数替换 27。

| 轨迹文件 | 请求 | 接受 | 完赛席次 | 逐文件 SHA-256 |
|---|---:|---:|---|---|
| `game-2-11.jsonl` | 2338 | 2316 | 1 → 2 | `989860753a1fb79658d496ab364afdac20de8acbb2cfb4783dc043b7664efd81` |
| `game-2-6.jsonl` | 3718 | 3694 | 2 → 1 | `528ccb4a5862155504e30d49cc818a40f646ec91c9a04d77ade9ffdf389e311f` |
| `game-3-108.jsonl` | 3946 | 3922 | 2 → 3 → 1 | `2e6592aae30296e9e44d5caa2716005fbfd8415dd93b99edb3ab89b121976959` |
| `game-3-61.jsonl` | 2700 | 2674 | 3 → 1 → 2 | `f7ec1c39ce166c941b040fe89012802edeb9cbdb14ed2875959763f1a7014d8e` |
| `game-4-1829526068.jsonl` | 6304 | 6279 | 4 → 1 → 3 → 2 | `941c80b2039346f04eb62104c2a34ed72db633df9ae106016788b391b53024ad` |
| `game-4-7.jsonl` | 6805 | 6780 | 4 → 1 → 2 → 3 | `ccaaf152ef47c0bb28f70d21dc7eaac1683455737e236a0d53f31f53116419ff` |

有截图和无截图的两次模拟中，6 份 JSONL 和 `simulation.json` 逐字节相同。后者在此次环境中的 SHA-256 为 `397f0f12558b4b07fc07ada9a2ccaffe495e96d7615c4ec015019df730d4cfe2`。摘要还含平台、引擎和握手版本，跨环境或 Phase 3 后应单列差异。陷阱放置 304 次、触发 261 次，湖中女神金色、银色、诚实选项各 5、3、1 次。

### 本机导出物

仅在本机指定回环地址。三份压缩包均核过伴随的 `.sha256`，三个 PCK 的 `problems` 均为空，两份 JSON 的字节摘要与源码一致。文件时间等元数据可能改变压缩包摘要，复验时优先比对 PCK 清单、角色、数据和入口。

| 产物 | 逻辑资源数 | SHA-256 |
|---|---:|---|
| `Dicebound-LinuxServer-x64.tar.gz` | 58 | `27031cbfa2effe5197f219d527f417cce7aef598cc2cb725f16bbb349d40861e` |
| `Dicebound-WindowsClient-x64.zip` | 338 | `3004bc93f9b6b466733407ff14e2beae5bf3e778ce3b02740386a85fe157befc` |
| `Dicebound-WindowsServer-x64.zip` | 58 | `ddf0381e12cbc37473cc7faa8c27f5ef142cbb5581d7738f2263a781d64b7b99` |

Windows 客户端仅有 `GameClient` 自动加载，入口为 `res://scenes/main.tscn`。两份房间服入口均为 `res://scenes/room_server.tscn`，无自动加载。只在 Windows 上运行了客户端和房间服，Linux 仅验证导出及包内容。

## 复测命令

从干净检出的仓库根目录运行，先让 `godot` 和 `python` 指向所选引擎和带 Pillow 的解释器。验证时用 PowerShell 7，每轮创建新输出目录。GUI 版引擎应等待退出，核对退出码和日志末行。不同的验证项独立记录，不让某个失败遮掉后续项。

### A · 每阶段

```powershell
$engine = $env:GODOT_BIN
if (-not $engine) { $engine = (Get-Command godot -ErrorAction Stop).Source }
$run = (New-Item -ItemType Directory -Path ("builds/checks/governance-" + [guid]::NewGuid().ToString("N"))).FullName
$integration = 'res://tests/integration'
godot --headless --path godot --import
godot --headless --path godot --script res://tests/unit/run_unit_tests.gd
godot --headless --path godot --script res://tests/run_tests.gd
git diff --check
git status --short
```

在 Windows 图形版引擎上，本次直接启动引擎时用 `Start-Process -WindowStyle Hidden -PassThru` 加 `WaitForExit`，每条原版验证命令另传 `--log-file`。下方的函数适合逐条复测，先执行上方的变量定义。若 PATH 无 `godot`，也可对 A 组使用此函数，参数去掉已传入的 `--path godot`。

```powershell
function Invoke-DiceboundReview([string]$Name, [string[]]$Options) {
    $log = Join-Path $run "$Name.log"
    $params = @('--path','godot','--log-file',$log) + $Options
    $quoted = $params | ForEach-Object { '"{0}"' -f $_ }
    $p = Start-Process -FilePath $engine -ArgumentList $quoted -WindowStyle Hidden -PassThru -Wait
    $lines = Get-Content -LiteralPath $log -Encoding UTF8
    $lines | Select-Object -Last 5
    if ($p.ExitCode -ne 0 -or ($lines -cmatch 'ERROR:|\bFAIL\b')) { throw "Failed $Name ($log)" }
    if ($Options -contains '--import') { $marker = '\[ DONE \] loading_editor_layout' }
    elseif ($Options -contains 'res://tests/unit/run_unit_tests.gd') { $marker = '^Unit tests: \d+ checks, 0 failed, 0 runtime errors during tests, 0 orphan nodes' }
    elseif ($Options -contains 'res://tests/run_tests.gd') { $marker = '^Godot tests: \d+ checks, 0 failed, 0 runtime errors during tests, 0 orphan nodes' }
    else { $marker = '^Scene smoke PASS: .*0 runtime errors, 0 orphan nodes' }
    if (-not ($lines -cmatch $marker)) { throw "Missing result $Name ($log)" }
}
```

A 组必须看到两个入口各自的成功行和 `Architecture: … files, 0 violations`。源码级检查还要确认场景节点路径、自动加载、UID 与导入元数据，避免把编辑器产生的改写提交。

### B · 规则、模板、时序、联机和回座

```powershell
Invoke-DiceboundReview journeys @('--headless','--script',"$integration/run_local_journey_smoke.gd",'--','--journeys')
foreach ($name in 'local_debug_smoke','event_room','shop_room') {
    Invoke-DiceboundReview $name @('--headless','--script',"$integration/run_$name.gd")
}
.\scripts\verify\check-multiplayer.ps1 -Godot $engine -OutputDirectory "$run\multiplayer" -Capture
.\scripts\verify\check-multiplayer.ps1 -Godot $engine -OutputDirectory "$run\repeat-multi"
.\scripts\verify\check-room.ps1 -Godot $engine -ReplayDirectory "$run\multiplayer"
Get-FileHash -Algorithm SHA256 -Path "$run\multiplayer\game-*.jsonl"
```

回环脚本包含常规开局、双进程和真实超时检查。这里追加 `-ReplayDirectory`，按 [check-room.ps1 第 105–117 行](../../../../scripts/verify/check-room.ps1#L105-L117) 验证三份逐手轨迹。普通与截图模式均包含完整入口。本次分别在两个独立副本中运行。之后改造时，先与**此表**核对，再与上一阶段原始 JSONL 做逐字节比较，禁止只比较两次新输出。定位差异先找首个不同的行号，再检查该动作前后的 RNG 游标、授权、事件、视图与拒绝回滚。[轨迹摘要](../../../../godot/tests/support/journey_policy.gd#L291-L292)覆盖状态和各席视图，不能因为内容指纹变了就自动接受轨迹变化。

### C · 资源、脚本搬迁和导出

```powershell
.\scripts\verify\check-export-isolation.ps1 -Godot $engine -OutputDirectory "$run\isolation"
$packages = Join-Path $run 'packages'
.\scripts\build\build-room.ps1 -Godot $engine -Target All -OutputDirectory $packages -ServerUrl 'ws://127.0.0.1:8787'
foreach ($file in 'Dicebound-WindowsClient-x64.zip','Dicebound-WindowsServer-x64.zip','Dicebound-LinuxServer-x64.tar.gz') {
    $path = Join-Path $packages $file
    $expected = (Get-Content -LiteralPath "$path.sha256" -Raw).Trim().Split(' ')[0]
    if ((Get-FileHash -Algorithm SHA256 -LiteralPath $path).Hash -ne $expected) { throw "Checksum $file" }
}
Expand-Archive -LiteralPath "$packages\Dicebound-WindowsClient-x64.zip" -DestinationPath "$run\client"
Expand-Archive -LiteralPath "$packages\Dicebound-WindowsServer-x64.zip" -DestinationPath "$run\server"
.\scripts\verify\check-room.ps1 -Godot $engine -ServerExe "$run\server\DiceboundServer.exe" -ClientPack "$run\client\Dicebound.pck"
```

核对 `isolation/report.json` 五种组合以及每一端的 `*.copy.json` 和 `*.inventory.json`。按 [分类与孤立元数据检查](../../../../scripts/build/project-files.ps1#L3-L60) 复核新增目录、`.uid`、`.import`、静态及运行时加载。导出副本里的探针、测试和调试代码不得进入正式包。仅回环验证，以上命令不发布。

### D · 桌面、混音与像素

```powershell
$desktop = @('--resolution','960x540','--audio-driver','Dummy','--script',"$integration/run_presentation_smoke.gd")
$cases = [ordered]@{
    window=@('--window-fit')
    normal=@()
    muted=@('--muted')
    double=@('--double-speed')
    'scroll-casts'=@('--scroll-casts')
    'giant-battles'=@('--giant-battles','--double-speed')
    'pve-rewards'=@('--pve-rewards')
    'battle-controls'=@('--battle-controls')
    hands=@('--hands')
    shops=@('--shops')
    'map-events'=@('--map-events')
}
$failed = @()
foreach ($name in $cases.Keys) {
    $shots = (New-Item -ItemType Directory -Path "$run\captures\$name").FullName
    $options = $desktop + @('--') + $cases[$name] + @("--captures=$shots")
    if ($name -notin 'window','normal','muted','double') { $options = @('--fixed-fps','60') + $options }
    try { Invoke-DiceboundReview $name $options }
    catch { $failed += $name; Write-Warning $_.Exception.Message }
}
if ($failed.Count) { throw "Failed desktop checks $($failed -join ', ')" }
```

逐组运行下面的检查并分别核对退出码。原任务中的裸命令 `python scripts/art/pixelize_asset.py check` 已实跑，因[必须提供 paths](../../../../scripts/art/pixelize_asset.py#L386)退出 2。下面三条均实际退出 1。前两条来自 [Godot 说明第 75、282 行](../../../../godot/README.md#L75)，最后一条是扩展诊断，不能取代有明确规格的分组验收。

```powershell
python scripts/art/pixelize_asset.py check godot/assets/battle godot/assets/icons
python scripts/art/pixelize_asset.py check godot/assets/map godot/assets/scrolls godot/assets/rewards
python scripts/art/pixelize_asset.py check godot/assets
```

在 UI、特效、素材阶段，补齐各功能在 960×540、1280×720、1920×1080 的缺失组合。`--resolution` 是初始窗口，部分套件内部会重设窗口或画布。应同时记录实际窗口、逻辑画布和截图尺寸，检查控件矩形、长文案、焦点、手牌翻页、暂停、跳过、恢复、旁观、换席及回座。单靠通过计数无法确认视觉质量。
