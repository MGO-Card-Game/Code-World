import { blessingCapacity } from "./blessings";
import { casinoSpinPrice } from "./casino";
import { SCROLLS } from "./content/scrolls";
import { bossKeyPrice, canUseShop, pvpGoldTransferAmount } from "./economy";
import {
  enemyStats, getAttack, getDefense, getDiceCountBonus, getDieSidesBonus, playableScrolls, pvpHpTransferAmount,
} from "./selectors";
import { canOpenBossGate } from "./stages";
import type {
  CasinoState,
  CombatSide,
  EquipmentChoiceState,
  GameAction,
  GameEvent,
  GamePhase,
  GamePhaseView,
  GameState,
  GameStateView,
  HiddenScroll,
  LogEntry,
  PlayerDerivedView,
  PlayerId,
  PlayerView,
  ScrollChoice,
  ScrollView,
  ShopState,
  TradeOffer,
  TradeOfferView,
  ViewerPlayableScrollIds,
} from "./types";

/**
 * 联机所需的两个原语：谁能做什么，以及每个人能看到什么。
 *
 * 都是纯函数、与传输层无关，因此可以完全脱离网络单元测试。
 * 服务器在应用 action 前调 canAct，广播前对每个接收方调 viewFor。
 */

export function isHiddenScroll(scroll: ScrollView): scroll is HiddenScroll {
  return "hidden" in scroll;
}

/**
 * 该玩家此刻是否有权执行这个动作。
 *
 * 注意几个不能想当然的地方：
 * - choosePvpPenalty 是**败方**做的，不是当前行动方
 * - submitScrollChoice 只能提交自己那一侧，且只能提交一次
 * - restart 任何人都可以发起（重开是双方共识，不设归属）
 */
export function canAct(state: GameState, action: GameAction, actor: PlayerId): boolean {
  switch (action.type) {
    case "restart":
      return true;

    case "rollMovement":
    case "openBossGate":
      return state.phase.kind === "awaitingRoll" && state.activePlayerId === actor;

    case "useMapScroll":
      return (
        (state.phase.kind === "awaitingRoll" || state.phase.kind === "turnComplete") &&
        state.activePlayerId === actor
      );

    case "endTurn":
      return state.phase.kind === "turnComplete" && state.activePlayerId === actor;

    case "chooseEncounterOpponent":
      return (
        state.phase.kind === "encounterChoice" &&
        state.phase.choice.challengerId === actor
      );

    case "chooseScrollTarget":
      return (
        state.phase.kind === "scrollTargetChoice" &&
        state.phase.choice.playerId === actor
      );

    case "chooseScrollDiscard":
      return (
        state.phase.kind === "scrollDiscardChoice"
        && state.phase.choice.targetPlayerId === actor
      );

    case "chooseMapEventScroll":
      return (
        state.phase.kind === "mapEventScrollChoice" &&
        state.phase.choice.playerId === actor
      );

    case "chooseMapEventEquipment":
      return (
        state.phase.kind === "mapEventEquipmentChoice" &&
        state.phase.choice.playerId === actor
      );

    case "chooseMapEventTravel":
      return (
        state.phase.kind === "mapEventTravelChoice" &&
        state.phase.choice.playerId === actor
      );

    case "chooseMapEventHarmony":
      return (
        state.phase.kind === "mapEventHarmonyChoice" &&
        state.phase.choice.playerId === actor
      );

    case "chooseEncounterIntent": {
      if (state.phase.kind !== "encounterDecision") return false;
      const encounter = state.phase.encounter;
      const owner = action.side === "a" ? encounter.aPlayerId : encounter.bPlayerId;
      const choice = action.side === "a" ? encounter.choiceA : encounter.choiceB;
      return owner === actor && choice.status === "pending";
    }

    case "submitTradeOffer": {
      if (state.phase.kind !== "tradeOffer") return false;
      const trade = state.phase.trade;
      const owner = action.side === "a" ? trade.aPlayerId : trade.bPlayerId;
      const offer = action.side === "a" ? trade.offerA : trade.offerB;
      return owner === actor && offer.status === "pending";
    }

    case "cancelTrade": {
      if (state.phase.kind !== "tradeOffer") return false;
      const trade = state.phase.trade;
      const owner = action.side === "a" ? trade.aPlayerId : trade.bPlayerId;
      return owner === actor;
    }

    case "confirmTrade": {
      if (state.phase.kind !== "tradeConfirmation") return false;
      const trade = state.phase.trade;
      const owner = action.side === "a" ? trade.aPlayerId : trade.bPlayerId;
      const confirmation = action.side === "a" ? trade.confirmationA : trade.confirmationB;
      return owner === actor && confirmation === "pending";
    }

    case "buyBossKey":
    case "chooseBossChallenge":
      return (
        state.phase.kind === "bossGateChoice" &&
        state.phase.choice.playerId === actor
      );

    case "chooseBlessing":
      return (
        state.phase.kind === "blessingChoice" &&
        state.phase.choice.winnerId === actor
      );

    case "acknowledgePveReward":
      return (
        state.phase.kind === "pveReward" &&
        state.phase.notice.playerId === actor
      );

    case "acknowledgeTreasureReward":
      return (
        state.phase.kind === "treasureReward" &&
        state.phase.notice.playerId === actor
      );

    case "acknowledgeBlessingReward":
      return (
        state.phase.kind === "blessingReward" &&
        state.phase.notice.playerId === actor
      );

    case "buyShopItem":
      return state.phase.kind === "turnComplete" && state.activePlayerId === actor;

    case "buyShopOffer":
    case "leaveShop":
      return state.phase.kind === "shop" && state.phase.shop.playerId === actor;

    case "spinCasino":
    case "leaveCasino":
      return (
        state.phase.kind === "casino" &&
        state.phase.casino.playerId === actor &&
        !state.phase.casino.result
      );

    case "acknowledgeCasinoResult":
      return (
        state.phase.kind === "casino" &&
        state.phase.casino.playerId === actor &&
        Boolean(state.phase.casino.result)
      );

    case "choosePvpPenalty":
      return (
        state.phase.kind === "pvpPenalty" &&
        !state.phase.penalty.waived &&
        state.phase.penalty.loserId === actor
      );

    case "chooseEquipment":
      return state.phase.kind === "equipmentChoice" && state.phase.choice.playerId === actor;

    case "acknowledgeMapEvent":
      return state.phase.kind === "mapEventNotice" && state.phase.notice.playerId === actor;

    case "chooseStatGrowth":
      return state.phase.kind === "statGrowthChoice" && state.phase.choice.playerId === actor;

    case "submitScrollChoice": {
      if (state.phase.kind !== "battle") return false;
      const battle = state.phase.battle;
      const sideOwner = action.side === "a" ? battle.aPlayerId : battle.bPlayerId;
      if (sideOwner !== actor) return false;
      const choice = action.side === "a" ? battle.choiceA : battle.choiceB;
      return choice.status === "pending";
    }
  }
}

