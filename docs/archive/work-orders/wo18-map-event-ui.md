# WO18 · 地图事件界面重构

**2026-12-13 · 已实现并通过本机验收。** 玩家踩到问号格后，先从插画认出发生了什么，再看清本次得失或下一步选择。普通事件和选择事件改为左图右文，领奖保留大卡面。21 种事件各有一张原创像素插画。

[迁移路线](../../godot-migration.md) · [WO13 地图与领奖](wo13-map-ui-polish.md) · [WO15.5 演出倍速](../../work-orders/wo15.5-improvements.md#第二步验收) · [Godot 客户端](../../../godot/README.md)

## 实机验收

![21 张地图事件插画，按名称和事件 ID 标注](../../work-orders/reference/wo18/event-gallery.png)

| 场景 | 改版前 | 当前实机 |
|---|---|---|
| 普通事件 | [山路落石](../../work-orders/reference/wo18/before-fallingRocks.png) | [损失 2 点生命](../../work-orders/reference/wo18/fallingRocks-960x540.png) · [保留最后 1 点生命](../../work-orders/reference/wo18/survive-960x540.png) · [满血泡温泉](../../work-orders/reference/wo18/hotSpring-960x540.png) |
| 多项结算 | [冲动消费](../../work-orders/reference/wo18/before-impulseBuy.png) | [金币、攻击和生命依次显示](../../work-orders/reference/wo18/impulseBuy-960x540.png) |
| 调和 | [通知](../../work-orders/reference/wo18/before-harmony.png) · [选项](../../work-orders/reference/wo18/before-harmony-choice.png) | [通知](../../work-orders/reference/wo18/harmony-960x540.png) · [强化攻击预览](../../work-orders/reference/wo18/harmony-choice-960x540.png) · [1280×720](../../work-orders/reference/wo18/harmony-choice-1280x720.png) |
| 商会驿站 | [余额不足](../../work-orders/reference/wo18/before-commerceOutpost-choice.png) | [目的地、车费与缺口](../../work-orders/reference/wo18/commerceOutpost-choice-960x540.png) |
| 领奖 | [旅人篝火](../../work-orders/reference/wo18/before-campfire.png) · [石中武器](../../work-orders/reference/wo18/before-weaponInStone.png) | [两张野味](../../work-orders/reference/wo18/campfire-960x540.png) · [旧骑士长剑](../../work-orders/reference/wo18/weaponInStone-960x540.png) |

### 复测结果与预置条件

- Godot 4.8 主场景通过 3,040 项检查，运行错误和孤立节点均为零。其中[地图事件专项](../../../godot/tests/ui/test_map_events.gd)的 320 项检查也在桌面独立通过。覆盖 960×540、1280×720 和 1920×1080 窗口。最后一种按整数倍显示 960×540 画布，检查使用实际画布尺寸。
- [本机双人整局回放](../../../godot/tests/integration/run_local_journey_smoke.gd)通过 309 项棋盘操作检查与 12 局完整对照。两席各胜 6 局，重开前共 22,743 次输入、3,437 次交接。终局重开和新局首掷均通过。
- 21 个首掷种子均由本机房主实际投骰。另将种子 14 的初始生命设为 1 验证保底，种子 68 以 18 点生命入泉，掷出 3 点后只恢复 2 点。种子 100 分别用初始的 50 金币和预置的 100 金币验证禁用与付费。种子 82 覆盖逐条显示、暂停、切速、Esc、零金币和仅剩 1 点生命。
- 种子 89 预置 12 张卷轴，用 Tab 滚到[复制列表末尾](../../work-orders/reference/wo18/scroll-list-960x540.png)，按 Enter 复制一张并保留原牌。同屏调试的五件套会将移动骰变成两颗七面骰，满装备分支使用种子 27 和 110。前者验证[木盾交易预览](../../work-orders/reference/wo18/collector-preview-960x540.png)和[固定的拒绝按钮](../../work-orders/reference/wo18/equipment-list-960x540.png)，后者进入石中武器的装备取舍。交出木盾后基础防御 2 → 3，实际防御仍为 3，与预览一致。
- [四席模拟](../../../godot/tests/support/room_simulation.gd)用种子 58，前三席各预置一张护盾卷轴，四席触发拿来主义。[收牌席](../../work-orders/reference/wo18/requisition-d-960x540.png)能看到三张相同卷轴和各自的来源，[交牌席](../../work-orders/reference/wo18/requisition-a-960x540.png)看到三张牌背。另核对 16 字昵称、切席和私有说明清除。
- [WebSocket 专项](../../../godot/tests/integration/run_event_room.gd)在本机启动房间服，2、3、4 人房分别用种子 9、294、433。各席使用独立客户端连接，二席首掷获得随机卷轴。[领奖人](../../work-orders/reference/wo18/gift-owner.png)断线回座后仍能领取原卡，两次点击只提交一次。双人房另验[等待席](../../work-orders/reference/wo18/gift-observer.png)回座后仍看不到牌面且不能操作。未连接公网，也未做跨设备实测。
- Windows Debug 与 Release 的[临时导出检查](../../../godot/tests/integration/export_isolation_probe.gd)逐张加载 21 份插画，并触发山路落石和旅人篝火。随后与商店界面一起[打包上线](../../guides/server-and-deploy.md#2026-12-13-上线记录)。规则、联机协议和房间服代码均未改动。

[原生 PNG](../../../godot/assets/events/)由内置 ImageGen 分别生成。[生成清单](../../work-orders/reference/wo18/generation.json)记录通用提示词和逐图构图。将方形原稿按事件 ID 命名，用[导入脚本](../../../scripts/art/import-event-art.gd)按最近邻采样为 144×144。普通与选择界面显示 288×288 插画。领奖时按整数倍铺满画面，为人物和物品调整裁切位置。缺图时保留类别图标与操作。

## 改版前的实机画面

基线为 `4f5cea9`，Godot 4.8，本机双人，画布 960×540。下图用于前后对照。表中种子均可在首掷触发。

| 画面 | 首掷种子 | 改版要点 |
|---|---|---|
| [山路落石](../../work-orders/reference/wo18/before-fallingRocks.png) | 14 | 规则与旁白重复报伤害，按钮下方留白超过半个面板。让玩家一眼看到实际损失。 |
| [调和通知](../../work-orders/reference/wo18/before-harmony.png) → [选择方向](../../work-orders/reference/wo18/before-harmony-choice.png) | 27 | 两步保留同一幅场景，选择时直接比较两种交换后的攻防。 |
| [商会驿站](../../work-orders/reference/wo18/before-commerceOutpost-choice.png) | 100 | 当前有 50 金币，车费 100。禁用搭乘时写明还差 50 金币。 |
| [冲动消费](../../work-orders/reference/wo18/before-impulseBuy.png) | 82 | 分开显示实际支付、永久增益和生命损失，去掉重复说明。 |
| [旅人篝火](../../work-orders/reference/wo18/before-campfire.png) · [石中武器](../../work-orders/reference/wo18/before-weaponInStone.png) | 41、38 | 保留两张独立卷轴、装备图标、效果说明和醒目的领取按钮。 |

## 第一步 · 做出三种实机样板

先用「山路落石」「调和」「旅人篝火」确定构图、像素密度、文字层级和动效。三例都通过主场景操作，随后再扩展其余 18 张插画。

### 普通事件

压暗棋盘，中央显示紧凑的像素边框面板。左侧约占四成，放场景插画。右侧按顺序显示类别与图标、事件名、一句场景描述、本次结果和主操作。右上保留「暂时隐藏」。短事件按内容收紧高度，主操作紧跟结果。

| 左侧场景 | 右侧示例 · 种子 14 |
|---|---|
| 峭壁碎石滚落，斗篷旅者侧身躲避。 | **险情　山路落石**<br>头顶传来一声脆响，碎石顺着山坡滚了下来。<br>**生命 −2**　20 → 18　至少保留 1 点生命<br>【继续前行】 |

- 场景短句只交代遭遇。数值按本次可见的结算记录展示，保留骰点、持续回合、保底和永久变化等关键信息。满血泡温泉显示「生命已满」，剩 1 点生命遇落石显示「保留 1 点生命」，不照抄理论增减值。
- 多项结果按发生顺序逐项显示。种子 82 应读作「金币 −15」「基础攻击永久 +1」「生命 −3」。缺少结构化记录时保留该席可见的原旁白，禁止从中文句子猜数值。完整手记沿用现有记录。

### 选择事件

确认通知后保留左图和事件名，只更新右侧问题与选项。每项先写动作，再列收益和代价。收益用绿色、代价用红色，同时保留文字、图标与正负号。鼠标悬停和键盘聚焦显示同一份预览，移开或取消焦点不改变玩家属性。

| 事件 | 选项与反馈 | 边界 |
|---|---|---|
| 调和 | 「强化攻击」「强化防御」「放弃调和」。初始基础攻 5、防 2 时，强化攻击预览为攻 5 → 6、防 2 → 1，强化防御为攻 5 → 4、防 2 → 3。 | 读取当次转换量。来源属性不足时禁用对应方向并说明原因。 |
| 商会驿站 | 展示目的地、车费、持有金币和支付后余额，保留「放弃行程」。 | 余额不足时显示缺口。接受后按原流程前往目标格。 |
| 双子杀手 | 展示可复制卷轴的缩略图、牌名与效果，明确原牌保留。 | 只列候选实例，同名牌按实例提交。无牌时走通知，不增加放弃选项。 |
| 武器收藏家 | 展示可交出的装备及效果，写明永久失去所选装备、基础防御永久 +1，保留「拒绝交易」。 | 区分基础防御和卸装后的实际属性。无装备时走通知。 |

长列表仅滚动候选区，焦点跟随滚动，标题和已有的拒绝或放弃按钮保持可见。禁用理由无需悬停即可读取。

### 奖励事件

沿用居中金色标题、双倍卷轴卡面、装备与金币图标、物品说明和底部确认区。事件插画作为压暗的背景，主体避开物品和文字。入场直接展示奖励，无需多点一次确认。

- 「旅人篝火」同一句旁白只显示一次，两张「野味」都保留。「拿来主义」保留每张卷轴的来源。装备满槽时标明待选择，按钮为「处理装备」。
- 类别决定配色。只有本次确有可展示物品、金币或待选择装备时才套用领奖布局。「商会驿站」「精英猎手」以及无人交牌的「拿来主义」仍显示通知和对应操作。

## 第二步 · 补齐 21 张插画

以[内容目录](../../../godot/data/content_catalog.json)的 `mapEvents` 为准。下表列出插画构图建议和可复现的首掷种子。每个事件 ID 对应一张独立原画，同一事件的通知和选择共用它。类别用文字与图标辅助识别。

| 类别与强调色 | 事件 | 事件 ID | 首掷种子 | 画面主体 |
|---|---|---|---|---|
| 休整 · 翠绿 | 山涧温泉 | `hotSpring` | 68 | 岩池升起蒸汽 |
| 休整 · 翠绿 | 山路喘息 | `roadsideRespite` | 16 | 树荫下卸下的行囊 |
| 险情 · 暗红 | 山路落石 | `fallingRocks` | 14 | 崖上滚落的碎石 |
| 险情 · 暗红 | 泥泞沼泽 | `mire` | 285 | 靴子陷入泥潭 |
| 险情 · 暗红 | 厄运附体 | `doomPossession` | 51 | 黑雾缠住旅者 |
| 险情 · 暗红 | 冲动消费 | `impulseBuy` | 82 | 摊主亮出锋利的货品 |
| 机遇 · 金黄 | 遗失的钱袋 | `lostPurse` | 4 | 草丛里散开的钱袋 |
| 机遇 · 金黄 | 金钱雨 | `coinRain` | 24 | 金币穿过林冠 |
| 机遇 · 金黄 | 旅人馈赠 | `travelerGift` | 9 | 陌生旅人递出封好的卷轴 |
| 机遇 · 金黄 | 旅人篝火 | `campfire` | 41 | 围炉分食的旅人 |
| 机遇 · 金黄 | 石中武器 | `weaponInStone` | 38 | 裂石中透出的金光 |
| 机遇 · 金黄 | 冒险者遗骸 | `fallenAdventurer` | 132 | 破旧背囊与遗落的盔甲 |
| 机遇 · 金黄 | 拿来主义 | `requisition` | 139 | 几只手伸向摊开的行囊 |
| 机遇 · 金黄 | 双子杀手 | `twinSlayer` | 89 | 镜像双子与卷轴倒影 |
| 机遇 · 金黄 | 武器收藏家 | `weaponCollector` | 103 | 收藏家在陈列架前验货 |
| 机遇 · 金黄 | 商会驿站 | `commerceOutpost` | 100 | 正要启程的驮队 |
| 机遇 · 金黄 | 精英猎手 | `eliteHunter` | 21 | 猎手指向巨大的足迹 |
| 际遇 · 紫色 | 守护碑铭 | `guardianInscription` | 123 | 石碑浮现盾形光纹 |
| 际遇 · 紫色 | 武者指点 | `veteranGuidance` | 151 | 老武者在山道示范招式 |
| 际遇 · 紫色 | 调和 | `harmony` | 27 | 剑与盾悬在天平两端 |
| 赌局 · 琥珀 | 赌场转盘 | `casinoRoulette` | 232 | 灯下的转盘与筹码 |

延续[棋盘](../../work-orders/reference/wo13/map-foothill.png)与[战斗场景](../../../godot/assets/battle/backgrounds/)的像素风格。统一画幅，使用最近邻采样和整数倍缩放。插画中不画文字、按钮、随机奖励或可识别的暗牌。

交付原生尺寸 PNG、按 ID 标注的总览图和素材来源记录。对照内容目录逐项检查缺图、重图和未使用的图。缺图时回退到类别图标，玩家仍能读完事件并继续操作。

## 第三步 · 接入与验收

本单只改 Godot 客户端的地图事件展示。沿用[规则结算](../../../godot/scripts/shared/rules/map_events.gd)、[按席位裁剪的视图](../../../godot/scripts/shared/rules/multiplayer.gd)和现有联机协议。抽取概率、数值、操作权限、手记及旧 Web 版保持不变。商店、赌场、装备取舍和战斗只核对交接。

| 入口 | 实施要求 |
|---|---|
| [事件弹层](../../../godot/scripts/client/ui/map_event/map_event_overlay.gd) | `mapEventNotice` 使用 `notice.kind`，后续四类选择使用 `choice.eventKind` 取图。确认仍提交 `acknowledgeMapEvent`，按房主返回的阶段进入选择、赌场、装备取舍或目标格结算。 |
| [共用领奖布局](../../../godot/scripts/client/ui/common/reward_modal.gd) · [物品展示](../../../godot/scripts/client/ui/common/pve_loot_cards.gd) | 事件背景只在事件领奖时生效。复用现有发放记录、暗牌牌背与领取操作。切换回普通通知时清空上一轮物品和背景。 |
| [主场景](../../../godot/scripts/client/main.gd) · [演出控制](../../../godot/scripts/client/playback/playback_controller.gd) | 等落点和 `revealAfterEventId` 边界满足后再淡入，沿用 1×、2× 和暂停。结算中锁定提交。Esc 仅跳过演出，隐藏、恢复和同一通知刷新不重播、不代选。 |

### 完成条件

- [x] **三类画面**　在 960×540、1280×720 画布及默认 1920×1080 双倍窗口检查。标题、长昵称、结果、插画与操作无重叠或裁切。短事件和调和无需滚动。长列表用鼠标和 Tab、Enter 都能完成选择。
- [x] **21 种事件**　逐个跑首掷样例，核对事件名、类别、插画、实际结果及下一步。另测生命保底、满血恢复、多项得失、多张奖励、装备满槽、精英格与赌场交接。
- [x] **四种选择**　核对提交参数和禁用状态。种子 89、103、139 首掷为空手分支，另预置可复制卷轴、可交易装备和多名持牌对手。补测车费刚好足够和基础属性为零。
- [x] **本机和联机**　本机双人换席清除旧图、焦点和私有说明。联机 2–4 席只允许当事人操作，等待席仅见公开内容。双客户端核对暗牌、断线回座、重复广播和连续点击，确保不泄露牌面、不重复提交或发奖。
- [x] **恢复与回归**　通知、选择、领奖均可暂时隐藏并从棋盘或档案恢复。两档倍速、暂停和跳过均不改变结算。共用弹层的宝箱、战斗奖励与赐福显示正常。
- [x] **交付证据**　扩展[事件交互测试](../../../godot/tests/ui/test_map_scroll_and_inspect_ui.gd)，运行[主场景回归](../../../godot/tests/run_tests.gd)。在本单附改版前后同种子截图、21 图总览、两席可见内容对照及测试结果，注明预置条件和未测项。

### 复现与回归命令

在仓库根目录使用 Godot 4.8。首条命令启动后选「本机双人」，掷第一次移动骰。替换种子可复现表内其他事件。后续命令分别运行主场景、桌面专项和本机 WebSocket 专项。桌面专项将截图保存到独立目录。

```powershell
godot --path godot --resolution 960x540 -- --local-seed=14
godot --headless --path godot --script res://tests/run_tests.gd
$shots = (New-Item -ItemType Directory -Force -Path 'node_modules/.cache/wo18-shots').FullName
godot --path godot --resolution 960x540 --audio-driver Dummy --script res://tests/run_presentation_smoke.gd -- --map-events "--captures=$shots"
godot --path godot --resolution 960x540 --audio-driver Dummy --script res://tests/run_event_room.gd -- "--captures=$shots"
```

[本机双人整局对照](wo14-local-game.md#复测命令) · [Windows 导出复测](wo15-local-debug.md#复测命令)
