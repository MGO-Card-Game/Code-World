# Godot 内容扩展指南

在 [godot/data](../../godot/data/) 直接修改两份 JSON。编辑后重新启动测试或游戏进程，避免继续使用已加载的缓存。开发版可启动「本机双人」并按 F3 发牌、补装备或定位地图格。

| 文件 | 负责的内容 |
|---|---|
| [content_catalog.json](../../godot/data/content_catalog.json) | 卡面、名称、描述、关键词、类型和玩家可见的属性 |
| [rules_data.json](../../godot/data/rules_data.json) | 客户端与房间服共用的效果、抽取池、价格、地图和数值 |
| [handlers.gd](../../godot/scripts/shared/rules/handlers.gd) | 处理器 ID 与 GDScript 函数的绑定 |
| [test_data_integrity.gd](../../godot/tests/unit/test_data_integrity.gd) | 跨表引用、槽位、掉落、地图和处理器检查 |

两份 JSON 都参与[联机内容指纹](../../godot/scripts/shared/net/room_protocol.gd)的计算。即使只改文案，联机时也要同步更新客户端和房间服。旧处理器中的 `source` 是历史来源说明，运行时只使用 ID 和参数。既有参数键与对应函数成对修改，新处理器使用含义明确的参数名。

## 卡面描述

卷轴、装备、赐福、词条、敌人技能和事件共用[描述生成器](../../godot/scripts/shared/data/card_description.gd)。在目录的同一条正文中只选一种来源。含数值引用或关键词时写 `descriptionBlocks`，一块一行。纯叙述可直接写 `description`。敌人每项 `abilities` 各自填写。加载时生成器复制原始目录，先展开卷轴，再展开装备和其他条目。界面、读屏和详情都使用生成的 `description`。

完整句保留中文句末标点，引用对白时不在后引号外再补句号。常驻属性、条件、代价分行。按钮、短摘要和“来源 · 增量”不加末句号。数值写作“攻击 −2”“防御 +1”“点数 × 2”“1～4 步”“50%”。单颗用 D4、D10，多颗用 2D4。明确“低于”“不高于”和“高于”是否包含等号。生命、步数与伤害分别写“至少保留 1 点生命”“至少走 1 步”“最低为 0”。战斗的一轮包括可能追加的攻击，地图行动使用“回合”。正式名称同时用于图鉴、通知和按名称找图。

| 描述块示例 | 数值来源和用途 |
|---|---|
| `{"modifiers":true}` | 按规则中的装备 `modifiers` 输出属性、正负号和非交易获得时的生命恢复 |
| `{"effect":0,"text":"本次攻击总值 +{value}。"}` | 从卷轴第 1 个效果取数值，编号从 0 开始。目标类取 `apply`，自定义效果取 `resolve` 引用的处理器参数 |
| `{"hook":"afterOpposedRoll","text":"攻击时，若你的攻击总值高于对方的防御总值，本次伤害 +{bonusDamage}。"}` | 用装备钩子找到处理器，读取 `parameters.bonusDamage` |
| `{"modifier":0,"text":"{statLabel} +{value}。"}` | 单项属性与术语名。适用于赐福、词条与敌人技能 |
| `{"effect":0,"text":"掷 {dice}，获得点数 × {multiplier} 金币。"}` | 金钱雨的骰数、面数和倍率取自 `amount`。点石成金用 `{gainPercent}%` 表示金币增幅 |
| `{"hook":"afterAttack","text":"第 {collapseAt} 次攻击后，若战斗仍在继续，生命降为 0。"}` | 诡异肉块从攻击后回调读取崩解次数 |
| `{"grant":"throneBreakerStrike"}` | 复用同名临时卷轴的类别及正文。先登记卷轴，再从装备引用 |
| `{"effect":0,"text":"踩中后获得一张「{grantName}」，持有时攻击 −{heldAttackPenalty}。"}` | 含 `grantScroll` 的陷阱可引用所发卷轴的名称和数值。调整虚弱时会同步更新瘟疫的卡面与地图提示 |
| `{"title":"攻守转换","hook":"modifiers","text":"按当前所在阶段提高防御。山脚 +{foothill}，山腰 +{mountainside}，峰顶 +{summit}。"}` | 独有标题也可以引用处理器参数。终极壁垒按穿戴者当前所在区域取值 |