function hiddenScrolls(scrolls: ScrollView[]): HiddenScroll[] {
  return scrolls.map(({ instanceId }) => ({ instanceId, hidden: true }));
}

function redactLogEntry(entry: LogEntry, viewer: PlayerId): Pick<LogEntry, "text"> {
  const { secret } = entry;
  if (!secret || secret.owner === viewer || secret.counterparty === viewer) return { text: entry.text };
  return { text: secret.publicText };
}

function redactEvent(event: GameEvent, viewer: PlayerId): GameEvent {
  switch (event.type) {
    case "narration":
      return { id: event.id, type: "narration", ...redactLogEntry(event, viewer) };

    // 抽到的牌只有持有者知道；已经打出的牌（scrollConsumed）是公开信息，
    // 因为加值会直接体现在攻防合计里，藏也藏不住
    case "scrollGranted":
      if (event.playerId === viewer) return event;
      return { id: event.id, type: "scrollGranted", playerId: event.playerId, instanceId: event.instanceId };

    /*
      转手的牌只有交接双方知道。这张牌没有被打出，「加值体现在攻防合计里藏不住」
      那条理由在这里不成立——相遇战代价和拿来主义的旁白都刻意不点名是哪一张，
      结构化事件却把 kind 原样广播的话，前面那份克制就白做了。
    */
    case "scrollTransferred":
      if (event.fromId === viewer || event.toId === viewer) return event;
      return {
        id: event.id,
        type: "scrollTransferred",
        fromId: event.fromId,
        toId: event.toId,
        instanceId: event.instanceId,
      };

    default:
      return event;
  }
}

