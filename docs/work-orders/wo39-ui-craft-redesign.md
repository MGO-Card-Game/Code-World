# WO39 · 像素界面质感重构与去模板化

**2026-12-25 · 阶段 1～5 已实现，三处交互与显示问题已修复，视觉细节待收尾**　仅改动客户端界面视觉与控件布局，不改动规则引擎、内容数据、房间服、网络协议、音频或播放时序。已按**方案 A（暖木酒馆 + 羊皮纸手账 + 首领/怪物暗石反差）**落成统一像素 UI 图集 [ui_kit.png](../../godot/assets/ui/ui_kit.png)。[修复记录与待办](#7-复核与修复2026-12-25)

实机验收截图：[大厅](reference/wo39/after-lobby.png) · [地图与结束回合](reference/wo39/after-map-hud.png) · [冒险手记](reference/wo39/after-map-journal.png) · [旅者档案](reference/wo39/after-traveler-dossier.png) · [首领图鉴](reference/wo39/after-boss-bestiary.png) · [怪物图鉴](reference/wo39/after-monster-bestiary.png) · [战斗 HUD](reference/wo39/after-battle-hud.png) · [峰顶血条](reference/wo39/after-summit-battle.png) · [战斗记录](reference/wo39/after-battle-journal.png) · [交易台](reference/wo39/after-trade.png) · [游戏设置](reference/wo39/after-settings.png) · [等待室](reference/wo39/after-waiting-room.png) · [赌场转盘](reference/wo39/after-casino-wheel.png) · [沿途商栈](reference/wo39/after-shop.png) · [铁匠铺](reference/wo39/after-forge.png) · [装备回收](reference/wo39/after-equipment-sale.png) · [战利品总览](reference/wo39/after-pve-rewards.png) · [终局榜单](reference/wo39/after-final-standings.png)

[工单索引](../godot-migration.md#后续工单) · [主题与边框](../../godot/scripts/client/ui/art/ui_theme.gd) · [旅者与敌情档案](../../godot/scripts/client/ui/inspect/inspect_overlay.gd) · [地图操作栏](../../godot/scripts/client/ui/overlays/phase_overlay_router.gd) · [战斗界面](../../godot/scripts/client/ui/battle/battle_panel.gd) · [像素规格校验](../../scripts/art/pixel_specs.py)

## 1. 背景与现状诊断

当前版本的场景、立绘、敌人、装备图标、卷轴插画、新版骰子及[大厅木牌](reference/wo14/lobby.png)已具备较强的手绘像素质感，但包裹它们的大多数弹窗、底栏与基础控件仍停留在程序生成的平涂框体阶段，造成「美术层」与「界面壳层」明显割裂。

### 1.1 共性问题

| 根源 | 现状表现 | 主要位置 |
|---|---|---|
| **纯色程序方框替代材质** | 除大厅木牌使用 [drawer-trim.png](../../godot/assets/lobby/drawer-trim.png) 外，绝大多数界面由 `pixel_box()` / `flat_box()` 生成纯平色块 + 2px 实线框，缺乏木纹、羊皮纸、金属铆钉、高光斜角与装饰角花。全游戏几乎所有弹窗统一套用 `#231c33` / `#171126` 深紫黑底板，与暖色商栈、炽热铁匠铺、翠绿山林背景脱节。 | [ui_theme.gd](../../godot/scripts/client/ui/art/ui_theme.gd)、[phase_modal.gd](../../godot/scripts/client/ui/common/phase_modal.gd) |
| **网页 / 后台仪表盘排版套路** | 频繁出现 1px 细灰分割线与末端挂方块的拉长横线、左侧 2px 彩条卡片（Notion Callout 样式）、灰紫底小方片标签（`D6`、`SR · 饰品`、`手牌 20/20`）、现代 Web 滑动开关 Toggle、Godot 原生 `SpinBox` 以及过长的 `·` 点分元信息串。 | [inspect_overlay.gd](../../godot/scripts/client/ui/inspect/inspect_overlay.gd)、[settings_panel.gd](../../godot/scripts/client/ui/lobby/settings_panel.gd)、[trade_side.gd](../../godot/scripts/client/ui/trade/trade_side.gd) |
| **按钮盲目横向撑满** | 大量按钮设置 `SIZE_EXPAND_FILL` 撑满整行（300～500 px 扁长条），如[本机菜单](reference/wo14/menu-960x540.png)「继续游戏」、[终局结算](reference/governance-phase-6/crown.png)「再来一局」、[湖中女神](reference/wo27/lakeGoddess-960x540.png)选项、[铁匠铺](reference/wo22/inscribe-960x540.png) Tab 等，缺乏按钮实体比例与呼吸感。 | [local_game_menu.gd](../../godot/scripts/client/ui/lobby/local_game_menu.gd)、[outcome_overlay.gd](../../godot/scripts/client/ui/overlays/outcome_overlay.gd)、[map_event_overlay.gd](../../godot/scripts/client/ui/map_event/map_event_overlay.gd)、[forge_overlay.gd](../../godot/scripts/client/ui/shop/forge_overlay.gd) |
| **像素与平滑矢量混用** | 地图头像血环使用抗锯齿矢量 `draw_arc(..., true)`，赌场转盘使用矢量 `draw_circle` / `draw_colored_polygon` 与前端进度条概率表，破坏完美像素一致性。 | [roster_cards.gd](../../godot/scripts/client/ui/board/roster_cards.gd#L77-L84)、[casino_wheel.gd](../../godot/scripts/client/ui/shop/casino_wheel.gd#L84-L128) |

### 1.2 现状基线对照

- **档案与情报**：[旅者档案](reference/wo23/inventory.png) · [首领情报](reference/wo15.5/giants/dragon-intel-960x540.png) · [怪物档案](reference/wo12/stage4-intel.png)
- **棋盘主界面**：[底栏与结束回合](reference/wo15.5/party-960x540.png) · [快捷信息卡](reference/wo15.5/party-info-960x540.png) · [冒险手记](reference/wo15.5/party-journal-960x540.png)
- **战斗界面**：[选牌与提交按钮](reference/wo15.5/battle/cards-960x540.png) · [峰顶血条](reference/governance-phase-6/claw.png) · [撤退确认](reference/wo36/retreat.png) · [战斗记录](reference/wo15.5/battle/journal-960x540.png)
- **经营与系统弹窗**：[本机菜单](reference/wo14/menu-960x540.png) · [沿途商栈](reference/wo19/shop-owner.png) · [旅商补给](reference/wo19/camp-960x540.png) · [铁匠铺](reference/wo22/inscribe-960x540.png) · [装备回收](reference/equipment-resale/equipment-remove-shop-960x540.png) · [出售卷轴](reference/scroll-hand/sale-960x540.png) · [地图事件](reference/wo27/lakeGoddess-960x540.png) · [终局结算](reference/governance-phase-6/crown.png) · [战利品总览](reference/wo37/elite-960x540.png) · [装备替换](reference/wo19/swap-960x540.png) · [赐福抉择](reference/wo25/blessings.png)

## 2. 设计原则与工程边界

1. **严格完美像素**：以 960×540 为逻辑画布基准，所有新 UI 九宫格与控件贴图按最近邻整数像素绘制；字号保持 12 的整数倍（12 / 24 / 36 / 48）；淘汰平滑抗锯齿矢量圆弧与多边形。
2. **按场景区分材质，不再万物深紫**：建立 **3 套基础材质锚点**——「暖木铜钉」（系统菜单、设置、大厅/等待室、商栈、旅商、交易台）、「羊皮纸 / 皮革手账」（旅者档案、冒险手记、战斗记录、事件正文）、「暗石 / 铸铁铭牌」（怪物与首领图鉴、战斗血槽、危险动作）。
3. **按钮定宽、层次分明**：高频主按钮（结束回合、战斗掷骰/出牌、确认）采用带立体斜角、按压下沉与图标的专属像素件；常规弹窗按钮按文案与图标定宽或设上限，禁止无理由拉满 400+ px。
4. **边框与信息层级**　边框用于划分功能区、标识可操作控件和提示选中或焦点状态。普通读数优先靠留白、对齐和字号分组，避免每个数值、说明和状态各套一个框。让玩家先看到关键数值，再看到图标和修正说明。参照[档案属性区前后对照](#档案属性区复测)。
5. **零规则与架构侵入**：
   - 不改动 `godot/scripts/shared/`、`godot/scripts/server/`、`godot/data/`，协议版本与内容指纹保持不变。
   - 保持 [架构依赖规范](../../godot/tests/unit/test_architecture.gd)：`art/`、`common/`、`effects/` 不反向引用具体业务界面。
   - 保留既有节点路径、动作派发、键盘 Tab/Enter/Esc 导航、鼠标隐焦点框、悬停/读屏说明以及暗牌和交易草稿隐私边界。
   - 新增 PNG 全部纳入 [pixel_specs.py](../../scripts/art/pixel_specs.py) 与 [test_pixelize_asset.py](../../scripts/art/test_pixelize_asset.py)，并同步 `.uid` 与导出清单检查。

## 3. 分阶段实施拆分

按**「先立母版，再啃高频 P0，最后收敛 P1/P2」**分五个可独立合入、独立回归的阶段执行。

### 阶段 1 · 像素九宫格 UI 母版与基础控件（P0 底座）

目标：在 [ui_theme.gd](../../godot/scripts/client/ui/art/ui_theme.gd) 落地可复用的像素 UI 图集，一次性消除全游戏 60% 的「纯色平涂塑料感」。

- [x] **设计并导入像素 UI 图集**（`godot/assets/ui/ui_kit.png`，`256×208`，严格二值透明与 `2px` 整数对齐）：
  - **三套容器九宫格**：暖木铜钉框（外框）、羊皮纸卷面 / 皮革内衬（阅读与记录底板）、暗石铸铁框与首领鎏金暗红框（敌情、战斗与警示）。
  - **三套按钮三态贴图**（normal / hover / pressed / disabled，带顶沿高光、底沿厚度与按压 2px 文本下沉）：朱红鎏金主按钮、暖木常规按钮、暗石/皮质次要按钮，以及紧凑的像素 `×` 铆钉关闭按钮。
  - **基础控件像素件**：带端盖与槽内暗影的像素血条/进度条、像素分隔纹（替代 1px `HSeparator`）、像素复选框/拨片开关（替代 Web 滑动 Toggle）、像素角标底座（替代 `flat_box` 灰方片）。
- [x] **扩展 [ui_theme.gd](../../godot/scripts/client/ui/art/ui_theme.gd)**：提供按材质语义命名的工厂方法（`wood_panel`、`parchment_panel`、`stone_panel`、`boss_panel`、`inset_panel`、`nameplate_box`、`socket_box`、`wax_seal_box`、`tooltip_panel`、`hp_track_style`、`hp_fill_style`、`draw_pixel_divider`、`draw_scroll_rods`、`make_divider`、`style_end_turn_button`、`style_pedestal_button`、`style_close_button`、`style_wood_button`），并将默认 `Button` / `PanelContainer` / `ProgressBar` / `TooltipPanel` 切到新图集，保留旧方法签名兼容渐进迁移。
- [x] **补齐像素规格与导入校验**：在 [pixel_specs.py](../../scripts/art/pixel_specs.py) 登记 `ui/ui_kit` 规格，并在 [test_art_integrity.gd](../../godot/tests/ui/test_art_integrity.gd) 新增图集与全量切片完整性测试。

### 阶段 2 · 高频主界面与战斗 HUD 英雄化（P0 核心）

目标：重做玩家每局注视与点击频率最高的地图底栏和战斗常驻控件。

- [x] **「结束回合」按钮与右下角战术托盘**（[main.tscn](../../godot/scenes/main.tscn#L403-L426)、[phase_overlay_router.gd](../../godot/scripts/client/ui/overlays/phase_overlay_router.gd)）：
  - 为 `EndTurn` 落地专属像素三态贴图与 16px 金色沙漏自绘图标（同时保留 `icon == null` 契约），在可结束回合时呈现鎏金封蜡立体质感。
  - 将右下角 `HandCount`（手牌计数）收编进统一的实体角标底座；手牌翻页按钮（[hand_rail.gd](../../godot/scripts/client/ui/common/hand_rail.gd)）改为木刻书签样式，保留三档分辨率页长 `8 / 14 / 26`。
  - 地图中央的「旅商补给」「首领入口」按钮升级为暖木实体按钮，右上角棋盘/战斗图标栏统一为暖木铜边图标键。
- [x] **冒险手记载体化**（[journal_panel.gd](../../godot/scripts/client/ui/board/journal_panel.gd)）：
  - 结束 `StyleBoxEmpty` 裸字浮在草地上的现状，改为展开的**像素羊皮纸卷轴**（附木质卷轴轴心与深棕/绯红墨色排版），提升草地背景上的阅读对比度。
- [x] **战斗 HUD 精装升级**（[battle_panel.tscn](../../godot/scenes/battle_panel.tscn)、[battle_panel.gd](../../godot/scripts/client/ui/battle/battle_panel.gd)、[battle_combatant.gd](../../godot/scripts/client/ui/battle/battle_combatant.gd)）：
  - **战斗血条**：升级为带像素端盖、凹槽背景与高光的实体血槽；巨型首领（霜牙巨兽、峰顶巨龙）使用加宽雕花血条，并在槽上绘制阶段阈值卡扣（巨龙 40 / 70，霜牙 30）。
  - **右下角提交/掷骰按钮**：升级为实体**符文底座**按钮，选牌数角标改为红色蜡封徽章。
  - **撤退确认条与战斗记录弹窗**：撤退条改为暖木横幅；战斗记录 `%Journal` 改用羊皮纸卷轴与深墨配色，去掉生硬暗紫框。

### 阶段 3 · 旅者档案与怪物 / 首领情报重构（P0 重点）

目标：彻底改造 [inspect_overlay.tscn](../../godot/scenes/inspect_overlay.tscn)、[inspect_overlay.gd](../../godot/scripts/client/ui/inspect/inspect_overlay.gd)、[inspect_inventory.gd](../../godot/scripts/client/ui/inspect/inspect_inventory.gd) 与 [inspect_enemy_stats.gd](../../godot/scripts/client/ui/inspect/inspect_enemy_stats.gd)，将单一暗紫后台页拆分为两套有叙事质感的实体界面。

- [x] **顶栏去 Modal 化**：去掉拉长细灰线挂方块与文字「关闭」按钮，改为纹章页眉 + 像素菱形分隔纹 + 26×26 像素 `×` 铆钉关闭键，交易按钮采用朱红鎏金主按钮。
- [x] **旅者档案 → 「旅者行囊手账」**：
  - 暖木铜钉书册以书脊与三枚铜扣分隔左右两页。左页放立绘、地点铭牌、血槽、两列无内框属性与赐福，右页保留装备架、卷轴卡袋和羊皮纸详情栏。
  - [属性与骰面](../../godot/scripts/client/ui/inspect/inspect_attribute.gd)使用像素六边形，里面的数字表示面数，多颗骰子在左侧标出颗数和乘号。移动用短靴标识。攻防来源提示和读屏信息保留完整骰式。
  - **装备槽实体化**：5 个固定槽位改为皮质/木刻凹槽（`socket_box`），穿戴后呈现品质底纹、右上品质徽标与金锤标记。
- [x] **怪物档案 / 首领情报 → 「冒险者图鉴 / 讨伐卷轴」**：
  - 使用暗石铸铁外框（首领叠加鎏金暗红压边），地点名置于立绘底部铭牌，保留普通怪紧凑尺寸（`580×256`）与立绘 2× 比例。
  - [敌情读数](../../godot/scripts/client/ui/inspect/inspect_enemy_stats.gd)在血槽下将攻击、防御各排一行。属性值、骰池与总值修正分列对齐，修正为零时留空。保留首领血槽的阶段刻度。
  - 重构技能、词条与阶段能力展示：取消 `HSeparator` 表格行，首领阶段升级为独立阶段印记卡（左侧阈值石牌 + 右侧生效/失效状态徽标），同时保留词条卡稀有度边框与图标测试契约。

### 阶段 4 · 系统与经营弹层统一材质与去表单化（P0/P1）

目标：消灭剩余弹窗的深紫塑料盒、原生表单控件与超宽长条按钮。

- [x] **交易台重构**（[trade_overlay.gd](../../godot/scripts/client/ui/trade/trade_overlay.gd)、[trade_side.gd](../../godot/scripts/client/ui/trade/trade_side.gd)、[item_choices.gd](../../godot/scripts/client/ui/common/item_choices.gd)）：
  - 改用暖木桌双凹槽托盘布局，中间由铜木交换徽章替代折线箭头，底部预览区改为羊皮纸说明条。
  - 保留 `SpinBox` 的数字输入和金额上下限，清除原生箭头、按钮热区与间距，使用 `-10 / +10 / +50 / 全部` 快捷键。提交中同时锁定输入框和快捷键。
  - 物品条目改用暖木底纹槽卡与带墨边金勾标记。
- [x] **系统菜单、设置与集结等待室**（[local_game_menu.gd](../../godot/scripts/client/ui/lobby/local_game_menu.gd)、[settings_panel.gd](../../godot/scripts/client/ui/lobby/settings_panel.gd)、[waiting_room_panel.gd](../../godot/scripts/client/ui/lobby/waiting_room_panel.gd)、[lobby_drawer.tscn](../../godot/scenes/lobby_drawer.tscn)、[lobby_screen.gd](../../godot/scripts/client/ui/lobby/lobby_screen.gd)）：
  - 暂停菜单、联机菜单和设置面板统一采用酒馆暖木九宫格与像素菱形分隔纹；暂停菜单按钮收窄至 `228px` 居中定宽。
  - 设置面板与大厅木牌底部彻底移除现代 Web 滑动开关 Toggle，改用 `ui_kit.png` 像素复选框；音量滑条换用 `slider_track / slider_fill / slider_grip`。
  - 等待室 4 个席位升级为暖木席位牌，去除 `● 在线 / ● 掉线` 圆点改为像素状态徽标，邀请码升级为羊皮纸卷面。
- [x] **装备回收、出售卷轴与代价选择**（[equipment_sale.gd](../../godot/scripts/client/ui/overlays/equipment_sale.gd)、[hand_overlay.gd](../../godot/scripts/client/ui/overlays/hand_overlay.gd)、[loss_picker.gd](../../godot/scripts/client/ui/overlays/loss_picker.gd)）：
  - 统一暖木外框 + 凹槽槽位 + 羊皮纸说明栏，收窄底部确认与返回按钮宽度。
- [x] **终局结算榜单**（[final_standings.gd](../../godot/scripts/client/ui/overlays/final_standings.gd)、[outcome_overlay.gd](../../godot/scripts/client/ui/overlays/outcome_overlay.gd)）：
  - 冠军行增加金冠图标与暖木金框层次；底部「再来一局 / 返回大厅」改为 `204px` 定宽居中主按钮。

### 阶段 5 · 场景弹窗收口、赌场像素化与细节打磨（P1/P2）

- [x] **商栈、旅商与铁匠铺右侧面板**（[shop_counter.gd](../../godot/scripts/client/ui/shop/shop_counter.gd)、[shop_card.gd](../../godot/scripts/client/ui/shop/shop_card.gd)、[forge_overlay.gd](../../godot/scripts/client/ui/shop/forge_overlay.gd)、[shop_casino_overlay.gd](../../godot/scripts/client/ui/shop/shop_casino_overlay.gd)）：
  - 右侧底板切换为暖木铜钉外框与凹槽内衬，与左侧手绘店主插画色温统一；商品卡光晕改用阶梯像素光晕（消除平滑矢量圆），旅商血条升级为 16px 雕花血槽，铁匠铺空槽改用凹槽底座。
- [x] **地图事件弹窗**（[map_event_overlay.gd](../../godot/scripts/client/ui/map_event/map_event_overlay.gd)、[map_event_art.gd](../../godot/scripts/client/ui/map_event/map_event_art.gd)）：
  - 外框切换为暖木铜钉，顶部 1px 细横线替换为像素菱形分隔纹，选项按压态统一为暖木立体按钮。
- [x] **赌场转盘像素化**（[casino_wheel.gd](../../godot/scripts/client/ui/shop/casino_wheel.gd)）：
  - 轮盘改用低分辨率 `168×168` 像素图像 2× 最近邻整数放大绘制，彻底消除平滑矢量圆与多边形；右侧赔率表升级为暖木铜框酒馆赔率板。
- [x] **战利品与地图细节**（[pve_reward_view.gd](../../godot/scripts/client/ui/overlays/pve_reward_view.gd)、[victory_reward_row.gd](../../godot/scripts/client/ui/overlays/victory_reward_row.gd)、[roster_cards.gd](../../godot/scripts/client/ui/board/roster_cards.gd)）：
  - 战利品总览卡片换用暖木底纹，品质标签升级为深底描边徽章；地图头像血环改用纯像素阶梯圆环（关闭抗锯齿平滑圆弧），快捷信息卡 `TravelerInfo` 换用暖木框。
- [ ] **（可选，单独评估）测试版启动器**（[Window.xaml](../../launcher/src/Window.xaml)）：按口径不纳入本单，留待正式发行（[WO17](wo17-desktop-release.md)）前另行评估。

## 4. 已确认口径与执行记录

- [x] **整体色温基调（已确认：方案 A）**：采用[大厅木牌](reference/wo14/lobby.png)一脉相承的**暖木铜钉 + 羊皮纸手账**酒馆冒险风，仅在怪物/首领图鉴与峰顶战场保留**暗石铸铁 + 鎏金/暗红**反差，参见[六张视觉概念稿](reference/wo39/concept-01-ui-kit.png)。
- [x] **UI 图集生产方式**：已逐像素绘制并导出 `godot/assets/ui/ui_kit.png`（`256×208`），全部二值透明、零孤立噪点、严格 `2px` 像素网格对齐。
- [x] **实施顺序**：已按阶段 1 → 2 → 3 → 4 → 5 全部落盘并逐阶段回归。
- [x] **启动器范围**：[Window.xaml](../../launcher/src/Window.xaml) 留待正式发行（[WO17](wo17-desktop-release.md)）前另行评估。

## 5. 验收清单与测试入口

每个阶段合入前均须完成以下检查，并在 `docs/work-orders/reference/wo39/` 留存前后对照截图：

| 验收维度 | 通过条件 |
|---|---|
| **三档画布适配** | 在 `960×540`、`1280×720`、`1920×1080` 下无裁切、无重叠、无非整数像素模糊；按钮与长昵称/长技能说明可读。 |
| **像素素材规范** | 新增 PNG 全部登记于 [pixel_specs.py](../../scripts/art/pixel_specs.py)，`python scripts/art/pixelize_asset.py check` 与 `python -m unittest discover -s scripts/art` 通过；无抗锯齿平滑圆弧或混杂高分辨率矢量控件。 |
| **交互与无障碍** | 鼠标点击、键盘 Tab/Enter/Esc 导航、鼠标操作隐藏焦点框、长文案悬停提示与读屏字段全部保留，不破坏已有热区与快捷键优先级。 |
| **联机与隐私边界** | 旁观视角、暗牌、交易草稿与还价、暂隐恢复、换席与断线回座行为不变；不触发规则随机序列变化。 |
| **自动化回归** | 按 [Godot 测试说明](../../godot/README.md#按改动选择测试)运行对应 `--ui` 专项及完整回归，架构扫描与导出隔离零违规。 |

常用复测命令（在仓库根目录执行）：

```powershell
python scripts/art/pixelize_asset.py check
python -m unittest discover -s scripts/art
godot --headless --path godot --import
godot --headless --path godot --script res://tests/run_tests.gd -- --ui=map
godot --headless --path godot --script res://tests/run_tests.gd -- --ui=battle
godot --headless --path godot --script res://tests/run_tests.gd -- --ui=shop
godot --headless --path godot --script res://tests/run_tests.gd -- --ui=session
godot --headless --path godot --script res://tests/run_tests.gd
```

桌面实机视觉与关键场景复核（可加 `--captures=<目录>` 采样对比）：
- 种子 `312`：精英怪物档案、战后总览、三选一与行囊。
- 种子 `108`：史莱姆首战、血条、战斗记录、提交按钮。
- 种子 `10` / `24` / `117597`：商栈、旅商、金钱雨与湖中女神。
- `godot --path godot --resolution 960x540 --script res://tests/integration/run_presentation_smoke.gd -- --giant-battles`（首领战与峰顶血条/龙爪）及 `-- --pve-rewards --muted`、`-- --forge --muted`。

## 6. 实机验收记录（2026-12-25）

| 检查项 | 结果 |
|---|---|
| `python scripts/art/pixelize_asset.py check` | `160/160 passed, 0 missing`（含新登记的 `godot/assets/ui/ui_kit.png` `256×208`） |
| `python -m unittest discover -s scripts/art` | `Ran 12 tests OK` |
| `godot --headless --path godot --script res://tests/run_tests.gd` | `Architecture: 172 files, 0 violations`；`18,321 checks, 0 failed, 0 runtime errors, 0 orphan nodes` |
| 桌面实机渲染冒烟（`--shops`、`--forge`、`--pve-rewards`、`--giant-battles`、`--map-events`、`--hands`、`--window-fit`） | 全部 `PASS`（含 `960×540` / `1280×720` / `1920×1080` 与 F11 全屏整数缩放），`0 runtime errors, 0 orphan nodes` |
| 部署清单与元数据隔离校验（`scripts/build/project-files.ps1`） | `Server (118)`、`Client (718)`、`Isolation (726)`、`Multiplayer (899)` 四档 Profile 全部通过，无孤立 `.import`/`.uid` |
| 规则与协议边界 | 未修改 `godot/scripts/shared/`、`godot/scripts/server/`、`godot/data/` |

## 7. 复核与修复（2026-12-25）

- **交易金币**　[交易栏](../../godot/scripts/client/ui/trade/trade_side.gd)的原生步进区原先只隐藏了箭头，右键仍能把草稿金额改为全部或零。现在输入框覆盖整个数字区域。[模拟房间测试](../../godot/tests/ui/test_room_views.gd)覆盖两栏边缘的左右键、四个快捷按钮、持有上限和发送锁定。
- **首领阶段**　[战斗与图鉴共用的判定](../../godot/scripts/client/ui/battle/giant_arena.gd)按实际生命上限计算霜牙半血刻度。霜锋之牙在 30/60 时失效，巨龙仍严格低于 70、40 才触发相应阶段。
- **残血显示**　[血槽绘制](../../godot/scripts/client/ui/art/ui_theme.gd)先扣掉端盖再计算填充、刻度和血量变化残影。960×540 下巨龙剩余 3、2、1、0 点生命时，填充宽度依次为 6、4、2、0 像素。[首领战桌面测试](../../godot/tests/ui/test_giant_battles.gd)直接采样渲染帧，检查刻度颜色与残血宽度。

修复后使用 Godot 4.7.2 复测。完整无界面回归 18,349 项，架构扫描 172 个文件、0 违规。桌面渲染复测 `--giant-battles` 388 项、`--shops` 794 项。以上均零失败、零运行时错误、零孤立节点。第 6 节保留首轮验收记录。

### 档案属性区复测

| 界面 | 调整前 | 调整后 |
|---|---|---|
| 旅者档案 | [四个内框](reference/wo39/before-attributes-traveler-dossier.png) | [两列属性与移动骰](reference/wo39/after-traveler-dossier.png) |
| 首领情报 | [攻防双框](reference/wo39/before-attributes-boss-bestiary.png) | [两行攻防与总值修正](reference/wo39/after-boss-bestiary.png) |
| 怪物档案 | [攻防双框](reference/wo39/before-attributes-monster-bestiary.png) | [紧凑攻防与词条](reference/wo39/after-monster-bestiary.png) |

同一组数据下，旅者与巨龙的属性区在 960×540、1280×720、1920×1080 三档逻辑画布上分别逐像素一致。另用 4D20 和五位数金币检查排版。完整回归 18,354 项，架构扫描 173 个文件、0 违规。桌面首领战 388 项、战后奖励 365 项通过，均无运行时错误或孤立节点。部署清单复核通过，服务端 118 个文件，客户端 720 个，隔离测试 728 个，多人测试 901 个。

### 待打磨的视觉细节

以下为后续建议，尚未实施。以 `c3ea7e3` 的实机画面为对照。旅者与敌情档案的属性区已验收，后续调整聚焦其余区域。各项按[第 5 节](#5-验收清单与测试入口)复测，保留同场景前后截图。

#### 优先改善战斗记录、赌场和结算

- [ ] **[战斗记录](reference/wo39/after-battle-journal.png)按轮次分组**　用轮次标题和留白区分各轮，攻击、防御和生命变化使用小图标辅助定位。保留掷骰明细、实扣数值、原有事件顺序与读屏文本。多轮长记录能翻页，最新一轮清晰可见，未揭晓的选择仍保密。[记录内容](../../godot/scripts/client/ui/battle/battle_journal.gd) · [战斗面板](../../godot/scripts/client/ui/battle/battle_panel.gd)
- [ ] **[赌场赔率](reference/wo39/after-casino-wheel.png)改为木牌清单**　去掉每行概率进度条和左侧色条，用与转盘一致的奖品图标、名称和右对齐的百分比展示。停转后突出命中项，核对指针、奖项和结算结果一致，保留概率读屏说明。[转盘与赔率绘制](../../godot/scripts/client/ui/shop/casino_wheel.gd)
- [ ] **[终局榜单](reference/wo39/after-final-standings.png)突出冠军**　收紧胜者标题与榜单之间的空白，用现有金冠、字号和行距区分冠军与其他名次。分别检查双人和四人结算，长昵称、登顶回合、装备及底部操作都能看清，名次顺序不变。[榜单](../../godot/scripts/client/ui/overlays/final_standings.gd) · [结算布局](../../godot/scripts/client/ui/overlays/outcome_overlay.gd)

#### 其余界面细节

- [ ] **[首领战血槽](reference/wo39/after-summit-battle.png)标注阈值**　在战斗画面现有卡扣旁显示数字，复用图鉴的阈值来源。核对霜牙 30 血和巨龙 40、70 血前后的显示，确保不挡首领名、状态提示和伤害数字。[战斗血槽](../../godot/scripts/client/ui/battle/battle_combatant.gd)
- [ ] **[首领阶段能力](reference/wo39/after-boss-bestiary.png)减少嵌套边框**　重点调整右侧阶段列表，把触发条件、技能名和效果放在一起，用文字和小印记区分未触发、生效中、已失效。保留实时伤害预警与长说明滚动，避免只靠颜色区分状态。[档案面板](../../godot/scripts/client/ui/inspect/inspect_overlay.gd)
- [ ] **[交易台](reference/wo39/after-trade.png)缓解双栏拥挤**　把双方持有、报价和成交后变化分组对齐，给金币输入与快捷按钮留出间距。用满手牌、五位数金币和还价场景检查两栏，滚动时金额与提交按钮固定，输入框边缘无误触，发送中仍锁定编辑。[交易栏](../../godot/scripts/client/ui/trade/trade_side.gd)
- [ ] **[旅者手账](reference/wo39/after-traveler-dossier.png)补齐详情图标**　参照[概念稿](reference/wo39/concept-03-traveler-dossier.png)，在羊皮纸详情标题旁显示所选装备或卷轴的小图标。切换或取消选择时同步更新，长说明和使用按钮不被挤出可视区。[物品详情](../../godot/scripts/client/ui/inspect/inspect_overlay.gd)
- [ ] **[结束回合](reference/wo39/after-map-hud.png)增加轻微金边提示**　只在按钮可见且可操作时改变边缘亮度。进入选点、弹层遮挡或回合交接时停止，文字、按钮位置和点击区域保持固定。[地图操作栏](../../godot/scripts/client/ui/overlays/phase_overlay_router.gd)
- [ ] **[集结等待室](reference/wo39/after-waiting-room.png)补齐连接状态图标**　在线用灯火、掉线用断链，保留状态文字和读屏说明。核对房主掉线、普通成员重连和空席显示，恢复连接时席位与昵称不跳动。[等待室](../../godot/scripts/client/ui/lobby/waiting_room_panel.gd)

## 8. 长期方向（仅规划，暂不实施）

**让玩家直接与场景中的人和物互动，减少表单感。** 设计一页界面时，先想玩家身处哪里、眼前摆着什么、想对哪件物品做什么。能通过物品的位置、外形和状态传达的信息，尽量少用重复的卡框、标签和按钮。价格、操作后果和关键提示仍要清楚易读。

### 山脚商栈效果图与分层方案

**2026-12-25 · 已确认视觉方向，暂不开发。** 首版优先复用现有商品贴图，按类别制作通用底座。等试摆后再决定哪些单品需要精绘陈列图。本节不计入 WO39 当前验收。

![山脚林间杂货铺效果图，店主站在柜台后，六件商品使用游戏原贴图并配有独立价签](reference/wo39/foothill-shop-original-sprites.png)

[查看原图](reference/wo39/foothill-shop-original-sprites.png) · [对照当前商栈](reference/wo39/after-shop.png)

这张 1672×941 效果图来自独立 Godot 预览。店景、店主、柜台、六个空底座、右上角余额和两侧入口画在同一张底图上。Godot 在上面分层绘制投影、六件商品、光效和价签。图中余额、价格和摆放只作构图示例，尚未接入随机货架和购买交互。

#### 正式实现的分层

| 从后到前 | 素材与实现 |
|---|---|
| 店内背景 | 山景、窗框、灯笼和货架共用一张背景。降低背景杂物的对比度，让商品轮廓清晰。 |
| 店主 | 店主独立于背景，站在柜台后。手掌搭在台沿的部分可单独放到前景，方便以后替换店主或增加动作。 |
| 柜台 | 一张干净的木台面，前后错落布置六个固定陈列位置。每处定义商品落点、可用范围、价签位置和点击区域。 |
| 陈列底座 | 按商品类别选取可重复使用的底座。防具用木架，武器用绒布，鞋履用木台，饰品用软垫，成长徽章用铜盘，卷轴用展开的羊皮纸。同一位置可以换底座。 |
| 商品与光影 | 先画接触阴影，再按落点对齐原贴图，最后叠加少量高光和聚焦提示。采用最近邻整数倍缩放，按物品轮廓微调偏移，避免悬空或遮住相邻价签。 |
| 信息与交互 | 价签、金币余额、背包和离开入口独立绘制。商品与价签共用同一报价和焦点。保留出售卷轴、回收装备及暂时隐藏入口。 |

#### 示例商品与原贴图

装备与成长徽章通过 [ShopArt.icon](../../godot/scripts/client/ui/art/shop_art.gd) 读取[商品图集](../../godot/assets/shop/items.png)中的 32×32 切片。八面骰印通过 [PixelSprites.scroll_art](../../godot/scripts/client/ui/art/pixel_sprites.gd) 读取[卷轴图集](../../godot/assets/scrolls/dice.png)中的 64×64 切片，预览只在纸面中央露出骰印图案。放大后，部分装备的像素颗粒比店景更粗，后续按实际游戏尺寸判断是否需要补图。

| 示例位置 | 后排 | 前排 |
|---|---|---|
| 左 | 暮钟板甲 `duskBellPlate` · 210 | 符匠刻刀 `sigilCarversKnife` · 110 |
| 中 | 八面骰印 `octahedralDieSeal` · 40 | 黑日碎片 `blackSunShard` · 260 |
| 右 | 逐日靴 `sunchaserBoots` · 490 | 基础防御 +1 `defense` · 250 |

#### 随机货架与选购

沿用[现有报价绑定](../../godot/scripts/client/ui/shop/shop_casino_overlay.gd)的 `offer.id`，同次到店内保持报价与位置的对应关系。货位不绑定品类，即使同类商品重复出现，也能分别展示、聚焦和购买。售价取自 `offer.price`，点击仍派发 `buyShopOffer`。复用[商品状态](../../godot/scripts/client/ui/shop/shop_card.gd)与[柜台预览](../../godot/scripts/client/ui/shop/shop_counter.gd)，不改抽货、定价和结算规则。

- **看货**　常驻显示商品、价格和持有金币。鼠标指向或用 Tab 聚焦时，突出对应商品，在柜台边展开一张共用的说明纸，显示效果、同类装备对比和购买后余额。换一件商品时只更新这张纸。
- **购买**　保留单击或 Enter 购买。缺钱时在价签旁说明差额，手牌已满时提示如何腾出位置。售出后原位留下空托盘或售罄牌，其他商品不挪位，方便继续选购。
- **其他操作**　可尝试用旅者的行囊、店主的收购盘和店门承载背包、出售与离开入口，保留简短文字、明确热区和键盘焦点。批量出售、回收损失等需要核对的信息仍集中展示。

#### 后续试做清单

- [ ] 先在 960×540 逻辑画布试摆山脚商栈，检查六件商品、价签和余额能否同时看清。再核对 1280×720 和 1920×1080 下的布局。
- [ ] 试摆混合商品和重复品类，检查浏览、键盘聚焦、余额不足、满手及售罄状态。买走一件后，其他商品与价签保持原位。
- [ ] 核对[现有商栈操作与联机可见性](../../godot/README.md#沿途商栈铁匠铺和旅商补给)。全桌都能查看未售卷轴的牌名、插图、稀有度、价格和效果。旁观席可查看悬停说明和读屏信息，不能买卖或代为离店。

山脚商栈验证后，再考虑旅商的摊布、铁匠铺的砧台和交易双方的托盘，其他页面暂不联动改造。
