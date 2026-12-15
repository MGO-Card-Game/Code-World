# WO13 工单 · 《骰境登峰》地图界面优化

**七个阶段已完成。** Godot 客户端已接入三地环路、独立关隘、玩家反馈、移动演出和 52 种卷轴插图。领奖时压暗地图，直接展示卷轴卡面和物品图标。基准画布为 `960×540`。本工单没有改动游戏规则、抽取概率或联机协议。

[山脚荒径](../../work-orders/reference/wo13/map-foothill.png) · [云雾山腰](../../work-orders/reference/wo13/map-mountainside.png) · [雷鸣峰顶](../../work-orders/reference/wo13/map-summit.png) · [卷轴图鉴](../../work-orders/reference/wo13/scroll-gallery.png) · [验收记录](#验收记录)

![本机四人局，岚风旅者开箱，收起领奖画面，返回领取并交接回合。](../../work-orders/reference/wo13/reward-turn.png)

这段 10.5 秒的动图来自本机规则引擎的四人测试局，种子为 `162`。岚风旅者从 1 号营地掷出 5 点，在 6 号「旧木宝箱」获得寒霜钉和 50 金币。点「暂时隐藏」可核对背包，再点「查看宝箱收获」回到同一份奖励。换手后，本席仍能看到所在格、沿路距门 26 格和绕场进度。[对照阶段六的同一局](../../work-orders/reference/wo13/map-turn.png)

## 交互基线

[优化前的中央移动骰动图](../../work-orders/reference/wo13/central-roll.png) · [原骰面落定画面](../../work-orders/reference/wo13/rolling.png) · [原首领情报](../../work-orders/reference/wo13/gate-intel.png)。距离只描述路线，不预测骰点、实际落点或挑战资格。

| 已确定的设计 | 后续改动需保留的行为 |
|---|---|
| 全屏棋盘 | 每区 32 个路点按前进顺序闭合。棋子站在环路内侧。普通格常驻图标，悬停显示编号、地名和驻留玩家。 |
| 四角围坐 | 首次入座的本地玩家在左下角，双人对坐，本机交接时座位固定。名字旁显示绕场进度，下方依次显示基础攻击、基础防御和金币。 |
| 开口血环 | 红色血环下沿显示当前生命和上限。行动者头像放大约 18%，下沿亮起金色弧光，棋子脚下同步亮起金圈。换手时属性与点击区域不移动。 |
| 守关门 | 门外侧显示小首领与名称，内侧留给棋子。点门格或小首领可查看完整立绘、属性、技能和挑战规则。购买钥匙与发起挑战仍由独立的「首领入口」处理。 |
| 中央移动骰 | 只有本席能掷骰时显示。骰面保持原色，金色边框循环明暗变化，无按钮文字与悬停文案。点数和骰子数量以对局事件为准。 |
| 共用中央区域 | 等待或行动结束时显示本席所在格、沿路距门格数与挑战进度。到门后隐藏距离。查看其他地区时显示「地区预览」。手记、地区列表、卷轴说明和相遇选项按需替换中央内容。 |
| 底部操作区 | 手牌居中，轮到本席结束回合时在右侧显示「结束回合」。超过 10 张时每页 8 张。暗牌不显示卡图、分类或可识别内容。 |

**掷骰与换手**　本席掷骰时，中央只显示骰面。顶部地区与回合信息、四角头像与属性、底部手牌和门旁的首领名称始终可见。悬停手牌时，卷轴说明不会盖住骰子。按 Esc 可跳过演出。棋子起步时，中央改为移动路线。其他玩家投掷时，本席继续看到位置与进度，随后跟随对方的行进路线。轮到本席时自动切回自己所在地区。

**版本记录**　`04f3c4a` 是四角布局改造前的版本，已在本地分支 `codex/backup-map-layout-04f3c4a` 留存。四角布局初版可对照[中央首领立绘](../../work-orders/reference/wo13/baseline-four.png)和[换手后的十张手牌与低血量头像](../../work-orders/reference/wo13/baseline-next.png)。移动骰移到中央前的版本见[守关门布局](../../work-orders/reference/wo13/gate-map.png)和[四人同处门口](../../work-orders/reference/wo13/gate-ready.png)。

## 推进顺序

| 阶段 | 优先级 | 工作量 | 交付物 |
|---|---|---|---|
| 一 · 布局与信息层级 | P0 | 小 | 最小画布下的布局检查、长文本和极端状态处理 |
| 二 · 道路与格子 | P0 | 中 | 山脚转角样段、完整环路、路点提示 |
| 三 · 地区场景与守关门 | P0 | 大 | 先完成山脚荒径，再扩展云雾山腰和雷鸣峰顶 |
| 四 · 玩家状态 | P1 | 中 | 生命、属性、金币和连接状态反馈 |
| 五 · 动画与操作反馈 | P1 | 中 | 投骰、行进、抵达、交接和环境演出 |
| 六 · 卷轴卡图与界面统一 | P2 | 大 | 独立卡图、稀有度边框和其他界面的统一规范 |
| 七 · 获取物品与取舍 | 追加 | 中 | 透明领奖背景、双倍卷轴卡面、物品图标与替换对比 |

先在山脚荒径验证玩家反馈和逐格行进，再将同一套站位、路径和操作扩展至后两个地区。

## 阶段一 · 布局与信息层级

**已验收。** [最小画布 960×540](../../work-orders/reference/wo13/phase1-960.png) · [扩展画布 1280×720](../../work-orders/reference/wo13/phase1-1280.png)。两张截图均由 Godot 渲染，使用种子 108 的地图，手动设置四人同处守关门、十张手牌、16 字昵称和断线状态。另已复查默认双倍窗口 `1920×1080`。

- [x] 2、3、4 人局均检查长昵称、三至六位数金币、低血量和掉线状态。昵称截断后保留本席标记和完整属性，悬停可看全名。
- [x] 空手牌、5 张、10 张及翻页时骰子位置固定。可用牌保持原色，不可用牌变暗，悬停展开牌面，背包选中牌显示金框。同席刷新保留页码和焦点，切席返回第一页。
- [x] 保留房间号、地区切换、手记和离开按钮。断线提示在房间号下方独立显示，顶部回合信息只截短昵称。
- [x] 阅读手记时，新选择和事件弹窗优先显示。恢复隐藏事件、切席时收起手记，切席清空上一席的记录和卷轴说明。悬停手牌不遮挡相遇问题。

**验收**　最小画布下，四人同格、十张手牌和最长昵称同时出现时，头像、路点、手牌和操作按钮互不遮挡。键盘与鼠标均能完成地区切换、查看详情、出牌和结束回合。

## 阶段二 · 道路与格子

保留原路点和站位中心。[山脚转角三档路宽对照](../../work-orders/reference/wo13/corner-compare.png)从上到下由窄到宽，采用中间一档。每两格之间按三次插值取 8 段，末格与首格共用法线。碎石和石砖沿弧长铺设，短边的方向标避开高地标。

| 类型 | 标识或地标 |
|---|---|
| 普通战斗、精英战斗 | 剑形标记、骷髅与危险标记 |
| 随机事件、宝箱 | 问号或路标、独立宝箱 |
| 泉水、赐福 | 小型泉池、发光祭坛 |
| 商店、地道 | 旅商帐篷、洞穴入口 |
| 营地、守关门 | 篝火与帐篷、石质关隘 |

- [x] 32 个路点闭合，沿途有 8 枚顺时针箭头。每个路点的点击区保持 `42×42`，图标不拦截鼠标。
- [x] 地标可高出底座。用种子 `108`、`175`、`52`、`2026` 的三区地图复查相邻地标与站位。[四人同格](../../work-orders/reference/wo13/stage2-960.png) · [相邻站位](../../work-orders/reference/wo13/stage2-adjacent.png) · [地道布局](../../work-orders/reference/wo13/stage2-tunnel.png)
- [x] 悬停提示包含格子效果。宝箱能重复开，空箱不消耗首次奖励。仅在演出结束且本席有 `openedTreasureTileIds` 记录时，提示是否获得过奖励。

**验收**　从营地沿道路能读完整圈。逐格检查 32 个路点及首尾连接，四人同格和相邻格均能辨认。掷骰前不预测落点，不提前透露事件或奖励。

## 阶段三 · 地区场景与守关门

| 地区 | 环境与色调 | 守关门周边地标 | 现有关卡条件 |
|---|---|---|---|
| 山脚荒径 | 森林、溪流、草地，墨绿与暖黄 | 山匪头目的木寨、瞭望塔和营火 | 绕场 2 圈 |
| 云雾山腰 | 雪山、冰川、雾松，冰蓝与灰白 | 霜牙巨兽的巢穴 | 绕场 3 圈 |
| 雷鸣峰顶 | 雷云、裂隙、熔岩，暗紫与赤红 | 峰顶巨龙的祭坛 | 无额外绕场要求 |

表中条件用于核对画面。实际进度、购钥匙及挑战资格仍读取对局状态，详见地区配置（历史路径 `src/game/map.ts`）与[游戏规则](../../guides/game-rules.md)。

- [x] 地形、道路、地标、棋子、事件反馈和操作控件分层。地形图原生尺寸为 `480×270`，宽画布延展中部空地，保留边缘像素密度。[地形合图](../../work-orders/reference/wo13/terrain.png) · [地标合图](../../work-orders/reference/wo13/landmarks.png) · [山腰扩展画布](../../work-orders/reference/wo13/map-mountainside-wide.png)
- [x] 木寨、冰巢和龙坛各有独立轮廓。门格和门外首领都能打开对应情报，预览其他地区时隐藏本区首领入口和营地旅商。[峰顶巨龙情报](../../work-orders/reference/wo13/map-summit-info.png)
- [x] 局部压暗顶栏、四角、首领背后和中央地面，检查金边骰面、[手记](../../work-orders/reference/wo13/stage3-journal.png)和[卷轴说明](../../work-orders/reference/wo13/stage3-card.png)。

**验收**　三地的门格和小首领都能打开对应情报，峰顶巨龙在弹窗内按原尺寸完整显示。解锁后点门仍只查看情报，关闭弹窗可继续用「首领入口」。临时内容收起后，中央根据当前席位与地区恢复移动骰、位置与进度或地区预览。

## 阶段四 · 玩家状态

- [x] 受伤时血环递减，[治疗时短暂亮绿](../../work-orders/reference/wo13/stage4-restore.png)。低血量保留红色警示。数字和读屏按当前事件更新，只有弧长插值。
- [x] 只突出当前变化的属性。[金币增量](../../work-orders/reference/wo13/stage4-gold.png)显示在四角信息内部，跳过演出后立即清除。
- [x] [掉线头像与临时状态](../../work-orders/reference/wo13/stage4-effects.png)保留行动者金弧。暂停移动、固定骰点、移动减值和限时攻防减值按需显示，多项状态可悬停查看。

**验收**　满血、残血和掉线时都能识别当前行动者。反馈与事件播放顺序一致，重复广播不重复播放，切席后不遗留上一席的信息。

## 阶段五 · 动画与操作反馈

- [x] 移动骰增加按压与落定回弹。步行、后退只点亮实际经过的路段，落地短暂强调目标格。长昵称优先保留移动方式和步数。[种子 108 步行](../../work-orders/reference/wo13/01-walk.png)
- [x] 传送、撤回和[穿越地道](../../work-orders/reference/wo13/08-tunnel.png)分别用紫、红、青色光圈和不同的起落方向提示，只强调起点与终点。
- [x] 抵达并确认进入开箱结算后切换箱盖。空闲时营火与首领轻微活动，泉水和商灯依次播放，正式演出时暂停。手动切换地区时地形渐亮。
- [x] 换手时头像、金弧和手牌同步交接。按 Esc 可跳过地图演出，保留原有战斗倍速行为。重复广播与重连不重播已完成事件。

**验收**　用种子 `108` 复查步行、战斗、领奖和交接，用种子 `175` 复查地道转移。正常播放、跳过、重复广播和重连后的最终位置、生命、金币与可操作项一致。

## 阶段六 · 卷轴卡图与界面统一

- [x] 首批用[力量卷轴、寒霜钉、护盾卷轴、任意门、满载骰池、急救绷带](../../work-orders/reference/wo13/cards-map.png)验证同类牌辨识度和五种角标。
- [x] 七张图集覆盖[内容目录](../../../godot/data/content_catalog.json)中的 52 种卷轴，包含不参与随机抽取的牌。每张卡图独立，缺图时仍回退至原山景。[全部卡面](../../work-orders/reference/wo13/scroll-gallery.png)
- [x] 保持 `72×92` 卡面、`64×64` 卡图和 `12×12` 透明角标。角标距上、左边缘各 6 像素，测试逐像素检查角标下方的留白。
- [x] N、R、SR、PR 边框沿用原色，选中时增加右上角像素勾。地图、[背包](../../work-orders/reference/wo13/cards-pr.png)和[战斗](../../work-orders/reference/wo13/cards-battle.png)共用卡面。明牌缩略图用于[商店](../../work-orders/reference/wo13/cards-shop.png)、[赌场](../../work-orders/reference/wo13/cards-casino.png)、[随机事件](../../work-orders/reference/wo13/cards-event.png)和[交易](../../work-orders/reference/wo13/cards-trade.png)。商店退出和交易操作固定在滚动区外。

阶段六的宝箱和[战斗奖励](../../work-orders/reference/wo13/07-reward.png)共用奖励框，可对照当时的[领奖席](../../work-orders/reference/wo13/cards-chest.png)和[旁观席](../../work-orders/reference/wo13/cards-chest-hidden.png)。阶段七移除了外围的奖励框。

**验收**　同一张牌在地图、战斗和背包中的图案与分类一致。十张叠牌时能辨认分类，五字牌名能完整展开，暗牌始终无法通过贴图、提示或读屏文字识别。

## 阶段七 · 获取物品与取舍

- [x] [战斗胜利](../../work-orders/reference/wo13/reward-victory.png)、[宝箱](../../work-orders/reference/wo13/reward-chest.png)、[事件](../../work-orders/reference/wo13/reward-gift.png)、[赐福](../../work-orders/reference/wo13/reward-blessing.png)及[转盘结果](../../work-orders/reference/wo13/reward-casino.png)沿用同一层半透明遮罩。收起下层的阶段标题和手牌，地图与四角玩家仍可见。
- [x] [领奖席](../../work-orders/reference/wo13/reward-private.png)直接显示 `144×184` 的双倍卷轴卡面，保留牌名、插图、分类和边框。效果写在下方。[等待席](../../work-orders/reference/wo13/reward-public.png)只显示通用牌背，移除贴图、角标、稀有度、提示和读屏中的私密信息。
- [x] [四件奖励同屏](../../work-orders/reference/wo13/reward-multi.png)时逐件淡入并上移，SR 和 PR 卡面带相应颜色的微光。超过一行时可用滚轮或 Page Up / Page Down 翻看。确认按钮固定在下方。Esc 跳过演出，重复广播和临时收起不重播物品。
- [x] [装备取舍](../../work-orders/reference/wo13/reward-equip-choice.png)只列出同类型装备，[赐福抉择](../../work-orders/reference/wo13/reward-blessing-choice.png)显示新旧赐福和槽位数。操作按钮对应上方物品。[营地旅商](../../work-orders/reference/wo13/reward-camp.png)保留购买和离开按钮。商栈购买、复制与转交物品在接收席的演出中短暂显示，无需额外确认。
- [x] [金币余额](../../work-orders/reference/wo13/reward-rain.png)取自对应的金币事件。只展示本次活动发放的物品，区分[两张同名卷轴](../../work-orders/reference/wo13/reward-campfire.png)、[事件装备](../../work-orders/reference/wo13/reward-gear.png)、[空箱](../../work-orders/reference/wo13/reward-empty.png)和等待处理的装备。无物品的普通决策保留原面板。

**复测**　单人双席联机测试（历史路径 `godot/tests/run_solo_debug_smoke.gd`）用房间服生成种子 `52`、`9`、`24`、`34`、`38`、`41`、`12` 的七组结果。逐次点击领取并核对玩家数据，随后用种子 `10` 购买八面骰印，检查自动回到货架和售罄状态。战斗胜利图来自种子 `108`。新旧取舍、四件同屏、转盘、旅商与明暗牌对照使用指定状态在 Godot 渲染。

## 实施与回归

本工单聚焦 Godot 表现层，沿用 [WO12](wo12-pixel-art-assets.md) 的像素素材规范。9 种赐福各有独立的领奖图标，装备按 4 个类别取图。逐件装备和逐个事件的独立插图、角色整套逐帧动画另行排期。

| 改动位置 | 主要入口 |
|---|---|
| 布局、中央区域与阶段操作 | [主场景](../../../godot/scenes/main.tscn)、[主界面](../../../godot/scripts/client/main.gd)、[阶段操作](../../../godot/scripts/client/ui/overlays/phase_overlay_router.gd) |
| 道路、站位与移动 | [棋盘](../../../godot/scripts/client/ui/board/mountain_board.gd)、[移动提示](../../../godot/scripts/client/ui/board/travel_banner.gd) |
| 地形与环路绘制 | [地图场景](../../../godot/scripts/client/ui/board/map_scenery.gd)、[地形着色](../../../godot/shaders/map_landscape.gdshader)、[路径采样](../../../godot/scripts/client/ui/board/map_trail.gd)、[路面着色](../../../godot/shaders/trail_surface.gdshader) |
| 头像、回合与事件 | [玩家状态](../../../godot/scripts/client/ui/board/roster_panel.gd)、[播放控制](../../../godot/scripts/client/playback/playback_controller.gd)、[显示数值](../../../godot/scripts/client/playback/visual_state.gd) |
| 卡面与资源 | [卷轴卡](../../../godot/scripts/client/ui/common/scroll_card.gd)、[手牌排布](../../../godot/scripts/client/ui/common/hand_rail.gd)、[贴图选择](../../../godot/scripts/client/ui/art/pixel_sprites.gd) |
| 领奖与取舍 | [共用布局](../../../godot/scripts/client/ui/common/reward_modal.gd)、[物品展示](../../../godot/scripts/client/ui/common/pve_loot_cards.gd)、[战斗、宝箱及赐福](../../../godot/scripts/client/ui/overlays/outcome_overlay.gd)、[地图事件](../../../godot/scripts/client/ui/map_event/map_event_overlay.gd)、[商店与转盘](../../../godot/scripts/client/ui/shop/shop_casino_overlay.gd) |
| 验收 | [地图布局测试](../../../godot/tests/ui/test_main_screen.gd)、[环路与状态测试](../../../godot/tests/ui/test_map_board.gd)、[事件回放测试](../../../godot/tests/ui/test_anim_playback.gd)、[运行与联机测试说明](../../../godot/README.md) |

美术采用内置 ImageGen。地图与卷轴以本项目的营地和四席旅者为风格参考。[原稿提示词、切图命令和图集顺序](../../work-orders/reference/wo13/art-prompts.json)记录了每批来源。[像素后处理脚本](../../../scripts/art/pixelize_asset.py)负责二值透明、描边、调色板和采样。成品分为[地图素材](../../../godot/assets/map/)、[卷轴图集](../../../godot/assets/scrolls/)和[领奖图标](../../../godot/assets/rewards/items.png)。

每阶段建议单独提交，记录改动、截图、测试结果和待处理问题。布局在 `960×540`、`1280×720` 逻辑画布及 `1920×1080` 默认双倍窗口复查。涉及切席、移动或事件时，增加本机双席与联机回放。

### 验收记录

| 版本 | 已验证内容 | 结果 |
|---|---|---|
| 四角布局工作区基线 | Godot 无界面回归、双客户端重连、单人双席、本机首战及联机静音回放 | 1,317 项检查通过，运行时错误和孤儿节点均为 0。 |
| 首领移至守关门 | 三地首领情报、等候席位置、守关门解锁前后交互、三种画布布局，复跑双客户端重连、单人双席、本机首战和联机静音回放 | 1,327 项检查通过，运行时错误和孤儿节点均为 0。 |
| 中央移动骰 | 本席与等待席、金边与居中、双骰、掷骰时周围信息可见、手牌悬停、跨区换手与跳过，复跑双客户端重连、单人双席、本机首战和联机静音回放 | 1,345 项检查通过，运行时错误和孤儿节点均为 0。 |
| 阶段一 · 布局与信息层级 | 长昵称与断线同屏、四人同格与十张手牌、键鼠操作、翻页切席、手记与待处理选项，复跑双客户端重连、单人双席、本机首战和联机静音回放 | 1,385 项检查通过，运行时错误和孤儿节点均为 0。 |
| 阶段二 · 道路与格子 | 四个地图种子、三个地区、32 格逐格命中、首尾闭合、宝箱记录切席和隐藏 | 1,442 项检查通过。 |
| 阶段三至五 · 三地场景、玩家状态与演出 | 三地门格与首领、预览返回、血环与属性、重复广播、跳过、地道及换手 | 1,485 项检查通过。 |
| 阶段六 · 卷轴卡图与界面统一 | 52 张独立卡图、暗牌信息隔离、跨门进度、长昵称和入座视角。复跑双客户端重连、单人双席、本机首战和联机静音及混音回放。种子 175 穿越地道后主动断线重连，核对位置、生命、金币与可用操作 | 1,552 项检查通过，运行时错误和孤儿节点均为 0。 |
| 阶段七 · 获取物品与取舍 | 双倍卡面、16 个图标、替换、暗牌、跳过、键盘翻页、恢复领取。三种窗口均通过 7 组联机领奖和购买测试。复跑双客户端重连、本机首战和联机静音及混音回放 | 1,651 项检查通过，运行时错误和孤儿节点均为 0。 |

阶段六用 Godot 4.7.2 验收。阶段七用 Godot 4.8 在工作区及不含 `.godot` 缓存的副本各复跑 1,651 项检查，项目版本设置仍为 4.7。`npm.cmd test` 通过 62 个文件中的 699 项测试。按素材清单从 13 张原稿重新处理的 25 张 PNG 与项目内文件的 SHA-256 逐一相同。
