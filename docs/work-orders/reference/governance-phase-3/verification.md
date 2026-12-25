# Phase 3 验证明细

2026-12-24 · [交付记录](../../../archive/work-orders/governance-phase-3.md) · [原始块与文案变更](wording.md) · [Stage 0 逐局基线](../governance-stage-0/verification.md)

基线 `4f1c0e4`，最终产品与打包候选 `632ec31`。`94003aa` 只补测试，复测结果见 D 组。Windows 本机，Godot `4.7.2.stable.steam.ed1daf0bf` 和匹配的 4.7.2 导出模板，PowerShell 7.7、Python 3.12。每份快照分别从 Git 导出 `godot`、`scripts` 和 `launcher`。测试工程先导入，打包从另一份未导入的同版本快照开始。日志、截图、临时身份、安装测试和压缩包放在专用验收目录，报告保留结果及复测方法。两版 Git 归档中分别有 418、423 个资源标识，均无重复。Godot 导入后会重写测试副本的 `.import`，包括将 `invite-code.png.import` 标记为 `skip`。两版导入后 182 份 `.import` 逐字节一致。

## A · 依赖、数据与界面

| 检查 | 基线 | 最终候选 |
|---|---:|---:|
| 架构扫描 | 164 文件，0 违规 | 166 文件，0 违规 |
| 单元 | 9,020 | 10,926 |
| 完整入口，headless | 15,012 | 17,430 |
| 带窗口的多人验证工程 | — | 17,434 |
| 卷轴、装备、赐福、词条、敌人、事件 ID | 60 / 88 / 12 / 8 / 21 / 25 | 不变 |
| 213 条正文以句号或引号结尾 | 176 / 2 | 211 / 2 |
| 19 关键词、24 术语、3 成长 | 已登记 | 原定义不变 |

上表计实际运行的检查数。两种完整入口分开计数。两版的单元和完整入口均为 0 失败、0 运行期错误、0 孤儿节点。旧版与只读解析提交 `678cee7` 使用相同目录时，完整加载结果、213 条详情、300 个摘要输入及 24 个武器实例的 JSON 序列化结果逐字节一致，SHA-256 为 `987dcd53d7aac6cd45c44eb27ba6d831228cb9336b1bbb5e7c9faeaa0b3a479f`。

- **文本**　目录、角色、目标和触发条件分别对照生效回调。最终加载结果与 `05721b2` 的目录展开结果相同。对照旧版，213 条详情中有 69 条改变，涉及 64 个 ID。原始写法改变而正文不变的 10 个 ID 为 `fateCrownDecree`、`crackedDieFaceLock`、`rewriteFate`、`oniBlade`、`giantStrength`、`warTycoon`、`treasureHunter`、`dragonScale`、`veteranGuidance`、`guardianInscription`。24 个武器实例均移除了铭刻行末尾的句号。不同实例的强化等级、铭刻数量、女神加成和临时牌标签各自验证。
- **改值**　在独立副本上跑了 297 个额外样例。190 处占位符逐处检查，另测 97 项常驻装备修正、5 个同名赠牌引用、3 次改单颗骰数量、鬼牌售价和换牌档各一次。286 次取规则副本，11 次改术语标签。生化蛞蝓、黑曜镇守者的生效门槛和截断值需联动，两字段同时改时观察新上限，单独改时检查拒绝生成。改值后按条目和行比对预期数字或名称，最后再比对两份原始数据。
- **摘要**　对每张卷轴依次输入默认、战斗、落点、陷阱放置、陷阱触发五类上下文，蛮力投掷使用强化两次的鬼切。300 个输出中 86 个改变，分别为 14、14、0、0、58。末组对所有卷轴强制走陷阱短句分支以定位换行边界，游戏实际只有 4 张陷阱。单独按四张真实牌逐字检查，无多余空行或空白尾行。
- **显示**　选择按钮、提示、读屏字段、整词换行与详情对照。保留同名牌、比点变体、前置标签、标题和解释性提及的区别。空槽和牌背不留上一件物品的名称与说明。读屏检查针对控件字段，没有朗读试听。

## B · 同种子对照和真实回环

