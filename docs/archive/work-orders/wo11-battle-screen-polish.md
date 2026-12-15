# WO11 工单 · 战斗画面精修

**已实现** · Godot 4.7.2 · 表现层设计基线 `6012b48` · 本工单代码差异基线 `b306f7e` · 阶段一至五及 3.5 验收于 `abf82ac`，阶段六「攻守表达」实现于 `848229b`。

战斗画面现在有 9 个以上的边框面板，部分还层层嵌套，画面拥挤、背景被压成中间一条。攻防对比在上次改动后移进了战斗记录，战场上缺少「这一击为什么扣这么多」的高光。出牌、多颗骰子和受击也表达得不够。本工单把战斗改成**全屏背景、信息浮在背景上**的演出画面，并补齐上述几处表达。

## 约束（必须遵守）

- **只改 Godot 客户端表现层。** 不改 TypeScript 规则、联机协议、`godot/scripts/rules/` 本机规则引擎，也不改 `content_catalog.json`、`rules_data.json`。WO10 的规则对齐不能受影响。
- **客户端不推算规则。** 画面上的数字只能来自事件字段（`attackRolled.total`、`battleDamage.amount` 等），不在客户端预估卷轴效果后的数值。见 [godot/README.md](../../../godot/README.md) 的「主界面」一节。
- **完美像素规范**（见 [godot/README.md](../../../godot/README.md)「画面与素材」）：布局按 960×540 画布像素写，画布变大时要能拉伸；字号取 12 的整数倍；不对控件做缩放或旋转，动效只用整像素位移、逐帧图片或透明度变化。
- **演出时序不变。** 沿用 `EventQueue` 的事件顺序和 `DEFAULT_DURATIONS`。新增的演出放在现有事件的播放窗口内，「跳过演出」后立即到达最终状态且保持安静。重复广播、切席、重开不能重播动画或音效。
- 每个阶段单独提交，提交信息沿用仓库风格（如 `feat(ui): …`、`fix(ui): …`）。每个阶段都要让 Godot 无界面测试全部通过。

## 现状速览

| 文件 | 内容 |
|---|---|
| [battle_panel.tscn](../../../godot/scenes/battle_panel.tscn) | 节点树：`Header`（顶栏）→ `Arena/Field`（背景 `Scenery`、两侧 `SideA`/`SideB`）→ `Footer`（`Actions` 手牌区，内含 `Beat` 提示条和 `Confirm`；`Journal` 战斗记录）。 |
| [battle_panel.gd](../../../godot/scripts/client/ui/battle/battle_panel.gd) | 第 50–55 行给各区域套框。负责标题、先攻、战斗记录、选牌和提交。 |
| [battle_combatant.gd](../../../godot/scripts/client/ui/battle/battle_combatant.gd) | 单侧角色：立绘、`_hud`（名字、血条、状态）、`_dice_stack`（骰子 + 算式板）、飘字 `change`。 |
| [battle_scenery.gd](../../../godot/scripts/client/ui/battle/battle_scenery.gd) | 远景和草地背景，取自 `assets/lobby/summit-camp.png`。 |
| [roll_face.gd](../../../godot/scripts/client/ui/common/roll_face.gd) | 单颗骰子的绘制和翻滚，`LAND_AT = 0.32` 为落定时刻。 |
| [hand_rail.gd](../../../godot/scripts/client/ui/common/hand_rail.gd)、[scroll_card.gd](../../../godot/scripts/client/ui/common/scroll_card.gd) | 手牌排布和卡面。 |
| [ui_theme.gd](../../../godot/scripts/client/ui/art/ui_theme.gd) | 颜色、`pixel_box`、`flat_box`、`apply_text_shadow`（第 307 行，只有右下单向阴影）。 |
| [event_audio.gd](../../../godot/scripts/client/audio/event_audio.gd) | 落骰、命中、胜利三种音效的触发。 |
| [event_queue.gd](../../../godot/scripts/client/playback/event_queue.gd) | 各事件播放时长：`attackRolled`/`defenseRolled` 640ms、`battleDamage` 560ms、`scrollConsumed` 440ms 等。 |
| [inspect_overlay.gd](../../../godot/scripts/client/ui/inspect/inspect_overlay.gd) | 现有详情弹层，有 `open_resources(player_id)` 和 `open_boss(region_id)`，没有普通敌人的入口。 |

