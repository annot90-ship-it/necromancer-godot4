import * as THREE from 'three';
import { FBXLoader } from 'three/addons/loaders/FBXLoader.js';
import { createFbxLambertMaterial } from './fbxMaterials';

export type NatureAssetId =
  | 'CommonTree_1'
  | 'CommonTree_2'
  | 'CommonTree_3'
  | 'DeadTree_1'
  | 'DeadTree_2'
  | 'TwistedTree_1'
  | 'TwistedTree_2'
  | 'Pine_1'
  | 'Pine_2'
  | 'Pine_3'
  | 'Bush_Common'
  | 'Bush_Common_Flowers'
  | 'Grass_Common_Short'
  | 'Grass_Common_Tall'
  | 'Grass_Wispy_Tall'
  | 'Fern_1'
  | 'Flower_3_Group'
  | 'Mushroom_Common'
  | 'Rock_Medium_1'
  | 'Rock_Medium_2';

export interface NaturePlacement {
  assetId: NatureAssetId;
  zone: number; // 1..6
  x: number;
  y: number;
  z: number;
  rotY: number;
  scale: number;
  colliderRadius: number; // > 0 для деревьев и камней, 0 для травы и цветов
}

interface NatureSpec {
  id: NatureAssetId;
  url: string;
  targetHeight: number;
  sinkRatio: number;
}

const NATURE_RAW_BASE_URL =
  'https://raw.githubusercontent.com/annot90-ship-it/-/main/%D0%94%D0%B5%D1%80%D0%B5%D0%B2%D1%8C%D1%8F%20%D0%B8%20%D1%82%D1%80%D0%B0%D0%B2%D0%B0/';

const NATURE_SPECS: NatureSpec[] = [
  { id: 'CommonTree_1', url: `${NATURE_RAW_BASE_URL}CommonTree_1.fbx`, targetHeight: 6.4, sinkRatio: 0.04 },
  { id: 'CommonTree_2', url: `${NATURE_RAW_BASE_URL}CommonTree_2.fbx`, targetHeight: 6.8, sinkRatio: 0.04 },
  { id: 'CommonTree_3', url: `${NATURE_RAW_BASE_URL}CommonTree_3.fbx`, targetHeight: 7.2, sinkRatio: 0.04 },
  { id: 'DeadTree_1', url: `${NATURE_RAW_BASE_URL}DeadTree_1.fbx`, targetHeight: 6.8, sinkRatio: 0.05 },
  { id: 'DeadTree_2', url: `${NATURE_RAW_BASE_URL}DeadTree_2.fbx`, targetHeight: 7.4, sinkRatio: 0.05 },
  { id: 'TwistedTree_1', url: `${NATURE_RAW_BASE_URL}TwistedTree_1.fbx`, targetHeight: 7.5, sinkRatio: 0.04 },
  { id: 'TwistedTree_2', url: `${NATURE_RAW_BASE_URL}TwistedTree_2.fbx`, targetHeight: 7.8, sinkRatio: 0.04 },
  { id: 'Pine_1', url: `${NATURE_RAW_BASE_URL}Pine_1.fbx`, targetHeight: 6.6, sinkRatio: 0.04 },
  { id: 'Pine_2', url: `${NATURE_RAW_BASE_URL}Pine_2.fbx`, targetHeight: 6.8, sinkRatio: 0.04 },
  { id: 'Pine_3', url: `${NATURE_RAW_BASE_URL}Pine_3.fbx`, targetHeight: 7.0, sinkRatio: 0.04 },
  { id: 'Bush_Common', url: `${NATURE_RAW_BASE_URL}Bush_Common.fbx`, targetHeight: 1.35, sinkRatio: 0.14 },
  { id: 'Bush_Common_Flowers', url: `${NATURE_RAW_BASE_URL}Bush_Common_Flowers.fbx`, targetHeight: 1.4, sinkRatio: 0.14 },
  { id: 'Grass_Common_Short', url: `${NATURE_RAW_BASE_URL}Grass_Common_Short.fbx`, targetHeight: 0.72, sinkRatio: 0.05 },
  { id: 'Grass_Common_Tall', url: `${NATURE_RAW_BASE_URL}Grass_Common_Tall.fbx`, targetHeight: 1.05, sinkRatio: 0.05 },
  { id: 'Grass_Wispy_Tall', url: `${NATURE_RAW_BASE_URL}Grass_Wispy_Tall.fbx`, targetHeight: 1.0, sinkRatio: 0.05 },
  { id: 'Fern_1', url: `${NATURE_RAW_BASE_URL}Fern_1.fbx`, targetHeight: 1.15, sinkRatio: 0.09 },
  { id: 'Flower_3_Group', url: `${NATURE_RAW_BASE_URL}Flower_3_Group.fbx`, targetHeight: 0.82, sinkRatio: 0.05 },
  { id: 'Mushroom_Common', url: `${NATURE_RAW_BASE_URL}Mushroom_Common.fbx`, targetHeight: 0.65, sinkRatio: 0.06 },
  { id: 'Rock_Medium_1', url: `${NATURE_RAW_BASE_URL}Rock_Medium_1.fbx`, targetHeight: 1.75, sinkRatio: 0.16 },
  { id: 'Rock_Medium_2', url: `${NATURE_RAW_BASE_URL}Rock_Medium_2.fbx`, targetHeight: 1.65, sinkRatio: 0.12 },
];

