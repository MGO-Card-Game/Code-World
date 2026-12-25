# 《骰境登峰》治理 Phase 6 验收记录

2026-12-25 · [治理方案](governance-stage-0.md) · [Phase 5](governance-phase-5.md) · [WO23](../../work-orders/wo23-scroll-cast.md) · [逐项验证与文件清单](../../work-orders/reference/governance-phase-6/verification.md)

**游戏中只使用两种掷骰造型。** D6 及以下用金边象牙点阵，D7 起使用镶金紫晶二十面体。武器、装备和卷轴改变骰子上限后，仍按实际面数标示和结算。下图左侧是 3D24 掷出 10、18、23，右侧是 3D4 掷出 1、2、4。

![三颗高面骰与三颗四面骰在同一场战斗中结算](../../work-orders/reference/governance-phase-6/dice.png)

## 读数和贴图

- [六面骰图集](../../../godot/assets/sprites/summit_d6.png)为 360×200。五行对应 60、48、36、32、24 px，每行按 1～6 排列。红宝石标识一点，山纹金边与暖色点阵沿用酒馆配色。待掷按钮、移动、战斗和地图检定共用原生尺寸。大厅、赌场和手牌角标使用同色的 12 px 小图标。
- [高面骰图集](../../../godot/assets/sprites/d20.png)保留 200×60 分区，重绘切面、镶边和两套数字。数字逐位叠在深色切面上，0 留空心。上限超过 20 时仍显示完整点数。[峰顶最小 24 px 的 D24 实拍](../../work-orders/reference/governance-phase-6/tiny.png)
- [骰面控件](../../../godot/scripts/client/ui/common/roll_face.gd)先确定外形再计算滚动点数。旧先攻只有高结果、缺少面数时也不会在途中变换外形。上棱高光只在 32 px 及以上出现，落定即消失。
- [像素校验](../../../scripts/art/pixel_specs.py)检查原生档位、空格、重复面、杂点、读数区与大尺寸 2×2 像素的一致性。步步为营已于 [Phase 1](governance-phase-1.md) 并入 4×5 奖励图集的第 18 格（从零计），本阶段复核 19 个图标和导出，未新增单独图片。

## 卷轴和战斗

[分类纹章](../../../godot/scripts/client/ui/effects/cast_ornament.gd)只读已经公开的卡面。按主视觉归类，60 张卷轴覆盖攻击 16、防御 10、恢复 4、移动 8、干扰 9、陷阱 4、通用骰子增益 8 和被动 1。八张指向牌与一张诱敌号角共用干扰色。巨龙打击按直接伤害显示刀光。双时机的通用骰子增益用中性环纹。

| 场景 | 可见反馈 | 关键帧 |
|---|---|---|
| 亮牌与连打 | N、R、SR、PR 的单牌星点上限为 2、4、8、12，每批合计不超过 12 个。轨迹从当前公开起点取样，横向图案只在牌组最外侧出现 | [任意门](../../work-orders/reference/governance-phase-6/map.png) · [三连打](../../work-orders/reference/governance-phase-6/batch.png) |
| 地图与陷阱 | 传送只在当前端发光。放置后沿地格收拢，踩中时从原格向外散开。鬼牌只在明牌图内显示倒刺和骷髅 | [放置](../../work-orders/reference/governance-phase-6/trap.png) |
| 轻击、重击和落爪 | 已公开的正伤低于 5 点为轻击，达到 5 点或击倒为重击。龙爪正伤单独处理。立绘最大偏移依次为 1、2、3 px，背景限 2 px。血条、战报和按钮位置固定 | [龙爪命中](../../work-orders/reference/governance-phase-6/claw.png) |
| 首领 | 山匪头目实际追加攻击时反向挥斧，霜牙命中带冰屑。巨龙按可见生命和已有阶段阈值区分火环。探爪到进度 0.25 才显示结算 | [峰顶战场](../../work-orders/reference/governance-phase-6/tiny.png) |
| 格挡、抵消、零伤、治疗 | 沿用战报的攻防配对结果。防御成功闪盾缘，抵消收拢紫环，未配对零伤只显示中性结果，均不震动。治疗上浮十字，不闪白 | [格挡](../../work-orders/reference/governance-phase-6/guard.png) · [治疗](../../work-orders/reference/governance-phase-6/heal.png) |

