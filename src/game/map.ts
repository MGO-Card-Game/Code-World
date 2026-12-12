import type {
  GameMap,
  MapRegion,
  MapRegionId,
  MapTile,
  TileType,
} from "./types";
import { isCombatTile } from "./types";

/** 12×6 矩形外框恰好有 32 个格子，三个阶段各占一圈。 */
export const MAP_COLUMNS = 12;
export const MAP_REGION_SIZE = 32;
/** 扩图前的 26 个随机功能格保持原配额；新增位置暂用普通战斗格填充。 */
export const MAP_EXPANSION_BATTLE_TILES = 4;
const MAP_RANDOM_TILE_COUNT = MAP_REGION_SIZE - 2 - MAP_EXPANSION_BATTLE_TILES;
/** 每局有一半概率生成一对神秘隧道。 */
export const MAP_TUNNEL_PAIR_CHANCE = 0.5;

export interface TileCountRange {
  min: number;
  max: number;
}

export type RandomTileType = Exclude<TileType, "start" | "boss" | "gate">;
export type QuotaTileType = Exclude<RandomTileType, "tunnel">;

/**
 * 每个区域独立满足这组上下限，避免某一类格子全部挤在同一段路上。
 * 守关门和阶段营地占用的格子不计入这些数量。
 *
 * 加类型时要连带核对可行性：min 合计必须 ≤ 区域容量 ≤ max 合计，
 * 否则 chooseCounts 会抛「地图格数量规则无法填满」。
 * 现在是 min 23、max 29，原随机功能格容量保持为 26；扩出的 4 格另行填入普通战斗。
 * 泉水与商店固定两个；商店增加的名额从宝箱配额中划出。
 */
export const MAP_TILE_LIMITS: Record<QuotaTileType, TileCountRange> = {
  battle: { min: 6, max: 8 },
  elite: { min: 2, max: 3 },
  event: { min: 7, max: 9 },
  treasure: { min: 3, max: 4 },
  blessing: { min: 1, max: 1 },
  spring: { min: 2, max: 2 },
  shop: { min: 2, max: 2 },
};

export const MAP_REGIONS: MapRegion[] = [
  {
    id: "foothill", name: "山脚荒径", startIndex: 0, endIndex: 31,
    gateIndex: 0, entryIndex: 1, bossEnemyId: "banditChief",
    bossEquipmentFloor: "SR",
    requirements: [{ type: "laps", target: 2, label: "绕场 2 圈" }],
  },
  {
    id: "mountainside", name: "云雾山腰", startIndex: 32, endIndex: 63,
    gateIndex: 32, entryIndex: 33, bossEnemyId: "frostFang",
    bossEquipmentFloor: "SR",
    requirements: [{ type: "laps", target: 3, label: "绕场 3 圈" }],
  },
  {
    id: "summit", name: "雷鸣峰顶", startIndex: 64, endIndex: 95,
    gateIndex: 64, entryIndex: 65, bossEnemyId: "dragon",
    // 山顶没有额外阶段任务；抵达守关门后只需购买钥匙即可挑战巨龙。
    // 也不设装备保底：击败巨龙直接结束对局，那一战不发战利品。
    requirements: [],
  },
];

const RANDOM_TYPES = Object.keys(MAP_TILE_LIMITS) as QuotaTileType[];