function getNatureFallbackColor(
  assetId: NatureAssetId,
  meshName: string,
  materialName: string,
  geometry: THREE.BufferGeometry
): number {
  const labels = `${meshName} ${materialName}`.toLowerCase();
  if (assetId.startsWith('Rock_')) return 0x858585;
  if (assetId === 'Mushroom_Common') {
    return /stem|stalk|underside/i.test(labels) ? 0xe8dfc9 : 0xd9534f;
  }
  if (assetId.startsWith('DeadTree_')) return 0x79553a;
  if (
    assetId.startsWith('CommonTree_') ||
    assetId.startsWith('TwistedTree_') ||
    assetId.startsWith('Pine_')
  ) {
    if (/leaf|leaves|foliage|crown|canopy|needle/i.test(labels)) return 0x3f8f42;
    if (/trunk|bark|wood|stem/i.test(labels)) return 0x79553a;

    // Generic FBX mesh names are classified by shape: slender vertical pieces are trunks,
    // while broad pieces are crowns/foliage. Conifers default to green when names are generic.
    if (assetId.startsWith('Pine_')) return 0x3f8f42;
    geometry.computeBoundingBox();
    const bounds = geometry.boundingBox;
    if (bounds) {
      const size = new THREE.Vector3();
      bounds.getSize(size);
      const horizontalSpan = Math.max(size.x, size.z, 0.001);
      if (size.y > horizontalSpan * 1.35) return 0x79553a;
    }
    return 0x3f8f42;
  }
  if (assetId.startsWith('Grass_') || assetId.startsWith('Fern_')) return 0x4b9b42;
  if (assetId.startsWith('Bush_')) {
    return /flower|petal|blossom/i.test(labels) ? 0xe7b74f : 0x3f8f42;
  }
  if (assetId === 'Flower_3_Group') return 0xe7b74f;
  return 0x7c8b78;
}

const natureFbxLoader = new FBXLoader();
const natureAssetLoads = new Map<string, Promise<THREE.Group>>();
const NATURE_INSTANCE_CELL_SIZE = 72;

function loadNatureFbxOnce(url: string): Promise<THREE.Group> {
  const cached = natureAssetLoads.get(url);
  if (cached) return cached;

  const pending = new Promise<THREE.Group>((resolve, reject) => {
    natureFbxLoader.load(
      url,
      (object) => resolve(object),
      undefined,
      (error) => reject(error)
    );
  });
  // Cache rejected loads too: optional scenery should not trigger repeated network requests.
  natureAssetLoads.set(url, pending);
  return pending;
}

/**
 * Уплотняет геометрию с сотнями мелких групп материалов (например 812 групп в CommonTree_1)
 * в 1..3 непрерывных draw-группы, чтобы InstancedMesh рисовал дерево за 2 draw-вызова вместо 812.
 */
