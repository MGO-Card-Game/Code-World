# WO10-M3 · Godot 本机整局规则执行方案

**已执行，48 局双遍对照通过。** 下文保留实施时的基线与步骤。2、3、4 席指规则回放的测试组合，Godot 本机同屏入口固定 2 人。[整局核验记录](wo10-m3.md)

**目标**　在 2、3、4 席本机对局中，从开局走到胜利、房主重开并接受下一手。Godot 与 TypeScript 对每个输入的授权、是否接受、完整状态、行动者及各席视图应一致。正式验收使用 16 个固定种子 × 3 种席数，共 48 局，逐输入比对两遍。

**实施起点**　在 `D:\Code\Code-World` 从 `main` 的 `e13d43c` 新建 `feat/wo10-m3`。该基线已合入 M1、M2，Fast 两遍通过。M2 审查记录中，48 局首次差异分别落在地图事件 32 局、相遇 9 局、商店 6 局、地图卷轴 1 局。先实现商店和赌场，地图事件即可复用这两个阶段。地图卷轴放在最后，以便换位和决斗走完整的相遇、战斗和落点结算。[M2 审阅记录](wo10-m2.md) · [本机规则目录](../../godot/scripts/shared/rules/)

## 提交顺序

基线 reducer 已接通 13/33 种 `GameAction`，注册表已有 79/114 个 handler。每行是一个原子提交，包含实现、对应测试和 Godot 生成的文件。该提交独立通过 Fast 后再开始下一行。[TS 动作定义](../../src/game/types.ts) · [TS 动作分发](../../src/game/engine.ts) · [Godot 动作分发](../../godot/scripts/shared/rules/engine.gd)

| 提交 | 新接通的动作 | 累计动作 |
|---|---|---:|
| 1 · 商店、营地旅商与赌场 | `buyShopItem`、`buyShopOffer`、`leaveShop`、`spinCasino`、`acknowledgeCasinoResult`、`leaveCasino` | 19/33 |
| 2 · 地图事件 | `acknowledgeMapEvent`、`chooseMapEventScroll`、`chooseMapEventEquipment`、`chooseMapEventTravel`、`chooseMapEventHarmony` | 24/33 |
| 3 · 相遇、PvP 与战败代价 | `chooseEncounterOpponent`、`chooseEncounterIntent`、`choosePvpPenalty`，并扩展已有的 `submitScrollChoice` 和 `chooseBlessing` | 27/33 |
| 4 · 双人交易 | `submitTradeOffer`、`confirmTrade`、`cancelTrade` | 30/33 |
| 5 · 地图卷轴 | `useMapScroll`、`chooseScrollTarget`、`chooseScrollDiscard` | 33/33 |

### 共用约束与差分方法

- 以本分支的 `src/game/` 为行为基准，`src/` 下的 TS 业务代码保持只读。沿用 `godot/data/rules_data.json`、`content_catalog.json` 和现有导出器。若某条定向样本证实缺少声明式参数，先停下，报告内容 ID、输入、TS 所读参数及现有导出字段。
- `engine.gd` 继续用 `State.clone_game_state(state)` 创建草稿，共享只读地图。非法动作返回原状态对象。遇到尚待后续提交实现的分支，走 `Handlers.reject` 丢弃整份草稿。测试同时核对原对象、随机游标、实例与事件编号、历史和各席视图，并验证合法重试。[草稿结算](../../godot/scripts/shared/rules/action_result.gd)
- 沿用 M2b 的 TS 序列格式。可在 `scripts/wo10/m3-cases.ts` 按提交补样本，由 `scripts/export-wo10-traces.ts` 导出。每步让真实 `gameReducer` 产生接受结果和预期快照，再由 `godot/tests/run_m1_fast.gd` 从同一初态连续执行，逐字段比较。记录席数、种子或定向初态、动作顺序及实际触发的内容 ID。[M2b 样本](../../scripts/wo10/m2-rewards.ts) · [Fast 套件](../../godot/tests/run_m1_fast.gd)
- 相遇、PvP 和交易另用绑定席位的 `LocalHost.submit` 验证错误席位、双方提交次序互换、同侧重复提交，以及同一连接重发同一请求 ID 时的状态与回执。按席核对 `canAct` 和 `viewFor`，包括第三、第四席可见的暗选状态、事件和旁白。[本机房主](../../godot/scripts/client/session/local_host.gd) · [TS 授权与投影](../../src/game/multiplayer.ts)
- 所有新增 `.gd` 由 Godot 导入生成同名 `.uid`，两者随对应提交一起入库。