## 阶段一 · 修复多颗骰子只画一颗

**问题。** [battle_combatant.gd 第 170–173 行](../../../godot/scripts/client/ui/battle/battle_combatant.gd#L170-L173) 只取 `faces[0]` 来画骰子，合计 `total` 却包含所有骰子。装备的 `extraDice`、`diceCount` 修正会多掷骰子（见 `src/game/__tests__/equipment/additionalEquipmentCards.test.ts`），这时画面上的骰面和合计对不上。

**改动。**
- `_face: int` 改成 `_faces: Array[int]`，`_dice_stack` 中的单个 `die` 改成一排 `roll_face` 节点，数量等于 `dice.size()`。
- 1–2 颗时用 `art_size = 48`；3 颗及以上用 32，一排放不下时换行。D6 以外的骰子沿用 `roll_face.gd` 的数字方块画法。
- 翻滚动画让每颗骰子各自变化（可以按序号错开几帧），统一在 `LAND_AT` 落定。
- 先攻骰仍是每侧一颗。

**验收。** 在 `test_battle_pve.gd` 新增用例：`attackRolled.dice = [3, 4]`、`total = base + 7` 时画出 2 颗骰子，骰面分别为 3 和 4；`dice = [6]` 时只画 1 颗。现有断言全部通过。

## 阶段二 · 去框，背景铺满全屏

目标：只给**能点的东西**（卡牌、确认按钮、跳过按钮）保留边框，其余信息直接浮在背景上。

**改动。**

1. **背景铺满。** `Scenery` 改为铺满整个 `BattlePanel`（包括原来顶栏和底栏的区域），去掉 `Arena` 的 2px 边框。两侧角色仍站在草地上，脚下位置按新高度重新计算。建议把场景结构改成「底层 `Scenery` 全屏 + 上层叠放的 HUD 控件」，不再用 `VBoxContainer` 把战场夹在中间。
2. **文字描边。** 在 `ui_theme.gd` 新增 `apply_text_outline(label, pixels)`：深色（`INK`）描边，四周都有。可以先试 Godot 的 `outline_size` + `font_outline_color`，按 2 倍窗口截图确认边缘没有半透明像素。如果不清爽，就改成自绘的 8 方向 1px 描边。浮在背景上的文字一律改用描边，不再用 `apply_text_shadow`。
3. **顶栏。** 去掉 `Header` 的木纹框。地名/标题、遭遇类型、回合数和先攻改成描边文字，直接写在天空区域。「跳过演出」按钮保留按钮样式。
4. **角色信息。** 去掉 `_hud` 的深底框。名字、心形图标和血条浮在角色上方或画面上角。血条自身的边框保留，那是信息的一部分。
5. **骰子算式板。** 去掉 `plate`。只保留骰子和合计数字（24 号，描边）。`roll` 那行小字（「攻击 · D6」）可以保留，但要改成描边、不加底。
6. **底栏。** 去掉 `Actions` 的木纹框和 `Beat` 的嵌套框。手牌下面垫一条半透明深色渐变（从画面底边往上约 150px，`INK` 从约 0.7 透明度过渡到 0），保证卡牌和提示文字可读。也可以用像素网点做渐变，但不能加边框。
7. **战斗记录。** 去掉羊皮纸框。默认收起：右下角只显示最新 3 行，垫无边框的半透明 `INK` 底（约 0.55）。点击标题「战斗记录」后展开为完整的滚动列表（底色约 0.8），再点一次收起。`log_text` 仍保存完整文本（测试依赖它），收起时的预览另用一个节点，比如 `log_preview`。

**注意。**
- `reserve_seat_banner()` 会在单人双席调试时让出顶部 20px，改布局后要保留这个行为。
- 在 960×540、1280×720、1920×1080 三种画布下检查，控件不能超出屏幕或相互遮挡。四人局的长名字要能截断或换小字号。

**验收。** 一屏中带边框的面板只剩卡牌、确认按钮和跳过按钮。三种画布下各截一张图，附在提交说明或验收记录里。

## 阶段三 · 攻防高光、血条残影、信息去重

**1. 攻防对决。** 设计稿 `docs/design/pixel-ui/Battle.dc.html` 在伤害前有一拍「攻 8 − 防 2 = 6」和「命中！/防住了！/最后一击」。不改时序，按下面的时点实现：
- `defenseRolled` 落定后（`progress ≥ LAND_AT`），画面中央显示「8 ⚔ 2」：攻击方合计在左、防御方合计在右，用大号描边数字，不加框。数字取自已揭示的 `attackRolled.total` 和 `defenseRolled.total`。
- `battleDamage` 开始时，中央改为结论：`amount > 0` 显示「命中！」，`amount == 0` 显示「防住了！」，`hpAfter == 0` 显示「最后一击」。结论持续到该事件结束。
- 没有配对攻防骰的伤害（装备代价、反伤等，参考 `battle_panel.gd` 中的 `_has_defended_roll`）不显示对决，只显示受击和飘字。
- 先攻阶段不显示对决。

**2. 血条残影。** `battleDamage` 播放时，血条主体立刻落到 `hpAfter`，`hpAfter` 到 `hpBefore` 之间先用浅色残影填满，在事件后半段逐步缩回（每帧按整像素计算宽度）。事件结束或跳过后残影消失。治疗反过来：残影先亮出新增部分，主体再追上。末击要同时表达伤害数字和实际扣的血（例如伤害 5、生命 2 → 0），参见 [WO8 工单](wo8-slime-combat.md)。

**3. 飘字。** 伤害/治疗/「防住」的 `change` 标签在事件期间按整像素上移约 12–16px，最后 25% 时间淡出。

**4. 信息去重。**
- 生命文字只保留「当前 / 上限」，去掉「生命 8 → 2 / 8」中的箭头写法，变化由血条和飘字表达。
- 名字后面不再写「· 攻击方 / 防守方」，只用剑/盾图标表示，图标可以加悬停说明。
- 底栏提示（`beat_text`）只用于需要玩家行动或等待对方的情况（「等待某某决定是否使用卷轴……」「本轮无可用卷轴」）。纯演出说明交给中央的对决文字，避免和战斗记录重复。

**测试影响。** 下列断言依赖现有文案，要按新文案同步修改（修改断言文案可以，删掉断言不行）：
- `test_battle_pve.gd`：`health.text.contains("5 / 100")`、`"0 / 107"`、`beat_text` 的等待文案、`roll.text == "攻击 · D20"`
- `run_presentation_smoke.gd` 第 107、125、132 行：`roll.text`、`total.text`、`change.text`、`health.text`
- `test_battle_pvp.gd`：`beat_text` 等待文案、`journal_note` 的「对方已提交」

**验收。** 遮住战斗记录跑种子 108（流程见 [WO8 工单](wo8-slime-combat.md)「固定对局」），能从画面上直接读出：第一击是「8 ⚔ 2」后命中扣 6，第二击是「2 ⚔ 6」后防住，第三击是「最后一击」，伤害 5、生命 2 → 0。

## 阶段 3.5 · 版面与层次调整

阶段二完成后的实机截图：[wo11-after-stage2.png](../../work-orders/reference/wo11-after-stage2.png)（960×540 画布，种子 108 第 1 轮）。去框以后画面干净了，但视觉层次还有问题：背景比角色抢眼，信息离角色太远，文字主次颠倒。本阶段在阶段三之后做，不改时序、不改规则，只调整布局、颜色和字号。

**1. 压暗背景，让角色突出。**
- 截图中最亮、饱和度最高的是正中间的橙红色山峰和火把，视线会先落到背景上。在 [battle_scenery.gd](../../../godot/scripts/client/ui/battle/battle_scenery.gd) 中给远景整体降低亮度和饱和度约 20–30%：可以给 `PANORAMA` 加 `modulate` 色调，也可以在远景上叠一层半透明的冷色或 `INK`。草地前景只稍微压暗，保持角色脚下可读。
- 史莱姆是绿色，站在绿草上几乎分不出来。角色脚下的阴影（[battle_combatant.gd](../../../godot/scripts/client/ui/battle/battle_combatant.gd) 的 `_draw()`，现在用 `LOBBY_PINE`）改成明显更深的颜色，宽度和形状保持像素块。
- 可选：给立绘加 1px `INK` 外轮廓（shader 或预处理贴图都可以）。如果加了，旅者和敌人要统一处理。

**2. 名字和血条贴近角色。**
- 现在名字和血条在画面高度约 1/4 处，离角色很远。血条约 210×8px，又细又长。
- 改为显示在各自角色头顶上方：血条宽 100–120px、高 10–12px，名字在血条上方居中。生命数值放在血条右侧或叠在血条上，只显示「当前 / 上限」（与阶段三一致）。
- 头顶区域从上到下排列：飘字和阶段四的出牌提示 → 名字 → 血条 → 立绘。几者不能互相遮挡，也不能遮住阶段三的中央对决文字。
- 状态和词条（阶段五会改成图标）放在血条下方或旁边，不再挂在画面上方。

**3. 调整文字主次。**
- 主按钮的文字比提示文字小：「直接投骰」是 12 号，「本轮无可用卷轴」是 24 号。改为按钮 24 号，提示 12 号（也可以把提示和图标改成弱化颜色）。确认按钮在「打出并确认 · N」较长时仍要放得下。
- 名字颜色要能区分双方：玩家用自己的识别色（`actor.color`），敌人统一用暖红色（在 `ui_theme.gd` 中新增常量，比如 `ENEMY_NAME`）。PvP 时双方各用自己的识别色。现在两边都是浅青色。
- 名字字号最大 24 号，必须比遭遇标题小一档或颜色更弱，不能跟标题抢。

**4. 合并顶部信息。**
- 遭遇名和回合数合成一行，在顶部居中，比如「岩坡兽影 · 第 1 轮」。遭遇类型（「山路遭遇」等，即 `kicker`）作为小字放在下面，或者放进悬停说明。左上角不再单独放标题。
- 「先攻 3 : 2」只在先攻演出和第 1 轮显示（可以放在标题行下方），之后隐藏，先攻结果在战斗记录里能查到。
- 单人双席调试的座位横幅（`reserve_seat_banner`）仍要留出位置，不能和新标题重叠。

**5. 角色放大，站低一点。**
- 现在角色约 128px，脚踩在画面高度约 63% 处。下方到底栏之间是一大片空草地，两个角色离得也远。
- 立绘放大一档（目标约 160px，按 16 的倍数取整，并相应放宽 `_layout()` 中 64–144 的上限），脚下落在画面高度约 70–72% 处，两人的中心往画面中间收（比如从现在的 35% / 65% 调到约 38% / 62%）。
- 两人之间留出的空地给阶段三的「8 ⚔ 2」用，在三种画布下检查都不重叠。

**6. 战斗记录收起时要紧凑。**
- 收起状态下，底板高度按实际行数（1–3 行）计算，不再固定约 290×90。宽度收窄到约 220–240px，长句换行或截断。
- 展开状态不变。

**测试影响。** 阶段三改过的文案断言可能要再改一次：`title`、`kicker`、`initiative` 的文字和可见性（`run_presentation_smoke.gd` 第 107 行检查了 `initiative.text`）。新增断言：
- 第 1 轮之后 `initiative` 不可见
- 名字颜色玩家取识别色，敌人取 `ENEMY_NAME`
- 确认按钮字号为 24
- 三种画布下名字、血条、对决文字和手牌的矩形互不相交

**验收。** 用种子 108 在 960×540、1280×720、1920×1080 下各截一张选牌前的画面和一张「8 ⚔ 2」的画面，存进 `docs/work-orders/reference/`，与 [wo11-after-stage2.png](../../work-orders/reference/wo11-after-stage2.png) 对比。截图中第一眼应当落在两个角色和中央对决上，史莱姆能和草地分开。

> 背景像素颗粒比角色细（混合像素密度），这一条要等换正式美术时统一，见「不在本工单范围」。本阶段的压暗会减轻这个问题。

## 阶段四 · 出牌演出与打击感

**1. 出牌。** 战斗中收到 `scrollConsumed`（字段含 `playerId`、`kind`，所有座位可见）时，在出牌一方的角色头顶短暂显示卷轴图标和名称（名称取自 `Catalog.scroll_info(kind)`），在 `scrollConsumed` 的 440ms 窗口内上浮再淡出。同一批出多张时依次显示。PvP 双方和观战席都能看到。

**2. 受击。**
- 白闪：`amount > 0` 时，受击立绘在命中瞬间白闪 2 帧。可以用 `modulate` 大于 1 的值，或用一个简单的 `CanvasItem` shader。
- 震屏：`amount > 0` 时战场整体按整像素抖动约 120ms（幅度 2px）。`amount == 0` 不抖。
- 倒下：`hpAfter == 0` 的一方在 `battleEnded` 窗口内整像素下沉几像素并闪烁 2–3 次，最后保持变暗。现有 `bar.value == 0 → darkened` 的处理保留。

**3. 音效。** 在 `event_audio.gd` 增加三种：
- 防住：`battleDamage.amount == 0`
- 出牌：`scrollConsumed`，仅限战斗中
- 战败：PvE 使用 `playerLost`；PvP 使用 `winnerSide` 和当前座位区分胜负，观战席只听公共出牌和攻防音效。

先放占位短音效到 `godot/assets/audio/`（可以用 jsfxr 一类工具生成，许可要允许商用），在 [godot/README.md](../../../godot/README.md) 记录来源。同一事件 ID 只响一次，跳过时不响，静音回放仍要通过。

**验收。** `run_presentation_smoke.gd` 有声回放中，第二击（防住）有防住音的信号，`--muted` 回放正常。无界面测试新增：`scrollConsumed` 只显示一次，跳过后不残留；重复广播不重播白闪和音效。

## 阶段五 · 敌人详情、卡牌说明、倍速

**1. 点击查看对手。** 两侧立绘接收点击（现在是 `MOUSE_FILTER_IGNORE`）：
- 玩家：调用 `inspect_overlay.open_resources(player_id)`。
- 首领：调用 `open_boss(region_id)`。
- 普通/精英敌人：在 `inspect_overlay.gd` 新增 `open_enemy(enemy: Dictionary)`，显示名称、攻防基础值、技能和词条说明。数据来自 `playback.lingering_battle_enemy` 或 `Catalog.enemy_info()`。
- 详情弹层要盖在战斗面板之上，关闭后回到战斗，不影响演出播放。

**2. 词条改成图标。** `side_b.status` 现在把词条和倒计时拼成一长串文字。改成一排小图标（稀有度用底色区分），悬停或聚焦时显示完整说明。霜冻、崩解倒计时等状态同样处理，倒计时数字可以直接叠在图标上。

**3. 卡牌说明挪到手牌上方。** 悬停或聚焦卡牌时，说明现在显示在右下角战斗记录里的 `journal_note`。改为显示在手牌正上方（描边文字或半透明底，不加边框）。「对方已提交」也放在这里。

**4. 倍速。** 战斗中提供 1× / 2× 切换（放在跳过按钮旁），按住空格时临时加速。实现时在 `playback_controller.advance(delta_ms)` 的调用处乘倍率，不要改 `enqueue` 的 `speed` 参数，这样已排队的事件也会立即加速。倍率保存到用户设置，非战斗演出不受影响。

**验收。** 无界面测试覆盖：点击敌人打开详情、关闭后战斗状态不变；词条图标的悬停说明包含原来的完整文字；2× 下一轮演出耗时约减半，跳过照常可用。

## 阶段六 · 攻守表达（脚下光圈、站位与对决方向）

阶段一至五及 3.5 已于 `abf82ac` 完成。当前仍靠名字旁的剑/盾图标（`role_icon`）提示攻守，且中央对决固定把攻击方合计放在左侧，导致右方进攻时数字和两侧角色位置相反。本阶段让角色自身和中央对决直接表达「谁打谁」，不再用剑/盾图标。

**1. 去掉剑/盾角色图标。**
- 移除 [battle_combatant.gd](../../../godot/scripts/client/ui/battle/battle_combatant.gd) 中名字旁的 `role_icon` 图标，不再用剑/盾区分攻守。
- 保留攻守语义信息：在 `inspect_button`（或头顶区域）的悬停说明与 `accessibility_description` 中保留「攻击方 / 防守方」，并暴露明确的状态字段（如 `is_attacking: bool`）供界面绘制和测试核对。

**2. 脚下光圈表示攻击方。**
- 在 `battle_combatant.gd` 的 `_draw()` 中，只有当前攻击方脚下在深色像素阴影外围画出金色像素椭圆光圈（使用 `Palette.GOLD_BRIGHT`，只用整像素矩形阶梯拼出，不做缩放或抗锯齿）；防守方只画普通深色阴影。有和无二选一，色盲玩家也能区分，不与玩家识别色或敌人红名冲突。
- 时机：先攻落定前（`battleStarted` 或 `initiativeRolled` 且 `progress < Face.LAND_AT`）双方均不显示光圈；`initiativeRolled` 落定瞬间，光圈首次落在 `firstAttacker` 脚下，配合「某某先行动」提示让玩家第一次就看懂光圈含义。
- 倒下（`battleEnded` 且己方或对方 `bar.value == 0`）后，倒下方或已结束战斗不继续显示光圈。

**3. 攻击方前移与换轮小跳。**
- 常态站位：当前攻击方向画面中央前移 `4–6px`（左方 `+dx`，右方 `-dx`，整像素），防守方停在原位。脚下阴影与光圈跟随该前移位置同步移动。
- 动画叠加：现有的 `battleDamage` 出手前探（`direction * roundi(20 * pulse)`）与受击回弹在常态前移基础上叠加，不覆盖回原点。
- 换轮节拍：收到 `battleRoundAdvanced`（300ms）时，光圈切换到新一轮攻击方，双方立绘同步做一次整像素小跳（向上约 `4–6px` 再落回）并完成站位交接。跳过演出后立即到达新站位且垂直位移归零。

**4. 中央对决固定左右并标明攻击方向。**
- 修正 [battle_panel.gd](../../../godot/scripts/client/ui/battle/battle_panel.gd) 第 238 行的 `duel.text`：左侧数字固定对应左方（`side_a`）合计，右侧数字固定对应右方（`side_b`）合计，中间用指向防守方的箭头表示攻击方向：
  - 左方攻击、右方防守：`%d » %d`（如种子 108 第 1 轮 `8 » 2`、第 3 轮 `7 » 2`）
  - 右方攻击、左方防守：`%d « %d`（如种子 108 第 2 轮左方防守 6、右方攻击 2，显示 `6 « 2`）
- 渲染核对：先在实机截图检查当前缝合像素字体中 `«` / `»` 的清晰度；如果缺字或字形偏小，改用同尺寸自绘像素箭头（水平像素块拼出），保持无边框。
- `battleDamage` 阶段的「命中！」「防住了！」「最后一击」保持不变。

**测试影响。** 同步更新依赖 `role_icon` 和 `⚔` 的断言（只按新设计调整断言方式，不能删减检查项）：
- `test_battle_pve.gd` 第 202、264 行与 `test_battle_pvp.gd` 第 186、188 行：改查攻守状态与无障碍/悬停文案，不再查 `role_icon`。
- `run_presentation_smoke.gd` 第 122 行：`exchanges` 改为 `["8 » 2", "6 « 2", "7 » 2"]`。
- 新增断言：
  - 先攻落定前双方均无光圈；落定后仅先攻方显示光圈并前移；
  - `battleRoundAdvanced` 播放中途有小跳垂直位移，结束或跳过后归零且攻守光圈与前移位置互换；
  - 右方进攻时 `duel.text` 左侧为左方防御合计、右侧为右方攻击合计且箭头指向左侧。

**验收。** 通过无界面回归（检查数只增不减）、双客户端与单人双席联机冒烟、以及种子 108 的桌面有声/静音回放。在 `docs/work-orders/reference/wo11/stage6/` 保存第 1 轮左打右（`8 » 2`）与第 2 轮右打左（`6 « 2`）截图，核对脚下光圈、站位前移和箭头方向。完成后将阶段六提交号、检查数与截图链接补入文末「验收记录」，并把文首状态改回「已实现」。

## 不在本工单范围

- **装备、敌技、赐福的被动触发提示。** 规则引擎目前只把这些写进 `narration` 文本，没有带 `side` 和来源的结构化事件。要在角色头顶显示「荆棘甲 · 反伤 1」，需要在 TypeScript 引擎和 Godot 本机规则里同时新增事件（比如 `battleEffectTriggered`），并重新跑 WO10 轨迹对齐。另开工单处理。
- 商店、赌场、交易、地图事件、PvP 结算和终局弹层的重设计。
- 正式美术素材替换。替换时统一背景和角色的像素颗粒大小：现在远景按画布放大，像素明显比 4 倍放大的角色细。

## 完成标准与交付

| 项目 | 要求 |
|---|---|
| 自动回归 | `godot --headless --path godot --script res://tests/run_tests.gd` 全部通过，运行时错误和孤儿节点均为 0。测试总数只能增加。 |
| 联机冒烟 | 启动 `npm.cmd run dev:server` 后，`run_ws_smoke.gd`、`run_solo_debug_smoke.gd` 通过。 |
| 桌面回放 | `run_presentation_smoke.gd` 有声和 `--muted` 均通过，并用 `--captures=<目录>` 导出关键帧截图。 |
| 规则不受影响 | `git diff b306f7e --stat` 中不出现 `src/game/`、`server/`、`godot/scripts/rules/` 和两个 JSON 数据文件。`npm.cmd test` 通过。 |
| 文档 | 更新 [godot/README.md](../../../godot/README.md)「主界面」中描述战斗界面的段落，在 [godot-migration.md](../../godot-migration.md)「当前工单顺序」加入 WO11。在本文件末尾补「验收记录」，写清各阶段的提交号、测试数量和截图位置。 |

> 本机 Intel Arc 驱动的原生 OpenGL 在退出时偶发访问冲突（见 WO8 验收记录）。桌面回放如果遇到，加 `--rendering-driver opengl3_angle` 复核。

## 验收记录

2026-12-11，Windows，Godot 4.7.2。每次阶段提交前均运行 `res://tests/run_tests.gd`，以下检查全部通过，运行时错误和孤儿节点均为 0。阶段 3.5 在实施期间补入，基于已完成的出牌和详情交互调整了最终布局。

| 阶段 | 提交 | Godot 检查数 |
|---|---|---:|
| 一 · 多颗战斗骰同步落定 | `7cd32d2` | 1,067 |
| 二 · 全屏背景与折叠日志 | `8939e5b` | 1,069 |
| 三 · 攻防对决、血条残影与飘字 | `9871091` | 1,071 |
| 四 · 出牌、受击和胜负音效 | `0f3c10e` | 1,076 |
| 五 · 详情、状态图标、手牌说明与倍速 | `0e1e5c1` | 1,095 |
| 3.5 · 角色站位、头顶信息与视觉层次 | `134adbf` | 1,101 |
| 六 · 攻击方脚下光圈、换轮小跳与对决方向 | `848229b` | 1,130 |

### 阶段一至五及 3.5

双客户端 WebSocket 和单人双席冒烟均通过。桌面回放使用 ANGLE 跑通种子 108 和 175。有声回放检测到防住音，静音回放隐藏了整块战斗记录，仍逐次核对中央对决、实际伤害和生命值。末击显示「−5」「实扣 2」和「0 / 8」。[命中](../../work-orders/reference/wo11/final/04-hit.png) · [防住](../../work-orders/reference/wo11/final/05-hit.png) · [末击](../../work-orders/reference/wo11/final/06-hit.png)

| 逻辑画布 | 最终选牌前画面 | 第一轮防御骰落定 |
|---|---|---|
| 960×540 | [选择](../../work-orders/reference/wo11/final/choice-960x540.png) | [8 ⚔ 2](../../work-orders/reference/wo11/final/duel-960x540.png) |
| 1280×720 | [选择](../../work-orders/reference/wo11/final/choice-1280x720.png) | [8 ⚔ 2](../../work-orders/reference/wo11/final/duel-1280x720.png) |
| 1920×1080 | [选择](../../work-orders/reference/wo11/final/choice-1920x1080.png) | [8 ⚔ 2](../../work-orders/reference/wo11/final/duel-1920x1080.png) |

阶段二的三张原始回放图保存在 [layout](../../work-orders/reference/wo11/layout/)。最终尺寸检查还覆盖长名字和 12 张手牌，验证了名字、血条、中央对决区域、手牌与确认按钮的边界。

规则目录及两份数据文件对工单提交 `b306f7e` 的 Git 差异为空。此基线已包含先前合入的 WO10。本机启用 `core.autocrlf=true`，当前工作目录运行 `npm.cmd test` 得到 698/699，唯一失败项是 `godotRulesData.test.ts` 的逐字节检查。该文件检出时使用 CRLF，统一为 LF 后与 Git 对象逐字节相同。用 `git -c core.autocrlf=false archive` 导出同一提交 `134adbf`，核对 Git 原始字节后复跑，62 个测试文件、699 项全部通过。

### 阶段六

2026-12-11，Windows，Godot 4.7.2。已查看种子 108 在 960×540 下的两张实机截图。第 1 轮旅者向右前移 5px，只有旅者脚下有金圈。第 2 轮旅者退回原位，史莱姆向左前移 5px，金圈随之换到史莱姆脚下。两轮的箭头都指向防守方，左右数字与角色位置一致。[第 1 轮 · 8 » 2](../../work-orders/reference/wo11/stage6/round-1.png) · [第 2 轮 · 6 « 2](../../work-orders/reference/wo11/stage6/round-2.png)

首轮截图中，像素字体的双箭头比数字矮，战场底边也裁掉了光圈前沿。最终版用整像素矩形绘制 21px 高的双箭头，在战场底边留出光圈空间。立绘的悬停提示与无障碍描述同步显示攻守身份。

| 验收项 | 结果 |
|---|---|
| 无界面回归 | `run_tests.gd` 通过 1,130 项，较上一阶段增加 29 项。覆盖先攻落定、左右攻守、前探与回弹、换轮小跳、重复广播、跳过、倒下及三种画布的光圈边界。0 失败、0 运行时错误、0 孤儿节点。 |
| 联机冒烟 | 双客户端 `run_ws_smoke.gd` 与单人双席 `run_solo_debug_smoke.gd` 均通过，各为 0 运行时错误、0 孤儿节点。 |
| 桌面回放 | `run_presentation_smoke.gd` 使用 ANGLE，有声与 `--muted` 均通过种子 108 的三轮攻防与领奖，以及种子 175 的隧道回放。有声模式检测到防住音，静音模式通过混音静音检查。两次均为 0 运行时错误、0 孤儿节点。 |
| 规则与数据 | 对 `b306f7e` 核对 `git diff --stat`，`src/game/`、`server/`、`godot/scripts/rules/`、`content_catalog.json` 和 `rules_data.json` 差异为空。当前工作区直接运行 `npm.cmd test`，62 个文件、699 项全部通过。 |
