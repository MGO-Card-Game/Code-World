import assert from "node:assert/strict";
import { mkdirSync, readFileSync, writeFileSync } from "node:fs";
import { join, resolve } from "node:path";
import { performance } from "node:perf_hooks";
import { createHash } from "node:crypto";
import { gameReducer } from "../src/game/engine";
import { cloneGameState } from "../src/game/state";
import { regionForPosition } from "../src/game/map";
import { landDirectlyAt } from "../src/game/movement";
import { settleActionResult } from "../src/game/actionResult";
import { authCase, PHASES, PROBES, spectatorEvidence, witnessKeys } from "./wo10/auth-cases";
import { bossCases, rewardCases, tileRewardCases } from "./wo10/m2-rewards";
import { shopAndCasinoCases } from "./wo10/m3-cases";
import { mapEventCases } from "./wo10/m3-map-events";
import { pvpCases } from "./wo10/m3-pvp";
import { tradeCases } from "./wo10/m3-trading";
import { mapScrollCases } from "./wo10/m3-map-scrolls";
import type { Attempt } from "./wo10/policy";
import { canonical, config, hasher, play, SEEDS, snapshot, VERSION, type Point, type Step } from "./wo10/trace";

function option(name: string) {
  const prefix = "--" + name + "=";
  return process.argv.slice(2).find(arg => arg.startsWith(prefix))?.slice(prefix.length);
}

const tier = option("tier") ?? "fast";
const output = option("out");
assert.ok(output, "supply --out=<output directory>");
const directory = resolve(output);
mkdirSync(directory, { recursive: true });
function save(file: string, data: unknown) {
  writeFileSync(join(directory, file), JSON.stringify(data, null, 2) + "\n");
}

const recipeFile = new URL("../docs/work-orders/reference/wo10-m1-witnesses.json", import.meta.url);
const requiredWitnesses = [...PHASES, "spectator/confirmed-card", "spectator/completed-card-trade"];
interface Recipes { version: number; cases: Record<string, Point> }
type Observation = ReturnType<typeof snapshot>;

// These prefixes cover the available native reducer. Full games use the
// independent frozen matrix and must reach victory regardless of native coverage.
const FAST_PREFIXES = [
  [108, 2, 6], [175, 2, 2],
  [0xffffffff, 2, 40], // Occupied event tile, PvP through round 16, penalty returns to the event.
  [0x6d2b79f5, 3, 2], [175, 3, 2],
  [3470057595, 4, 2], [72, 4, 2],
  [0x6d2b79f5, 4, 34], // Both sides confirm a trade on an occupied treasure tile.
] as const;

function authorityFixtures() {
  const recipes: Recipes = JSON.parse(readFileSync(recipeFile, "utf8"));
  assert.equal(recipes.version, VERSION);
  for (const label of requiredWitnesses) assert.ok(recipes.cases[label], "missing witness " + label);

  const groups = new Map<string, [string, Point][]>();
  for (const [label, origin] of Object.entries(recipes.cases)) {
    const key = origin.seed + "/" + origin.count;
    if (!groups.has(key)) groups.set(key, []);
    groups.get(key)!.push([label, origin]);
  }
  const witnesses: ReturnType<typeof authCase>[] = [];
  for (const entries of groups.values()) {
    const { seed, count } = entries[0][1];
    const pending = new Map(entries);
    play(seed, count, {
      prefix: Math.max(...entries.map(([, origin]) => origin.step)),
      observe(point) {
        if (point.input && !point.input.accepted) return;
        for (const [label, origin] of pending) {
          if (origin.step !== point.accepted) continue;
          assert.ok(witnessKeys(point.state, count, point.input?.action).includes(label), "stale witness " + label);
          witnesses.push(authCase(label, origin, point.state));
          pending.delete(label);
        }
      },
    });
    assert.equal(pending.size, 0, "unreached witness");
  }
  const codec = { numbers: [0, 1, 0.1, 0.10000000000000002, -0.5, 1e-12, 1e16],
    strings: ["@wo10:n:3fb999999999999a", "旅者/三", "a\nb"], absent: null };
  save("authority.json", { version: VERSION, probes: PROBES, cases: witnesses, codec,
    codecHash: createHash("sha256").update(canonical(codec)).digest("hex") });
  return witnesses.length;
}

