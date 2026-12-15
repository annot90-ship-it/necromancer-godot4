import {
  EquipSlotId,
  ItemRarity,
  MobLevelSpec,
  MobTier,
  MobTypeId,
  ModelId,
  ModelSpec,
  TalentDef,
} from '../types/game';

export const MODEL_SPECS: Record<ModelId, ModelSpec> = {
  necromancer: {
    id: 'necromancer',
    name: 'Некромант',
    sourceFile: 'Некромант.gltf',
    url: '/models/Necromancer.gltf',
    loadout: 'Магический посох и гримуар',
    targetHeight: 2.05,
    defaultIdleClip: 'Idle_Weapon',
    defaultWalkClip: 'Walk',
    defaultRunClip: 'Run',
    attackClips: ['Spell1', 'Staff_Attack', 'Punch'],
    hitClip: 'RecieveHit',
    deathClip: 'Death',
  },
  warrior: {
    id: 'warrior',
    name: 'Скелет-танк',
    sourceFile: 'Skeleton_Warrior_GameReady.glb',
    url: '/models/Skeleton_Warrior_GameReady.glb',
    loadout: 'Меч и большой щит (авангард)',
    targetHeight: 1.66,
    defaultIdleClip: 'Weapon_Ready',
    defaultWalkClip: 'MovementBasic_Walking_A',
    defaultRunClip: 'MovementBasic_Running_A',
    attackClips: ['Weapon_Attack_Slash', 'Weapon_Attack_Overhead', 'Shield_Bash'],
    hitClip: 'General_Hit_A',
    deathClip: 'General_Death_A',
    spawnClip: 'General_Spawn_Ground',
  },
  minion: {
    id: 'minion',
    name: 'Скелет-миньон',
    sourceFile: 'Skeleton_Minion_GameReady.glb',
    url: '/models/Skeleton_Minion_GameReady.glb',
    loadout: 'Топор и малый щит',
    targetHeight: 1.48,
    defaultIdleClip: 'Weapon_Ready',
    defaultWalkClip: 'MovementBasic_Walking_A',
    defaultRunClip: 'MovementBasic_Running_A',
    attackClips: ['Weapon_Attack_Slash', 'Weapon_Attack_Overhead'],
    hitClip: 'General_Hit_A',
    deathClip: 'General_Death_A',
    spawnClip: 'General_Spawn_Ground',
  },
  rogue: {
    id: 'rogue',
    name: 'Скелет-арбалетчик',
    sourceFile: 'Skeleton_Rogue_GameReady.glb',
    url: '/models/Skeleton_Rogue_GameReady.glb',
    loadout: 'Арбалет и лёгкий плащ (дальний бой)',
    targetHeight: 1.54,
    defaultIdleClip: 'Weapon_Ready',
    defaultWalkClip: 'MovementBasic_Walking_B',
    defaultRunClip: 'MovementBasic_Running_A',
    attackClips: ['Weapon_Attack_Ranged', 'Weapon_Attack_Thrust'],
    hitClip: 'General_Hit_A',
    deathClip: 'General_Death_A',
    spawnClip: 'General_Spawn_Ground',
  },
  mage: {
    id: 'mage',
    name: 'Скелет-маг',
    sourceFile: 'Skeleton_Mage_GameReady.glb',
    url: '/models/Skeleton_Mage_GameReady.glb',
    loadout: 'Костяной посох (дальний бой)',
    targetHeight: 1.58,
    defaultIdleClip: 'Weapon_Ready',
    defaultWalkClip: 'MovementBasic_Walking_A',
    defaultRunClip: 'MovementBasic_Running_A',
    attackClips: ['Weapon_Attack_Ranged', 'Weapon_Attack_Overhead'],
    hitClip: 'General_Hit_A',
    deathClip: 'General_Death_A',
    spawnClip: 'General_Spawn_Ground',
  },
};

export const MODEL_ORDER: ModelId[] = [
  'necromancer',
  'warrior',
  'minion',
  'rogue',
  'mage',
];

