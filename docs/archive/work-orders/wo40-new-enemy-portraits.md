# WO40 · 新增怪物立绘：八种新敌人与龙骑士二阶段

**2026-12-26 · 已完成 9/9 张。** 本单为 [WO42](wo42-new-enemies.md) 的 8 种新敌人与龙骑士二阶段提供 Godot 本机与联机共用的战斗立绘。

[工单索引](../../godot-migration.md) · [WO42 敌人规则与数据需求](wo42-new-enemies.md) · [怪物图鉴](../../guides/monster-bestiary.md) · [内容扩展约定](../../guides/content-extension.md) · [既有像素立绘规范](wo12-pixel-art-assets.md) · [立绘参数表](../../../scripts/art/enemy_art_specs.json) · [像素后处理脚本](../../../scripts/art/pixelize_asset.py) · [敌人立绘目录](../../../godot/assets/battle/enemies/)

## 两批实机验收

| 已接入 | 原画 | 战斗 | 敌情 | 构图与像素处理 |
|---|---|---|---|---|
| 镰鼬 | [88×72](../../../godot/assets/battle/enemies/kamaitachi.png) | [山脚](../../work-orders/reference/wo40/kamaitachi.png) | [疾风刃](../../work-orders/reference/wo40/kamaitachi-enemy.png) | 银白鼬身、镰爪与翠绿风弧。前爪探到最下方，按全身轮廓居中，避免按爪尖对齐使主体缩小。 |
| 冰冻食人魔 | [96×96](../../../godot/assets/battle/enemies/frostOgre.png) | [山腰](../../work-orders/reference/wo40/frostOgre.png) | [冻伤](../../work-orders/reference/wo40/frostOgre-enemy.png) | 白鬃、蓝色冰晶肩甲和巨拳，按双脚居中。 |
| 丧尸武士 | [96×96](../../../godot/assets/battle/enemies/zombieSamurai.png) | [峰顶](../../work-orders/reference/wo40/zombieSamurai.png) | [亡者连斩](../../work-orders/reference/wo40/zombieSamurai-enemy.png) | 破损朱甲、骷髅、青绿鬼火与双刀，按双脚居中。 |
| 山贼喽啰 | [80×80](../../../godot/assets/battle/enemies/banditLackey.png) | [山脚](../../work-orders/reference/wo40/banditLackey.png) | [顺手牵羊](../../work-orders/reference/wo40/banditLackey-enemy.png) | 红头巾、短刀和钱袋，低身前倾。 |
| 冬眠的熊 | [88×84](../../../godot/assets/battle/enemies/hibernatingBear.png) | [山腰](../../work-orders/reference/wo40/hibernatingBear.png) | [冬眠](../../work-orders/reference/wo40/hibernatingBear-enemy.png) | 灰白毛皮，伏地抬头，前掌着地，苏醒后沿用同图。 |
| 鸡蛇兽 | [96×88](../../../godot/assets/battle/enemies/cockatrice.png) | [山腰](../../work-orders/reference/wo40/cockatrice.png) | [石化凝视](../../work-orders/reference/wo40/cockatrice-enemy.png) | 红冠金眼、绿鳞蛇尾，双足落地。 |
| 滚动的巨石 | [88×80](../../../godot/assets/battle/enemies/rollingBoulder.png) | [峰顶](../../work-orders/reference/wo40/rollingBoulder.png) | [势不可挡](../../work-orders/reference/wo40/rollingBoulder-enemy.png) | 球形玄岩、熔橙裂纹与尾随的石屑。 |
| 飞龙骑兵 | [112×96](../../../godot/assets/battle/enemies/wyvernRider.png) | [峰顶](../../work-orders/reference/wo40/wyvernRider.png) | [龙血觉醒](../../work-orders/reference/wo40/wyvernRider-enemy.png) | 骑手持枪俯冲，紫色飞龙横向伸展。 |
| 龙骑士 | [112×104](../../../godot/assets/battle/enemies/dragonKnight.png) | [复活后](../../work-orders/reference/wo40/dragonKnight.png) | [巨龙打击](../../work-orders/reference/wo40/dragonKnight-enemy.png) | 保留金角头盔、红围巾和长枪，改为独立展翼悬浮。 |

用内置图像生成工具分别生成透明底、朝左的 16-bit 奇幻像素角色。九张均经 `pixelize_asset.py sprite` 的 `--enemy <ID> --outline --preserve-accents` 处理，保留二值透明、深墨轮廓。地面怪下边距 2px，飞龙骑兵与龙骑士居中悬空 11px。原图按 [规格表](../../../scripts/art/enemy_art_specs.json) 导入，Godot 使用无损纹理。

