import { gameReducer } from "../../src/game/engine";
import { canAct, viewFor } from "../../src/game/multiplayer";
import { bossKeyPrice } from "../../src/game/economy";
import { regionForPosition } from "../../src/game/map";
import { canOpenBossGate } from "../../src/game/stages";
import { equipmentDefinition } from "../../src/game/content/equipment";
import { scrollDefinition } from "../../src/game/content/scrolls";
import { CARD_RARITY_ORDER } from "../../src/game/content/rarity";
import { playableScrolls } from "../../src/game/selectors";
import type { GameAction, GameState, PlayerId } from "../../src/game/types";

// The policy RNG never accesses the game's random cursor. Weight affects selection only.
export function strategyRandom(seed: number, seats: number) {
  let cursor = (seed ^ Math.imul(seats, 0x85ebca6b)) >>> 0;
  return () => {
    cursor = (Math.imul(cursor, 1664525) + 1013904223) >>> 0;
    return cursor / 0x100000000;
  };
}

type Random = () => number;
interface Candidate { action: GameAction; weight: number }
export interface Input { seat: PlayerId; action: GameAction }
export interface Attempt extends Input { authorized: boolean; accepted: boolean }

function selections(ids: string[], random: Random): string[][] {
  const result: string[][] = [[], ...ids.map(id => [id])];
  if (ids.length > 1) {
    const i = Math.floor(random() * ids.length);
    const j = (i + 1 + Math.floor(random() * (ids.length - 1))) % ids.length;
    result.push([ids[i], ids[j]], [ids[j], ids[i]], ids, ids.filter(() => random() < 0.5));
  }
  return result;
}