// Все зоны увеличены в 2 раза: 1-я зона 240м, 2..6 зоны по 480м, далее Пляж боссов и океан
export const SAFE_ZONE_RADIUS = 22.0;
export const BOSS_ZONE_MIN_RADIUS = 2672.0;
export const BOSS_ZONE_MAX_RADIUS = 2896.0;
export const ISLAND_SHORE_RADIUS = 2916.0;
export const ARENA_RADIUS = 2896.0;

export const MAX_SUMMON_CAP = 18;
export const BASE_INVENTORY_SLOTS = 30;
export const MAX_EXTRA_BAG_SLOTS = 8;
export const BOSS_BAG_DROP_CHANCE = 0.005; // 0.5% шанс выпадения сумки только с боссов

export const MOB_TIER_SPECS: Record<
  MobTier,
  {
    label: string;
    hpMult: number;
    dmgMult: number;
    scaleMult: number;
    xpReward: number;
    ringColor: number;
    badgeColor: string;
  }
> = {
  light: {
    label: 'Лёгкий',
    hpMult: 0.75,
    dmgMult: 0.75,
    scaleMult: 0.92,
    xpReward: 18,
    ringColor: 0x94a3b8,
    badgeColor: '#94a3b8',
  },
  medium: {
    label: 'Средний',
    hpMult: 1.1,
    dmgMult: 1.0,
    scaleMult: 1.04,
    xpReward: 30,
    ringColor: 0x22c55e,
    badgeColor: '#4ade80',
  },
  heavy: {
    label: 'Тяжёлый',
    hpMult: 1.65,
    dmgMult: 1.3,
    scaleMult: 1.18,
    xpReward: 48,
    ringColor: 0x38bdf8,
    badgeColor: '#38bdf8',
  },
  elite: {
    label: 'Элитный',
    hpMult: 2.35,
    dmgMult: 1.6,
    scaleMult: 1.32,
    xpReward: 85,
    ringColor: 0xa855f7,
    badgeColor: '#c084fc',
  },
  miniboss: {
    label: 'Мини-босс',
    hpMult: 3.4,
    dmgMult: 1.95,
    scaleMult: 1.5,
    xpReward: 155,
    ringColor: 0xf97316,
    badgeColor: '#fb923c',
  },
  boss: {
    label: 'Босс',
    hpMult: 5.5,
    dmgMult: 2.4,
    scaleMult: 1.78,
    xpReward: 380,
    ringColor: 0xf59e0b,
    badgeColor: '#fbbf24',
  },
};

