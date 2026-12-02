import { describe, expect, it } from "vitest";
import { casinoSpinPrice } from "../../casino";
import { pvpGoldTransferAmount } from "../../economy";
import { createInitialGame, gameReducer } from "../../engine";
import { canAct, isHiddenScroll, viewFor } from "../../multiplayer";
import { pvpHpTransferAmount } from "../../selectors";
import { makeBattle, PLAYTHROUGH_SEED, resolveRound } from "../../testSupport";
import type { GameState, PlayerId } from "../../types";

function withBattle(seed = 20260805): GameState {
  const state = createInitialGame(seed);
  state.activePlayerId = "player1";
  state.phase = {
    kind: "battle",
    battle: makeBattle({ kind: "pvp", aPlayerId: "player1", bPlayerId: "player2" }),
  };
  return state;
}

/** 把一个视图里所有字符串收集起来，用于检查有没有泄露 */
function allText(value: unknown): string {
  return JSON.stringify(value);
}

describe("动作授权 canAct", () => {
  it("只有当前行动方能投骰和结束回合", () => {
    const state = createInitialGame(20260805);
    const active = state.activePlayerId;
    const idle: PlayerId = active === "player1" ? "player2" : "player1";

    expect(canAct(state, { type: "rollMovement" }, active)).toBe(true);
    expect(canAct(state, { type: "rollMovement" }, idle)).toBe(false);

    const moved = gameReducer(state, { type: "rollMovement" });
    if (moved.phase.kind === "turnComplete") {
      expect(canAct(moved, { type: "endTurn" }, active)).toBe(true);
      expect(canAct(moved, { type: "endTurn" }, idle)).toBe(false);
    }
  });

  it("阶段不对时一律拒绝", () => {
    const state = createInitialGame(20260805);
    // 开局是 awaitingRoll，endTurn 不该被允许
    expect(canAct(state, { type: "endTurn" }, state.activePlayerId)).toBe(false);
  });

  it("地图疗牌只能由当前行动玩家使用", () => {
    const state = createInitialGame(20260805);
    const active = state.activePlayerId;
    const idle: PlayerId = active === "player1" ? "player2" : "player1";
    const action = { type: "useMapScroll", instanceId: "bandage-1" } as const;

    expect(canAct(state, action, active)).toBe(true);
    expect(canAct(state, action, idle)).toBe(false);
  });

  it("相遇战代价由败方选择，不是当前行动方", () => {
    const state = createInitialGame(20260805);
    state.activePlayerId = "player1";
    state.phase = {
      kind: "pvpPenalty",
      penalty: { winnerId: "player1", loserId: "player2", tileIndex: 5 },
    };

    const penalty = { type: "choosePvpPenalty", choice: "hp" } as const;
    expect(canAct(state, penalty, "player2")).toBe(true);
    // 当前行动方是 player1，但代价该由败方 player2 付
    expect(canAct(state, penalty, "player1")).toBe(false);
  });

  it("装备替换只能由获得装备的玩家决定", () => {
    const state = createInitialGame(20260805);
    state.phase = {
      kind: "equipmentChoice",
      choice: {
        playerId: "player2",
        offered: { instanceId: "new-armor", kind: "borderLeather" },
        source: "reward",
        resume: { kind: "turnComplete" },
      },
    };

    expect(canAct(state, { type: "chooseEquipment" }, "player2")).toBe(true);
    expect(canAct(state, { type: "chooseEquipment" }, "player1")).toBe(false);
  });

  it("战斗奖励只能由获奖玩家确认", () => {
    const state = createInitialGame(20260807);
    state.phase = {
      kind: "pveReward",
      notice: {
        playerId: "player2",
        enemyName: "狂暴的山狼",
        elite: true,
        rewards: [{
          source: "elite",
          resourceType: "scroll",
          name: "力量卷轴",
          publicName: "一张卷轴",
        }],
      },
    };

    expect(canAct(state, { type: "acknowledgePveReward" }, "player2")).toBe(true);
    expect(canAct(state, { type: "acknowledgePveReward" }, "player1")).toBe(false);
    expect(viewFor(state, "player2").phase).toEqual(state.phase);
    const opponentView = viewFor(state, "player1");
    if (opponentView.phase.kind !== "pveReward") throw new Error("应保留奖励阶段");
    expect(opponentView.phase.notice.rewards[0].name).toBe("一张卷轴");
    expect(JSON.stringify(opponentView.phase)).not.toContain("力量卷轴");
  });

  it("宝箱结果只能由开箱玩家确认，卷轴牌名对旁观者保密", () => {
    const state = createInitialGame(20260812);
    state.phase = {
      kind: "treasureReward",
      notice: {
        playerId: "player2",
        tileLabel: "旧木宝箱",
        empty: false,
        rewards: [{
          source: "treasure",
          resourceType: "scroll",
          name: "力量卷轴",
          publicName: "一张卷轴",
        }],
      },
    };

    expect(canAct(state, { type: "acknowledgeTreasureReward" }, "player2")).toBe(true);
    expect(canAct(state, { type: "acknowledgeTreasureReward" }, "player1")).toBe(false);
    expect(viewFor(state, "player2").phase).toEqual(state.phase);
    const opponentView = viewFor(state, "player1");
    if (opponentView.phase.kind !== "treasureReward") throw new Error("应保留宝箱结果阶段");
    expect(opponentView.phase.notice.rewards[0].name).toBe("一张卷轴");
    expect(JSON.stringify(opponentView.phase)).not.toContain("力量卷轴");
  });

  it("新赐福只能由获得它的玩家确认", () => {
    const state = createInitialGame(20260812);
    state.phase = {
      kind: "blessingReward",
      notice: {
        playerId: "player2",
        tileLabel: "远古祭坛",
        blessing: { instanceId: "blessing-1", kind: "giantStrength" },
      },
    };

    expect(canAct(state, { type: "acknowledgeBlessingReward" }, "player2")).toBe(true);
    expect(canAct(state, { type: "acknowledgeBlessingReward" }, "player1")).toBe(false);
  });

  it("只能提交自己那一侧的卷轴选择", () => {
    const state = withBattle();

    expect(canAct(state, { type: "submitScrollChoice", side: "a" }, "player1")).toBe(true);
    expect(canAct(state, { type: "submitScrollChoice", side: "a" }, "player2")).toBe(false);
    expect(canAct(state, { type: "submitScrollChoice", side: "b" }, "player2")).toBe(true);
    expect(canAct(state, { type: "submitScrollChoice", side: "b" }, "player1")).toBe(false);
  });

  it("同一侧不能重复提交", () => {
    let state = withBattle();
    state = gameReducer(state, { type: "submitScrollChoice", side: "a" });

    expect(canAct(state, { type: "submitScrollChoice", side: "a" }, "player1")).toBe(false);
    expect(canAct(state, { type: "submitScrollChoice", side: "b" }, "player2")).toBe(true);
  });

  it("重开局不限归属", () => {
    const state = createInitialGame(20260805);
    expect(canAct(state, { type: "restart" }, "player1")).toBe(true);
    expect(canAct(state, { type: "restart" }, "player2")).toBe(true);
  });
});