function compactGeometryByMaterial(srcGeo: THREE.BufferGeometry): THREE.BufferGeometry {
  if (srcGeo.index || srcGeo.groups.length <= 4) {
    return srcGeo;
  }
  const posAttr = srcGeo.getAttribute('position') as THREE.BufferAttribute | undefined;
  if (!posAttr) return srcGeo;
  const normAttr = srcGeo.getAttribute('normal') as THREE.BufferAttribute | undefined;
  const uvAttr = srcGeo.getAttribute('uv') as THREE.BufferAttribute | undefined;
  const colorAttr = srcGeo.getAttribute('color') as THREE.BufferAttribute | undefined;

  const totalVerts = posAttr.count;
  const buckets = new Map<number, number[]>();

  for (const g of srcGeo.groups) {
    const matIdx = g.materialIndex ?? 0;
    let list = buckets.get(matIdx);
    if (!list) {
      list = [];
      buckets.set(matIdx, list);
    }
    const end = Math.min(totalVerts, g.start + g.count);
    for (let v = g.start; v < end; v++) {
      list.push(v);
    }
  }

  const newPos = new Float32Array(totalVerts * 3);
  const newNorm = normAttr ? new Float32Array(totalVerts * 3) : null;
  const newUv = uvAttr ? new Float32Array(totalVerts * 2) : null;
  const newColor = colorAttr
    ? new Float32Array(totalVerts * colorAttr.itemSize)
    : null;
  const dstGeo = new THREE.BufferGeometry();

  let writeOffset = 0;
  const sortedKeys = Array.from(buckets.keys()).sort((a, b) => a - b);
  for (const matIdx of sortedKeys) {
    const verts = buckets.get(matIdx)!;
    if (verts.length === 0) continue;
    const start = writeOffset;
    for (let i = 0; i < verts.length; i++) {
      const sv = verts[i];
      newPos[writeOffset * 3] = posAttr.getX(sv);
      newPos[writeOffset * 3 + 1] = posAttr.getY(sv);
      newPos[writeOffset * 3 + 2] = posAttr.getZ(sv);
      if (newNorm && normAttr) {
        newNorm[writeOffset * 3] = normAttr.getX(sv);
        newNorm[writeOffset * 3 + 1] = normAttr.getY(sv);
        newNorm[writeOffset * 3 + 2] = normAttr.getZ(sv);
      }
      if (newUv && uvAttr) {
        newUv[writeOffset * 2] = uvAttr.getX(sv);
        newUv[writeOffset * 2 + 1] = uvAttr.getY(sv);
      }
      if (newColor && colorAttr) {
        const colorOffset = writeOffset * colorAttr.itemSize;
        newColor[colorOffset] = colorAttr.getX(sv);
        if (colorAttr.itemSize > 1) newColor[colorOffset + 1] = colorAttr.getY(sv);
        if (colorAttr.itemSize > 2) newColor[colorOffset + 2] = colorAttr.getZ(sv);
        if (colorAttr.itemSize > 3) newColor[colorOffset + 3] = colorAttr.getW(sv);
      }
      writeOffset++;
    }
    dstGeo.addGroup(start, verts.length, matIdx);
  }

  if (writeOffset !== totalVerts) {
    return srcGeo;
  }

  dstGeo.setAttribute('position', new THREE.BufferAttribute(newPos, 3));
  if (newNorm) dstGeo.setAttribute('normal', new THREE.BufferAttribute(newNorm, 3));
  if (newUv) dstGeo.setAttribute('uv', new THREE.BufferAttribute(newUv, 2));
  if (newColor && colorAttr) {
    dstGeo.setAttribute(
      'color',
      new THREE.BufferAttribute(newColor, colorAttr.itemSize)
    );
  }
  dstGeo.computeBoundingBox();
  dstGeo.computeBoundingSphere();
  srcGeo.dispose();
  return dstGeo;
}

function getCardinalRoadFactorSimple(theta: number, halfWidthRad: number): number {
  const quarter = Math.PI / 2;
  const nearest = Math.round(theta / quarter) * quarter;
  return Math.abs(theta - nearest) < halfWidthRad ? 1 : 0;
}

/**
 * Детерминированная раскладка деревьев, травы, кустов и камней по 6 зонам острова.
 * Коллайдеры доступны сразу на 1-м кадре, а FBX-модели подгружаются асинхронно.
 */