export const MAP_TILE_LABELS: Record<MapRegionId, Record<RandomTileType, string[]>> = {
  foothill: {
    battle: ["林间伏击", "岩坡兽影", "荒径阻敌", "旧道守卫"],
    elite: ["荒径凶兽", "岩坡异种", "林深咆哮", "旧道恶徒"],
    event: ["岔路奇遇", "风蚀石门", "旅人营火", "迷雾路标"],
    treasure: ["旧木宝箱", "遗落行囊", "石缝秘藏", "猎人补给"],
    blessing: ["古树赐福", "晨曦祭坛", "山灵石龛", "荒径圣印"],
    spring: ["微光泉水", "林间清泉", "苔石水潭", "山脚驿泉"],
    shop: ["荒径商栈", "旧道货亭", "旅商帐篷", "林间市集"],
    tunnel: ["神秘隧道"],
  },
  mountainside: {
    battle: ["峭壁伏击", "古道守卫", "云中兽影", "断桥强敌"],
    elite: ["峭壁凶兽", "云中异种", "断桥恶客", "古道悍匪"],
    event: ["悬崖栈道", "回声洞窟", "失落祭坛", "云海幻景"],
    treasure: ["旅者遗物", "封印宝匣", "古道秘藏", "商队遗物"],
    blessing: ["云中古坛", "风语石龛", "先民圣印", "雾隐祷所"],
    spring: ["半山泉眼", "雾隐清潭", "石壁灵泉", "云杉水涧"],
    shop: ["云腰商栈", "悬崖货亭", "行商营帐", "雾中市集"],
    tunnel: ["神秘隧道"],
  },
  summit: {
    battle: ["雷脊伏击", "峰顶守卫", "龙巢爪牙", "风暴强敌"],
    elite: ["雷脊凶兽", "龙巢异种", "风暴悍将", "峰顶恶灵"],
    event: ["雷鸣山口", "断裂天梯", "先民石碑", "风暴之眼"],
    treasure: ["古代秘藏", "登顶补给", "龙裔宝匣", "云巅遗物"],
    blessing: ["雷霆祭坛", "星辉石龛", "峰顶圣印", "龙脉祷所"],
    spring: ["云上清泉", "雷霆圣泉", "峰顶雪池", "龙眠水潭"],
    shop: ["峰顶商栈", "天梯货亭", "登顶商队", "云巅市集"],
    tunnel: ["神秘隧道"],
  },
};

function normalizeSeed(seed: number) {
  const value = seed >>> 0;
  return value === 0 ? 0x9e3779b9 : value;
}

function makeRandom(seed: number) {
  let value = normalizeSeed(seed);
  return () => {
    value ^= value << 13;
    value ^= value >>> 17;
    value ^= value << 5;
    value = normalizeSeed(value);
    return value / 0x100000000;
  };
}

function randomIndex(random: () => number, length: number) {
  return Math.floor(random() * length);
}

function shuffle<T>(items: T[], random: () => number) {
  for (let index = items.length - 1; index > 0; index -= 1) {
    const swapIndex = randomIndex(random, index + 1);
    [items[index], items[swapIndex]] = [items[swapIndex], items[index]];
  }
  return items;
}

/** 在满足所有 min/max 的前提下，把区域剩余容量随机分配给各类型。 */
function chooseCounts(capacity: number, random: () => number) {
  const counts = Object.fromEntries(
    RANDOM_TYPES.map((type) => [type, MAP_TILE_LIMITS[type].min]),
  ) as Record<QuotaTileType, number>;
  let remaining = capacity - RANDOM_TYPES.reduce((sum, type) => sum + counts[type], 0);

  while (remaining > 0) {
    const available = RANDOM_TYPES.filter(
      (type) => counts[type] < MAP_TILE_LIMITS[type].max,
    );
    if (available.length === 0) {
      throw new Error(`地图格数量规则无法填满 ${capacity} 个位置`);
    }
    counts[available[randomIndex(random, available.length)]] += 1;
    remaining -= 1;
  }
  return counts;
}

/**
 * 按「战斗类」判定，精英格也算。
 * 连打三场，对手是不是精英对手感没有区别。
 */
function hasThreeBattlesInARow(types: TileType[]) {
  return types.some(
    (type, index) =>
      isCombatTile(type)
      && index >= 2
      && isCombatTile(types[index - 1])
      && isCombatTile(types[index - 2]),
  );
}

function makeTypePool(
  capacity: number,
  random: () => number,
  preceding: TileType[],
  additions: readonly TileType[] = [],
) {
  const counts = chooseCounts(capacity, random);
  const pool = [
    ...RANDOM_TYPES.flatMap((type) => Array<TileType>(counts[type]).fill(type)),
    ...additions,
  ];
  for (let attempt = 0; attempt < 80; attempt += 1) {
    shuffle(pool, random);
    if (!hasThreeBattlesInARow([...preceding, ...pool])) return pool;
  }
  // 稳定兜底：逐个挑选不会形成三连战斗的类型，保证生成不会卡死。
  const remaining = [...pool];
  const arranged: TileType[] = [];
  while (remaining.length > 0) {
    const context = [...preceding, ...arranged];
    let trailingBattles = 0;
    for (let index = context.length - 1; index >= 0; index -= 1) {
      if (!isCombatTile(context[index])) break;
      trailingBattles += 1;
    }
    const combatRemaining = remaining.filter(isCombatTile).length;
    const nonCombatRemaining = remaining.length - combatRemaining;
    const candidates = remaining
      .map((type, index) => ({ type, index }))
      .filter(({ type }) => trailingBattles < 2 || !isCombatTile(type))
      .filter(({ type }) => {
        const nextTrailing = isCombatTile(type) ? trailingBattles + 1 : 0;
        const combatAfter = combatRemaining - (isCombatTile(type) ? 1 : 0);
        const nonCombatAfter = nonCombatRemaining - (isCombatTile(type) ? 0 : 1);
        // 每个非战斗格都能再隔开至多两个战斗格；提前耗尽隔断会让尾部无解。
        return combatAfter <= (2 - nextTrailing) + nonCombatAfter * 2;
      });
    if (candidates.length === 0) {
      throw new Error("地图格排列无法避开连续三个战斗格");
    }
    const chosen = candidates[randomIndex(random, candidates.length)];
    arranged.push(chosen.type);
    remaining.splice(chosen.index, 1);
  }
  return arranged;
}

