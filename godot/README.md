# 骰境登峰 Godot 客户端

用 Godot 4.7 打开 `project.godot` 并运行主场景。在开局木牌上点「修改」可调整旅者名和队伍人数。「创建远征队」使用当前设置建房，「凭邀请码加入」可输入五位房间码。联机和「单人双席调试」通过 WebSocket 连接 TypeScript 房间服。「本机双人」会直接开始离线史莱姆首战。两种玩法共用棋盘、操作面板和演出。

## 当前能玩到哪里

- 本机双席入口固定使用种子 108。二席先掷移动骰，在史莱姆战中三次点「直接投骰」，再点「收下奖励」和「结束当前回合」。窗口切到一席后，对方的卷轴显示为暗牌。此次离线验收覆盖至第 2 回合。[WO10 验收和复测命令](../docs/work-orders/wo10-godot-rules-engine.md)
- 房主可以创建 2–4 人房间，玩家凭房间码加入。等待页显示在线状态，断线后客户端会用原玩家身份尝试回到座位。
- Godot 已覆盖对局的 25 种阶段。玩家可在三阶段棋盘移动，配置地图卷轴的距离或目标格，处理相遇、交易、地图事件、宝箱、赐福、商店和赌场。
- 战斗支持 PvE/PvP 选牌或直接投骰，显示先攻、攻守骰、伤害和生命值，并能处理战利品、战败代价、首领挑战和终局重开。点击玩家头像或守关门可查看对应详情。
- 底栏按服务器事件的顺序播放旁白。棋子、生命、金币和新获得的手牌在相应事件播到时更新。重复广播会按事件 ID 去重，玩家可以跳过演出。

移动骰落定后，棋子逐格行进。传送和撤回只展示起点与终点。落点提示结束后进入遭遇或事件。战斗双方各自展示全部骰面和合计，基础值与修正可在战斗记录中回看。命中时同步显示角色动作、伤害和血量。「防住」与胜利都有文字反馈。[WO8 验收记录](../docs/work-orders/wo8-slime-combat.md) · [WO9 路线与验收](../docs/godot-migration.md)

## 画面与素材

画面按**完美像素**方式绘制：先画到 960×540 的画布上，再按整数倍放大。默认窗口 1920×1080 是 2 倍，**F11** 切换全屏；放不下默认窗口的屏幕以 960×540（1 倍）启动。窗口不是整数倍时画布会扩大以填满窗口（见 `main.gd` 的 `_fill_window`），例如 2560×1440 是 2 倍、画布 1280×720。引擎默认会留黑边，所以这一步由脚本完成。

写界面时注意：

- 尺寸按画布像素填写，布局要在 960×540 里放得下，画布变大时能拉伸。
- 字号取 12 的整数倍。字体导入时关闭了抗锯齿、微调和子像素定位。
- 不对控件做缩放或旋转，动效用整像素位移或逐帧图片。

通用颜色、字体和像素边框见 [`scripts/ui/ui_theme.gd`](scripts/ui/ui_theme.gd)。开局木牌的九宫格边框和箭头使用 `assets/lobby/drawer-trim.png`。邀请码输入框使用从同一款缝合像素字体提取的字母和数字，按固定格宽显示。

