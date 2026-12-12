import { randomInt } from "node:crypto";
import { createInitialGame, gameReducer, handleDisconnectTimeout } from "../src/game/engine";
import { canAct, currentActor, networkViewFor } from "../src/game/multiplayer";
import type { GameAction, GameState, PlayerId } from "../src/game/types";
import {
  ROOM_CODE_ALPHABET,
  ROOM_CODE_LENGTH,
  type PlayerCount,
  type RoomView,
  type ServerMessage,
} from "../src/net/protocol";

/**
 * 房间注册表。
 *
 * 刻意不依赖 WebSocket——只依赖 Connection 这个只有 send/close 的接口，
 * 因此整套房间逻辑（建房、入座、重连、授权、裁剪广播、回收）都能脱离网络单元测试。
 */

export interface Connection {
  send(message: ServerMessage): void;
  close(): void;
}

interface Seat {
  seat: PlayerId;
  name: string;
  token: string;
  connection: Connection | null;
  connected: boolean;
}

interface Room {
  code: string;
  soloDebug: boolean;
  seats: Seat[];
  capacity: PlayerCount;
  hostToken: string;
  /** 房主开始游戏后才创建，此前为 null（status: waiting） */
  state: GameState | null;
  gameId: number;
  lastActivity: number;
}

export interface JoinResult {
  ok: true;
  roomCode: string;
  seat: PlayerId;
}

export interface FailResult {
  ok: false;
  message: string;
}

export type ActionOutcome = { ok: true } | FailResult;

const SEATS: PlayerId[] = ["player1", "player2", "player3", "player4"];
const MAX_NAME_LENGTH = 16;
/** 全员掉线超过这个时长的房间会被回收 */
export const ROOM_TTL_MS = 10 * 60 * 1000;
export const DISCONNECT_GRACE_MS = 30_000;

function sanitizeName(raw: string, fallback: string) {
  const trimmed = raw.trim().slice(0, MAX_NAME_LENGTH);
  return trimmed.length > 0 ? trimmed : fallback;
}

export class RoomStore {
  private rooms = new Map<string, Room>();
  /** 反查：一条连接坐在哪个房间的哪个位子 */
  private bySocket = new Map<Connection, { code: string; token: string }>();
  private disconnectTimers = new Map<string, ReturnType<typeof setTimeout>>();

  constructor(private now: () => number = Date.now) {}

  private generateCode() {
    // 碰撞就重来。5 位 32 进制约 3355 万组合，实际几乎不会撞
    for (let attempt = 0; attempt < 50; attempt += 1) {
      let code = "";
      for (let index = 0; index < ROOM_CODE_LENGTH; index += 1) {
        code += ROOM_CODE_ALPHABET[randomInt(ROOM_CODE_ALPHABET.length)];
      }
      if (!this.rooms.has(code)) return code;
    }
    throw new Error("房间码空间耗尽");
  }

  createRoom(
    connection: Connection,
    playerName: string,
    playerToken: string,
    capacity: PlayerCount = 2,
    soloDebug = false,
  ): JoinResult | FailResult {
    if (!playerToken) return { ok: false, message: "缺少身份凭证" };
    if (![2, 3, 4].includes(capacity)) return { ok: false, message: "房间人数必须为 2–4 人" };
    if (soloDebug && capacity !== 2) return { ok: false, message: "单人调试固定使用两个席位" };
    this.detach(connection);

    const code = this.generateCode();
    const name = sanitizeName(playerName, "赤焰旅者");
    const room: Room = {
      code,
      soloDebug,
      capacity,
      hostToken: playerToken,
      seats: [
        {
          seat: "player1",
          name,
          token: playerToken,
          connection,
          connected: true,
        },
      ],
      state: soloDebug ? createInitialGame(undefined, { player1: name }, ["player1", "player2"]) : null,
      gameId: soloDebug ? 1 : 0,
      lastActivity: this.now(),
    };
    this.rooms.set(code, room);
    this.bySocket.set(connection, { code, token: playerToken });
    this.broadcast(room);
    return { ok: true, roomCode: code, seat: "player1" };
  }