- [x] [31 张敌人立绘对照](../../work-orders/reference/wo40/lineup.png)通过像素校验。新图均已生成 `.png.import`，测试核对原生尺寸、二值透明、独立贴图、基线和 2× 最近邻显示。
- [x] 在 960×540 和 1920×1080 窗口检查战斗与敌情。立绘、血条和能力说明均完整可见。
- [x] [战斗演出测试](../../../godot/tests/ui/test_battle_presentation.gd)覆盖换形前后、同轮连续击倒两阶段和回座。实机验证卷轴击倒飞龙骑兵后，血条从 0/30 切换为龙骑士的 25/25，普通攻击再扣 2 点。

## 1. 需求范围

为 WO42 的八种新敌人补齐可独立识别的**原创战斗立绘**，共 **9 张**：

- 七种单形态敌人各 1 张：丧尸武士、鸡蛇兽、滚动的巨石、山贼喽啰、镰鼬、冰冻食人魔、冬眠的熊。
- 飞龙骑兵是两阶段敌人，需要 **2 张可明显区分的立绘**：一阶段「飞龙骑兵」1 张；进入二阶段更名为「**龙骑士**」后的独立立绘 1 张。二者共用同一敌人 ID、同一场战斗，不拆成两个敌人或两份奖励。

不要求新增逐帧动画、技能特效、地图棋子、独立技能图标或巨兽战场背景；立绘沿用现有静态像素 PNG 的接入方式。文件名与 WO42 的正式 ID 和形态一致。

## 2. 逐张立绘清单

以下「画面方向」用于锁定角色辨识度，不改变 WO42 的规则、数值或特性。

| 文件（`godot/assets/battle/enemies/` 下） | 对应敌人／形态 | 出没区域 | 画面方向建议 | 原生画布 |
|---|---|---|---|---:|
| `zombieSamurai.png` | 丧尸武士（精英） | 三层峰顶 | 披着破损具足或兜帽的丧尸武士，持残刀面朝左；腐朽躯体和不死感要明确，与山贼头目、黑曜镇守者区分 | 96×96 |
| `cockatrice.png` | 鸡蛇兽（精英） | 二层山腰、三层峰顶 | 公鸡头与爬行鳞甲躯体结合的怪鸟／蛇尾兽，喙、爪或石化感眼部特征突出；与现有雷羽鹰、撼雷鹏、看守者飞龙在轮廓上区分 | 96×88 |
| `rollingBoulder.png` | 滚动的巨石（精英） | 三层峰顶 | 带生命感的巨岩或滚石怪，表面有岩屑、裂纹或符文般的结构，体现沉重与滚动；不能画成现有石像守卫的简单改色 | 88×80 |
| `wyvernRider.png` | 飞龙骑兵·一阶段（精英） | 三层峰顶 | 骑手与飞龙共同构成完整剪影，飞行或俯冲、面朝左；与现有看守者飞龙共享同一题材，但要让「有骑手」一眼可辨 | 112×96，悬浮底部留空 8～14px |
| `dragonKnight.png` | 龙骑士·飞龙骑兵二阶段（精英） | 三层峰顶 | 同一骑手／龙在二阶段升华后的龙骑士形态：更厚重的龙纹甲、展开的翼或更强的气势，必须与一阶段立绘明显不同且保持角色连续感；仍面朝左 | 112×104，悬浮底部留空 8～14px |
| `banditLackey.png` | 山贼喽啰（漫游怪） | 一层山脚 | 体型较小的山贼杂兵，破旧皮甲、短刃或棍棒，动作畏缩但带攻击性；与山贼头目统一阵营色系，轮廓和装备明显低阶 | 80×80 |
| `kamaitachi.png` | 镰鼬（漫游怪） | 一层山脚 | 鼬科身体配镰刀般前爪的小型疾风妖兽，前扑或旋风姿态、面朝左，非人形剪影 | 88×72 |
| `frostOgre.png` | 冰冻食人魔（漫游怪） | 二层山腰 | 覆霜、挂冰晶的食人魔，寒蓝白主色，厚重躯体与冻伤细节；不能只是断崖巨魔换色 | 96×96 |
| `hibernatingBear.png` | 冬眠的熊（漫游怪） | 二层山腰 | 蜷卧或睡眼惺忪、带呼气寒雾的熊，仍要能看清头脸、爪与熊的剪影；与愤怒的熊区分。本单只要求一张通用立绘，不包含醒来后的额外变体 | 88×84 |

