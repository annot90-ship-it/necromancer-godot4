import {
  BOSS_BAG_DROP_CHANCE,
  MAX_SUMMON_CAP,
  TALENT_DEFS,
} from './constants';
import {
  ComputedStats,
  EquipSlotId,
  EquippedGear,
  InventoryItem,
  ItemRarity,
  ItemStats,
  MobTier,
  TalentId,
  TalentRanks,
} from '../types/game';

let itemSeq = 1;

export function createDefaultTalents(): TalentRanks {
  return {
    minion_ranks: 0,
    tank_ranks: 0,
    crossbow_ranks: 0,
    mage_ranks: 0,
    legion: 0,
    bone_armor: 0,
    bone_shield: 0,
    skull_mastery: 0,
    mana_well: 0,
    soul_harvest: 0,
    dark_pact: 0,
    frost_nova_skull: 0,
  };
}

export function createDefaultEquipped(): EquippedGear {
  return {
    head: null,
    neck: null,
    chest: {
      uid: `starter_chest_${itemSeq++}`,
      kind: 'equipment',
      name: 'Рваная мантия послушника',
      slot: 'chest',
      rarity: 'common',
      itemLevel: 1,
      stats: { maxHp: 20, maxMana: 20, armor: 5 },
      description: 'Лёгкое тёмное облачение ученика некромантии.',
    },
    waist: null,
    legs: null,
    hands: null,
    ring1: null,
    ring2: null,
    trinket1: null,
    trinket2: null,
    staff: {
      uid: `starter_staff_${itemSeq++}`,
      kind: 'equipment',
      name: 'Костяной посох ученика',
      slot: 'staff',
      rarity: 'common',
      itemLevel: 1,
      stats: { spellPower: 6, maxMana: 15, manaRegen: 0.8 },
      description: 'Старый посох, усиливающий синий череп.',
    },
    wand: {
      uid: `starter_wand_${itemSeq++}`,
      kind: 'equipment',
      name: 'Простой жезл искр',
      slot: 'wand',
      rarity: 'common',
      itemLevel: 1,
      stats: { spellPower: 3, manaRegen: 0.5 },
      description: 'Базовый жезл для фокусировки маны.',
    },
  };
}

export function canAllocateTalent(
  talents: TalentRanks,
  id: TalentId,
  playerLevel: number,
  talentPoints: number
): boolean {
  if (talentPoints <= 0) return false;
  const def = TALENT_DEFS.find((d) => d.id === id);
  if (!def) return false;
  if (playerLevel < def.minPlayerLevel) return false;
  if (talents[id] >= def.maxRank) return false;
  if (def.requires && talents[def.requires.id] < def.requires.minRank) {
    return false;
  }
  return true;
}

export function computeNecromancerStats(
  talents: TalentRanks,
  equipped: EquippedGear,
  playerLevel = 1
): ComputedStats {
  let equipHp = 0;
  let equipMana = 0;
  let equipManaRegen = 0;
  let equipSpell = 0;
  let equipArmor = 0;
  let equipMinionDmgPct = 0;

  (Object.values(equipped) as (InventoryItem | null)[]).forEach((item) => {
    if (!item) return;
    equipHp += item.stats.maxHp || 0;
    equipMana += item.stats.maxMana || 0;
    equipManaRegen += item.stats.manaRegen || 0;
    equipSpell += item.stats.spellPower || 0;
    equipArmor += item.stats.armor || 0;
    equipMinionDmgPct += item.stats.minionDamagePct || 0;
  });

  const lvlBonus = Math.max(0, playerLevel - 1);

  const tankCount = Math.min(2, talents.tank_ranks);
  const crossbowCount = Math.min(5, talents.crossbow_ranks);
  const mageCount = Math.min(5, talents.mage_ranks);

  // Старт с 1 миньоном; ранг 1 даёт сразу 3; далее +1 за ранг; «Легион» даёт +2 миньона
  const baseMinions =
    talents.minion_ranks === 0 ? 1 : 2 + talents.minion_ranks; // 0->1, 1->3, 2->4, 3->5, 4->6
  const legionBonusMinions = talents.legion > 0 ? 2 : 0;
  const desiredMinions = baseMinions + legionBonusMinions;

  const nonMinionTotal = tankCount + crossbowCount + mageCount;
  const remainingCap = Math.max(0, MAX_SUMMON_CAP - nonMinionTotal);
  const minionCount = Math.min(desiredMinions, remainingCap);

  const totalSummonCap = nonMinionTotal + minionCount;
  const minionDamageMult =
    1 +
    (talents.legion > 0 ? 0.5 : 0) +
    equipMinionDmgPct / 100 +
    lvlBonus * 0.04;
  const minionHpMult = 1 + talents.bone_armor * 0.25 + lvlBonus * 0.05;

  const maxHp = 280 + lvlBonus * 22 + equipHp;
  const maxMana = 140 + lvlBonus * 14 + talents.mana_well * 45 + equipMana;
  const manaRegen =
    (5.5 + lvlBonus * 0.35 + equipManaRegen) * (1 + talents.mana_well * 0.35);
  const spellPower = Math.round(
    (46 + lvlBonus * 4 + equipSpell) * (1 + talents.skull_mastery * 0.25)
  );

  return {
    maxHp,
    maxMana,
    manaRegen,
    spellPower,
    armor: equipArmor,
    minionDamageMult,
    minionHpMult,
    tankCount,
    minionCount,
    crossbowCount,
    mageCount,
    totalSummonCap,
    skullSlowExplosion: talents.frost_nova_skull > 0,
    boneShieldUnlocked: talents.bone_shield > 0,
    boneShieldReduction: talents.bone_shield >= 2 ? 0.55 : 0.45,
    lifeStealPct: talents.dark_pact * 0.15,
    soulHarvestMana: talents.soul_harvest * 14,
  };
}