function fast() {
  const witnessCount = authorityFixtures();
  save("rewards.json", [...rewardCases(), ...tileRewardCases()]);
  save("bosses.json", bossCases());
  save("commerce.json", shopAndCasinoCases());
  save("map-events.json", mapEventCases());
  save("pvp.json", pvpCases());
  save("trading.json", tradeCases());
  save("map-scrolls.json", mapScrollCases());
  const prefixes = [];
  for (const [seed, count, length] of FAST_PREFIXES) {
    const initial = config(seed, count);
    const steps: { input: Attempt | null; expected: Observation; sha256: string }[] = [];
    const digest = hasher();
    play(seed, count, {
      prefix: length,
      observe({ input, state }) {
        const expected = snapshot(state, initial.seats);
        steps.push({ input, expected, sha256: digest(expected) });
      },
    });
    prefixes.push({ initial, steps });
    const journal = [
      { version: VERSION, initial },
      ...steps.map(step => [step.input, step.sha256]),
      { end: true, steps: steps.length - 1, complete: false },
    ];
    writeFileSync(join(directory, `prefix-${count}-${seed}.jsonl`), journal.map(row => JSON.stringify(row)).join("\n") + "\n");
  }
  save("prefixes.json", prefixes);

  // Use the state after a real tunnel roll as the common starting point.
  // These are function-level tests; they do not count as complete games.
  play(175, 2, {
    prefix: 1,
    observe(point) {
      if (!point.input?.accepted) return;
      const state = point.state;
      const region = regionForPosition(state.map, state.players[state.activePlayerId].position);
      const landings = [region.entryIndex, region.gateIndex].map(position => {
        const draft = cloneGameState(state);
        const landing = landDirectlyAt(draft, draft.players[draft.activePlayerId], region, position);
        return { position, landing, state: draft };
      });
      const draft = cloneGameState(state);
      draft.lastEvents = [];
      const debt = { resolveTile: state.players[state.activePlayerId].position, checkEncounter: false };
      const settled = settleActionResult(draft, state, debt);
      save("movement.json", {
        origin: { seed: 175, count: 2, step: 1, reachable: true, method: "createInitialGame + rollMovement" },
        state, landings, debt, settled,
      });
    },
  });

  // Midgame restart is a directed test, never an eligible move in the full-game policy.
  const prelude: Attempt[] = [];
  play(108, 2, {
    prefix: 4,
    observe(point) {
      if (point.input?.accepted) prelude.push(point.input);
      if (point.accepted !== 4 || !point.input?.accepted) return;
      const initial = config(108, 2);
      const clockSeed = 315;
      const realClock = Date.now;
      try {
        Date.now = () => clockSeed;
        const action = { type: "restart" } as const;
        const next = gameReducer(point.state, action);
        assert.equal(next.lastEvents[0].id, point.state.nextEventId);
        save("restart.json", {
          origin: { seed: 108, count: 2, step: 4, reachable: true, method: "createInitialGame + gameReducer" },
          initial, prelude, state: point.state, action, clockSeed, expected: snapshot(next, initial.seats),
        });
      } finally {
        Date.now = realClock;
      }
    },
  });
  console.log(`Fast reference: ${witnessCount} TS witnesses, ${PHASES.length} phases, ${PROBES.length} action/side probes, ${prefixes.length} prefixes`);
}

