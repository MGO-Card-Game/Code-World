import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { readFileSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { createInitialGame, gameReducer } from "../src/game/engine";
import { canAct, currentActor, viewFor } from "../src/game/multiplayer";
import type { GameAction, PlayerId } from "../src/game/types";

interface Initial {
  seed: number;
  seats: PlayerId[];
  playerNames: Partial<Record<PlayerId, string>>;
}
interface Input {
  seat: PlayerId;
  action: GameAction;
}
interface Checkpoint {
  input: Input | null;
  phase: string;
  actor: PlayerId;
  rngSeed: number;
  nextEventId: number;
  sha256: string;
}

function replay(initial: Initial, inputs: (Input | null)[]) {
  let state = createInitialGame(initial.seed, initial.playerNames, initial.seats);
  const steps = inputs.map((input) => {
    if (input) {
      assert.ok(canAct(state, input.action, input.seat));
      const next = gameReducer(state, input.action);
      assert.notStrictEqual(next, state);
      state = next;
    }
    const views = Object.fromEntries(initial.seats.map((seat) => [seat, viewFor(state, seat)]));
    return { input, actor: currentActor(state), state, views };
  });
  return { initial, steps };
}

function sortKeys(_key: string, value: unknown) {
  if (!value || typeof value !== "object" || Array.isArray(value)) return value;
  const record = value as Record<string, unknown>;
  return Object.fromEntries(Object.keys(record).sort().map((key) => [key, record[key]]));
}

// The committed digests pin both the reference engine and the native port.
// Only the test runner consumes this file. The game ships the content catalog.
const file = new URL("../docs/work-orders/reference/wo10-seed-108.json", import.meta.url);
const { initial, checkpoints }: { initial: Initial; checkpoints: Checkpoint[] } = JSON.parse(readFileSync(file, "utf8"));
const baseline = replay(initial, checkpoints.map((c) => c.input));
for (const [i, { actor, state, views }] of baseline.steps.entries()) {
  const { input: _input, ...expected } = checkpoints[i];
  const sha256 = createHash("sha256").update(JSON.stringify({ actor, state, views }, sortKeys)).digest("hex");
  assert.deepStrictEqual({ phase: state.phase.kind, actor, rngSeed: state.rngSeed, nextEventId: state.nextEventId, sha256 },
    expected, "seed 108 checkpoint " + i);
}

function firstTurn(seed: number, actions: GameAction[]) {
  const config: Initial = { seed, seats: ["player2", "player1"], playerNames: { player2: "阿岚", player1: "小石" } };
  const seat = currentActor(createInitialGame(seed, config.playerNames, config.seats));
  return replay(config, [null, ...actions.map((action) => ({ seat, action }))]);
}

const directRoll: GameAction = { type: "submitScrollChoice", side: "a", instanceIds: [] };
const cases = [
  baseline,
  // An enemy-first battle, an equipment drop, and a tunnel use other RNG paths.
  firstTurn(72, [{ type: "rollMovement" }, ...Array<GameAction>(4).fill(directRoll), { type: "acknowledgePveReward" }, { type: "endTurn" }]),
  firstTurn(175, [{ type: "rollMovement" }, { type: "endTurn" }]),
  // Exercise unsigned normalization, the two independently salted map streams,
  // and a four-seat opening with non-default seat order and named players.
  ...[0, 0xffffffff, 0xa511e9b3, 0x6d2b79f5].map((seed) =>
    replay({ seed, seats: ["player3", "player1", "player4", "player2"], playerNames: { player3: "青松" } }, [null])),
];
const path = process.argv[2] ?? join(tmpdir(), "dicebound-wo10-reference.json");
writeFileSync(path, JSON.stringify(cases), "utf8");
console.log(`Seed 108: ${checkpoints.length} pinned checkpoints matched. Wrote ${cases.length} reference games to ${path}`);
