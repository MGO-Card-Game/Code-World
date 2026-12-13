import { generateMap } from "./map";
import { REWARD_RARITY_TIERS, type RarityWeights } from "./content/rarity";
import { pickScrollKind } from "./content/scrolls";
import type {
  GameEvent,
  GameEventBody,
  GameState,
  LogEntry,
  MapRegionId,
  Player,
  PlayerId,
  StageProgress,
} from "./types";

export const PLAYER_IDS: PlayerId[] = ["player1", "player2", "player3", "player4"];
export const DEFAULT_PLAYER_IDS: PlayerId[] = PLAYER_IDS.slice(0, 2);

/** 起手只保留标准池的 N、R 权重，按 5:3 抽取。 */
export const OPENING_HAND = {
  count: 5,
  weights: { ...REWARD_RARITY_TIERS.standard, SR: 0, PR: 0 },
} as const;

export const TURN_DRAW = {
  foothill:     { N: 75, R: 25, SR: 0,  PR: 0 },
  mountainside: { N: 60, R: 35, SR: 5,  PR: 0 },
  summit:       { N: 45, R: 44, SR: 10, PR: 1 },
} as const satisfies Record<MapRegionId, RarityWeights>;

/** 起手和回合抽牌使用独立随机序列，避免改变行走、战斗与掉落的随机数。 */
export const DEAL_SEEDS = { factor: 0x6d2b79f5, turnStep: 0x9e3779b9 } as const;

export function dealCursor(seed: number, turn = 0) {
  const mixed = normalizedSeed(seed) ^ Math.imul(turn, DEAL_SEEDS.turnStep);
  return { rngSeed: normalizedSeed(Math.imul(mixed, DEAL_SEEDS.factor)) };
}

/**
 * 为规则结算创建可变草稿。
 *
 * 地图在开局时生成，之后所有规则都只读取它；把它从 structuredClone 中剥离，
 * 可以避免每个 action 都重复复制整张棋盘。其余字段仍然深拷贝，因此现有规则模块
 * 可以继续安全地原地修改玩家、阶段和事件，不会污染传入的旧状态。
 */
export function cloneGameState(state: GameState): GameState {
  const { map, ...dynamicState } = state;
  return { ...structuredClone(dynamicState), map };
}

export function nextPlayerId(
  state: Pick<GameState, "activePlayerId" | "turnOrder"> &
    Partial<Pick<GameState, "unavailablePlayerIds">>,
) {
  const currentIndex = state.turnOrder.indexOf(state.activePlayerId);
  const unavailable = state.unavailablePlayerIds ?? [];
  for (let offset = 1; offset <= state.turnOrder.length; offset += 1) {
    const candidate = state.turnOrder[(currentIndex + offset) % state.turnOrder.length];
    if (!unavailable.includes(candidate)) return candidate;
  }
  return state.activePlayerId;
}

function normalizedSeed(seed: number) {
  const value = seed >>> 0;
  return value === 0 ? 0x9e3779b9 : value;
}

export function nextRandom(state: Pick<GameState, "rngSeed">) {
  let value = state.rngSeed >>> 0;
  value ^= value << 13;
  value ^= value >>> 17;
  value ^= value << 5;
  state.rngSeed = normalizedSeed(value);
  return state.rngSeed / 0x100000000;
}

export function rollDie(state: GameState, sides = 6) {
  return Math.floor(nextRandom(state) * sides) + 1;
}

/**
 * 追加一条结构化事件。不消耗随机数，因此可以在结算流程的任意位置插入，
 * 不会影响同种子重放的结果。
 *
 * 约定：先发机制事件，再发 narration——旁白是对刚发生的事情的总结。
 */
export function emit(state: GameState, body: GameEventBody) {
  const event = { ...body, id: state.nextEventId } as GameEvent;
  state.nextEventId += 1;
  state.lastEvents.push(event);
}

/**
 * 记录一条旁白。
 *
 * owner 和可选的交易对方 counterparty 看得到原文，其他席位由 viewFor 换成 publicText。
 * 抽卡类文案必须带上它，否则「获得力量卷轴」这一句会让裁剪手牌数组白做。
 */
