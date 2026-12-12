import assert from "node:assert/strict";
import { mkdirSync, writeFileSync } from "node:fs";
import { dirname, resolve } from "node:path";
import { createInitialGame, gameReducer } from "../src/game/engine";
import { currentActor } from "../src/game/multiplayer";
import type { GameAction, PlayerId } from "../src/game/types";
import { selectStep, strategyRandom, type Attempt } from "./wo10/policy";
import { hasher, snapshot } from "./wo10/trace";

// WO10 的联机策略允许双方任选提交顺序。本机固定一席为房主，只接受当前窗口对应的操作。
const seats: PlayerId[] = ["player1", "player2"];
const seeds = [52, 108, 1, 2, 3, 15, 24, 175, 564, 916, 815621826, 1829526068];

function playLocal(seed: number) {
  const random = strategyRandom(seed, seats.length);
  const digest = hasher();
  const steps: [GameAction, string][] = [];
  let state = createInitialGame(seed, {}, seats);
  while (state.phase.kind !== "gameOver") {
    assert.ok(steps.length < 11000, `Seed ${seed} did not finish`);
    const actor = currentActor(state);
    let selected: Attempt | undefined;
    // 双方均可操作时重新选取当前席位的合法动作。策略随机数与游戏的骰子互相独立。
    for (let attempt = 0; attempt < 512; attempt++) {
      const next = selectStep(state, random, steps.length >= 500, input => { selected = input; });
      if (selected?.seat !== actor) continue;
      state = next;
      steps.push([selected.action, digest(snapshot(state, seats))]);
      break;
    }
    assert.equal(selected?.seat, actor, `No local action for ${actor} in ${state.phase.kind}`);
  }
  const winner = state.phase.winnerId;
  const nextSeed = seed + 1;
  const fresh = gameReducer(state, { type: "restart", seed: nextSeed });
  const rolled = gameReducer(fresh, { type: "rollMovement" });
  assert.notStrictEqual(fresh, rolled);
  return { seed, steps, winner, nextSeed, restart: digest(snapshot(fresh, seats)), roll: digest(snapshot(rolled, seats)) };
}

const path = resolve(process.argv[2] ?? "node_modules/.cache/wo14-journeys.json");
const journeys = seeds.map(playLocal);
assert.ok(seats.every(seat => journeys.some(j => j.winner === seat)));
mkdirSync(dirname(path), { recursive: true });
writeFileSync(path, JSON.stringify(journeys) + "\n");
console.log(`WO14: ${journeys.length} local games, ${journeys.reduce((n, j) => n + j.steps.length, 0)} inputs before restart. ${path}`);
