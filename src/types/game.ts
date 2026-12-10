export type AppMode = 'arena' | 'inspector';

export type ModelId =
  | 'necromancer'
  | 'warrior'
  | 'minion'
  | 'rogue'
  | 'mage';

export type MobTypeId =
  | 'steppe_beast'
  | 'wasteland_demon'
  | 'bog_crawler'
  | 'crag_golem'
  | 'mountain_dragon'
  | 'coastal_reaver';

export type MobTier =
  | 'light'
  | 'medium'
  | 'heavy'
  | 'elite'
  | 'miniboss'
  | 'boss';

export type InspectorSubjectId = ModelId | MobTypeId;

export type GraphicsQuality = 'low' | 'medium' | 'high';

export interface ModelSpec {
  id: ModelId;
  name: string;
  sourceFile: string;
  url: string;
  loadout: string;
  targetHeight: number;
  defaultIdleClip: string;
  defaultWalkClip: string;
  defaultRunClip: string;
  attackClips: string[];
  hitClip: string;
  deathClip: string;
  spawnClip?: string;
}

export interface MobLevelSpec {
  level: number; // 1..6 для 6 биомов-кругов
  typeId: MobTypeId;
  categoryTag: string;
  biomeName: string;
  name: string;
  bossTitle: string;
  miniBossTitle: string;
  description: string;
  baseHp: number;
  damage: number;
  speed: number;
  attackRange: number;
  attackCooldown: number;
  isRanged: boolean;
  primaryColor: number;
  accentColor: number;
  scale: number;
  bossScale: number;
  minRadius: number;
  maxRadius: number;
  miniBossCount: number;
}

export type EquipSlotId =
  | 'head'
  | 'neck'
  | 'chest'
  | 'waist'
  | 'legs'
  | 'hands'
  | 'ring1'
  | 'ring2'
  | 'trinket1'
  | 'trinket2'
  | 'staff'
  | 'wand';

export type ItemRarity =
  | 'common'
  | 'uncommon'
  | 'rare'
  | 'epic'
  | 'legendary';

export interface ItemStats {
  spellPower?: number;
  maxMana?: number;
  manaRegen?: number;
  maxHp?: number;
  armor?: number;
  minionDamagePct?: number;
}

export interface InventoryItem {
  uid: string;
  kind: 'equipment' | 'boss_bag';
  name: string;
  slot?: EquipSlotId;
  rarity: ItemRarity;
  stats: ItemStats;
  description: string;
  itemLevel: number;
}

export type EquippedGear = Record<EquipSlotId, InventoryItem | null>;

export type TalentId =
  | 'minion_ranks'
  | 'tank_ranks'
  | 'crossbow_ranks'
  | 'mage_ranks'
  | 'legion'
  | 'bone_armor'
  | 'bone_shield'
  | 'skull_mastery'
  | 'mana_well'
  | 'soul_harvest'
  | 'dark_pact'
  | 'frost_nova_skull';

export type TalentRanks = Record<TalentId, number>;

export interface TalentDef {
  id: TalentId;
  branch: 'army' | 'joint' | 'necromancer';
  tier: number; // 1..4 ряд в визуальном дереве
  name: string;
  description: string;
  maxRank: number;
  minPlayerLevel: number;
  requires?: { id: TalentId; minRank: number };
}

export interface CompanionSummary {
  id: string;
  modelId: ModelId;
  name: string;
  hp: number;
  maxHp: number;
  state: 'idle' | 'walking' | 'running' | 'attacking' | 'dead';
  activeClip: string;
}

export interface TargetSummary {
  id: string;
  name: string;
  tier: MobTier;
  level: number;
  hp: number;
  maxHp: number;
  distance: number;
  activeSkillName: string | null;
  castProgressPct: number;
}

export interface MinimapEntity {
  x: number;
  z: number;
  kind: 'ally' | 'mob' | 'miniboss' | 'boss' | 'loot';
  tier?: MobTier;
}

export interface MinimapSnapshot {
  playerX: number;
  playerZ: number;
  playerYaw: number;
  entities: MinimapEntity[];
}

export interface ComputedStats {
  maxHp: number;
  maxMana: number;
  manaRegen: number;
  spellPower: number;
  armor: number;
  minionDamageMult: number;
  minionHpMult: number;
  tankCount: number;
  minionCount: number;
  crossbowCount: number;
  mageCount: number;
  totalSummonCap: number;
  skullSlowExplosion: boolean;
  boneShieldUnlocked: boolean;
  boneShieldReduction: number;
  lifeStealPct: number;
  soulHarvestMana: number;
}

export type AbilityId =
  | 'blue_skull'
  | 'wand_shot'
  | 'summon_minion'
  | 'summon_tank'
  | 'summon_mage'
  | 'summon_crossbow'
  | 'staff_strike'
  | 'dark_heal'
  | 'bone_shield'
  | 'soul_nova'
  | 'summon_squad'
  | 'recall_sanctuary'
  | 'empty';

export interface ActionSlotConfig {
  slotIndex: number; // 0..9
  keyLabel: string; // '1'..'4'..'0'
  customLabel: string; // редактируемое название кнопки
  abilityId: AbilityId;
}

export interface ArenaHudState {
  playerHp: number;
  playerMaxHp: number;
  playerMana: number;
  playerMaxMana: number;
  playerLevel: number;
  playerXp: number;
  playerXpNext: number;
  talentPoints: number;
  talents: TalentRanks;
  stats: ComputedStats;
  equipped: EquippedGear;
  inventory: (InventoryItem | null)[];
  baseSlots: number;
  unlockedExtraSlots: number;
  maxExtraSlots: number;
  playerState: string;
  currentLevel: number; // 0 = Святилище, 1..6 = биомы, 7 = пляж боссов
  currentZoneName: string;
  inSafeZone: boolean;
  mobsAlive: number;
  miniBossesAlive: number;
  bossesAlive: number;
  defeatedCount: number;
  bossesDefeated: number;
  companions: CompanionSummary[];
  target: TargetSummary | null;
  spellCooldownPct: number;
  summonCooldownPct: number;
  abilityCooldowns: Record<string, number>;
  boneShieldTimer: number;
  gameTimeHours: number;
  lastLootText: string | null;
  levelUpBanner: string | null;
  gameOver: boolean;
}

export interface InspectorState {
  selectedSubject: InspectorSubjectId;
  isSkeletalAsset: boolean;
  availableClips: string[];
  activeClip: string;
  isPlaying: boolean;
  playbackSpeed: number;
  showBones: boolean;
  boneCount: number;
}

export interface LoadingState {
  ready: boolean;
  progress: number;
  loadedCount: number;
  totalCount: number;
  error: string | null;
}
