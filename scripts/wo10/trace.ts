import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { createInitialGame, gameReducer } from "../../src/game/engine";
import { canAct, currentActor, viewFor } from "../../src/game/multiplayer";
import { PLAYER_IDS } from "../../src/game/state";
import type { GameAction, GameState, PlayerId } from "../../src/game/types";
import { selectStep, strategyRandom, type Attempt } from "./policy";

export const VERSION = 1;
export const LIMIT = 80_000;
// Published before running the policy. The last eight are a fixed Weyl sequence.
export const SEEDS = [0, 3, 72, 108, 175, 0xffffffff, 0xa511e9b3, 0x6d2b79f5,
  ...Array.from({ length: 8 }, (_, i) => (0x19880625 + Math.imul(i + 1, 0x9e3779b9)) >>> 0)];
export function config(seed: number, count: number) {
  const seats = PLAYER_IDS.slice(0, count);
  const offset = seed % count;
  return { seed, seats: [...seats.slice(offset), ...seats.slice(0, offset)], playerNames: {} };
}

export function snapshot(state: GameState, seats: PlayerId[]) {
  const views = Object.fromEntries(seats.map(seat => [seat, viewFor(state, seat)]));
  return { actor: currentActor(state), state, views };
}

export type SequenceInput = [action: GameAction, phase: GameState["phase"]["kind"], accepted?: boolean];

// Directed starts exercise rule paths that the short policy prefixes do not reach.
export function sequence(label: string, initial: GameState, inputs: SequenceInput[]) {
  let state = initial;
  const steps = inputs.map(([action, phase, accepted = true]) => {
    const next = gameReducer(state, action);
    assert.equal(next !== state, accepted, label + " " + action.type);
    assert.equal(next.phase.kind, phase, label + " " + action.type);
    state = next;
    return { action, accepted, expected: snapshot(state, state.turnOrder) };
  });
  return { label, initial, steps };
}

// A repeated submission can be unauthorized even for its owner. Send it from
// that same seat at the host and compare both the rejection and its retry.
export function hostSequence(label: string, initial: GameState, actions: SequenceInput[]) {
  const trace = sequence(label, initial, actions);
  let before = initial;
  const host = trace.steps.map(({ action, accepted, expected }) => {
    const allowed = before.turnOrder.filter(seat => canAct(before, action, seat));
    assert.ok(allowed.length <= 1 && (!accepted || allowed.length === 1));
    const phase = before.phase;
    let seat = allowed[0];
    if (!seat && "side" in action) {
      const sides = phase.kind === "battle" ? phase.battle
        : phase.kind === "encounterDecision" ? phase.encounter
        : phase.kind === "tradeOffer" || phase.kind === "tradeConfirmation" ? phase.trade : undefined;
      assert.ok(sides);
      seat = action.side === "a" ? sides.aPlayerId : sides.bPlayerId!;
    }
    assert.ok(seat);
    before = expected.state;
    return { seat, allowed };
  });
  return { ...trace, host };
}

// Integral state uses the pinned WO10 JSON convention. For fractional values
// a lossless binary64 token avoids differences in JS/Godot decimal printers.
// Escape that namespace in user strings. The actual snapshots stay ordinary JSON.
export function canonical(value: unknown, maps?: WeakMap<object, string>): string {
  if (typeof value === "number" && !Number.isSafeInteger(value)) {
    assert.ok(Number.isFinite(value), "non-finite number in a JSON state");
    const bytes = Buffer.allocUnsafe(8);
    bytes.writeDoubleBE(value);
    return JSON.stringify("@wo10:n:" + bytes.toString("hex"));
  }
  if (typeof value === "string" && value.startsWith("@wo10:")) return JSON.stringify("@wo10:s:" + value);
  if (value == null || typeof value !== "object") return JSON.stringify(value) ?? "null";
  if (Array.isArray(value)) return "[" + value.map(v => canonical(v, maps)).join(",") + "]";
  const cached = maps?.get(value);
  if (cached !== undefined) return cached;
  const record = value as Record<string, unknown>;
  return "{" + Object.keys(record).filter(k => record[k] !== undefined).sort().map(k =>
    JSON.stringify(k) + ":" + canonical(record[k], maps)).join(",") + "}";
}
function freezeMapData(value: unknown) {
  if (!value || typeof value !== "object" || Object.isFrozen(value)) return;
  for (const child of Object.values(value)) freezeMapData(child);
  Object.freeze(value);
}

export function hasher() {
  const maps = new WeakMap<object, string>();
  return (observation: ReturnType<typeof snapshot>) => {
    const map = observation.state.map;
    if (!maps.has(map)) {
      freezeMapData(map);
      maps.set(map, canonical(map));
    }
    return createHash("sha256").update(canonical(observation, maps)).digest("hex");
  };
}

