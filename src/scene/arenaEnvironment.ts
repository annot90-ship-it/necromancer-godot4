import * as THREE from 'three';
import {
  BOSS_ZONE_MIN_RADIUS,
  ISLAND_SHORE_RADIUS,
  MOB_LEVEL_SPECS,
  SAFE_ZONE_RADIUS,
} from './constants';
import { ProceduralTextureSet } from './textures';

const TERRAIN_RING_RADII = [
  0, 11, 22, 48, 86, 130, 178, 225, 268, 340, 420, 500, 580, 665, 748, 830,
  910, 990, 1070, 1150, 1228, 1310, 1390, 1470, 1550, 1630, 1708, 1785, 1865,
  1945, 2025, 2105, 2188, 2268, 2348, 2428, 2508, 2588, 2668, 2735, 2805,
  2870, 2916, 2960, 3100,
] as const;
const TERRAIN_SEGMENTS = 128;
const TERRAIN_STRIDE = TERRAIN_SEGMENTS + 1;
const TERRAIN_TAU = Math.PI * 2;
const STEPPE_GRASS_COLOR = new THREE.Color(0x4d8c3a);
const STEPPE_ROAD_COLOR = new THREE.Color(0x8d7757);
let terrainVertexPositions: Float32Array | null = null;

export interface ObstacleCollider {
  x: number;
  z: number;
  radius: number;
}

export interface ArenaEnvironmentHandle {
  group: THREE.Group;
  terrainMesh: THREE.Mesh;
  emberMeshes: THREE.Mesh[];
  daisRing: THREE.Mesh;
  safeBoundaryRing: THREE.Mesh;
  resolveObstacleCollision: (pos: THREE.Vector3, entityRadius: number) => boolean;
  hasObstacleNear: (x: number, z: number, radius: number) => boolean;
  updateAtmosphere: (
    dt: number,
    playerRadius: number,
    fogEnabled: boolean,
    visibilityDistance: number,
    scene: THREE.Scene
  ) => void;
  setShadowsEnabled: (enabled: boolean) => void;
  dispose: () => void;
}

function smoothstep(edge0: number, edge1: number, x: number): number {
  const t = Math.max(0, Math.min(1, (x - edge0) / (edge1 - edge0)));
  return t * t * (3 - 2 * t);
}

/**
 * Возвращает близость угла theta к одной из 4 главных дорог/перевалов (0, PI/2, PI, -PI/2).
 */
function getCardinalRoadFactor(theta: number, halfWidthRad: number): number {
  const quarter = Math.PI / 2;
  const nearest = Math.round(theta / quarter) * quarter;
  const diff = Math.abs(theta - nearest);
  return 1.0 - smoothstep(halfWidthRad * 0.45, halfWidthRad, diff);
}

export function getMountainPassFactor(x: number, z: number): number {
  const theta = Math.atan2(z, x);
  return getCardinalRoadFactor(theta, 0.2);
}

/**
 * Рельеф огромного острова (1-я зона 240м, зоны 2..6 по 480м, берег 2916м).
 */