export function getItemDisassembleXp(item: InventoryItem): number {
  if (item.kind === 'boss_bag') return 80;
  const rarityMult =
    item.rarity === 'legendary'
      ? 2.8
      : item.rarity === 'epic'
      ? 2.1
      : item.rarity === 'rare'
      ? 1.55
      : item.rarity === 'uncommon'
      ? 1.2
      : 1.0;
  return Math.max(10, Math.round((12 + item.itemLevel * 2.4) * rarityMult));
}

export function getItemPowerScore(item: InventoryItem | null): number {
  if (!item) return 0;
  const s = item.stats;
  return (
    (s.spellPower || 0) * 3.0 +
    (s.maxMana || 0) * 0.55 +
    (s.manaRegen || 0) * 8.0 +
    (s.maxHp || 0) * 0.45 +
    (s.armor || 0) * 1.4 +
    (s.minionDamagePct || 0) * 2.5
  );
}

export function evaluateItemUpgrade(
  item: InventoryItem,
  equipped: EquippedGear,
  unlockedExtraSlots: number,
  maxExtraSlots: number
): { status: 'upgrade' | 'downgrade'; delta: number } {
  if (item.kind === 'boss_bag') {
    return unlockedExtraSlots < maxExtraSlots
      ? { status: 'upgrade', delta: 1 }
      : { status: 'downgrade', delta: 0 };
  }
  const newScore = getItemPowerScore(item);
  let baseScore = 0;
  if (item.slot === 'ring1' || item.slot === 'ring2') {
    baseScore = Math.min(
      getItemPowerScore(equipped.ring1),
      getItemPowerScore(equipped.ring2)
    );
  } else if (item.slot === 'trinket1' || item.slot === 'trinket2') {
    baseScore = Math.min(
      getItemPowerScore(equipped.trinket1),
      getItemPowerScore(equipped.trinket2)
    );
  } else if (item.slot) {
    baseScore = getItemPowerScore(equipped[item.slot]);
  }
  const delta = Math.round(newScore - baseScore);
  return {
    status: newScore > baseScore + 0.01 ? 'upgrade' : 'downgrade',
    delta,
  };
}

// Шаблоны экипировки в духе чернокнижника / некроманта (голова, шея, грудь, пояс, поножи, перчатки, кольца, аксессуары, посох, жезл)
const SLOT_PREFIXES: Record<EquipSlotId, string[]> = {
  head: ['Капюшон', 'Корона', 'Маска', 'Шляпа'],
  neck: ['Амулет', 'Ожерелье', 'Медальон', 'Талисман'],
  chest: ['Одеяние', 'Мантия', 'Риза', 'Доспех'],
  waist: ['Кушак', 'Пояс', 'Ремень', 'Шнур'],
  legs: ['Поножи', 'Штаны', 'Брюки', 'Набедренники'],
  hands: ['Перчатки', 'Рукавицы', 'Обмотки', 'Краги'],
  ring1: ['Кольцо', 'Печатка'],
  ring2: ['Перстень', 'Кольцо'],
  trinket1: ['Филактерия', 'Сердце', 'Осколок'],
  trinket2: ['Гримуар', 'Сосуд', 'Кристалл'],
  staff: ['Посох', 'Скипетр', 'Трезубец'],
  wand: ['Жезл', 'Спица', 'Трость'],
};