function makeRandomTile(
  id: number,
  region: MapRegionId,
  type: RandomTileType,
  random: () => number,
): MapTile {
  const labels = MAP_TILE_LABELS[region][type];
  const tile: MapTile = {
    id,
    region,
    type,
    label: labels[randomIndex(random, labels.length)],
  };
  if (type === "shop" || type === "tunnel") tile.safeZone = true;
  return tile;
}

export function generateMap(seed: number): GameMap {
  const normalized = normalizeSeed(seed);
  const random = makeRandom(normalized ^ 0xa511e9b3);
  const tiles: MapTile[] = [];

  for (const region of MAP_REGIONS) {
    const additions = Array<TileType>(MAP_EXPANSION_BATTLE_TILES).fill("battle");
    const types = makeTypePool(
      MAP_RANDOM_TILE_COUNT,
      random,
      ["gate", "start"],
      additions,
    );
    let poolIndex = 0;

    for (let id = region.startIndex; id <= region.endIndex; id += 1) {
      if (id === region.gateIndex) {
        tiles.push({
          id,
          region: region.id,
          type: "gate",
          label: region.id === "summit" ? "龙巢入口" : "守关之门",
          safeZone: true,
        });
      } else if (id === region.entryIndex) {
        const labels: Record<MapRegionId, string> = {
          foothill: "山脚营地",
          mountainside: "云腰营地",
          summit: "峰顶营地",
        };
        tiles.push({
          id,
          region: region.id,
          type: "start",
          label: labels[region.id],
          safeZone: true,
        });
      } else {
        const type = types[poolIndex] as RandomTileType;
        poolIndex += 1;
        tiles.push(makeRandomTile(id, region.id, type, random));
      }
    }
  }

  /*
    隧道使用独立随机流，并在基础地图完整生成后替换两格战斗格。这样没有隧道的
    旧种子不会因为多消耗一枚随机数而整张重排；两端又只会吃掉扩展出的战斗格配额。
  */
  const tunnelRandom = makeRandom(normalized ^ 0x6d2b79f5);
  if (tunnelRandom() < MAP_TUNNEL_PAIR_CHANCE) {
    const region = MAP_REGIONS[randomIndex(tunnelRandom, MAP_REGIONS.length)];
    const candidates = tiles.filter(
      (tile) => tile.region === region.id && tile.type === "battle",
    );
    for (let remaining = 2; remaining > 0; remaining -= 1) {
      const chosenIndex = randomIndex(tunnelRandom, candidates.length);
      const chosen = candidates.splice(chosenIndex, 1)[0];
      chosen.type = "tunnel";
      chosen.label = "神秘隧道";
      chosen.safeZone = true;
    }
  }

  return {
    seed: normalized,
    columns: MAP_COLUMNS,
    regions: MAP_REGIONS.map((region) => ({ ...region })),
    tiles,
  };
}

export function regionForPosition(map: Pick<GameMap, "tiles" | "regions">, position: number) {
  const tile = map.tiles[position];
  if (!tile) throw new Error(`地图位置 ${position} 不存在`);
  return map.regions.find((region) => region.id === tile.region)!;
}

export function tilesInRegion(map: GameMap, regionId: MapRegionId) {
  const region = map.regions.find((candidate) => candidate.id === regionId);
  if (!region) throw new Error(`地图区域 ${regionId} 不存在`);
  return map.tiles.slice(region.startIndex, region.endIndex + 1);
}