[本机旅程](../../../../godot/tests/integration/run_local_journey_smoke.gd)先通过棋盘 363 项，再完成 12 局。两版日志逐字节相同，SHA-256 为 `b4e2ce58ee29b645fbe2720a4c4adddbdb86564e139c5c0c2b824ccc3d341faa`。12 局共 38,247 步、3,304 次换席，第一席胜 3 局，第二席胜 9 局。对照结果与[既有逐局清单](../governance-stage-0/verification.md)一致。本机调试 114 项，事件房 16 个 WebSocket 场景和商栈房 4 个场景通过，覆盖 2、3、4 席和旁观者。

| 种子 | 胜者 | 回合 | 步数 | 换席 |
|---:|---|---:|---:|---:|
| 52 | player2 | 310 | 2357 | 271 |
| 12 | player2 | 254 | 2104 | 125 |
| 1 | player2 | 332 | 2634 | 366 |
| 2 | player2 | 364 | 2717 | 369 |
| 3 | player2 | 612 | 8128 | 454 |
| 15 | player1 | 270 | 2027 | 188 |
| 24 | player2 | 214 | 2030 | 147 |
| 175 | player1 | 232 | 2058 | 272 |
| 564 | player2 | 489 | 6801 | 433 |
| 916 | player2 | 353 | 2805 | 221 |
| 815621826 | player1 | 239 | 1905 | 220 |
| 1829526068 | player2 | 343 | 2681 | 238 |

**多人模拟。** 旧版跑普通入口，最终候选分别跑普通和 `-Capture`。每轮房主检查 404 项，6 局共发出 25,811 次请求、接受 25,665 次。27 个超时阶段，816 次改变、997 次不改变。主机判定、完成顺序、重放、房间释放、最大报文和逐步 JSONL 都与旧版一致。6 份轨迹共 4,412,592 字节，各自的 SHA-256 也与 Stage 0 记录一致。

| 席位 / 种子 | 接受 / 请求 | 胜者 | 最大报文 B | JSONL 字节 | 两版共同 SHA-256 |
|---|---:|---|---:|---:|---|
| 2 / 11 | 2,316 / 2,338 | player1 | 14,684 | 396,393 | `989860753a1fb79658d496ab364afdac20de8acbb2cfb4783dc043b7664efd81` |
| 2 / 6 | 3,694 / 3,718 | player2 | 14,393 | 631,585 | `528ccb4a5862155504e30d49cc818a40f646ec91c9a04d77ade9ffdf389e311f` |
| 3 / 108 | 3,922 / 3,946 | player2 | 16,089 | 671,435 | `2e6592aae30296e9e44d5caa2716005fbfd8415dd93b99edb3ab89b121976959` |
| 3 / 61 | 2,674 / 2,700 | player3 | 17,229 | 455,393 | `f7ec1c39ce166c941b040fe89012802edeb9cbdb14ed2875959763f1a7014d8e` |
| 4 / 1829526068 | 6,279 / 6,304 | player4 | 18,417 | 1,084,055 | `941c80b2039346f04eb62104c2a34ed72db633df9ae106016788b391b53024ad` |
| 4 / 7 | 6,780 / 6,805 | player4 | 18,443 | 1,173,731 | `ccaaf152ef47c0bb28f70d21dc7eaac1683455737e236a0d53f31f53116419ff` |

`simulation.json` 共用同一 Godot 版本与运行平台。基线为 `d96cf43b999535ae6e3ac07fd0efe9ee6c7d4bdee8d3a3693357df7b154b6ce7`，最终普通及截图入口均为 `6c868fae3944a273894ecb78e95014fd9b11147f83a6581526193d688ced5ec2`。比较时只在内存中替换 `versions.content`，完整文件字节与基线相同，没有忽略任何其他字段。

**实际 TCP 回环。** 源码和导出包分别新建一个回环监听，核对进程归属。5 个客户端、2 个并发房间，含交易权限、断线重发、拒绝过期请求、回座和房主离开。房主和来客两个桌面进程从大厅开始，通过 2× → 1×、相同首次移动与退出断言。源码工程的交易取消 / 掉线跳过为 30,049 / 30,103 毫秒，导出包为 30,029 / 30,043 毫秒，均保留原有交易资源并回到原席。超时值和测试等待门槛未改。