const WARLOCK_SUFFIXES = [
  'Скверны',
  'Проклятого Завета',
  'Тёмного Жнеца',
  'Кровавой Жатвы',
  'Чумного Сердца',
  'Бездны',
  'Забытых Рун',
  'Повелителя Нежити',
  'Синего Пламени',
];

const RARITY_MULT: Record<ItemRarity, number> = {
  common: 1.0,
  uncommon: 1.35,
  rare: 1.85,
  epic: 2.55,
  legendary: 3.4,
};

function pickRandom<T>(arr: T[]): T {
  return arr[Math.floor(Math.random() * arr.length)];
}

function rollRarity(tier: MobTier): ItemRarity {
  const r = Math.random();
  if (tier === 'boss') {
    if (r < 0.28) return 'legendary';
    if (r < 0.76) return 'epic';
    return 'rare';
  }
  if (tier === 'miniboss') {
    if (r < 0.25) return 'epic';
    if (r < 0.75) return 'rare';
    return 'uncommon';
  }
  if (tier === 'elite') {
    if (r < 0.35) return 'rare';
    return 'uncommon';
  }
  if (r < 0.42) return 'uncommon';
  return 'common';
}

export function generateDropsForKill(
  zoneLevel: number,
  tier: MobTier
): InventoryItem[] {
  const drops: InventoryItem[] = [];

  // Шанс выпадения дополнительной сумки ТОЛЬКО с босса = 0.5%
  if (tier === 'boss' && Math.random() < BOSS_BAG_DROP_CHANCE) {
    drops.push({
      uid: `bag_${itemSeq++}`,
      kind: 'boss_bag',
      name: 'Поясная сумка Повелителя Босса',
      rarity: 'epic',
      itemLevel: zoneLevel * 10,
      stats: {},
      description:
        'Редкая сумка (шанс 0.5% только с боссов). Открывает +1 дополнительную ячейку инвентаря.',
    });
  }

  // Скорректированный (более редкий и ценный) шанс выпадения экипировки
  const equipChance =
    tier === 'boss'
      ? 0.85
      : tier === 'miniboss'
      ? 0.52
      : tier === 'elite'
      ? 0.22
      : tier === 'heavy'
      ? 0.09
      : tier === 'medium'
      ? 0.045
      : 0.025;

  if (Math.random() <= equipChance) {
    const slots: EquipSlotId[] = [
      'head',
      'neck',
      'chest',
      'waist',
      'legs',
      'hands',
      'ring1',
      'ring2',
      'trinket1',
      'trinket2',
      'staff',
      'wand',
    ];
    const slot = pickRandom(slots);
    const rarity = rollRarity(tier);
    const mult = RARITY_MULT[rarity] * (0.85 + zoneLevel * 0.28);

    const prefix = pickRandom(SLOT_PREFIXES[slot]);
    const suffix = pickRandom(WARLOCK_SUFFIXES);
    const stats: ItemStats = {};

    if (slot === 'staff' || slot === 'wand' || slot === 'trinket1' || slot === 'trinket2') {
      stats.spellPower = Math.max(3, Math.round(7 * mult));
      stats.maxMana = Math.max(10, Math.round(18 * mult));
      stats.manaRegen = Number((0.6 * mult).toFixed(1));
      if (rarity === 'epic' || rarity === 'legendary') {
        stats.minionDamagePct = Math.round(6 * mult);
      }
    } else if (slot === 'ring1' || slot === 'ring2' || slot === 'neck') {
      stats.maxMana = Math.max(12, Math.round(22 * mult));
      stats.manaRegen = Number((0.7 * mult).toFixed(1));
      stats.spellPower = Math.max(2, Math.round(4 * mult));
    } else {
      stats.maxHp = Math.max(15, Math.round(24 * mult));
      stats.maxMana = Math.max(10, Math.round(16 * mult));
      stats.armor = Math.max(4, Math.round(6 * mult));
    }

    drops.push({
      uid: `eq_${itemSeq++}`,
      kind: 'equipment',
      name: `${prefix} ${suffix}`,
      slot,
      rarity,
      itemLevel: Math.max(1, zoneLevel * 8 + (tier === 'boss' ? 12 : 0)),
      stats,
      description: 'Трофейное облачение тёмной магии, усиливающее ману и заклинания.',
    });
  }

  return drops;
}