// 6 биомов-кругов (все увеличены в 2 раза: 1-я зона 240м, 2..6 по 480м)
export const MOB_LEVEL_SPECS: MobLevelSpec[] = [
  {
    level: 1,
    typeId: 'steppe_beast',
    categoryTag: 'beast',
    biomeName: 'Зелёное предгорье',
    name: 'Степной хищник',
    miniBossTitle: 'Альфа предгорий',
    bossTitle: 'Вожак долины',
    description: 'Хищник зелёных холмов и троп поселений (1-я зона)',
    baseHp: 80,
    damage: 10,
    speed: 5.5,
    attackRange: 2.0,
    attackCooldown: 1.25,
    isRanged: false,
    primaryColor: 0x655529,
    accentColor: 0xd97706,
    scale: 1.0,
    bossScale: 1.48,
    minRadius: 28.0,
    maxRadius: 268.0,
    miniBossCount: 5,
  },
  {
    level: 2,
    typeId: 'wasteland_demon',
    categoryTag: 'demon',
    biomeName: 'Пустошь',
    name: 'Демон пустоши',
    miniBossTitle: 'Каратель пепла',
    bossTitle: 'Архидемон пепла',
    description: 'Рогатый демон выжженной пустоши (2-я зона)',
    baseHp: 115,
    damage: 14,
    speed: 5.6,
    attackRange: 2.15,
    attackCooldown: 1.3,
    isRanged: false,
    primaryColor: 0x6b1d14,
    accentColor: 0xf97316,
    scale: 1.08,
    bossScale: 1.52,
    minRadius: 274.0,
    maxRadius: 748.0,
    miniBossCount: 5,
  },
  {
    level: 3,
    typeId: 'bog_crawler',
    categoryTag: 'bog',
    biomeName: 'Болото',
    name: 'Болотный ползун',
    miniBossTitle: 'Тварь трясины',
    bossTitle: 'Древняя гидра топей',
    description: 'Ядовитая тварь из топких болот (3-я зона)',
    baseHp: 155,
    damage: 17,
    speed: 5.2,
    attackRange: 2.2,
    attackCooldown: 1.35,
    isRanged: false,
    primaryColor: 0x2f4b1a,
    accentColor: 0x84cc16,
    scale: 1.06,
    bossScale: 1.5,
    minRadius: 754.0,
    maxRadius: 1228.0,
    miniBossCount: 6,
  },
  {
    level: 4,
    typeId: 'crag_golem',
    categoryTag: 'golem',
    biomeName: 'Предгорье',
    name: 'Каменный голем',
    miniBossTitle: 'Рунный колосс',
    bossTitle: 'Монолитный титан',
    description: 'Массивный рунный страж уступов (4-я зона)',
    baseHp: 210,
    damage: 21,
    speed: 4.8,
    attackRange: 2.4,
    attackCooldown: 1.6,
    isRanged: false,
    primaryColor: 0x475569,
    accentColor: 0x38bdf8,
    scale: 1.18,
    bossScale: 1.58,
    minRadius: 1234.0,
    maxRadius: 1708.0,
    miniBossCount: 6,
  },
  {
    level: 5,
    typeId: 'mountain_dragon',
    categoryTag: 'dragon',
    biomeName: 'Горы',
    name: 'Горный дракон',
    miniBossTitle: 'Крыло бури',
    bossTitle: 'Владыка вершин',
    description: 'Крылатый ящер заснеженных хребтов с огненным залпом (5-я зона)',
    baseHp: 195,
    damage: 24,
    speed: 5.6,
    attackRange: 10.0,
    attackCooldown: 1.65,
    isRanged: true,
    primaryColor: 0x4c1d95,
    accentColor: 0xf43f5e,
    scale: 1.14,
    bossScale: 1.56,
    minRadius: 1714.0,
    maxRadius: 2188.0,
    miniBossCount: 6,
  },
  {
    level: 6,
    typeId: 'coastal_reaver',
    categoryTag: 'reaver',
    biomeName: 'Берег',
    name: 'Береговой разоритель',
    miniBossTitle: 'Штормовой страж',
    bossTitle: 'Повелитель прибоя',
    description: 'Тяжёлый страж прибрежных спусков и рощ (6-я зона)',
    baseHp: 255,
    damage: 28,
    speed: 5.4,
    attackRange: 2.35,
    attackCooldown: 1.45,
    isRanged: false,
    primaryColor: 0x1e293b,
    accentColor: 0x2dd4bf,
    scale: 1.14,
    bossScale: 1.56,
    minRadius: 2194.0,
    maxRadius: 2668.0,
    miniBossCount: 7,
  },
];

export const MOB_SPEC_MAP: Record<MobTypeId, MobLevelSpec> = {
  steppe_beast: MOB_LEVEL_SPECS[0],
  wasteland_demon: MOB_LEVEL_SPECS[1],
  bog_crawler: MOB_LEVEL_SPECS[2],
  crag_golem: MOB_LEVEL_SPECS[3],
  mountain_dragon: MOB_LEVEL_SPECS[4],
  coastal_reaver: MOB_LEVEL_SPECS[5],
};

export const ALL_MOB_TYPES: MobTypeId[] = [
  'steppe_beast',
  'wasteland_demon',
  'bog_crawler',
  'crag_golem',
  'mountain_dragon',
  'coastal_reaver',
];