## 提交 1 · 商店、营地旅商与赌场

`economy.gd` 补齐 `round_gold`、`can_use_shop`、`buy_shop_item`。营地旅商只接受当前行动者在 `turnComplete` 且位于本阶段营地或守关门时的购买。定向测试覆盖回血、购卷轴、满血买治疗、金币不足及位置错误，核对实际扣款、回血量和卷轴旁白。[经济规则](../../src/game/economy.ts)

新增 `shop.gd`、`casino.gd`，在 `tiles.gd` 接商店格，在 `engine.gd` 接本提交六个动作，在 `rewards.gd` 的 `resume_after_equipment_choice` 接回 `shop` 和 `casino`。赌场入口随提交 2 的事件落地，本提交可从 TS 赌场阶段样本开始。[商店](../../src/game/shop.ts) · [赌场](../../src/game/casino.ts) · [装备选择后的恢复](../../src/game/rewards.ts)

| 路径 | Fast 验收证据 |
|---|---|
| 随机商店 | `roll_shop_stock` 按卷轴、四类装备、成长的顺序生成货架。对照 `variable_shop_price`、`stat_growth_shop_price` 的取整、货架 ID 与 RNG。购卷轴核对本人及旁观视图。购买成长递增 `statPurchases`，下次生成货架使用新价格。 |
| 商店满槽 | 购买后商品已标记 `sold`，`equipmentChoice.resume.shop` 携带本次货架。替换或分解后回到同一货架，金币只扣一次。重复购买拒收，`leave_shop` 结束回合。 |
| 赌场 | `casino_spin_price`、`spin_casino` 覆盖 `bust/gold/scroll/equipment/statGrowth`。金币奖先按本次价格乘赔率并 `round_gold`，再走获得倍率。核对下注、`spins`、奖项、暗牌、下次价格和离场。赌场成长独立于商店购买计数。 |
| 赌场满槽 | `equipmentChoice.resume.casino` 保留已增加的 `spins` 和本次 `result`。恢复后先 `acknowledge_casino_result` 才能再转或 `leave_casino`，不重复扣费。 |

将 `_unsupported_reward_resume` 对商店、赌场的旧拒收断言替换为上述真实恢复序列。另以未知 `resume.kind` 保留“草稿已分解装备、随后拒收并回滚”的测试。

## 提交 2 · 地图事件与 35 个旁白 handler

新增 `map_events.gd` 和 `content/events.gd`。前者实现 `resolve_random_map_event`、`apply_map_event_effect` 和五个事件动作，`tiles.gd` 接事件格。后者按 `rules_data.json.handlers` 的完整 ID，在 `handlers.gd` 注册 35 个 `events.*` 旁白回调，经注册表取回文字。验收逐项核对 114 个已声明 ID 的绑定，另按实际触发记录旁白与效果证据。[事件结算](../../src/game/mapEvents.ts) · [事件定义](../../src/game/content/events/) · [handler 注册表](../../godot/scripts/shared/rules/handlers.gd)

| 21 个事件用到的 17 种效果 | 实现与定向验收 |
|---|---|
| `heal`、`damage`、`grantGold`、`loseGold`、`adjustBaseStat` | 按区域有序权重抽事件。`resolveAmount` 的固定值不耗 RNG，掷骰值消耗 `dice` 次。核对掷出值、实际变化量和旁白。用 `impulseBuy` 验证组合效果的执行顺序。 |
| `grantResource`、`grantScroll`、`grantEquipment`、`takeScrollFromEachOpponent` | `resources.gd` 补 `grant_map_event_resource` 的卷轴、装备、随机资源分支。事件的 `grantEquipment` 效果读取装备类别及显式/缺省品质。用 `campfire` 验证指名发两张牌和逐条 `rewardSecret`，用 `requisition` 验证按 `turnOrder` 从有牌对手处收牌及空手旁白。 |
| `skipNextMovement`、`applyTimedStatPenalty` | 验证跳过移动、`doomPossession` 在本人回合计时、重复施加时刷新，以及到期后的派生属性。 |
| `duplicateOwnedScroll`、`exchangeEquipmentForDefense`、`offerBaseStatConversion` | 用 `twinSlayer`、`weaponCollector`、`harmony` 核对候选实例、选定后的资源或属性变化，并覆盖各效果定义的空候选、放弃和非法输入分支。 |
| `teleportToNextTile`、`offerPaidTravelToNextTile`、`enterCasino` | `nextTileOfType` 在本区域沿前进方向寻找最近目标。验证 `eliteHunter`、`commerceOutpost` 接受或放弃付费旅行、余额不足，以及事件确认后进入 `casino`。 |