[真实回放](../../../../godot/tests/integration/run_room_replay.gd)独立读取上表中各席位的一条轨迹，逐步校验各客户端视图和房间状态。继续使用每席至少 85 毫秒的请求间隔。三局均全员完赛、房间释放、0 运行期错误。

| 席位 / 种子 | 成功操作 | 最后校验位置 | 胜者 | 山脚 / 山腰 / 山顶奖励同步请求 |
|---|---:|---:|---|---|
| 2 / 6 | 3,694 | 3,719 | player2 | 30 / 119 / 224 |
| 3 / 108 | 3,922 | 3,947 | player2 | 65 / 262 / 123 |
| 4 / 1829526068 | 6,279 | 6,305 | player4 | 163 / 217 / 292 |

## C · 导出与双端版本

[协议计算](../../../../godot/scripts/shared/net/room_protocol.gd)依次取规则、目录，分别统一 CRLF 为 LF，求每份文件的 SHA-256。连接两个十六进制摘要，再取 SHA-256。两个版本的协议均为 6。

| 归一化 SHA-256 | `4f1c0e4` | `632ec31` |
|---|---|---|
| 规则 | `6e258c02b33aff2cd6b857b79868ba565ca29179495415bf8dc36d7bd91ba8d1` | 相同 |
| 目录 | `6c59a3feb812a9b75b640f82341b3dc306f22228494c5cf339fd6f5ffdf48cf2` | `f685fb65a1bd3643e5997fadcc078f5879da8f21ab0033d236e9fe82ccab7af3` |
| 内容 | `f9786e7309ee8f596062f7b8e41a17a83ad999141722b47f10f2e7a2f8b3a7b9` | `de1894ad1ee734b8ae3ffd212e2460ac444b23da097ed2033e4888ae110a7432` |

两版三个包的原始规则文件均为 CRLF，直接取包内文件的 SHA-256 得 `249e456b6ffb35db0d0a58c296ad48cd7e4324f14655cbfb8bc16cadfa3a6ba0`。上表是握手计算采用的 LF 口径。6 个 PCK 均用外部探针直接加载并调用 `room_protocol.gd` 的 `versions()`，与源码、模拟报告和两版频道清单一致。

- 5 组隔离覆盖调试包、正式包和正式包带开发标志，以及故意放回调试脚本的两组反例。正式包保持入口关闭，拦截 14 项操作，状态不变。
- Windows 客户端资源 / 文件从 345 / 685 到 347 / 689，保留 `GameClient` 与随项目提供的房间服公钥证书。两平台房间服从 58 / 117 到 60 / 121。房间服没有自动加载客户端、客户端脚本、美术、音频、Shader、测试、调试或签名私钥。三份导出清单均无异常。
- 临时频道使用 `dicebound-test-win64-v1`，版本号仅在本机用作标识。分别解码 `channel.json`，核对提交、协议、内容指纹、运行时包 SHA-256 和每版 8 个客户端文件的大小与摘要。两次使用独立临时密钥。新频道的 17 项启动器测试通过，覆盖验签、错误密钥、安装、真实客户端启动、断网、版本不兼容、损坏包、中断、重定向、修复和回退。没有读取生产签名私钥、修改既有频道或发布。

| 本机验收产物 | 旧版 `0.0.0` SHA-256 | 新版 `0.0.1` SHA-256 |
|---|---|---|
| `Dicebound-LinuxServer-x64.tar.gz` | `770aae51471d53530791ac20f5079cbd53e329f41b7d9a4e0a039140bccb301d` | `fa47f906855bb6d18d679a64acfa570b753206fe6b8cf35cdc432958e5e9238e` |
| `Dicebound-WindowsClient-x64.zip` | `291fd1ec266eb3395b193b9b51ccb521154d28ba8213703d8b7566fa84133ed0` | `3c6e6dae14b0c42118688719df651e499ad54ca31c89e25e87cb85b5a33f4168` |
| `Dicebound-WindowsServer-x64.zip` | `56733a08583614a53da3052332a0dc47b96542e765433be8f569179cdce3d157` | `70ecca23b4ec184ca74b4729ef9b29cd6e7cc84341941ad03068e502629a3f0f` |
| `channel/Dicebound.pck` | `1695d2b8a659d4cb7a8e2e1ab12a7e544da36f926141cbe5502ad8e178b7ef56` | `13d60e660dc2c70b453d6d4d45040fe257cec45691e98cf86fddbc169b282522` |
| `channel/runtime.zip` | `af1dd868357345056372ed4a72d94adfb104b6e35a38df7336649dc80c1ea1ca` | `0f4b8865ba8ba964ee72aa198a715dd5eb6c4ac16aa22d757bd4a7556013f677` |

