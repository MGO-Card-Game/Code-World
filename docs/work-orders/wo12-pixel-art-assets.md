# WO12 工单 · 正式像素美术资产生成与接入

**阶段一、二已验收，阶段三、四待执行** · Godot 4.7.2 · 代码差异基线 `44b66ca` · 阶段一 `39eac91` · 阶段二 `cd4fb76`

WO11 完成了战斗界面的布局、层次与攻守表达，但游戏内绝大部分贴图仍是 `12×12` / `16×16` 的早期占位图：21 种敌人中只有史莱姆和山匪头目有专属图，其余 17 种普通/精英怪全用骷髅 `skull.png` 顶替，霜牙巨兽与峰顶巨龙用皇冠 `crown.png` 顶替；3 个区域共用一张大厅背景；旅者战斗立绘把 `16×16` 放大 10 倍，与 `480×270` 背景（放大 2 倍）存在明显混合像素密度（mixels）。

本工单授权执行方调用生图模型（`image_gen`），以现有大厅素材为风格基准，分阶段生成、后处理并接入**正式像素立绘、三区域战斗背景和高频状态/类别图标**，统一全屏像素密度并消除骷髅/皇冠顶替。

## 约束（必须遵守）

- **允许调用生图模型，禁止引入第三方版权图。** 所有新增贴图由生图模型结合本仓库既有风格图原创生成，再经本工单的后处理脚本整理为严格像素图，严禁从外部网站抓取素材。
- **只改美术资源、后处理脚本与 Godot 客户端表现层。** 不改 TypeScript 规则（`src/game/`）、联机协议、`server/`、`godot/scripts/rules/`，也不改 `content_catalog.json`、`rules_data.json`。WO10 规则对齐与 WO11 演出时序不得受影响。
- **完美像素与统一像素密度（核心硬约束）：**
  - 画布基准为 `960×540`，**1 美术像素 = 2×2 画布像素**（与 `ui_theme.gd` 的 `UNIT = 2` 及 `summit-camp.png` 的 `480×270` 一致）。
  - 战斗背景原生尺寸固定为 **`480×270`**；战斗立绘原生尺寸固定为 **`80×80`**（首领可用 `80×80` 或 `96×96`，确保 `960×540` 画布下按 `2×` 整数放大后落在 `160×160` 附近，棋盘中央首领牌按 `1×` 完整显示）。
  - 所有导入贴图必须为**纯正硬边像素图**：严禁残留平滑抗锯齿、半透明脏边（透明角色/图标的 Alpha 必须严格二值化：非 `0` 即 `255`）、水印、棋盘格假透明底或多余文字。
  - **保留小尺寸棋子与基础小图标路径不变。** 不要用 `80×80` 直接覆盖 `godot/assets/sprites/hero.png`、`slime.png`、`bandit.png`（棋盘 16px 棋子、玩家栏头像、大厅小史莱姆仍依赖它们）。新资产按目录分层存放。
- **每阶段必须目视核对。** 每生成完一批资产，必须生成一张预览合图（contact sheet）并在实机截图下亲自调用看图工具检查画风一致性、朝向、脚底站位、光圈贴合度与可读性；明显崩坏、风格跑偏或边缘发虚的素材必须重生成或修图，不可凑合入库。
- **分阶段单独提交。** 每个阶段单独提交（沿用 `art:` / `feat(ui):` 风格），且提交前必须通过 Godot 无界面回归测试（0 错误、0 孤儿节点，检查总数只增不减）。

## 美术风格基准与技术规范

生成时务必将以下两张既有素材作为视觉参考（`referenced_image_paths`），保持同一套 16-bit 奇幻像素画风：

| 参考资产 | 路径 | 约束作用 |
|---|---|---|
| 营地远景 | [summit-camp.png](../../godot/assets/lobby/summit-camp.png)（`480×270`） | 锁定场景笔触、暗紫暮色基调、冷暖对比、松林与岩层画法 |
| 四席旅者 | [camp-travelers.png](../../godot/assets/lobby/camp-travelers.png)（`168×42`） | 锁定角色头身比、兜帽斗篷造型、深墨描边（`#0d0914`）与像素明暗层次 |

### 统一制作规范

