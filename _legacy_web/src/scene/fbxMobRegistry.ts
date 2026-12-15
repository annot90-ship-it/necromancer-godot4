import * as THREE from 'three';
import { FBXLoader } from 'three/addons/loaders/FBXLoader.js';
import * as SkeletonUtils from 'three/addons/utils/SkeletonUtils.js';
import { MobTier, MobTypeId } from '../types/game';
import { MOB_TIER_SPECS } from './constants';
import { normalizeFbxMeshMaterials } from './fbxMaterials';

export type FbxMobVariantId =
  | 'bunny'
  | 'frog'
  | 'birb'
  | 'mushroom_king'
  | 'cactoro'
  | 'tribal'
  | 'dino'
  | 'orc'
  | 'orc_skull'
  | 'yeti'
  | 'blue_demon'
  | 'ninja'
  | 'alien'
  | 'demon'
  | 'fish';

export interface FbxMobDef {
  id: FbxMobVariantId;
  url: string;
  labelRu: string;
  targetHeight: number;
  hoverOffset: number;
  rotationY: number;
  rotationX: number;
  fallbackColor: number;
}

interface ZoneFbxVariants {
  normal: FbxMobVariantId[];
  boss: FbxMobVariantId;
}

/**
 * В игре шесть радиальных биомов: лес, пустошь, болотная вода,
 * предгорья, заснеженные горы и берег. Модель босса выбирается по биому,
 * а обычные мобы внутри биома распределяются из указанного набора.
 */
export const ZONE_FBX_VARIANTS: Record<MobTypeId, ZoneFbxVariants> = {
  steppe_beast: {
    normal: ['bunny', 'frog', 'birb'],
    boss: 'mushroom_king',
  },
  wasteland_demon: {
    normal: ['cactoro', 'tribal', 'dino', 'orc'],
    boss: 'orc_skull',
  },
  bog_crawler: {
    normal: ['fish'],
    boss: 'fish',
  },
  crag_golem: {
    normal: ['ninja', 'alien'],
    boss: 'demon',
  },
  mountain_dragon: {
    normal: ['yeti', 'blue_demon', 'ninja', 'alien'],
    boss: 'demon',
  },
  coastal_reaver: {
    normal: ['fish'],
    boss: 'fish',
  },
};

export function getFbxMobVariant(
  typeId: MobTypeId,
  tier: MobTier,
  roll = Math.random()
): FbxMobVariantId {
  const zone = ZONE_FBX_VARIANTS[typeId];
  if (tier === 'boss' || tier === 'miniboss') {
    return zone.boss;
  }
  const index = Math.min(
    zone.normal.length - 1,
    Math.max(0, Math.floor(roll * zone.normal.length))
  );
  return zone.normal[index] || zone.boss;
}

const MONSTER_RAW_BASE_URL =
  'https://raw.githubusercontent.com/annot90-ship-it/-/main/';