describe("战斗回合拆分", () => {
  it("单侧提交不结算，两侧齐了才结算", () => {
    let state = withBattle();
    const round = state.phase.kind === "battle" ? state.phase.battle.round : 0;

    state = gameReducer(state, { type: "submitScrollChoice", side: "a" });
    expect(state.phase.kind).toBe("battle");
    if (state.phase.kind !== "battle") throw new Error("unreachable");
    // 还在等对方，回合没有推进，也没有掷骰
    expect(state.phase.battle.round).toBe(round);
    expect(state.lastEvents.filter((e) => e.type === "attackRolled")).toHaveLength(0);

    state = gameReducer(state, { type: "submitScrollChoice", side: "b" });
    expect(state.lastEvents.filter((e) => e.type === "attackRolled")).toHaveLength(1);
  });

  it("PvE 中敌人一侧自动视为已提交，玩家一提交就结算", () => {
    let state = createInitialGame(4242);
    state.phase = {
      kind: "battle",
      battle: makeBattle({ kind: "pve", aPlayerId: "player1", enemyId: "slime", hpB: 8 }),
    };
    if (state.phase.kind !== "battle") throw new Error("unreachable");
    expect(state.phase.battle.choiceB.status).toBe("declined");

    state = gameReducer(state, { type: "submitScrollChoice", side: "a" });
    expect(state.lastEvents.filter((e) => e.type === "attackRolled")).toHaveLength(1);
  });

  it("新回合开始时重置双方选择", () => {
    let state = withBattle();
    state = resolveRound(state);
    if (state.phase.kind !== "battle") throw new Error("战斗提前结束，请换个种子");

    expect(state.phase.battle.choiceA.status).toBe("pending");
    expect(state.phase.battle.choiceB.status).toBe("pending");
  });

  it("拒绝提交手上没有的牌，以及时机不对的牌", () => {
    let state = withBattle();
    state.players.player1.scrolls = [{ instanceId: "guard-1", kind: "guard" }];

    // player1 是攻击方，护盾卷轴时机不对
    state = gameReducer(state, { type: "submitScrollChoice", side: "a", instanceIds: ["guard-1"] });
    if (state.phase.kind !== "battle") throw new Error("unreachable");
    expect(state.phase.battle.choiceA.status).toBe("pending");

    // 手上根本没有的牌
    state = gameReducer(state, { type: "submitScrollChoice", side: "a", instanceIds: ["ghost"] });
    if (state.phase.kind !== "battle") throw new Error("unreachable");
    expect(state.phase.battle.choiceA.status).toBe("pending");
  });
});