1. **目录与命名**
   - 区域战斗背景：`godot/assets/battle/backgrounds/<region_id>.png`（`foothill.png`、`mountainside.png`、`summit.png`）
   - 旅者战斗立绘：`godot/assets/battle/travelers/seat_<0..3>.png`（对应 `ui_theme.gd` 的 4 个 `SEAT_COLORS`）
   - 敌人与首领战斗立绘：`godot/assets/battle/enemies/<enemy_id>.png`（文件名与 `content_catalog.json` 中的 `enemy_id` 完全一致，共 21 张）
   - 专属状态/词条/类别图标：`godot/assets/icons/<name>.png`
   - 验收预览合图与实机截图：`docs/work-orders/reference/wo12/`（不进入游戏加载）
2. **朝向与站位基线**
   - **旅者立绘默认面朝右**（站左侧 `side_a`）；PvP 中处于右侧 `side_b` 时由代码对贴图做整像素水平翻转（`flip_h` 或翻转 `Image`，不缩放/不旋转控件）。
   - **敌人与首领立绘默认面朝左**（站右侧 `side_b`，朝向左侧玩家）。
   - **脚底对齐**：所有地面角色与敌人脚底（主体最底端像素）统一落在 `80×80` 画布的第 `76–78` 行附近且水平居中，保证站立在 `battle_combatant.gd` 的深色脚底阴影和金色光圈正中，既不浮空也不压出底部。飞行单位（`caveBats`、`frostWraith`、`thunderEagle`、`thunderRoc`、`watcherWyvern`）主体底部留 `8–14px` 悬空余量，方便阴影与光圈自然落在正下方。
3. **像素化后处理规范**
   - 生图模型输出的原始高分辨率图不可直接塞进 `godot/assets/`。
   - 在 `scripts/` 下编写可复用的后处理脚本（如 `scripts/pixelize_asset.py` 或 Node / Godot `Image` 命令行脚本，按本机已有环境择优实现），至少支持：
     - 透明角色/图标：裁去多余透明边 → 按目标内框等比缩放（支持中心对齐或脚底对齐）→ 最近邻/块众数降采样到目标像素尺寸（`80×80` / `96×96` / `16×16` / `24×24`）→ Alpha 二值化（阈值清除半透明毛边，剔除残留孤立单像素噪点）→ 可选补齐 1px `#0d0914` 外轮廓。
     - 场景背景：按 16:9 居中裁切并像素化采样到 `480×270`，适度控饱和与亮度，确保前景地面带（高度 `60%–78%`）干净平整、不抢角色主体。
   - 后处理脚本需自带校验模式（输出每张图的尺寸、是否含半透明像素、透明边距与脚底行号），便于回归核查。

## 阶段一 · 像素后处理管线、旅者立绘（4 张）、三区域背景（3 张）与史莱姆样板（1 张）

本阶段先跑通全链路并用种子 108 实机确认画风与像素密度，再批量铺开其余怪物。

**1. 后处理与校验脚本。**
- 在 `scripts/` 新增像素化与质检脚本，支持单张处理、批量校验与拼出预览合图（contact sheet）。

**2. 4 席位旅者战斗立绘（`80×80`，面朝右）。**
- 严格延续 [camp-travelers.png](../../godot/assets/lobby/camp-travelers.png) 的 4 位兜帽旅者造型，配手持剑/短杖的战斗站姿：
  - `seat_0.png`：暖红斗篷（`#ff7a4d`）
  - `seat_1.png`：苍蓝斗篷（`#55bde8`）
  - `seat_2.png`：松绿斗篷（`#8fc58a`）
  - `seat_3.png`：暮紫斗篷（`#c89bff`）
- 在 `pixel_sprites.gd` 新增 `battle_traveler(color: Color, size: int, flip := false)`：按玩家识别色匹配对应 `seat_<0..3>.png`（未知颜色回退按色相重染色或 `seat_0`），并在 `battle_panel.gd` 中让 `side_a` 与 PvP 的 `side_b`（`flip = true`）使用该接口。

**3. 3 张区域战斗背景（`480×270`）。**
- `foothill.png`（山脚荒径）：黄昏松林山道与青绿草坡，远景见暮色山脊，氛围承接 `summit-camp.png` 但去掉帐篷与篝火。
- `mountainside.png`（云雾山腰）：暮蓝峭壁石径与低垂冷雾、松柏与积雪岩台，呼应 `REGION_PALETTES.mountainside`。
- `summit.png`（雷鸣峰顶）：紫夜高耸雪峰、裂岩高台与远处暗紫雷云，呼应 `REGION_PALETTES.summit`。
- 画面结构要求：地平线落在画面高度约 `58%–62%`，下方留出清晰平整的站立平台（`62%–78%`），远景与地面对比度克制，让角色与头顶血条、中央对决数字一眼跳出。
- 修改 `battle_scenery.gd` 与 `battle_panel.gd`：按当前战斗所在 `tile.region`（或首领对应的区域：`banditChief → foothill`、`frostFang → mountainside`、`dragon → summit`）动态加载对应区域背景；背景绘制仍保留底部手牌区的暗色渐变托底和整体适度压暗（不盖过角色）。