export const FBX_MOB_DEFS: FbxMobDef[] = [
  { id: 'bunny', url: `${MONSTER_RAW_BASE_URL}Bunny.fbx`, labelRu: 'Кролик', targetHeight: 1.35, hoverOffset: 0, rotationX: 0, rotationY: 0, fallbackColor: 0xd8cfc4 },
  { id: 'frog', url: `${MONSTER_RAW_BASE_URL}Frog.fbx`, labelRu: 'Лягушка', targetHeight: 1.3, hoverOffset: 0, rotationX: 0, rotationY: 0, fallbackColor: 0x4caf50 },
  { id: 'birb', url: `${MONSTER_RAW_BASE_URL}Birb.fbx`, labelRu: 'Птиц', targetHeight: 1.25, hoverOffset: 0, rotationX: 0, rotationY: 0, fallbackColor: 0x5bc0eb },
  { id: 'mushroom_king', url: `${MONSTER_RAW_BASE_URL}MushroomKing.fbx`, labelRu: 'Король грибов', targetHeight: 2.6, hoverOffset: 0, rotationX: 0, rotationY: 0, fallbackColor: 0xd9534f },
  { id: 'cactoro', url: `${MONSTER_RAW_BASE_URL}Cactoro.fbx`, labelRu: 'Какторо', targetHeight: 1.7, hoverOffset: 0, rotationX: 0, rotationY: 0, fallbackColor: 0x4caf50 },
  { id: 'tribal', url: `${MONSTER_RAW_BASE_URL}Tribal.fbx`, labelRu: 'Племенной воин', targetHeight: 1.8, hoverOffset: 0, rotationX: 0, rotationY: 0, fallbackColor: 0x6b8e23 },
  { id: 'dino', url: `${MONSTER_RAW_BASE_URL}Dino.fbx`, labelRu: 'Динозавр', targetHeight: 2.0, hoverOffset: 0, rotationX: 0, rotationY: 0, fallbackColor: 0x4caf50 },
  { id: 'orc', url: `${MONSTER_RAW_BASE_URL}Orc.fbx`, labelRu: 'Орк', targetHeight: 2.1, hoverOffset: 0, rotationX: 0, rotationY: 0, fallbackColor: 0x6b8e23 },
  { id: 'orc_skull', url: `${MONSTER_RAW_BASE_URL}Orc_Skull.fbx`, labelRu: 'Орк-череп', targetHeight: 2.5, hoverOffset: 0, rotationX: 0, rotationY: 0, fallbackColor: 0xd8cfc4 },
  { id: 'yeti', url: `${MONSTER_RAW_BASE_URL}Yeti.fbx`, labelRu: 'Йети', targetHeight: 2.3, hoverOffset: 0, rotationX: 0, rotationY: 0, fallbackColor: 0xeef5f9 },
  { id: 'blue_demon', url: `${MONSTER_RAW_BASE_URL}BlueDemon.fbx`, labelRu: 'Синий демон', targetHeight: 2.15, hoverOffset: 0, rotationX: 0, rotationY: 0, fallbackColor: 0x1e88e5 },
  { id: 'ninja', url: `${MONSTER_RAW_BASE_URL}Ninja.fbx`, labelRu: 'Ниндзя', targetHeight: 1.8, hoverOffset: 0, rotationX: 0, rotationY: 0, fallbackColor: 0x78909c },
  { id: 'alien', url: `${MONSTER_RAW_BASE_URL}Alien.fbx`, labelRu: 'Пришелец', targetHeight: 1.7, hoverOffset: 0, rotationX: 0, rotationY: 0, fallbackColor: 0x80cbc4 },
  { id: 'demon', url: `${MONSTER_RAW_BASE_URL}Demon.fbx`, labelRu: 'Демон вершин', targetHeight: 2.65, hoverOffset: 0, rotationX: 0, rotationY: 0, fallbackColor: 0xb71c1c },
  { id: 'fish', url: `${MONSTER_RAW_BASE_URL}Fish.fbx`, labelRu: 'Рыба-хищник', targetHeight: 1.25, hoverOffset: 0.04, rotationX: 0, rotationY: 0, fallbackColor: 0x5bc0eb },
];

export interface LoadedFbxMobAsset {
  def: FbxMobDef;
  template: THREE.Group;
  idleClip: THREE.AnimationClip | null;
  moveClip: THREE.AnimationClip | null;
  attackClip: THREE.AnimationClip | null;
  hitClip: THREE.AnimationClip | null;
  deathClip: THREE.AnimationClip | null;
  allClips: THREE.AnimationClip[];
}

export interface SpawnedFbxMob {
  root: THREE.Group;
  mixer: THREE.AnimationMixer;
  idleAction: THREE.AnimationAction | null;
  moveAction: THREE.AnimationAction | null;
  attackAction: THREE.AnimationAction | null;
  hitAction: THREE.AnimationAction | null;
  deathAction: THREE.AnimationAction | null;
  activeState: 'idle' | 'move' | 'attack' | 'hit' | 'death';
}

function loadFbx(loader: FBXLoader, url: string): Promise<THREE.Group> {
  return new Promise((resolve, reject) => {
    loader.load(
      url,
      (object) => resolve(object),
      undefined,
      (error) => reject(error)
    );
  });
}

function findClip(
  clips: THREE.AnimationClip[],
  keywords: string[]
): THREE.AnimationClip | null {
  for (const kw of keywords) {
    const exact = clips.find((c) => {
      const tail = (c.name.split('|').pop() || c.name).toLowerCase();
      return tail === kw;
    });
    if (exact) return exact;
  }
  for (const kw of keywords) {
    const partial = clips.find((c) => c.name.toLowerCase().includes(kw));
    if (partial) return partial;
  }
  return null;
}