事件先生成 `mapEventNotice`。从本次动作的 `lastEvents` 顺序取得旁白，保留 `secret`、`revealAfterEventId` 和接下来要恢复的阶段。覆盖 `mapEventScrollChoice`、`mapEventEquipmentChoice`、`mapEventTravelChoice`、`mapEventHarmonyChoice`，也覆盖事件引发的满槽装备与赌场。按 TS 处理不可用行动者跳过通知的条件。

**延迟落点。** `acknowledgeMapEvent` 和 `chooseMapEventTravel` 经 `Result.settle_action_result` 兑现落点。`eliteHunter` 的通知恢复携带 `checkEncounter: true`。`commerceOutpost` 接受旅行返回 `{resolveTile}`，使用默认 `false`。提交 2 验证无人精英格和同格有人的商店。有人占据的非安全精英格此时仍按未实现相遇回滚，提交 3 再验证进入相遇阶段。

**回滚探针。** `Handlers.Registry.new()` 自带默认绑定。在测试的规则副本中加入一个只声明、未绑定的假 ID，并让真实移动动作在推进 RNG、发出事件后命中它。分别断言已声明未实现、完全未知 ID、合法条件返回 `false` 三种结果。移除对 `events.campfire.effects.0.narration` 尚未实现的假设，保留整步回滚、错误 ID 与合法重试断言。

## 提交 3 · 相遇、PvP 战斗与战败代价

新增 `encounters.gd` 和 `pvp_penalty.gd`，扩展 `tiles.gd`、`pve.gd`、`battle_round.gd` 和 `engine.gd`。在本提交将 `consume_scroll`、`consume_scrolls` 提到 `resources.gd`，战斗与提交 5 的地图卷轴共用实例删除及 `scrollConsumed` 事件。[相遇规则](../../src/game/encounters.ts) · [战斗生命周期](../../src/game/battle.ts) · [战斗回合](../../src/game/battleRound.ts) · [代价结算](../../src/game/pvpPenalty.ts)

1. **相遇。** 在 `start_encounter_decision`、`choose_encounter_opponent`、`choose_encounter_intent` 中接通三条路径。非安全格有一名可用对手，进入 `encounterDecision`。有多名则进 `encounterChoice`，锁定并复核候选。`battle` 意图立即开战，非战斗意图等待对席，`greet + greet` 和 `trade + greet` 回到原格继续结算。双方都选 `trade` 时，本提交暂用 `Handlers.reject` 回滚第二次意图，保留第一次已接受的选择。
2. **双侧战斗。** 以 `aPlayerId/bPlayerId` 取双方名字、先攻、派生属性与装备。两侧均从 `pending` 开始，双方提交后按攻守顺序结算。在适用侧执行 `onBattleStart`、`onScrollUsed`、`beforeRoll`、赐福修正、`afterRoll`、`afterOpposedRoll`、`afterDefensiveOpposedRoll`、`beforeDamage` 和动态 `modifiers`。PvP 攻守中的伤害与治疗只改 `battle.hpA/hpB`，保留 PvE 的 `syncPveHp` 行为。终战回收临时卷轴和 `battleMemo`，核对 `battleStarted` 与 `battleEnded(outcome: "pvpDecided")`。
3. **先处理赐福，再支付代价。** `finish_pvp` 先判定败方有无可支付代价，再取下其最早持有的赐福。赢家有槽时走 `receiveTransferredBlessing` 的转移事件，满槽时进 `blessingChoice(source: "pvp")`。即使代价已豁免，满槽的赢家仍先决定替换或放弃赐福。
4. **代价与恢复。** `choose_pvp_penalty` 接受 `gold`、`hp`、`resource`，其中资源可选卷轴或装备。`economy.gd` 补 `pvp_gold_transfer_amount`、`transfer_gold`、`transfer_pvp_gold`。满槽装备带 `source: "transfer"`，保留实例 ID。常规相遇回原格且跳过相遇复查，决斗卷轴的 `pvpResume: "turnComplete"` 直接结束回合。`submitScrollChoice` 成功后调用 `settle_waived_pvp_penalty`。PvP 赐福选择结束后，依 TS 处理免罚及 `settle_unavailable_pvp_penalty` 的金币、生命、卷轴、装备自动支付顺序，并核对不可用败方为当前行动者时的回合推进。