  joinRoom(
    connection: Connection,
    roomCode: string,
    playerName: string,
    playerToken: string,
  ): JoinResult | FailResult {
    if (!playerToken) return { ok: false, message: "缺少身份凭证" };
    const code = roomCode.trim().toUpperCase();
    const room = this.rooms.get(code);
    if (!room) return { ok: false, message: "房间不存在" };

    this.detach(connection);
    room.lastActivity = this.now();

    // 先按 token 找老位子——这是重连，不是新玩家
    const existing = room.seats.find((seat) => seat.token === playerToken);
    if (existing) {
      this.clearDisconnectTimer(room.code, existing.token);
      if (existing.connection) {
        this.bySocket.delete(existing.connection);
        existing.connection.close();
      }
      existing.connection = connection;
      existing.connected = true;
      if (room.state) {
        room.state.unavailablePlayerIds = room.state.unavailablePlayerIds.filter(
          (id) => id !== existing.seat,
        );
      }
      existing.name = sanitizeName(playerName, existing.name);
      if (room.state) room.state.players[existing.seat].name = existing.name;
      this.bySocket.set(connection, { code, token: playerToken });
      this.broadcast(room, "presence");
      return { ok: true, roomCode: code, seat: existing.seat };
    }

    if (room.state) return { ok: false, message: "对局已经开始" };

    if (room.seats.length >= room.capacity) {
      return { ok: false, message: "房间已满" };
    }

    const seat = SEATS.find((candidate) => !room.seats.some((item) => item.seat === candidate))!;
    room.seats.push({
      seat,
      name: sanitizeName(playerName, "苍潮旅者"),
      token: playerToken,
      connection,
      connected: true,
    });
    this.bySocket.set(connection, { code, token: playerToken });

    this.broadcast(room);
    return { ok: true, roomCode: code, seat };
  }

  startGame(connection: Connection): ActionOutcome {
    const located = this.locate(connection);
    if (!located) return { ok: false, message: "尚未加入房间" };
    const { room, seat } = located;
    if (seat.token !== room.hostToken) return { ok: false, message: "只有房主可以开始游戏" };
    if (room.state) return { ok: false, message: "对局已经开始" };
    if (room.seats.length < 2) return { ok: false, message: "至少需要两名玩家" };
    if (room.seats.some((item) => !item.connected)) {
      return { ok: false, message: "请等待所有玩家重新连接" };
    }

    const playerNames: Partial<Record<PlayerId, string>> = {};
    const playerIds = room.seats.map((item) => item.seat);
    for (const roomSeat of room.seats) playerNames[roomSeat.seat] = roomSeat.name;
    room.state = createInitialGame(undefined, playerNames, playerIds);
    room.gameId++;
    room.lastActivity = this.now();
    this.broadcast(room);
    return { ok: true };
  }

  applyAction(connection: Connection, action: GameAction, expectedSeat?: PlayerId): ActionOutcome {
    const located = this.locate(connection);
    if (!located) return { ok: false, message: "尚未加入房间" };
    const { room, seat } = located;
    if (!room.state) return { ok: false, message: "对局尚未开始" };

    if (action.type === "restart" && seat.token !== room.hostToken) {
      return { ok: false, message: "只有房主可以重新开局" };
    }
    if (action.type === "restart" && room.seats.some((item) => !item.connected)) {
      return { ok: false, message: "请等待所有玩家重新连接" };
    }

    // canAct 只管授权：阶段对不对、是不是他那一侧、是不是已经提交过
    const actor = room.soloDebug ? currentActor(room.state) : seat.seat;
    if (room.soloDebug && expectedSeat !== actor) {
      return { ok: false, message: "操作席位已切换，请按当前席位重新操作" };
    }
    if (!canAct(room.state, action, actor)) {
      return { ok: false, message: "现在还轮不到你做这个操作" };
    }

    // 合法性由引擎判断。动作没被接受时 gameReducer 原样返回传入的对象，
    // 这里据此回一条错误，而不是广播一个跟原来一模一样的状态让客户端干等
    const next = gameReducer(room.state, action);
    if (next === room.state) {
      return { ok: false, message: "这个操作现在不合法" };
    }

    room.state = next;
    if (action.type === "restart") room.gameId++;
    room.lastActivity = this.now();
    this.broadcast(room);
    return { ok: true };
  }

  /** 等待阶段访客可单独离席；房主离开或进行中的玩家退出会结束整局。 */
  leave(connection: Connection) {
    const located = this.locate(connection);
    if (!located) return;
    if (!located.room.state && located.seat.token !== located.room.hostToken) {
      this.clearDisconnectTimer(located.room.code, located.seat.token);
      located.room.seats = located.room.seats.filter(
        (seat) => seat.token !== located.seat.token,
      );
      this.bySocket.delete(connection);
      located.room.lastActivity = this.now();
      this.broadcast(located.room);
      return;
    }
    this.closeRoom(located.room, "有玩家主动离开，对局已结束");
  }