同一文本块只能选择一项 `effect`、`modifier` 或 `hook`，索引从 0 起。通过[命名值](../../godot/scripts/shared/data/description_values.gd)读取实际结算字段。跨条目引用须写明目标和值的来源，例如篝火的恢复量由发放的野味提供。旧参数先核对注册的回调是否读取。敌人和词条按[回调 ID 与完整键](../../godot/scripts/shared/data/encounter_values.gd)映射，不把 `body.*` 直接写进模板。

没有配置字段的执行边界及固定数值，在[描述测试](../../godot/tests/unit/test_descriptions.gd)的 `LITERALS` 中逐块登记，补上行为用例与[理由](../work-orders/reference/governance-phase-3/wording.md#直写数字逐项对照)。调整块顺序时也要核对编号。若改为读取规则字段，改值测试在深拷贝上运行，同时移除对应例外。

按实际读取或改变的数值选择术语。永久成长修改 `baseAttack` 或 `baseDefense`，写「基础攻击」「基础防御」。装备和赐福提供的 `statBonus` 写「攻击」「防御」。战斗中的 `flatBonus` 写「攻击总值」「防御总值」，保留本次、下次或本场等时机。骰面与骰数只写相应骰子。用 `rollTotal` 表示按掷骰规则算出的骰点总值。

涉及双方总值比较时，在正文明确写出攻击方、防守方和高低关系。两方装备读取同一次判定的 `attackTotal` 和 `defenseTotal`，触发后的减伤或实际抵扣变化不回溯改变结果。描述中的数字继续绑定实际效果参数。

词条名称与解释放在目录的 `ruleTerms` 和 `keywords`，新增关键词同时更新 `keywordOrder`。描述单颗骰子的触发条件用「达到上限」，直接指定结果用「取上限值」，修改面数用「攻击骰上限 +2」等对应属性。两份 JSON 中的卡牌、词条和敌人技能按相同顺序声明 `keywords`。一般关键词在正文首次出现处自动标出，`forms` 可指定允许的文字变体。`tag: true` 默认把标签放在最前面。若正文已写出该标签的名称，则只标注它在句中的首次出现。同一个标记跨行只出现一次。独立标题和解释性提及不增加规则标签。详情追加定义，界面不再二次标记。

地图上用牌默认保留移动骰。只在例外牌上说明代价。移形换影和决斗契约前置【跳过移动】，战地药剂只在地图用法那一句写「跳过移动」，战斗用法另写「跳过下次移动骰」。沿环路前进写明步数、沿途和落点，传送用【传送】。需要选人时保留 `needsTarget` 字段，正文写明能否选自己、区域或手牌限制。固定点数效果保留 `fixedRoll`，参考裂纹骰面用 `{firstDice}` 和 `{value}` 写明骰数、点数和上限。

【强敌】用 `eliteOnly` 在句中标注。卷轴写「仅可对强敌使用」，装备写「对强敌时」并列出对应加成。【临时】用 `battleOnly`，同名装备引用赠牌时自动移除卷轴的前置标签。

### 伤害和生命变化

「伤害」是通用规则术语。卡面只写正文。在目录条目中添加 `"terms": ["damage"]` 可在详情解释该术语，规则数据无需重复声明。触发条件与结果分开写，加值写作「本次伤害 +N」，如「攻击时，若你的攻击总值低于对方的防御总值，本次伤害 +2。」

| 写法 | 规则 |
|---|---|
| 本次攻击总值 +3 | 提高攻击总值，仍需抵扣防御 |
| 本次伤害 +2 | `bonusDamage` 加在攻防差上，与本次攻击合并结算。任一攻击骰达到上限时触发的加成使用 `bonusDamageOnMaxRoll` |
| 本次受到的伤害 −2 | `damageReduction` 在攻防差和本次伤害加成合计后扣除。仅对本段攻击生效，不改变防御总值 |
| 造成 4 点伤害 | `directDamage` 独立结算，默认不扣防御，仍处理受击效果。需要先减防御时在正文中明确说明 |
| 失去 2 点生命 | 直接扣血，跳过受击与保命。写清对象、时机、最低生命和特殊胜负条件 |
| 造成 N 点【真实伤害】 | 预留效果，例如 `{"type":"trueDamage","amount":3}`。使用时在两份数据中声明 `trueDamage` 关键词，跳过防御、减伤、伤害上限和普通受击效果，致命时仍可触发保命效果。现有内容未使用 |

承伤限制按卡面写清每次、每段或每轮的范围。防守卷轴按每段攻击生效，石之戒指按整轮防守累计。

## 新增内容

### 卷轴

1. 用同一 ID 在两份数据的 `scrolls` 登记。可参考 `might` 的基础效果或 `headhuntOrder` 的条件效果。核对名称、稀有度、可用时机、说明、关键词和目标选择。
2. 常规卷轴设置 `drawable: true`，加入 `pools.scrolls`。事件或装备专属卷轴设置为 `false`，只从对应效果发放。地图出牌由 [map_actions.gd](../../godot/scripts/shared/rules/map_actions.gd) 结算，战斗时机见 [selectors.gd](../../godot/scripts/shared/rules/selectors.gd) 和 [battle_round.gd](../../godot/scripts/shared/rules/battle_round.gd)。
3. 在 [scrolls](../../godot/assets/scrolls/) 补齐图集，按实际格子顺序更新 [PixelSprites.SCROLL_SHEETS](../../godot/scripts/client/ui/art/pixel_sprites.gd)。检查各席手牌、出牌演出、交易清单、商栈卷轴的公开牌面和背包详情。
4. [PvE 三选一](../../godot/scripts/shared/rules/pve_rewards.gd)只从 `pools.scrolls` 取牌，每个可连续抽中的品质至少保留 3 个不同 ID。`economy.stageRewards` 下的 `scrollChoices` 配置每个位置的品质权重，每行合计 100。`battleScroll` 保留给「战争财阀」等原有单抽。调整后运行[数据检查](../../godot/tests/unit/test_data_integrity.gd)与[战利品界面测试](../../godot/tests/ui/test_pve_rewards.gd)。
5. 铭刻资格按 `forge.inscriptions` 分部位登记，卷轴工费取 `inscriptionBasePrices` 加装备附加费。可参考双时机的 `prophecy`。临时副本继续走 `Selectors.playable_scrolls`，例如 `requiresUnarmed` 限制对铭刻的拳风同样有效。
6. 逐颗掷两次用 `rollTwice`。整组掷两次用预言的处理器，事件的 `dice`、`die`、`total` 只表示选中的一组，`prophecy.attempts` 保留两次结果。改变防御总值应在比较装备之前处理，只改变实际抵扣则使用 `ignoreDefensePercent`。

#### 放置类卷轴

参考 `pitfallTrap`。目录填 `group: "trap"` 和 `mapConfig: "placeTrap"`，时机为 `["map"]`，两份数据都带 `trap` 关键词。规则的 `effects` 只放一条 `placeTrap`，在同一条里组合需要的字段。

| 字段 | 结算 |
|---|---|
| `hpLoss` | 正整数，扣除地图生命，至少保留 1 点生命 |
| `movementPenalty` | 正整数，加到下一次移动骰的总步数惩罚上，至少走 1 步 |
| `grantScroll` | 按 ID 发牌，满手先整理，再恢复相遇和原格结算 |
| `skipMovement` | 设为 `true` 后，下个地图回合跳过移动骰，重复触发不延期 |

[陷阱规则](../../godot/scripts/shared/rules/traps.gd)统一处理选格、放置和触发。地图和自动对局复用 `targets`，提交时复查 `can_place`。每次操作共享静态地形，只把放置者和牌种记在 `state.traps`，用字符串格号作键。放置和踩中分别发出 `trapPlaced` 和 `trapTriggered`，由[演出状态](../../godot/scripts/client/playback/visual_state.gd)和[地图标记](../../godot/scripts/client/ui/board/trap_marker.gd)还原时序。沿用这些效果时，只需配置新牌、卡图和覆盖用例。新增效果类型时同时扩展触发逻辑和[配置校验](../../godot/tests/unit/test_data_integrity.gd)。

#### 鬼牌与持有效果

在两份数据中把 `rarity` 设为 `"鬼牌"`。设 `drawable: false`，由指定来源按 ID 发放，保持常规牌池和 `rarity.order` 不变。所有鬼牌共用 `rarity.specialScrolls.鬼牌.exchangeRarity` 与 `economy.scrollResale.鬼牌`，分别决定收藏家换回的常规稀有度与商店回收价。选牌预览和房主结算都调用 [Hand.exchange_rarity](../../godot/scripts/shared/rules/scroll_hand.gd)。

鬼牌的具体效果由牌本身定义。以虚弱为例，空的 `timings` 使其无法打出，`heldAttackPenalty` 决定每张占用手牌时的攻击减值。[属性计算](../../godot/scripts/shared/rules/selectors.gd)读取当前已入手的实例。不要在交易、夺牌、超限和卖牌时再维护另一份层数。复测时覆盖[手牌流转](../../godot/tests/unit/test_utility_scrolls.gd)、[满手与落点衔接](../../godot/tests/unit/test_map_traps.gd)、混合置换和暗牌复用。

### 装备与赐福

1. 在两份数据的 `equipment` 登记装备。同步 `category`、稀有度和说明，规则中配置 `modifiers` 或 `effects`。常规装备的 ID 加入 `pools.equipment` 和对应的 `pools.equipmentByCategory`。仅由进化获得的装备在两份数据中标记 `drawable: false`，不进两个抽取池。分类须与 `slots`、商栈货位及目录槽位一致。
2. 使用[商栈图集](../../godot/assets/shop/items.png)时同步 [ShopArt.SHEETS](../../godot/scripts/client/ui/art/shop_art.gd)，独立图标登记在同文件的 `UNIQUE_ICONS`。实际购买、交易和满槽替换分别查看 [shop.gd](../../godot/scripts/shared/rules/shop.gd)、[trading.gd](../../godot/scripts/shared/rules/trading.gd) 和 [rewards.gd](../../godot/scripts/shared/rules/rewards.gd)。
3. 赐福在两份数据的 `blessings` 登记，核对 `enabled`、`weight`、`pools.blessings` 和领奖图标。验证 [blessings.gd](../../godot/scripts/shared/rules/blessings.gd) 中的获得、替换和移交行为。

鬼切是动态稀有度试点。规则用 `evolvesTo` 和 `evolvedFrom` 关联同槽的两种形态，强化时按 `rarity.order` 逐档推进。抽取读目录的初始稀有度，已穿戴和交易中的装备通过[强化进度](../../godot/scripts/shared/data/equipment_progress.gd)读取实例的等级和品质。回收传入完整装备实例，界面通过 `Catalog.equipped_info(item)` 获取当前卡面。进化时保留原实例 ID 和铭刻。

### 敌人、词条与地图事件

特殊遭遇可参考 `mimic`。两份数据使用 `tier: "special"`，在 `treasure.ambush` 指定来源和奖励，独立于区域池。战斗仍使用 PvE 流程。实际防御骰由基础 D6 和 `dieSides` 修正共同决定，须与图鉴的 `defenseSides` 一致。

无骰敌人可参考 `rollingBoulder`。将对应的 `attackDice` 或 `defenseDice` 设为 0，保留常规基础面数。仅单轮不掷骰且总值固定时，可参考 `hibernatingBear` 在 `beforeRoll` 设置 `fixedTotal`。空骰组不消耗随机数，另一方正常掷骰。

阶段复活可参考 [飞龙骑兵](../archive/work-orders/wo42-new-enemies.md#34-飞龙骑兵)。在两份数据中同步 `revival` 属性和立绘名，目录以 `abilities[].phase` 区分技能。规则由 `onDefeat` 处理换形，客户端按 `battleHealed` 中的形态信息切换显示。回座直接读取 `battle.enemyPhase`。第二形态沿用原敌人 ID 和奖励流程。

- 敌人使用 `enemies`。同步基础属性和 `tier`。普通、精英敌人加入 `pools.regions.<区域>.roaming` 或 `elite`，首领关联 `map.regions[].bossEnemyId`。在 [battle/enemies](../../godot/assets/battle/enemies/) 添加同名 PNG。精英词条在目录的 `eliteAffixes` 与规则的 `affixes` 登记，另补 `pools.affixes` 和 `icons/affix_<ID>.png`。
- 地图事件在目录的 `mapEvents` 与规则的 `events` 登记。同步事件的 `regions` 和 `pools.regions.<区域>.events` 权重，在 [events](../../godot/assets/events/) 添加同名 PNG。带选择的事件还要验证 [map_events.gd](../../godot/scripts/shared/rules/map_events.gd) 中的继续结算、[multiplayer.gd](../../godot/scripts/shared/rules/multiplayer.gd) 中的可见范围和 [断线策略](../../godot/scripts/shared/rules/disconnect_policy.gd)。
- 检定事件参考 `events.banditRaid` 和 `events.shrineWager`。用 `checks` 列出路线，`defaultOption` 指向免费路线。每条路线填写 `name`、`die`、`difficulty`、可选的 `price`，以及 `success`、`failure` 的 `text` 和生命或金币变化。普通检定固定掷 D6。攻防检定只调用显式标有 `eventCheck: true` 的装备投骰钩子，钩子不得依赖对手、战斗轮次或改写装备实例。改动事件权重后核对[首掷种子](../../godot/tests/ui/test_map_events.gd)和[多人样本](../../godot/tests/support/journey_policy.gd)。
- 增加格子类型时，检查 `map.quotas`、区域文案、图标、[地图生成](../../godot/scripts/shared/rules/map.gd)和[落点结算](../../godot/scripts/shared/rules/tiles.gd)。预留营地和关门后，配额范围加额外战斗格必须容纳每圈剩余格数。

## 新增处理器

已有声明式效果可以直接复用。需要新行为时，在 [rules/content](../../godot/scripts/shared/rules/content/) 实现函数，参照同类钩子的入参和返回值。在 `rules_data.json` 的 `handlers` 声明 ID 和 `parameters`，在实际效果的 `handler` 字段引用该 ID，并在 `Handlers.Registry._callbacks` 注册函数。引用、声明、注册三处必须一致。为成功结算和拒绝回滚各补一个用例。

## 调整掉落与价格

[resources.gd](../../godot/scripts/shared/rules/resources.gd) 根据 `rarity.sources` 选择 `rarity.tiers` 的档位，再由 [rarity.gd](../../godot/scripts/shared/rules/content/rarity.gd) 按 `rarity.order` 抽取。空档不参与抽取。开局和回合补牌使用 `initial.openingHand.weights` 与 `initial.turnDraw`。检查 `shop.prices`、`economy.shop` 和装备折价时，同时核对目录里的营地价格。

调整权重、候选数量或候选顺序都可能改变固定种子的后续对局。先对照相同种子下的首个差异，检查是否符合新规则，再更新相应断言。扩池还要复核卡图、调试发牌和分页测试中的数量。

## 复测

更改描述时同步核对[出牌摘要](../../godot/scripts/shared/data/scroll_cast_summary.gd)、[卡面与读屏](../../godot/tests/ui/test_catalog_text.gd)、[亮牌字数](../../godot/tests/ui/test_scroll_cast.gd)和[商栈预览](../../godot/tests/ui/test_shop_ui.gd)。切换目录版本时保留旧客户端、旧房间服和旧频道清单。两版各自同版通过，跨版双向拒绝，启动器清单、客户端与房间服的协议和内容指纹应互相匹配。

首次检出或新加资源后，先在仓库根目录运行导入。[单元测试](../../godot/tests/unit/run_unit_tests.gd)覆盖数据完整性、[装备与扣款](../../godot/tests/unit/test_rules_core.gd)、[怪物词条](../../godot/tests/unit/test_monsters.gd)、[交易与 PvP](../../godot/tests/unit/test_encounters.gd)和[地图格子](../../godot/tests/unit/test_map_tiles.gd)。调试界面时可[按改动选择测试](../../godot/README.md#按改动选择测试)。完整入口还会验证[贴图和图集](../../godot/tests/ui/test_art_integrity.gd)及主场景交互。

```powershell
godot --headless --path godot --import
godot --headless --path godot --script res://tests/run_tests.gd
godot --headless --path godot --script res://tests/integration/run_local_journey_smoke.gd -- --journeys
.\scripts\verify\check-multiplayer.ps1
.\scripts\verify\check-room.ps1
```

[本机回放](../../godot/tests/integration/run_local_journey_smoke.gd)通过主场景检查两席视图。[多人模拟](../../godot/tests/integration/run_multiplayer_sim.gd)覆盖 2、3、4 席、超时和重开。涉及新阶段时，同步更新[自动决策器](../../godot/tests/support/journey_policy.gd)和超时样本断言。发行前按[构建与复测](server-and-deploy.md#在-windows-上构建与复测)检查导出包。
