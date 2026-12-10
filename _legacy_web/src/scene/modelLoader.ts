import * as THREE from 'three';
import { GLTFLoader } from 'three/addons/loaders/GLTFLoader.js';
import * as SkeletonUtils from 'three/addons/utils/SkeletonUtils.js';
import { MODEL_ORDER, MODEL_SPECS } from './constants';
import { ModelId } from '../types/game';

export interface LoadedCharacterAsset {
  id: ModelId;
  template: THREE.Object3D;
  clips: THREE.AnimationClip[];
  scaleFactor: number;
  meshCount: number;
  boneCount: number;
}

function buildCrossbowAttachment(
  gradientMap?: THREE.DataTexture
): THREE.Group {
  const xbow = new THREE.Group();
  xbow.name = 'AttachedCrossbow';
  const woodMat = new THREE.MeshToonMaterial({
    color: 0x8b5a2b,
    gradientMap: gradientMap || null,
  });
  const ironMat = new THREE.MeshToonMaterial({
    color: 0x94a3b8,
    gradientMap: gradientMap || null,
  });
  const stringMat = new THREE.MeshBasicMaterial({ color: 0xe2e8f0 });

  const stock = new THREE.Mesh(new THREE.BoxGeometry(0.11, 0.11, 0.75), woodMat);
  stock.position.set(0, 0, 0.25);
  xbow.add(stock);

  const bowArc = new THREE.Mesh(new THREE.BoxGeometry(0.68, 0.07, 0.08), ironMat);
  bowArc.position.set(0, 0.04, 0.56);
  xbow.add(bowArc);

  const stringL = new THREE.Mesh(new THREE.BoxGeometry(0.36, 0.02, 0.02), stringMat);
  stringL.position.set(-0.16, 0.04, 0.42);
  stringL.rotation.y = 0.65;
  const stringR = new THREE.Mesh(new THREE.BoxGeometry(0.36, 0.02, 0.02), stringMat);
  stringR.position.set(0.16, 0.04, 0.42);
  stringR.rotation.y = -0.65;
  xbow.add(stringL, stringR);

  // Болт на ложе арбалета
  const bolt = new THREE.Mesh(new THREE.CylinderGeometry(0.018, 0.018, 0.46, 5), ironMat);
  bolt.rotation.x = Math.PI / 2;
  bolt.position.set(0, 0.08, 0.44);
  xbow.add(bolt);

  return xbow;
}

export class CharacterAssetRegistry {
  private assets = new Map<ModelId, LoadedCharacterAsset>();