export function buildNaturePlacements(
  groundHeightAt: (x: number, z: number) => number
): NaturePlacement[] {
  const out: NaturePlacement[] = [];
  const golden = 2.399963229728653;

  const add = (
    assetId: NatureAssetId,
    zone: number,
    r: number,
    a: number,
    scale: number,
    colliderRadius: number
  ) => {
    const x = Math.cos(a) * r;
    const z = Math.sin(a) * r;
    const y = groundHeightAt(x, z);
    out.push({
      assetId,
      zone,
      x,
      y,
      z,
      rotY: (a * 3.7 + r * 0.13) % (Math.PI * 2),
      scale,
      colliderRadius,
    });
  };

  // Зона 1 (Зелёное предгорье, 36..260 м): деревья, кусты, трава, цветы, камни
  for (let i = 0; i < 42; i++) {
    let a = i * golden;
    if (getCardinalRoadFactorSimple(a, 0.14)) a += 0.24;
    const r = 42 + ((i * 23) % 210);
    add(i % 2 === 0 ? 'CommonTree_1' : 'CommonTree_2', 1, r, a, 0.88 + (i % 4) * 0.14, 0.85);
  }
  for (let i = 0; i < 70; i++) {
    let a = i * golden * 1.13 + 0.5;
    if (getCardinalRoadFactorSimple(a, 0.1)) a += 0.18;
    const r = 34 + ((i * 17) % 224);
    const id: NatureAssetId =
      i % 4 === 0
        ? 'Grass_Common_Short'
        : i % 4 === 1
        ? 'Grass_Common_Tall'
        : i % 4 === 2
        ? 'Flower_3_Group'
        : 'Bush_Common';
    add(id, 1, r, a, 0.85 + (i % 3) * 0.18, 0);
  }
  for (let i = 0; i < 24; i++) {
    let a = i * golden + 1.1;
    if (getCardinalRoadFactorSimple(a, 0.15)) a += 0.25;
    const r = 46 + ((i * 29) % 205);
    const sc = 0.8 + (i % 3) * 0.28;
    add('Rock_Medium_1', 1, r, a, sc, 1.15 * sc);
  }

  // Зона 2 (Пустошь, 286..732 м): мёртвые деревья и тёмные валуны
  for (let i = 0; i < 48; i++) {
    const a = i * golden + 0.3;
    const r = 290 + ((i * 37) % 430);
    add(i % 2 === 0 ? 'DeadTree_1' : 'DeadTree_2', 2, r, a, 0.85 + (i % 3) * 0.16, 0.85);
  }
  for (let i = 0; i < 42; i++) {
    const a = i * golden + 1.7;
    const r = 295 + ((i * 41) % 425);
    const sc = 0.9 + (i % 4) * 0.28;
    add('Rock_Medium_2', 2, r, a, sc, 1.2 * sc);
  }

  // Зона 3 (Болото, 765..1212 м): кривые болотные деревья, папоротник, грибы, камни
  for (let i = 0; i < 52; i++) {
    const a = i * golden + 0.7;
    const r = 772 + ((i * 43) % 430);
    add(i % 2 === 0 ? 'TwistedTree_1' : 'TwistedTree_2', 3, r, a, 0.84 + (i % 3) * 0.14, 0.92);
  }
  for (let i = 0; i < 66; i++) {
    const a = i * golden + 2.1;
    const r = 768 + ((i * 31) % 435);
    add(i % 3 === 0 ? 'Mushroom_Common' : 'Fern_1', 3, r, a, 0.9 + (i % 3) * 0.22, 0);
  }
  for (let i = 0; i < 32; i++) {
    const a = i * golden + 0.2;
    const r = 775 + ((i * 47) % 420);
    const sc = 0.85 + (i % 3) * 0.26;
    add('Rock_Medium_2', 3, r, a, sc, 1.18 * sc);
  }

  // Зона 4 (Предгорье, 1245..1692 м): хвойные сосны, ковыль, валуны
  for (let i = 0; i < 52; i++) {
    const a = i * golden + 0.9;
    const r = 1250 + ((i * 39) % 432);
    add(i % 2 === 0 ? 'Pine_1' : 'Pine_2', 4, r, a, 0.9 + (i % 4) * 0.14, 0.85);
  }
  for (let i = 0; i < 56; i++) {
    const a = i * golden + 1.4;
    const r = 1248 + ((i * 29) % 440);
    add('Grass_Wispy_Tall', 4, r, a, 0.95 + (i % 3) * 0.2, 0);
  }
  for (let i = 0; i < 44; i++) {
    const a = i * golden + 2.5;
    const r = 1255 + ((i * 41) % 430);
    const sc = 0.95 + (i % 4) * 0.26;
    add('Rock_Medium_1', 4, r, a, sc, 1.22 * sc);
  }

  // Зона 5 (Горы, 1726..2172 м, вне перевалов): горные ели и скальные валуны
  for (let i = 0; i < 36; i++) {
    let a = i * golden + 0.4;
    if (getCardinalRoadFactorSimple(a, 0.2)) a += 0.28;
    const r = 1732 + ((i * 37) % 425);
    add('Pine_3', 5, r, a, 0.88 + (i % 3) * 0.14, 0.85);
  }
  for (let i = 0; i < 52; i++) {
    let a = i * golden + 1.9;
    if (getCardinalRoadFactorSimple(a, 0.2)) a += 0.28;
    const r = 1730 + ((i * 43) % 435);
    const sc = 1.0 + (i % 4) * 0.3;
    add(i % 2 === 0 ? 'Rock_Medium_1' : 'Rock_Medium_2', 5, r, a, sc, 1.25 * sc);
  }

  // Зона 6 (Берег, 2210..2648 м): прибрежные деревья, цветущие кусты, высокая трава и камни
  for (let i = 0; i < 38; i++) {
    const a = i * golden + 1.2;
    const r = 2215 + ((i * 33) % 415);
    add('CommonTree_3', 6, r, a, 0.88 + (i % 3) * 0.14, 0.85);
  }
  for (let i = 0; i < 54; i++) {
    const a = i * golden + 2.6;
    const r = 2212 + ((i * 29) % 425);
    add(i % 2 === 0 ? 'Bush_Common_Flowers' : 'Grass_Wispy_Tall', 6, r, a, 0.92 + (i % 3) * 0.2, 0);
  }
  for (let i = 0; i < 36; i++) {
    const a = i * golden + 0.6;
    const r = 2220 + ((i * 41) % 410);
    const sc = 0.92 + (i % 3) * 0.25;
    add('Rock_Medium_1', 6, r, a, sc, 1.2 * sc);
  }

  return out;
}