describe("暗牌裁剪 viewFor", () => {
  it("自己的手牌看得见牌面，对手的只剩牌背", () => {
    const state = createInitialGame(20260805);
    state.players.player1.scrolls = [{ instanceId: "s1", kind: "might" }];
    state.players.player2.scrolls = [{ instanceId: "s2", kind: "guard" }];

    const view = viewFor(state, "player1");

    const own = view.players.player1.scrolls[0];
    const foe = view.players.player2.scrolls[0];
    expect(isHiddenScroll(own)).toBe(false);
    expect(isHiddenScroll(foe)).toBe(true);
    expect(foe.instanceId).toBe("s2"); // 保留 id，界面才能给牌背做动画
  });

  it("张数是公开的", () => {
    const state = createInitialGame(20260805);
    state.players.player2.scrolls = [
      { instanceId: "s1", kind: "might" },
      { instanceId: "s2", kind: "guard" },
    ];

    expect(viewFor(state, "player1").players.player2.scrolls).toHaveLength(2);
  });

  it("装备始终公开", () => {
    const state = createInitialGame(20260805);
    state.players.player2.equipment = [{ instanceId: "e1", kind: "sword" }];

    expect(viewFor(state, "player1").players.player2.equipment).toEqual([
      { instanceId: "e1", kind: "sword" },
    ]);
  });

  it("抽卡事件对旁观者裁掉牌面", () => {
    const state = createInitialGame(20260805);
    state.lastEvents = [
      { id: 1, type: "scrollGranted", playerId: "player2", instanceId: "s9", kind: "might" },
    ];

    const owner = viewFor(state, "player2").lastEvents[0];
    const other = viewFor(state, "player1").lastEvents[0];

    expect(owner.type === "scrollGranted" && owner.kind).toBe("might");
    expect(other.type === "scrollGranted" && other.kind).toBeUndefined();
    expect(other.type === "scrollGranted" && other.instanceId).toBe("s9");
  });

  it("旁白与历史记录也要裁，否则裁手牌等于白做", () => {
    const state = createInitialGame(20260805);
    const secret = { owner: "player2" as PlayerId, publicText: "苍潮旅者打开宝箱，获得一张卷轴。" };
    state.message = { text: "苍潮旅者打开宝箱，获得力量卷轴。", secret };
    state.history = [state.message];
    state.lastEvents = [
      { id: 1, type: "narration", text: "苍潮旅者打开宝箱，获得力量卷轴。", secret },
    ];

    const own = viewFor(state, "player2");
    expect(own.message.text).toContain("力量卷轴");
    expect(own.history[0].text).toContain("力量卷轴");

    const foe = viewFor(state, "player1");
    expect(foe.message.text).toBe(secret.publicText);
    expect(foe.history[0].text).toBe(secret.publicText);
    expect(foe.lastEvents[0].type === "narration" && foe.lastEvents[0].text).toBe(secret.publicText);
  });

  it("对手已提交的卷轴选择不能泄露内容", () => {
    // GameRule 8.3：必须在看不到信息的前提下决定是否使用卷轴。
    // 若对手选了哪张牌（甚至只是"选了/没选"）先一步可见，这条规则就废了。
    let state = withBattle();
    state.players.player1.scrolls = [{ instanceId: "atk-1", kind: "might" }];
    state = gameReducer(state, {
      type: "submitScrollChoice",
      side: "a",
      instanceIds: ["atk-1"],
    });

    const foe = viewFor(state, "player2");
    if (foe.phase.kind !== "battle") throw new Error("unreachable");

    // 对手只该知道"已提交"，不该知道提交了什么
    expect(foe.phase.battle.choiceA.status).toBe("submitted");
    expect(JSON.stringify(foe.phase.battle.choiceA)).not.toContain("atk-1");
    // 自己那一侧还没提交，状态照常可见
    expect(foe.phase.battle.choiceB.status).toBe("pending");

    // 提交方自己看得到完整选择
    const own = viewFor(state, "player1");
    if (own.phase.kind !== "battle") throw new Error("unreachable");
    expect(own.phase.battle.choiceA).toEqual({ status: "chosen", instanceIds: ["atk-1"] });
  });

  it("对手选择不使用卷轴，同样只显示已提交", () => {
    // "没用牌"本身也是情报，不能提前让对方知道
    let state = withBattle();
    state = gameReducer(state, { type: "submitScrollChoice", side: "a" });

    const foe = viewFor(state, "player2");
    if (foe.phase.kind !== "battle") throw new Error("unreachable");
    expect(foe.phase.battle.choiceA.status).toBe("submitted");
  });

  it("PvE 中敌人一侧的自动放弃是公开的", () => {
    // 敌人不使用卷轴是规则（8.6），没有隐藏的必要
    const state = createInitialGame(4242);
    state.phase = {
      kind: "battle",
      battle: makeBattle({ kind: "pve", aPlayerId: "player1", enemyId: "slime", hpB: 8 }),
    };

    const view = viewFor(state, "player2");
    if (view.phase.kind !== "battle") throw new Error("unreachable");
    expect(view.phase.battle.choiceB.status).toBe("declined");
  });

  it("整局跑下来，属于对手的机密文案一条都不外泄", () => {
    let state = createInitialGame(PLAYTHROUGH_SEED);
    let checkedSecrets = 0;

    /*
      这一条**不能**跑到 PLAYTHROUGH_CAP。循环体每一步都要为两名观看者各做一次
      viewFor，再把整条 history 从头扫一遍核对机密文案，而 history 随步数增长——
      整体开销是 O(步数²)。上限那个量级下它要跑十几分钟，早就不是"慢"而是跑不完。

      步数上限本来就是死循环的保险丝，不是这条用例要的东西：它核的是"每一帧的
      裁剪都对"，而裁剪逻辑与对局跑多远无关，前若干步已经覆盖了抽牌、转手、
      相遇战这些会产生机密文案的路径（下面 checkedSecrets 那条断言守着这一点）。
    */
    const SECRECY_SCAN_STEPS = 1500;
    for (let step = 0; step < SECRECY_SCAN_STEPS && state.phase.kind !== "gameOver"; step += 1) {
      switch (state.phase.kind) {
        case "awaitingRoll": state = gameReducer(state, { type: "rollMovement" }); break;
        case "turnComplete": state = gameReducer(state, { type: "endTurn" }); break;
        case "encounterChoice":
          state = gameReducer(state, {
            type: "chooseEncounterOpponent",
            opponentId: state.phase.choice.opponentIds[0],
          });
          break;
        case "encounterDecision": {
          const encounter = state.phase.encounter;
          const side = encounter.choiceA.status === "pending" ? "a" : "b";
          state = gameReducer(state, { type: "chooseEncounterIntent", side, intent: "greet" });
          break;
        }
        case "blessingChoice":
          state = gameReducer(state, { type: "chooseBlessing", replace: false });
          break;
        case "bossGateChoice": {
          const { playerId, stageId } = state.phase.choice;
          if (!state.players[playerId].stageProgress[stageId].bossKeyPurchased) {
            const purchased = gameReducer(state, { type: "buyBossKey" });
            state = purchased === state
              ? gameReducer(state, { type: "chooseBossChallenge", challenge: false })
              : purchased;
          } else {
            state = gameReducer(state, { type: "chooseBossChallenge", challenge: true });
          }
          break;
        }
        case "battle": {
          const battle = state.phase.battle;
          const attackerId = battle.attacker === "a"
            ? battle.aPlayerId
            : battle.bPlayerId;
          const defenderId = battle.attacker === "a"
            ? battle.bPlayerId
            : battle.aPlayerId;
          const attack = attackerId
            ? state.players[attackerId].scrolls.find((item) =>
                ["dragonStrike", "loadedDicePool", "might"].includes(item.kind)
              )?.instanceId
            : undefined;
          const defense = defenderId
            ? state.players[defenderId].scrolls.find((item) => item.kind === "guard")?.instanceId
            : undefined;
          state = resolveRound(state, { attack, defense });
          break;
        }
        case "pvpPenalty": {
          const { winnerId, loserId } = state.phase.penalty;
          const winner = state.players[winnerId];
          const loser = state.players[loserId];
          const canPayHp = pvpHpTransferAmount(winner, loser) > 0;
          const scroll = loser.scrolls[0];
          const equipment = loser.equipment[0];
          state = canPayHp
            ? gameReducer(state, { type: "choosePvpPenalty", choice: "hp" })
            : scroll
              ? gameReducer(state, {
                  type: "choosePvpPenalty",
                  choice: "resource",
                  resourceType: "scroll",
                  instanceId: scroll.instanceId,
                })
              : equipment
                ? gameReducer(state, {
                    type: "choosePvpPenalty",
                    choice: "resource",
                    resourceType: "equipment",
                    instanceId: equipment.instanceId,
                  })
                : (() => { throw new Error("无可支付代价时不应停留在 pvpPenalty 阶段"); })();
          break;
        }
        case "equipmentChoice":
          state = gameReducer(state, { type: "chooseEquipment" });
          break;
        case "pveReward":
          state = gameReducer(state, { type: "acknowledgePveReward" });
          break;
        case "treasureReward":
          state = gameReducer(state, { type: "acknowledgeTreasureReward" });
          break;
        case "blessingReward":
          state = gameReducer(state, { type: "acknowledgeBlessingReward" });
          break;
        case "statGrowthChoice":
          state = gameReducer(state, { type: "chooseStatGrowth", option: "attack" });
          break;
        case "shop":
          state = gameReducer(state, { type: "leaveShop" });
          break;
        case "casino":
          state = gameReducer(state, { type: "leaveCasino" });
          break;
        default: break;
      }

      for (const viewer of ["player1", "player2"] as PlayerId[]) {
        const opponent: PlayerId = viewer === "player1" ? "player2" : "player1";
        const view = viewFor(state, viewer);

        // 对手手上每一张牌都必须是牌背
        for (const scroll of view.players[opponent].scrolls) {
          expect(isHiddenScroll(scroll)).toBe(true);
        }

        // 凡是标了机密且不属于观看者的文案，视图里必须换成公开说法
        const raw = [state.message, ...state.history];
        const shown = [view.message, ...view.history];
        raw.forEach((entry, index) => {
          if (!entry.secret) return;
          if (entry.secret.owner === viewer || entry.secret.counterparty === viewer) {
            expect(shown[index].text).toBe(entry.text);
          } else {
            expect(shown[index].text).toBe(entry.secret.publicText);
            expect(shown[index].text).not.toBe(entry.text);
            checkedSecrets += 1;
          }
        });

        // 裁剪后的载荷里不能再残留原文，否则客户端可以自己还原
        expect(allText(shown)).not.toContain("secret");
        for (const event of view.lastEvents) {
          if (event.type === "narration") expect("secret" in event).toBe(false);
          if (event.type === "scrollGranted" && event.playerId === opponent) {
            expect(event.kind).toBeUndefined();
          }
          // 转手的牌同理：交接双方之外的人只该看到"有一张牌换了手"
          if (
            event.type === "scrollTransferred" &&
            event.fromId !== viewer &&
            event.toId !== viewer
          ) {
            expect(event.kind).toBeUndefined();
          }
        }
      }
    }

    // 确认这一段确实产生过需要保密的文案，否则上面那些断言等于没跑。
    // 这条也是 SECRECY_SCAN_STEPS 的守卫：步数调小到覆盖不住抽牌与转手时，
    // 这里会先红，而不是让一整套裁剪断言悄悄空转。
    expect(checkedSecrets).toBeGreaterThan(0);
  });
});