function analyticGroundHeightAt(x: number, z: number): number {
  const r = Math.hypot(x, z);
  if (r <= SAFE_ZONE_RADIUS + 0.8) return 0;

  const theta = Math.atan2(z, x);
  const roadZone1 = getCardinalRoadFactor(theta, 0.085);
  const passZone5 = getCardinalRoadFactor(theta, 0.19);

  // 1. Зелёное предгорье (22..268 м)
  const hillBase =
    0.95 +
    Math.sin(x * 0.036) * Math.cos(z * 0.036) * 1.45 +
    Math.sin(r * 0.045) * 0.45;
  const steppeH = hillBase * (1 - roadZone1 * 0.78) + 0.28 * roadZone1;

  // 2. Пустошь (268..748 м)
  const wasteH =
    1.15 +
    Math.sin(x * 0.03) * Math.sin(z * 0.03) * 1.65 +
    Math.cos(theta * 6) * 0.7;

  // 3. Болото (748..1228 м)
  const swampH =
    -0.08 +
    Math.sin(x * 0.03) * Math.cos(z * 0.03) * 0.46 +
    Math.sin(theta * 8 + r * 0.018) * 0.28;

  // 4. Предгорье перед горами (1228..1708 м)
  const foothillProgress = smoothstep(1228, 1708, r);
  const foothillH =
    0.7 +
    foothillProgress * 4.8 +
    Math.sin(x * 0.028) * Math.cos(z * 0.028) * 1.25;

  // 5. Горы (1708..2188 м)
  const mountainEnv = Math.sin(smoothstep(1698, 2198, r) * Math.PI);
  const ridgeCrags = 0.68 + 0.32 * Math.sin(x * 0.042 + z * 0.038);
  const rawPeak = 5.4 + mountainEnv * 16.5 * ridgeCrags;
  const passPathHeight =
    4.6 * (1 - smoothstep(1708, 2188, r)) +
    1.8 * smoothstep(1708, 2188, r) +
    Math.sin(r * 0.05) * 0.25;
  const mountainH =
    rawPeak * (1 - passZone5 * 0.88) + passPathHeight * (passZone5 * 0.88);

  // 6. Берег (2188..2668 м)
  const coastProgress = smoothstep(2188, 2668, r);
  const coastStart = 4.6 * (1 - passZone5 * 0.65) + 1.8 * (passZone5 * 0.65);
  const coastH =
    coastStart * (1 - coastProgress) +
    0.9 * coastProgress +
    Math.sin(x * 0.032 + z * 0.028) * 0.55 * (1 - coastProgress * 0.65);

  // 7. Пляж острова (2668..2916 м)
  const beachProgress = smoothstep(2668, ISLAND_SHORE_RADIUS, r);
  const beachH =
    0.9 * (1 - beachProgress) -
    0.32 * beachProgress +
    Math.sin(theta * 14) * 0.14 * (1 - beachProgress);

  if (r < 268) {
    const w = smoothstep(SAFE_ZONE_RADIUS + 0.8, 34, r);
    const wNext = smoothstep(244, 268, r);
    return steppeH * w * (1 - wNext) + wasteH * wNext;
  }
  if (r < 748) {
    const wNext = smoothstep(716, 748, r);
    return wasteH * (1 - wNext) + swampH * wNext;
  }
  if (r < 1228) {
    const wNext = smoothstep(1196, 1228, r);
    return swampH * (1 - wNext) + foothillH * wNext;
  }
  if (r < 1708) {
    const wNext = smoothstep(1676, 1708, r);
    return foothillH * (1 - wNext) + mountainH * wNext;
  }
  if (r < 2188) {
    const wNext = smoothstep(2156, 2188, r);
    return mountainH * (1 - wNext) + coastH * wNext;
  }
  if (r < 2668) {
    const wNext = smoothstep(2636, 2668, r);
    return coastH * (1 - wNext) + beachH * wNext;
  }
  if (r <= ISLAND_SHORE_RADIUS + 10) {
    return beachH;
  }

  const seaDrop = smoothstep(
    ISLAND_SHORE_RADIUS + 10,
    ISLAND_SHORE_RADIUS + 110,
    r
  );
  return -0.32 - seaDrop * 4.5;
}

/**
 * Cache the exact Float32 vertex positions used by the rendered terrain mesh.
 * Collision sampling below interpolates these same triangles, not the source
 * analytic height field between sparsely sampled mesh vertices.
 */
function getTerrainVertexPositions(): Float32Array {
  if (terrainVertexPositions) return terrainVertexPositions;

  const positions = new Float32Array(
    TERRAIN_RING_RADII.length * TERRAIN_STRIDE * 3
  );
  for (let ring = 0; ring < TERRAIN_RING_RADII.length; ring++) {
    const radius = TERRAIN_RING_RADII[ring];
    for (let sector = 0; sector <= TERRAIN_SEGMENTS; sector++) {
      const angle = (sector / TERRAIN_SEGMENTS) * TERRAIN_TAU;
      const x = Math.cos(angle) * radius;
      const z = Math.sin(angle) * radius;
      const offset = (ring * TERRAIN_STRIDE + sector) * 3;
      positions[offset] = x;
      positions[offset + 1] = analyticGroundHeightAt(x, z);
      positions[offset + 2] = z;
    }
  }
  terrainVertexPositions = positions;
  return positions;
}

function triangleHeightAtXZ(
  x: number,
  z: number,
  ax: number, ay: number, az: number,
  bx: number, by: number, bz: number,
  cx: number, cy: number, cz: number
): number | null {
  const denominator =
    (bz - cz) * (ax - cx) + (cx - bx) * (az - cz);
  if (Math.abs(denominator) < 1e-10) return null;

  const wa =
    ((bz - cz) * (x - cx) + (cx - bx) * (z - cz)) / denominator;
  const wb =
    ((cz - az) * (x - cx) + (ax - cx) * (z - cz)) / denominator;
  const wc = 1 - wa - wb;
  const epsilon = 1e-5;

  if (
    wa < -epsilon || wb < -epsilon || wc < -epsilon ||
    wa > 1 + epsilon || wb > 1 + epsilon || wc > 1 + epsilon
  ) {
    return null;
  }
  return wa * ay + wb * by + wc * cy;
}

/**
 * Returns the visible terrain triangle height. Triangle order matches
 * buildPolarIslandGeometry(): (a,d,b) and (b,d,c).
 */