export interface NatureRuntimeHandle {
  updateVisibleZone: (playerZone: number) => void;
  resolveObstacleCollision: (position: THREE.Vector3, entityRadius: number) => boolean;
  dispose: () => void;
}

export function loadNatureAsync(
  parentGroup: THREE.Group,
  placements: NaturePlacement[],
  _toonGradient?: THREE.DataTexture
): NatureRuntimeHandle {
  const zoneGroups = new Map<number, THREE.Group>();
  for (let z = 1; z <= 6; z++) {
    const g = new THREE.Group();
    g.visible = z <= 2;
    parentGroup.add(g);
    zoneGroups.set(z, g);
  }

  const disposableGeos: THREE.BufferGeometry[] = [];
  const disposableMats: THREE.Material[] = [];
  let disposed = false;

  // Keep batches spatially small so Three.js can frustum-cull distant foliage chunks.
  const grouped = new Map<string, NaturePlacement[]>();
  for (const p of placements) {
    const cellX = Math.floor(p.x / NATURE_INSTANCE_CELL_SIZE);
    const cellZ = Math.floor(p.z / NATURE_INSTANCE_CELL_SIZE);
    const key = `${p.zone}:${p.assetId}:${cellX}:${cellZ}`;
    let list = grouped.get(key);
    if (!list) {
      list = [];
      grouped.set(key, list);
    }
    list.push(p);
  }

  const dummy = new THREE.Object3D();

  Promise.all(
    NATURE_SPECS.map(async (spec) => {
      try {
        const obj = await loadNatureFbxOnce(spec.url);
        if (disposed) return;

        obj.updateMatrixWorld(true);
        const modelBounds = new THREE.Box3().setFromObject(obj);
        if (modelBounds.isEmpty()) {
          console.warn(`В FBX-объекте природы нет геометрии: ${spec.url}`);
          return;
        }

        const modelSize = new THREE.Vector3();
        modelBounds.getSize(modelSize);
        const rawHeight = Math.max(0.01, modelSize.y);
        const baseScale = spec.targetHeight / rawHeight;
        const minYWorld = modelBounds.min.y * baseScale;
        const sinkY = spec.targetHeight * spec.sinkRatio;

        const sourceMeshes: THREE.Mesh[] = [];
        obj.traverse((child) => {
          if ((child as THREE.Mesh).isMesh) {
            sourceMeshes.push(child as THREE.Mesh);
          }
        });
        if (sourceMeshes.length === 0) return;

        for (const sourceMesh of sourceMeshes) {
          if (disposed) return;

          const sourceGeometry = sourceMesh.geometry.clone();
          sourceGeometry.applyMatrix4(sourceMesh.matrixWorld);
          // Nature FBX assets use diffuse material colors/textures, not vertex-color multiplication.
          sourceGeometry.deleteAttribute('color');

          const convertMaterial = (source: THREE.Material): THREE.MeshLambertMaterial => {
            const converted = createFbxLambertMaterial(
              source,
              sourceGeometry,
              getNatureFallbackColor(spec.id, sourceMesh.name, source.name, sourceGeometry)
            );
            disposableMats.push(converted);
            return converted;
          };
          const materials = Array.isArray(sourceMesh.material)
            ? sourceMesh.material.map(convertMaterial)
            : convertMaterial(sourceMesh.material);

          const geo = compactGeometryByMaterial(sourceGeometry);
          geo.computeBoundingBox();
          if (!geo.boundingBox) {
            geo.dispose();
            continue;
          }
          disposableGeos.push(geo);

          for (const [batchKey, items] of grouped) {
            const [zoneToken, assetToken] = batchKey.split(':', 2);
            if (assetToken !== spec.id || items.length === 0) continue;
            const zoneId = Number(zoneToken);
            if (!Number.isInteger(zoneId) || zoneId < 1 || zoneId > 6) continue;

            const inst = new THREE.InstancedMesh(geo, materials, items.length);
            // Static, spatially bounded foliage batches are cheap to upload and frustum-cull.
            inst.instanceMatrix.setUsage(THREE.StaticDrawUsage);
            inst.castShadow = false;
            inst.receiveShadow = false;
            inst.frustumCulled = true;

            for (let i = 0; i < items.length; i++) {
              const placement = items[i];
              const finalScale = baseScale * placement.scale;
              dummy.position.set(
                placement.x,
                placement.y - minYWorld * placement.scale - sinkY * placement.scale,
                placement.z
              );
              dummy.rotation.set(0, placement.rotY, 0);
              dummy.scale.setScalar(finalScale);
              dummy.updateMatrix();
              inst.setMatrixAt(i, dummy.matrix);
            }

            inst.instanceMatrix.needsUpdate = true;
            inst.computeBoundingSphere();
            zoneGroups.get(zoneId)?.add(inst);
          }
        }
      } catch (err) {
        console.warn(`Не удалось загрузить объект природы ${spec.url}:`, err);
      }
    })
  );

  const blockingPlacements = placements.filter((placement) => placement.colliderRadius > 0);
  const resolveObstacleCollision = (
    position: THREE.Vector3,
    entityRadius: number
  ): boolean => {
    let collided = false;
    // Два прохода позволяют корректно раздвинуть позицию даже рядом с несколькими деревьями.
    for (let pass = 0; pass < 2; pass++) {
      for (const obstacle of blockingPlacements) {
        const minDistance = entityRadius + obstacle.colliderRadius;
        let dx = position.x - obstacle.x;
        let dz = position.z - obstacle.z;
        let distance = Math.hypot(dx, dz);
        if (distance >= minDistance) continue;
        if (distance < 0.0001) {
          dx = 1;
          dz = 0;
          distance = 1;
        }
        const push = minDistance - distance;
        position.x += (dx / distance) * push;
        position.z += (dz / distance) * push;
        collided = true;
      }
    }
    return collided;
  };

  return {
    updateVisibleZone: (playerZone: number) => {
      const zCenter = Math.max(1, Math.min(6, playerZone));
      zoneGroups.forEach((g, zoneId) => {
        g.visible = Math.abs(zoneId - zCenter) <= 1;
      });
    },
    resolveObstacleCollision,
    dispose: () => {
      disposed = true;
      disposableGeos.forEach((g) => g.dispose());
      disposableMats.forEach((m) => m.dispose());
      zoneGroups.forEach((g) => parentGroup.remove(g));
    },
  };
}