**5 点只决定视觉强度。** 受击飘字使用结算值，生命条使用实际生命，溢伤与保命继续单列实扣。没有从骰差反推伤害，也没有额外发声、采样随机数或调整事件持续时间。

| 同一场伤害抵消 · 基线 | 本阶段 |
|---|---|
| ![旧骰面和零伤结算](../../work-orders/reference/governance-phase-6/old.png) | ![新骰面和抵消环](../../work-orders/reference/governance-phase-6/absorb.png) |

## 地图与结算

治疗随生命环上浮，金币在付款时向外飞、回收时向内聚。交易只在紧随公开移交的旁白中标记参与席，不读物品内容。强化显示上行折线，铭刻使用环形刻印，鬼切沿用已有觉醒。空宝箱不撒金币。胜利页的 46 个候选光点随首次入账升起，皇冠随终局事件落定。没有新增定时器或延长等待。

[铭刻](../../work-orders/reference/governance-phase-6/forge.png) · [战利品揭晓](../../work-orders/reference/governance-phase-6/loot.png) · [登顶](../../work-orders/reference/governance-phase-6/crown.png)

## 验收范围

基线取本阶段开始前的 `b13886f`，包含此前已合入的内容调整。[界面与素材](https://github.com/MGO-Card-Game/Code-World/tree/c7e97d0)到 `c7e97d0`，`bd7a12f` 只加强静音与倍速测试。下表按实际归档统计，行数含注释和空行。

| 项目 | 基线 | 最终测试版 |
|---|---:|---:|
| 产品 GDScript 文件 / 行 | 160 / 29,036 | 163 / 29,696 |
| 测试 GDScript 文件 / 行 | 82 / 22,855 | 83 / 23,202 |
| UID / 导入描述 | 247 / 188 | 251 / 189 |
| 骰子 PNG 张数 / 字节 | 7 / 4,935 | 8 / 12,504 |
| PNG 检查 / 工具测试 | 158 / 10 | 159 / 12 |
| 架构扫描 / 违规 | 169 / 0 | 172 / 0 |
| 单元 / 完整 / 带截图完整检查 | 11,216 / 17,955 / 17,959 | 11,216 / 18,272 / 18,276 |
| 客户端 / Windows 房间服 / Linux 房间服资源 | 356 / 60 / 60 | 360 / 60 / 60 |

12 局本机共 33,485 步，6 局多人模拟共接受 29,426 次请求。整份本机日志、6 份逐局 JSONL 和多人汇总均与基线逐字节一致。协议 **6** 和内容指纹 `f317a63685e599b3ede793a7fb568042fb0a1d42c2a204afc6da163547ae6fa2` 未变。没有修改共享规则、内容、房间服、协议、播放队列或音频。

[验收明细](../../work-orders/reference/governance-phase-6/verification.md)记录桌面截图、真实回环、导出、测试中发现的问题及复测。范围为本机及回环网络，未做公网发布、Linux 原生运行或人工试听。

## 回退和后续

依次撤回 `bd7a12f`、`c7e97d0`、`3e3c590`、`f60f7f8`、`f99d59b`、`c9eb313`、`7e8b96f`、`72872ae` 可以恢复基线。仅回退单块时注意共享绘制脚本从 `effects/` 迁至 `art/` 的路径、同名 UID 以及图集的导入描述。回退后重跑相应回归，尤其是隐藏牌、低面骰、落爪和静音。

[WO23 第三步](../../work-orders/wo23-scroll-cast.md#第三步--单卡专属演出)保留单卡专属镜头的评估入口。[WO38](../../work-orders/wo38-victory-scenery.md)仍采用居中方案 B。若重启方案 A，按工单委托三张完整的 960×540 原生像素插画，分别对应山脚、山腰、峰顶。预留 `assets/victory/{foothill,mountainside,summit}.png`，可接入 [VictoryArt.backdrop](../../../godot/scripts/client/ui/art/victory_art.gd) 的场地参数，保留当前背景作为缺图回退。没有占位图、空资源引用或插画制作依赖。