上表记录本次导出的具体文件，重新压缩可能产生不同的包摘要。旧包、新包和清单在同一验收目录中共存至验证结束。测试签名不可用于生产发布。

| 实际客户端 PCK | 旧 Windows 房间服 | 新 Windows 房间服 |
|---|---|---|
| 旧版 | 成功，在线双人房 | 拒绝，房间为空 |
| 新版 | 拒绝，房间为空 | 成功，在线双人房 |

跨版两次都由真实客户端收到“地图或规则版本不同，请更新游戏内容”。同版检查建房成功、房间码、人数、容量和在线状态。Linux 服务端导出完成并核验包内指纹，未在 Linux 上启动。未连接公网服务器。

## D · 桌面、截图与像素

三种初始尺寸 960×540、1280×720、1920×1080 下，`session` / `map` / `shop` / `battle` 四组各通过 1,712 / 1,858 / 1,379 / 1,588 项。每个尺寸分别启动四个进程。另跑 11 组桌面入口，F11 检查全屏 2880×1800、画布 960×600，返回后均为 960×540。其余十组用相同相对路径对照 420 对截图。

| 组 | 旧版 / 新版检查 | 截图对 | RGBA 一致 | 观察 |
|---|---|---:|---:|---|
| 普通 | 通过 / 通过 | 29 | 24 | 实时采样、档案中的移动骰 |
| 静音 | 通过 / 通过 | 29 | 24 | 实时采样、档案中的移动骰 |
| 双倍速 | 通过 / 通过 | 29 | 22 | 实时采样、档案中的移动骰 |
| 出牌 | 117 / 165 | 14 | 10 | 档案、房间码、落穴、投掷与药剂 |
| 巨型敌人 | 361 / 363 | 90 | 54 | 双骰与多骰数量、战报、首领挑战和情报 |
| PvE 奖励 | 341 / 341 | 23 | 11 | 牌面、装备说明及分行 |
| 战斗控件 | 137 / 137 | 42 | 42 | 一致 |
| 手牌 | 139 / 139 | 48 | 36 | 数量、明细与装备预览 |
| 商栈 | 794 / 794 | 27 | 27 | 一致，全部装备及卷轴预览仍在两行内 |
| 地图事件 | 676 / 676 | 89 | 58 | 规则、检定、扣值与换行 |

- 原始 420 对尺寸一致，308 对像素一致。7 组固定 60 帧专项共 333 对，其中 238 对一致。比较另一个候选 `0945212` 与最终版，333 对中仅 `dragon-challenge-960x540.png` 的抵扣说明区 `[374,302,854,334)` 和 `target.png` 的房间码区域有变化。巨龙挑战将伤害值和抵扣顺序分行，原字号、窗口和按钮保持。页内断言同时核对全文、实际行数和全部可见。
- **随机房间码。** 两版各额外运行一份外置观察脚本。确认页头与各自实际房间码相同后，临时仅将页头显示为“房间 ABCDE”，截取目标牌再恢复。两张 `target.png` 逐字节一致，SHA-256 为 `6463cf96c1de206e80c699f1fc21dc0a1fb2ac400462d749cdf2a6cf7cf666ea`。没有改动房间数据与种子。
- **实时采样。** 另在相同三个模式分别以 `--fixed-fps 120` 对两版复测，6 个进程的原断言均通过。87 对中 84 对像素一致。每组只余 `07b-reward-inventory.png` 的 `[124,320,143,330)` 共 120 个像素不同，对应 `1D6` 改为 `D6`。
- **保底复查。** `94003aa` 在新的归档副本中重新导入。架构 166 个文件、0 违规，单元 10,926 项、完整入口 17,430 项均通过。追加的断言同时排除“生命 -”和“生命 −”。地图事件 676 项通过，89 张 PNG 文件与 `632ec31` 逐字节一致。
- **素材。** 战斗和图标 51/51，地图、卷轴和奖励 27/27，指定游戏目录与默认入口各 158/158，工具单测 10 项。游戏资产无改动。音频使用 Dummy 驱动验证既有断言，未做人耳试听。