**Fast 验收。** 覆盖三人同格选对手、战斗意图打断待选交易、友好招呼后的落点，以及提交 2 的精英格相遇。互换双侧先攻和提交顺序，检查暗选期间当事人与旁观席视图。专测 B 方先攻，攻方卷轴提前结束战斗，守方已选的普通卷轴仍在手里。验证金币、生命、两类资源、满槽装备与赐福、无可付代价和不可用败方。用真实 PvP 赐福序列替换 `_invalid_growth_and_pvp_blessing` 中原有的 PvP 拒收断言，保留非法成长回滚。决斗恢复可先用带 `pvpResume` 的 TS 状态验证，提交 5 再从用牌入口走通。

## 提交 4 · 双人交易

新增 `trading.gd`，实现 `create_trade_offer`、`trade_offer_has_value`、`trade_equipment_capacity_error`、`execute_trade`、`submit_trade_offer`、`confirm_trade`、`cancel_trade`。`encounters.gd` 将双方 `trade` 接入 `tradeOffer`。三个交易动作经 `Result.settle_action_result` 处理返回的落点。[交易规则](../../src/game/trading.ts) · [当事人与旁观席投影](../../src/game/multiplayer.ts)

| 输入或阶段 | 预期结果与 Fast 断言 |
|---|---|
| 任一方提交空报价、非法金币、重复实例或他人物品 | 每一方自己的报价都须有价值。非法报价返回原状态，保留此前对方的有效报价。 |
| 两份报价有效，但交换后超出装备分类槽位 | **接受第二次报价动作**，阶段仍为 `tradeOffer`。双方回到 `pending`，设置 `trade.error` 并写历史。调整报价后可进入确认。 |
| 第一次确认、第二次确认 | 第一次只记录确认。第二次复核双方持有物、金币、槽位后成交。核对净金币差、`scrollTransferred`、`equipmentTransferred` 与旁白。同类生命装备交换时，先给双方装入收到的装备且不随上限回血，再卸下交出的装备。 |
| 取消、确认或成交失败后的落点 | 报价阶段用 `cancelTrade`，确认阶段用 `confirmTrade(accept: false)`。双确认时资源已变化会记取消历史。上述收尾路径均核对原格结算。 |
| 第三席查看交易 | 按 `a7228e4` 的行为核对报价阶段的提交状态、确认阶段的卷轴牌背，以及成交后的 `message`、`history` 与旁白事件。当事双方可见牌名，旁观席可见卷轴数量。 |

## 提交 5 · 地图卷轴与整局回放

`map_actions.gd` 实现 `use_map_scroll`、`choose_scroll_target`、`choose_scroll_discard`，`engine.gd` 接最后三个动作，复用提交 3 的卷轴消费函数。按 TS 验证用牌阶段、实例归属、可用时机、候选和落点参数。[地图动作](../../src/game/mapActions.ts) · [移动与定位](../../src/game/movement.ts) · [卷轴定义](../../src/game/content/scrolls/)

| 卡牌 | Fast 验收证据 |
|---|---|
| `remoteDice`、`leapForward`、`somersault` | 指定合法骰面或按固定格数逐格前进，核对经过营地、守关门拦截、圈数、移动事件和落点。 |
| `withinReach`、`shortRangeTeleportCharm`、`anywhereDoor`、`townPortal`、`retrace` | 前两张校验相对距离，任意门校验同区域绝对格号。直达只结算落点，验证落在营地或守关门的效果。回城额外计一圈，折返要求上次停留点与当前点不同且同区域。 |
| `firstAidBandage`、`gameMeat`、`regenerativeTonic`、`battlefieldMedicine` | 核对回血、满血拒收和阶段。战地药剂的 `heal + forfeitMovement` 在移前使用后结束回合，移后使用拒收。 |
| `tripwire`、`caltrop`、`extortion`、`plunder`、`moonwalk`、`disarm` | 依效果从 `turnOrder` 生成并锁定候选。零目标拒收。**一个或多个候选均先进入 `scrollTargetChoice`**。核对强制骰、移动惩罚、金币或卷轴转移。`moonwalk` 使目标后退两格。双席 `disarm` 仍须选人，随后进 `scrollDiscardChoice`，由目标席弃牌并回到保存的阶段。 |
| `bodySwap`、`duelContract` | 用牌代替本次移动。换位只限同区域，双方产生移动事件，只结算出牌者的新格。决斗从选人进入原地 PvP，完整走到 `turnComplete`。 |