/**
 * 折叠对手一侧的卷轴选择。
 *
 * pending 保留原样——知道对方还没决定是必要的，界面要据此显示等待状态。
 * 但 chosen 和 declined 都必须折叠成 submitted：8.3 要求双方在互相不知情
 * 的前提下决定，「对方选了某张牌」和「对方决定不用牌」同样是情报。
 *
 * 敌人一侧（无归属玩家）不需要折叠，它的放弃是规则决定的公开事实（8.6）。
 */
function redactChoice(
  choice: ScrollChoice,
  sideOwner: PlayerId | undefined,
  viewer: PlayerId,
): ScrollChoice {
  if (!sideOwner || sideOwner === viewer) return choice;
  if (choice.status === "pending") return choice;
  return { status: "submitted" };
}

function redactShop(shop: ShopState, viewer: PlayerId): ShopState {
  if (shop.playerId === viewer) return shop;
  return {
    ...shop,
    offers: shop.offers.map((offer) => offer.stock.type === "scroll"
      ? { ...offer, stock: { type: "scroll" } }
      : offer),
  };
}

function redactCasino(casino: CasinoState, viewer: PlayerId): CasinoState {
  if (casino.playerId === viewer || casino.result?.kind !== "scroll") return casino;
  return { ...casino, result: { ...casino.result, name: casino.result.publicName } };
}

function redactPhase(phase: GamePhase, viewer: PlayerId): GamePhaseView {
  const redactRewardNotice = (
    notice: Extract<GamePhase, { kind: "pveReward" }>["notice"],
  ) => notice.playerId === viewer
    ? notice
    : {
        ...notice,
        rewards: notice.rewards.map((reward) => ({
          ...reward,
          name: reward.publicName,
        })),
      };

  const redactTreasureNotice = (
    notice: Extract<GamePhase, { kind: "treasureReward" }>["notice"],
  ) => notice.playerId === viewer
    ? notice
    : {
        ...notice,
        rewards: notice.rewards.map((reward) => ({
          ...reward,
          name: reward.publicName,
        })),
      };

  // 取舍弹层暂存的货架和领奖通知也会随视图送出。
  const redactEquipment = (choice: EquipmentChoiceState): EquipmentChoiceState => {
    const { resume } = choice;
    switch (resume.kind) {
      case "shop":
        return { ...choice, resume: { ...resume, shop: redactShop(resume.shop, viewer) } };
      case "casino":
        return { ...choice, resume: { ...resume, casino: redactCasino(resume.casino, viewer) } };
      case "showPveReward":
        return { ...choice, resume: { ...resume, notice: redactRewardNotice(resume.notice) } };
      case "showTreasureReward":
      case "continueTreasureReward":
        return { ...choice, resume: { ...resume, notice: redactTreasureNotice(resume.notice) } };
      default:
        return choice;
    }
  };

  switch (phase.kind) {
    case "battle": {
      const battle = phase.battle;
      return {
        kind: "battle",
        battle: {
          ...battle,
          choiceA: redactChoice(battle.choiceA, battle.aPlayerId, viewer),
          choiceB: redactChoice(battle.choiceB, battle.bPlayerId, viewer),
        },
      };
    }
    case "encounterDecision": {
      const encounter = phase.encounter;
      const hideChoice = (
        choice: typeof encounter.choiceA,
        owner: PlayerId,
      ): typeof encounter.choiceA => {
        if (owner === viewer || choice.status === "pending") return choice;
        return { status: "submitted" };
      };
      return {
        kind: "encounterDecision",
        encounter: {
          ...encounter,
          choiceA: hideChoice(encounter.choiceA, encounter.aPlayerId),
          choiceB: hideChoice(encounter.choiceB, encounter.bPlayerId),
        },
      };
    }
    case "tradeOffer": {
      const trade = phase.trade;
      const hideOffer = (
        offer: typeof trade.offerA,
        owner: PlayerId,
      ): typeof trade.offerA => {
        if (owner === viewer || offer.status === "pending") return offer;
        return { status: "submitted" };
      };
      return {
        kind: "tradeOffer",
        trade: {
          ...trade,
          offerA: hideOffer(trade.offerA, trade.aPlayerId),
          offerB: hideOffer(trade.offerB, trade.bPlayerId),
        },
      };
    }
    case "tradeConfirmation": {
      const { trade } = phase;
      if (viewer === trade.aPlayerId || viewer === trade.bPlayerId) return phase;
      const hideCards = (offer: TradeOffer): TradeOfferView => ({
        ...offer, scrolls: hiddenScrolls(offer.scrolls),
      });
      return {
        ...phase,
        trade: { ...trade, offerA: hideCards(trade.offerA), offerB: hideCards(trade.offerB) },
      };
    }
    case "pveReward":
      return { kind: "pveReward", notice: redactRewardNotice(phase.notice) };
    case "treasureReward":
      return { kind: "treasureReward", notice: redactTreasureNotice(phase.notice) };
    // 事件旁白里可能点名了刚抽到的牌，和 history 走同一套裁剪
    case "mapEventNotice": {
      const { resume } = phase.notice;
      const notice = {
        ...phase.notice,
        lines: phase.notice.lines.map((line) => redactLogEntry(line, viewer)),
      };
      if (resume?.kind === "equipmentChoice") {
        notice.resume = { ...resume, choice: redactEquipment(resume.choice) };
      } else if (resume?.kind === "casino") {
        notice.resume = { ...resume, casino: redactCasino(resume.casino, viewer) };
      }
      return { kind: "mapEventNotice", notice };
    }
    case "equipmentChoice":
      return { kind: "equipmentChoice", choice: redactEquipment(phase.choice) };
    case "shop":
      return { kind: "shop", shop: redactShop(phase.shop, viewer) };
    case "casino":
      return { kind: "casino", casino: redactCasino(phase.casino, viewer) };
    default:
      return phase;
  }
}