export function groundHeightAt(x: number, z: number): number {
  if (!Number.isFinite(x) || !Number.isFinite(z)) return 0;
  const radius = Math.hypot(x, z);
  const lastRadius = TERRAIN_RING_RADII[TERRAIN_RING_RADII.length - 1];
  if (radius > lastRadius) return analyticGroundHeightAt(x, z);

  // Binary search the radial interval; height sampling runs for many actors each frame.
  let low = 0;
  let high = TERRAIN_RING_RADII.length - 1;
  while (low + 1 < high) {
    const middle = (low + high) >>> 1;
    if (radius > TERRAIN_RING_RADII[middle]) low = middle;
    else high = middle;
  }
  const ring = low;

  let angle = Math.atan2(z, x);
  if (angle < 0) angle += TERRAIN_TAU;
  const sectorPosition = (angle / TERRAIN_TAU) * TERRAIN_SEGMENTS;
  const sector = Math.min(TERRAIN_SEGMENTS - 1, Math.floor(sectorPosition));
  const nextSector = sector + 1;

  const positions = getTerrainVertexPositions();
  const offsetA = (ring * TERRAIN_STRIDE + sector) * 3;
  const offsetD = (ring * TERRAIN_STRIDE + nextSector) * 3;
  const offsetB = ((ring + 1) * TERRAIN_STRIDE + sector) * 3;
  const offsetC = ((ring + 1) * TERRAIN_STRIDE + nextSector) * 3;

  const firstTriangle = triangleHeightAtXZ(
    x, z,
    positions[offsetA], positions[offsetA + 1], positions[offsetA + 2],
    positions[offsetD], positions[offsetD + 1], positions[offsetD + 2],
    positions[offsetB], positions[offsetB + 1], positions[offsetB + 2]
  );
  if (firstTriangle !== null) return firstTriangle;

  const secondTriangle = triangleHeightAtXZ(
    x, z,
    positions[offsetB], positions[offsetB + 1], positions[offsetB + 2],
    positions[offsetD], positions[offsetD + 1], positions[offsetD + 2],
    positions[offsetC], positions[offsetC + 1], positions[offsetC + 2]
  );
  return secondTriangle ?? analyticGroundHeightAt(x, z);
}

function getBiomeColor(
  r: number,
  x: number,
  z: number,
  y: number,
  out: THREE.Color
) {
  const theta = Math.atan2(z, x);
  const roadZone1 = getCardinalRoadFactor(theta, 0.085);
  const passZone5 = getCardinalRoadFactor(theta, 0.19);
  const noise =
    Math.sin(x * 0.05 + z * 0.04) * 0.032 +
    Math.cos(x * 0.022 - z * 0.028) * 0.024;

  if (r <= SAFE_ZONE_RADIUS + 1.0) {
    out.setHex(0x64748b);
  } else if (r <= 268) {
    // Saturated green steppe; only the road corridors blend toward earthy brown.
    out.copy(STEPPE_GRASS_COLOR);
    out.offsetHSL(noise * 0.025, 0.035, noise * 0.45);
    out.lerp(STEPPE_ROAD_COLOR, roadZone1 * 0.78);
  } else if (r <= 748) {
    const ember = Math.max(0, Math.sin(x * 0.05) * Math.cos(z * 0.05)) * 0.14;
    out.setRGB(
      0.38 + ember + noise,
      0.22 + ember * 0.35 + noise * 0.6,
      0.18 + noise * 0.5
    );
  } else if (r <= 1228) {
    out.setRGB(0.16 + noise * 0.5, 0.4 + noise, 0.24 + noise * 0.5);
  } else if (r <= 1708) {
    out.setRGB(0.38 + noise, 0.44 + noise, 0.52 + noise);
  } else if (r <= 2188) {
    const snow = smoothstep(9.0, 15.5, y) * (1 - passZone5 * 0.85);
    const rockR = 0.42 + snow * 0.48 + noise;
    const rockG = 0.46 + snow * 0.46 + noise;
    const rockB = 0.53 + snow * 0.44 + noise;
    const trailR = 0.54 + noise * 0.4;
    const trailG = 0.5 + noise * 0.4;
    const trailB = 0.42 + noise * 0.3;
    out.setRGB(
      rockR * (1 - passZone5 * 0.65) + trailR * (passZone5 * 0.65),
      rockG * (1 - passZone5 * 0.65) + trailG * (passZone5 * 0.65),
      rockB * (1 - passZone5 * 0.65) + trailB * (passZone5 * 0.65)
    );
  } else if (r <= 2668) {
    const t = smoothstep(2188, 2668, r);
    const greenNearMtn = (1 - smoothstep(2188, 2460, r)) * 0.18;
    out.setRGB(
      0.38 - greenNearMtn * 0.35 + t * 0.42 + noise,
      0.46 + greenNearMtn * 0.35 + t * 0.24 + noise,
      0.3 + t * 0.12 + noise
    );
  } else if (r <= ISLAND_SHORE_RADIUS + 10) {
    const wet = smoothstep(2870, ISLAND_SHORE_RADIUS + 8, r);
    out.setRGB(
      0.93 - wet * 0.26 + noise,
      0.8 - wet * 0.22 + noise,
      0.49 - wet * 0.14 + noise
    );
  } else {
    out.setRGB(0.08, 0.36, 0.52);
  }
}