**4. 史莱姆正式战斗立绘样板（`godot/assets/battle/enemies/slime.png`，`80×80`，面朝左）。**
- 生成半透明感果冻绿像素史莱姆（深墨描边、内部高光与清晰轮廓，在草地上能一眼分离），在 `pixel_sprites.gd` 新增 `battle_enemy(enemy_id: String, size: int)`，优先加载 `res://assets/battle/enemies/<enemy_id>.png`，缺失时回退现有逻辑。

**验收。**
- 生成阶段一合图存至 `docs/work-orders/reference/wo12/stage1-sheet.png` 并目视核对。
- 用种子 108 跑桌面回放（`run_presentation_smoke.gd`），保存 `docs/work-orders/reference/wo12/stage1-seed108.png`，核对：① 旅者、史莱姆与背景像素颗粒完全统一（均为 2×）；② 旅者与史莱姆脚底精准落在阴影与金色光圈中心；③ 960×540 / 1280×720 / 1920×1080 下无裁切或遮挡。
- 通过 `run_tests.gd`（新增背景区域切换、PvP 右侧翻转和战斗立绘加载用例）。

## 阶段二 · 3 位首领与 7 位精英怪战斗立绘（10 张）

全部分辨率统一为 `80×80`（3 位首领如需要更有压迫感，可统一用 `96×96` 并在 `battle_panel.gd` 与 `mountain_board.gd` 核对边界），均面朝左。

### 3 位首领（同时接入棋盘中央首领牌）

| ID | 中文名 | 所在区域 | 视觉特征参考 |
|---|---|---|---|
| `banditChief` | 山匪头目 | `foothill` | 披暗红破斗篷的魁梧山贼首领，持重型弯刀/阔斧、眼罩或疤痕 |
| `frostFang` | 霜牙巨兽 | `mountainside` | 冰蓝色巨型雪原剑齿魔狼/冰兽，背脊与獠牙覆盖冰晶与霜气 |
| `dragon` | 峰顶巨龙 | `summit` | 暗黑紫金鳞甲的高山雷龙，双翼张开、翼膜带电弧与暗金纹路 |