按 TS 的精确时机调用地图装备 `onScrollUsed`。用 `frayedBracers`、`blackSunShard` 验证扣血下限 1。目标牌在出牌并进入选人阶段时支付一次，随后选人、弃牌均不再次扣费。收口时逐项核对 33 个动作的 reducer 分发与原有席位授权。

## 验证命令与交付

**每个提交。** 在仓库根目录用 PowerShell 执行。新增脚本先导入以取得 `.uid`，将实现与测试一同提交。每次提交后复跑导入与 Fast，确认两遍通过、运行时错误与孤儿节点均为零。

```powershell
Set-Location -LiteralPath 'D:\Code\Code-World'
$g = 'F:\SteamLibrary\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe'
$import = Start-Process -FilePath $g -ArgumentList '--headless --path godot --editor --quit-after 2' -WindowStyle Hidden -Wait -PassThru
if ($import.ExitCode -ne 0) { throw "Godot 导入失败，退出码 $($import.ExitCode)" }
.\scripts\check-wo10.ps1 -Tier Fast -Godot $g
```

**第五次提交后的回归。** 在同一 PowerShell 会话中记录 Vitest 通过数、Godot 主场景检查数和退出结果。

```powershell
npm.cmd test
if ($LASTEXITCODE -ne 0) { throw 'Vitest 回归失败' }
$sceneLog = Join-Path (Get-Location) 'node_modules\.cache\wo10-m3-scene.log'
$sceneArgs = '--headless --path godot --log-file "{0}" --script res://tests/run_tests.gd' -f $sceneLog
$scene = Start-Process -FilePath $g -ArgumentList $sceneArgs -WindowStyle Hidden -Wait -PassThru
Get-Content -LiteralPath $sceneLog -Tail 8
if ($scene.ExitCode -ne 0) { throw "Godot 主场景回归失败，退出码 $($scene.ExitCode)" }
```

**建议抽跑两局。** 选双席种子 `3470057595`（1,279 个输入）和四席种子 `0`（2,393 个输入）。方案审阅时已对照当前 TS 核实两份参考日志，共 3,672 个输入，接受过全部 33 种动作。实施后用以下命令取得 **Godot** 回放结果。`$journalDir` 指向已有完整 TS 日志目录，以下为本机缓存路径。

```powershell
$journalDir = '.\node_modules\.cache\wo10-m2a-audit'
foreach ($name in 'trace-2-3470057595', 'trace-4-0') {
    $journal = (Resolve-Path -LiteralPath (Join-Path $journalDir "$name.jsonl")).Path
    $dump = Join-Path (Split-Path -Parent $journal) "$name-m3-actual.json"
    $log = Join-Path (Split-Path -Parent $journal) "$name-m3.log"
    $replayArgs = '--headless --path godot --log-file "{0}" --script res://tests/run_wo10_journal.gd -- "--journal={1}" "--dump={2}"' -f $log, $journal, $dump
    $replay = Start-Process -FilePath $g -ArgumentList $replayArgs -WindowStyle Hidden -Wait -PassThru
    if ($replay.ExitCode -ne 0 -or -not (Select-String -LiteralPath $log -Pattern '^WO10 journal PASS' -Quiet)) { throw "回放失败，请查看 $log" }
}
```

**正式验收由审查方执行。** 在五个提交交付后运行 `.\scripts\check-wo10.ps1 -Tier Acceptance -Godot $g`，核对 48 局均走到终局、房主重开并接受下一手，两遍逐输入零差异。审查方负责代码审阅及 M3 审阅报告。[分层验证脚本](../../scripts/check-wo10.ps1) · [原生整局回放](../../godot/tests/run_wo10_journal.gd)

**实施方交付清单**

- 列出五个 commit hash、对应改动文件和新增 `.uid`，附每个提交的 Fast 结果及最终回归日志位置。
- 按「模块或内容 ID × 触发条件 × TS 差分证据」列出新增覆盖。写明种子或初态、操作席、动作及被核对的状态字段、事件顺序或各席视图。114/114 的注册检查与 33/33 的分发检查单独列出。
- 若执行整局抽测，按席数、种子、已匹配输入数记录结果。若有差异，附首差输入、操作席、字段路径和 TS/Godot 两值。正式 48 局结论以审查方记录为准。