  /** 网络断开：保留位子，等待带同一 token 重连 */
  disconnect(connection: Connection) {
    const located = this.locate(connection);
    this.bySocket.delete(connection);
    if (!located) return;
    const { room, seat } = located;
    if (seat.connection !== connection) return;
    seat.connection = null;
    seat.connected = false;
    if (room.state && !room.soloDebug && !room.state.unavailablePlayerIds.includes(seat.seat)) {
      room.state.unavailablePlayerIds.push(seat.seat);
    }
    room.lastActivity = this.now();
    this.broadcast(room, "presence");
    if (room.state && !room.soloDebug) this.scheduleDisconnectTimeout(room, seat);
  }

  /** 回收全员掉线且超时的房间。由服务器定时调用 */
  sweep(ttlMs = ROOM_TTL_MS) {
    const deadline = this.now() - ttlMs;
    for (const room of [...this.rooms.values()]) {
      const anyoneOnline = room.seats.some((seat) => seat.connected);
      if (anyoneOnline) continue;
      if (room.lastActivity > deadline) continue;
      this.closeRoom(room, "房间因长时间无人而关闭");
    }
  }

  get size() {
    return this.rooms.size;
  }

  /** 仅供测试与运维检查 */
  peek(code: string) {
    return this.rooms.get(code);
  }

  private closeRoom(room: Room, reason: string) {
    for (const seat of room.seats) {
      this.clearDisconnectTimer(room.code, seat.token);
      if (seat.connection) {
        seat.connection.send({ type: "roomClosed", reason });
        this.bySocket.delete(seat.connection);
      }
    }
    this.rooms.delete(room.code);
  }

  private detach(connection: Connection) {
    this.disconnect(connection);
  }

  private disconnectTimerKey(code: string, token: string) {
    return `${code}:${token}`;
  }

  private clearDisconnectTimer(code: string, token: string) {
    const key = this.disconnectTimerKey(code, token);
    const timer = this.disconnectTimers.get(key);
    if (timer) clearTimeout(timer);
    this.disconnectTimers.delete(key);
  }

  private scheduleDisconnectTimeout(room: Room, seat: Seat) {
    this.clearDisconnectTimer(room.code, seat.token);
    const key = this.disconnectTimerKey(room.code, seat.token);
    const timer = setTimeout(() => {
      this.disconnectTimers.delete(key);
      const currentRoom = this.rooms.get(room.code);
      const currentSeat = currentRoom?.seats.find((item) => item.token === seat.token);
      if (!currentRoom?.state || !currentSeat || currentSeat.connected) return;
      const next = handleDisconnectTimeout(currentRoom.state, currentSeat.seat);
      if (next === currentRoom.state) return;
      currentRoom.state = next;
      currentRoom.lastActivity = this.now();
      this.broadcast(currentRoom);
    }, DISCONNECT_GRACE_MS);
    timer.unref?.();
    this.disconnectTimers.set(key, timer);
  }

  private locate(connection: Connection) {
    const ref = this.bySocket.get(connection);
    if (!ref) return null;
    const room = this.rooms.get(ref.code);
    if (!room) return null;
    const seat = room.seats.find((item) => item.token === ref.token);
    if (!seat) return null;
    return { room, seat };
  }

  private viewOf(room: Room, seat: Seat): RoomView {
    const debugState = room.soloDebug ? room.state : null;
    const viewer = debugState ? currentActor(debugState) : seat.seat;
    return {
      code: room.code,
      ...(room.soloDebug && { soloDebug: true as const }),
      status: room.state ? "playing" : "waiting",
      seat: viewer,
      hostSeat: room.seats.find((item) => item.token === room.hostToken)?.seat ?? "player1",
      capacity: room.capacity,
      members: debugState ? debugState.turnOrder.map((id) => ({
        seat: id, name: debugState.players[id].name, connected: seat.connected,
      })) : room.seats.map((item) => ({
        seat: item.seat,
        name: item.name,
        connected: item.connected,
      })),
      // 每个人拿到的是按自己裁剪过的状态，不是同一份
      state: room.state ? networkViewFor(room.state, viewer, room.gameId) : null,
    };
  }

  private broadcast(room: Room, change: "game" | "presence" = "game") {
    for (const seat of room.seats) {
      if (!seat.connection) continue;
      const view = this.viewOf(room, seat);
      // A presence update is not a second action. Do not requeue the last
      // reward when other players disconnect after this seat has rejoined.
      if (change === "presence" && view.state) view.state.lastEvents = [];
      seat.connection.send({ type: "roomState", room: view });
    }
  }
}
