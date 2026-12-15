import * as THREE from 'three';
import { MOB_SPEC_MAP, MOB_TIER_SPECS } from './constants';
import { MobTier, MobTypeId } from '../types/game';

export interface MobRigNodes {
  root: THREE.Group;
  body: THREE.Group;
  leftArm: THREE.Group;
  rightArm: THREE.Group;
  leftLeg: THREE.Group;
  rightLeg: THREE.Group;
  mixer?: THREE.AnimationMixer;
  isCustomModel?: boolean;
}

/**
 * Оптимизированная фабрика 6 видов монстров (без моделей скелетов!)
 * с поддержкой 6 рангов: Лёгкий, Средний, Тяжёлый, Элитный, Мини-босс и Босс.
 */
export class MobFactory {
  private geometries: THREE.BufferGeometry[] = [];
  private materials = new Map<string, THREE.Material>();
  private gradientMap: THREE.DataTexture | null = null;

  private geoBox: THREE.BoxGeometry;
  private geoHead: THREE.BoxGeometry;
  private geoLimb: THREE.BoxGeometry;
  private geoHorn: THREE.ConeGeometry;
  private geoSphere: THREE.SphereGeometry;
  private geoBlade: THREE.BoxGeometry;
  private geoWing: THREE.BoxGeometry;
  private geoCrown: THREE.TorusGeometry;

  constructor(gradientMap?: THREE.DataTexture) {
    this.gradientMap = gradientMap || null;
    this.geoBox = this.trackGeo(new THREE.BoxGeometry(0.66, 0.76, 0.42));
    this.geoHead = this.trackGeo(new THREE.BoxGeometry(0.44, 0.42, 0.44));
    this.geoLimb = this.trackGeo(new THREE.BoxGeometry(0.19, 0.56, 0.19));
    this.geoHorn = this.trackGeo(new THREE.ConeGeometry(0.11, 0.36, 5));
    this.geoSphere = this.trackGeo(new THREE.SphereGeometry(0.21, 7, 7));
    this.geoBlade = this.trackGeo(new THREE.BoxGeometry(0.11, 1.0, 0.16));
    this.geoWing = this.trackGeo(new THREE.BoxGeometry(1.1, 0.55, 0.06));
    this.geoCrown = this.trackGeo(new THREE.TorusGeometry(0.36, 0.065, 6, 12));
    this.geoCrown.rotateX(Math.PI / 2);
  }

  public setGradientMap(gradientMap: THREE.DataTexture) {
    this.gradientMap = gradientMap;
    this.materials.forEach((m) => {
      if ((m as THREE.MeshToonMaterial).isMeshToonMaterial) {
        (m as THREE.MeshToonMaterial).gradientMap = gradientMap;
        m.needsUpdate = true;
      }
    });
  }

  private trackGeo<T extends THREE.BufferGeometry>(g: T): T {
    this.geometries.push(g);
    return g;
  }

  private getMat(
    key: string,
    color: number,
    emissive = 0x000000,
    emissiveIntensity = 0
  ): THREE.MeshToonMaterial {
    const cached = this.materials.get(key);
    if (cached) return cached as THREE.MeshToonMaterial;
    const c = new THREE.Color(color).offsetHSL(0, 0.1, 0.06);
    const mat = new THREE.MeshToonMaterial({
      color: c,
      emissive,
      emissiveIntensity,
      gradientMap: this.gradientMap,
    });
    this.materials.set(key, mat);
    return mat;
  }