export function getZoneInfoByRadius(r: number): {
  level: number;
  name: string;
  inSafeZone: boolean;
} {
  if (r <= SAFE_ZONE_RADIUS) {
    return {
      level: 0,
      name: 'Безопасная зона (Святилище)',
      inSafeZone: true,
    };
  }
  for (const spec of MOB_LEVEL_SPECS) {
    if (r <= spec.maxRadius + 3.0) {
      return {
        level: spec.level,
        name: `Зона ${spec.level} · ${spec.biomeName}`,
        inSafeZone: false,
      };
    }
  }
  return {
    level: 7,
    name: 'Зона 7 · Пляж острова (Боссы)',
    inSafeZone: false,
  };
}

// Три ветки талантов: Легион Нежити, Совместная (Некромант + Отряд) и Тёмная магия Некроманта
export const TALENT_DEFS: TalentDef[] = [
  // Ветка 1: Легион Нежити
  {
    id: 'minion_ranks',
    branch: 'army',
    tier: 1,
    name: 'Призыв миньонов',
    description:
      'Ранг 1 призывает сразу 3 миньона, далее +1 за ранг (макс. 6).',
    maxRank: 4,
    minPlayerLevel: 1,
  },
  {
    id: 'tank_ranks',
    branch: 'army',
    tier: 2,
    name: 'Авангард: Танки',
    description:
      'Открывает призыв 1, а затем 2 скелетов-танков на флангах.',
    maxRank: 2,
    minPlayerLevel: 2,
    requires: { id: 'minion_ranks', minRank: 1 },
  },
  {
    id: 'crossbow_ranks',
    branch: 'army',
    tier: 2,
    name: 'Арбалетчики',
    description:
      'Призывает от 1 до 5 скелетов-арбалетчиков позади некроманта.',
    maxRank: 5,
    minPlayerLevel: 2,
    requires: { id: 'minion_ranks', minRank: 1 },
  },
  {
    id: 'mage_ranks',
    branch: 'army',
    tier: 2,
    name: 'Скелеты-маги',
    description:
      'Призывает от 1 до 5 скелетов-магов для магического залпа с тыла.',
    maxRank: 5,
    minPlayerLevel: 2,
    requires: { id: 'minion_ranks', minRank: 1 },
  },
  {
    id: 'bone_armor',
    branch: 'army',
    tier: 3,
    name: 'Костяной бастион',
    description:
      'Увеличивает запас здоровья всей призванной нежити на +25% за ранг.',
    maxRank: 3,
    minPlayerLevel: 2,
    requires: { id: 'tank_ranks', minRank: 1 },
  },
  {
    id: 'legion',
    branch: 'army',
    tier: 4,
    name: 'Легион Нежити',
    description:
      'Финал ветки: +2 скелета-миньона (до 18 всего) и +50% урона всей нежити.',
    maxRank: 1,
    minPlayerLevel: 3,
    requires: { id: 'bone_armor', minRank: 1 },
  },

  // Ветка 2: Совместная (Некромант + Отряд)
  {
    id: 'bone_shield',
    branch: 'joint',
    tier: 1,
    name: 'Костяной щит',
    description:
      'Открывает умение: за спиной некроманта вырастают рёбра и позвоночник, снижая урон на 45% / 55% и ускоряя отряд.',
    maxRank: 2,
    minPlayerLevel: 2,
  },
  {
    id: 'soul_harvest',
    branch: 'joint',
    tier: 2,
    name: 'Жатва душ',
    description:
      'Каждое убийство врага восполняет +14 маны и +16 ОЗ некроманту.',
    maxRank: 2,
    minPlayerLevel: 2,
    requires: { id: 'bone_shield', minRank: 1 },
  },
  {
    id: 'dark_pact',
    branch: 'joint',
    tier: 3,
    name: 'Тёмный пакт',
    description:
      'Атаки некроманта исцеляют его и отряд на 15% / 30% от нанесённого урона.',
    maxRank: 2,
    minPlayerLevel: 3,
    requires: { id: 'soul_harvest', minRank: 1 },
  },

  // Ветка 3: Тёмная магия Некроманта
  {
    id: 'skull_mastery',
    branch: 'necromancer',
    tier: 1,
    name: 'Власть синего черепа',
    description:
      'Усиливает урон синего черепа на +25% за ранг и снижает расход маны.',
    maxRank: 3,
    minPlayerLevel: 1,
  },
  {
    id: 'mana_well',
    branch: 'necromancer',
    tier: 2,
    name: 'Источник Бездны',
    description:
      '+45 макс. маны и +35% к скорости её восстановления за ранг.',
    maxRank: 3,
    minPlayerLevel: 1,
    requires: { id: 'skull_mastery', minRank: 1 },
  },
  {
    id: 'frost_nova_skull',
    branch: 'necromancer',
    tier: 3,
    name: 'Леденящий взрыв черепа',
    description:
      'Финал ветки: синий череп взрывается при попадании в радиусе 4.5 м.',
    maxRank: 1,
    minPlayerLevel: 4,
    requires: { id: 'mana_well', minRank: 1 },
  },
];