## 复测与失败记录

- 开发阶段出现过 GDScript 的类型推断及内部类调用作用域错误。按类型显式声明、把阈值函数放入对应类后重跑。两个反例曾共用一个已改值的规则副本，后一个多报受影响对象。已将深拷贝分开，保留精确的错误定位。
- 一次旧版回退演练误将新断言与旧目录组合，出现 126 处失败。换回同版本断言后，旧版 10,247 项和切换后的 10,857 项单元检查分别通过。首领战败提示实际出现过 `50.0%`，另一个用例仍查找“半血”。复用数值格式化后两个入口都精确校验 50%、向上取整和返回营地。
- 中间候选 `0945212` 的一次 Windows 导出包回环中，房主报 `different first moves`，来客结束正常。当次仅保存不一致结论，没有两席完整的摘要输入，原因未确定。原脚本、相同包直接重跑通过。额外在外置测试副本输出局号、修订号、首次移动事件及摘要，旧版 8 组、中间候选 20 组、最终版 8 组的两席输入和摘要均逐组相同。最终版原脚本的源码、导出包回环也均通过。未调整比较方式、游戏代码、超时或随机源。
- Linux 仅验证打包及 PCK，真实联机仅使用本机回环。没有上线、替换现有发行文件或执行生产回退。所有额外探针独立运行，没有修改验收快照里的程序和断言。

## 精确文字变更

