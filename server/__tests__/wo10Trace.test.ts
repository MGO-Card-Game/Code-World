import { describe, expect, it } from "vitest";
import { canAct } from "../../src/game/multiplayer";
import { createInitialGame, gameReducer } from "../../src/game/engine";
import { PHASES, PROBES } from "../../scripts/wo10/auth-cases";
import { canonical, config, hasher, play, SEEDS, snapshot } from "../../scripts/wo10/trace";
import type { GameState } from "../../src/game/types";

describe("WO10 reference policy", () => {
  it("pins a common 16-seed matrix and exercises both sides of every sided permission", () => {
    expect(SEEDS).toHaveLength(16);
    expect(new Set(SEEDS.map(seed => seed || 0x9e3779b9)).size).toBe(16);
    expect(PHASES).toHaveLength(25);
    expect(new Set(PROBES.map(p=>p.type)).size).toBe(33);
    for (const a of PROBES) if ("side" in a)
      expect(PROBES).toContainEqual({...a,side:a.side === "a" ? "b" : "a"});
  });
  it("keeps rejected input byte-equivalent and permits exactly one post-win restart", () => {
    const count=2, seed=108;
    const seats=config(seed,count).seats;
    let prior: GameState | undefined;
    let rejected=0, restarts=0;
    const game=play(seed,count,{observe:({input,state})=>{
      if (prior && input) {
        expect(input.authorized).toBe(canAct(prior,input.action,input.seat));
        if (!input.accepted) { expect(state).toBe(prior); rejected++; }
        if (input.action.type === "restart") {
          expect(prior.phase.kind).toBe("gameOver");
          expect(input.seat).toBe(seats[0]);
          expect(state.lastEvents[0].id).toBe(prior.nextEventId);
          restarts++;
        }
      }
      prior=state;
    }});
    expect(rejected).toBeGreaterThan(0);
    expect(restarts).toBe(1);
    expect(game.accepted).toBe(game.winAt+2);
  });
  it("repeats prefixes and hashes every seat even when only one seat can act", () => {
    for (const count of [2,3,4]) {
      expect(play(72,count,{prefix:8})).toEqual(play(72,count,{prefix:8}));
    }
    const seats=config(108,2).seats;
    const state=createInitialGame(108,{},seats);
    const next=gameReducer(state,{type:"rollMovement"});
    const obs=snapshot(next,seats);
    const hash=hasher();
    const before=hash(obs);
    expect(Object.isFrozen(next.map.tiles[0])).toBe(true);
    obs.views[seats[0]]={...obs.views[seats[0]],message:{text:"hidden channel changed"}};
    expect(hash(obs)).not.toBe(before);
    expect(canonical({absent:undefined,key:null})).toBe('{"key":null}');
  });
});