export const EQUIP_SLOT_LEFT: EquipSlotId[] = [
  'head',
  'neck',
  'chest',
  'waist',
  'legs',
  'hands',
];

export const EQUIP_SLOT_RIGHT: EquipSlotId[] = [
  'ring1',
  'ring2',
  'trinket1',
  'trinket2',
  'staff',
  'wand',
];

export const EQUIP_SLOT_LABELS: Record<EquipSlotId, string> = {
  head: 'Голова',
  neck: 'Шея',
  chest: 'Грудь',
  waist: 'Пояс',
  legs: 'Поножи',
  hands: 'Перчатки',
  ring1: 'Кольцо 1',
  ring2: 'Кольцо 2',
  trinket1: 'Аксессуар 1',
  trinket2: 'Аксессуар 2',
  staff: 'Посох',
  wand: 'Жезл',
};

export const RARITY_META: Record<
  ItemRarity,
  { label: string; border: string; text: string; bg: string }
> = {
  common: {
    label: 'Обычный',
    border: 'border-stone-600',
    text: 'text-stone-200',
    bg: 'bg-stone-800/80',
  },
  uncommon: {
    label: 'Необычный',
    border: 'border-emerald-500/70',
    text: 'text-emerald-300',
    bg: 'bg-emerald-950/50',
  },
  rare: {
    label: 'Редкий',
    border: 'border-sky-500/80',
    text: 'text-sky-300',
    bg: 'bg-sky-950/50',
  },
  epic: {
    label: 'Эпический',
    border: 'border-purple-500/80',
    text: 'text-purple-300',
    bg: 'bg-purple-950/50',
  },
  legendary: {
    label: 'Легендарный',
    border: 'border-amber-400',
    text: 'text-amber-300',
    bg: 'bg-amber-950/50',
  },
};

export interface AbilityCatalogDef {
  id: import('../types/game').AbilityId;
  defaultLabel: string;
  description: string;
  manaCost: number;
  cooldown: number;
  accentColor: string;
}

