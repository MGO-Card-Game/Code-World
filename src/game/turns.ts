import { pickScrollKind } from "./content/scrolls";
import { grantScroll } from "./resources";
import { addHistory, dealCursor, emit, nextPlayerId, nextRandom, TURN_DRAW } from "./state";
import type { GameState } from "./types";

/** 在交接时结算，跳过离线席位也能分别记住每位玩家的第一次行动。 */
export function advanceCompletedTurn(state: GameState) {
  const outgoing = state.players[state.activePlayerId];
  outgoing.hasCompletedTurn = true;
  if (outgoing.timedStatPenalties) {
    const expired: string[] = [];
    outgoing.timedStatPenalties = outgoing.timedStatPenalties.flatMap((penalty) => {
      // 地图事件发生在本回合行动末尾；施加当回合不算五个受影响回合之一。
      if (penalty.appliedOnTurn === state.turn) return [penalty];
      const remainingTurns = penalty.remainingTurns - 1;
      if (remainingTurns > 0) return [{ ...penalty, remainingTurns }];
      expired.push(penalty.kind);
      return [];
    });
    if (outgoing.timedStatPenalties.length === 0) delete outgoing.timedStatPenalties;
    if (expired.includes("doomPossession")) {
      addHistory(state, `${outgoing.name}身上的厄运终于消散了。`);
    }
  }
  state.activePlayerId = nextPlayerId(state);
  state.turn += 1;
  state.lastMovementRoll = undefined;
  state.movementOrigin = undefined;
  const incoming = state.players[state.activePlayerId];
  const skipped = incoming.skipNextMovement;
  if (skipped) {
    delete incoming.skipNextMovement;
    state.phase = { kind: "turnComplete" };
  } else {
    state.phase = { kind: "awaitingRoll" };
  }
  emit(state, {
    type: "turnStarted",
    playerId: state.activePlayerId,
    turn: state.turn,
  });
  if (incoming.hasCompletedTurn && !state.unavailablePlayerIds.includes(incoming.id)) {
    const region = state.map.tiles[incoming.position].region;
    const draw = dealCursor(state.map.seed, state.turn);
    grantScroll(state, incoming, pickScrollKind(() => nextRandom(draw), TURN_DRAW[region]));
  }
  addHistory(
    state,
    skipped
      ? `${incoming.name}受${skipped.reason}影响，本回合无法移动。`
      : `轮到${incoming.name}行动。`,
  );
}

/**
 * 让新开一局的事件 id 接着上一局往后排。
 *
 * 播放队列靠“id 水位线”给事件去重，而 createInitialGame 每次都从 1 开始。
 * 如果重开后的 id 与上一局重叠，新开局的事件就会被当成重复丢掉。
 * 保证整个会话内 id 单调递增，去重逻辑才始终成立。
 */
export function rebaseEventIds(state: GameState, startId: number): GameState {
  const offset = startId - 1;
  if (offset <= 0) return state;
  state.lastEvents = state.lastEvents.map((event) => ({ ...event, id: event.id + offset }));
  state.nextEventId += offset;
  return state;
}