- 更新 `pixel_sprites.gd` 的 `boss(enemy_id, size)`，让棋盘中央首领牌（[mountain_board.gd](../../godot/scripts/ui/mountain_board.gd#L432)）与首领战共用这 3 张正式首领立绘。

### 7 位精英怪

| ID | 中文名 | 出现区域 | 视觉特征参考 |
|---|---|---|---|
| `razorbackAlpha` | 刃脊头狼 | `foothill` | 体型健硕的深灰头狼，背脊竖起锋利骨刃/钢刺，猩红双目 |
| `mireHexer` | 腐沼巫兽 | `foothill` / `mountainside` | 披苔藓破布的佝偻沼泽邪兽，持滴落毒液的骨杖与诡异面具 |
| `cliffOgre` | 断崖巨魔 | `mountainside` | 灰褐岩石皮肤的独角/獠牙巨魔，扛巨石棒槌，体态厚重 |
| `frostWraith` | 霜幕怨灵 | `mountainside` / `summit` | 悬浮半空的冰蓝幽灵，披破损寒霜斗篷，提冰晶幽灯（悬空留脚底空隙） |
| `watcherWyvern` | 看守者飞龙 | `summit` | 盘旋悬停的深青双足飞龙，利爪前探，长尾带骨刺（悬空） |
| `thunderRoc` | 撼雷鹏 | `summit` | 展翅悬空的巨型雷电猛禽，深蓝羽翼边缘跃动金白电光（悬空） |
| `obsidianSentinel` | 黑曜镇守者 | `summit` | 黑曜石与紫金符文构成的巨型武装魔像，持符文大盾与重刃 |

**验收。**
- 拼出阶段二 10 张合图（`docs/work-orders/reference/wo12/stage2-sheet.png`）并目视核对风格、尺寸、Alpha 与朝向。
- 实机核对三区域棋盘首领牌与至少 1 场首领战画面（`docs/work-orders/reference/wo12/stage2-bosses.png`）。
- 通过 `run_tests.gd`。

## 阶段三 · 剩余 10 种普通怪战斗立绘（补齐全部 21/21 敌人）

全部 `80×80`、面朝左，画风与前两阶段严格一致：

| ID | 中文名 | 出现区域 | 视觉特征参考 |
|---|---|---|---|
| `wolf` | 山狼 | 全区域 | 精悍的棕灰野狼，低伏扑击姿态（体型明显小于 `razorbackAlpha`） |
| `caveBats` | 岩穴蝠群 | `foothill` | 2–3 只紫黑洞穴蝙蝠组成的集群，高低错落悬空（悬空） |
| `thornbackBoar` | 荆背野猪 | `foothill` / `mountainside` | 粗壮深褐野猪，背部生满暗绿荆棘与尖刺，獠牙外露 |
| `bioSlug` | 生化蛞蝓 | 全区域 | 荧绿与暗紫斑纹的粘液巨蛞蝓，触角发光、体表有气泡 |
| `golem` | 石像守卫 | `mountainside` / `summit` | 青灰岩块拼成的古朴魔像，胸口镶嵌淡蓝符文石（较 `obsidianSentinel` 朴素） |
| `mistSpider` | 雾毒蜘蛛 | `mountainside` / `summit` | 幽紫灰长腿山蜘蛛，腹部有青绿毒斑与多只亮眼 |
| `thunderEagle` | 雷羽鹰 | `mountainside` / `summit` | 展翅俯冲的灰金猛禽，羽尖带细碎电花（悬空，体型小于 `thunderRoc`） |
| `ragingBear` | 愤怒的熊 | `mountainside` / `summit` | 人立咆哮的棕黑巨熊，双掌前挥、气势凶猛 |
| `iceShellLizard` | 冰壳蜥 | `summit` | 伏地蜥蜴怪，背部与尾巴覆盖厚重冰蓝色棱镜甲壳 |
| `uncannyFlesh` | 诡异肉块 | `summit` | 暗红紫畸形团块怪物，表面有不规则裂口与幽黄眼珠（高血量肉盾感） |

**验收。**
- 拼出全量 21 敌人总览合图（`docs/work-orders/reference/wo12/stage3-all-enemies.png`）并目视核对，确保没有重复雷同、边缘毛刺或像素颗粒不统一。
- 在无界面测试中新增全覆盖断言：遍历 `content_catalog.json` 的全部 21 个 `enemies` 键，验证 `battle_enemy(enemy_id, 160)` 均命中独立资源文件而非回退 `skull` / `crown`。
- 通过 `run_tests.gd` 与 `run_presentation_smoke.gd`。

## 阶段四 · 精英词条、战斗状态与卡类高频图标

补齐战斗界面和战利品弹层中最常重复出现的通用图标，消除词条全用 `star`、鞋履/饰品全用 `sword` 的问题。

**1. 精英词条与战斗状态图标（`16×16`，存放 `godot/assets/icons/`）。**
- 7 个精英词条：`affix_agile`（迅羽/疾风）、`affix_cornered`（裂心怒焰）、`affix_frenzied`（赤红狂刃）、`affix_honed`（寒光利锋）、`affix_ironclad`（重铁甲片）、`affix_venomous`（毒液滴瓶）、`affix_vigorous`（翠绿生机心）。
- 2 个战斗状态：`status_frost`（冰晶雪花，替代 `drop`）、`status_disintegrate`（裂解沙漏/裂纹，替代 `skull`）。
- 接入 `battle_panel.gd` 第 418–426 行，为每个词条与状态匹配独立图标（找不到时回退现有图标）。

**2. 装备与卷轴大类图标（`24×24`，存放 `godot/assets/icons/`）。**
- 装备 4 大类：`eq_weapon`（长剑）、`eq_armor`（胸甲/圆盾）、`eq_shoes`（旅靴）、`eq_accessory`（护符/戒指）。
- 卷轴 4 大类：`scroll_attack`（赤焰战卷）、`scroll_defense`（苍蓝盾卷）、`scroll_utility`（金纹秘卷）、`scroll_heal`（翠绿疗卷）。
- 接入 `pve_loot_cards.gd`（修正鞋履与饰品不再复用 `sword`）与 `scroll_card.gd`（手牌 24px 完整卡面使用清晰大类图标，12px 窄条按需保留 12px 简图或 1× 显示）。

**验收。**
- 生成阶段四图标合图（`docs/work-orders/reference/wo12/stage4-icons.png`）并目视核对在 1× 与 2× 下的清晰度。
- 新增无界面测试断言：7 个精英词条均有独立图标映射，装备 4 类与卷轴 4 类在战利品卡中映射到各自类别图标。
- 通过 `run_tests.gd`、`run_ws_smoke.gd`、`run_solo_debug_smoke.gd` 及 `run_presentation_smoke.gd`（有声与 `--muted`）。

## 不在本工单范围（留待后续 WO13）

- 52 种卷轴的逐张独立卡画、69 件装备的逐件独立图标、9 种赐福与 21 个地图事件的逐张独立插图（数量达 150+ 张，单开内容美术工单分批推进更稳妥）。
- 角色与敌人的多帧待机/攻击/受击/倒下逐帧动画（当前沿用 WO11 整像素位移、白闪、下沉与闪烁演出）。
- 棋盘地块贴图重绘与商店/赌场/交易界面重设计。

## 完成标准与交付

| 项目 | 要求 |
|---|---|
| 像素质量校验 | 所有新增 PNG 通过后处理脚本校验：尺寸精准（背景 `480×270`、立绘 `80×80` 或首领 `96×96`、图标 `16×16` / `24×24`），透明贴图半透明像素数为 0，目视合图无崩坏。 |
| 自动回归 | `godot --headless --path godot --script res://tests/run_tests.gd` 全部通过，运行时错误和孤儿节点均为 0，测试总数只增不减。 |
| 联机与桌面回放 | `run_ws_smoke.gd`、`run_solo_debug_smoke.gd` 通过；`run_presentation_smoke.gd` 有声和 `--muted` 通过（如遇 Intel Arc OpenGL 退出异常，用 `--rendering-driver opengl3_angle` 复核）。 |
| 规则不受影响 | `git diff 44b66ca --stat` 中不出现 `src/game/`、`server/`、`godot/scripts/rules/` 和两个 JSON 数据文件；`npm.cmd test` 通过（注意本机 CRLF 核对方式同 WO11）。 |
| 文档与截图 | 在 `docs/work-orders/reference/wo12/` 保存各阶段预览合图与实机截图；更新 [godot/README.md](../../godot/README.md) 的「画面与素材」说明新增原创像素资产与后处理管线；在 [godot-migration.md](../godot-migration.md) 加入 WO12；在本文件末尾补齐「验收记录」并更新文首状态为「已实现」。 |

## 验收记录

### 阶段一 · 2026-12-11

实现提交 `39eac91`。内置 ImageGen 的每次生成均引用营地远景与四席旅者原图，共交付 4 张旅者、1 张史莱姆和 3 张区域背景。原图留在游戏目录外，最终 PNG 经后处理入库。[生成提示词](reference/wo12/stage1-prompts.json) · [八张资产合图](reference/wo12/stage1-sheet.png)

| 验收项 | 结果 |
|---|---|
| 像素与 Alpha | 5 张立绘均为 80×80，第 77 行落脚，透明底边 2px，半透明像素和孤立噪点均为 0。逐像素核对外轮廓为 `#0d0914`。3 张区域背景均为全不透明的 480×270，平台边缘对齐画面高度的 60%。 |
| 实机目视 | 已逐张查看合图和种子 108 的三种逻辑画布。旅者朝右、史莱姆朝左，换攻时金圈与脚底阴影居中。名字、血条、骰面和对决数字清晰可见。三种尺寸均抽查山景色块的 2×2 画布像素网格，并修正了宽画布重复月亮及前景草丛的问题。[960×540](reference/wo12/stage1-seed108.png) · [1280×720](reference/wo12/stage1-seed108-1280x720.png) · [1920×1080](reference/wo12/stage1-seed108-1920x1080.png) |
| 回归与冒烟 | Windows，Godot 4.7.2。无界面回归 1,144 项全部通过，较 WO11 增加 14 项，覆盖区域和首领背景、四席贴图、史莱姆原生朝向、PvP 翻转及缺图回退。双客户端、单人双席联机冒烟均通过。ANGLE 桌面有声与静音回放均通过种子 108 和 175。各次均为 0 运行时错误、0 孤儿节点。 |
| 规则与数据 | 相对 `44b66ca` 核对规则目录、服务端、两份 JSON 数据及事件队列，差异为空。工作区直接运行 `npm.cmd test`，62 个文件、699 项全部通过。 |

### 阶段二 · 2026-12-12

实现提交 `cd4fb76`。新增 3 位首领与 7 种精英怪，正式战斗立绘已覆盖 11/21 种敌人。内置 ImageGen 的每次生成均引用营地远景、四席旅者和阶段一苍蓝旅者样板。看守者飞龙重生为双足侧姿。调色保留了头狼的红眼、巫兽杖上的毒滴与怨灵手里的冰灯。[十张立绘合图](reference/wo12/stage2-sheet.png) · [生成提示词与处理参数](reference/wo12/stage2-prompts.json)

按实机反馈将双方姓名、HP 条、数值和状态移到脚下光圈下方。首领原图采用 96×96，棋盘牌以 1× 完整显示，战斗以 2× 显示。旅者和精英原图保持 80×80。以 960×540 画布上的可见轮廓计，霜牙巨兽由 98px 高增至 186px，峰顶巨龙由 124px 增至 170px，黑曜镇守者由 124px 增至 154px。[同场景调整前后对照](reference/wo12/stage2-scale.png)

| 验收项 | 结果 |
|---|---|
| 像素质量 | 10 张新增 PNG 均朝左，半透明像素和孤立噪点均为 0，外轮廓逐像素核对为 `#0d0914`。首领落脚在第 93 行，地面精英在第 77 行，三种悬空精英在第 68 行，距底边 11px。 |
| 棋盘与战斗 | 在本机双席切换三区域棋盘页签。随后从种子 108 开局，按 WO10 的双席策略顺序向 Godot 房主提交 1,519 个合法操作，截取每种新敌人首次进入战斗的画面。山匪头目、霜牙巨兽、峰顶巨龙分别出现在第 29、98、217 回合。实机核对了三位首领在 960×540、1280×720、1920×1080 下的立绘、脚下血条与手牌边界。[三区域棋盘与首领战](reference/wo12/stage2-bosses.png) · [七种精英实机截图](reference/wo12/stage2-elites.png) |
| 回归与冒烟 | Godot 4.7.2 无界面回归 1,176 项全部通过，比阶段一增加 32 项。双客户端和单人双席联机冒烟通过。ANGLE 桌面回放的有声与静音模式均通过种子 108、175。以上运行及十场新敌人实机采集均为 0 运行时错误、0 孤儿节点。 |
| 规则与数据 | 相对 `44b66ca` 核对规则目录、服务端、事件队列与两份 JSON 数据文件，差异为空。`npm.cmd test` 通过 62 个文件、699 项测试。 |

### 阶段二补充 · 开场亮名与看守者飞龙取景 · 2026-12-12

种子 108 的峰顶巨龙战中，开场先在旅者和巨龙上方显示双方名称，先攻落定后停留 1 秒并用 0.3 秒淡出。顶部 12 号对阵文字与先攻提示各占一行。脚下常驻行在这场战斗中宽 176px，以各自脚底为中心。已查看同场调整前、开场、可选两张手牌和中央显示 `15 » 12` 的四帧。三种逻辑画布均检查了首领名牌、中央对决与手牌的边界。[峰顶巨龙实机对照](reference/wo12/stage2-names.png)

同一张飞龙原稿按旧参数可逐像素复现旧立绘。将水平对齐点从爪尖移到完整轮廓中心后，80×80 贴图内的主体从 65×49 增至 78×58，实机从 130×98 增至 156×116。种子 108 同场前后对照中，两版立绘的绘制位置与 2× 倍率一致。核对了翼尖、尾刺、11px 原图悬空余量、深墨描边与二值 Alpha。[飞龙同倍率实机对照](reference/wo12/stage2-wyvern-fit.png) · [七种精英实机截图](reference/wo12/stage2-elites.png) · [十张立绘合图](reference/wo12/stage2-sheet.png)

Godot 4.7.2 无界面回归 1,216 项全部通过，较阶段二增加 40 项，覆盖自然淡出、跳过、切席、重复广播、观战、键盘聚焦和血条边界。双客户端与单人双席联机冒烟通过，ANGLE 桌面有声和静音回放均通过种子 108、175。上述运行及十场战斗实机采集均为 0 运行时错误、0 孤儿节点。`npm.cmd test` 通过 62 个文件、699 项测试。