export const ABILITY_CATALOG: AbilityCatalogDef[] = [
  {
    id: 'blue_skull',
    defaultLabel: 'Синий череп',
    description: 'Выпускает шипящий синий череп в выбранного врага.',
    manaCost: 10,
    cooldown: 0.65,
    accentColor: '#38bdf8',
  },
  {
    id: 'wand_shot',
    defaultLabel: 'Выстрел жезлом',
    description: 'Быстрый магический залп из жезла с малым расходом маны.',
    manaCost: 4,
    cooldown: 0.4,
    accentColor: '#60a5fa',
  },
  {
    id: 'summon_minion',
    defaultLabel: 'Вызов миньона',
    description: 'Призывает или воскрешает скелета-миньона в строй.',
    manaCost: 12,
    cooldown: 1.5,
    accentColor: '#2dd4bf',
  },
  {
    id: 'summon_tank',
    defaultLabel: 'Вызов танка',
    description: 'Призывает скелета-танка на фланг (открывается со 2-го ур. в талантах).',
    manaCost: 18,
    cooldown: 2.0,
    accentColor: '#38bdf8',
  },
  {
    id: 'summon_mage',
    defaultLabel: 'Вызов мага',
    description: 'Призывает скелета-мага в тыл (открывается со 2-го ур. в талантах).',
    manaCost: 16,
    cooldown: 2.0,
    accentColor: '#c084fc',
  },
  {
    id: 'summon_crossbow',
    defaultLabel: 'Вызов арбалетчика',
    description: 'Призывает скелета-арбалетчика в тыл (открывается со 2-го ур. в талантах).',
    manaCost: 16,
    cooldown: 2.0,
    accentColor: '#34d399',
  },
  {
    id: 'staff_strike',
    defaultLabel: 'Удар посохом',
    description: 'Мощный взмах посохом по врагам вблизи.',
    manaCost: 0,
    cooldown: 0.9,
    accentColor: '#f59e0b',
  },
  {
    id: 'dark_heal',
    defaultLabel: 'Тёмное лечение',
    description: 'Восстанавливает здоровье некроманта и всей живой нежити.',
    manaCost: 22,
    cooldown: 8.0,
    accentColor: '#4ade80',
  },
  {
    id: 'bone_shield',
    defaultLabel: 'Костяной щит',
    description: 'Открывается в ветке талантов (T): рёбра и позвоночник сзади снижают урон на 45–55%.',
    manaCost: 18,
    cooldown: 12.0,
    accentColor: '#cbd5e1',
  },
  {
    id: 'soul_nova',
    defaultLabel: 'Кольцо Бездны',
    description: 'Ледяной взрыв вокруг некроманта: урон и замедление врагов.',
    manaCost: 26,
    cooldown: 10.0,
    accentColor: '#818cf8',
  },
  {
    id: 'summon_squad',
    defaultLabel: 'Весь отряд',
    description: 'Призывает и обновляет весь открытый отряд нежити.',
    manaCost: 24,
    cooldown: 3.0,
    accentColor: '#14b8a6',
  },
  {
    id: 'recall_sanctuary',
    defaultLabel: 'В Святилище',
    description: 'Переносит некроманта и отряд в безопасную центральную зону.',
    manaCost: 0,
    cooldown: 5.0,
    accentColor: '#fbbf24',
  },
  {
    id: 'empty',
    defaultLabel: 'Свободный слот',
    description: 'Пустая кнопка для будущего умения (ПКМ — выбрать умение).',
    manaCost: 0,
    cooldown: 0,
    accentColor: '#64748b',
  },
];

export const DEFAULT_ACTION_SLOTS: import('../types/game').ActionSlotConfig[] = [
  { slotIndex: 0, keyLabel: '1', customLabel: 'Синий череп', abilityId: 'blue_skull' },
  { slotIndex: 1, keyLabel: '2', customLabel: 'Выстрел жезлом', abilityId: 'wand_shot' },
  { slotIndex: 2, keyLabel: '3', customLabel: 'Вызов миньона', abilityId: 'summon_minion' },
  { slotIndex: 3, keyLabel: '4', customLabel: 'Вызов танка', abilityId: 'summon_tank' },
  { slotIndex: 4, keyLabel: '5', customLabel: 'Вызов мага', abilityId: 'summon_mage' },
  { slotIndex: 5, keyLabel: '6', customLabel: 'Арбалетчик', abilityId: 'summon_crossbow' },
  { slotIndex: 6, keyLabel: '7', customLabel: 'Удар посохом', abilityId: 'staff_strike' },
  { slotIndex: 7, keyLabel: '8', customLabel: 'Тёмное лечение', abilityId: 'dark_heal' },
  { slotIndex: 8, keyLabel: '9', customLabel: 'Костяной щит', abilityId: 'bone_shield' },
  { slotIndex: 9, keyLabel: '0', customLabel: 'Весь отряд', abilityId: 'summon_squad' },
];