/**
 * 本机热座和规则回放使用的席位视图。发送前还要用 networkViewFor 移除随机状态。
 *
 * 四处泄露面都要处理：手牌数组、事件流、文案、以及本回合待结算的卷轴选择。
 * 少裁任何一处，暗牌都等于白做——比如漏掉文案的话，
 * 「打开宝箱，获得力量卷轴」这一句会直接把牌名送出去。
 */
export function viewFor(state: GameState, viewer: PlayerId) {
  const players: Record<string, PlayerView> = {};
  const playerDerived: Record<string, PlayerDerivedView> = {};
  for (const id of state.turnOrder) {
    const player = state.players[id];
    playerDerived[id] = {
      attack: getAttack(player),
      defense: getDefense(player),
      blessingCapacity: blessingCapacity(player),
      movementSides: Math.max(2, 6 + getDieSidesBonus(player, "movement")),
      movementDiceCount: Math.max(1, 1 + getDiceCountBonus(player, "movement")),
    };
    players[id] = {
      ...player,
      scrolls: id === viewer ? player.scrolls : hiddenScrolls(player.scrolls),
    };
  }

  const { phase } = state;
  const viewerPlayer = state.players[viewer];
  const activeViewer = viewer === state.activePlayerId;
  let viewerPlayableScrollIds: ViewerPlayableScrollIds | undefined;
  let battleEnemy: GameStateView["battleEnemy"];
  let pvpPenaltyAmounts: GameStateView["pvpPenaltyAmounts"];
  if (phase.kind === "battle") {
    const battle = phase.battle;
    if (viewer === battle.aPlayerId || viewer === battle.bPlayerId) {
      viewerPlayableScrollIds = {
        beforeAttackRoll: playableScrolls(viewerPlayer, "beforeAttackRoll", battle).map((s) => s.instanceId),
        beforeDefenseRoll: playableScrolls(viewerPlayer, "beforeDefenseRoll", battle).map((s) => s.instanceId),
      };
    }
    if (battle.enemyId) battleEnemy = enemyStats(battle.enemyId, battle.enemyAffix);
  } else if (phase.kind === "pvpPenalty" && !phase.penalty.waived) {
    const { winnerId, loserId } = phase.penalty;
    const loser = state.players[loserId];
    pvpPenaltyAmounts = {
      gold: pvpGoldTransferAmount(loser),
      hp: pvpHpTransferAmount(state.players[winnerId], loser),
    };
  } else if ((phase.kind === "awaitingRoll" || phase.kind === "turnComplete") && viewer === state.activePlayerId) {
    viewerPlayableScrollIds = { map: playableScrolls(viewerPlayer, "map").map((s) => s.instanceId) };
  }

  return {
    ...state,
    players,
    playerDerived,
    ...(phase.kind === "awaitingRoll" && activeViewer && canOpenBossGate(state, viewerPlayer) && { canOpenBossGate: true }),
    ...(phase.kind === "turnComplete" && activeViewer && canUseShop(state, viewerPlayer) && { canUseCampShop: true }),
    ...(phase.kind === "bossGateChoice" && { bossGateKeyPrice: bossKeyPrice(state.map, phase.choice.stageId) }),
    ...(phase.kind === "casino" && { casinoSpinPrice: casinoSpinPrice(phase.casino.spins) }),
    ...(viewerPlayableScrollIds && { viewerPlayableScrollIds }),
    ...(battleEnemy && { battleEnemy }),
    ...(pvpPenaltyAmounts && { pvpPenaltyAmounts }),
    phase: redactPhase(state.phase, viewer),
    message: redactLogEntry(state.message, viewer),
    history: state.history.map((entry) => redactLogEntry(entry, viewer)),
    lastEvents: state.lastEvents.map((event) => redactEvent(event, viewer)),
  } satisfies GameStateView;
}