function buildPolarIslandGeometry(): THREE.BufferGeometry {
  const ringRadii = TERRAIN_RING_RADII;
  const segs = TERRAIN_SEGMENTS;
  const ringCount = ringRadii.length;
  const vertexPositions = getTerrainVertexPositions();

  const positions: number[] = [];
  const colors: number[] = [];
  const uvs: number[] = [];
  const indices: number[] = [];
  const col = new THREE.Color();

  for (let ri = 0; ri < ringCount; ri++) {
    const r = ringRadii[ri];
    for (let si = 0; si <= segs; si++) {
      const vertexOffset = (ri * TERRAIN_STRIDE + si) * 3;
      const x = vertexPositions[vertexOffset];
      const y = vertexPositions[vertexOffset + 1];
      const z = vertexPositions[vertexOffset + 2];
      positions.push(x, y, z);
      uvs.push(x * 0.025, z * 0.025);
      getBiomeColor(r, x, z, y, col);
      colors.push(col.r, col.g, col.b);
    }
  }

  const stride = segs + 1;
  for (let ri = 0; ri < ringCount - 1; ri++) {
    for (let si = 0; si < segs; si++) {
      const a = ri * stride + si;
      const b = (ri + 1) * stride + si;
      const c = (ri + 1) * stride + (si + 1);
      const d = ri * stride + (si + 1);
      indices.push(a, d, b);
      indices.push(b, d, c);
    }
  }

  const geo = new THREE.BufferGeometry();
  geo.setAttribute('position', new THREE.Float32BufferAttribute(positions, 3));
  geo.setAttribute('color', new THREE.Float32BufferAttribute(colors, 3));
  geo.setAttribute('uv', new THREE.Float32BufferAttribute(uvs, 2));
  geo.setIndex(indices);
  geo.computeVertexNormals();
  return geo;
}

interface ZoneFogPreset {
  color: THREE.Color;
  nearRatio: number;
  farRatio: number;
}

// Ближний туман по зонам — накрывает радиус примерно как у миникарты вокруг персонажа
const ZONE_FOG_PRESETS: ZoneFogPreset[] = [
  // 0: Святилище
  { color: new THREE.Color(0x9dc2d8), nearRatio: 0.42, farRatio: 1.05 },
  // 1: Зелёное предгорье
  { color: new THREE.Color(0x6d994d), nearRatio: 0.72, farRatio: 1.45 },
  // 2: Пустошь
  { color: new THREE.Color(0x6d3b2f), nearRatio: 0.34, farRatio: 0.92 },
  // 3: Болото
  { color: new THREE.Color(0x527d6b), nearRatio: 0.32, farRatio: 0.86 },
  // 4: Предгорье
  { color: new THREE.Color(0x9fb8cf), nearRatio: 0.38, farRatio: 0.98 },
  // 5: Горы
  { color: new THREE.Color(0xdbe8f5), nearRatio: 0.33, farRatio: 0.9 },
  // 6: Берег
  { color: new THREE.Color(0xb8dce8), nearRatio: 0.42, farRatio: 1.05 },
  // 7: Пляж боссов
  { color: new THREE.Color(0xcce8ef), nearRatio: 0.44, farRatio: 1.08 },
];

function getZoneIndexForRadius(r: number): number {
  if (r <= SAFE_ZONE_RADIUS) return 0;
  for (let i = 0; i < MOB_LEVEL_SPECS.length; i++) {
    if (r <= MOB_LEVEL_SPECS[i].maxRadius + 3) return i + 1;
  }
  return 7;
}