「原生画布」用于让 9 张图与既有单怪体型规格保持同一档位；可以按实际构图微调宽高，但须保持原生的整数像素尺寸并记录到 `scripts/art/enemy_art_specs.json`。龙骑士二阶段的文件名在实施时可按 WO42 的最终 ID 约定调整，但必须与一阶段分开映射，并在战斗、敌情与图鉴中正确显示龙骑士的名称与图片。

## 3. 美术与技术规范

- **原创与版权**：所有新增立绘须结合仓库现有角色风格原创生成或绘制，可参考 WO12 的 16-bit 奇幻像素方向与现有 22 张敌人立绘；不得使用第三方版权图片、外部素材抓取或水印。生成后须经 `scripts/art/pixelize_asset.py` 的像素后处理流程，不直接把高分辨率原图放入游戏目录。
- **统一像素密度**：沿用 `Palette.UNIT` 的 2× 整数显示和既有敌人原生像素规格；禁止非整数缩放、模糊抗锯齿或平滑滤镜。输出为清晰硬边的 RGBA PNG，透明像素的 Alpha 必须二值化为 0 或 255，不得有半透明毛边。
- **朝向与轮廓**：敌人立绘统一**面朝左**（站战斗右侧，面向左侧玩家）；外轮廓保留深墨描边与清晰剪影，在 960×540 基准下以 2× 放大后仍能快速辨认。每张图的主色和轮廓不得与既有敌人混淆，新增角色之间也要可区分。
- **脚底／悬浮对齐**：地面敌人主体底部按现有规范落在画布底边上方约 2px（`height − 3` 行），主体脚部水平居中；`wyvernRider`、`dragonKnight` 作为飞行立绘，主体底部留 8～14px 悬空余量，阴影与光圈不随整张画布宽度无限拉伸。巨石按地面滚动单位处理；具体 `bottom_margin` / `align` 可逐只写入 `enemy_art_specs.json`。
- **命名与映射**：每张立绘使用独立文件，不覆盖任何现有 22 张敌人图。文件名、敌人 ID、阶段映射、`enemy_art_specs.json` 配置和运行时读取必须一致；若 WO42 采用不同正式 ID，应同步修改本文文件名与配置，而不是留下孤立资源。
- **风格一致性**：提交前将 9 张新图与现有敌人立绘并排生成对照合图，检查像素颗粒、描边粗细、明暗层次、体型档位与背景对比度；不得出现风格割裂、素材拉伸、明显锯齿脏边、文字或棋盘格假透明底。

## 4. 接入与验收

- [x] 在 `godot/assets/battle/enemies/` 下接入 9 张正式 PNG，文件名与映射符合本单或 WO42 最终 ID；为每张图补齐 Godot 导入生成的 `.import`，并在 `scripts/art/enemy_art_specs.json` 登记画布、主体尺寸与悬浮参数。
- [x] 8 个新敌人基础立绘均能在战斗面板、敌情／图鉴与测试中按 ID 加载；飞龙骑兵一阶段显示 `wyvernRider.png` 和名称「飞龙骑兵」，进入二阶段时同步切换为 `dragonKnight.png` 和名称「龙骑士」，不能仍显示一阶段图片或名字；二阶段再死亡不误切回一阶段。
- [x] 立绘满足硬边像素、二值 Alpha、面朝左、原生整数尺寸、脚底／悬浮基线要求；用现有后处理脚本的校验模式检查，并生成 `docs/work-orders/reference/wo40/` 下的并排对照图与至少一张实机截图，人工目视确认风格、轮廓、朝向和站位。
- [x] 更新立绘加载／美术完整性测试：新增 9 张图像均可加载、尺寸与配置一致、Alpha 与无重复图检查通过；区分 30 个敌人与 31 张立绘，补充龙骑士二阶段切换测试。
- [x] 在 960×540 基准及现有放大尺寸下确认新立绘不越界、不遮挡战斗数值和名称；新敌人与既有敌人在实机中能一眼区分。完成后运行 Godot 导入、单元测试与完整回归。

## 5. 不在本单范围内

- 不修改 WO42 已确认的规则、属性、特性、先攻、区域和权重，不新增敌人或额外阶段。
- 不重画现有 22 张敌人立绘，不更改旅者、背景、图标、既有首领战插画或音乐音效；不要求为冬眠的熊额外制作觉醒的第二张立绘。
- 每批立绘与 [WO42](wo42-new-enemies.md) 对应敌人同步接入和验收。