function candidates(state: GameState, random: Random, advance: boolean): Candidate[] {
  const result: Candidate[] = [];
  const offer = (action: GameAction, weight = 1) => result.push({ action, weight });
  const player = state.players[state.activePlayerId];
  const region = regionForPosition(state.map, player.position);
  const keyCost = player.stageProgress[region.id].bossKeyPurchased ? 0 : bossKeyPrice(state.map, region.id);
  const phase = state.phase;
  switch (phase.kind) {
    case "awaitingRoll":
    case "turnComplete": {
      const rolling = phase.kind === "awaitingRoll";
      offer(rolling ? { type: "rollMovement" } : { type: "endTurn" }, advance ? 500 : 18);
      if (rolling && canOpenBossGate(state, player) && player.gold >= keyCost) offer({ type: "openBossGate" }, 5000);
      if (!rolling && ["start", "gate"].includes(state.map.tiles[player.position].type)) {
        offer({ type: "buyShopItem", item: "healing" }, player.hp < player.maxHp && player.gold > keyCost ? 60 : 0.01);
        offer({ type: "buyShopItem", item: "scroll" }, player.gold > keyCost + 100 && player.scrolls.length < 8 ? 6 : 0.01);
      }
      for (const card of playableScrolls(player, "map")) {
        const effects = scrollDefinition(card.kind).effects;
        const move = effects.find(e => e.type === "chooseMovement" || e.type === "teleport" || e.type === "teleportAnywhere");
        const use = { type: "useMapScroll", instanceId: card.instanceId } as const;
        if (move?.type === "teleportAnywhere") {
          for (let i = region.startIndex; i <= region.endIndex; i++) offer({ ...use, targetPosition: i }, i === region.gateIndex ? 8 : 0.1);
        } else if (move?.type === "teleport" || move?.type === "chooseMovement") {
          const maximum = move.type === "teleport" ? move.maxDistance : viewFor(state, player.id).playerDerived![player.id].movementSides;
          for (let d = 1; d <= maximum; d++) offer({ ...use, distance: d }, d / maximum);
        } else {
          offer(use, effects.some(e => e.type === "targetPlayer") ? 8 : 2);
        }
      }
      break;
    }
    case "battle": {
      const battle = phase.battle;
      for (const side of ["a", "b"] as const) {
        const id = side === "a" ? battle.aPlayerId : battle.bPlayerId;
        if (!id) continue;
        const timing = battle.attacker === side ? "beforeAttackRoll" : "beforeDefenseRoll";
        const ids = playableScrolls(state.players[id], timing, battle).map(item => item.instanceId);
        for (const chosen of selections(ids, random)) {
          const weight = chosen.length === 0 ? 6 : battle.kind === "boss" ? 10 + chosen.length * 4 : 2;
          offer({ type: "submitScrollChoice", side, instanceIds: chosen }, weight);
        }
      }
      break;
    }
    case "bossGateChoice":
      offer({ type: "buyBossKey" }, 1000);
      offer({ type: "chooseBossChallenge", challenge: true }, 1000);
      offer({ type: "chooseBossChallenge", challenge: false }, 0.01);
      break;
    case "encounterChoice":
      for (const opponentId of phase.choice.opponentIds) offer({ type: "chooseEncounterOpponent", opponentId });
      break;
    case "encounterDecision":
      for (const side of ["a", "b"] as const) {
        offer({ type: "chooseEncounterIntent", side, intent: "trade" }, 4);
        offer({ type: "chooseEncounterIntent", side, intent: "greet" }, advance ? 100 : 7);
        offer({ type: "chooseEncounterIntent", side, intent: "battle" });
      }
      break;
    case "tradeOffer":
      for (const side of ["a", "b"] as const) {
        const owner = state.players[side === "a" ? phase.trade.aPlayerId : phase.trade.bPlayerId];
        const cards = selections(owner.scrolls.map(i => i.instanceId), random);
        const gear = selections(owner.equipment.map(i => i.instanceId), random);
        const gold = [0, 1, owner.gold, Math.floor(random() * (owner.gold + 1))];
        for (let i = 0; i < Math.max(cards.length, gear.length, gold.length); i++) offer({
          type: "submitTradeOffer", side, gold: gold[i % gold.length],
          scrollInstanceIds: cards[i % cards.length], equipmentInstanceIds: gear[i % gear.length],
        });
        offer({ type: "cancelTrade", side }, phase.trade.error ? 60 : 0.1);
      }
      break;
    case "tradeConfirmation":
      for (const side of ["a", "b"] as const) for (const accept of [false, true])
        offer({ type: "confirmTrade", side, accept }, accept ? 8 : 1);
      break;
    case "pvpPenalty": {
      const loser = state.players[phase.penalty.loserId];
      for (const [type, items] of [["scroll", loser.scrolls], ["equipment", loser.equipment]] as const)
        for (const item of items) offer({ type: "choosePvpPenalty", choice: "resource", resourceType: type, instanceId: item.instanceId });
      offer({ type: "choosePvpPenalty", choice: "gold" });
      offer({ type: "choosePvpPenalty", choice: "hp" });
      break;
    }
    case "equipmentChoice": {
      const { offered, playerId } = phase.choice;
      const def = equipmentDefinition(offered.kind);
      offer({ type: "chooseEquipment" }, 3);
      for (const item of state.players[playerId].equipment.filter(i => equipmentDefinition(i.kind).category === def.category)) {
        offer({ type: "chooseEquipment", replaceInstanceId: item.instanceId },
          CARD_RARITY_ORDER.indexOf(def.rarity) >= CARD_RARITY_ORDER.indexOf(equipmentDefinition(item.kind).rarity) ? 12 : 0.1);
      }
      break;
    }
    case "blessingChoice":
      offer({ type: "chooseBlessing", replace: false });
      for (const blessing of state.players[phase.choice.winnerId].blessings)
        offer({ type: "chooseBlessing", replace: true, replaceInstanceId: blessing.instanceId });
      break;
    case "shop":
      for (const entry of phase.shop.offers) {
        const growth = entry.stock.type === "statGrowth";
        const reserve = player.gold - entry.price >= keyCost;
        const weight = reserve ? (growth ? 75 : 12) : 0.1;
        offer({ type: "buyShopOffer", offerId: entry.id }, entry.sold ? 0.01 : weight);
      }
      offer({ type: "leaveShop" }, 5);
      break;
    case "casino":
      offer({ type: "acknowledgeCasinoResult" });
      offer({ type: "spinCasino" }, player.gold > keyCost + 100 && phase.casino.spins < 2 ? 5 : 0.05);
      offer({ type: "leaveCasino" }, 2);
      break;
    case "scrollTargetChoice":
      for (const targetId of phase.choice.candidateIds) offer({ type: "chooseScrollTarget", targetId });
      break;
    case "scrollDiscardChoice":
      for (const instanceId of phase.choice.candidateIds) offer({ type: "chooseScrollDiscard", instanceId });
      break;
    case "mapEventScrollChoice":
      for (const instanceId of phase.choice.candidateIds) offer({ type: "chooseMapEventScroll", instanceId });
      break;
    case "mapEventEquipmentChoice":
      offer({ type: "chooseMapEventEquipment" });
      for (const instanceId of phase.choice.candidateIds) offer({ type: "chooseMapEventEquipment", instanceId });
      break;
    case "mapEventTravelChoice":
      for (const accept of [false, true]) offer({ type: "chooseMapEventTravel", accept });
      break;
    case "mapEventHarmonyChoice":
      for (const option of ["attackToDefense", "defenseToAttack", "decline"] as const) offer({ type: "chooseMapEventHarmony", option });
      break;
    case "statGrowthChoice":
      for (const option of ["attack", "defense", "maxHp"] as const) offer({ type: "chooseStatGrowth", option }, option === "attack" ? 12 : 1);
      break;
    case "pveReward": offer({ type: "acknowledgePveReward" }); break;
    case "treasureReward": offer({ type: "acknowledgeTreasureReward" }); break;
    case "blessingReward": offer({ type: "acknowledgeBlessingReward" }); break;
    case "mapEventNotice": offer({ type: "acknowledgeMapEvent" }); break;
    case "gameOver": break; // The driver records the host-authorized restart separately.
    default: { const unhandled: never = phase; throw new Error("Unknown phase " + JSON.stringify(unhandled)); }
  }
  return result;
}

export function selectStep(state: GameState, random: Random, advance: boolean, onAttempt: (a: Attempt, after: GameState) => void) {
  const pool = candidates(state, random, advance).flatMap(({ action, weight }) =>
    state.turnOrder.filter(seat => canAct(state, action, seat)).map(seat => ({ seat, action, weight })));
  while (pool.length) {
    let ticket = random() * pool.reduce((sum, entry) => sum + entry.weight, 0);
    let index = 0;
    while (index < pool.length - 1 && (ticket -= pool[index].weight) >= 0) index++;
    const { seat, action } = pool.splice(index, 1)[0];
    if (action.type === "restart") throw new Error("Midgame restart in policy");
    const after = gameReducer(state, action);
    onAttempt({ seat, action, authorized: true, accepted: after !== state }, after);
    if (after !== state) return after;
  }
  throw new Error("No accepted action in " + state.phase.kind);
}
