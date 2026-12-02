import { createElement, Fragment } from "react";
import { renderToStaticMarkup } from "react-dom/server";
import { describe, expect, it } from "vitest";
import { SCROLLS } from "../../game/content/scrolls";
import { EQUIPMENT } from "../../game/content/equipment";
import { createInitialGame } from "../../game/engine";
import { viewFor } from "../../game/multiplayer";
import type { GameEvent, PlayerId } from "../../game/types";
import { ActionDock } from "../ActionDock";
import { pendingDecision, PhaseOverlayRouter, presentationReady } from "../PhaseOverlayRouter";
import type { Playback } from "../shared";

function narration(id: number): GameEvent {
  return { id, type: "narration", text: `事件 ${id}` };
}

describe("阶段弹窗揭示边界", () => {
  it("前置事件仍在当前或待播队列中时保持隐藏", () => {
    expect(presentationReady({
      event: narration(10),
      pending: [narration(11), narration(12)],
    }, 11)).toBe(false);
  });

  it("前置事件播完后立即揭示，不等待后续结果旁白", () => {
    expect(presentationReady({
      event: narration(12),
      pending: [narration(13)],
    }, 11)).toBe(true);
  });

  it("没有边界的旧状态立即可见", () => {
    expect(presentationReady({
      event: narration(1),
      pending: [narration(2)],
    })).toBe(true);
  });

  it("交易确认弹层按席位显示完整牌名或逐张牌背，旁观行动区等待当事人", () => {
    const state = createInitialGame(7011, {}, ["player1", "player2", "player3"]);
    state.phase = { kind: "tradeConfirmation", trade: {
      aPlayerId: "player1", bPlayerId: "player2", tileIndex: 0,
      offerA: { gold: 7, scrolls: [{ instanceId: "s-1", kind: "plunder" }], equipment: [] },
      offerB: { gold: 13, scrolls: [{ instanceId: "s-2", kind: "guard" }],
        equipment: [{ instanceId: "e-1", kind: "sword" }] },
      confirmationA: "pending", confirmationB: "pending",
    } };
    const playback: Playback = {
      event: null, caption: undefined, pending: [], seen: [], playing: false, progress: 0, remaining: 0, skip() {},
    };
    function render(viewerSeat: PlayerId) {
      const view = viewFor(state, viewerSeat);
      const shared = { state: view, viewerSeat, playback, dispatch() {} };
      return renderToStaticMarkup(createElement(Fragment, null,
        createElement(ActionDock, { ...shared, message: view.message.text, onOpenShop() {} }),
        createElement(PhaseOverlayRouter, {
          ...shared, lingeringBattle: null, decisionHidden: false, canRestart: false, onMinimizeDecision() {},
        }),
      ));
    }
    for (const seat of ["player1", "player2"] as const) {
      const html = render(seat);
      expect(html).toContain(SCROLLS.plunder.name);
      expect(html).toContain(SCROLLS.guard.name);
      expect(html).toContain("确认交易");
    }
    const html = render("player3");
    expect(html.match(/一张卷轴/g)).toHaveLength(2);
    expect(html).not.toContain(SCROLLS.plunder.name);
    expect(html).not.toContain(SCROLLS.guard.name);
    expect(html).toContain(EQUIPMENT.sword.name);
    expect(html).toContain("<strong>7</strong>");
    expect(html).toContain("<strong>13</strong>");
    expect(html).toContain("等待尚未确认的一方");
    expect(html).toContain("等待行动");
    expect(html).not.toContain("确认交易");
  });

  it("商会驿站选择可以最小化并恢复", () => {
    const state = createInitialGame(4);
    state.phase = {
      kind: "mapEventTravelChoice",
      choice: {
        playerId: "player1",
        targetTileIndex: 8,
        price: 100,
        eventKind: "commerceOutpost",
        effectIndex: 0,
      },
    };

    expect(pendingDecision(state)).toMatchObject({ label: "继续商会驿站行程" });
  });

  it("调和选择可以最小化并恢复", () => {
    const state = createInitialGame(5);
    state.phase = {
      kind: "mapEventHarmonyChoice",
      choice: {
        playerId: "player1",
        amount: 1,
        eventKind: "harmony",
        effectIndex: 0,
      },
    };

    expect(pendingDecision(state)).toMatchObject({ label: "继续调和攻防" });
  });
});