- 字体：[缝合像素字体](https://github.com/TakWolf/fusion-pixel-font) 12px 比例版简体中文，发布版本 2026.11.10，SIL OFL 1.1。许可与上游字体许可见 [`assets/fonts/`](assets/fonts/)。发行包需要一并附上这些许可文件。
- `assets/sprites/` 是从[设计稿源文件](../docs/design/pixel-ui/README.md)导出的占位像素图，1 像素对应 1 个美术像素。界面通过 [`scripts/ui/pixel_sprites.gd`](scripts/ui/pixel_sprites.gd) 取图，按原生尺寸推出整数放大倍数，换更高精度的同名图片时不用改布局。旅者棋子靠替换 `hero.png` 的两种斗篷颜色套用玩家识别色，换这张图时要同步更新脚本里的色值。

战斗使用 `assets/battle/` 下的独立资产。四席旅者采用 80×80 透明立绘，脚底位于从 0 起算的第 77 行。旅者原图朝右，PvP 右侧旅者使用水平翻转的副本，史莱姆原图朝左。山脚、山腰、峰顶各有一张 480×270 背景。背景与战斗立绘的每个美术像素占 2×2 画布像素，大画布向两侧延展山景。[阶段一实机截图](../docs/work-orders/reference/wo12/stage1-seed108.png)

内容目录中的 21 种敌人均在 `assets/battle/enemies/` 下有同名 PNG。史莱姆为 64×56，看守者飞龙为 112×88，峰顶巨龙为 120×104。守关门旁显示首领缩略图，情报弹窗使用 1× 原图。地面单位与旅者共用脚底基线，岩穴蝠群、霜幕怨灵、雷羽鹰、看守者飞龙和撼雷鹏在原图底边留出 11px，阴影与攻守光圈绘在下方地面上。[单怪体型表](../scripts/enemy_art_specs.json) · [旅者与 21 种敌人的原生比例尺](../docs/work-orders/reference/wo12/stage3-all-enemies.png) · [普通怪实战](../docs/work-orders/reference/wo12/stage3-live.png) · [阶段三生成提示词与处理命令](../docs/work-orders/reference/wo12/stage3-prompts.json)

点击玩家头像可查看旅者档案。左栏以 1× 显示本席立绘、生命、金币、有效攻防、移动骰、所在格与赐福。右栏可选择装备或卷轴，底部固定显示效果与关键字规则。地图卷轴在这里配置距离或目标格，对手手牌只显示张数与牌背。点击战斗立绘或门旁的首领可打开对应详情。[阶段 2.6 实机合图](../docs/work-orders/reference/wo12/stage2.6-inspect.png)

开场时，双方姓名显示在各自立绘上方，先攻落定后停留 1 秒，再用 0.3 秒淡出。跳过演出或切席会立即收起姓名。脚下的心形、血条、生命数值和状态图标始终居中，标题下方的小字保留完整对阵信息。悬停或聚焦立绘可查看姓名与当前攻守身份，点击可查看详情。[峰顶巨龙开场、手牌与对决实机对照](../docs/work-orders/reference/wo12/stage2-names.png)

WO12 使用内置 ImageGen，以 `summit-camp.png` 和 `camp-travelers.png` 为风格参考生成原创图。原图保存在项目外。仓库根目录下的后处理脚本使用 Python 3.10+ 和 Pillow，将角色按脚底居中、最近邻采样并清理透明边。背景按 16:9 居中裁切，`--horizon` 指定原图中平台起始高度的比例。以下命令分别处理单张素材、检查游戏资产和生成验收合图。[生成提示词](../docs/work-orders/reference/wo12/stage1-prompts.json) · [后处理脚本](../scripts/pixelize_asset.py)

敌人由 `--enemy` 指定单怪规格，可加 `--preserve-accents` 保留眼睛、毒滴和雷羽等小面积亮色。看守者飞龙按完整轮廓居中，地面怪按脚部居中。[阶段二原始参数](../docs/work-orders/reference/wo12/stage2-prompts.json) · [飞龙对照](../docs/work-orders/reference/wo12/stage2-wyvern-fit.png)

[高频图标](assets/icons/)由两张透明图集拆分。7 种词条、霜冻与崩解使用 16×16 原图，装备与卷轴各 4 类使用 24×24 原图。背包、商栈和取舍操作使用装备小图，领奖时使用相同类别的 48×48 细节图。[原生与两倍对照](../docs/work-orders/reference/wo12/stage4-icons.png) · [种子 108 实战](../docs/work-orders/reference/wo12/stage4-live.png) · [原稿提示词及切图命令](../docs/work-orders/reference/wo12/stage4-prompts.json)

```powershell
python scripts/pixelize_asset.py sprite raw-traveler.png traveler.png --size 80 --baseline 77 --height 68 --outline --accent "#55bde8"
python scripts/pixelize_asset.py background raw-landscape.png landscape.png --horizon 0.63
python scripts/pixelize_asset.py sprite raw-wolf.png wolf.png --enemy wolf --outline --preserve-accents
python scripts/pixelize_asset.py icons raw-status.png godot/assets/icons --group status
python scripts/pixelize_asset.py icons raw-categories.png godot/assets/icons --group categories
python scripts/pixelize_asset.py check godot/assets/battle godot/assets/icons
python scripts/pixelize_asset.py sheet battle-sheet.png godot/assets/battle/travelers godot/assets/battle/enemies godot/assets/battle/backgrounds
```

战斗音效 `block.wav`、`cast_scroll.wav` 和 `defeat.wav` 是本项目用正弦波及三次谐波合成的原创占位音效，可随项目商用。

## 主界面

[四人局掷骰、开箱、返回领奖与换手动图](../docs/work-orders/reference/wo13/reward-turn.png) · [WO13 地图界面与验收记录](../docs/work-orders/wo13-map-ui-polish.md)

[山脚荒径](../docs/work-orders/reference/wo13/map-foothill.png)、[云雾山腰](../docs/work-orders/reference/wo13/map-mountainside.png)和[雷鸣峰顶](../docs/work-orders/reference/wo13/map-summit.png)分别以木寨、冰巢和龙坛为关隘。32 个路点按顺时针方向围成一圈，棋子站在路点内侧，同格时最多排成两列。悬停路点可查看编号、地名、效果和驻留玩家。开箱演出结束后，本席能查看自己在该宝箱的领奖记录。

- 玩家分坐四角，首次入座的本地玩家在左下角。双人局坐对角，本机交接时座位保持不动。行动者头像放大，头像下沿和棋子脚下亮起金色光圈。
- 血环下方显示当前和最大生命值，治疗时短暂亮绿。名字旁的菱形表示绕场进度，下方依次是基础攻击、基础防御和金币。属性变化时对应数字高亮，临时状态可悬停查看。掉线时头像变灰。点头像查看旅者档案和背包。
- 轮到自己且可以移动时，点棋盘中央带闪烁金边的骰子。掷骰时只隐藏中央的其他信息，顶部信息、四角头像、手牌和门旁的首领名称始终可见。双骰分别显示点数。棋子起步后中央显示移动路线。步行和后退只点亮已走的路，传送、撤回和穿越地道只标出起终点。按 Esc 可跳过地图演出。
- 等待其他玩家或准备结束回合时，中央显示自己所在格的编号与名称、沿路距守关门的格数和本区挑战进度。抵达后隐藏距离。查看其他地区时显示「地区预览」，轮到自己时自动回到所在地区。
- 点守关门或门旁的小首领可查看完整立绘、属性、技能和挑战规则。即使已经到门口，点门也只查看情报。购买钥匙或发起挑战仍需点「首领入口」。
- 点顶部箭头切换地区，点地区名查看各区玩家并直接跳转。点「手记」查看记录。收到需要处理的选项时，手记自动收起。
- 用 Tab 依次聚焦门旁首领、旅者、顶部工具、移动骰和手牌等可见控件，按 Enter 操作。按 Esc 可关闭详情、手记或地区列表。回合栏昵称过长时保留「你」标记，悬停可看全名。
- 手牌位于底部中央，行动结束后右侧出现「结束回合」。卷轴说明、手记、地区列表和相遇选项按需占用中央，收起后恢复当前回合对应的内容。
- 地图、战斗和背包共用 72×92 的卷轴卡面。[52 种卷轴](../docs/work-orders/reference/wo13/scroll-gallery.png)各有一张 64×64 插图。常态的 12×12 角标用剑、盾、骰子、卷轴和爱心区分攻击、防守、攻防通用、地图专用与治疗。悬停、键盘聚焦、战斗公开出牌与[领奖](../docs/work-orders/reference/wo12/stage4-categories.png)时，24×24 卷轴图标用火焰、盾牌、星和爱心表示攻击、防守、通用与治疗。底色和边框表示稀有度，选中时右上角显示金色勾。
- 商店、事件和交易在明牌选项中显示缩略图。商店退出和交易按钮固定在滚动区外。
- 手牌密集时，牌名在露出的左侧换行，悬停或聚焦可查看完整卡面。超过 10 张后每页显示 8 张，同一席刷新时保持页码，换席从第一页开始。在地图上点卡牌可直接使用或打开参数设置。
- 冒险手记读取房间服按座位裁剪过的 `history`。演出播放期间保持原样，换房间或换座位时清空。
- 掷骰前不标可能落点。位置和绕场进度跟随移动演出更新，查看旅者档案也遵循这一顺序。

### 领取物品

战斗胜利、[开箱](../docs/work-orders/reference/wo13/reward-chest.png)、[事件奖励](../docs/work-orders/reference/wo13/reward-campfire.png)、赐福和转盘结果共用半透明遮罩。卷轴直接显示两倍手牌，保留原插图、牌名、分类角标和稀有度。其他席位只见通用牌背和「一张卷轴」。装备、赐福和金币用独立图标展示。需要替换时，[现有物品和新物品并排对照](../docs/work-orders/reference/wo13/reward-blessing-choice.png)，操作按钮对应上方的物品。

奖励多时用滚轮或 Page Up / Page Down 翻看。Esc 可跳过演出，仍需点「收下奖励」确认。点「暂时隐藏」可回到棋盘检查背包，再从棋盘或档案恢复原来的结果。商栈购买、复制卷轴等直接入包的物品只在演出期间展示，结束后自动返回。营地旅商在新卡面下方保留继续购买和离开的操作。

### 战斗

战斗使用全屏山景。先攻骰落定时，先行动的一方前移 5px，脚下亮起金色光圈。换轮时双方小跳交接站位，悬停立绘或使用读屏可查看攻守身份。防御骰落定后，中央数字按角色站位从左到右排列，双箭头指向防守方。随后中央显示命中、防住或最后一击。飘字显示伤害，血条残影显示生命的实际变化。出牌方头顶会亮出公开的卷轴。右下角保留最近三行记录，点「战斗记录」可展开完整算式。

点战斗立绘可查看玩家资源、敌人技能或首领详情。悬停或聚焦状态图标可读词条说明，卡牌说明出现在手牌上方。右上角的 1× / 2× 按钮会记住战斗倍速，演出期间按住空格可临时加速，松开恢复。

战斗卷轴牌少时平铺，牌多时保持原尺寸交叠。超过 10 张后每页显示 8 张。点选一张或多张牌后，选中的卡面会抬高并亮起外框，再点一次可取消选择。按「打出并确认」出牌，空选时按「直接投骰」。PvE 胜利演出结束后回到地图，战利品在棋盘上弹出。点「暂时隐藏」可以查看地图和玩家资源，从底栏点「查看战斗奖励」可返回同一份奖励，点「收下奖励」继续对局。

## 启动与双人联调

**本机首战**直接从大厅开局，可以关闭 Node 房间服。要体验 25 个阶段的双席流程，请启动下方的房间服，在一个 Godot 窗口点「单人调试 · 一人操作两席」。窗口会切到当前需要操作的席位，包括相遇意向、交易双方、战斗攻守方和缴械弃牌者。顶部显示当前操作者，只展示该席的手牌。

在仓库根目录安装 Node 依赖并启动房间服。

```powershell
npm.cmd ci
npm.cmd run dev:server
```

用 Godot 4.7 打开本目录的 `project.godot` 并运行主场景，默认连接 `ws://127.0.0.1:8787`。如果 Godot 可执行文件已加入 PATH，可以从仓库根目录在两个终端分别运行以下两条命令。两个 profile 各自保存玩家身份，适合在同一台机器上测试建房、加入和重连。

```powershell
godot --path godot -- --profile=p1
godot --path godot -- --profile=p2
```

服务器地址按 `--server=<地址>`、环境变量 `DICEBOUND_SERVER_URL`、项目设置 `network/dicebound/server_url` 的顺序取值。`--profile=<名称>` 也可通过环境变量 `DICEBOUND_PROFILE` 设置。要与 Web 版联调，可另开终端运行 `npm.cmd run dev`，在浏览器选择「联机对战」并输入同一房间码。通过 HTTPS 页面运行 Web 导出时，服务器地址使用 `wss://`。

## 内容同步与测试

展示数据和本机规则参数分别写入 `content_catalog.json`、`rules_data.json`。两者都从 TypeScript 生成，Vitest 逐字节核对。内容定义变更后，从仓库根目录运行下列命令。[展示导出](../scripts/export-godot-catalog.ts) · [规则导出](../scripts/export-godot-rules.ts)

```powershell
npm.cmd run export:godot-catalog
node --import tsx scripts/export-godot-rules.ts
npm.cmd test
```

地图素材位于 [assets/map/](assets/map/)，七张卷轴图集位于 [assets/scrolls/](assets/scrolls/)。新增卷轴时，在 [PixelSprites](scripts/ui/pixel_sprites.gd) 的 `SCROLL_SHEETS` 中按图集顺序登记卡牌 ID。缺图时会回退到旧山景。[领奖图集](assets/rewards/items.png)每格 48×48，按 `REWARD_GLYPHS` 顺序读取，涵盖 4 类装备、9 种赐福、金币、空宝箱与转盘。[原稿提示词、处理命令和图集顺序](../docs/work-orders/reference/wo13/art-prompts.json)

Godot 的无界面测试覆盖主场景、32 格环路、卡图与暗牌、座位操作、事件去重、跳过演出和战斗显示逻辑。首次检出时先导入项目，再运行测试。以下命令均可独立于房间服运行，最后一条在桌面窗口回放本机首战。

```powershell
python scripts/pixelize_asset.py check godot/assets/map godot/assets/scrolls godot/assets/rewards
godot --headless --path godot --import
godot --headless --path godot --script res://tests/run_tests.gd
godot --path godot --script res://tests/run_presentation_smoke.gd -- --local-first-battle --muted
```

启动房间服后，还可分别运行双客户端和单人双席联机测试。单人双席测试会逐一领取 7 组奖励，核对领取前后的背包、生命和金币，并检查商栈发牌后自动返回。要保存领奖截图，可去掉 `--headless`，在命令末尾添加 `-- --captures=<已有目录>`。

```powershell
godot --headless --path godot --script res://tests/run_ws_smoke.gd
godot --headless --path godot --script res://tests/run_solo_debug_smoke.gd
```

连接房间服后可在桌面主场景回放种子 108 的史莱姆战和种子 175 的地道转移。脚本操作对局按钮并检查画面与混音，穿越地道后主动断线重连，再核对位置、生命、金币和可用操作。加 `--muted` 可用静音复跑。要保存实机画面，可在 `--` 后添加 `--captures=<已有目录>`。

```powershell
godot --path godot --script res://tests/run_presentation_smoke.gd
godot --path godot --script res://tests/run_presentation_smoke.gd -- --muted
```