describe("按观看座位派生的战斗与可用卷轴视图", () => {
  it.each(["awaitingRoll", "turnComplete"] as const)("%s 只给行动者地图卷轴", (kind) => {
    const state = createInitialGame(42);
    state.activePlayerId = "player1";
    state.phase = { kind };
    state.players.player1.scrolls = [
      { instanceId: "map", kind: "plunder" }, { instanceId: "attack", kind: "might" },
    ];
    expect(viewFor(state, "player1").viewerPlayableScrollIds).toEqual({ map: ["map"] });
    expect(viewFor(state, "player2").viewerPlayableScrollIds).toBeUndefined();
    expect(viewFor(state, "player1").battleEnemy).toBeUndefined();
  });

  it("魔战肩仅封锁攻击时机", () => {
    const state = withBattle();
    state.players.player1.scrolls = [
      { instanceId: "attack", kind: "might" }, { instanceId: "defense", kind: "guard" },
    ];
    state.players.player1.equipment = [{ instanceId: "armor", kind: "warcasterPauldron" }];
    expect(viewFor(state, "player1").viewerPlayableScrollIds).toEqual({
      beforeAttackRoll: [], beforeDefenseRoll: ["defense"],
    });
  });

  it.each([
    ["pve", "slime", undefined, []],
    ["pve", "cliffOgre", undefined, ["order"]],
    ["pve", "slime", "vigorous", ["order"]],
    ["boss", "banditChief", undefined, ["order"]],
  ] as const)("斩首命令按敌人筛选：%s / %s / %s", (kind, enemyId, enemyAffix, expected) => {
    const state = createInitialGame(42);
    state.phase = { kind: "battle", battle: makeBattle({ kind, enemyId, enemyAffix, aPlayerId: "player1" }) };
    state.players.player1.scrolls = [{ instanceId: "order", kind: "decapitationOrder" }];
    expect(viewFor(state, "player1").viewerPlayableScrollIds?.beforeAttackRoll).toEqual(expected);
  });

  it("双方仅收到自己的候选 ID，旁观者无候选，暗选结果不暴露牌面", () => {
    const state = createInitialGame(42, {}, ["player1", "player2", "player3"]);
    state.players.player1.scrolls = [{ instanceId: "11", kind: "might" }];
    state.players.player2.scrolls = [{ instanceId: "22", kind: "guard" }];
    state.phase = { kind: "battle", battle: makeBattle({
      kind: "pvp", aPlayerId: "player1", bPlayerId: "player2",
      choiceA: { status: "chosen", instanceIds: ["11"] },
    }) };
    expect(viewFor(state, "player1").viewerPlayableScrollIds).toEqual({
      beforeAttackRoll: ["11"], beforeDefenseRoll: [],
    });
    const opponent = viewFor(state, "player2");
    expect(opponent.viewerPlayableScrollIds).toEqual({ beforeAttackRoll: [], beforeDefenseRoll: ["22"] });
    const spectator = viewFor(state, "player3");
    expect(spectator.viewerPlayableScrollIds).toBeUndefined();
    for (const view of [opponent, spectator]) {
      expect(view.phase).toEqual({ kind: "battle", battle: { ...state.phase.battle, choiceA: { status: "submitted" } } });
      // 旧契约以公开 ID 跟踪牌背；暗选不能额外标出哪个牌背将被打出。
      const { players, ...payload } = view;
      expect(players.player1.scrolls).toEqual([{ instanceId: "11", hidden: true }]);
      expect(allText(payload)).not.toContain('"11"');
      expect(allText(view)).not.toContain('"might"');
      expect(allText(view)).not.toContain("力量卷轴");
      expect(view.battleEnemy).toBeUndefined();
    }
  });

  it.each([
    ["vigorous", { name: "生命旺盛的史莱姆", maxHp: 15, attack: 1, defense: 0 }],
    ["frenzied", { name: "狂暴的史莱姆", maxHp: 10, attack: 3, defense: 0 }],
    ["ironclad", { name: "坚甲的史莱姆", maxHp: 10, attack: 1, defense: 2 }],
  ] as const)("词条怪视图含前缀、精英基础生命及 %s 修正", (enemyAffix, expected) => {
    const state = createInitialGame(42);
    state.phase = { kind: "battle", battle: makeBattle({
      kind: "pve", aPlayerId: "player1", enemyId: "slime", enemyAffix,
    }) };
    for (const viewer of state.turnOrder) {
      const view = viewFor(state, viewer);
      expect(view.battleEnemy).toEqual(expected);
      expect(view.phase).toEqual(state.phase);
    }
  });
});