/** 游戏种子也决定后续掷骰、商店和奖励，不能随棋盘发给其他设备。 */
export function networkViewFor(state: GameState, viewer: PlayerId, gameId: number): GameStateView {
  const { rngSeed, nextInstanceId, nextEventId, map, ...view } = viewFor(state, viewer);
  return { ...view, map: { gameId, columns: map.columns, regions: map.regions, tiles: map.tiles } };
}

/**
 * 此刻该由谁操作。
 *
 * 联机时观看者由座位决定，用不上这个；本地热座才需要——
 * 暗牌之下屏幕只能显示"当前该操作的人"的手牌，传设备时才不会看到对方的牌。
 * 注意战斗中该操作的人未必是 activePlayerId（防守方也要选牌），
 * 相遇战代价更是由败方来付。
 */
export function currentActor(state: GameState): PlayerId {
  switch (state.phase.kind) {
    case "encounterChoice":
      return state.phase.choice.challengerId;
    case "scrollTargetChoice":
      return state.phase.choice.playerId;
    case "scrollDiscardChoice":
      return state.phase.choice.targetPlayerId;
    case "mapEventScrollChoice":
      return state.phase.choice.playerId;
    case "mapEventEquipmentChoice":
      return state.phase.choice.playerId;
    case "mapEventTravelChoice":
      return state.phase.choice.playerId;
    case "mapEventHarmonyChoice":
      return state.phase.choice.playerId;
    case "encounterDecision": {
      const encounter = state.phase.encounter;
      if (encounter.choiceA.status === "pending") return encounter.aPlayerId;
      return encounter.bPlayerId;
    }
    case "tradeOffer": {
      const trade = state.phase.trade;
      if (trade.offerA.status === "pending") return trade.aPlayerId;
      return trade.bPlayerId;
    }
    case "tradeConfirmation": {
      const trade = state.phase.trade;
      if (trade.confirmationA === "pending") return trade.aPlayerId;
      return trade.bPlayerId;
    }
    case "bossGateChoice":
      return state.phase.choice.playerId;
    case "blessingChoice":
      return state.phase.choice.winnerId;
    case "pvpPenalty":
      return state.phase.penalty.loserId;
    case "equipmentChoice":
      return state.phase.choice.playerId;
    case "pveReward":
    case "treasureReward":
    case "blessingReward":
    case "mapEventNotice":
      return state.phase.notice.playerId;
    case "statGrowthChoice":
      return state.phase.choice.playerId;
    case "shop":
      return state.phase.shop.playerId;
    case "casino":
      return state.phase.casino.playerId;
    case "battle": {
      const battle = state.phase.battle;
      const attacker = battle.attacker;
      const defender: CombatSide = attacker === "a" ? "b" : "a";
      for (const side of [attacker, defender]) {
        const choice = side === "a" ? battle.choiceA : battle.choiceB;
        const owner = side === "a" ? battle.aPlayerId : battle.bPlayerId;
        if (owner && choice.status === "pending") return owner;
      }
      return battle.aPlayerId;
    }
    default:
      return state.activePlayerId;
  }
}

/**
 * 视图里能读到的卷轴张数——对手的手牌虽然看不见牌面，张数是公开的。
 * 规格 25.2 要求侧栏显示的正是这个数字。
 */
export function visibleScrollCount(player: PlayerView) {
  return player.scrolls.length;
}

/** 视图里这张牌的名称，看不见时返回 undefined */
export function scrollName(scroll: ScrollView) {
  return isHiddenScroll(scroll) ? undefined : SCROLLS[scroll.kind].name;
}