export class FbxMobRegistry {
  private assets = new Map<FbxMobVariantId, LoadedFbxMobAsset>();
  private assetLoads = new Map<FbxMobVariantId, Promise<void>>();
  private crownGeo = new THREE.TorusGeometry(0.42, 0.075, 6, 14);
  private bossCrownMat = new THREE.MeshBasicMaterial({ color: 0xfbbf24 });
  private miniCrownMat = new THREE.MeshBasicMaterial({ color: 0xf97316 });

  constructor() {
    this.crownGeo.rotateX(Math.PI / 2);
  }

  public async loadAll(
    onProgress: (loaded: number, total: number) => void,
    _toonGradient?: THREE.DataTexture
  ): Promise<void> {
    const loader = new FBXLoader();
    const total = FBX_MOB_DEFS.length;
    let finished = 0;

    const loadOnce = (def: FbxMobDef): Promise<void> => {
      if (this.assets.has(def.id)) return Promise.resolve();
      const cachedLoad = this.assetLoads.get(def.id);
      if (cachedLoad) return cachedLoad;

      const pending = (async () => {
        try {
          const obj = await loadFbx(loader, def.url);
          // Clear FBX root roll/pitch; keep an explicit per-asset yaw/tilt correction.
          obj.rotation.set(def.rotationX, def.rotationY, 0);
          obj.updateMatrixWorld(true);
          obj.traverse((child) => {
            if ((child as THREE.Mesh).isMesh) {
              const mesh = child as THREE.Mesh;
              mesh.frustumCulled = false;
              mesh.castShadow = false;
              mesh.receiveShadow = false;
              normalizeFbxMeshMaterials(mesh, def.fallbackColor);
            }
          });

          obj.updateMatrixWorld(true);
          const box = new THREE.Box3().setFromObject(obj);
          const size = new THREE.Vector3();
          box.getSize(size);
          const rawHeight = Math.max(0.01, size.y);
          const scaleFactor = def.targetHeight / rawHeight;

          const wrapper = new THREE.Group();
          wrapper.name = `FbxMob_${def.id}`;
          obj.scale.multiplyScalar(scaleFactor);
          obj.updateMatrixWorld(true);

          // Measure only after axis correction and target-height scaling.
          const scaledBox = new THREE.Box3().setFromObject(obj);
          const center = new THREE.Vector3();
          scaledBox.getCenter(center);
          obj.position.set(-center.x, 0, -center.z);
          obj.updateMatrixWorld(true);

          // Recompute the final transformed bounds; the model's lowest point becomes local Y=0.
          const groundedBounds = new THREE.Box3().setFromObject(obj);
          if (!groundedBounds.isEmpty() && Number.isFinite(groundedBounds.min.y)) {
            obj.position.y -= groundedBounds.min.y;
          }
          obj.position.y += def.hoverOffset;
          obj.updateMatrixWorld(true);
          wrapper.add(obj);
          wrapper.updateMatrixWorld(true);

          const rawClips = obj.animations || [];
          const clips = rawClips.map((clip) => {
            const tracks = clip.tracks.filter((track) => {
              const lower = track.name.toLowerCase();
              if (!lower.endsWith('.position')) return true;
              return !/(leg|foot|toe|arm|hand|wing)/.test(lower);
            });
            if (tracks.length === clip.tracks.length) return clip;
            return new THREE.AnimationClip(
              clip.name,
              clip.duration,
              tracks,
              clip.blendMode
            );
          });

          const idleClip =
            findClip(clips, ['flying_idle', 'idle']) || clips[0] || null;
          const moveClip =
            findClip(clips, ['run', 'fast_flying', 'walk']) || idleClip;
          const attackClip = findClip(clips, [
            'headbutt',
            'bite_front',
            'punch',
            'weapon',
            'attack',
          ]);
          const hitClip = findClip(clips, ['hitreact', 'hitrecieve', 'hit']);
          const deathClip = findClip(clips, ['death']);

          this.assets.set(def.id, {
            def,
            template: wrapper,
            idleClip,
            moveClip,
            attackClip,
            hitClip,
            deathClip,
            allClips: clips,
          });
        } catch (err) {
          // Cache the failed attempt too: an optional missing FBX is not requested for every spawn.
          console.warn(`Не удалось загрузить FBX-модель ${def.url}:`, err);
        }
      })();

      this.assetLoads.set(def.id, pending);
      return pending;
    };

    await Promise.all(
      FBX_MOB_DEFS.map(async (def) => {
        try {
          await loadOnce(def);
        } finally {
          finished++;
          onProgress(finished, total);
        }
      })
    );
  }
  public hasAsset(variantId: FbxMobVariantId): boolean {
    return this.assets.has(variantId);
  }

