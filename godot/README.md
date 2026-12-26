# 骰境登峰 Godot 客户端

项目入口是 [project.godot](project.godot)。WO24 本机回归使用 Godot 4.7.2，既有公网发布记录使用 4.8。在编辑器中运行主场景。点「本机双人」即可离线同屏玩完整局，**本机固定 2 人**。开局木牌上的队伍人数只影响联机建房。点「修改」调整旅者名和队伍人数，再点「创建远征队」。加入已有房间时，点「凭邀请码加入」并输入五位房间码。

Windows 测试包解压后运行 `Dicebound.exe` 即可连接公网 Godot 房间服。源码默认连本机，详见[启动与双人联调](#启动与双人联调)和[打包、部署及回滚](../docs/guides/server-and-deploy.md)。

## 当前能玩到哪里

- 本机和联机开局时，每人有 50 金币和 5 张卷轴。每张独立抽取，N 级占 62.5%，R 级占 37.5%，可以重复。先攻顺序揭晓后，本席的五张牌从棋盘中央依次飞入手牌栏并翻面。发牌演出约 1.8 秒，可切换倍速或按 Esc 跳过。重新开局会再次播放，断线回座时直接恢复手牌。
- 从每人第二次行动开始，每次轮到自己都会按[所在阶段的概率](../docs/guides/game-rules.md#33-单个玩家的地图回合)随机抽一张卷轴。单张发牌约 0.82 秒，手牌较多时自动翻到新牌所在页。其他人会看见新卷轴在棋盘中央翻开，再飞向收牌人的头像。
- 常驻卷轴上限为 20 张，持有「战争财阀」时为 25 张。手牌数距上限还差 2 张起显示金色，满手时显示红色。带[「临」角标](../docs/work-orders/reference/wo25/combat.png)的战斗临时牌不占位置，不能交易或出售，战斗结束时移除。超限时打开[手牌取舍](../docs/work-orders/reference/scroll-hand/four-960x540.png)，新牌排在前面。点选要弃掉的新牌或旧牌，也可以直接放弃全部新牌。暂时隐藏后可从棋盘恢复，弃牌不折金币。
- 从大厅进入「本机双人」会随机生成棋盘并掷先攻骰。首位登顶后另一席继续游戏，两席都登顶后可点「再来一局」。[整局核验](../docs/archive/work-orders/wo14-local-game.md)
- [棋盘](../docs/work-orders/reference/wo19/overview-960x540.png)、[战斗](../docs/work-orders/reference/wo19/cards-960x540.png)、[商栈](../docs/work-orders/reference/wo19/foothill-960x540.png)和[领奖](../docs/work-orders/reference/wo19/reward-speed-960x540.png)共用右上角的菜单按钮，位置固定在倍速左侧。本机双人可暂停演出，选择「继续游戏」「游戏设置」「重新开局」或「返回大厅」。后两项会放弃本局进度。联机菜单提供「游戏设置」和「离开房间」，按 Esc 可以收起。
- 房主可以创建 2–4 人房间，玩家凭房间码加入。等待页显示在线状态，断线后客户端会用原玩家身份尝试回到座位。
- Godot 已覆盖对局的 28 种阶段，含等待未登顶玩家回座。玩家可在三阶段棋盘移动，点地图节点指定步行或传送的落点，处理相遇、交易、地图事件、宝箱、赐福、商店、铁匠铺和赌场。
- 停在泉水格后，点击棋盘中央的骰子，按点数加 4 恢复 5～10 点生命，最多回满。泉水骰不消耗移动骰。
- 战斗支持 PvE/PvP 选牌或直接掷骰，显示先攻、攻守骰、伤害和生命值，并能处理战利品、败退、首领挑战和全员登顶结算。点自己的头像查看档案，点其他旅者的头像展开信息卡，点守关门查看首领情报。
- 底栏按本机房主或房间服发来的事件顺序播放旁白。棋子、生命、金币和新获得的手牌在相应事件播到时更新。重复广播会按事件 ID 去重。
- 右上角的双箭头显示 1× 或 2×。[掷骰和走格](../docs/work-orders/reference/wo15.5/travel-960x540.png)、[战斗](../docs/work-orders/reference/wo15.5/battle/guard-960x540.png)、旁白、换手和[领奖](../docs/work-orders/reference/wo15.5/reward-speed-960x540.png)共用同一倍率，中途切换会从当前进度继续。选牌、决定和领奖仍需本人操作。
- **联机时由入座顺序中首位在线且未登顶的旅者切换倍速。** 开局沿用房主上次的选择。房主离开或登顶后，调速权自动交接，房间倍率不变。离房后恢复各自的本机偏好。按 Esc 跳过发牌、走格等演出只影响自己的画面。

轮到本席投掷时，棋盘中央的金框会显示本次移动骰的数量。装备墨竹手环后可点任意一颗，一次掷出整组。受绊索影响时仅显示一颗，绊马索只扣总步数。联机时所有玩家都能看到移动骰滚动和逐颗落定，只有行动席能投掷。

持有「步步为营」时，移动骰固定为 1 颗四面骰（1D4），数量和上限均无法改变。点击移动骰后可直接选择高亮的落点，默认可走 1～4 步，骰面保底和步数惩罚仍然生效。确认后消耗本回合的移动骰机会，沿途效果照常触发。按 Esc 或右键取消选点可保留移动机会。

「逐风者」使每颗移动骰上限 +2，进入普通战、首领战和玩家相遇战时必定先手。双方都有「逐风者」时照常掷先攻骰。同时持有「步步为营」时仍按 1D4 自选步数，保留先手效果。

移动骰落定后，棋子逐格行进。传送和撤回只展示起点与终点。落点提示结束后进入遭遇或事件。战斗记录按轮显示双方的当前属性、骰点总值、总值修正、攻击总值和防御总值。触发装备时可查看当时比较的两项总值，以及最终的伤害和生命变化。命中时同步显示角色动作、伤害和血量。中央判定区分防御成功、伤害抵消、命中和击倒。[WO8 验收记录](../docs/archive/work-orders/wo8-slime-combat.md) · [WO9 路线与验收](../docs/archive/work-orders/wo9-board-movement.md)

## 画面与素材

所有场景使用 **960×540 固定画布**。游戏按窗口比例把整幅画面居中放到最大，保留完整的 16∶9 构图。默认窗口为 1920×1080（2×），桌面可用空间不足时以 960×540（1×）启动。**F11** 切换原生全屏。3840×2160 可整倍铺满，超宽屏两侧会留边。点留边不会操作棋盘或关掉菜单。

在[游戏设置](../docs/work-orders/reference/wo44/integer-scaling.png)打开「整数倍缩放」，可以让每个像素等宽。以 2560×1440 为例，默认放大 2⅔ 倍铺满，部分像素宽度会差 1 个屏幕像素。打开后按 2 倍显示 1920×1080，周围留边。窗口小于 960×540 时临时缩小以保留全部按钮，放大窗口后自动恢复偏好。[实机对照与验收](../docs/work-orders/wo44-resolution-and-scaling.md)

写界面时注意：

- 以 960×540 逻辑坐标排版和命中。整帧输出交给 [Godot 视口](project.godot)和 [WindowFit](scripts/client/app/window_fit.gd)，各界面不用根据显示器分辨率调整布局或再换算鼠标位置。
- 字号取 12 的整数倍。字体导入时关闭了抗锯齿、微调和子像素定位。
- 控件使用原生尺寸，动效用整像素位移或逐帧图片。棋盘查看时只对地形、道路、路点和棋子的共同父节点做整数倍缩放。

通用颜色、字体和像素边框见 [`scripts/client/ui/art/ui_theme.gd`](scripts/client/ui/art/ui_theme.gd)。开局木牌的九宫格边框和箭头使用 `assets/lobby/drawer-trim.png`。邀请码输入框使用从同一款缝合像素字体提取的字母和数字，按固定格宽显示。

- 字体：[缝合像素字体](https://github.com/TakWolf/fusion-pixel-font) 12px 比例版简体中文，发布版本 2026.11.10，SIL OFL 1.1。许可与上游字体许可见 [`assets/fonts/`](assets/fonts/)。发行包需要一并附上这些许可文件。
- `assets/sprites/` 是从[设计稿源文件](../docs/design/pixel-ui/README.md)导出的像素图，1 像素对应 1 个美术像素。界面通过 [`scripts/client/ui/art/pixel_sprites.gd`](scripts/client/ui/art/pixel_sprites.gd) 取图。棋盘上的旅者统一使用 [`hero.png`](assets/sprites/hero.png) 的斗篷小人，[独自行走](../docs/work-orders/reference/wo14/pawn-walk.png)时显示为 32×32，多人同格时各显示为 16×16。替换素材时要同步更新代码中两种斗篷颜色的色值。

左右对峙的战斗使用 `assets/battle/` 下的独立资产。四席旅者采用 80×80 透明立绘，脚底位于从 0 起算的第 77 行。旅者原图朝右，PvP 右侧旅者使用水平翻转的副本，史莱姆原图朝左。山脚、山腰、峰顶各有一张 480×270 背景。背景与战斗立绘的每个美术像素占 2×2 画布像素，大画布向两侧延展山景。[阶段一实机截图](../docs/work-orders/reference/wo12/stage1-seed108.png)

内容目录中的 [30 种敌人](../docs/work-orders/reference/wo40/lineup.png)均在 `assets/battle/enemies/` 下有同名侧身 PNG。飞龙骑兵的第二阶段额外使用 [龙骑士](assets/battle/enemies/dragonKnight.png)，共 31 张。史莱姆为 64×56，[宝箱怪](assets/battle/enemies/mimic.png)为 88×76，镰鼬为 88×72，冰冻食人魔和丧尸武士为 96×96，看守者飞龙为 112×88，峰顶巨龙为 120×104。地图保留守关门地标，首领情报弹窗使用 1× 原图。地面单位与旅者共用脚底基线，岩穴蝠群、霜幕怨灵、雷羽鹰、看守者飞龙、撼雷鹏、飞龙骑兵和龙骑士在原图底边留出 11px，阴影与攻守光圈绘在下方地面上。[单怪体型表](../scripts/art/enemy_art_specs.json) · [旅者与 21 种敌人的原生比例尺](../docs/work-orders/reference/wo12/stage3-all-enemies.png) · [普通怪实战](../docs/work-orders/reference/wo12/stage3-live.png) · [阶段三生成提示词与处理命令](../docs/work-orders/reference/wo12/stage3-prompts.json)

点击左下角的头像直接查看自己的旅者档案。查看其他旅者时，先点左上角的头像，再点展开的信息卡。档案左侧显示双倍立绘、生命、金币、攻防、常驻骰面与赐福。悬停攻防数值或骰面可查看加成来源。右侧有五个固定装备槽，手牌每页六张，用箭头、滚轮或 Page Up / Page Down 翻页。绿线标出当前地图可用的卷轴。点选装备或卷轴查看详情。移动卷轴根据是否需要选择落点显示「立即使用」或「地图选点」。对手手牌也能翻页查看，卡图、品质和说明全部公开，只有持有者能使用。

点击战斗立绘查看怪物属性、骰面和特殊能力。普通怪物使用紧凑窗口，有词条或技能时自动展开。从守关门查看首领时显示挑战条件和胜负结果。战斗中显示当前阶段、生命阈值与技能预警。峰顶巨龙的「真·巨龙打击」按查看时的防御和装备减伤试算，后续出牌或装备状态变化可能改变结果。玩家卷轴「巨龙打击」造成 8 点伤害，跳过防御和防御骰。

要试玩带词条的精英怪，在仓库根目录运行 `godot --path godot -- --local-seed=312`，选择「本机双人」，第一步直接掷骰即可遇到「狡黠的腐沼巫兽」。点击立绘可以同时查看「狡黠的」和「蚀骨咒」。每轮直接掷骰即可取胜，结算时会看到 60 金币、黑日碎片和[三张候选卷轴](../docs/work-orders/reference/wo37/selected-960x540.png)。换成种子 `6` 可遇到「锋锐的刃脊头狼」。

[开场](../docs/work-orders/reference/wo15.5/battle/opening-960x540.png)先显示一组对阵名，随后双方通常同时掷[先攻骰](../docs/work-orders/reference/wo15.5/battle/initiative-960x540.png)。1× 时这两段分别用时 0.70 秒、0.76 秒，2× 时减半。先攻点数落定后，先行动的一方亮起金圈。若仅一方持有「逐风者」，则直接亮起金圈并显示 0.70 秒先攻提示，跳过掷骰。悬停或聚焦立绘可查看姓名与攻守身份。

[霜牙巨兽](../docs/work-orders/reference/wo15.5/giants/frostFang-exchange-960x540.png)从上方探出冰崖，旅者背向镜头站在下方。[峰顶巨龙](../docs/work-orders/reference/wo15.5/giants/summit/dragon-exchange-960x540.png)从右上方俯身，前爪扣住祭坛边缘。旅者站在左下方，侧背向镜头。金圈标明攻击方，箭头指向防守方。峰顶的骰子与合计横排在剑尖和龙爪之间。右上角可展开[战斗记录](../docs/work-orders/reference/wo15.5/giants/summit/dragon-log-960x540.png)查看回合与每一颗骰子的点数。点首领可查看完整立绘。[山匪头目](../docs/work-orders/reference/wo15.5/giants/banditChief-960x540.png)、普通战、精英战和 PvP 保留左右对峙。

[峰顶战实机录像](../docs/work-orders/reference/wo15.5/giants/summit/summit.mp4)展示了从先攻到胜利的完整交锋。防御骰落定后，进攻的旅者跃起[突刺](../docs/work-orders/reference/wo15.5/giants/summit/dragon-hit-b-960x540.png)，剑尖抵达龙的下颌时同步闪光和扣血。防守和受击都沿用待机时的举剑图。巨龙生命低于 40 时，在掷攻击骰前发动[真·巨龙打击](../docs/work-orders/reference/wo15.5/giants/summit/dragon-strike-960x540.png)。前爪从右上向左下挥击，[完全减免](../docs/work-orders/reference/wo15.5/giants/summit/dragon-blocked-960x540.png)时爪痕停在剑刃上。房间服通过伤害事件的可选字段 `abilitySource` 标识技能来源。连接旧房间服时保留普通受击反馈。

[首领近景、前爪、场地与旅者贴图](assets/battle/giants/)由内置 ImageGen 生成。峰顶旅者沿用 68×52 的举剑图与 90×56 的突刺图。巨龙上身为 672×388，上臂为 220×174，前臂与爪为 288×184。三张贴图在 960×540 画布上按原图尺寸显示，缩放时共用同一倍率。祭坛石沿遮住胸甲下缘。[挥爪动画](scripts/client/ui/battle/dragon_strike.gd)以肩为支点摆动上臂，前臂绕肘部抬起，三道爪痕从各自的爪尖划出。远翼藏在头颈后方，只露出一段较暗的翼膜和金色翼尖。[巨型首领共用脚本](scripts/client/ui/battle/giant_arena.gd)为四席分别缓存背身、举剑与突刺图，只替换兜帽和披风的颜色。[峰顶布局脚本](scripts/client/ui/battle/summit_layout.gd)根据战场尺寸定位石沿、龙爪和旅者。在仓库根目录运行 `godot --headless --script scripts/art/import-giant-art.gd -- <id> <原稿路径> <输出目录>` 可处理单张原稿。素材 ID、提示词和参考图见[生成清单](../docs/work-orders/reference/wo15.5/giants/generation.json)。

WO12 使用内置 ImageGen，以 `summit-camp.png` 和 `camp-travelers.png` 为风格参考生成原创图。原图保存在项目外。仓库根目录下的后处理脚本使用 Python 3.10+ 和 Pillow，将角色按脚底居中、最近邻采样并清理透明边。背景按 16:9 居中裁切，`--horizon` 指定原图中平台起始高度的比例。以下命令分别处理单张素材、检查游戏资产和生成验收合图。[生成提示词](../docs/work-orders/reference/wo12/stage1-prompts.json) · [后处理脚本](../scripts/art/pixelize_asset.py)

敌人由 `--enemy` 指定单怪规格，可加 `--preserve-accents` 保留眼睛、毒滴和雷羽等小面积亮色。看守者飞龙、岩穴蝠群、雷羽鹰、飞龙骑兵、龙骑士和前扑的镰鼬按完整轮廓居中，其余按脚部居中。[阶段二原始参数](../docs/work-orders/reference/wo12/stage2-prompts.json) · [飞龙对照](../docs/work-orders/reference/wo12/stage2-wyvern-fit.png)

[高频图标](assets/icons/)中，8 种词条、霜冻与崩解使用 16×16 原图，4 类装备使用 24×24 原图。`--group categories` 仍按 4 列 2 行切分原稿，只导出首行的四件装备图标。[狡黠的](assets/icons/affix_cunning.png)和 [12×12 金锤](assets/icons/forged.png)分别用 `--group cunning` 和 `--group forged` 从单图生成。卷轴角标取自 [sprites](assets/sprites/) 下的剑、盾、心、骰子、卷轴和骷髅六种 12×12 图标。背包空槽使用装备分类小图。装备领奖、穿戴、商栈货架、购物入包、交易、装备取舍和终局战绩共用[逐件绘制的 32×32 图标](../docs/work-orders/reference/wo19/gallery.png)。战利品总览使用原尺寸图标，单件领奖时按整数倍放大到 96×96，保留稀有度光晕和星芒。缺图时回退到分类图。[原生与两倍对照](../docs/work-orders/reference/wo12/stage4-icons.png) · [种子 108 实战](../docs/work-orders/reference/wo12/stage4-live.png) · [原稿提示词及切图命令](../docs/work-orders/reference/wo12/stage4-prompts.json)

```powershell
python scripts/art/pixelize_asset.py sprite raw-traveler.png traveler.png --size 80 --baseline 77 --height 68 --outline --accent "#55bde8"
python scripts/art/pixelize_asset.py background raw-landscape.png landscape.png --horizon 0.63
python scripts/art/pixelize_asset.py sprite raw-wolf.png wolf.png --enemy wolf --outline --preserve-accents
python scripts/art/pixelize_asset.py icons raw-status.png godot/assets/icons --group status
python scripts/art/pixelize_asset.py icons raw-categories.png godot/assets/icons --group categories
python scripts/art/pixelize_asset.py check godot/assets/battle godot/assets/icons
python scripts/art/pixelize_asset.py sheet battle-sheet.png godot/assets/battle/travelers godot/assets/battle/enemies godot/assets/battle/backgrounds
```

在大厅或等候室点右上角「设置」，对局内点右上角菜单里的「游戏设置」。拖动滑条或用左右方向键分别调节总音量、音乐和音效，调整音效后可以听到掷骰声。设置即时生效并自动保存到当前本机档案，按 Esc 或点「完成」可关闭。本机双人保持暂停，联机对局继续进行。

全屏开关与 F11 同步。开启「窗口失焦时静音」后，切出游戏临时静音，切回恢复原音量。「恢复默认」将三项音量还原为 100%（原始混音），切回窗口模式，关闭整数倍缩放和失焦静音，保留昵称和演出倍速。

大厅和等候室使用[《火光下的远山》A 版与《松柴轻响》B 版](../docs/work-orders/wo15.5-audio-plan.md)。木牌底部的「音乐」控制配乐，「音效」控制篝火与对局音效。旧档沿用原静音选择。把音乐或音效调到 0% 会关闭对应开关，重新开启时恢复上次的非零音量。建房、入座时两条音轨继续播放，开始登山时一起淡出，回到大厅时续播。

开局确定先手和之后每次交接地图回合时，轮到行动的玩家会听到一声[双音铃](assets/audio/your_turn.wav)。联机时只有该玩家能听到，本机双人每次换手都会响。可在大厅关闭「音效」。

音乐和音效滑条拉到零会静音对应总线，快捷开关可以恢复上次非零音量。本机暂停时对局音效随演出暂停，打开设置和点「完成」仍有按钮声。本机切换倍速生效时也有确认声。跳过、切席和回座不补播历史声音。开局和补牌的稀有度提示要等牌面公开。

地图移动骰起滚和落定各响一次，棋子按实际走过的格子发声。布置陷阱时先听到展卷，标记出现时再响机关声。踩中时单独响一声绳索弹扣。

普通金币入账时能听到两下清脆的碰撞声。宝箱揭晓、商栈买入、卖出卷轴或装备各有专用音效，同笔奖励只响一次。泉水和战斗治疗按实际回血播放，满血、购买治疗和战败恢复不追加治疗声。[完整音效清单](../docs/work-orders/wo15.5-audio-plan.md#现有声音怎么用)

公开使用卷轴时响起纸卷展开声，同组连打只响一次。获得赐福时能听到三声上行风铃，赌场转盘停针时响起棘轮声。多人交易只在实际成交时响一次，报价、还价和拒绝均不响。

战斗中，防御成功、伤害抵消和普通命中各有不同的声音。缺少攻防记录的零伤仍用 `block.wav`。巨龙探爪时先响破风声，落爪造成伤害才响重击，战斗音乐同期降低 3 dB，约 240 毫秒后恢复。战败时响起两声下行拨弦，PvP 旁观者听不到个人胜负提示。

三张地图各有独立的播放列表。每局首次到达时从 A 版开始，接着播放 B 版，再回到 A 版。山脚荒径[《松针小径》](assets/audio/foothill.tres)每轮约 3 分 04 秒，云雾山腰[《雾里回声》](assets/audio/mountainside.tres)约 3 分 13 秒，雷鸣峰顶[《雷云之上》](assets/audio/summit.tres)约 3 分 24 秒。全部音频随客户端打包，离线可听。

山匪头目、霜牙巨兽和峰顶巨龙共用《撼山》A、B 两版。普通怪、精英和 PvP 使用《狭路相逢》A、B 两版。每次参战时，[战斗播放器](scripts/client/audio/battle_music.gd)从对应曲库等概率随机选一首，允许连续抽到同一首。单场内循环，换回合、本机换手和同场回座都保留播放进度。选曲不消耗游戏规则的随机数。

- 联机时各听自己所在阶段的曲子。自己参战时地图曲淡出暂停，旁观其他旅者战斗时继续播放本席地图曲。
- 本机双人按进度最快的旅者所在阶段播放。第一人进入山腰后，轮到山脚的旅者操作也继续播放山腰曲。
- 跨区时等棋子落地再换曲。同一区域战后从原处续播。手动预览、镜头跟随和切换 1× / 2× 都不会改变选曲或音乐速度。

中性零伤音效 `block.wav` 是本项目用正弦波及三次谐波合成的原创占位音效。

## 主界面

[四人局棋盘](../docs/work-orders/reference/wo15.5/market-960x540.png) · [本席信息卡与多页手牌](../docs/work-orders/reference/wo15.5/party-local-960x540.png) · [WO15.5 第一步验收](../docs/work-orders/wo15.5-improvements.md#第一步验收)

[山脚荒径](../docs/work-orders/reference/wo13/map-foothill.png)、[云雾山腰](../docs/work-orders/reference/wo13/map-mountainside.png)和[雷鸣峰顶](../docs/work-orders/reference/wo13/map-summit.png)分别以木寨、冰巢和龙坛为关隘。32 个路点按顺时针方向围成一圈，棋子站在路点内侧，同格时最多排成两列。悬停路点可查看编号、地名、效果和驻留玩家。每次开箱独立判定 8% [宝箱怪伏击](../docs/archive/work-orders/wo34-treasure-mimic.md)。正常开箱或击败宝箱怪后，悬停可查看本席的领奖记录。

- 左下角的大头像和手牌属于本席。本机双人时，两者随当前操作席交接。联机时，其他玩家行动或本机回座都保持本席在左下角。其他旅者按座号排在左上角。行动者的头像和棋子亮起金圈，掉线时头像变灰。
- 地图底栏和旅者档案按类别展示卷轴，移动牌排在最左侧，接着是回复牌。同类保留入手顺序。战斗中的手牌顺序不变。
- 本席血环下沿显示当前和最大生命，名字下方显示当前攻击、防御和金币。点本席头像或属性区直接打开完整档案。
- 点其他旅者的头像在右侧展开[旅者信息卡](../docs/work-orders/reference/wo39/traveler-ribbon-960x540.png)，后面的头像向右让位。点卡片进入档案，点另一个旅者的头像切换。再点原头像、点空白处或按 Esc 收起。
- 头像、信息卡和档案显示同一组攻防数值。悬停剑、盾或对应数字可查看基础值、净修正和明细，包括装备、赐福与限时减益的剩余回合。详细档案还列出常驻骰面和骰数。战斗中临时生效的卷轴和条件效果在投骰时结算。
- 名字旁的菱形表示绕场进度，每完成一圈填亮一枚。山脚两枚，山腰三枚，峰顶无需绕场。取得首领钥匙后显示像素钥匙。悬停图标或聚焦头像可查看具体进度。
- 等待其他玩家或准备结束回合时，中央显示本席所在格的名称。有[旅商补给](../docs/work-orders/reference/wo15.5/party-960x540.png)时，按钮出现在格名下方。暂时隐藏商栈、赌场或首领入口后，也能从这里恢复。查看其他地区时显示「地区预览」，轮到本席时自动回到所在地区。
- 可移动时，点棋盘中央的骰子。骰面落定后显示移动路线。步行和后退只点亮已走的路，传送、撤回和穿越地道只标出起终点。按 Esc 可跳过地图演出。
- 点守关门打开[首领情报](../docs/work-orders/reference/wo15.5/party-gate-960x540.png)，查看挑战条件、本席进度、立绘、属性和技能。回合开始时若已达标并站在门上，点移动骰下方的[首领入口](../docs/work-orders/reference/wo15.5/gate-action-960x540.png)可购买钥匙或发起挑战。
- 顶部地区名两侧的箭头切换地区。点地区名可查看各区玩家并跳转。联机时显示房间号，断线时提示重连。
- 右上角依次为定位、冒险手记、视角、菜单和演出倍速。红色图钉定位并跟随行动者，联机离开操作在菜单内。[视角菜单](../docs/work-orders/reference/wo15.5/foothill-zoom-960x540.png)提供缩放、总览和专注。也可以滚轮缩放，放大后按住左键拖动。专注模式隐藏头像，保留掷骰、手牌和待办。
- 按 Tab 聚焦门格、头像、顶部工具、移动骰和手牌等控件，按 Enter 操作。按 Esc 可收起信息卡、详情、手记、地区列表和视角菜单，或退出专注。
- 地图、战斗和背包共用 72×92 的卷轴卡面。[66 种卷轴](../docs/guides/equipment-and-scrolls.md#卷轴)各有一张 64×64 插图，含 [WO36 的 8 张](assets/scrolls/utility.png)和 [WO33 的 6 张](assets/scrolls/duel.png)。剑、盾、骰子、卷轴和爱心分别表示攻击、防守、攻防通用、地图专用和治疗。角标平时为 12×12 像素，悬停、键盘聚焦、战斗亮牌和领奖时原样放大至 24×24 像素。选中时右上角显示金色勾。
- [装备和卷轴的菱钻](../docs/work-orders/reference/wo39/rarity-gems.png)从 1 到 4 颗依次对应 N、R、SR、PR。卡框上沿和列表行共用[稀有度标记](scripts/client/ui/art/rarity_mark.gd)，每颗 9×9 像素，紧凑布局为 7×7 像素。详情、工费和读屏保留字母等级。暗牌和空槽不显示菱钻。
- 在地图或战斗中，将鼠标停在手牌上约 0.15 秒，或用键盘聚焦手牌，即可在牌旁查看效果。连续浏览时直接切换。按住 Shift 可查看【传送】等关键词和攻击总值、伤害等规则术语的解释，松开收起。战后卷轴三选一保留三张牌的效果，同样按住 Shift 查看释义。
- [鬼牌](../docs/work-orders/reference/wo36/collector.png)带有玫红色边框和左上角的骷髅头图标，每张可在收藏家处换一张随机 N 牌。踩中瘟疫会获得鬼牌「虚弱」。每持有一张攻击 −1，最低为 0，无法主动打出。
- [骰子外形](../docs/work-orders/reference/governance-phase-6/dice.png)只有两种。D6 及以下用金边象牙点阵，D7 及以上用镶金紫晶多面体。面数看骰子下方或旁边的标注，例如 D4 只会掷出 1～4，D24 可以显示 23。
- [地图出牌](../docs/work-orders/reference/governance-phase-6/map.png)时卷轴从手牌或背包飞出，放大显示出牌人、牌名和效果。战斗双方按结算顺序亮牌，连打时每组三张，掷骰时各自保留最近三张小卡至本轮结束。光纹形状对应效果类别，边框对应品质。演出跟随当前倍速。[WO23 通用出牌动画](../docs/work-orders/wo23-scroll-cast.md)
- 相遇时只有「友好招呼」和「发起战斗」。任一方选择战斗立即开战，双方打招呼则继续结算原格。
- 在自己的地图回合，掷骰前或落点处理完毕后，点其他在线旅者的头像，再点信息卡右侧的「交易」即可[发起交易](../docs/guides/game-rules.md#1112-交易流程)，不限距离。也可以在对方档案中先点选卷轴或装备，它会自动填进「我希望获得」一栏。每回合可向每人报价一次，取消未发送的草稿不占次数。
- 左栏选「我愿意支付」，右栏选「我希望获得」。输入金币或点选常驻卷轴和装备，可多选。悬停或按 Tab 查看效果，底部预览成交后的余额、攻防和生命变化。只填左栏可赠送，只填右栏可请求赠送，均需对方同意。
- 发出的报价全桌可见。对方可接受、拒绝或修改条件后还价，一笔交易最多还价两次。发件人可以撤回。接受后立即交换，回到行动玩家的地图回合。断线后有 30 秒回座，超时取消交易。
- 事件的明牌选项显示缩略图。商栈的六件商品在同一屏展示。
- 棋盘底部的手牌先居中铺开，空间不足时交叠。每张牌至少露出 55 个逻辑像素，继续加牌会低于这个宽度时才显示翻页键。960、1280、1920 宽的画布分别能在一页放下 10、15、27 张牌。翻页时会给两侧箭头留出空间。地图和战斗手牌叠放时，牌名固定单行居中，右侧由相邻牌自然遮挡。悬停或聚焦可查看完整卡面，缩放窗口时保留聚焦的牌，换席从第一页开始。「结束回合」在右下角，与翻页键分开。
- 掷移动骰前和掷骰结算后均可连续使用移动卷轴，每回合不限张数。卷轴不消耗或补回投骰机会，每张牌的沿途和落点效果按牌面结算。
- 固定移动牌点击即用。可选落点的牌会高亮可达节点，悬停可预览，点节点立即使用。选点期间守关门也可作为落点。点「取消」、按 Esc 或点鼠标右键都可取消，不消耗卷轴。
- [冒险手记](../docs/work-orders/reference/wo15.5/party-journal-960x540.png)读取本机房主或房间服按席位裁剪过的 `history`，在开局、换手和跳过移动的记录前标注回合数。绕场任务推进时，行动记录会写明旅者、地区和进度。演出期间保留上一份记录，出现待办时自动收起，重开、换房或换席时清空。
- 普通掷骰前不标可能落点。位置和绕场进度跟随移动演出更新，查看旅者档案也遵循这一顺序。
- 选中落穴陷阱、爆裂陷阱、麻痹陷阱或瘟疫后，点击本区高亮格放置。营地、守关门及已有陷阱的格子禁放。[陷阱标记](../docs/work-orders/reference/wo36/traps.png)显示卡图和放置者的颜色，悬停查看效果。下一位在这里结算落点的玩家会[触发陷阱](../docs/work-orders/reference/wo36/trap-triggered.png)，包括放置者。

### 移动卷轴分类

| 操作 | 卷轴 | 落点与结算 |
|---|---|---|
| 立即使用 | 触手可得 | 固定向前传送 1 格，只结算落点 |
| 立即使用 | 翻跟头、跃进 | 固定前进 2 格、4 格，沿途效果照常触发 |
| 立即使用 | 回城卷轴、折返 | 分别返回本层营地、上一次停留的同层格子 |
| 地图选点 | 灵活行动 | 根据单颗移动骰上限和守关门拦停规则计算可达节点。点击后逐格前进，不消耗移动骰机会 |
| 地图选点 | 短程传送符、任意门 | 分别可选前方 1 至 3 格、本层任意一格。跳过沿途，只结算落点 |

手牌栏和档案共用 [map_scroll_use.gd](scripts/client/ui/board/map_scroll_use.gd) 中的操作分类。新增沿用已有效果的牌时，无需按牌名增加分支。新增选点效果时，在该文件补充落点和动作参数的映射，并在[移动牌测试](tests/ui/test_map_scroll_and_inspect_ui.gd)覆盖可达范围与提交动作。

### 战利品、成长和结算

- 相遇战和决斗契约结束后，败方最多后退 5 格，退到本阶段营地即停。双方保留装备和赐福。胜方可掠夺对方 20% 金币（向下取整）、随机夺取 1 张常驻卷轴或汲取最多 5 点生命，选一项后点「确认领取」。不可用的选项置灰，无可选项时自动跳过。后退不触发落点，行动玩家战败时也跳过原格。被缴械时，由目标玩家选中一张卷轴，再点「确认弃牌」。
- 装备槽满时，悬停或按 Tab 聚焦「替换」或「放弃新装备」，可查看回收金币及属性变化。回收金额计入点石成金的加成。
- 赌场的扇区和概率表共用规则中的奖池权重。转盘按房主返回的结果停下，跟随演出倍速，按 Esc 可跳过。若装备槽已满，处理完装备取舍后直接领奖。
- 首领入口会列出技能、挑战进度和购买钥匙后的余额。击败前两位首领后，选择一张永久成长卡即可生效。
- 首位击败峰顶巨龙的玩家获得冠军。登顶后自动跳过回合，头像标出名次，联机可挂机观战或离开，回座保留名次。房主遵循相同规则。剩一人时连续行动，未登顶旅者全部离线则暂停等待回座。
- 榜单依次列出每席登顶回合、击败怪物数（含首领）、金币和最终装备。最后一人登顶时联机房间立即解散，所有在线玩家可各自查看战绩后返回大厅。已离开的旅者保留在榜单中。

### 沿途商栈、铁匠铺和旅商补给

在商栈、营地和守关门的旅商、铁匠铺都可[回收装备](../docs/guides/game-rules.md#回收装备)。选中装备后先查看[卸下后的属性变化和实收金币](../docs/work-orders/reference/equipment-resale/equipment-remove-shop-960x540.png)，再确认回收。可按 Esc 返回。每次到店按品质独立报价，浮动范围为基价的 ±10%，[铁匠铺的回收基价](../docs/work-orders/reference/equipment-resale/equipment-quote-forge-960x540.png)高 25%。回收不占用加工机会。

[林间杂货铺](../docs/work-orders/reference/wo43/after-foothill-960x540.png)、[云海商栈](../docs/work-orders/reference/wo43/cloud-counter-960x540.png)和[星月遗迹](../docs/work-orders/reference/wo43/star-counter-960x540.png)各有自己的店主与柜台。全桌都能查看货架，悬停即可查看未售卷轴的效果。只有进店的玩家能买卖，可按 Tab 浏览商品、购买后余额和[同类装备对比](../docs/work-orders/reference/wo43/star-comparison-960x540.png)。单击商品或价签、按 Enter 均可直接购买。点背包查看当前物品，关闭后回到货架。点「暂时隐藏」可查看棋盘。

点击[店主或对话气泡](../docs/work-orders/reference/wo43/merchant-960x540.png)打开「出售卷轴」「回收装备」，也可以点[山腰店主的指南针](../docs/work-orders/reference/wo43/cloud-merchant-960x540.png)或[峰顶店主的浮晶](../docs/work-orders/reference/wo43/star-merchant-960x540.png)。按 Esc 或点菜单外收起，这次点击不会买到下方商品。取消出售或回收会回到店主菜单，成交后直接回到柜台。[两地实机演示](../docs/work-orders/reference/wo43/markets-demo.mp4)

商栈和旅商都可[批量出售卷轴](../docs/work-orders/reference/scroll-hand/sale-960x540.png)。N、R、SR、PR 每张分别回收 5、15、25、40 金币，鬼牌每张 1 金币。勾选后可预览总价、余额和剩余张数。包含 SR 或 PR 的交易会列出各自张数并要求[再次确认](../docs/work-orders/reference/scroll-hand/confirm-960x540.png)。按 Esc 返回上一步。[满手时](../docs/work-orders/reference/scroll-hand/shelf-960x540.png)须先腾出位置才能购买卷轴，出售后仍是原货架。

每层有一座[雪岭铁匠铺](../docs/work-orders/reference/wo43/forge-960x540.png)。在右墙挂架选择身上的武器、防具或鞋具。点锻锤看强化，点刻刀选[铭刻卷轴](../docs/work-orders/reference/wo43/forge-inscribe.png)。工单显示效果、消耗、工费和余额，确认后才加工。每次停留最多加工一次，完成的装备带有[金锤标记](../docs/work-orders/reference/wo22/equipment-960x540.png)。点铁匠或气泡可回收装备，不占加工次数。取消回收会返回选材。落锤、音效和扣款同步。[实机演示](../docs/work-orders/reference/wo43/forge-demo.mp4) · [加工与回收规则](../docs/guides/game-rules.md#57-雪岭铁匠铺)

在安全营地或守关门完成行动后，可以打开[旅商补给](../docs/work-orders/reference/wo19/camp-960x540.png)。购买前能看到实际恢复量或金币缺口，结算后可继续购买。在仓库根目录用 `godot --path godot -- --local-seed=10` 启动，选「本机双人」后首掷进入商栈。[素材总览、测试条件与复测命令](../docs/archive/work-orders/wo19-shop-ui.md)

### 地图事件

[金钱雨](../docs/work-orders/reference/wo22/coin-rain-960x540.png)由行动玩家点击「掷骰接金币」，每点可得 50 基础金币。用 `godot --path godot -- --local-seed=24` 启动本机双人，首掷移动 3 格触发金钱雨，点击后掷出 5 点，余额从 50 增至 300。

踩到问号格后，左侧显示[事件插画](../docs/work-orders/reference/wo18/event-gallery.png)，右侧列出遭遇、实际得失和下一步。[山路落石](../docs/work-orders/reference/wo18/fallingRocks-960x540.png)会显示扣血前后的生命值。[冲动消费](../docs/work-orders/reference/wo22/impulseBuy-960x540.png)依次显示付款、受伤和随机装备。装备槽已满时，确认后进入[装备取舍](../docs/work-orders/reference/wo22/impulseBuy-choice-960x540.png)，放弃新品不返金，替换时照常回收旧装备。

在[调和](../docs/work-orders/reference/wo18/harmony-choice-960x540.png)或[武器收藏家](../docs/work-orders/reference/wo18/collector-preview-960x540.png)界面，鼠标悬停或按 Tab 聚焦即可预览属性变化。交易时会扣除交出装备的加成。点选项或按 Enter 提交。暂时隐藏后可以从棋盘或旅者档案恢复。

在仓库根目录运行 `godot --path godot -- --local-seed=36`，点「本机双人」后首掷触发调和。换用 14 或 41 可体验山路落石或旅人篝火。[当前首掷种子](tests/ui/test_map_events.gd) · [初版素材来源与实机验收](../docs/archive/work-orders/wo18-map-event-ui.md)

[山贼入侵](../docs/work-orders/reference/wo27/banditRaid-960x540.png)用种子 111，[古祠赌局](../docs/work-orders/reference/wo27/shrineWager-960x540.png)用种子 879。点路线立即掷骰，结果页列出检定算式和实际收支。暂时隐藏后点「继续选择路线」可返回。详见 [WO27](../docs/archive/work-orders/wo27-bandit-raid-event.md)。

用 `godot --path godot -- --local-seed=120` 启动本机双人，首掷触发[卷轴收藏家](../docs/work-orders/reference/wo27/scrollCollector-960x540.png)。选「换 3 张」，依次勾选[前三张手牌](../docs/work-orders/reference/wo27/collector-hand-960x540.png)，确认后可在[结果页](../docs/work-orders/reference/wo27/collector-result-960x540.png)看到每张交出与换回的卷轴。按 Esc 可在确认前返回数量选择。

用 `godot --path godot -- --local-seed=117597` 启动「本机双人」。首掷触发石中武器，收下破盾钉锤后，留在当前回合用短程传送符前进 2 格，即可遇到[湖中女神](../docs/work-orders/reference/wo27/lakeGoddess-960x540.png)。选[金色](../docs/work-orders/reference/wo27/lake-gold-960x540.png)失去原武器，选[银色](../docs/work-orders/reference/wo27/lake-silver-960x540.png)给原武器增加攻击，选[都不是](../docs/work-orders/reference/wo27/lake-honest-960x540.png)增加生命上限并回复生命。截图用种子 362 预置铁剑，空手时会补抽其他事件。

### 领取物品

**战后领奖**沿用刚结束的战场背景。[战利品总览](../docs/work-orders/reference/wo37/elite-960x540.png)列出金币明细、实际掉落的装备、卷轴选择和赐福赠牌。金色边框标出待处理的奖励。点「查看行囊」可查手牌和装备，关闭后回到刚才的页面。若领取会超过当前手牌上限，左上角提前显示[需要弃掉的张数](../docs/work-orders/reference/wo37/ordinary-960x540.png)。

- 点击「选择一张卷轴」，查看[三张完整卡面](../docs/work-orders/reference/wo37/selected-1280x720.png)。点卡面预选，可换选。点击「确认选择」或「跳过」才提交。带词条精英至少有一张 SR 或 PR，前两层首领三张均为 SR 或 PR。详见 [WO37](../docs/archive/work-orders/wo37-pve-scroll-rewards.md)。
- [装备槽已满](../docs/work-orders/reference/wo37/equipment-960x540.png)时，可先比较再决定换下或放弃。装备取舍和卷轴选择顺序不限。Esc 或「返回总览」都能退出详情。旁观席可以查看候选和最终决定。
- 待办完成后点「继续」。选中的牌和「战争财阀」赠牌一起入手，超限时只整理一次。击败前两层首领后仍可选择成长。击败峰顶巨龙则记录名次，满手时无需为赐福赠牌弃牌。

[开箱](../docs/work-orders/reference/wo13/reward-chest.png)、[事件奖励](../docs/work-orders/reference/wo18/campfire-960x540.png)、赐福和转盘结果共用领奖布局。地图事件使用压暗的场景插画做背景。卷轴直接显示两倍手牌，保留原插图、牌名、分类角标和稀有度。所有席位都能查看奖励，领取和取舍由对应玩家操作。「拿来主义」向全桌展示本次拿走的卷轴及其来源，交牌者可通过「来自你」认出自己的牌，回座后也能查看。装备、赐福和金币用独立图标展示。需要替换时，[现有物品和新物品并排对照](../docs/work-orders/reference/wo13/reward-blessing-choice.png)，操作按钮对应上方的物品。

「搜刮」和相遇战随机夺取卷轴时，全桌都会看到本次转移的牌面、交牌人和收牌人。演出结束后自动继续，回座后可在手记查到牌名和双方。交易会一并移交报价列出的所有物品，手记记录实际成交内容。

奖励多时用滚轮或 Page Up / Page Down 翻看。Esc 可跳过演出，之后仍需确认领取。点「暂时隐藏」可回到棋盘检查背包，再从棋盘或档案恢复原来的结果。商栈购买、复制卷轴等直接入包的物品只在演出期间展示，结束后自动返回。营地旅商在新卡面下方保留继续购买和离开的操作。

### 战斗

金圈标出当前攻击方，攻守交接时同步更新。点战斗立绘可查看玩家资源、敌人技能或首领详情。悬停或聚焦状态图标可读词条说明。本机双人战斗时按住空格可临时加速至 2×，松开恢复右上角所选的倍率。联机战斗始终跟随房间倍率。

- 对战怪物或首领时，从第一轮起就可以在攻防选牌时点左下角的[撤退](../docs/work-orders/reference/wo36/retreat.png)。确认后留在原格，保留当前生命和已生效的地图状态。已用卷轴不返还，本场没有战利品。取消会保留勾选。玩家对战没有撤退选项。
- 攻击时使用[蛮力投掷](../docs/work-orders/reference/wo36/weapon-throw.png)会按武器当前品质单独造成伤害，保留武器并继续普攻。力量药剂和钢心药剂分别适用于攻击和防守，满血也能使用。
- 联机旁观其他玩家战斗时，点右上角「暂时隐藏」可在本机查看棋盘、手记和旅者档案。战斗继续进行，点棋盘右下角或档案里的「返回观战」回到当前进度。本场结束后正常显示结算，下一场默认展开。参战双方和本机同屏模式没有这个按钮。
- 右下角的骰子按钮用于[直接掷骰](../docs/work-orders/reference/wo15.5/battle/choice-960x540.png)。选择一张或多张卷轴后，同一位置显示[卷轴叠骰子和已选张数](../docs/work-orders/reference/wo15.5/battle/cards-960x540.png)，点击即可出牌并提交。再点选中的牌可取消选择。超过 10 张牌后每页显示 8 张，跨页保留选择。
- 本机双人对战在底部[提示接手人及其攻守身份](../docs/work-orders/reference/wo15.5/battle/handoff-960x540.png)。联机对战提交后锁定本次操作。公开出牌前，对方只能看到是否已提交。
- 触发取高或取低时，初掷和再掷上下对齐，每列保留一颗骰子。预言比较两组的骰点总值，保留整组。两种效果叠加时，先在每组内逐颗选取，再比较两组。战斗记录可回看每次骰点。
- [防御骰落定](../docs/work-orders/reference/wo15.5/battle/duel-1920x1080.png)后，中央数字按双方位置排列，箭头指向防守方。防御足够时显示「防御成功」和「格挡」。攻击超过防御却没造成伤害时，显示「伤害抵消」和「0」。击倒时若伤害超过剩余生命，飘字下方会标明实际扣除的生命。
- 手牌上方默认只显示最近一次结算。点右上角的卷轴图标，展开[战斗记录](../docs/work-orders/reference/wo15.5/battle/journal-960x540.png)查看先攻、攻防算式和装备效果。战斗回合数只在记录中显示，每场从「第 1 回合」开始，最新回合排在最上方。用滚轮或 Page Up / Page Down 翻看，按 Esc、点图标或点外部收起。悬停或聚焦手牌时，这一行临时显示卡牌说明。
- PvE 胜利后打开[战利品总览](../docs/work-orders/reference/wo37/elite-960x540.png)。点「暂时隐藏」可查看地图和玩家资源，从「查看战斗奖励」返回，原来的候选和预选会保留。

## 启动与双人联调

**本机双人**由 Godot 在本机结算，无需启动房间服。窗口自动切到当前需要操作的席位，包括相遇意向、交易双方、战斗攻守方和缴械弃牌者。各席手牌都能查看，战斗选牌在揭晓前保密。战斗换席时会在操作区提示，交易等弹层标明需要操作的席位。

要复现史莱姆首战，可在仓库根目录运行 `godot --path godot -- --local-seed=1525`，再选择「本机双人」。二席先动，掷骰后进入史莱姆战。这个参数只固定本次进程中的本机开局与重开种子。去掉参数即可恢复随机开局。

**本机调试**只在编辑器或 Debug 包的「本机双人」里可用。按 `F3` 或从「菜单 → 本机调试」展开[面板](../docs/work-orders/reference/wo15/panel.png)，选择一席或二席即可发牌、清空手牌、补装备、设为 1 点生命、回满或直接定位到全图 96 格中的一格。切换目标保留当前操作席。定位不会结算落点。按 `F3` 收起，`Esc` 会先退出搜索。[WO15 验收记录](../docs/archive/work-orders/wo15-local-debug.md)

调试时单张发牌也检查上限。用于测试长列表的「每种各发 3 张」允许临时超过当前手牌上限。下一次正常获得卷轴时需整理到上限以内，正在处理取舍时不能通过调试面板改动手牌。

**公网联机**由 Godot 独立房间服结算，支持 2–4 人。Windows 测试包直接启动即可。源码从仓库根目录运行时可指定公网地址。

```powershell
godot --path godot -- --server=wss://212.129.221.32:8787
```

**本机联调**在三个终端分别启动房间服和两个客户端。首次检出先运行一次 `godot --headless --path godot --import`。两个 profile 各自保存玩家身份，可模拟两台电脑入座和重连。

```powershell
godot --headless --path godot res://scenes/room_server.tscn
godot --path godot -- --profile=p1
godot --path godot -- --profile=p2
```

地址优先级从高到低为 `--server=<地址>`、`DICEBOUND_SERVER_URL`、项目设置 `network/dicebound/server_url`。源码默认地址为 `ws://127.0.0.1:8787`。也可用 `DICEBOUND_PROFILE` 指定身份。仅对项目配置的公网地址自动加载随包公钥证书。

## 内容同步与测试

直接维护 [content_catalog.json](data/content_catalog.json) 的展示资料和 [rules_data.json](data/rules_data.json) 的规则参数。两份文件由客户端与独立房间服共享。修改后请同步更新两端，否则内容指纹不同会导致连接被拒。详见[内容扩展指南](../docs/guides/content-extension.md)。

### 按改动选择测试

从仓库根目录运行。日常只需选择一条匹配改动的命令。首次检出或新增素材后，先运行 `godot --headless --path godot --import`。

| 改动范围 | 命令 |
|---|---|
| 规则、数据、协议、播放队列 | `godot --headless --path godot --script res://tests/unit/run_unit_tests.gd` |
| 战斗操作、首领、PvE、PvP、卷轴演出 | `godot --headless --path godot --script res://tests/run_tests.gd -- --ui=battle` |
| 棋盘、格子事件、地图用牌、档案、主界面布局 | `godot --headless --path godot --script res://tests/run_tests.gd -- --ui=map` |
| 商店、交易、赌场、铁匠铺、手牌取舍 | `godot --headless --path godot --script res://tests/run_tests.gd -- --ui=shop` |
| 大厅、玩家配置、本机双人、调试、房间视图、素材 | `godot --headless --path godot --script res://tests/run_tests.gd -- --ui=session` |
| 跨模块改动或完整回归 | `godot --headless --path godot --script res://tests/run_tests.gd` |

单元入口不加载主场景。传入 `--ui` 时只运行所选界面组及共用的窗口和清理检查，每次选一组。省略该参数时，[完整入口](tests/run_tests.gd)先执行全部单元测试，再运行全部界面组。需要联机整局、真实房间服或导出验证时，使用下方的独立脚本。`check-multiplayer.ps1` 在隔离副本里先跑完整回归，再跑多人模拟，无需提前重复跑一遍。

### 查找与维护用例

| 目录 | 适用范围 |
|---|---|
| [unit/](tests/unit/) | [数据和处理器](tests/unit/test_data_integrity.gd)、[装备与扣款](tests/unit/test_rules_core.gd)、[怪物与词条](tests/unit/test_monsters.gd)、[交易与 PvP](tests/unit/test_encounters.gd)、[宝箱、事件和泉水](tests/unit/test_map_tiles.gd)、[伏击与固定掉落](tests/unit/test_treasure_ambush.gd)、房主权限及演出时序 |
| [ui/](tests/ui/) | [图集与贴图](tests/ui/test_art_integrity.gd)、[房间视图](tests/ui/test_room_views.gd)、棋盘、战斗、交易、商栈和弹层交互 |
| [integration/](tests/integration/) | 主场景实操、整局回归、真实 WebSocket、多人模拟和导出隔离 |
| [support/](tests/support/) | [规则用例与拒绝操作检查](tests/support/rules_case.gd)、输入模拟、测试数据、截图、错误收集和固定种子的决策策略 |

新增规则用例在[单元入口](tests/unit/run_unit_tests.gd)登记一次。新增界面用例在[完整入口](tests/run_tests.gd)中选一个组，真实客户端操作放入 `_run_client_cases`，接管动作回调的检查放入 `_run_view_cases`。无界面运行时，主场景测试将帧间休眠上限设为 1 毫秒，保留布局等待帧数和实际计时。窗口截图和独立联机脚本沿用原设置。

[依赖检查](tests/unit/test_architecture.gd)在同一入口检查脚本之间的引用。[构建脚本](../scripts/build/project-files.ps1)按目录决定文件归属，新增脚本及其 `.uid` 放在对应目录即可。

- [shared/](scripts/shared/) 存放两端共用的规则、数据读取、`LocalGame`、协议与 TLS 工具。
- [client/](scripts/client/) 存放主场景脚本、`GameClient`、本机双人房主 `LocalHost`、[界面](scripts/client/ui/)、[演出时序](scripts/client/playback/)和[音频](scripts/client/audio/)。
- [server/](scripts/server/) 存放独立房间服入口、`RoomHost`、房间目录与 WebSocket 服务。
- [debug/](scripts/debug/) 仅用于本机调试，两个正式包均排除该目录。

[主场景](scripts/client/main.gd)负责组装节点、处理房间生命周期、切换屏幕和驱动演出。窗口适配、[播放器管理](scripts/client/app/audio_director.gd)、[弹层协调](scripts/client/app/overlay_coordinator.gd)和[输入分发](scripts/client/app/input_router.gd)位于 [app/](scripts/client/app/)。新增快捷键时区分控件处理前的 `_input` 与处理后的 `_unhandled_key_input`。选择器、检视和菜单依次消耗取消操作，同一事件只处理一次。

手牌和阶段操作通过 `dispatch_callable` 提交。主场景默认注入 `GameClient.dispatch`，测试可以替换回调。新增决策弹层时在 `OverlayHost` 的协调器里接入最小化、恢复和清理。换席、重开和同席回座都要复测。

[界面目录](../docs/guides/game-rules.md#24-godot-项目目录)按功能划分。主题和图集放在 [art/](scripts/client/ui/art/)，通用控件和弹层基类放在 [common/](scripts/client/ui/common/)，发牌和亮牌动画放在 [effects/](scripts/client/ui/effects/)。这三处都不引用具体业务界面。装备图标通过 [ShopArt.equipment_icon](scripts/client/ui/art/shop_art.gd) 处理缺图回退。普通落骰画面和音效共用 [VisualState.ROLL_LAND_AT](scripts/client/playback/visual_state.gd)。战斗双掷由 [RollSequence](scripts/client/playback/roll_sequence.gd) 同步两次落骰、取值和战报揭晓。

Shader 与对应的 `.uid` 放在 [shaders/](shaders/)。新增时同步更新[必需资源](../scripts/build/project-files.ps1)与[导出加载测试](tests/integration/export_isolation_probe.gd)。正式房间服不包含该目录。

正式构建会在包外读取 PCK，生成每个目标的 `.copy.json` 和 `.inventory.json`。整理目录时按[结构重构验收步骤](../docs/project-structure-refactor.md#验收步骤)复测并比较逐局基线。

地图素材位于 [assets/map/](assets/map/)，八张卷轴图集位于 [assets/scrolls/](assets/scrolls/)。新增卷轴时，在 [PixelSprites](scripts/client/ui/art/pixel_sprites.gd) 的 `SCROLL_SHEETS` 中按图集顺序登记卡牌 ID。缺图时会回退到旧山景。

[领奖图集](assets/rewards/items.png)为 4 列 5 行，每格 48×48，按 `REWARD_GLYPHS` 顺序读取，涵盖 4 类装备、12 种赐福、金币、空宝箱与转盘。`rewards` 命令使用同样布局的透明原稿，每格四周至少留 2 px。第五行依次为「无限剑制」「积卷成锋」「步步为营」和一个全透明保留格。[早期 4×4 原稿与处理记录](../docs/work-orders/reference/wo13/art-prompts.json) · [WO25 新图标与提示词](../docs/work-orders/reference/wo25/generation.json)

从仓库根目录执行 `check` 默认检查全部游戏 PNG，也可指定单图或目录。新增图片时请在[像素规格](../scripts/art/pixel_specs.py)登记用途和原生尺寸，并在[校验测试](../scripts/art/test_pixelize_asset.py)中覆盖错误样本。未分类文件和检查目录中缺失的登记文件会导致失败。

Godot 的无界面测试覆盖主场景、32 格环路、公开手牌、交易报价、座位操作、事件去重、演出中途切速、Esc 快捷键和战斗显示逻辑。首次检出时先导入项目，再运行测试。以下命令均可独立于房间服运行，后几条在桌面窗口回放本机首战、[战后领奖](tests/ui/test_pve_rewards.gd)、[战斗操作](../docs/work-orders/wo15.5-improvements.md#第三步验收)和[两场首领战](../docs/work-orders/wo15.5-improvements.md#第四步验收)。首战和首领挑战命令可追加 `--double-speed`，用 2× 复跑。

```powershell
python scripts/art/pixelize_asset.py check godot/assets/map godot/assets/scrolls godot/assets/rewards
python scripts/art/pixelize_asset.py check
python -m unittest discover -s scripts/art
godot --headless --path godot --import
godot --headless --path godot --script res://tests/run_tests.gd
godot --path godot --resolution 960x540 --audio-driver Dummy --script res://tests/integration/run_audio_smoke.gd
godot --path godot --resolution 960x540 --audio-driver Dummy --script res://tests/integration/run_audio_smoke.gd -- --muted
godot --path godot --script res://tests/integration/run_presentation_smoke.gd -- --muted
godot --path godot --resolution 960x540 --script res://tests/integration/run_presentation_smoke.gd -- --window-fit
godot --path godot --resolution 960x540 --script res://tests/integration/run_presentation_smoke.gd -- --battle-controls
godot --path godot --resolution 960x540 --script res://tests/integration/run_presentation_smoke.gd -- --hands --muted
godot --path godot --resolution 960x540 --script res://tests/integration/run_presentation_smoke.gd -- --pve-rewards --muted
godot --path godot --resolution 960x540 --script res://tests/integration/run_presentation_smoke.gd -- --giant-battles
godot --path godot --resolution 960x540 --script res://tests/integration/run_presentation_smoke.gd -- --scroll-casts
godot --path godot --resolution 960x540 --script res://tests/integration/run_presentation_smoke.gd -- --feedback --double-speed
godot --path godot --resolution 960x540 --script res://tests/integration/run_presentation_smoke.gd -- --forge --muted
```

[混音回放](tests/integration/run_audio_smoke.gd)使用临时档案和真实混音时钟，分别从正常与静音启动，再在测试内切换两路开关。用 Dummy 驱动，保持实时帧率。它检查分轨静音、轮到自己、重复广播、旁观胜负、失焦、预听和翻面时的主总线峰值。录音和听感仍需按[试听表](../docs/work-orders/wo15.5-audio-plan.md#试听验收)另行核对。

桌面演出不加 `--muted` 时会检查音乐、音效和峰顶两首曲子的衔接。种子 1525 覆盖开局与史莱姆首战，175 覆盖地道移动。传入 `--captures=<已有目录>` 可保存截图。`--pve-rewards` 单独关闭缩放以检查 960×540、1280×720 和 1920×1080 组件布局下的奖励总览、候选卡面、行囊与装备取舍，同时检查所有可抽卡牌和装备的说明排版。`--window-fit` 检查等比与整倍两种缩放、F11、偏好保存、实际窗口坐标命中及留边点击，需要从图形桌面窗口启动。

以下命令从仓库根目录运行。多人模拟和导出测试会创建隔离工程，默认输出到 `builds/checks/`。PowerShell 脚本支持通过 `-Godot` 或环境变量 `GODOT_BIN` 指定引擎。

```powershell
godot --headless --path godot --script res://tests/integration/run_local_journey_smoke.gd -- --journeys
godot --headless --path godot --script res://tests/integration/run_local_debug_smoke.gd
.\scripts\verify\check-multiplayer.ps1
.\scripts\verify\check-room.ps1
.\scripts\verify\check-export-isolation.ps1
```

- [本机整局](tests/integration/run_local_journey_smoke.gd)通过主场景和客户端逐手核对房主、操作者与两席视图。默认只检查棋盘，`--journeys` 追加 12 局、重开和新局移动骰。
- [多人模拟](tests/integration/run_multiplayer_sim.gd)使用 [GDScript 决策器](tests/support/journey_policy.gd)驱动 2、3、4 席各两局，对比规则状态、各席的公开手牌和未揭晓的战斗选择，验证 27 个常规阶段的超时决策、全员名次与房间释放。仅离线触发的等待回座由[房间目录用例](tests/unit/test_room_registry.gd)覆盖。报告 `simulation.json` 中的 `rewards` 按阶段统计选牌、跳过、品质、装备掉落、手牌整理与卖牌收入。给 `check-multiplayer.ps1` 加 `-Capture` 可保存交易双方与旁观者的画面。将输出目录传给 `check-room.ps1 -ReplayDirectory <目录>` 会并行回放 2、3、4 席各一局，各自使用独立端口。
- [房间服检查](../scripts/verify/check-room.ps1)自动选择本机端口，验证五客户端双房间、断线重连、双进程开局和真实 30 秒超时。可指定已解压的 `-ClientPack` 和 `-ServerExe`。详见[联机复测](../docs/guides/server-and-deploy.md)。
- [本机调试](tests/integration/run_local_debug_smoke.gd)检查 F3 调试面板。[Windows 导出检查](../scripts/verify/check-export-isolation.ps1)使用匹配引擎的导出模板，验证 Debug 功能与 Release 隔离。