export function createArenaEnvironment(
  textures: ProceduralTextureSet,
  shadowsEnabled: boolean
): ArenaEnvironmentHandle {
  const group = new THREE.Group();
  const geometries: THREE.BufferGeometry[] = [];
  const materials: THREE.Material[] = [];
  const emberMeshes: THREE.Mesh[] = [];
  const shadowReceivers: THREE.Mesh[] = [];
  const shadowCasters: THREE.Mesh[] = [];

  // Пространственная сетка препятствий (камни, шпили пустоши и колонны святилища)
  const gridCellSize = 24;
  const obstacleGrid = new Map<string, ObstacleCollider[]>();
  const registerObstacle = (x: number, z: number, radius: number) => {
    const col: ObstacleCollider = { x, z, radius };
    const minCx = Math.floor((x - radius - 3) / gridCellSize);
    const maxCx = Math.floor((x + radius + 3) / gridCellSize);
    const minCz = Math.floor((z - radius - 3) / gridCellSize);
    const maxCz = Math.floor((z + radius + 3) / gridCellSize);
    for (let cx = minCx; cx <= maxCx; cx++) {
      for (let cz = minCz; cz <= maxCz; cz++) {
        const key = `${cx},${cz}`;
        let list = obstacleGrid.get(key);
        if (!list) {
          list = [];
          obstacleGrid.set(key, list);
        }
        list.push(col);
      }
    }
  };

  const resolveObstacleCollision = (
    pos: THREE.Vector3,
    entityRadius: number
  ): boolean => {
    let collided = false;
    const cx = Math.floor(pos.x / gridCellSize);
    const cz = Math.floor(pos.z / gridCellSize);
    for (let ox = -1; ox <= 1; ox++) {
      for (let oz = -1; oz <= 1; oz++) {
        const list = obstacleGrid.get(`${cx + ox},${cz + oz}`);
        if (!list) continue;
        for (let i = 0; i < list.length; i++) {
          const obs = list[i];
          const minDist = obs.radius + entityRadius;
          const dx = pos.x - obs.x;
          const dz = pos.z - obs.z;
          const distSq = dx * dx + dz * dz;
          if (distSq < minDist * minDist) {
            const dist = Math.sqrt(distSq);
            if (dist > 0.0001) {
              const push = (minDist - dist) / dist;
              pos.x += dx * push;
              pos.z += dz * push;
            } else {
              pos.x += minDist;
            }
            collided = true;
          }
        }
      }
    }
    return collided;
  };

  const hasObstacleNear = (x: number, z: number, radius: number): boolean => {
    const cx = Math.floor(x / gridCellSize);
    const cz = Math.floor(z / gridCellSize);
    for (let ox = -1; ox <= 1; ox++) {
      for (let oz = -1; oz <= 1; oz++) {
        const list = obstacleGrid.get(`${cx + ox},${cz + oz}`);
        if (!list) continue;
        for (let i = 0; i < list.length; i++) {
          const obs = list[i];
          const minDist = obs.radius + radius;
          const dx = x - obs.x;
          const dz = z - obs.z;
          if (dx * dx + dz * dz < minDist * minDist) {
            return true;
          }
        }
      }
    }
    return false;
  };

  const trackGeo = <T extends THREE.BufferGeometry>(g: T): T => {
    geometries.push(g);
    return g;
  };
  const trackMat = <T extends THREE.Material>(m: T): T => {
    materials.push(m);
    return m;
  };

  // 1. Поверхность острова (мультяшный cel-shading, 1 draw call)
  const terrainGeo = trackGeo(buildPolarIslandGeometry());
  const terrainMat = trackMat(
    new THREE.MeshToonMaterial({
      vertexColors: true,
      gradientMap: textures.toonGradient,
    })
  );
  const terrainMesh = new THREE.Mesh(terrainGeo, terrainMat);
  terrainMesh.receiveShadow = shadowsEnabled;
  shadowReceivers.push(terrainMesh);
  group.add(terrainMesh);

  // 2. Болотные топи (зона 3: 748..1228 м)
  const swampWaterGeo = trackGeo(new THREE.RingGeometry(748, 1228, 96));
  swampWaterGeo.rotateX(-Math.PI / 2);
  const swampWaterMat = trackMat(
    new THREE.MeshBasicMaterial({
      color: 0x26624d,
      transparent: true,
      opacity: 0.72,
      depthWrite: false,
    })
  );
  const swampWater = new THREE.Mesh(swampWaterGeo, swampWaterMat);
  swampWater.position.y = -0.05;
  group.add(swampWater);

  // 3. Прибойная бирюзовая кромка + яркий мультяшный океан вокруг острова
  const surfGeo = trackGeo(
    new THREE.RingGeometry(
      ISLAND_SHORE_RADIUS - 34,
      ISLAND_SHORE_RADIUS + 46,
      120
    )
  );
  surfGeo.rotateX(-Math.PI / 2);
  const surfMat = trackMat(
    new THREE.MeshBasicMaterial({
      color: 0x5eead4,
      transparent: true,
      opacity: 0.44,
      depthWrite: false,
    })
  );
  const surfRing = new THREE.Mesh(surfGeo, surfMat);
  surfRing.position.y = 0.04;
  group.add(surfRing);

  const oceanGeo = trackGeo(
    new THREE.RingGeometry(ISLAND_SHORE_RADIUS - 20, 4400, 96)
  );
  oceanGeo.rotateX(-Math.PI / 2);
  const oceanMat = trackMat(
    new THREE.MeshToonMaterial({
      color: 0x1680ad,
      gradientMap: textures.toonGradient,
    })
  );
  const ocean = new THREE.Mesh(oceanGeo, oceanMat);
  ocean.position.y = -0.02;
  group.add(ocean);

  // 4. Красивая центральная безопасная зона (Святилище, r <= 22 м)
  const daisGroup = new THREE.Group();
  const plinthMat = trackMat(
    new THREE.MeshToonMaterial({
      map: textures.pillarStone,
      color: 0xe2e8f0,
      emissive: 0x334155,
      emissiveIntensity: 0.24,
      gradientMap: textures.toonGradient,
    })
  );
  const rimBronzeMat = trackMat(
    new THREE.MeshToonMaterial({
      color: 0xd99b43,
      emissive: 0x451a03,
      emissiveIntensity: 0.15,
      gradientMap: textures.toonGradient,
    })
  );

  const sanctuaryFloorGeo = trackGeo(
    new THREE.CircleGeometry(SAFE_ZONE_RADIUS, 48)
  );
  sanctuaryFloorGeo.rotateX(-Math.PI / 2);
  const sanctuaryFloorMat = trackMat(
    new THREE.MeshToonMaterial({
      map: textures.flagstoneAlbedo,
      color: 0xcbd5e1,
      emissive: 0x1e293b,
      emissiveIntensity: 0.18,
      gradientMap: textures.toonGradient,
      polygonOffset: true,
      polygonOffsetFactor: -1,
      polygonOffsetUnits: -1,
    })
  );
  const sanctuaryFloor = new THREE.Mesh(sanctuaryFloorGeo, sanctuaryFloorMat);
  sanctuaryFloor.position.y = 0.02;
  sanctuaryFloor.receiveShadow = shadowsEnabled;
  shadowReceivers.push(sanctuaryFloor);
  daisGroup.add(sanctuaryFloor);

  const daisBaseGeo = trackGeo(
    new THREE.CylinderGeometry(4.8, 5.15, 0.1, 16)
  );
  const daisBase = new THREE.Mesh(daisBaseGeo, plinthMat);
  daisBase.position.y = 0.05;
  daisBase.receiveShadow = shadowsEnabled;
  shadowReceivers.push(daisBase);
  daisGroup.add(daisBase);

  const daisTopGeo = trackGeo(new THREE.CylinderGeometry(4.3, 4.45, 0.06, 28));
  const daisTopMat = trackMat(
    new THREE.MeshToonMaterial({
      map: textures.daisRunes,
      color: 0xffffff,
      emissive: 0x0f172a,
      emissiveIntensity: 0.22,
      gradientMap: textures.toonGradient,
      polygonOffset: true,
      polygonOffsetFactor: -2,
      polygonOffsetUnits: -2,
    })
  );
  const daisTop = new THREE.Mesh(daisTopGeo, daisTopMat);
  daisTop.position.y = 0.1;
  daisTop.receiveShadow = shadowsEnabled;
  shadowReceivers.push(daisTop);
  daisGroup.add(daisTop);

  const daisRingGeo = trackGeo(new THREE.TorusGeometry(4.38, 0.07, 6, 36));
  daisRingGeo.rotateX(Math.PI / 2);
  const daisRingMat = trackMat(
    new THREE.MeshToonMaterial({
      color: 0x2dd4bf,
      emissive: 0x0f766e,
      emissiveIntensity: 0.85,
      gradientMap: textures.toonGradient,
    })
  );
  const daisRing = new THREE.Mesh(daisRingGeo, daisRingMat);
  daisRing.position.y = 0.14;
  daisGroup.add(daisRing);

  const safeRingGeo = trackGeo(
    new THREE.RingGeometry(SAFE_ZONE_RADIUS - 0.22, SAFE_ZONE_RADIUS, 64)
  );
  safeRingGeo.rotateX(-Math.PI / 2);
  const safeRingMat = trackMat(
    new THREE.MeshBasicMaterial({
      color: 0x2dd4bf,
      transparent: true,
      opacity: 0.72,
      side: THREE.DoubleSide,
      depthWrite: false,
    })
  );
  const safeBoundaryRing = new THREE.Mesh(safeRingGeo, safeRingMat);
  safeBoundaryRing.position.y = 0.05;
  daisGroup.add(safeBoundaryRing);

  group.add(daisGroup);

  // 5. Восемь готических колонн с жаровнями по краю Святилища (с коллизией)
  const pillarCount = 8;
  const pillarRadius = SAFE_ZONE_RADIUS - 0.7;

  const baseBoxGeo = trackGeo(new THREE.BoxGeometry(1.25, 0.42, 1.25));
  const shaftGeo = trackGeo(new THREE.CylinderGeometry(0.4, 0.48, 3.35, 8));
  const collarGeo = trackGeo(new THREE.CylinderGeometry(0.56, 0.46, 0.28, 8));
  const capitalGeo = trackGeo(new THREE.BoxGeometry(1.15, 0.34, 1.15));
  const brazierBowlGeo = trackGeo(
    new THREE.CylinderGeometry(0.42, 0.24, 0.35, 8)
  );
  const emberGeo = trackGeo(new THREE.DodecahedronGeometry(0.26, 0));

  const emberMat = trackMat(
    new THREE.MeshStandardMaterial({
      color: 0xfbbf24,
      emissive: 0xf97316,
      emissiveIntensity: 2.3,
      roughness: 0.35,
    })
  );

  for (let i = 0; i < pillarCount; i++) {
    const angle = (i / pillarCount) * Math.PI * 2 + Math.PI / 8;
    const px = Math.cos(angle) * pillarRadius;
    const pz = Math.sin(angle) * pillarRadius;
    registerObstacle(px, pz, 0.85);

    const pillar = new THREE.Group();
    pillar.position.set(px, 0, pz);
    pillar.rotation.y = -angle;

    const pBase = new THREE.Mesh(baseBoxGeo, plinthMat);
    pBase.position.y = 0.21;
    pBase.castShadow = shadowsEnabled;
    shadowCasters.push(pBase);
    pillar.add(pBase);

    const pShaft = new THREE.Mesh(shaftGeo, plinthMat);
    pShaft.position.y = 0.42 + 1.675;
    pShaft.castShadow = shadowsEnabled;
    shadowCasters.push(pShaft);
    pillar.add(pShaft);

    const pCollar = new THREE.Mesh(collarGeo, plinthMat);
    pCollar.position.y = 3.8;
    pillar.add(pCollar);

    const pCapital = new THREE.Mesh(capitalGeo, plinthMat);
    pCapital.position.y = 4.1;
    pillar.add(pCapital);

    const bowl = new THREE.Mesh(brazierBowlGeo, rimBronzeMat);
    bowl.position.y = 4.4;
    pillar.add(bowl);

    const ember = new THREE.Mesh(emberGeo, emberMat);
    ember.position.y = 4.64;
    pillar.add(ember);
    emberMeshes.push(ember);

    group.add(pillar);
  }

  // 6. Контурные линии границ 6 биомов и Пляжа боссов
  const addTerrainRingLine = (radius: number, color: number, opacity: number) => {
    const segs = 128;
    const pts: number[] = [];
    for (let i = 0; i < segs; i++) {
      const a = (i / segs) * Math.PI * 2;
      const x = Math.cos(a) * radius;
      const z = Math.sin(a) * radius;
      pts.push(x, groundHeightAt(x, z) + 0.22, z);
    }
    const lineGeo = trackGeo(new THREE.BufferGeometry());
    lineGeo.setAttribute('position', new THREE.Float32BufferAttribute(pts, 3));
    const lineMat = trackMat(
      new THREE.LineBasicMaterial({
        color,
        transparent: true,
        opacity,
      })
    );
    group.add(new THREE.LineLoop(lineGeo, lineMat));
  };

  MOB_LEVEL_SPECS.forEach((spec) => {
    addTerrainRingLine(spec.maxRadius, spec.accentColor, 0.42);
  });
  addTerrainRingLine(BOSS_ZONE_MIN_RADIUS, 0xf59e0b, 0.65);

  // 7. Природный каменный ландшафт (без деревьев и без построек!), с честной физикой коллизий
  const dummy = new THREE.Object3D();
  const tint = new THREE.Color();

  // 7a. Шпили Пустоши (285..735 м) с коллизией
  const spireCount = 190;
  const spireGeo = trackGeo(new THREE.ConeGeometry(1.3, 5.4, 5));
  const spireMat = trackMat(
    new THREE.MeshToonMaterial({
      color: 0x6b3228,
      gradientMap: textures.toonGradient,
    })
  );
  const spires = new THREE.InstancedMesh(spireGeo, spireMat, spireCount);
  for (let i = 0; i < spireCount; i++) {
    const r = 288 + ((i * 29) % 442);
    const a = (i / spireCount) * Math.PI * 2 + (i % 4) * 0.19;
    const sx = Math.cos(a) * r;
    const sz = Math.sin(a) * r;
    const sy = groundHeightAt(sx, sz);
    const sc = 0.95 + (i % 4) * 0.4;
    dummy.position.set(sx, sy + 1.65 * sc, sz);
    dummy.rotation.set(0.06 * (i % 3), a, -0.05 * (i % 2));
    dummy.scale.set(sc, sc * 1.25, sc);
    dummy.updateMatrix();
    spires.setMatrixAt(i, dummy.matrix);
    registerObstacle(sx, sz, 1.15 * sc);
  }
  spires.computeBoundingSphere();
  spires.castShadow = false;
  spires.receiveShadow = false;
  group.add(spires);

  // 7b. Лежащие камни и валуны по всем зонам (1..6), плотно привязаны к земле и непроходимы
  const rockCount = 460;
  const rockGeo = trackGeo(new THREE.DodecahedronGeometry(1.0, 0));
  const rockMat = trackMat(
    new THREE.MeshToonMaterial({
      color: 0xffffff,
      gradientMap: textures.toonGradient,
    })
  );
  const rocks = new THREE.InstancedMesh(rockGeo, rockMat, rockCount);
  for (let i = 0; i < rockCount; i++) {
    const bucket = i % 6;
    let r: number;
    let baseShade: number;
    let a = (i / rockCount) * Math.PI * 2 + (i % 7) * 0.13;

    if (bucket === 0) {
      // 1-я зона (Зелёное предгорье, вне главных дорог)
      r = 42 + ((i * 19) % 210);
      if (getCardinalRoadFactor(a, 0.14) > 0.1) a += 0.24;
      baseShade = 0.56;
    } else if (bucket === 1) {
      // 2-я зона (Пустошь)
      r = 288 + ((i * 31) % 430);
      baseShade = 0.44;
    } else if (bucket === 2) {
      // 3-я зона (Болото)
      r = 768 + ((i * 37) % 430);
      baseShade = 0.42;
    } else if (bucket === 3) {
      // 4-я зона (Предгорье)
      r = 1248 + ((i * 31) % 445);
      baseShade = 0.54;
    } else if (bucket === 4) {
      // 5-я зона (Горы, не закрывая перевалы)
      r = 1726 + ((i * 31) % 445);
      if (getCardinalRoadFactor(a, 0.18) > 0.18) a += 0.26;
      baseShade = 0.62;
    } else {
      // 6-я зона (Берег)
      r = 2210 + ((i * 31) % 425);
      baseShade = 0.58;
    }

    const rx = Math.cos(a) * r;
    const rz = Math.sin(a) * r;
    const ry = groundHeightAt(rx, rz);
    const sx = 1.25 + (i % 4) * 0.48;
    const sy = 0.78 + (i % 3) * 0.34;
    const sz = 1.2 + ((i + 2) % 4) * 0.46;

    // Погружаем нижнюю грань камня в грунт на 30% высоты, чтобы камни не висели на склонах
    dummy.position.set(rx, ry + sy * 0.38, rz);
    dummy.rotation.set((i * 0.45) % 0.35, a, (i * 0.35) % 0.35);
    dummy.scale.set(sx, sy, sz);
    dummy.updateMatrix();
    rocks.setMatrixAt(i, dummy.matrix);

    const collRad = Math.max(sx, sz) * 0.86;
    registerObstacle(rx, rz, collRad);

    const shade = baseShade + (i % 4) * 0.05;
    tint.setRGB(shade, shade * 1.03, shade * 1.08);
    rocks.setColorAt(i, tint);
  }
  rocks.computeBoundingSphere();
  rocks.castShadow = false;
  rocks.receiveShadow = false;
  group.add(rocks);

  // No sky meshes, cloud sprites, sun/moon objects or animated sky shader.

  let activeFog: THREE.Fog | null = null;
  let currentFogNear = 36;
  let currentFogFar = 86;
  const currentFogTint = new THREE.Color(0x6d994d);
  const tmpFogColor = new THREE.Color();

  const updateAtmosphere: ArenaEnvironmentHandle['updateAtmosphere'] = (
    dt,
    playerRadius,
    fogEnabled,
    visibilityDistance,
    scene
  ) => {
    if (!fogEnabled) {
      if (scene.fog !== null) scene.fog = null;
      return;
    }

    const preset = ZONE_FOG_PRESETS[getZoneIndexForRadius(playerRadius)];
    const fogRangeBase = Math.max(48, Math.min(170, visibilityDistance));
    const targetNear = fogRangeBase * preset.nearRatio;
    const targetFar = Math.max(targetNear + 24, fogRangeBase * preset.farRatio);
    const lerpFactor = Math.min(1, dt * 1.8);

    currentFogTint.lerp(preset.color, lerpFactor);
    currentFogNear += (targetNear - currentFogNear) * lerpFactor;
    currentFogFar += (targetFar - currentFogFar) * lerpFactor;
    tmpFogColor.copy(currentFogTint);

    if (!activeFog) {
      activeFog = new THREE.Fog(tmpFogColor, currentFogNear, currentFogFar);
    } else {
      activeFog.color.copy(tmpFogColor);
      activeFog.near = currentFogNear;
      activeFog.far = currentFogFar;
    }
    if (scene.fog !== activeFog) scene.fog = activeFog;
  };

  return {
    group,
    terrainMesh,
    emberMeshes,
    daisRing,
    safeBoundaryRing,
    resolveObstacleCollision,
    hasObstacleNear,
    updateAtmosphere,
    setShadowsEnabled: (enabled: boolean) => {
      shadowReceivers.forEach((m) => {
        m.receiveShadow = enabled;
      });
      shadowCasters.forEach((m) => {
        m.castShadow = enabled;
      });
    },
    dispose: () => {
      geometries.forEach((g) => g.dispose());
      materials.forEach((m) => m.dispose());
    },
  };
}