describe("相遇战代价视图", () => {
  const penalty = { winnerId: "player2", loserId: "player1", tileIndex: 1 } as const;

  it("各座位收到与权威规则一致的代价数值", () => {
    const state = createInitialGame(42, {}, ["player1", "player2", "player3"]);
    state.phase = { kind: "pvpPenalty", penalty };
    const winner = state.players[penalty.winnerId];
    const loser = state.players[penalty.loserId];
    winner.hp = winner.maxHp - 2;
    loser.gold = 39;
    for (const viewer of state.turnOrder) {
      expect(viewFor(state, viewer).pvpPenaltyAmounts).toEqual({
        gold: pvpGoldTransferAmount(loser),
        hp: pvpHpTransferAmount(winner, loser),
      });
    }
  });

  it.each([
    { winnerHp: 20, loserHp: 10, gold: 50, expected: { gold: 10, hp: 0 } },
    { winnerHp: 10, loserHp: 1, gold: 50, expected: { gold: 10, hp: 0 } },
    { winnerHp: 10, loserHp: 10, gold: 0, expected: { gold: 0, hp: 3 } },
  ])("胜方 $winnerHp/20 血、败方 $loserHp 血和 $gold 金币", ({ winnerHp, loserHp, gold, expected }) => {
    const state = createInitialGame(42);
    state.phase = { kind: "pvpPenalty", penalty };
    state.players.player2.maxHp = 20;
    state.players.player2.hp = winnerHp;
    state.players.player1.hp = loserHp;
    state.players.player1.gold = gold;
    expect(viewFor(state, "player1").pvpPenaltyAmounts).toEqual(expected);
  });

  it("非代价阶段和免除代价时省略字段", () => {
    const state = createInitialGame(42);
    expect(viewFor(state, "player1")).not.toHaveProperty("pvpPenaltyAmounts");
    state.phase = { kind: "pvpPenalty", penalty: { ...penalty, waived: true } };
    expect(viewFor(state, "player1")).not.toHaveProperty("pvpPenaltyAmounts");
  });
});