export function addHistory(
  state: GameState,
  text: string,
  secret?: LogEntry["secret"],
) {
  const entry: LogEntry = secret ? { text, secret } : { text };
  state.message = entry;
  state.history = [entry, ...state.history].slice(0, 12);
  emit(state, secret ? { type: "narration", text, secret } : { type: "narration", text });
}

function newStageProgress(): StageProgress {
  return {
    laps: 0,
    eliteVictories: 0,
    bossKeyPurchased: false,
    openedTreasureTileIds: [],
    bossDefeated: false,
  };
}

function newPlayer(id: PlayerId, name: string, color: string, entryTileId: number): Player {
  return {
    id,
    name,
    color,
    hp: 20,
    maxHp: 20,
    baseAttack: 5,
    baseDefense: 2,
    gold: 50,
    statPurchases: 0,
    position: entryTileId,
    stageProgress: {
      foothill: newStageProgress(),
      mountainside: newStageProgress(),
      summit: newStageProgress(),
    },
    scrolls: [],
    equipment: [],
    blessings: [],
  };
}

export function createInitialGame(
  seed = Date.now(),
  playerNames: Partial<Record<PlayerId, string>> = {},
  playerIds: readonly PlayerId[] = DEFAULT_PLAYER_IDS,
): GameState {
  if (playerIds.length < 2 || playerIds.length > PLAYER_IDS.length) {
    throw new Error("游戏人数必须为 2–4 人");
  }
  const uniquePlayerIds = [...new Set(playerIds)];
  if (uniquePlayerIds.length !== playerIds.length) throw new Error("玩家席位不能重复");
  const normalized = normalizedSeed(seed);
  const defaults: Record<PlayerId, { name: string; color: string }> = {
    player1: { name: "赤焰旅者", color: "#ff7a4d" },
    player2: { name: "苍潮旅者", color: "#55bde8" },
    player3: { name: "岚风旅者", color: "#8fc58a" },
    player4: { name: "星辉旅者", color: "#c89bff" },
  };
  const map = generateMap(normalized);
  const entryTileId = map.regions[0].entryIndex;
  const players = Object.fromEntries(uniquePlayerIds.map((id) => [
    id,
    newPlayer(id, playerNames[id] ?? defaults[id].name, defaults[id].color, entryTileId),
  ])) as Record<string, Player>;
  const state: GameState = {
    players,
    turnOrder: [...uniquePlayerIds],
    unavailablePlayerIds: [],
    map,
    activePlayerId: uniquePlayerIds[0],
    startingPlayerId: uniquePlayerIds[0],
    turn: 1,
    phase: { kind: "awaitingRoll" },
    rngSeed: normalized,
    nextInstanceId: 1,
    message: { text: "" },
    history: [],
    lastEvents: [],
    nextEventId: 1,
  };

  let rolls: Partial<Record<PlayerId, number>>;
  do {
    rolls = Object.fromEntries(
      uniquePlayerIds.map((id) => [id, rollDie(state)]),
    ) as Partial<Record<PlayerId, number>>;
  } while (new Set(uniquePlayerIds.map((id) => rolls[id])).size !== uniquePlayerIds.length);

  state.turnOrder = [...uniquePlayerIds].sort((a, b) => rolls[b]! - rolls[a]!);
  const starter = state.turnOrder[0];
  state.activePlayerId = starter;
  state.startingPlayerId = starter;
  // 初始手牌随建局快照一起送达，不播放逐张领奖，也不消耗后续掷骰的随机序列。
  const deal = dealCursor(normalized);
  for (const id of uniquePlayerIds) {
    for (let i = 0; i < OPENING_HAND.count; i++) {
      const kind = pickScrollKind(() => nextRandom(deal), OPENING_HAND.weights);
      players[id].scrolls.push({ instanceId: makeInstanceId(state, "scroll"), kind });
    }
  }
  emit(state, {
    type: "gameStarted",
    starterId: starter,
    rolls,
    turnOrder: [...state.turnOrder],
  });
  addHistory(
    state,
    `先攻投骰 ${state.turnOrder.map((id) => `${state.players[id].name} ${rolls[id]}`).join("、")}；${state.players[starter].name}先行动。`,
  );
  return state;
}

export function makeInstanceId(state: GameState, prefix: string) {
  const id = `${prefix}-${state.nextInstanceId}`;
  state.nextInstanceId += 1;
  return id;
}