  public getLabel(variantId: FbxMobVariantId): string | undefined {
    return this.assets.get(variantId)?.def.labelRu;
  }

  public spawnInstance(
    variantId: FbxMobVariantId,
    tier: MobTier
  ): SpawnedFbxMob | null {
    const asset = this.assets.get(variantId);
    if (!asset) return null;

    // Per-variant templates are loaded once; each clone shares cached geometry/material/texture resources.
    const cloned = SkeletonUtils.clone(asset.template) as THREE.Group;
    const tierSpec = MOB_TIER_SPECS[tier];
    cloned.scale.setScalar(tierSpec.scaleMult);

    // Recompute the scaled clone bounds so each mob tier rests on its own ground plane.
    cloned.updateMatrixWorld(true);
    const scaledBounds = new THREE.Box3().setFromObject(cloned);
    if (!scaledBounds.isEmpty() && Number.isFinite(scaledBounds.min.y)) {
      cloned.position.y -= scaledBounds.min.y;
      cloned.updateMatrixWorld(true);
    }

    if (tier === 'boss' || tier === 'miniboss') {
      const crown = new THREE.Mesh(
        this.crownGeo,
        tier === 'boss' ? this.bossCrownMat : this.miniCrownMat
      );
      crown.position.set(0, asset.def.targetHeight + 0.35, 0);
      cloned.add(crown);
    }

    const mixer = new THREE.AnimationMixer(cloned);
    const makeAct = (clip: THREE.AnimationClip | null, loopOnce = false) => {
      if (!clip) return null;
      const act = mixer.clipAction(clip);
      if (loopOnce) {
        act.setLoop(THREE.LoopOnce, 1);
        act.clampWhenFinished = true;
      } else {
        act.setLoop(THREE.LoopRepeat, Infinity);
      }
      return act;
    };

    const idleAction = makeAct(asset.idleClip);
    const moveAction = makeAct(asset.moveClip);
    const attackAction = makeAct(asset.attackClip, true);
    const hitAction = makeAct(asset.hitClip, true);
    const deathAction = makeAct(asset.deathClip, true);

    idleAction?.play();

    return {
      root: cloned,
      mixer,
      idleAction,
      moveAction,
      attackAction,
      hitAction,
      deathAction,
      activeState: 'idle',
    };
  }

  public playState(
    mob: SpawnedFbxMob,
    nextState: SpawnedFbxMob['activeState']
  ) {
    // Не перезапускаем клип каждый кадр: иначе анимация не успевает проиграться.
    if (mob.activeState === nextState) return;

    const getAct = (s: SpawnedFbxMob['activeState']) =>
      s === 'move'
        ? mob.moveAction
        : s === 'attack'
        ? mob.attackAction
        : s === 'hit'
        ? mob.hitAction
        : s === 'death'
        ? mob.deathAction
        : mob.idleAction;

    const prevAct = getAct(mob.activeState);
    const nextAct = getAct(nextState) || mob.idleAction;
    if (!nextAct) return;

    if (prevAct && prevAct !== nextAct) {
      prevAct.fadeOut(0.16);
    }
    nextAct.reset().setEffectiveWeight(1).fadeIn(0.16).play();
    mob.activeState = nextState;
  }

  public dispose() {
    this.crownGeo.dispose();
    this.bossCrownMat.dispose();
    this.miniCrownMat.dispose();

    const geometries = new Set<THREE.BufferGeometry>();
    const materials = new Set<THREE.Material>();
    for (const asset of this.assets.values()) {
      asset.template.traverse((child) => {
        if ((child as THREE.Mesh).isMesh) {
          const mesh = child as THREE.Mesh;
          geometries.add(mesh.geometry);
          const mats = Array.isArray(mesh.material) ? mesh.material : [mesh.material];
          mats.forEach((material) => materials.add(material));
        }
      });
    }
    geometries.forEach((geometry) => geometry.dispose());
    materials.forEach((material) => material.dispose());
    this.assets.clear();
    this.assetLoads.clear();
  }
}