describe("M3 公开派生视图", () => {
  it("各座位共享公开攻防、槽位及移动骰，暗牌变化不影响派生值", () => {
    const state = createInitialGame(42, {}, ["player1", "player2", "player3"]);
    const p = state.players.player1;
    p.equipment = [{ instanceId: "boot", kind: "postRoadBoots" }, { instanceId: "bracelet", kind: "inkBambooBracelet" }];
    p.stageProgress.foothill.bossDefeated = true;
    p.blessings = [{ instanceId: "b1", kind: "giantStrength" }, { instanceId: "b2", kind: "dragonScale" }];
    p.scrolls = [{ instanceId: "secret", kind: "bodySwap" }];
    const derived = viewFor(state, p.id).playerDerived!;
    expect(Object.keys(derived)).toEqual(state.turnOrder);
    expect(derived[p.id]).toEqual({ attack: p.baseAttack + 2, defense: p.baseDefense + 2,
      blessingCapacity: 2, movementDiceCount: 2, movementSides: 8 });
    state.phase = { kind: "battle", battle: makeBattle({ kind: "pvp", aPlayerId: p.id, bPlayerId: "player2" }) };
    for (const viewer of ["player2", "player3"] as const) {
      const view = viewFor(state, viewer);
      expect(view.playerDerived).toEqual(derived);
      expect(view.players[p.id].scrolls).toEqual([{ instanceId: "secret", hidden: true }]);
      expect(allText(view)).not.toContain("bodySwap");
    }
    p.scrolls = [];
    expect(viewFor(state, p.id).playerDerived).toEqual(derived);
  });

  it("只向有资格的行动座位提供入口和营地按钮", () => {
    const state = createInitialGame(42, {}, ["player1", "player2", "player3"]);
    state.activePlayerId = "player1";
    const p = state.players.player1;
    const region = state.map.regions[0];
    p.position = region.gateIndex;
    expect(viewFor(state, p.id)).not.toHaveProperty("canOpenBossGate");
    for (const requirement of region.requirements) p.stageProgress[region.id][requirement.type] = requirement.target;
    expect(viewFor(state, p.id).canOpenBossGate).toBe(true);
    expect(viewFor(state, p.id)).not.toHaveProperty("canUseCampShop");
    for (const viewer of ["player2", "player3"] as const) expect(viewFor(state, viewer)).not.toHaveProperty("canOpenBossGate");
    p.position = region.entryIndex;
    expect(viewFor(state, p.id)).not.toHaveProperty("canOpenBossGate");
    state.phase = { kind: "turnComplete" };
    expect(viewFor(state, p.id).canUseCampShop).toBe(true);
    expect(viewFor(state, p.id)).not.toHaveProperty("canOpenBossGate");
    for (const viewer of ["player2", "player3"] as const) expect(viewFor(state, viewer)).not.toHaveProperty("canUseCampShop");
    p.position = state.map.tiles.findIndex((tile) => tile.type === "shop");
    expect(viewFor(state, p.id)).not.toHaveProperty("canUseCampShop");
  });

  it("所有座位只在对应阶段收到钥匙价格或转盘价格", () => {
    const state = createInitialGame(42);
    for (const viewer of state.turnOrder) {
      state.phase = { kind: "awaitingRoll" };
      expect(viewFor(state, viewer)).not.toHaveProperty("bossGateKeyPrice");
      expect(viewFor(state, viewer)).not.toHaveProperty("casinoSpinPrice");
      const region = state.map.regions[1];
      state.phase = { kind: "bossGateChoice", choice: { playerId: state.activePlayerId, stageId: region.id,
        gateTileIndex: region.gateIndex, bossEnemyId: region.bossEnemyId, source: "standing" } };
      const gate = viewFor(state, viewer);
      expect(gate.bossGateKeyPrice).toBe(200);
      expect(gate).not.toHaveProperty("casinoSpinPrice");
      expect(gate.phase).toEqual(state.phase);
      for (const spins of [0, 2]) {
        state.phase = { kind: "casino", casino: { playerId: state.activePlayerId, tileIndex: 3, spins } };
        const casino = viewFor(state, viewer);
        expect(casino.casinoSpinPrice).toBe(casinoSpinPrice(spins));
        expect(casino).not.toHaveProperty("bossGateKeyPrice");
        expect(casino.phase).toEqual(state.phase);
      }
    }
  });
});