export interface Point { seed: number; count: number; step: number }
export interface Step {
  step: number; accepted: number; input: Attempt | null; state: GameState;
}
interface TraceOptions {
  // Number of accepted inputs, not including rejection samples. No restart on a prefix.
  prefix?: number;
  observe?: (step: Step) => void;
}

export function play(seed: number, count: number, options: TraceOptions = {}) {
  const initial = config(seed, count);
  const random = strategyRandom(seed, count);
  const stream = createHash("sha256");
  let state = createInitialGame(seed, initial.playerNames, initial.seats);
  let step = 0, accepted = 0, refused = 0, firstWin = 0;
  const phases = new Set<GameState["phase"]["kind"]>();
  const record = (input: Attempt | null, after: GameState) => {
    stream.update(JSON.stringify(input) + "\n");
    if (input) { step++; if (input.accepted) accepted++; else refused++; }
    phases.add(after.phase.kind);
    options.observe?.({ step, accepted, input, state: after });
  };
  record(null, state);
  let frontier = 0, lastProgress = 0;
  const probed = new Set<GameState["phase"]["kind"]>();
  while (!firstWin && accepted < (options.prefix ?? LIMIT)) {
    if (state.phase.kind === "gameOver") { firstWin = accepted; break; }
    // Probe a wrong phase or seat periodically; an unauthorized input never reaches the reducer.
    if (accepted % 31 === 0) {
      const seat = state.turnOrder.find(id => id !== state.activePlayerId)!;
      const action: GameAction = { type: "rollMovement" };
      assert.equal(canAct(state, action, seat), false);
      record({ seat, action, authorized: false, accepted: false }, state);
    }
    if (!probed.has(state.phase.kind)) {
      probed.add(state.phase.kind);
      const seat = currentActor(state);
      const wrongPhase: GameAction = state.phase.kind === "turnComplete" ? { type:"rollMovement" } : { type:"endTurn" };
      assert.equal(canAct(state, wrongPhase, seat), false);
      record({ seat, action:wrongPhase, authorized:false, accepted:false }, state);
      let bad: GameAction | undefined;
      switch (state.phase.kind) {
        case "awaitingRoll":
        case "turnComplete": bad = { type:"useMapScroll", instanceId:"absent" }; break;
        case "battle": bad = { type:"submitScrollChoice", side:state.phase.battle.aPlayerId === seat ? "a" : "b", instanceIds:["absent"] }; break;
        case "shop": bad = { type:"buyShopOffer", offerId:-1 }; break;
        case "tradeOffer": bad = { type:"submitTradeOffer", side:seat === state.phase.trade.aPlayerId ? "a" : "b",
          gold:-1,scrollInstanceIds:[],equipmentInstanceIds:[] }; break;
      }
      if (bad) {
        assert.ok(canAct(state, bad, seat));
        const rejected = gameReducer(state, bad);
        assert.strictEqual(rejected, state, "invalid parameters returned a new state");
        record({ seat, action:bad, authorized:true, accepted:false }, rejected);
      }
    }
    const progress = Math.max(...Object.values(state.players).map(p => {
      const regions = state.map.regions;
      const i = regions.findIndex(r => r.id === state.map.tiles[p.position].region);
      const stage = p.stageProgress[regions[i].id];
      return i * 100 + Math.min(stage.laps, 10) * 2 + Number(stage.bossKeyPurchased);
    }));
    if (progress > frontier) { frontier = progress; lastProgress = accepted; }
    state = selectStep(state, random, accepted - lastProgress > 400, record);
  }
  if (state.phase.kind === "gameOver") firstWin = accepted;
  if (options.prefix === undefined) {
    assert.ok(firstWin > 0, `seed=${seed} seats=${count} exceeded ${LIMIT} accepted actions at ${state.phase.kind}`);
    assert.equal(state.phase.kind, "gameOver", "full policy can restart only after gameOver");
    const seat = initial.seats[0];
    const action: GameAction = { type: "restart", seed: (seed + 1) >>> 0 };
    assert.ok(canAct(state, action, seat));
    const oldNext = state.nextEventId;
    const next = gameReducer(state, action);
    assert.notStrictEqual(next, state);
    assert.equal(next.lastEvents[0].id, oldNext);
    record({ seat, action, authorized: true, accepted: true }, next);
    state = selectStep(next, random, false, record);
    assert.ok(accepted <= LIMIT, "restart and its first action exceeded the accepted-input limit");
  }
  return { seed, count, accepted, refused, steps: step, winAt: firstWin,
    finalPhase: state.phase.kind, phases: [...phases].sort(), inputHash: stream.digest("hex") };
}
