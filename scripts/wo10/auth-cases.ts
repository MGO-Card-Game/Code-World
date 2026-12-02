import type { GameAction, GamePhase, GameState, PlayerId } from "../../src/game/types";
import { canAct, currentActor, viewFor } from "../../src/game/multiplayer";
import { config, type Point } from "./trace";

// TypeScript checks completeness if either discriminated union grows.
export const PHASES = Object.keys({
  awaitingRoll: 1, turnComplete: 1, encounterChoice: 1, scrollTargetChoice: 1, scrollDiscardChoice: 1,
  encounterDecision: 1, tradeOffer: 1, tradeConfirmation: 1, bossGateChoice: 1, battle: 1,
  blessingChoice: 1, pvpPenalty: 1, equipmentChoice: 1, pveReward: 1, treasureReward: 1, blessingReward: 1,
  mapEventNotice: 1, mapEventScrollChoice: 1, mapEventEquipmentChoice: 1, mapEventTravelChoice: 1,
  mapEventHarmonyChoice: 1, statGrowthChoice: 1, shop: 1, casino: 1, gameOver: 1,
} satisfies Record<GamePhase["kind"], 1>);

type Probes = { [K in GameAction["type"]]: Omit<Extract<GameAction, { type: K }>, "type"> };
const params: Probes = {
  restart: {seed: 17}, rollMovement: {}, useMapScroll: {instanceId: "missing"}, endTurn: {},
  chooseEncounterOpponent: {opponentId: "player1"}, chooseScrollTarget: {targetId: "player2"},
  chooseScrollDiscard: {instanceId: "missing"}, chooseEncounterIntent: {side:"a", intent:"trade"},
  submitTradeOffer: {side:"a", gold:1, scrollInstanceIds:[], equipmentInstanceIds:[]},
  cancelTrade: {side:"a"}, confirmTrade: {side:"a", accept:true}, openBossGate:{}, buyBossKey:{},
  chooseBossChallenge:{challenge:true}, chooseBlessing:{replace:false}, acknowledgePveReward:{},
  acknowledgeTreasureReward:{}, acknowledgeBlessingReward:{}, acknowledgeMapEvent:{},
  chooseMapEventScroll:{instanceId:"missing"}, chooseMapEventEquipment:{}, chooseMapEventTravel:{accept:true},
  chooseMapEventHarmony:{option:"decline"}, buyShopItem:{item:"scroll"}, buyShopOffer:{offerId:0},
  leaveShop:{}, spinCasino:{}, acknowledgeCasinoResult:{}, leaveCasino:{},
  submitScrollChoice:{side:"a", instanceIds:[]}, choosePvpPenalty:{choice:"hp"}, chooseEquipment:{},
  chooseStatGrowth:{option:"attack"},
};
export const PROBES = Object.entries(params).flatMap(([type, fields]) =>
  "side" in fields ? [{type, ...fields}, {type, ...fields, side:"b"}] : [{type, ...fields}]) as GameAction[];

export function witnessKeys(s: GameState, count: number, action?: GameAction) {
  const p = s.phase;
  const result: string[] = [p.kind];
  if (p.kind === "battle" && p.battle.bPlayerId)
    result.push(["pvp", p.battle.attacker, p.battle.choiceA.status, p.battle.choiceB.status].join("/"));
  if (p.kind === "casino") result.push("casino/" + (p.casino.result ? "result" : "spin"));
  if (p.kind === "tradeOffer") result.push(["offer",p.trade.offerA.status,p.trade.offerB.status].join("/"));
  if (p.kind === "tradeConfirmation") {
    result.push(["confirm",p.trade.confirmationA,p.trade.confirmationB].join("/"));
    if (count >= 3 && (p.trade.offerA.scrolls.length || p.trade.offerB.scrolls.length)) result.push("spectator/confirmed-card");
  }
  if (count >= 3 && action?.type === "confirmTrade" && s.lastEvents.some(event => event.type === "scrollTransferred"))
    result.push("spectator/completed-card-trade");
  if (p.kind === "encounterDecision") result.push(["intent", p.encounter.choiceA.status, p.encounter.choiceB.status].join("/"));
  return result;
}

export function authCase(label: string, origin: Point, state: GameState) {
  const { seats } = config(origin.seed, origin.count);
  const results = Object.fromEntries(seats.map(seat => [seat, PROBES.map(action => canAct(state, action, seat))]));
  const views = Object.fromEntries(seats.map(seat => [seat, viewFor(state, seat)]));
  return { label, origin: { ...origin, method: "createInitialGame + accepted gameReducer actions", reachable: true },
    actor: currentActor(state), state, seats, results, views };
}

export function spectatorEvidence(s: GameState) {
  if (s.phase.kind !== "tradeConfirmation") return;
  const trade = s.phase.trade;
  const observer = s.turnOrder.find(id => id !== trade.aPlayerId && id !== trade.bPlayerId) as PlayerId | undefined;
  if (!observer) return;
  const phase = viewFor(s, observer).phase;
  if (phase.kind === "tradeConfirmation") return { observer, offerA:phase.trade.offerA, offerB:phase.trade.offerB };
}
