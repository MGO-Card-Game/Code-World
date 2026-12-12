import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { closeSync, openSync, writeFileSync, writeSync } from "node:fs";
import { join } from "node:path";
import { handleDisconnectTimeout } from "../src/game/engine";
import { networkViewFor } from "../src/game/multiplayer";
import type { GameState, PlayerId } from "../src/game/types";
import { cloneGameState } from "../src/game/state";
import { PHASES } from "./wo10/auth-cases";
import { bossCases, rewardCases, tileRewardCases } from "./wo10/m2-rewards";
import { shopAndCasinoCases } from "./wo10/m3-cases";
import { mapEventCases } from "./wo10/m3-map-events";
import { mapScrollCases } from "./wo10/m3-map-scrolls";
import { pvpCases } from "./wo10/m3-pvp";
import { tradeCases } from "./wo10/m3-trading";
import { canonical, config, play } from "./wo10/trace";

const directory = process.argv[2];
assert.ok(directory, "Provide an output directory");
const sequences = [
  ...rewardCases(), ...tileRewardCases(), ...bossCases(), ...shopAndCasinoCases(),
  ...mapEventCases().sequences, ...mapScrollCases(), ...pvpCases(), ...tradeCases(),
];

// Start at every accepted step and try disconnecting each seat in turn,
// including bystanders, participants who already chose, and terminal games.
const phases = new Set<string>();
const output = openSync(join(directory, "timeouts.jsonl"), "w");
let cases = 0;
try {
  for (const { label, initial, steps } of sequences) {
    const states = [initial, ...steps.filter(step => step.accepted).map(step => step.expected.state)];
    for (const [index, state] of states.entries()) {
      phases.add(state.phase.kind);
      for (const seat of state.turnOrder) {
        const before = cloneGameState(state);
        if (!before.unavailablePlayerIds.includes(seat)) before.unavailablePlayerIds.push(seat);
        const expected = handleDisconnectTimeout(before, seat);
        const row = { label, index, seat, before, changed: expected !== before, expected };
        writeSync(output, JSON.stringify(row) + "\n");
        cases++;
      }
    }
  }
} finally {
  closeSync(output);
}
assert.deepEqual([...phases].sort(), [...PHASES].sort());
console.log(`WO16 reference: ${cases} timeout cases across ${phases.size} phases`);

// The peer protocol uses positional card backs. Never correlate these with
// the actual instance in a prior hand, in a trade, or in a third seat's log.
function peerView(state: GameState, seat: PlayerId) {
  const view = structuredClone(networkViewFor(state, seat, 1));
  const { gameId, ...board } = view.map;
  const backs = new Map<string, string>();
  for (const player of Object.values(view.players)) {
    if (player.id === seat) continue;
    player.scrolls.forEach((card, i) => {
      const key = `back-${player.id}-${i}`;
      backs.set(card.instanceId, key);
      card.instanceId = key;
    });
  }
  for (const event of view.lastEvents) {
    if ((event.type === "scrollGranted" || event.type === "scrollTransferred") && !event.kind) {
      event.instanceId = backs.get(event.instanceId) ?? `event-${event.id}`;
    }
  }
  const phase = view.phase;
  if (phase.kind === "tradeConfirmation" && ![phase.trade.aPlayerId, phase.trade.bPlayerId].includes(seat)) {
    for (const offer of [phase.trade.offerA, phase.trade.offerB]) {
      offer.scrolls.forEach((card, index) => card.instanceId = "offer-" + index);
    }
  }
  if (phase.kind === "equipmentChoice" && phase.choice.playerId !== seat) Reflect.deleteProperty(phase.choice, "resume");
  if (phase.kind === "mapEventNotice" && phase.notice.playerId !== seat) delete phase.notice.resume;
  if (phase.kind === "scrollDiscardChoice" && phase.choice.targetPlayerId !== seat ||
      phase.kind === "mapEventScrollChoice" && phase.choice.playerId !== seat) phase.choice.candidateIds = [];
  return { ...view, map: board };
}

// Two games per size, covering every winner and a confirmed trade at each
// size. The host supplies the seed for the first hand after victory too.
const coverage = new Set<string>();
const winners = new Set<string>();
const trades = new Set<number>();
const games = [[2, 3082780638], [2, 46], [3, 108], [3, 815621826], [4, 1829526068], [4, 108]];
for (const [count, seed] of games) {
  const { seats } = config(seed, count);
  assert.equal(seats[0], "player1");
  const rows: string[] = [];
  const summary = play(seed, count, {
    observe({ state, input }) {
      coverage.add(state.phase.kind);
      if (state.phase.kind === "gameOver") winners.add(state.phase.winnerId);
      if (state.phase.kind === "tradeConfirmation") trades.add(count);
      if (!input) {
        const names = Object.fromEntries(seats.map(id => [id, state.players[id].name]));
        rows.push(JSON.stringify({ seed, names, seats }));
      }
      const views = Object.fromEntries(seats.map(id => [id, peerView(state, id)]));
      const hash = createHash("sha256").update(canonical({ state, views })).digest("hex");
      const action = input?.action.type === "restart" ? { type: "restart" } : input?.action;
      rows.push(JSON.stringify({ seat: input?.seat, action, accepted: input?.accepted, hash }));
    },
  });
  rows.push(JSON.stringify({ end: true, ...summary }));
  writeFileSync(join(directory, `game-${count}-${seed}.jsonl`), rows.join("\n") + "\n");
  console.log(`WO16 reference: ${count} seats, seed ${seed}, ${summary.steps} requests`);
}
assert.deepEqual([...coverage].sort(), [...PHASES].sort());
assert.equal(winners.size, 4);
assert.equal(trades.size, 3);
writeFileSync(join(directory, "games.json"), JSON.stringify(games));