目录提交内的 10 项逐字对照见[狡黠、八张 WO36 卷轴和幸运之枪](wording.md#获准变更的精确期望)。下列为独立展示提交，列出原断言中的相关片段。单位、来源、时机、状态和数值断言都保留。金额与属性使用 U+2212，现有通知、历史、回放和房间状态中的原文不变。

| 用例 | 旧片段 | 新片段 | 原因与保持项 |
|---|---|---|---|
| `test_data_integrity` 蛮力投掷 | 鬼切 · SR<br>直接伤害 7，保留武器 | 鬼切 · SR<br>直接伤害 7，保留武器<br>战斗继续才普攻 | D6。保留武器、当前品质和伤害。无武器仍提示需要装备武器。 |
| `test_scroll_cast` 投掷 | 鬼切、直接伤害 7、保留武器 | 左列三项加“战斗继续才普攻” | D6。增加继续普攻条件。仍要求完整可见。 |
| `test_battle_presentation` 双骰 | 攻击 · D24 | 攻击 · 2D24 | D3。点数 23 和 3，合计仍为 31。 |
| `test_battle_pve` 冻结 | 霜冻侵蚀 · 下一次攻击 -2 | 霜冻侵蚀 · 下一次攻击 −2 | D3。继续核对崩解倒计时 2 / 3 次攻击。 |
| `test_battle_pve` 落骰 | 攻击 · D20 | 攻击 · 2D20 | D3。攻方仍为 22，防守结果仍隐藏。 |
| `test_battle_pve` 刚揭示 | 攻击 D20 · 基础 5 + 骰 17 + 2 − 修正 2 = 22 | 攻击 2D20 · 基础 5 + 骰 17 + 2 − 修正 2 = 22 | D3。保持算式、顺序与对方未揭示。 |
| `test_battle_pve` 切席后 | 攻击 D20 · 基础 5 + 骰 17 + 2 − 修正 2 = 22 | 攻击 2D20 · 基础 5 + 骰 17 + 2 − 修正 2 = 22 | D3。保留公开算式与本席日志，下一场同时排除新旧两种旧记录。 |
| `test_event_choices` 车费 | -30 金币 | −30 金币 | D3。目的地、读屏与扣费相同。 |
| `test_hand_overlay` 出售 | SR ×1、PR ×1 | SR × 1、PR × 1 | D3。两档数量、复核焦点不变。 |
| `test_trade_and_outcome_ui` 交易 | 卷轴 ×1 | 卷轴 × 1 | D3。保留对方余额 50 → 47。 |
| `test_map_events` 落石 | 生命 -2 20 → 18 | 生命 −2 20 → 18 | D3。一次扣血，已保底的样例同时排除 -2 和 −2。 |
| `test_map_events` 冲动消费 | 金币 -15 50 → 35 生命 -2 20 → 18 | 金币 −15 50 → 35 生命 −2 20 → 18 | D3。保留寒铁长枪 R 已装备和原顺序。 |
| `test_map_events` 沼泽 | 下一回合跳过移动骰 | 下个地图回合跳过移动骰 | D6。明确地图行动。 |
| `test_map_events` 厄运 | 持续 5 回合 | 持续 5 回合，另断言攻击 −1、防御 −1 | D3。保留原时长。 |
| `test_map_events` 押注 | 普通骰 1D6 ≥ 5 | 普通骰 D6 ≥ 5 | D3。仍固定掷一颗普通骰，未接入战斗加成。 |
| `test_map_events` 直取贼首 | 生命 -6 | 生命 −6 | D3。额外校验通知仍为“生命 -6”，剩余 14 点生命。 |
| `test_map_events` 先播扣费 | 金币 -15 | 金币 −15 | D3。生命和装备仍未揭晓。 |
| `test_map_events` 再播受伤 | 生命 -2 | 生命 −2 | D3。保留确认按钮可用时机。 |
| `test_map_events` 零金币、1 点生命 | 排除“生命 -” | 同时排除“生命 -”和“生命 −” | D3。保持 1 点生命，仍要求 0 金币、及时收手和寒铁长枪已装备。 |
| `test_map_events` 扣至下限 | 金币 -60 400 → 340 生命 -1 2 → 1 | 金币 −60 400 → 340 生命 −1 2 → 1 | D3。保留铁刺护肩 N 待取舍。 |
| `test_map_scroll_and_inspect_ui` 固定骰 | 异点取高 | 异点取高，同点总和 × 2 | D3、D6。倍率取当前武器参数，额外骰仍被覆盖。 |
| `test_map_scroll_and_inspect_ui` 档案 | 移动 1D6 | 移动 D6 | D3。攻击仍为 4。 |
| `test_scroll_cast` 步步为营 | 移动 1D4 | 移动 D4 | D3。保留赐福图标和装备不能改面断言。 |
| `test_map_scroll_and_inspect_ui` 战败 | 半血 | 战败后恢复至生命上限的 50%（向上取整），返回本阶段营地。 | D5。区分撤退留在原格与不屈意志。 |
| `test_overlay_restore` 首领情报 | 半血 | 战败后恢复至生命上限的 50%（向上取整），返回本阶段营地。 | D5。保留条件排序、钥匙与技能规则。 |

此外，铭刻附注去掉末句号，强化、铭刻、湖中女神三行按实例独立检查。新增完整技能与预警、对手临时牌、交易选择、空装备槽、复用牌背、陷阱分行及所有 24 种武器的亮牌检查。涉及上述文字的断言都保留明确值，无更换种子、缩短等待、扩大容差或跳过检查。

## 复测命令

完整的引擎调用、隐藏窗口等待、逐项检查日志的方法见 [A–D](../governance-stage-0/verification.md#复测命令)及[三档初始窗口](../governance-stage-0/verification.md#三档初始窗口与附加观察)。每版从对应提交将 `godot scripts launcher` 归档两份。下例的 `$src` 是干净副本，`$observed` 是已导入的测试副本，`$qa` 为该版本的独立输出目录。`$engine` 指向匹配模板的 Godot，`$version` 用上表相应测试版本。`$checkout` 指向与客户端打包提交相同、可读取 Git HEAD 的检出目录，启动器从这里取提交号。所有命令都在本机运行，未在构建脚本内设置生产地址。

```powershell
git diff --check 4f1c0e4..94003aa
git diff --name-status 632ec31..94003aa
git diff --name-status 4f1c0e4..94003aa
git log --oneline 4f1c0e4..HEAD -- godot/data
& "$src/scripts/verify/check-multiplayer.ps1" -Godot $engine -OutputDirectory "$qa/multiplayer" -Capture
& "$src/scripts/verify/check-multiplayer.ps1" -Godot $engine -OutputDirectory "$qa/repeat"
& "$observed/scripts/verify/check-room.ps1" -Godot $engine -ReplayDirectory "$qa/multiplayer"
& "$src/scripts/verify/check-export-isolation.ps1" -Godot $engine -OutputDirectory "$qa/isolation"
& "$src/scripts/build/build-room.ps1" -Godot $engine -OutputDirectory "$qa/packages" -Target All -ServerUrl ws://127.0.0.1:8787
& "$checkout/launcher/build.ps1" -ClientZip "$qa/packages/Dicebound-WindowsClient-x64.zip" -OutputDirectory "$qa/channel" -Version $version -TemporaryKey -Test
Expand-Archive -LiteralPath "$qa/packages/Dicebound-WindowsServer-x64.zip" -DestinationPath "$qa/server"
Expand-Archive -LiteralPath "$qa/packages/Dicebound-WindowsClient-x64.zip" -DestinationPath "$qa/client"
& "$observed/scripts/verify/check-room.ps1" -Godot $engine -ServerExe "$qa/server/DiceboundServer.exe" -ClientPack "$qa/client/Dicebound.pck"
python -B scripts/art/pixelize_asset.py check godot/assets/battle godot/assets/icons
python -B scripts/art/pixelize_asset.py check godot/assets/map godot/assets/scrolls godot/assets/rewards
python -B scripts/art/pixelize_asset.py check godot/assets
python -B scripts/art/pixelize_asset.py check
python -B -m unittest discover -s scripts/art -v
```

### 跨版握手

两版各启一个独占的 Windows 房间服，参数为 `--headless --log-file <日志> -- --bind=127.0.0.1 --port=<空闲端口>`。用 `Get-NetTCPConnection` 验证端口属于待测进程。每个房间服各用两版客户端运行以下外置脚本。以 `--headless --main-pack <客户端PCK> --script <探针.gd> -- <端口> <accept或refuse> <独立临时身份路径>` 加载，使用不含项目的独立工作目录。验证完关闭本次启动的房间服。

```gdscript
extends SceneTree
const Wire = preload("res://scripts/shared/net/room_protocol.gd")
var rejection := ""
var joined := false

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var port := args[0]
	var expected := args[1]
	var profile := args[2].replace("\\", "/")
	var client := root.get_node("GameClient")
	client.identity_path = profile
	client.server_url = "ws://127.0.0.1:" + port
	client.room_changed.connect(func(room):
		if room.get("capacity") == 2 and not room.get("code", "").is_empty() and room.get("members", []).size() == 1:
			joined = true)
	client.error_received.connect(func(msg): rejection = msg)
	client.create_room("版本核验", 2)
	var end := Time.get_ticks_msec() + 15000
	while not joined and rejection.is_empty() and Time.get_ticks_msec() < end:
		await process_frame
	var accept: bool = joined and rejection.is_empty() and client.status == "online"
	var refuse: bool = not joined and client.room.is_empty() and rejection == "地图或规则版本不同，请更新游戏内容"
	var ok: bool = accept if expected == "accept" else refuse
	if joined:
		client.leave_room()
	else:
		client.disconnect_from_server()
	await process_frame
	print("Probe ", "PASS " if ok else "FAIL ", expected, " joined=", joined, " reason=", rejection, " ", Wire.versions().content)
	quit(0 if ok else 1)
```

### 目录与摘要

以下脚本输出本次逐字比较的 JSON。对每版分别以 `--headless --path <已导入的godot目录> --script <探针.gd> -- <独立输出路径>` 运行。使用相同的 5 个上下文、24 件武器实例和发行前快照。字节对比中，ID 与技能名一起定位技能，避免同一敌人的多条技能互相覆盖。

```gdscript
extends SceneTree
const Catalog = preload("res://scripts/shared/data/content_catalog.gd")

func _initialize() -> void:
	var catalog := Catalog.load_catalog()
	if catalog.is_empty():
		quit(1)
		return
	var out := {"catalog":catalog, "casts":{}, "details":{}, "instances":{}}
	for table: String in ["scrolls", "equipment", "blessings", "mapEvents", "eliteAffixes", "enemies"]:
		for id: String in catalog[table]:
			var info: Dictionary = catalog[table][id]
			if table == "enemies":
				for a: Dictionary in info.abilities:
					out.details[id + "/" + a.name] = Catalog.detail_text(a)
				continue
			out.details[id] = Catalog.detail_text(info)
			if table == "scrolls":
				var trap := Catalog.trap_effect(info)
				var values := []
				for context: Dictionary in [{}, {"battle":true}, {"landing":"营地"}, {"trapIndex":3, "landing":"营地"}, {"trapEffect":trap}]:
					values.append(Catalog.cast_summary(id, info, context, [{"kind":"oniBlade", "enhanceLevel":2}]))
				out.casts[id] = values
			elif table == "equipment" and info.category == "weapon":
				out.instances[id] = Catalog.equipped_info({"kind":id,"enhanced":true,"inscription":"might","lakeAttackBonus":1}).description
	var file := FileAccess.open(OS.get_cmdline_user_args()[0], FileAccess.WRITE)
	file.store_string(JSON.stringify(out))
	file.close()
	print("Probe PASS ", out.details.size(), " entries / ", out.casts.size(), " casts")
	quit()
```

## 实际文件

以下为 `git diff --name-status 4f1c0e4..94003aa` 逐目录清单。共 52 个文件，包括 23 个产品脚本、18 个测试脚本、5 个新增 UID、1 份 JSON 和 5 份说明。

| 目录 | 文件 |
|---|---|
| `docs/guides/` | `content-extension.md`、`equipment-and-scrolls.md`、`game-rules.md`、`monster-bestiary.md` |
| `docs/work-orders/reference/governance-phase-3/` | 新增 `wording.md` |
| `godot/data/` | `content_catalog.json` |
| `godot/scripts/client/ui/battle/` | `battle_combatant.gd`、`battle_journal.gd`、`battle_panel.gd` |
| `godot/scripts/client/ui/board/` | `roster_panel.gd`、`traveler_stats.gd` |
| `godot/scripts/client/ui/common/` | `item_choices.gd`、`phase_modal.gd` |
| `godot/scripts/client/ui/inspect/` | `inspect_combat.gd`、`inspect_inventory.gd`、`inspect_overlay.gd` |
| `godot/scripts/client/ui/map_event/` | `map_event_overlay.gd`、`map_event_results.gd`、`map_event_view.gd` |
| `godot/scripts/client/ui/overlays/` | `equipment_preview.gd`、`hand_overlay.gd`、`outcome_overlay.gd`、`phase_overlay_router.gd` |
| `godot/scripts/client/ui/trade/` | `trade_side.gd` |
| `godot/scripts/shared/data/` | `card_description.gd`、`content_catalog.gd`、新增 `description_values.gd`、新增 `description_values.gd.uid`、新增 `encounter_values.gd`、新增 `encounter_values.gd.uid`、`scroll_cast_summary.gd` |
| `godot/tests/` | `run_tests.gd` |
| `godot/tests/ui/` | `test_battle_presentation.gd`、`test_battle_pve.gd`、新增 `test_catalog_text.gd`、新增 `test_catalog_text.gd.uid`、`test_event_choices.gd`、`test_giant_battles.gd`、`test_hand_overlay.gd`、`test_map_events.gd`、`test_map_scroll_and_inspect_ui.gd`、`test_overlay_restore.gd`、`test_scroll_cast.gd`、`test_trade_and_outcome_ui.gd` |
| `godot/tests/unit/` | `run_unit_tests.gd`、`test_combat_scrolls.gd`、`test_data_integrity.gd`、新增 `test_descriptions.gd`、新增 `test_descriptions.gd.uid`、新增 `test_equipment_effects.gd`、新增 `test_equipment_effects.gd.uid`、`test_monsters.gd` |

验收提交另新增 `docs/work-orders/governance-phase-3.md` 和本页 `docs/work-orders/reference/governance-phase-3/verification.md`，更新 `docs/work-orders/governance-stage-0.md`、`docs/work-orders/governance-phase-2.md` 与 `docs/godot-migration.md` 的进度链接。