  public createMob(typeId: MobTypeId, tier: MobTier): MobRigNodes {
    const spec = MOB_SPEC_MAP[typeId];
    const tierSpec = MOB_TIER_SPECS[tier];
    const scale = spec.scale * tierSpec.scaleMult;

    const root = new THREE.Group();
    root.scale.setScalar(scale);

    const isHighTier =
      tier === 'heavy' ||
      tier === 'elite' ||
      tier === 'miniboss' ||
      tier === 'boss';

    const primaryMat = this.getMat(`pri_${typeId}`, spec.primaryColor);
    const accentMat = this.getMat(
      `acc_${typeId}_${tier}`,
      tier === 'miniboss'
        ? 0xf97316
        : tier === 'elite'
        ? 0xc084fc
        : spec.accentColor,
      tier === 'miniboss'
        ? 0xea580c
        : tier === 'elite'
        ? 0x9333ea
        : spec.accentColor,
      isHighTier ? 0.85 : 0.45
    );
    const steelMat = this.getMat('steel', 0x64748b);
    const bossGoldMat = this.getMat('boss_gold', 0xf59e0b, 0xd97706, 0.85);
    const miniCrownMat = this.getMat('miniboss_crown', 0xf97316, 0xc2410c, 0.8);

    const body = new THREE.Group();
    body.position.y = 0.62;
    root.add(body);

    const leftLeg = new THREE.Group();
    leftLeg.position.set(-0.2, 0.56, 0);
    const rightLeg = new THREE.Group();
    rightLeg.position.set(0.2, 0.56, 0);

    const legLMesh = new THREE.Mesh(this.geoLimb, primaryMat);
    legLMesh.position.y = -0.28;
    leftLeg.add(legLMesh);

    const legRMesh = new THREE.Mesh(this.geoLimb, primaryMat);
    legRMesh.position.y = -0.28;
    rightLeg.add(legRMesh);
    root.add(leftLeg, rightLeg);

    // Торс
    const torso = new THREE.Mesh(this.geoBox, primaryMat);
    torso.position.y = 0.34;
    if (typeId === 'crag_golem') {
      torso.scale.set(1.38, 1.18, 1.28);
    } else if (typeId === 'steppe_beast' || typeId === 'bog_crawler') {
      torso.scale.set(1.1, 0.8, 1.35);
      torso.rotation.x = 0.25;
    } else if (typeId === 'mountain_dragon') {
      torso.scale.set(1.05, 1.05, 1.35);
    }
    body.add(torso);

    const core = new THREE.Mesh(this.geoSphere, accentMat);
    core.scale.setScalar(0.65);
    core.position.set(0, 0.38, 0.22);
    body.add(core);

    // Голова и светящиеся глаза
    const head = new THREE.Mesh(this.geoHead, primaryMat);
    head.position.set(
      0,
      typeId === 'steppe_beast' || typeId === 'bog_crawler' ? 0.68 : 0.9,
      typeId === 'steppe_beast' || typeId === 'bog_crawler' ? 0.28 : 0.04
    );
    if (typeId === 'mountain_dragon') {
      head.scale.set(0.9, 0.85, 1.45);
      head.position.z = 0.16;
    }
    body.add(head);

    const eyeL = new THREE.Mesh(this.geoSphere, accentMat);
    eyeL.scale.setScalar(0.24);
    eyeL.position.set(-0.11, head.position.y + 0.03, head.position.z + 0.22);
    const eyeR = new THREE.Mesh(this.geoSphere, accentMat);
    eyeR.scale.setScalar(0.24);
    eyeR.position.set(0.11, head.position.y + 0.03, head.position.z + 0.22);
    body.add(eyeL, eyeR);

    if (typeId === 'wasteland_demon' || typeId === 'mountain_dragon') {
      const hornL = new THREE.Mesh(this.geoHorn, accentMat);
      hornL.position.set(-0.18, head.position.y + 0.3, head.position.z - 0.04);
      hornL.rotation.z = 0.32;
      const hornR = new THREE.Mesh(this.geoHorn, accentMat);
      hornR.position.set(0.18, head.position.y + 0.3, head.position.z - 0.04);
      hornR.rotation.z = -0.32;
      body.add(hornL, hornR);
    }

    if (typeId === 'mountain_dragon') {
      const wingL = new THREE.Mesh(this.geoWing, accentMat);
      wingL.position.set(-0.78, 0.58, -0.22);
      wingL.rotation.set(0.2, -0.35, 0.28);
      const wingR = new THREE.Mesh(this.geoWing, accentMat);
      wingR.position.set(0.78, 0.58, -0.22);
      wingR.rotation.set(0.2, 0.35, -0.28);
      const tail = new THREE.Mesh(this.geoHorn, primaryMat);
      tail.position.set(0, 0.06, -0.58);
      tail.rotation.x = -Math.PI * 0.42;
      tail.scale.set(1.5, 2.6, 1.5);
      body.add(wingL, wingR, tail);
    }

    // Тяжёлые / элитные / мини-босс / босс получают броненаплечники
    if (
      typeId === 'crag_golem' ||
      typeId === 'coastal_reaver' ||
      isHighTier
    ) {
      const pL = new THREE.Mesh(this.geoHead, steelMat);
      pL.scale.set(0.75, 0.55, 0.75);
      pL.position.set(-0.48, 0.64, 0);
      const pR = new THREE.Mesh(this.geoHead, steelMat);
      pR.scale.set(0.75, 0.55, 0.75);
      pR.position.set(0.48, 0.64, 0);
      body.add(pL, pR);
    }

    if (tier === 'miniboss' || tier === 'boss') {
      const crown = new THREE.Mesh(
        this.geoCrown,
        tier === 'boss' ? bossGoldMat : miniCrownMat
      );
      crown.position.set(0, head.position.y + 0.52, head.position.z);
      body.add(crown);
    }

    const leftArm = new THREE.Group();
    leftArm.position.set(-0.46, 0.58, 0);
    const armLMesh = new THREE.Mesh(this.geoLimb, primaryMat);
    armLMesh.position.y = -0.22;
    leftArm.add(armLMesh);
    body.add(leftArm);

    const rightArm = new THREE.Group();
    rightArm.position.set(0.46, 0.58, 0);
    const armRMesh = new THREE.Mesh(this.geoLimb, primaryMat);
    armRMesh.position.y = -0.22;
    rightArm.add(armRMesh);
    body.add(rightArm);

    if (typeId === 'coastal_reaver' || typeId === 'wasteland_demon') {
      const blade = new THREE.Mesh(
        this.geoBlade,
        typeId === 'coastal_reaver' ? accentMat : steelMat
      );
      blade.position.set(0, -0.45, 0.35);
      blade.rotation.x = Math.PI * 0.38;
      rightArm.add(blade);
    } else if (typeId === 'bog_crawler' || typeId === 'steppe_beast') {
      const fangR = new THREE.Mesh(this.geoHorn, accentMat);
      fangR.position.set(0, -0.5, 0.14);
      fangR.rotation.x = Math.PI * 0.75;
      rightArm.add(fangR);
      const fangL = new THREE.Mesh(this.geoHorn, accentMat);
      fangL.position.set(0, -0.5, 0.14);
      fangL.rotation.x = Math.PI * 0.75;
      leftArm.add(fangL);
    }

    return {
      root,
      body,
      leftArm,
      rightArm,
      leftLeg,
      rightLeg,
    };
  }

  public dispose() {
    this.geometries.forEach((g) => g.dispose());
    this.materials.forEach((m) => m.dispose());
    this.materials.clear();
  }
}