function acceptance() {
  const recipes: Recipes = { version: VERSION, cases: {} };
  const games: ReturnType<typeof play>[] = [];
  const failures: { seed: number; count: number; pass: number; error: string }[] = [];
  const times: number[] = [];
  let spectator;
  for (const pass of [1, 2]) {
    const started = performance.now();
    for (const count of [2, 3, 4]) {
      for (const seed of SEEDS) {
        const initial = config(seed, count);
        const filename = join(directory, `trace-${count}-${seed}.jsonl`);
        const header = JSON.stringify({ version: VERSION, initial });
        const digest = hasher();
        try {
          const rows = pass === 1 ? [header] : readFileSync(filename, "utf8").trimEnd().split("\n");
          assert.equal(rows[0], header);
          let lastHash = "";
          let restarted = false;
          const game = play(seed, count, {
            observe(point) {
              if (point.input?.action.type === "restart") restarted = true;
              if (pass === 1 && !restarted && (!point.input || point.input.accepted)) {
                for (const label of witnessKeys(point.state, count, point.input?.action)) {
                  const old = recipes.cases[label];
                  if (old && old.step <= point.accepted) continue;
                  const origin = { seed, count, step: point.accepted };
                  recipes.cases[label] = origin;
                  if (label === "spectator/confirmed-card") {
                    spectator = { origin, inputIndex: point.step, input: point.input, seats: initial.seats, ...spectatorEvidence(point.state) };
                  }
                }
              }
              const hash = digest(snapshot(point.state, initial.seats));
              if (point.input && !point.input.accepted) assert.equal(hash, lastHash, "rejection mutated state or a seat view");
              lastHash = hash;
              const row = JSON.stringify([point.input, hash]);
              if (pass === 1) rows.push(row);
              else assert.equal(row, rows[point.step + 1], `seed=${seed} count=${count} input=${point.step} seat=${point.input?.seat}`);
            },
          });
          const trailer = JSON.stringify({ end: true, steps: game.steps, complete: true });
          if (pass === 1) {
            rows.push(trailer);
            writeFileSync(filename, rows.join("\n") + "\n");
            games.push(game);
          } else {
            assert.equal(rows.length, game.steps + 3); // header, initial state, inputs, trailer
            assert.equal(rows.at(-1), trailer);
          }
        } catch (error) {
          failures.push({ seed, count, pass, error: String(error) });
        }
      }
    }
    times.push((performance.now() - started) / 1000);
  }
  const distribution = [2, 3, 4].map(count => {
    const steps = games.filter(game => game.count === count).map(game => game.accepted).sort((a, b) => a - b);
    const percentile = (p: number) => steps[Math.ceil(p * steps.length) - 1] ?? null;
    return { count, games: steps.length, p50: percentile(0.5), p95: percentile(0.95), maximum: percentile(1) };
  });
  const missing = requiredWitnesses.filter(label => !recipes.cases[label]);
  save("witnesses.json", recipes);
  const summary = { tier, times, distribution, missing, failures, witnesses: Object.keys(recipes.cases).length, spectator };
  save("report.json", { ...summary, version: VERSION, seeds: SEEDS, games });
  console.log(JSON.stringify(summary, null, 2));
  assert.equal(failures.length, 0);
  assert.equal(missing.length, 0);
}

function firstDifference(expected: unknown, actual: unknown, path: string): object | null {
  if (expected === actual) return null;
  if (Array.isArray(expected) && Array.isArray(actual)) {
    if (expected.length !== actual.length) return { path: path + ".length", expected: expected.length, actual: actual.length };
    for (let i = 0; i < expected.length; i++) {
      const diff = firstDifference(expected[i], actual[i], `${path}[${i}]`);
      if (diff) return diff;
    }
    return null;
  }
  if (expected && actual && typeof expected === "object" && typeof actual === "object" && !Array.isArray(expected) && !Array.isArray(actual)) {
    const left = expected as Record<string, unknown>;
    const right = actual as Record<string, unknown>;
    for (const key of [...new Set([...Object.keys(left), ...Object.keys(right)])].sort()) {
      const diff = firstDifference(left[key], right[key], path + "." + key);
      if (diff) return diff;
    }
    return null;
  }
  return { path, expected: expected === undefined ? "<missing>" : expected, actual: actual === undefined ? "<missing>" : actual };
}

function diagnose() {
  const dumpFile = option("actual");
  const dump = dumpFile ? JSON.parse(readFileSync(dumpFile, "utf8")) : undefined;
  const count = Number(option("seats") ?? dump?.count);
  const seed = Number(option("seed") ?? dump?.seed);
  const at = Number(option("at") ?? dump?.step);
  assert.ok([2, 3, 4].includes(count) && Number.isInteger(seed) && Number.isSafeInteger(at) && at >= 0);
  let found = false;
  play(seed, count, {
    observe(point: Step) {
      if (point.step !== at) return;
      const expected = snapshot(point.state, config(seed, count).seats);
      save("expected.json", { input: point.input, step: at, expected, sha256: hasher()(expected) });
      if (dump) {
        assert.deepEqual([dump.seed, dump.count, dump.step], [seed, count, at], "dump belongs to another input");
        const diff = firstDifference(expected, dump.actual, "$");
        const decision = point.input?.accepted ?? true;
        const report = { seed, count, step: at, input: point.input, expectedAccepted: decision,
          actualAccepted: dump.accepted, actualAuthorized: dump.authorized, firstDifference: diff };
        save("first-difference.json", report);
        console.log(JSON.stringify(report, null, 2));
        if (diff || decision !== dump.accepted || (point.input?.authorized ?? true) !== dump.authorized) process.exitCode = 1;
      }
      found = true;
    },
  });
  assert.ok(found, "input beyond end of game");
}

switch (tier) {
  case "fast": fast(); break;
  case "acceptance": acceptance(); break;
  case "diagnose": diagnose(); break;
  default: throw new Error("Unknown tier " + tier);
}