  public async loadAll(
    isSoftwareGl: boolean,
    onProgress: (loaded: number, total: number) => void,
    toonGradient?: THREE.DataTexture
  ): Promise<void> {
    const manager = new THREE.LoadingManager();
    const loader = new GLTFLoader(manager);
    const total = MODEL_ORDER.length;
    let finished = 0;

    await Promise.all(
      MODEL_ORDER.map(async (id) => {
        const spec = MODEL_SPECS[id];
        const gltf = await loader.loadAsync(spec.url);
        const root = gltf.scene;

        let meshCount = 0;
        let boneCount = 0;
        let handSlotR: THREE.Object3D | null = null;

        root.traverse((child) => {
          if (child.name.toLowerCase().includes('handslot.r')) {
            handSlotR = child;
          }
          if ((child as THREE.Mesh).isMesh) {
            const mesh = child as THREE.Mesh;
            meshCount++;
            mesh.castShadow = !isSoftwareGl;
            mesh.receiveShadow = !isSoftwareGl;
            mesh.frustumCulled = false;
            const convertToToon = (m: THREE.Material): THREE.Material => {
              if (toonGradient && (m as THREE.MeshStandardMaterial).isMeshStandardMaterial) {
                const std = m as THREE.MeshStandardMaterial;
                return new THREE.MeshToonMaterial({
                  name: std.name,
                  color: std.color.clone().offsetHSL(0, 0.08, 0.06),
                  map: std.map,
                  emissive: std.emissive,
                  emissiveMap: std.emissiveMap,
                  emissiveIntensity: std.emissiveIntensity,
                  transparent: std.transparent,
                  opacity: std.opacity,
                  alphaTest: std.alphaTest,
                  side: std.side,
                  vertexColors: std.vertexColors,
                  gradientMap: toonGradient,
                });
              }
              return m;
            };
            if (Array.isArray(mesh.material)) {
              mesh.material = mesh.material.map(convertToToon);
            } else if (mesh.material) {
              mesh.material = convertToToon(mesh.material);
            }
          }
          if ((child as THREE.Bone).isBone) {
            boneCount++;
          }
        });

        // Для Скелета-арбалетчика заменяем кинжал в handslot.r на арбалет
        if (id === 'rogue' && handSlotR) {
          const slot = handSlotR as THREE.Object3D;
          slot.traverse((c) => {
            if ((c as THREE.Mesh).isMesh) {
              c.visible = false;
            }
          });
          const xbow = buildCrossbowAttachment(toonGradient);
          xbow.scale.setScalar(1.1);
          xbow.rotation.set(0, 0, 0);
          slot.add(xbow);
        }

        // Keep Foot.L/Foot.R translation tracks: they drive the authored IK walk cycle.
        // Removing them leaves the feet at rest while thigh/calf rotations continue,
        // creating the visual "rubber leg" stretch. Other limb position tracks stay filtered.
        const cleanedClips = (gltf.animations || []).map((clip) => {
          const filteredTracks = clip.tracks.filter((track) => {
            const lower = track.name.toLowerCase();
            if (!lower.endsWith('.position')) return true;
            return !/(upperleg|lowerleg|toes|upperarm|lowerarm|hand|wrist)/.test(
              lower
            );
          });
          if (filteredTracks.length === clip.tracks.length) return clip;
          return new THREE.AnimationClip(
            clip.name,
            clip.duration,
            filteredTracks,
            clip.blendMode
          );
        });

        // Выравниваем масштаб и высоту так, чтобы персонаж стоял ровно на Y = 0
        root.updateMatrixWorld(true);
        const box = new THREE.Box3().setFromObject(root);
        const size = new THREE.Vector3();
        box.getSize(size);
        const rawHeight = Math.max(0.01, size.y);
        const scaleFactor = spec.targetHeight / rawHeight;

        const wrapper = new THREE.Group();
        wrapper.name = `CharWrapper_${id}`;
        root.scale.multiplyScalar(scaleFactor);
        root.updateMatrixWorld(true);

        const scaledBox = new THREE.Box3().setFromObject(root);
        const center = new THREE.Vector3();
        scaledBox.getCenter(center);
        root.position.set(-center.x, -scaledBox.min.y, -center.z);
        wrapper.add(root);

        this.assets.set(id, {
          id,
          template: wrapper,
          clips: cleanedClips,
          scaleFactor,
          meshCount,
          boneCount,
        });

        finished++;
        onProgress(finished, total);
      })
    );
  }

  public getAsset(id: ModelId): LoadedCharacterAsset | undefined {
    return this.assets.get(id);
  }

  public spawnInstance(id: ModelId): {
    root: THREE.Object3D;
    mixer: THREE.AnimationMixer;
    clips: THREE.AnimationClip[];
    actions: Map<string, THREE.AnimationAction>;
  } {
    const asset = this.assets.get(id);
    if (!asset) {
      throw new Error(`3D-модель «${id}» не загружена`);
    }
    // Clone only the skinned scene graph: cached geometry, materials, and textures stay shared.
    const cloned = SkeletonUtils.clone(asset.template);
    const mixer = new THREE.AnimationMixer(cloned);
    const actions = new Map<string, THREE.AnimationAction>();
    for (const clip of asset.clips) {
      actions.set(clip.name, mixer.clipAction(clip));
    }
    return {
      root: cloned,
      mixer,
      clips: asset.clips,
      actions,
    };
  }
}
